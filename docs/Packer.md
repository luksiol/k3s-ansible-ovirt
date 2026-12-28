## Packer
It's recommended to prepare own images and create minimum dedicated filesystem /var/ to prevent disk space from filling up including root reservation by containers, then we can use standard interface mapping like net.ifnames=0 by default

Prepared packer script to build custom image for Ovirt/Vmware. Images from packer has UEFI boot, 10GB / (rootfs), and rest space for /var

__Packer__ script is prepared for build on local machine with Qemu, upload and create template on ovirt. This is interactive whiptail script.

Two options for run this

# First option
Just clone repo and invoke (this will start TUI interface): 
```
./packer.sh
```

# Second option
Built on a local Linux box, whiptail is used for the interactive menu.

```
mkdir -p .packer
docker run --rm -it --user $(id -u):$(id -g) \
--network host \
--group-add $(stat -c '%g' /dev/kvm) \
-v /etc/hosts:/etc/hosts:ro \
-v /etc/passwd:/etc/passwd:ro \
-v /etc/group:/etc/group:ro \
-v $(pwd)/.packer:/packer:rw \
--device=/dev/kvm \
ghcr.io/luksiol/k3s-ansible-ovirt:<version> \
--packer
```

