locals {
  name            = "immanent-grove"
  default_gateway = "10.0.0.1"
}

# #### Proxmox VM base setup ####

# Nocloud image must exist on all nodes of the proxmox cluster

resource "proxmox_virtual_environment_download_file" "talos_nocloud_image" {
  for_each     = { for node in local.nodes : node.pve_node => node }
  content_type = "iso"
  datastore_id = "local"
  node_name    = each.key

  file_name               = "talos-nocloud-amd64.img"
  url                     = local.talos_boot_image
  decompression_algorithm = "zst"
  overwrite               = false
}

resource "proxmox_virtual_environment_vm" "talos_vm" {
  for_each    = { for node in local.nodes : node.name => node }
  name        = "talos-${each.key}"
  description = "Managed by Terraform"
  tags        = ["terraform", "talos"]
  node_name   = each.value.pve_node
  on_boot     = true

  reboot_after_update = true

  cpu {
    cores = each.value.cpu
    type  = "x86-64-v3" # all hosts (N100, N150, i9-12900HK) support it; images now require it
  }

  memory {
    dedicated = each.value.memory * 1024
  }

  machine = each.value.pci_mapping != null ? "q35" : null

  dynamic "hostpci" {
    for_each = each.value.pci_mapping != null ? [each.value.pci_mapping] : []
    content {
      device  = "hostpci0"
      mapping = hostpci.value
      pcie    = true
      rombar  = true
    }
  }

  agent {
    enabled = true
  }

  network_device {
    bridge = "vmbr0"
  }

  disk {
    datastore_id = "local-lvm"
    file_id      = proxmox_virtual_environment_download_file.talos_nocloud_image[each.value.pve_node].id
    file_format  = "raw"
    interface    = "virtio0"
    size         = each.value.disk
  }

  operating_system {
    type = "l26" # Linux Kernel 2.6 - 5.X.
  }

  initialization {
    datastore_id = "local-lvm"
    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = local.default_gateway
      }
    }
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      network_device,
      disk[0].file_id,
    ]
  }
}

# #### Talos Cluster Setup ####

resource "talos_machine_secrets" "machine_secrets" {

  lifecycle {
    prevent_destroy = true
    ignore_changes  = all
  }

}

locals {
  cluster_endpoint_ip      = "cluster.internal.vw-ops.net"
  cluster_controlplane_ips = [for node in local.nodes : node.ip if node.controlplane == true]
}

data "talos_client_configuration" "talosconfig" {
  cluster_name         = local.name
  client_configuration = talos_machine_secrets.machine_secrets.client_configuration
  endpoints            = local.cluster_controlplane_ips
}

data "talos_machine_configuration" "machineconfig" {
  for_each           = local.all_talos_nodes
  cluster_name       = local.name
  cluster_endpoint   = "https://${local.cluster_endpoint_ip}:6443"
  machine_type       = each.value.controlplane == true ? "controlplane" : "worker"
  machine_secrets    = talos_machine_secrets.machine_secrets.machine_secrets
  talos_version      = local.talos_config_version
  kubernetes_version = local.kubernetes_version
  config_patches = concat(
    local.shared_machine_config,
    each.value.controlplane == true ? local.controlplane_machine_config : [],
    local.schematic_machine_config[each.value.schematic],
    [
      yamlencode({
        machine = {
          install = merge(
            {
              image = local.talos_installers[each.value.schematic]
            },
            each.value.install_disk != null ? { disk = each.value.install_disk } : {},
          )
        }
      })
    ],
  )
}

locals {
  talos_nodes = { for node in local.nodes : node.name => node }

  metal_talos_nodes = {
    for node in local.metal_nodes : node.name => merge(node, {
      controlplane = false
    })
  }

  all_talos_nodes = merge(
    { for name, node in local.talos_nodes : name => merge(node, { install_disk = null }) },
    local.metal_talos_nodes,
  )
}

# Kubeconfig for draining nodes during OS upgrades
ephemeral "talos_cluster_kubeconfig" "drain" {
  cluster_name    = local.name
  endpoint        = "https://${local.cluster_endpoint_ip}:6443"
  machine_secrets = talos_machine_secrets.machine_secrets.machine_secrets
  crt_ttl         = "24h"
}

# Chained talos machines such that upgrades reboot one at a time, with the controlplanes first and then the workers.
resource "talos_machine" "controlplane_1" {
  depends_on                      = [proxmox_virtual_environment_vm.talos_vm]
  node                            = local.talos_nodes["controlplane-1"].ip
  client_configuration            = talos_machine_secrets.machine_secrets.client_configuration
  machine_configuration           = data.talos_machine_configuration.machineconfig["controlplane-1"].machine_configuration
  kubeconfig_wo                   = ephemeral.talos_cluster_kubeconfig.drain.kubeconfig_raw
  image                           = local.talos_installers[local.talos_nodes["controlplane-1"].schematic]
  drain_on_upgrade                = true
  ignore_kubernetes_upgrade_drift = true

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

resource "talos_machine" "controlplane_2" {
  depends_on                      = [talos_machine.controlplane_1]
  node                            = local.talos_nodes["controlplane-2"].ip
  client_configuration            = talos_machine_secrets.machine_secrets.client_configuration
  machine_configuration           = data.talos_machine_configuration.machineconfig["controlplane-2"].machine_configuration
  kubeconfig_wo                   = ephemeral.talos_cluster_kubeconfig.drain.kubeconfig_raw
  image                           = local.talos_installers[local.talos_nodes["controlplane-2"].schematic]
  drain_on_upgrade                = true
  ignore_kubernetes_upgrade_drift = true

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

resource "talos_machine" "controlplane_3" {
  depends_on                      = [talos_machine.controlplane_2]
  node                            = local.talos_nodes["controlplane-3"].ip
  client_configuration            = talos_machine_secrets.machine_secrets.client_configuration
  machine_configuration           = data.talos_machine_configuration.machineconfig["controlplane-3"].machine_configuration
  kubeconfig_wo                   = ephemeral.talos_cluster_kubeconfig.drain.kubeconfig_raw
  image                           = local.talos_installers[local.talos_nodes["controlplane-3"].schematic]
  drain_on_upgrade                = true
  ignore_kubernetes_upgrade_drift = true

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

resource "talos_machine" "worker_1" {
  depends_on                      = [talos_machine.controlplane_3]
  node                            = local.talos_nodes["worker-1"].ip
  client_configuration            = talos_machine_secrets.machine_secrets.client_configuration
  machine_configuration           = data.talos_machine_configuration.machineconfig["worker-1"].machine_configuration
  kubeconfig_wo                   = ephemeral.talos_cluster_kubeconfig.drain.kubeconfig_raw
  image                           = local.talos_installers[local.talos_nodes["worker-1"].schematic]
  drain_on_upgrade                = true
  ignore_kubernetes_upgrade_drift = true

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

# Bare metal workers, upgraded after the Proxmox nodes
resource "talos_machine" "metal" {
  for_each                        = local.metal_talos_nodes
  depends_on                      = [talos_machine.worker_1]
  node                            = each.value.ip
  client_configuration            = talos_machine_secrets.machine_secrets.client_configuration
  machine_configuration           = data.talos_machine_configuration.machineconfig[each.key].machine_configuration
  kubeconfig_wo                   = ephemeral.talos_cluster_kubeconfig.drain.kubeconfig_raw
  image                           = local.talos_installers[each.value.schematic]
  drain_on_upgrade                = true
  ignore_kubernetes_upgrade_drift = true

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

# Bootstraps etcd (a no-op on this already-bootstrapped cluster)
resource "talos_cluster" "cluster" {
  depends_on = [
    talos_machine.controlplane_1,
    talos_machine.controlplane_2,
    talos_machine.controlplane_3,
    talos_machine.worker_1,
    talos_machine.metal,
  ]
  node                 = local.cluster_controlplane_ips[0]
  control_plane_nodes  = local.cluster_controlplane_ips
  client_configuration = talos_machine_secrets.machine_secrets.client_configuration
  kubernetes_version   = local.kubernetes_version

  timeouts = {
    create = "30m"
    update = "60m"
  }
}

resource "talos_cluster_kubeconfig" "kubeconfig" {
  depends_on           = [talos_cluster.cluster]
  client_configuration = talos_machine_secrets.machine_secrets.client_configuration
  node                 = local.cluster_controlplane_ips[0]
}

output "kubeconfig" {
  value     = talos_cluster_kubeconfig.kubeconfig
  sensitive = true
}

output "talosconfig" {
  value     = data.talos_client_configuration.talosconfig
  sensitive = true
}

output "machine_config_inputs" {
  value = {
    for name, node in local.all_talos_nodes :
    name => {
      node   = node.ip
      config = data.talos_machine_configuration.machineconfig[name].machine_configuration
    }
  }
  sensitive = true
}
