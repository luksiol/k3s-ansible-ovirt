

packer {
  required_plugins {
    qemu = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

variable "target_platform" {
  type        = string
  default     = "ovirt"
  description = "Target platform: ovirt or vmware"

  validation {
    condition     = contains(["ovirt", "vmware"], var.target_platform)
    error_message = "Aerror target_platform: 'ovirt' or 'vmware'."
  }
}


variable "iso_url" {
  type    = string
  default = "https://releases.ubuntu.com/26.04/ubuntu-26.04-live-server-amd64.iso"
}


variable "iso_checksum" {
  type    = string
  default = "dec49008a71f6098d0bcfc822021f4d042d5f2db279e4d75bdd981304f1ca5d9"
}


variable "disk_size" {
  type    = string
  default = "30G"
}

variable "root_lv_size" {
  type    = string
  default = "10G"
}


source "qemu" "ubuntu26" {
  iso_url           = var.iso_url
  iso_checksum      = var.iso_checksum
  output_directory  = "output-ubuntu26-${var.target_platform}"
  vm_name           = "ubuntu26-${var.target_platform}-base.qcow2"
  disk_size         = var.disk_size
  format            = "qcow2"
  accelerator       = "kvm"
  cpu_model         = "host"
  memory            = 4096
  cpus              = 2
  headless          = true
  #http_directory    = "http"
  boot_wait         = "5s"
  efi_firmware_code = "/usr/share/OVMF/OVMF_CODE.fd"
  efi_firmware_vars = "x86_64_VARS.fd"

  http_content = {
    "/meta-data" = file("${path.root}/http/meta-data")
    "/user-data" = templatefile("${path.root}/http/user-data.pkrtpl.hcl", {
      target_platform = var.target_platform
      root_lv_size   = var.root_lv_size
    })
  }

  boot_command = [
    "e<wait>",
    "<down><down><down><end><left><left><left><left><left>",
    " autoinstall ds=nocloud-net\\;s=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ net.ifnames=0 biosdevname=0",
    "<f10>"
  ]

  ssh_username     = "ubuntu"
  ssh_password     = "PackerTemp123!"
  ssh_timeout      = "25m"
  shutdown_command = "echo 'PackerTemp123!' | sudo -S shutdown -P now"
}

build {
  sources = ["source.qemu.ubuntu26"]

  provisioner "shell" {
    execute_command = "echo 'PackerTemp123!' | {{.Vars}} sudo -S bash '{{.Path}}'"
    inline = [
      "if [ '${var.target_platform}' = 'vmware' ]; then dracut --force --regenerate-all --add-drivers 'vmw_pvscsi mptspi mptsas nvme vmxnet3 vmw_balloon vmw_vmci vsock' --omit-drivers 'virtio_blk virtio_scsi virtio_net virtio_pci'; fi",
      "rm -rf /etc/cloud/cloud.cfg.d/99-installer.cfg /etc/cloud/cloud.cfg.d/subiquity-disable-cloudinit-networking.cfg",
      "rm -f /etc/netplan/00-installer-config.yaml",
      "cloud-init clean --logs --seed",
      "apt-get autoremove -y && apt-get clean",
      "rm -rf /var/lib/apt/lists/* /var/lib/apt/periodic/* /var/cache/apt/*.bin /etc/ssh/ssh_host_*",
      "touch -d '1970-01-01' /var/lib/apt/lists",
      "truncate -s 0 /etc/machine-id",
      "passwd -l root"
    ]
  }

  post-processor "shell-local" {
    inline = [
      <<-EOF
      if [ "${var.target_platform}" = "vmware" ]; then
        OUT_DIR="output-ubuntu26-${var.target_platform}"
        BASE_NAME="ubuntu26-${var.target_platform}-base"
        echo "Converting $${BASE_NAME}.qcow2 to streamOptimized VMDK..."
        qemu-img convert -f qcow2 -O vmdk -o subformat=streamOptimized \
          "$${OUT_DIR}/$${BASE_NAME}.qcow2" \
          "$${OUT_DIR}/$${BASE_NAME}.vmdk"
        rm -f "$${OUT_DIR}/$${BASE_NAME}.qcow2"
      fi
      EOF
    ]
  }

}