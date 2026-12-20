# immanent-grove

[![Renovate](https://github.com/vaughnw128/immanent-grove/actions/workflows/renovate.yaml/badge.svg)](https://github.com/vaughnw128/immanent-grove/actions/workflows/renovate.yaml)
[![Flux Tests](https://github.com/vaughnw128/immanent-grove/actions/workflows/test.yaml/badge.svg)](https://github.com/vaughnw128/immanent-grove/actions/workflows/test.yaml)

K8s cluster bootstrapping, because nuking and rebuilding your homelab should be _easy_.

## Overview

This repository serves to let me control my entire k8s homelab environment with IaC, and is a test bed for my knowledge on modern DevOps principles. 
The cluster is bootstrapped with Terraform via Digger and then managed with FluxCD.

## Deployment

This cluster is built around Talos and Cilium, and heavily leverages the new Gateway API for exposing HTTPRoutes to both public and local audiences. 
I like building publicly facing things, so I want that proccess to be easy for me. This cluster is deployed on low-powered intel mini-pcs, using Talos as the base OS image. 
This makes for an easily IaC controlled environment, and the bootstrap process is quite quickly. The single Terraform script can get the entire lab fully deployed.

## Hardware

My k8s hardware is quite simple and 'cheap'. Every machine is a Proxmox host, and each Talos node runs as a VM on one of them:

| Host | Hardware                         | Talos node |
|---|----------------------------------|---|
| havnor | UN100L, Intel N100, 16 GB        | controlplane-1 |
| selidor | UN150P, Intel N150, 16 GB        | controlplane-2 |
| gont | UN150P, Intel N150, 16 GB        | controlplane-3 |
| atuan | UN1290, Intel i9-12900HK, 32 GB  | worker-1, with the Intel iGPU passed through (QSV) |
| wathort | AMD Ryzen 3700x, NVIDIA RTX 3070 | worker-2, with the RTX 3070 passed through (NVENC) |

I love these stupid Mini PCs, and they keep my power bill quite low. The GPU box handles Jellyfin transcoding.

Storage lives on **roke**, a TrueNAS Scale box (AMD Ryzen 5 5500GT, 64 GB, 3x 4 TB IronWolf drives w/ 1Tb NVMe cache).
It holds the media library and is the NFS and iSCSI backend for Democratic CSI as a K8s storageclass.

## Terraform Deployment

To bootstrap the cluster simply deploy with Terraform `terraform plan` & `terraform apply`. All of the variables will need to be
customized to your own cluster.


### Backend

All of my TF code w/ Digger in Github Actions keeps its state in the in-cluster Garage S3 (`tfstate` bucket). This makes things far easier, and even works well when running locally.
Keep the state off of my PC!!

Garage needs two of its three replicas up to write, so it runs with the `storage-critical` PriorityClass and is never the pod left Pending when a node drains.
If an apply fails to save state, check the Garage pods first.

### Variables

I pull super-duper secret values in with the OnePassword provider straight from my OnePassword vault. If this doesn't work to your liking or you don't use OnePassword, it can be commented out in favor
of `secret.auto.tfvars`:

```
# Proxmox
proxmox_api_token    = "tf-provisioner@pam!tf-provisioner=<secret>"
proxmox_ssh_username = "root"
proxmox_ssh_password = "<secretstuff>"
```

## Testing

Tests can be run by applying manifests in `/examples` and verifying their output.

## Talos Upgrades

Before upgrades, it may be smart to take an etcd snapshot:

```bash
talosctl -n 10.0.0.50 etcd snapshot etcd-backup.db
```

Upgrades run through Terraform (Digger) by editing `terraform/talos-bootstrap/talos-versions.tf`. Nodes upgrade one at a time, each drained before reboot:
controlplane-1, 2, 3, then worker-1, then any additional workers (worker-2, ...).

Each node runs one of the Image Factory schematics in `talos_schematics`, chosen by its `schematic` field in `proxmox-nodes.tf`:

| Schematic | Extensions | Used by |
|---|---|---|
| `base` | iscsi-tools, nfsd, qemu-guest-agent | control planes |
| `intel-igpu` | base + i915, intel-ucode | worker-1 |
| `nvidia` | base + NVIDIA open kernel modules, NVIDIA container toolkit | worker-2 |

`schematic_machine_config` in `talos-configs.tf` adds each schematic's kernel modules and node labels, which the GPU device plugins select on.
New VMs boot from an image that follows `talos_os_version`, so a new node always comes up on a Talos that supports `kubernetes_version`.

1. Bump `talos_os_version` one minor at a time (e.g. `v1.13.12` -> `v1.14.6`). Leave `talos_config_version` alone.
2. Open a PR. The plan should only update the `talos_machine` resources (one per node).
3. Run `digger apply`, and after application, check every node reports the new version and etcd has no nodes still joining:

```bash
talosctl -n 10.0.0.50,10.0.0.51,10.0.0.52,10.0.0.53,10.0.0.54 version --short
```

If a node shows the new image installed but is still running the old version, reboot it with `talosctl -n <ip> reboot`.

```bash
talosctl -n 10.0.0.50 etcd status
```

4. If a control plane fails to rejoin etcd, remove its stale member and re-run the apply:

```bash
talosctl -n 10.0.0.50 etcd remove-member <id>
```

## Kubernetes Upgrades

1. Check for component and Talos support. The current Talos minor must support the target (Talos 1.12 -> 1.35, 1.13 -> 1.36, 1.14 -> 1.37), and so must Cilium.
2. Bump `kubernetes_version` in `terraform/talos-bootstrap/talos-versions.tf`, one minor at a time.
3. Open a PR. The plan should only update `talos_cluster` (and the generated machine configs).
4. Run `digger apply`, and the Talos provider will run through a progressive upgrade over all the nodes.

```bash
kubectl get nodes
```

## Grabbing kubeconfig

```bash
export AWS_ACCESS_KEY_ID=<key-id>
export AWS_SECRET_ACCESS_KEY=<secret-key>
terraform init && terraform output -json kubeconfig | jq -r '.kubeconfig_raw' > ~/.kube/config
```