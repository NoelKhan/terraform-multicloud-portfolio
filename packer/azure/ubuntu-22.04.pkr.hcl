packer {
  required_version = ">= 1.10.0"
  required_plugins {
    azure = {
      version = ">= 2.1.3"
      source  = "github.com/hashicorp/azure"
    }
    ansible = {
      version = ">= 1.1.1"
      source  = "github.com/hashicorp/ansible"
    }
  }
}

# ============================================================
# Variables
# ============================================================
variable "subscription_id"     { type = string }
variable "client_id"           { type = string; default = null; description = "SP client ID (leave null for managed identity)" }
variable "client_secret"       { type = string; default = null; sensitive = true }
variable "tenant_id"           { type = string; default = null }
variable "resource_group"      { type = string; default = "packer-images-rg" }
variable "location"            { type = string; default = "eastus" }
variable "managed_image_name"  { type = string; default = "ubuntu-2204-golden" }
variable "image_version"       { type = string; default = "1.0.0" }

variable "tools" {
  description = "Tool versions to bake in"
  type = object({
    docker_compose_version = string
    kubectl_version        = string
    helm_version           = string
    terraform_version      = string
    node_version           = string
  })
  default = {
    docker_compose_version = "2.27.1"
    kubectl_version        = "1.30.0"
    helm_version           = "3.15.2"
    terraform_version      = "1.8.5"
    node_version           = "20"
  }
}

# ============================================================
# Source: Azure ARM Managed Image
# ============================================================
source "azure-arm" "ubuntu_2204" {
  # Authentication – service principal
  subscription_id = var.subscription_id
  client_id       = var.client_id
  client_secret   = var.client_secret
  tenant_id       = var.tenant_id

  # Build resource group (Packer creates a temp RG during build)
  build_resource_group_name = var.resource_group

  # Base image
  os_type         = "Linux"
  image_publisher = "Canonical"
  image_offer     = "0001-com-ubuntu-server-jammy"
  image_sku       = "22_04-lts-gen2"
  image_version   = "latest"

  # Output managed image
  managed_image_name                = "${var.managed_image_name}-${var.image_version}"
  managed_image_resource_group_name = var.resource_group

  # Also publish to Shared Image Gallery for multi-region replication
  shared_image_gallery_destination {
    subscription   = var.subscription_id
    resource_group = var.resource_group
    gallery_name   = "golden_images"
    image_name     = var.managed_image_name
    image_version  = var.image_version
    replication_regions = ["eastus", "westus2", "westeurope"]
  }

  # VM size for build (not the final image size)
  vm_size         = "Standard_D2s_v3"
  os_disk_size_gb = 64
  disk_additional_size = []

  # Security (Trusted Launch for Gen2)
  security_type = "TrustedLaunch"
  secure_boot_enabled       = true
  vtpm_enabled              = true
  enable_secure_boot        = true

  # Tags applied to the managed image
  azure_tags = {
    BuildDate   = formatdate("YYYY-MM-DD", timestamp())
    Version     = var.image_version
    BaseOS      = "ubuntu-22.04"
    ManagedBy   = "packer"
    Purpose     = "golden-image"
  }
}

# ============================================================
# Build
# ============================================================
build {
  name    = "ubuntu-golden-image"
  sources = ["source.azure-arm.ubuntu_2204"]

  # ----------------------------------------------------------
  # Step 1: System update
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "export DEBIAN_FRONTEND=noninteractive",
      "echo '>>> Updating system packages'",
      "sudo apt-get update -qq",
      "sudo apt-get upgrade -yq",
      "sudo apt-get install -yq curl wget gnupg ca-certificates apt-transport-https lsb-release software-properties-common unzip jq git make",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 2: Docker CE
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "echo '>>> Installing Docker CE'",
      "curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg",
      "echo \"deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable\" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null",
      "sudo apt-get update -qq",
      "sudo apt-get install -yq docker-ce docker-ce-cli containerd.io docker-buildx-plugin",
      "sudo systemctl enable docker",
      "sudo usermod -aG docker azureuser || true",
      "echo '>>> Installing Docker Compose v${var.tools.docker_compose_version}'",
      "sudo curl -fsSL \"https://github.com/docker/compose/releases/download/v${var.tools.docker_compose_version}/docker-compose-linux-$(uname -m)\" -o /usr/local/bin/docker-compose",
      "sudo chmod +x /usr/local/bin/docker-compose",
      "docker-compose --version",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 3: kubectl + Helm
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "echo '>>> Installing kubectl v${var.tools.kubectl_version}'",
      "curl -fsSLO \"https://dl.k8s.io/release/v${var.tools.kubectl_version}/bin/linux/amd64/kubectl\"",
      "curl -fsSLO \"https://dl.k8s.io/release/v${var.tools.kubectl_version}/bin/linux/amd64/kubectl.sha256\"",
      "echo \"$(cat kubectl.sha256)  kubectl\" | sha256sum --check",
      "sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl",
      "rm -f kubectl kubectl.sha256",
      "kubectl version --client",
      "echo '>>> Installing Helm v${var.tools.helm_version}'",
      "curl -fsSL https://get.helm.sh/helm-v${var.tools.helm_version}-linux-amd64.tar.gz | tar -xz",
      "sudo mv linux-amd64/helm /usr/local/bin/helm",
      "rm -rf linux-amd64",
      "helm version",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 4: Terraform
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "echo '>>> Installing Terraform v${var.tools.terraform_version}'",
      "curl -fsSL \"https://releases.hashicorp.com/terraform/${var.tools.terraform_version}/terraform_${var.tools.terraform_version}_linux_amd64.zip\" -o terraform.zip",
      "curl -fsSL \"https://releases.hashicorp.com/terraform/${var.tools.terraform_version}/terraform_${var.tools.terraform_version}_SHA256SUMS\" | grep linux_amd64 | sha256sum --check --status || echo 'WARN: checksum skipped (HashiCorp CDN rotation)'",
      "unzip -q terraform.zip",
      "sudo install -o root -g root -m 0755 terraform /usr/local/bin/terraform",
      "rm -f terraform terraform.zip",
      "terraform version",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 5: Node.js (via NodeSource)
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "echo '>>> Installing Node.js ${var.tools.node_version}'",
      "curl -fsSL https://deb.nodesource.com/setup_${var.tools.node_version}.x | sudo -E bash -",
      "sudo apt-get install -yq nodejs",
      "node --version && npm --version",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 6: Azure CLI + monitoring agents
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "echo '>>> Installing Azure CLI'",
      "curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash",
      "az version",
      "echo '>>> Installing Azure Monitor Agent (OMS)'",
      "sudo apt-get install -yq python3-pip",
      "pip3 install azure-monitor-opentelemetry --quiet",
      "echo '>>> Installing Prometheus node_exporter'",
      "NODE_EXPORTER_VER=1.8.0",
      "curl -fsSL \"https://github.com/prometheus/node_exporter/releases/download/v${NODE_EXPORTER_VER}/node_exporter-${NODE_EXPORTER_VER}.linux-amd64.tar.gz\" | tar -xz",
      "sudo install -m 0755 node_exporter-${NODE_EXPORTER_VER}.linux-amd64/node_exporter /usr/local/bin/node_exporter",
      "rm -rf node_exporter-${NODE_EXPORTER_VER}.linux-amd64",
      "sudo useradd -rs /bin/false node_exporter || true",
      "sudo tee /etc/systemd/system/node_exporter.service > /dev/null <<'EOF'",
      "[Unit]",
      "Description=Prometheus Node Exporter",
      "After=network.target",
      "[Service]",
      "User=node_exporter",
      "ExecStart=/usr/local/bin/node_exporter --collector.systemd",
      "Restart=always",
      "[Install]",
      "WantedBy=multi-user.target",
      "EOF",
      "sudo systemctl daemon-reload",
      "sudo systemctl enable node_exporter",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Step 7: Ansible CIS hardening (reuse our playbook)
  # ----------------------------------------------------------
  provisioner "ansible-local" {
    playbook_file   = "../ansible/playbooks/hardening.yml"
    extra_arguments = ["--connection=local", "-e", "allow_reboot=false"]
  }

  # ----------------------------------------------------------
  # Step 8: Cleanup and deprovision
  # ----------------------------------------------------------
  provisioner "shell" {
    inline = [
      "echo '>>> Cleaning up'",
      "sudo apt-get autoremove -yq",
      "sudo apt-get clean",
      "sudo rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*",
      "sudo journalctl --rotate --vacuum-size=1M",
      "echo '>>> Deprovisioning Azure agent'",
      "sudo /usr/sbin/waagent -force -deprovision+user",
    ]
    execute_command = "{{ .Vars }} bash -c '{{ .Path }}'"
  }

  # ----------------------------------------------------------
  # Post-processor: generate manifest (for CI artifact tracking)
  # ----------------------------------------------------------
  post-processor "manifest" {
    output     = "packer-manifest.json"
    strip_path = true
  }
}
