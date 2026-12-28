
#cloud-config
autoinstall:
  version: 1

  locale: en_US.UTF-8

  keyboard:
    layout: us

  timezone: UTC

  network:
    version: 2
    ethernets:
      eth0:
        dhcp4: true

  identity:
    hostname: ubuntu-template
    username: ubuntu
    password: "$6$D0giehCHH25fqFhd$q6cnm7AcdVOzZfaLoQ6ppVczM84/EejJqBzUcl4wIoJKdluPGv1esVT4yKn27fRLX7z4I0IuzSZYvvLwvSKy01"

  ssh:
    install-server: true
    allow-pw: true

  storage:
    config:
      # GPT / UEFI disk
      - type: disk
        id: disk-sda
        ptable: gpt
        wipe: superblock

      # EFI partition
      - type: partition
        id: part-efi
        device: disk-sda
        size: 600M
        flag: boot
        grub_device: true

      - type: format
        id: format-efi
        volume: part-efi
        fstype: fat32

      - type: mount
        id: mount-efi
        device: format-efi
        path: /boot/efi

      # Boot partition
      - type: partition
        id: part-boot
        device: disk-sda
        size: 1G

      - type: format
        id: format-boot
        volume: part-boot
        fstype: ext4

      - type: mount
        id: mount-boot
        device: format-boot
        path: /boot

      # LVM physical partition
      - type: partition
        id: part-lvm
        device: disk-sda
        size: -1

      # Volume Group
      - type: lvm_volgroup
        id: vg-sys
        name: vg_sys
        devices:
          - part-lvm

      # Root Logical Volume
      - type: lvm_partition
        id: lv-root
        name: lv_root
        volgroup: vg-sys
        size: ${root_lv_size}

      - type: format
        id: format-root
        volume: lv-root
        fstype: ext4

      - type: mount
        id: mount-root
        device: format-root
        path: /

      # Var Logical Volume - remaining space
      - type: lvm_partition
        id: lv-var
        name: lv_var
        volgroup: vg-sys
        size: -1

      - type: format
        id: format-var
        volume: lv-var
        fstype: ext4

      - type: mount
        id: mount-var
        device: format-var
        path: /var

  packages:
    - cloud-init
    - cloud-guest-utils
%{ if target_platform == "ovirt" ~}
    - qemu-guest-agent
%{ endif ~}
%{ if target_platform == "vmware" ~}
    - open-vm-tools
%{ endif ~}

  late-commands:
    # Enable QEMU Guest Agent
%{ if target_platform == "ovirt" ~}
    # Enable QEMU Guest Agent
    - curtin in-target --target=/target -- systemctl enable qemu-guest-agent
%{ endif ~}
%{ if target_platform == "vmware" ~}
    # Enable Open VM Tools
    - curtin in-target --target=/target -- systemctl enable open-vm-tools
%{ endif ~}

    # Disable predictable network interface names
    - sed -i 's/^GRUB_CMDLINE_LINUX=.*/GRUB_CMDLINE_LINUX="net.ifnames=0 biosdevname=0"/' /target/etc/default/grub
    - curtin in-target --target=/target -- update-grub

    # Passwordless sudo for Packer
    - "echo 'ubuntu ALL=(ALL) NOPASSWD:ALL' > /target/etc/sudoers.d/99-packer && chmod 0440 /target/etc/sudoers.d/99-packer"
