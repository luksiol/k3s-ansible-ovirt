lang en_US.UTF-8
keyboard us
timezone UTC --utc

network --bootproto=dhcp --device=link --activate

rootpw --plaintext PackerTemp123!

firewall --disabled
selinux --disabled

# Oracle Linux 10 repositories
url --url="https://yum.oracle.com/repo/OracleLinux/OL10/baseos/latest/x86_64/"
repo --name="ol10_AppStream" --baseurl="https://yum.oracle.com/repo/OracleLinux/OL10/appstream/x86_64/"
repo --name="ol10_UEKR8" --baseurl="https://yum.oracle.com/repo/OracleLinux/OL10/UEKR8/x86_64/"

# Bootloader configuration
bootloader --location=mbr --append="net.ifnames=0 biosdevname=0"

# Custom LVM partitioning layout (UEFI, ext4, no swap)
zerombr
clearpart --all --initlabel
part /boot/efi --fstype="efi"  --size=600 --fsoptions="umask=0077,shortname=winnt"
part /boot     --fstype="ext4" --size=1024
part pv.01     --size=1 --grow
volgroup vg_sys pv.01

logvol /    --fstype="ext4" --name=lv_root --vgname=vg_sys --size=${root_lv_size_mb}
logvol /var --fstype="ext4" --name=lv_var  --vgname=vg_sys --size=1 --grow

%addon com_redhat_kdump --disable
%end

%packages
@^minimal-environment
kernel-uek
cloud-init
cloud-utils-growpart
%{ if target_platform == "ovirt" ~}
qemu-guest-agent
%{ endif ~}
%{ if target_platform == "vmware" ~}
open-vm-tools
%{ endif ~}
%end

%post
%{ if target_platform == "ovirt" ~}
systemctl enable qemu-guest-agent cloud-init
%{ endif ~}
%{ if target_platform == "vmware" ~}
systemctl enable open-vm-tools cloud-init
%{ endif ~}
echo "PermitRootLogin yes" > /etc/ssh/sshd_config.d/99-packer.conf
UEK_KERNEL=$(grubby --info=ALL | grep -B 1 'vmlinuz.*uek' | grep '^kernel=' | head -n1 | cut -d= -f2-)
if [ -n "$UEK_KERNEL" ]; then
    grubby --set-default="$UEK_KERNEL"
else
    echo "ERROR: UEK kernel not found in GRUB entries"
fi
%end

reboot