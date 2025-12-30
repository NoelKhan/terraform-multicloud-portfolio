# Packer Template for Azure VM Image
# Creates hardened Ubuntu 22.04 image with Docker and common tools

packer {
  required_plugins {
    azure = {
      version = ">= 2.0.0"
      source  = "github.com/hashicorp/azure"
    }
    ansible = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/ansible"
    }
  }
}

# Variables
variable "client_id" {
  type    = string
  default = env("ARM_CLIENT_ID")
}

variable "client_secret" {
  type      = string
  default   = env("ARM_CLIENT_SECRET")
  sensitive = true
}

variable "subscription_id" {
  type    = string
  default = env("ARM_SUBSCRIPTION_ID")
}

variable "tenant_id" {
  type    = string
  default = env("ARM_TENANT_ID")
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "vm_size" {
  type    = string
  default = "Standard_DS2_v2"
}

variable "image_name_prefix" {
  type    = string
  default = "portfolio-base"
}

variable "resource_group" {
  type    = string
  default = "packer-images-rg"
}

variable "gallery_name" {
  type    = string
  default = "portfolio_gallery"
}

variable "gallery_image_name" {
  type    = string
  default = "ubuntu-hardened"
}

variable "gallery_image_version" {
  type    = string
  default = "1.0.0"
}

# Locals
locals {
  timestamp  = regex_replace(timestamp(), "[- TZ:]", "")
  image_name = "${var.image_name_prefix}-${local.timestamp}"
}

# Source: Azure ARM
source "azure-arm" "main" {
  # Authentication
  client_id       = var.client_id
  client_secret   = var.client_secret
  subscription_id = var.subscription_id
  tenant_id       = var.tenant_id

  # Image configuration
  os_type         = "Linux"
  image_publisher = "Canonical"
  image_offer     = "0001-com-ubuntu-server-jammy"
  image_sku       = "22_04-lts-gen2"

  # Build configuration
  location = var.location
  vm_size  = var.vm_size

  # Managed image output
  managed_image_name                = local.image_name
  managed_image_resource_group_name = var.resource_group

  # Shared Image Gallery output
  shared_image_gallery_destination {
    subscription         = var.subscription_id
    resource_group       = var.resource_group
    gallery_name         = var.gallery_name
    image_name           = var.gallery_image_name
    image_version        = var.gallery_image_version
    replication_regions  = [var.location]
    storage_account_type = "Standard_LRS"
  }

  # Tags
  azure_tags = {
    Environment = "prod"
    ManagedBy   = "packer"
    BuildTime   = local.timestamp
  }
}

# Build
build {
  sources = ["source.azure-arm.main"]

  # Wait for cloud-init
  provisioner "shell" {
    inline = [
      "echo 'Waiting for cloud-init...'",
      "cloud-init status --wait || true"
    ]
  }

  # System updates
  provisioner "shell" {
    inline = [
      "echo '=== Updating system packages ==='",
      "sudo apt-get update",
      "sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y"
    ]
  }

  # Install base packages
  provisioner "shell" {
    inline = [
      "echo '=== Installing base packages ==='",
      "sudo apt-get install -y git curl wget vim htop",
      "sudo apt-get install -y jq tree unzip tar",
      "sudo apt-get install -y netcat-openbsd telnet dnsutils",
      "sudo apt-get install -y apt-transport-https ca-certificates gnupg"
    ]
  }

  # Install Docker
  provisioner "shell" {
    inline = [
      "echo '=== Installing Docker ==='",
      "curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg",
      "echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu jammy stable' | sudo tee /etc/apt/sources.list.d/docker.list",
      "sudo apt-get update",
      "sudo apt-get install -y docker-ce docker-ce-cli containerd.io",
      "sudo systemctl enable docker",
      "sudo usermod -aG docker packer"
    ]
  }

  # Install Azure CLI
  provisioner "shell" {
    inline = [
      "echo '=== Installing Azure CLI ==='",
      "curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash"
    ]
  }

  # Install kubectl
  provisioner "shell" {
    inline = [
      "echo '=== Installing kubectl ==='",
      "curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.28/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg",
      "echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list",
      "sudo apt-get update",
      "sudo apt-get install -y kubectl"
    ]
  }

  # Install Helm
  provisioner "shell" {
    inline = [
      "echo '=== Installing Helm ==='",
      "curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash"
    ]
  }

  # Security hardening
  provisioner "shell" {
    inline = [
      "echo '=== Security hardening ==='",
      
      "# UFW configuration",
      "sudo ufw default deny incoming",
      "sudo ufw default allow outgoing",
      "sudo ufw allow ssh",
      
      "# Disable root login",
      "sudo sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config",
      
      "# Disable password authentication",
      "sudo sed -i 's/^#PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config",
      
      "# Set SSH timeout",
      "echo 'ClientAliveInterval 300' | sudo tee -a /etc/ssh/sshd_config",
      "echo 'ClientAliveCountMax 2' | sudo tee -a /etc/ssh/sshd_config",
      
      "# Kernel hardening",
      "echo 'net.ipv4.conf.all.send_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.default.send_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.all.accept_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.default.accept_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "sudo sysctl --system"
    ]
  }

  # Install Azure Monitor agent
  provisioner "shell" {
    inline = [
      "echo '=== Installing Azure Monitor agent ==='",
      "wget https://github.com/microsoft/OMS-Agent-for-Linux/releases/download/v1.18.0-0/omsagent-1.18.0-0.universal.x64.sh -O /tmp/omsagent.sh || true",
      "# Agent installation requires workspace ID and key at runtime"
    ]
  }

  # Deprovision for Azure
  provisioner "shell" {
    execute_command = "chmod +x {{ .Path }}; {{ .Vars }} sudo -E sh '{{ .Path }}'"
    inline = [
      "/usr/sbin/waagent -force -deprovision+user && export HISTSIZE=0 && sync"
    ]
    skip_clean = true
  }
}
