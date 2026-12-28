ARG ANSIBLE_EE_IMAGE
ARG PACKER_IMAGE

FROM ${PACKER_IMAGE} AS packer_source
FROM ${ANSIBLE_EE_IMAGE}

ARG PACKER_IMAGE

COPY --from=packer_source /bin/packer /usr/local/bin/packer


RUN curl -fsSL https://download.docker.com/linux/centos/docker-ce.repo \
    -o /etc/yum.repos.d/docker-ce.repo && \
    microdnf install -y \
        newt \
        docker-ce-cli \
        qemu-kvm \
        qemu-img \
        util-linux \
        edk2-ovmf && \
    ln -s /usr/libexec/qemu-kvm /usr/local/bin/qemu-system-x86_64 && \
    ln -s /usr/share/edk2/ovmf/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd && \
    microdnf clean all

ENV PACKER_PLUGIN_PATH=/usr/local/share/packer/plugins
RUN mkdir -p "${PACKER_PLUGIN_PATH}" && \
    packer plugins install github.com/hashicorp/qemu && \
    chmod -R a+rX "${PACKER_PLUGIN_PATH}"    

# Settings for non-root execution (GitLab CI compatible)
ENV HOME=/tmp \
    PACKER_IMAGE=${PACKER_IMAGE} \
    ANSIBLE_FORCE_COLOR=true \
    ANSIBLE_LOCAL_TEMP=/tmp/.ansible/tmp \
    ANSIBLE_REMOTE_TEMP=/tmp/.ansible/tmp \
    ANSIBLE_ASYNC_DIR=/tmp/.ansible_async \
    HELM_CACHE_HOME=/tmp/.helm/cache \
    HELM_CONFIG_HOME=/tmp/.helm/config \
    HELM_LOCAL_CHARTS=/tmp/.helm/local_charts

WORKDIR /app

# Copy repository code into the image
COPY ansible/ /app/
COPY profiles/ /app/profiles/
COPY packer/ /app/packer/
COPY scripts/ /app/scripts/
COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh
COPY --chmod=755 packer.sh /usr/local/bin/packer.sh

RUN chmod -R a+rX /app && \
    chmod +x /app/scripts/generate_ansible_inventory.py


    
# Directory where GitLab CI mounts the repository containing environment configs (deploy_config.yaml)
WORKDIR /deploy

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

