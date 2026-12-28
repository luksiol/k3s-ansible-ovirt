#!/bin/bash
set -e

USE_NAVIGATOR=false
USE_PACKER=false
CONFIG_FILE=""
ANSIBLE_ARGS=()


while [[ $# -gt 0 ]]; do
    case "$1" in
        --navigator)
            USE_NAVIGATOR=true
            shift
            ;;
        --packer)
            USE_PACKER=true
            shift
            ;;
        *)
            if [ -z "$CONFIG_FILE" ] && [[ "$1" != -* ]]; then
                CONFIG_FILE="$1"
            else
                ANSIBLE_ARGS+=("$1")
            fi
            shift
            ;;
    esac
done


if [ "$USE_PACKER" = true ]; then
  echo "packer mode"
  /usr/local/bin/packer.sh --docker
  exit 0
fi





CONFIG_FILE="${CONFIG_FILE:-deploy_config.yaml}"

if [[ "$CONFIG_FILE" != *.yaml && "$CONFIG_FILE" != *.yml ]]; then
    printf '\n\033[1;31m[ERROR] Invalid configuration file (must be .yaml or .yml):\033[0m \033[1;33m%s\033[0m\n' "$CONFIG_FILE"
    printf 'To open a shell inside the container, use: \033[1;37mdocker run -it --rm --entrypoint /bin/bash <image>\033[0m\n\n'
    exit 1
fi

if [ ! -f "$CONFIG_FILE" ]; then
    printf '\n\033[1;31m[ERROR] Configuration file not found:\033[0m \033[1;33m%s\033[0m (current dir: %s)\n\n' "$CONFIG_FILE" "$(pwd)"
    printf '\033[1;36mUsage:\033[0m\n'
    printf '  \033[1;37mdocker run --rm -it <image> [CONFIG_FILE] [--navigator] [--tags=,--skip=]\033[0m\n\n'
    printf '\033[1;36mArguments:\033[0m\n'
    printf '  \033[1;32mCONFIG_FILE\033[0m    Path to the YAML configuration file (default: \033[1;33mdeploy_config.yaml\033[0m)\n'
    printf '  \033[1;32m--navigator\033[0m    Run playbook using ansible-navigator instead of ansible-playbook\n'
    printf '  \033[1;32mANSIBLE_ARGS\033[0m   Optional flags forwarded directly to ansible (e.g., \033[0;37m--tags destroy\033[0m)\n\n'
    exit 1
fi

CONFIG_FILE="$(realpath "$CONFIG_FILE")"

REQUIRED_VARS=(
    "ansible_ssh_priv_key_BASE64"
    "ansible_ssh_pub_key_BASE64"
)

for var in "${REQUIRED_VARS[@]}"; do
    if [ -z "${!var}" ]; then
        printf '\n\033[1;31m[ERROR] Missing required environment variable:\033[0m \033[1;33m%s\033[0m\n\n' "$var"
        exit 1
    fi
done

mkdir -p /tmp/.ssh
chmod 700 /tmp/.ssh
echo "${ansible_ssh_priv_key_BASE64}" | base64 -d > /tmp/.ssh/id_rsa
chmod 400 /tmp/.ssh/id_rsa

mkdir -p /tmp/workspace
cp -r /app/* /tmp/workspace/
cd /tmp/workspace

/tmp/workspace/scripts/render_config.py "$CONFIG_FILE" /tmp/workspace/rendered_config.yaml
CONFIG_FILE="/tmp/workspace/rendered_config.yaml"
/tmp/workspace/scripts/generate_ansible_inventory.py "$CONFIG_FILE" > /tmp/workspace/hosts


if [ "$USE_NAVIGATOR" = true ]; then
    export HOME=/tmp
    export ANSIBLE_INVENTORY="/tmp/workspace/hosts"
    export ANSIBLE_PRIVATE_KEY_FILE="/tmp/.ssh/id_rsa"
    export ANSIBLE_HOST_KEY_CHECKING="False"
    export ANSIBLE_LOCAL_TEMP=/tmp/.ansible/tmp
    export ANSIBLE_REMOTE_TEMP=/tmp/.ansible/tmp
    export ANSIBLE_ASYNC_DIR=/tmp/.ansible_async

    exec ansible-navigator run site.yaml \
        -e @"$CONFIG_FILE" \
        --ee false \
        --log-file /tmp/workspace/ansible-navigator.log \
        "${ANSIBLE_ARGS[@]}"
fi

START_S=$(date +%s)
printf '\t\t\t\t\t\t\t\033[1;37m---> Start: %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"

###################################### DESTROY MODE
HAS_DESTROY_TAG=false

for ((i=0; i<${#ANSIBLE_ARGS[@]}; i++)); do
    arg="${ANSIBLE_ARGS[i]}"
    if [[ "$arg" == "--tags" || "$arg" == "-t" ]]; then
        next_arg="${ANSIBLE_ARGS[i+1]}"
        if [[ ",$next_arg," == *",destroy,"* ]]; then
            HAS_DESTROY_TAG=true
            break
        fi
    elif [[ "$arg" == --tags=* || "$arg" == -t=* ]]; then
        val="${arg#*=}"
        if [[ ",$val," == *",destroy,"* ]]; then
            HAS_DESTROY_TAG=true
            break
        fi
    fi
done

if [[ "$HAS_DESTROY_TAG" == "true" ]]; then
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


printf '\033[38;2;127;255;0mGenerated inventory for ansible:\033[0m\n'
printf '\033[38;5;242m'
cat /tmp/workspace/hosts
printf '\033[0m\n'

set +e
ansible-playbook site.yaml \
    -i /tmp/workspace/hosts \
    -e @"$CONFIG_FILE" \
    --private-key=/tmp/.ssh/id_rsa \
    --ssh-extra-args='-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no' \
    "${ANSIBLE_ARGS[@]}"
ANSIBLE_EXIT_CODE=$?
set -e

END_S=$(date +%s)
DURATION=$((END_S - START_S))
MINUTES=$((DURATION / 60))
SECONDS=$((DURATION % 60))
printf '\t\t\t\t\t\t\t\033[1;37m---> Stop:  %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"
printf '\t\t\t\t\t\t\t\033[1;37m---> Time: %sm %ss\033[0m\n' "$MINUTES" "$SECONDS"

exit $ANSIBLE_EXIT_CODE
