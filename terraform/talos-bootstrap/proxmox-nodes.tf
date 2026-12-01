# Proxmox VMs for the Talos nodes. Talos and Kubernetes versions live in talos-versions.tf.

locals {
  # Disk image a new VM boots from. Only used when a VM is created, and does not need to be updated.
  talos_boot_image = "https://factory.talos.dev/image/${local.talos_schematic}/v1.12.7/nocloud-amd64.raw.zst"

  nodes = [
    {
      name         = "controlplane-1"
      pve_node     = "havnor"
      controlplane = true
      ip           = "10.0.0.50"
      cpu          = 4
      memory       = 16
      disk         = 100
      schematic    = "base"
      pci_mapping  = null
    },
    {
      name         = "controlplane-2"
      pve_node     = "selidor"
      controlplane = true
      ip           = "10.0.0.51"
      cpu          = 4
      memory       = 16
      disk         = 100
      schematic    = "base"
      pci_mapping  = null
    },
    {
      name         = "controlplane-3"
      pve_node     = "gont"
      controlplane = true
      ip           = "10.0.0.52"
      cpu          = 4
      memory       = 16
      disk         = 100
      schematic    = "base"
      pci_mapping  = null
    },
    {
      name         = "worker-1"
      pve_node     = "atuan"
      controlplane = false
      ip           = "10.0.0.53"
      cpu          = 12
      memory       = 32
      disk         = 100
      schematic    = "intel-igpu"
      pci_mapping  = "atuan-igpu"
    }
  ]

  # Bare metal Talos nodes, outside Proxmox. Boot them from the matching schematic's metal ISO
  # (https://factory.talos.dev/image/<schematic id>/<talos version>/metal-amd64.iso) and give them a
  # DHCP reservation, then add an entry here, for example:
  # {
  #   name         = "gpu-1"
  #   ip           = "10.0.0.54"
  #   install_disk = "/dev/nvme0n1"
  #   schematic    = "nvidia"
  # }
  metal_nodes = []
}
