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
  default = "https://yum.oracle.com/ISOS/OracleLinux/OL10/u3/x86_64/OracleLinux-R10-U3-x86_64-boot-uek.iso"
}

variable "iso_checksum" {
  type    = string
  default = "c219a63470d7de62b6cbeb2073957de7f8bc73098d1d6996ee8efbaebe6be628"
}

variable "disk_size" {
  type    = string
  default = "30G"
}


variable "root_lv_size" {
  type    = string
  default = "10G"
}


source "qemu" "ol10" {
  iso_url          = var.iso_url
  iso_checksum     = var.iso_checksum
  output_directory = "output-ol10-uek-${var.target_platform}"
  vm_name          = "ol10-uek-${var.target_platform}-base.qcow2"
  disk_size        = var.disk_size
  format           = "qcow2"
  accelerator      = "kvm"
  cpu_model   = "host"
  memory           = 4096
  cpus             = 2
  headless         = true
  boot_wait        = "5s"
  efi_firmware_code = "/usr/share/OVMF/OVMF_CODE.fd"
  efi_firmware_vars = "x86_64_VARS.fd"  
 
  http_content = {
    "/ks.cfg" = templatefile("${path.root}/http/ks.cfg.pkrtpl.hcl", {
      target_platform = var.target_platform
      root_lv_size_mb = regex_replace(upper(var.root_lv_size), "[GB]", "") * 1024
    })
  }

  boot_command     = ["<up><wait>", "e", "<down><down><end>", " inst.cmdline inst.text inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg net.ifnames=0 biosdevname=0<f10>"]
  ssh_username     = "root"
  ssh_password     = "PackerTemp123!"
  ssh_timeout      = "25m"
  shutdown_command = "shutdown -P now"
}

build {
  sources = ["source.qemu.ol10"]

  # Sysprep cleanup before sealing the template
  provisioner "shell" {
    inline = [
      "if [ '${var.target_platform}' = 'vmware' ]; then dracut --force --regenerate-all --add-drivers 'vmw_pvscsi mptspi mptsas nvme vmxnet3 vmw_balloon vmw_vmci vsock' --omit-drivers 'virtio_blk virtio_scsi virtio_net virtio_pci'; fi",
      "dnf clean all",
      "rm -rf /var/cache/dnf/* /etc/ssh/ssh_host_* /etc/ssh/sshd_config.d/99-packer.conf",
      "rm -f /etc/NetworkManager/system-connections/*.nmconnection",
      "truncate -s 0 /etc/machine-id",
      "cloud-init clean --logs --seed",
      "passwd -l root"
    ]
  }

  post-processor "shell-local" {
    inline = [
      <<-EOF
      if [ "${var.target_platform}" = "vmware" ]; then
        OUT_DIR="output-ol10-uek-${var.target_platform}"
        BASE_NAME="ol10-uek-${var.target_platform}-base"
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
