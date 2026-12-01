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
      memory       = 26 # PCI passthrough pins all guest RAM; atuan has 31 GiB
      disk         = 100
      schematic    = "intel-igpu"
      pci_mapping  = "atuan-igpu"
    }
  ]

  # The four nodes above are upgraded one at a time in a fixed chain (see main.tf). Any other node
  # added to the list is a worker upgraded after them, for example a GPU worker on a new Proxmox host:
  # {
  #   name         = "worker-gpu-1"
  #   pve_node     = "<proxmox host>"
  #   controlplane = false
  #   ip           = "10.0.0.54"
  #   cpu          = 8
  #   memory       = 32
  #   disk         = 200
  #   schematic    = "nvidia"
  #   pci_mapping  = "<host>-gpu"
  # }
}
