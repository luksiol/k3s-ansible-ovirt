#!/usr/bin/env bash
#
#  Script to build local image via Packer, upload into Ovirt and create Template
#
set -euo pipefail


IN_DOCKER=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --docker)
            IN_DOCKER=true
            shift
            ;;
        *)
            shift
            ;;
    esac
done

if [ "$IN_DOCKER" = "false" ] && [ -f "./image.env" ]; then
    ROOT_DIR="$(pwd)"
    source $ROOT_DIR/image.env
    PACKER_WORK_ROOT="${ROOT_DIR}/.packer"
else
    ROOT_DIR="/app"
    PACKER_WORK_ROOT="/packer"
fi

PACKER_SRC_BASE="${ROOT_DIR}/packer"


# Detect available TUI tool
if command -v whiptail >/dev/null 2>&1; then
  TUI="whiptail"
elif command -v dialog >/dev/null 2>&1; then
  TUI="dialog"
else
  echo "ERROR: Please install 'whiptail' or 'dialog' to run the TUI."
  exit 1
fi

TMP_VARS_FILE=""
cleanup() {
  if [[ -n "$TMP_VARS_FILE" && -f "$TMP_VARS_FILE" ]]; then
    rm -f "$TMP_VARS_FILE"
  fi
}
trap cleanup EXIT INT TERM

# --- SCREEN 0: ACTION SELECTION ---
ACTION=$($TUI --title " oVirt Image Factory " \
  --menu "\nSelect operation mode:" 13 68 2 \
  "build"  "Build QCOW2 image (Packer)" \
  "upload" "Upload image to Ovirt/Vmware (Ansible)" \
  3>&1 1>&2 2>&3) || exit 0

TARGET_PLATFORM=$($TUI --title " Build Image" \
  --menu "\nSelect target platform:" 14 60 4 \
  "ovirt" "Ovirt/OLVM" \
  "vmware" "Vmware" \
  3>&1 1>&2 2>&3) || exit 0  

MENU_ITEMS=()

case "${ACTION}_${TARGET_PLATFORM}" in
  # ============================================================================
  # MODE 1: BUILD (PACKER)
  # ============================================================================
  build_*)
    if [[ ! -d "$PACKER_SRC_BASE" ]]; then
      $TUI --title " Error " --msgbox "\nSource directory not found:\n${PACKER_SRC_BASE}" 10 60
      exit 1
    fi

    for dir in "$PACKER_SRC_BASE"/*/; do
      [[ -d "$dir" ]] || continue
      os_name="$(basename "$dir")"
      meta_file="${dir}meta.yaml"

      if [[ -f "$meta_file" ]]; then
        desc=$(grep -E '^description:' "$meta_file" | sed -E 's/^description:[[:space:]]*["'\'']?(.*)["'\'']?$/\1/' | tr -d '"'\''')
      else
        desc="Custom template (${os_name})"
      fi

      MENU_ITEMS+=("$os_name" "$desc")
    done

    if [[ ${#MENU_ITEMS[@]} -eq 0 ]]; then
      $TUI --title " Error " --msgbox "\nNo OS subdirectories found inside:\n${PACKER_SRC_BASE}" 10 60
      exit 1
    fi

    OS_TYPE=$($TUI --title " Build Image " \
      --menu "\nSelect the target operating system from packer/:" 16 60 6 \
      "${MENU_ITEMS[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    DISK_SIZE=$($TUI --title " Build Image" \
      --menu "\nSelect the virtual disk size for the template:" 14 60 4 \
      "40G" "Standard" \
      "80G" "Extended" \
      3>&1 1>&2 2>&3) || exit 0

    ROOT_SIZE=$($TUI --title " Build Image" \
      --menu "\nSelect size of root filesystem (rest space will be as /var):" 14 60 4 \
      "10G" "Standard" \
      "15G" "Extended" \
      "20G" "Large" \
      3>&1 1>&2 2>&3) || exit 0


    IMG_EXT="qcow2"
    [[ "$TARGET_PLATFORM" == "vmware" ]] && IMG_EXT="vmdk"

    SUMMARY="Please review your BUILD configuration:\n\n"
    SUMMARY+="  Mode:        BUILD (Packer)\n"
    SUMMARY+="  Target OS:   $OS_TYPE\n"
    SUMMARY+="  Target Platform:   $TARGET_PLATFORM\n"
    SUMMARY+="  Disk Size:   $DISK_SIZE\n"
    SUMMARY+="  Root FS / size:   $ROOT_SIZE\n"
    SUMMARY+="  Output Path: .packer/build-${OS_TYPE}/output-${OS_TYPE}-${TARGET_PLATFORM}/${OS_TYPE}-${TARGET_PLATFORM}-base.${IMG_EXT}\n\n"
    SUMMARY+="Start building the image?"

    $TUI --title " Summary " --yesno "$SUMMARY" 16 74 || exit 0

    clear
    echo "=================================================================="
    echo " [BUILD] Starting Packer QCOW2 build from [packer/${OS_TYPE}]..."
    echo "=================================================================="


    if [ "$IN_DOCKER" = "false" ] && [ -f "./image.env" ]; then
        HOST_UID=$(id -u)
        HOST_GID=$(id -g)
        KVM_GID=$(stat -c '%g' /dev/kvm)

        mkdir -p "${ROOT_DIR}/.packer" "${ROOT_DIR}/.packer/build-${OS_TYPE}" "${ROOT_DIR}/.packer/cache" "${ROOT_DIR}/.packer/tmp"
        #cp -r "${PACKER_SRC_BASE}/${OS_TYPE}/." "$PACKER_BUILD_DIR/"


        docker run --rm \
              --device /dev/kvm \
              --group-add "$KVM_GID" \
              --entrypoint /bin/sh \
              --network host \
              -v /etc/passwd:/etc/passwd:ro \
              -v /etc/group:/etc/group:ro \
              -v "${PACKER_SRC_BASE}:/packer/code:ro" \
              -v "${PACKER_WORK_ROOT}/cache:/packer/cache" \
              -v "${PACKER_WORK_ROOT}/tmp:/packer/tmp" \
              -v "${PACKER_WORK_ROOT}/build-${OS_TYPE}:/packer/build-${OS_TYPE}" \
              -w /packer/build-${OS_TYPE} \
              -e HOME=/tmp \
              -e PACKER_CACHE_DIR=/packer/cache \
              -e PACKER_TMP_DIR=/packer/tmp \
              -e PACKER_LOG=1 \
              -e PACKER_LOG_PATH=/packer/build-${OS_TYPE}/packer.log \
              "$PACKER_IMAGE" \
              -c "
                set -e
                apk add --no-cache qemu-system-x86_64 qemu-img util-linux ovmf
                cp /usr/share/OVMF/OVMF_VARS.fd /packer/build-${OS_TYPE}/x86_64_VARS.fd
                touch /packer/build-${OS_TYPE}/packer.log
                chown -R $HOST_UID:$HOST_GID /packer/cache /packer/build-${OS_TYPE}  /packer/tmp
                setpriv --reuid=$HOST_UID --regid=$HOST_GID --keep-groups packer init /packer/code/${OS_TYPE}
                setpriv --reuid=$HOST_UID --regid=$HOST_GID --keep-groups packer build -force \
                  -var disk_size=$DISK_SIZE \
                  -var root_lv_size=$ROOT_SIZE \
                  -var target_platform=$TARGET_PLATFORM /packer/code/${OS_TYPE}
              "
    else
        set -e
        export PACKER_CACHE_DIR="/packer/cache"
        export PACKER_TMP_DIR="/packer/tmp"
        export PACKER_BUILD_DIR="/packer/build-${OS_TYPE}"
        export PACKER_LOG=1
        export PACKER_LOG_PATH="/packer/build-${OS_TYPE}/packer.log"

        mkdir -p "${PACKER_CACHE_DIR}" "${PACKER_TMP_DIR}" "${PACKER_BUILD_DIR}"

        if [ -f /usr/share/edk2/ovmf/OVMF_VARS.fd ]; then
            cp /usr/share/edk2/ovmf/OVMF_VARS.fd "${PACKER_BUILD_DIR}/x86_64_VARS.fd"
        elif [ -f /usr/share/edk2/ovmf/OVMF_VARS.secboot.fd ]; then
            cp /usr/share/edk2/ovmf/OVMF_VARS.secboot.fd "${PACKER_BUILD_DIR}/x86_64_VARS.fd"
        else
            echo "BŁĄD: Brak pliku OVMF_VARS w /usr/share/edk2/ovmf/:" >&2
            ls -la /usr/share/edk2/ovmf/ >&2
            exit 1
        fi

        cd "${PACKER_BUILD_DIR}"

        packer init "/app/packer/${OS_TYPE}"
        packer build -force \
          -var "disk_size=${DISK_SIZE}" \
          -var "root_lv_size=${ROOT_SIZE}" \
          -var "target_platform=${TARGET_PLATFORM}" "/app/packer/${OS_TYPE}"
    fi


    ;;


  # ============================================================================
  # MODE 2: UPLOAD (ANSIBLE)
  # ============================================================================
  upload_*)

    IMG_EXT="qcow2"
    [[ "$TARGET_PLATFORM" == "vmware" ]] && IMG_EXT="vmdk"


    if [[ -d "$PACKER_WORK_ROOT" ]]; then
      for dir in "$PACKER_WORK_ROOT"/*build*/; do
        [[ -d "$dir" ]] || continue
        dir_name="$(basename "$dir")"
        os_name="${dir_name#build-}"

        for qcow_file in "${dir}"output-*-"${TARGET_PLATFORM}"/*.${IMG_EXT}; do
          [[ -f "$qcow_file" ]] || continue

          file_size=$(du -h "$qcow_file" | cut -f1)
          file_date=$(date -r "$qcow_file" "+%Y-%m-%d %H:%M")
          qcow_name="$(basename "$qcow_file")"

          MENU_ITEMS+=("$os_name" "${qcow_name} (${file_size}, ${file_date})")
        done
      done
    fi

    if [[ ${#MENU_ITEMS[@]} -eq 0 ]]; then
      $TUI --title " Error " --msgbox "\nNo built QCOW2 images found for ${TARGET_PLATFORM} in:\n${PACKER_WORK_ROOT}/build-*/output-*-${TARGET_PLATFORM}/\n\nPlease run 'Build' first!" 12 65
      exit 1
    fi

    OS_TYPE=$($TUI --title " Upload Image" \
      --menu "\nSelect a built image from .packer/ to upload:" 16 72 6 \
      "${MENU_ITEMS[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    meta_file="${PACKER_SRC_BASE}/${OS_TYPE}/meta.yaml"
    if [[ -f "$meta_file" ]]; then
      OVIRT_OS=$(grep -E '^ovirt_os:' "$meta_file" | sed -E 's/^ovirt_os:[[:space:]]*["'\'']?(.*)["'\'']?$/\1/' | tr -d '"'\''')
      VMWARE_OS=$(grep -E '^vmware_os:' "$meta_file" | sed -E 's/^vmware_os:[[:space:]]*["'\'']?(.*)["'\'']?$/\1/' | tr -d '"'\''')
    fi
    OVIRT_OS="${OVIRT_OS:-other_linux}"      
    VMWARE_OS="${VMWARE_OS:-otherLinux64Guest}"      


    TEMPLATE_NAME=$($TUI --title "Template Name" \
      --inputbox "Enter template name:" 10 70 "k3s-${OS_TYPE}-template" \
      3>&1 1>&2 2>&3) || exit 0
    ;;&


  # ============================================================================
  # MODE 2: UPLOAD OVIRT
  # ============================================================================
  upload_ovirt)


    OVIRT_HOST=$($TUI --title "oVirt API" \
      --inputbox "Enter the oVirt Engine hostname:" 10 70 \
      3>&1 1>&2 2>&3) || exit 0

    OVIRT_USER=$($TUI --title " oVirt API Configuration" \
      --inputbox "\nEnter the oVirt username (e.g., admin@internal):" 11 65 "admin@internal" \
      3>&1 1>&2 2>&3) || exit 0

    OVIRT_PASS=$($TUI --title " oVirt API Configuration" \
      --passwordbox "\nEnter the oVirt Engine password:" 11 65 \
      3>&1 1>&2 2>&3) || exit 0
      

    if [[ -z "$OVIRT_PASS" ]]; then
      $TUI --title " Error " --msgbox "\nPassword cannot be empty!" 8 45
      exit 1
    fi


    OVIRT_URL="https://${OVIRT_HOST}/ovirt-engine/api"

    # --- API helper ---

    api_get() {
        local endpoint="$1"

        curl -k -sS -L \
            --user "$OVIRT_USER:$OVIRT_PASS" \
            -H "Accept: application/json" \
            -H "Version: 4" \
            "${OVIRT_URL}/${endpoint}"
    }

    # --- Get Storage Domains ---
    STORAGE_JSON=$(api_get "storagedomains") || exit 1

    STORAGE_MENU=()
    mapfile -t STORAGE_MENU < <(
      jq -r '
        .storage_domain[]?
        | .id, " \(.name)"
      ' <<< "$STORAGE_JSON"
    )

    if [ "${#STORAGE_MENU[@]}" -eq 0 ]; then
      $TUI --msgbox "No Storage Domains found." 8 55
      exit 1
    fi

    STORAGE_DOMAIN_ID=$($TUI \
      --title "Select Storage Domain" \
      --menu "Choose target Storage Domain:" 18 75 8 \
      "${STORAGE_MENU[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    STORAGE_DOMAIN_NAME=$(
      jq -r --arg id "$STORAGE_DOMAIN_ID" '
        .storage_domain[]
        | select(.id == $id)
        | .name
      ' <<< "$STORAGE_JSON"
    )

    # --- Get Clusters ---
    CLUSTER_JSON=$(api_get "clusters") || exit 1

    CLUSTER_MENU=()
    mapfile -t CLUSTER_MENU < <(
      jq -r '
        .cluster[]?
        | .id, " \(.name)"
      ' <<< "$CLUSTER_JSON"
    )

    if [ "${#CLUSTER_MENU[@]}" -eq 0 ]; then
      $TUI --msgbox "No Clusters found." 8 55
      exit 1
    fi

    CLUSTER_ID=$($TUI \
      --title "Select Cluster" \
      --menu "Choose target Cluster:" 18 75 8 \
      "${CLUSTER_MENU[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    CLUSTER_NAME=$(
      jq -r --arg id "$CLUSTER_ID" '
        .cluster[]
        | select(.id == $id)
        | .name
      ' <<< "$CLUSTER_JSON"
    )


    SUMMARY="Please review your UPLOAD configuration:\n\n"
    SUMMARY+="  Mode:           UPLOAD (Ansible)\n"
    SUMMARY+="  Target OS:      $OS_TYPE\n"
    SUMMARY+="  Image File:     .packer/build-${OS_TYPE}/output-${OS_TYPE}/${OS_TYPE}-base.qcow2\n"
    SUMMARY+="  Template Name:  ${TEMPLATE_NAME}\n"
    SUMMARY+="  oVirt URL:      $OVIRT_URL\n"
    SUMMARY+="  Username:       $OVIRT_USER\n"
    SUMMARY+="  Password:       ********\n"
    SUMMARY+="  Storage Domain: $STORAGE_DOMAIN_NAME\n"
    SUMMARY+="  Storage Domain ID: $STORAGE_DOMAIN_ID\n"
    SUMMARY+="  Cluster: $CLUSTER_NAME\n"
    SUMMARY+="  Cluster ID: $CLUSTER_ID\n\n"
    SUMMARY+="Proceed with uploading and registering the template?"

    $TUI --title " Summary " --yesno "$SUMMARY" 22 79 || exit 0

    clear
    echo "=================================================================="
    echo " [UPLOAD] Uploading image and registering Template via Ansible..."
    echo "=================================================================="

    TMP_VARS_FILE=$(mktemp "${PACKER_WORK_ROOT}/.tmp_vars_XXXXXX.yaml")
    REL_VARS_FILE="$(basename "$TMP_VARS_FILE")"

    chmod 600 "$TMP_VARS_FILE"
    cat > "$TMP_VARS_FILE" <<EOF
ovirt_url: "${OVIRT_URL}"
ovirt_user: "${OVIRT_USER}"
ovirt_password: "${OVIRT_PASS}"
ovirt_insecure: true
storage_domain_id: "${STORAGE_DOMAIN_ID}"
storage_domain_name: "${STORAGE_DOMAIN_NAME}"
cluster_id: "${CLUSTER_ID}"
cluster_name: "${CLUSTER_NAME}"
os_type: "${OS_TYPE}"
ovirt_os: "${OVIRT_OS}"
template_name: "${TEMPLATE_NAME}"
vm_memory: "4GiB"
vm_cpu_cores: 2
EOF
#cluster_name: "${CLUSTER_NAME}"
#cluster_id: "${CLUSTER_ID}"


    START_S=$(date +%s)
    printf '\t\t\t\t\t\t\t\033[1;37m---> Start: %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"

    if [ "$IN_DOCKER" = "false" ] && [ -f "./image.env" ]; then
        touch "${ROOT_DIR}/ansible.log"
        COMMON_DOCKER_ARGS=(
            --rm
            -it
            --network host
            --user "$(id -u):$(id -g)"
            -v /etc/passwd:/etc/passwd:ro
            -v /etc/group:/etc/group:ro
            -v /etc/localtime:/etc/localtime:ro
            -v /etc/timezone:/etc/timezone:ro
            -e HOME=/tmp
            -e ANSIBLE_LOCAL_TEMP=/tmp/.ansible/tmp
            -e ANSIBLE_REMOTE_TEMP=/tmp/.ansible/tmp
            -e ANSIBLE_ASYNC_DIR=/tmp/.ansible_async
            -v "${ROOT_DIR}:/code:ro"
            -v "${PACKER_WORK_ROOT}:/packer:ro"
        )
        docker run "${COMMON_DOCKER_ARGS[@]}" \
            -v "${ROOT_DIR}/ansible.log:/ansible.log:rw" \
            "$ANSIBLE_EE_IMAGE" \
            /bin/bash -c "
                mkdir -p /tmp/workspace &&
                cp -r /code/ansible /tmp/workspace/ansible &&
                cd /tmp/workspace/ansible &&
                ansible-playbook -i localhost, playbooks/packer/packer_ovirt.yaml \
                  -e \"target_os=${OS_TYPE}\" \
                  -e \"@/packer/${REL_VARS_FILE}\";
            " 2>&1 | tee ansible.log
    else
        ansible-playbook /app/playbooks/packer/packer_ovirt.yaml \
            -i localhost, \
            -e "target_os=${OS_TYPE}" \
            -e "@/packer/${REL_VARS_FILE}" \
            "${ANSIBLE_ARGS[@]}"
    fi
    
    END_S=$(date +%s)
    DURATION=$((END_S - START_S))
    MINUTES=$((DURATION / 60))
    SECONDS=$((DURATION % 60))
    printf '\t\t\t\t\t\t\t\033[1;37m---> Stop:  %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    printf '\t\t\t\t\t\t\t\033[1;37m---> Time: %sm %ss\033[0m\n' "$MINUTES" "$SECONDS"

    ;;


  # ============================================================================
  # MODE 2: UPLOAD VMWARE
  # ============================================================================
  upload_vmware)

    VCENTER_HOST=$($TUI --title "VMware vCenter API" \
      --inputbox "Enter the vCenter hostname:" 10 70 \
      3>&1 1>&2 2>&3) || exit 0

    VCENTER_USER=$($TUI --title " VMware vCenter Configuration" \
      --inputbox "\nEnter the vCenter username (e.g., administrator@vsphere.local):" 11 65 "administrator@vsphere.local" \
      3>&1 1>&2 2>&3) || exit 0

    VCENTER_PASS=$($TUI --title " VMware vCenter Configuration" \
      --passwordbox "\nEnter the vCenter password:" 11 65 \
      3>&1 1>&2 2>&3) || exit 0

    if [[ -z "$VCENTER_PASS" ]]; then
      $TUI --title " Error " --msgbox "\nPassword cannot be empty!" 8 45
      exit 1
    fi

    VCENTER_URL="https://${VCENTER_HOST}/api"

    # --- Authenticate and get vCenter session token ---
    VCENTER_SESSION=$(curl -k -sS -X POST \
      --user "$VCENTER_USER:$VCENTER_PASS" \
      "${VCENTER_URL}/session" | tr -d '"')

    if [[ -z "$VCENTER_SESSION" || "$VCENTER_SESSION" == *"error"* || "$VCENTER_SESSION" == *"{"* ]]; then
      $TUI --title " Error " --msgbox "\nFailed to authenticate to vCenter API!" 9 55
      exit 1
    fi

    # --- API helper ---
    vcenter_get() {
      local endpoint="$1"

      curl -k -sS -L \
        -H "vmware-api-session-id: $VCENTER_SESSION" \
        -H "Accept: application/json" \
        "${VCENTER_URL}/${endpoint}"
    }

    # --- Get Datacenters ---
    DC_JSON=$(vcenter_get "vcenter/datacenter") || exit 1

    DC_MENU=()
    mapfile -t DC_MENU < <(
      jq -r '
        .[]?
        | .datacenter, " \(.name)"
      ' <<< "$DC_JSON"
    )

    if [ "${#DC_MENU[@]}" -eq 0 ]; then
      $TUI --msgbox "No Datacenters found." 8 55
      exit 1
    fi

    DATACENTER_ID=$($TUI \
      --title "Select Datacenter" \
      --menu "Choose target Datacenter:" 18 75 8 \
      "${DC_MENU[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    DATACENTER_NAME=$(
      jq -r --arg id "$DATACENTER_ID" '
        .[]
        | select(.datacenter == $id)
        | .name
      ' <<< "$DC_JSON"
    )

    # --- Get Datastores (filtered by Datacenter) ---
    DATASTORE_JSON=$(vcenter_get "vcenter/datastore?datacenters=${DATACENTER_ID}") || exit 1

    DATASTORE_MENU=()
    mapfile -t DATASTORE_MENU < <(
      jq -r '
        .[]?
        | .datastore, " \(.name)"
      ' <<< "$DATASTORE_JSON"
    )

    if [ "${#DATASTORE_MENU[@]}" -eq 0 ]; then
      $TUI --msgbox "No Datastores found in Datacenter ${DATACENTER_NAME}." 8 60
      exit 1
    fi

    DATASTORE_ID=$($TUI \
      --title "Select Datastore" \
      --menu "Choose target Datastore:" 18 75 8 \
      "${DATASTORE_MENU[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    DATASTORE_NAME=$(
      jq -r --arg id "$DATASTORE_ID" '
        .[]
        | select(.datastore == $id)
        | .name
      ' <<< "$DATASTORE_JSON"
    )

    # --- Get Clusters (filtered by Datacenter) ---
    CLUSTER_JSON=$(vcenter_get "vcenter/cluster?datacenters=${DATACENTER_ID}") || exit 1

    CLUSTER_MENU=()
    mapfile -t CLUSTER_MENU < <(
      jq -r '
        .[]?
        | .cluster, " \(.name)"
      ' <<< "$CLUSTER_JSON"
    )

    if [ "${#CLUSTER_MENU[@]}" -eq 0 ]; then
      $TUI --msgbox "No Clusters found in Datacenter ${DATACENTER_NAME}." 8 60
      exit 1
    fi

    CLUSTER_ID=$($TUI \
      --title "Select Cluster" \
      --menu "Choose target Cluster:" 18 75 8 \
      "${CLUSTER_MENU[@]}" \
      3>&1 1>&2 2>&3) || exit 0

    CLUSTER_NAME=$(
      jq -r --arg id "$CLUSTER_ID" '
        .[]
        | select(.cluster == $id)
        | .name
      ' <<< "$CLUSTER_JSON"
    )

    VCENTER_TEMPLATE_PATH=$($TUI --title " vCenter Template Path" \
      --inputbox "\nEnter the vCenter Template Path:" 11 65 "Templates/K3s" \
      3>&1 1>&2 2>&3) || exit 0


    # --- Logout vCenter session ---
    curl -k -sS -X DELETE -H "vmware-api-session-id: $VCENTER_SESSION" "${VCENTER_URL}/session" >/dev/null 2>&1 || true

    SUMMARY="Please review your UPLOAD configuration:\n\n"
    SUMMARY+="  Mode:           UPLOAD VMware (Ansible)\n"
    SUMMARY+="  Target OS:      $OS_TYPE\n"
    SUMMARY+="  Image File:     .packer/build-${OS_TYPE}/output-${OS_TYPE}/${OS_TYPE}-vmware-base.qcow2\n"
    SUMMARY+="  Template Name:  ${TEMPLATE_NAME}\n"
    SUMMARY+="  Template Path:  ${VCENTER_TEMPLATE_PATH}\n"
    SUMMARY+="  vCenter Host:   $VCENTER_HOST\n"
    SUMMARY+="  Username:       $VCENTER_USER\n"
    SUMMARY+="  Password:       ********\n"
    SUMMARY+="  Datacenter:     $DATACENTER_NAME ($DATACENTER_ID)\n"
    SUMMARY+="  Datastore:      $DATASTORE_NAME ($DATASTORE_ID)\n"
    SUMMARY+="  Cluster:        $CLUSTER_NAME ($CLUSTER_ID)\n\n"
    SUMMARY+="Proceed with uploading and registering the template?"

    $TUI --title " Summary " --yesno "$SUMMARY" 23 79 || exit 0

    clear
    echo "=================================================================="
    echo " [UPLOAD] Uploading VMware image and registering Template..."
    echo "=================================================================="

    TMP_VARS_FILE=$(mktemp "${PACKER_WORK_ROOT}/.tmp_vars_XXXXXX.yaml")
    REL_VARS_FILE="$(basename "$TMP_VARS_FILE")"

    chmod 600 "$TMP_VARS_FILE"
    cat > "$TMP_VARS_FILE" <<EOF
vcenter_hostname: "${VCENTER_HOST}"
vcenter_username: "${VCENTER_USER}"
vcenter_password: "${VCENTER_PASS}"
vcenter_validate_certs: false
datacenter_id: "${DATACENTER_ID}"
datacenter_name: "${DATACENTER_NAME}"
datastore_id: "${DATASTORE_ID}"
datastore_name: "${DATASTORE_NAME}"
cluster_id: "${CLUSTER_ID}"
cluster_name: "${CLUSTER_NAME}"
os_type: "${OS_TYPE}"
vmware_os: "${VMWARE_OS}"
template_name: "${TEMPLATE_NAME}"
vcenter_template_path: "${VCENTER_TEMPLATE_PATH}"
vm_memory_mb: 4096
vm_cpu_cores: 2
EOF



    START_S=$(date +%s)
    printf '\t\t\t\t\t\t\t\033[1;37m---> Start: %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"

    if [ "$IN_DOCKER" = "false" ] && [ -f "./image.env" ]; then
        touch "${ROOT_DIR}/ansible.log"
        COMMON_DOCKER_ARGS=(
            --rm
            -it
            --network host
            --user "$(id -u):$(id -g)"
            -v /etc/passwd:/etc/passwd:ro
            -v /etc/group:/etc/group:ro
            -v /etc/localtime:/etc/localtime:ro
            -v /etc/timezone:/etc/timezone:ro
            -e HOME=/tmp
            -e ANSIBLE_LOCAL_TEMP=/tmp/.ansible/tmp
            -e ANSIBLE_REMOTE_TEMP=/tmp/.ansible/tmp
            -e ANSIBLE_ASYNC_DIR=/tmp/.ansible_async
            -v "${ROOT_DIR}:/code:ro"
            -v "${PACKER_WORK_ROOT}:/packer:ro"
        )
        docker run "${COMMON_DOCKER_ARGS[@]}" \
            -v "${ROOT_DIR}/ansible.log:/ansible.log:rw" \
            "$ANSIBLE_EE_IMAGE" \
            /bin/bash -c "
                mkdir -p /tmp/workspace &&
                cp -r /code/ansible /tmp/workspace/ansible &&
                cd /tmp/workspace/ansible &&
                ansible-playbook -i localhost, playbooks/packer/packer_vmware.yaml \
                  -e \"target_os=${OS_TYPE}\" \
                  -e \"@/packer/${REL_VARS_FILE}\";
            " 2>&1 | tee ansible.log
    else
        ansible-playbook /app/playbooks/packer/packer_vmware.yaml \
            -i localhost, \
            -e "target_os=${OS_TYPE}" \
            -e "@/packer/${REL_VARS_FILE}" \
            "${ANSIBLE_ARGS[@]}"
    fi
    
    END_S=$(date +%s)
    DURATION=$((END_S - START_S))
    MINUTES=$((DURATION / 60))
    SECONDS=$((DURATION % 60))
    printf '\t\t\t\t\t\t\t\033[1;37m---> Stop:  %s\033[0m\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    printf '\t\t\t\t\t\t\t\033[1;37m---> Time: %sm %ss\033[0m\n' "$MINUTES" "$SECONDS"


    ;;



esac
