# OCI Kubernetes Infrastructure with OpenTofu

This repository provisions Oracle Cloud Infrastructure (OCI) environments using [OpenTofu](https://opentofu.org/) (Terraform fork), supporting both public and private Kubernetes (OKE) clusters, with secure bastion access.

this was created to evaluate SSH SOCKS tunnels as a way of securing access to the kubernetes/FRIDGE API

## Features

- **Modular Infrastructure**: Reusable modules for network, OKE, and bastion.
- **Two Environments**:
  - `public`: OKE cluster with public Kubernetes API. # used as a reference
  - `private`: OKE cluster in a private subnet, accessible only via a bastion host.
- **Secure Access**: Includes a [SOCKS proxy script](./envs/private/secure-tunnel.sh) for secure `kubectl` access via bastion.
- **Devbox**: Reproducible dev environment with [Devbox](https://www.jetify.com/devbox/).

## Repository Structure

```
.
├── .envrc
├── .gitignore
├── devbox.json
├── devbox.lock
├── .devbox/                # Devbox/Nix artifacts (auto-ignored)
├── .vscode/                # VSCode settings and docs
├── envs/
│   ├── public/             # Public OKE environment
│   └── private/            # Private OKE environment (bastion access)
├── modules/
│   ├── bastion/
│   ├── network/
│   └── oke/
```

## Private environment connection flow

```mermaid
flowchart TD
  Dev[Dev workstation<br>kubectl + OCI CLI<br>SOCKS: 127.0.0.1:1080] -->|'1. secure-tunnel.sh'| Bastion[(Bastion VM<br>Public Subnet)]
  Dev -.->|'2. SOCKS5 proxied HTTPS'| API[OKE API private endpoint<br>Endpoint Subnet]

  subgraph OCI VCN
    direction LR
    Bastion
    API
    Nodes[Worker Nodes<br>Worker Subnet]

  end

  Bastion -->|forwards TCP 6443| API
  API <--> Nodes
```

## Getting Started

### Prerequisites

- [OCI CLI](https://docs.oracle.com/en-us/iaas/Content/API/SDKDocs/cliinstall.htm)
- [OpenTofu](https://opentofu.org/)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Devbox](https://www.jetify.com/devbox/) (recommended for reproducible setup, includes cli tools needed)
- OCI credentials in `~/.oci/config`

### Setup

1. **Clone the repository**  
   ```sh
   git clone <this-repo>
   cd <this-repo>
   export GIT_BASE_DIR=$(git rev-parse --show-toplevel)
   ```

2. **Start Devbox shell \*optional**  
   ```sh
   devbox shell
   ```

3. **Configure environment variables**  
   Copy and edit the example tfvars:
   ```sh
   cp $GIT_BASE_DIR/envs/public/terraform.tfvars.example $GIT_BASE_DIR/envs/public/terraform.tfvars
   cp $GIT_BASE_DIR/envs/private/terraform.tfvars.example $GIT_BASE_DIR/envs/private/terraform.tfvars
   # Edit these files to set your OCIDs, CIDRs, and SSH keys
   ```

4. **Initialize and apply**  
   For public:
   ```sh
   cd $GIT_BASE_DIR/envs/public
   tofu init
   tofu apply
   ```
   For private:
   ```sh
   cd $GIT_BASE_DIR/envs/private
   tofu init
   tofu apply
   ```

### Accessing the Clusters

#### Public Cluster

- Fetch kubeconfig (see output instructions or run):
  ```sh
  oci ce cluster create-kubeconfig --cluster-id <cluster_id> --file ./kubeconfig --region <region> --token-version 2.0.0 --kube-endpoint PUBLIC_ENDPOINT
  export KUBECONFIG=$GIT_BASE_DIR/envs/public/kubeconfig
  kubectl get nodes
  ```

#### Private Cluster

- Use the provided `secure-tunnel.sh` script to open a SOCKS proxy via the bastion:
  ```sh
  cd $GIT_BASE_DIR/envs/private
  oci ce cluster create-kubeconfig --cluster-id <cluster_id> --file ./kubeconfig --region <region> --token-version 2.0.0 --kube-endpoint PRIVATE_ENDPOINT
  export KUBECONFIG=$GIT_BASE_DIR/envs/private/kubeconfig

  BASTION=<bastion_ip> USER=ubuntu $GIT_BASE_DIR/envs/private/secure-tunnel.sh
  or
  $GIT_BASE_DIR/envs/private/secure-tunnel.sh ubuntu@<bastion_ip>
  # In the new shell, kubectl will be proxied to the private cluster
  ```
  ```sh
  kubectl get nodes
  ```

## Security

- **Never commit real `*.tfvars`, `terraform.tfstate`, `kubeconfig`, or credentials.**
- `.gitignore` is configured to protect sensitive files.
- Example variable files (`terraform.tfvars.example`) are included for onboarding.

## Troubleshooting

- If `kubectl` cannot connect, ensure the SOCKS tunnel is running and your `KUBECONFIG` is set.
- For private clusters, all `kubectl` traffic must go through the proxy shell.

## References

- [Oracle OKE Docs](https://docs.oracle.com/en-us/iaas/Content/ContEng/Concepts/contengoverview.htm)
- [OpenTofu](https://opentofu.org/)
- [Devbox](https://www.jetify.com/devbox/)
- [FRIDGE GitHub Repository](https://github.com/alan-turing-institute/fridge/tree/main)

---
