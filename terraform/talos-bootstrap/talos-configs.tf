# Talos configs to be used in cluster.tf

locals {
  log_intake = "tcp://10.0.10.20:6051/"

  shared_machine_config = [
    yamlencode({
      cluster = {
        discovery = {
          enabled = true
        }
        network = {
          cni = {
            name = "none"
          }
        }
        proxy = {
          disabled = true
        }
        allowSchedulingOnControlPlanes = true
      }
      machine = {
        logging = {
          destinations = [
            {
              endpoint = local.log_intake
              format   = "json_lines"
            }
          ]
        }
      }
    }),
    yamlencode({
      apiVersion = "v1alpha1"
      kind       = "KmsgLogConfig"
      name       = "log-intake"
      url        = local.log_intake
    }),
  ]

  # Extra patches per schematic, for the hardware that schematic carries drivers for
  schematic_machine_config = {
    base = []
    intel-igpu = [
      yamlencode({
        machine = {
          kernel = {
            modules = [
              { name = "i915" },
            ]
          }
          nodeLabels = {
            "intel.feature.node.kubernetes.io/gpu" = "true"
          }
        }
      }),
    ]
    nvidia = [
      yamlencode({
        machine = {
          kernel = {
            modules = [
              { name = "nvidia" },
              { name = "nvidia_uvm" },
              { name = "nvidia_drm" },
              { name = "nvidia_modeset" },
            ]
          }
          sysctls = {
            "net.core.bpf_jit_harden" = "1"
          }
          nodeLabels = {
            "nvidia.com/gpu.present" = "true"
          }
        }
      }),
    ]
  }

  controlplane_machine_config = [
    yamlencode({
      cluster = {
        controllerManager = {
          extraArgs = {
            bind-address = "0.0.0.0"
          }
        }
        scheduler = {
          extraArgs = {
            bind-address = "0.0.0.0"
          }
        }
        etcd = {
          extraArgs = {
            listen-metrics-urls = "http://0.0.0.0:2381"
          }
        }
      }
    }),
  ]
}
