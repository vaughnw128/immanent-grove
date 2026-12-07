# Talos and Kubernetes versions.

locals {
  # talos_os_version:  Installed Talos version. Changing it upgrades the nodes one at a time through chained nodes
  # with a proper drain prior to reboot
  talos_os_version = "v1.14.6"

  # kubernetes_version Changing it runs Talos's upgrade-k8s through talos_cluster. Each Talos minor
  # supports Kubernetes up to: 1.12 -> 1.35, 1.13 -> 1.36, 1.14 -> 1.37. Cilium must also support the k8s version.
  kubernetes_version = "v1.37.3"

  # talos_config_version: Config-generation the cluster was created with. Leave it alone on
  # upgrades, bumping it regenerates the machine configuration.

  # vvv don't edit!!
  talos_config_version = "v1.12.0"
  # ^^^ don't edit!!

  # Image Factory schematics, one per hardware profile. IDs come from POSTing the extension list to
  # https://factory.talos.dev/schematics, so the same list always yields the same ID.
  talos_schematics = {
    # iscsi-tools, nfsd, qemu-guest-agent
    base = {
      id       = "84f66f3fa52900a0234636ae1da07d5b356cce774673951af35866142158fce6"
      platform = "nocloud"
    }
    # base + i915, intel-ucode (Proxmox VM with the host iGPU passed through)
    intel-igpu = {
      id       = "689c1a0a7013f277aa9a5efc57288b66f11f41a1ba913f9d43d48cb0631fec43"
      platform = "nocloud"
    }
    # base + nvidia-open-gpu-kernel-modules-production, nvidia-container-toolkit-production
    # (Proxmox VM with an NVIDIA card passed through)
    nvidia = {
      id       = "37376de5d8a7e671254e4ee14101f1e566ff8c567d4120797ebe6e54f218aa2c"
      platform = "nocloud"
    }
  }

  talos_schematic = local.talos_schematics.base.id
  talos_installers = {
    for name, schematic in local.talos_schematics :
    name => "factory.talos.dev/${schematic.platform}-installer/${schematic.id}:${local.talos_os_version}"
  }
}
