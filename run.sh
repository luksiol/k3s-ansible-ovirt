#!/usr/bin/env bash

# For local run

set -euo pipefail

if [ -f "./image.env" ]; then
    source ./image.env
fi

echo "Using ansible EE Image: $ANSIBLE_EE_IMAGE"


CONFIG_PATH=""
TAGS=""
SKIP_TAGS=""
NAVIGATOR=false
CI_ARGS=()

# Help function
show_help() {
    echo "================================================================================"
    echo " Usage: ./run.sh --config=<path_to_yaml> [options]"
    echo "================================================================================"
    echo " Required:"
    echo "  --config=./dir/myconfig.yaml   - Path to config YAML (.env loaded from its dir)"
    echo ""
    echo " Options:"
    echo "  --tags=destroy                 - Run ansible with tag destroy"
    echo "  --skip-tags=drain,vms          - Run ansible skip tags drain and vms"
    echo "  --navigator                    - Open interactive TUI (ansible-navigator)"
    echo "  -h, --help                     - Show this help message"
    echo "================================================================================"
}

# Parse command-line arguments (supports both --flag=value and --flag value)
while [[ $# -gt 0 ]]; do
    case "$1" in
        --tags=*)
            TAGS="${1#*=}"
            shift
            ;;
        --tags)
            TAGS="$2"
            shift 2
            ;;
        --skip-tags=*)
            SKIP_TAGS="${1#*=}"
            shift
            ;;
        --skip-tags)
            SKIP_TAGS="$2"
            shift 2
            ;;
        --config=*)
            CONFIG_PATH="${1#*=}"
            shift
            ;;
        --config)
            CONFIG_PATH="$2"
            shift 2
            ;;
        --navigator)
            NAVIGATOR=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "❌ Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# Ensure --config was provided
if [[ -z "$CONFIG_PATH" ]]; then
    echo "❌ Error: --config argument is required."
    show_help
    exit 1
fi

# Build Ansible arguments
if [[ -n "$TAGS" ]]; then
    CI_ARGS+=("--tags" "$TAGS")
fi
if [[ -n "$SKIP_TAGS" ]]; then
    CI_ARGS+=("--skip-tags" "$SKIP_TAGS")
fi

# Verify config file and resolve .env path
if [[ ! -f "$CONFIG_PATH" ]]; then
    echo "❌ Error: Config file does not exist: $CONFIG_PATH"
    exit 1
fi

ABS_CONFIG_PATH="$(realpath "$CONFIG_PATH")"
CONFIG_DIR="$(dirname "$ABS_CONFIG_PATH")"
ENV_FILE="$CONFIG_DIR/.env"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "❌ Error: .env file does not exist: $ENV_FILE"
    exit 1
fi

# Docker TTY flag (disabled in CI environments)
TTY_FLAG="-it"
if [[ -n "${CI:-}" ]]; then
    TTY_FLAG=""
fi

# Common Docker run flags
COMMON_DOCKER_ARGS=(
    --rm
    $TTY_FLAG
    --network host
    --user "$(id -u):$(id -g)"
    --env-file "$ENV_FILE"
    -v /etc/passwd:/etc/passwd:ro
    -v /etc/group:/etc/group:ro
    -v /etc/localtime:/etc/localtime:ro
    -v /etc/timezone:/etc/timezone:ro
    -e HOME=/tmp
    -e ANSIBLE_LOCAL_TEMP=/tmp/.ansible/tmp
    -e ANSIBLE_REMOTE_TEMP=/tmp/.ansible/tmp
    -e ANSIBLE_ASYNC_DIR=/tmp/.ansible_async
    -v "$(pwd):/code:ro"
    -v "$CONFIG_DIR/.cache/:/cache:rw"
    -v "$CONFIG_DIR/secrets/:/secrets:ro"
    -v "$ABS_CONFIG_PATH:/tmp/deploy_config.yaml:ro"
    -e HELM_CACHE_HOME="/cache/.helm_cache"
    -e HELM_CONFIG_HOME="/cache/.helm_config"
    -e HELM_LOCAL_CHARTS="/cache/.helm_local_charts"
)

# Safely convert CI_ARGS array to a string for bash -c
CI_ARGS_STR="${CI_ARGS[*]:-}"



###################################### DESTROY MODE
if [[ ",$TAGS," == *",destroy,"* ]]; then
    printf '\n\033[1;31m'
    printf '%s\n' \
        ' ____  _____ ____ _____ ____   _____   __   __  __  __   ___   ____  _ ' \
        '|  _ \| ____/ ___|_   _|  _ \ / _ \ \ / /  |  \/  |/ _ \|  _ \| ____| |' \
        '| | | |  _| \___ \ | | | |_) | | | \ V /   | |\/| | | | | | | |  _| | |' \
        '| |_| | |___ ___) || | |  _ <| |_| || |    | |  | | |_| | |_| | |___|_|' \
        '|____/|_____|____/ |_| |_| \_\\___/ |_|    |_|  |_|\___/|____/|_____(_)'
    printf '\033[0m\n'
fi
###################################### END info DESTROY MODE


# Mode 1: Ansible Navigator
if [[ "$NAVIGATOR" == true ]]; then
    mkdir -p $CONFIG_DIR/.cache/.pip_pkg

    docker run "${COMMON_DOCKER_ARGS[@]}" \
        -e PYTHONPATH="/cache/.pip_pkg" \
        -e PATH="/cache/.pip_pkg/bin:$PATH" \
        -e ANSIBLE_INVENTORY="/tmp/workspace/ansible/hosts" \
        -e ANSIBLE_PRIVATE_KEY_FILE="/tmp/.ssh/id_rsa" \
        -e ANSIBLE_HOST_KEY_CHECKING="False" \
        "$ANSIBLE_EE_IMAGE" \
        /bin/bash -c "
            mkdir -p /tmp/.ssh &&
            chmod 700 /tmp/.ssh &&
            echo \"\${ansible_ssh_priv_key_BASE64}\" | base64 -d > /tmp/.ssh/id_rsa &&
            chmod 400 /tmp/.ssh/id_rsa &&
            mkdir -p /tmp/workspace &&
            cp -r /code/ansible /tmp/workspace/ansible &&
            cp -r /code/profiles /tmp/workspace/ansible/ &&
            cd /tmp/workspace/ansible &&
            /code/scripts/render_config.py /tmp/deploy_config.yaml /tmp/workspace/rendered_config.yaml &&
            /code/scripts/generate_ansible_inventory.py /tmp/workspace/rendered_config.yaml > /tmp/workspace/ansible/hosts &&
            if ! command -v ansible-navigator &> /dev/null; then
                pip install --target=/cache/.pip_pkg --quiet ansible-navigator;
            fi &&
            exec ansible-navigator run site.yaml -e @/tmp/workspace/rendered_config.yaml ${CI_ARGS_STR} --ee false
        "
# Mode 2: Standard Ansible Playbook
else
    mkdir -p $CONFIG_DIR/.cache/
    > ansible.log

    docker run "${COMMON_DOCKER_ARGS[@]}" \
        -v "$(pwd)/ansible.log:/ansible.log:rw" \
        "$ANSIBLE_EE_IMAGE" \
        /bin/bash -c "
            START_S=\$(date +%s);
            printf '\t\t\t\t\t\t\t\033[1;37m---> Start: %s\033[0m\n' \"\$(date '+%Y-%m-%d %H:%M:%S')\";
            mkdir -p /tmp/.ssh &&
            chmod 700 /tmp/.ssh &&
            echo \"\${ansible_ssh_priv_key_BASE64}\" | base64 -d > /tmp/.ssh/id_rsa &&
            chmod 400 /tmp/.ssh/id_rsa &&
            mkdir -p /tmp/workspace &&
            cp -r /code/ansible /tmp/workspace/ansible &&
            cp -r /code/profiles /tmp/workspace/ansible/ &&
            cd /tmp/workspace/ansible &&
            /code/scripts/render_config.py /tmp/deploy_config.yaml /tmp/workspace/rendered_config.yaml &&
            /code/scripts/generate_ansible_inventory.py /tmp/workspace/rendered_config.yaml > /tmp/workspace/ansible/hosts &&
            printf '\033[38;2;127;255;0mGenerated inventory for ansible:\033[0m\n' &&
            printf '\033[38;5;242m' && cat /tmp/workspace/ansible/hosts && printf '\033[0m' &&
            ansible-playbook site.yaml -e @/tmp/workspace/rendered_config.yaml ${CI_ARGS_STR} --private-key=/tmp/.ssh/id_rsa --ssh-extra-args='-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no';
            END_S=\$(date +%s);
            DURATION=\$((END_S - START_S));
            MINUTES=\$((DURATION / 60));
            SECONDS=\$((DURATION % 60));
            printf '\t\t\t\t\t\t\t\033[1;37m---> Stop:  %s\033[0m\n' \"\$(date '+%Y-%m-%d %H:%M:%S')\";
            printf '\t\t\t\t\t\t\t\033[1;37m---> Time: %sm %ss\033[0m\n' \"\$MINUTES\" \"\$SECONDS\";
        " 2>&1 | tee ansible.log
fi


