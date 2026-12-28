## Template prepare

* [Packer](Packer.md#packer-ovirt)
* [Ovirt VM prepare](Templates.md#ovirt-vm-prepare)
* [VMWare VM prepare](Templates.md#vmware-vm-prepare)
* [Prepare own templates](Templates.md#prepare-own-templates)

For Ovirt script ./packer.sh was prepared. Here: [Packer](Packer.md#packer-ovirt) more info

### Ovirt VM prepare
* __Oracle Linux 9__: go to https://yum.oracle.com/oracle-linux-templates.html, download OL9, import ova VM or qcow2,  create VM,  On my old version OLVM, ova doesn't work, created VM and and template from qcow2
* __Ubuntu 26__: go to https://cloud-images.ubuntu.com/resolute/current/, download img Qcow2, upload, create VM
* On created VM: __Remove from VM all network interfaces__, Attach new disk qcow2 as OS or __Check disk as bootable__ after attach *(automatic extend filesystem works by searching disk with bootable option)*
* Make template
* Prepare account in Ovirt, or use admin@internal for tests


### VMWare VM prepare
* __Oracle Linux 10__: Oracle doesn't provide native vmdk for VMware so we have prepare by own image
    * Download OracleLinux-R10-U2-x86_64-boot-uek.iso
    * Create and attach iso in VMware, for tests I've selected Thin Provision storage and 7GiB space. No swap, with root access without ssh access. Minimal install.
    * dnf install -y cloud-init cloud-utils-growpart
    * dnf clean all
    * systemctl enable cloud-init
    * truncate -s 0 /etc/machine-id
    * usermod -p '*' root
    * shutdown VM, remove CD drive
* __Ubuntu 26__: go to https://cloud-images.ubuntu.com/resolute/current/, import OVA into VMware. Change Hardware Version to minimum 13 if using CSI.
* On created VM: __Remove from VM all network interfaces__, OS disk should be at SCSI 0:0 *(automatic extend filesystem works by resize disk at SCSI 0:0)*
* Make template
* Prepare account in Vmware, or use Administrator@vsphere.local for tests


### Prepare own templates
It's recommended to prepare own images and create minimum dedicated filesystem **/var/** to prevent disk space from filling up including root reservation by containers, then we can use standard interface mapping like net.ifnames=0. 
* __Oracle Linux 10__:
    * Download OracleLinux-R10-U2-x86_64-boot-uek.iso
    * Create and attach iso in VMware, for tests I've selected Thin Provision storage and 7GiB space. No swap, with root access without ssh access. Minimal install.
    * Remove swap
    * Change rootfs size for what you need, and add __/var__ filesystem
    * Reboot and setup (make sure that __Linux LVM__ is on at last partition and can grow)
        * grubby --update-kernel=ALL --args="net.ifnames=0 biosdevname=0"  (if you want ethX)
        * dnf install -y cloud-init cloud-utils-growpart kernel-uek-modules-extra-netfilter
        * dnf clean all
        * cloud-init clean --logs --seed
        * rm -f /etc/ssh/ssh_host_*
        * systemctl enable cloud-init
        * truncate -s 0 /etc/machine-id
        * usermod -p '*' root
        * dracut -f --regenerate-all
        * shutdown VM, remove CD drive, remove NIC, make template
* __Ubuntu 26__:
    * Download Ubuntu 26 Server iso
    * Select Ubuntu Server not minimized
    * Select sda, select use as BootDevice
    * Add GPT /boot partition 
    * Add GPT partition - leave unformatted
    * Create volume group using parition 3
    * Create logical volume / - root fs
    * Create logical volume /var
    * Ubuntu needs create account...
    * Select install OpenSSH Server, install reboot
    * Log as user change root passwd  logout, log as root
        * usedel -r username
        * apt-get update
        * apt install cloud-init cloud-guest-utils
        * apt purge -y snapd && apt autoremove --purge -y
        * apt clean
        * vi /etc/defaul/grub *GRUB_CMDLINE_LINUX="net.ifnames=0 biosdevname=0"*  (if you want ethX)
        * update-grub
        * cloud-init clean --logs --seed
        * rm -f /etc/ssh/ssh_host_*
        * systemctl enable cloud-init
        * truncate -s 0 /etc/machine-id
        * usermod -p '*' root
        * dracut -f --regenerate-all
        * shutdown VM, remove CD drive, remove NIC, make template
