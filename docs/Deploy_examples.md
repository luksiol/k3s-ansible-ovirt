## Deploy examples

All examples has /etc/hosts as I testing it with static entries in my own /etc/hosts. VIPs are always used even one node, this is for possiblity expand cluster for another nodes. Always deploy vip for api and vip for workload. All options are in [example config](Config.md#example-config)

Check example_deploys directory, not all examples were tested well.

### Deploy minimal K3s with api VIP
```
cd example_deploys/minimal-ovirt
docker run --rm \
-v /etc/hosts:/etc/hosts:ro \
--env-file .env \
-v $(pwd):/deploy:ro \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml
```

### Destroy minimal K3s with api VIP
```
cd example_deploys/minimal-ovirt
docker run --rm \
-v /etc/hosts:/etc/hosts:ro \
--env-file .env \
-v $(pwd):/deploy:ro \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml --tags=destroy
```

### Deploy minimal six node cluster
Without ipam, cache Helm repos (for idempotency) and use Ansible navigator. If running from localbox we have to pass local /etc/passwd for openssh and run with --user otherwise helm directory will have root owner. Cluster will be deployed with example apps from flux public repo and custom local secret in eso / gateway.
```
cd example_deploys/minimal-cluster-ovirt
mkdir -p "$(pwd)"/.helm
docker run --rm -it --user $(id -u):$(id -g) \
--env-file .env \
-v /etc/hosts:/etc/hosts:ro \
-v /etc/passwd:/etc/passwd:ro \
-v /etc/group:/etc/group:ro \
-v $(pwd):/deploy:ro \
-v $(pwd)/.helm:/tmp/.helm:rw \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml
```

### Destroy environment and run with ansible navigtator
```
cd example_deploys/minimal-cluster-ovirt
docker run --rm -it \
--env-file .env \
-v /etc/hosts:/etc/hosts:ro \
-v $(pwd):/deploy:ro \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml --tags destroy --navigator
```

### Deploy minimal six node cluster with ovirt PVC
Ovirt PVC as default StorageClass and internal NFS for multipod write, and sample apps from public flux repo. After deploy just set /etc/hosts apps.internal with workload_vip
```
cd example_deploys/minimal-cluster-ovirt-pvc
mkdir -p "$(pwd)"/.helm
docker run --rm -it --user $(id -u):$(id -g) \
--env-file .env \
-v /etc/hosts:/etc/hosts:ro \
-v /etc/passwd:/etc/passwd:ro \
-v /etc/group:/etc/group:ro \
-v $(pwd):/deploy:ro \
-v $(pwd)/.helm:/tmp/.helm:rw \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml
```

### Deploy minimal six node cluster with ovirt PVC and NFS
Ovirt PVC, and NFS as separate VM as default StorageClass for multipod-write. After deploy just set /etc/hosts apps.internal with workload_vip
```
cd example_deploys/minimal-cluster-ovirt-pvc-and-nfs
mkdir -p "$(pwd)"/.helm
docker run --rm -it --user $(id -u):$(id -g) \
--env-file .env \
-v /etc/hosts:/etc/hosts:ro \
-v /etc/passwd:/etc/passwd:ro \
-v /etc/group:/etc/group:ro \
-v $(pwd):/deploy:ro \
-v $(pwd)/.helm:/tmp/.helm:rw \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
deploy.yaml
```

