# Packer Template for GCP Image
# Creates hardened Debian 12 image with Docker and common tools

packer {
  required_plugins {
    googlecompute = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/googlecompute"
    }
    ansible = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/ansible"
    }
  }
}

# Variables
variable "project_id" {
  type    = string
  default = env("GCP_PROJECT_ID")
}

variable "zone" {
  type    = string
  default = "us-central1-a"
}

variable "machine_type" {
  type    = string
  default = "e2-medium"
}

variable "image_name_prefix" {
  type    = string
  default = "portfolio-base"
}

variable "image_family" {
  type    = string
  default = "portfolio-debian"
}

variable "source_image_family" {
  type    = string
  default = "debian-12"
}

variable "source_image_project" {
  type    = string
  default = "debian-cloud"
}

variable "disk_size" {
  type    = number
  default = 30
}

variable "disk_type" {
  type    = string
  default = "pd-ssd"
}

# Locals
locals {
  timestamp  = regex_replace(timestamp(), "[- TZ:]", "")
  image_name = "${var.image_name_prefix}-${local.timestamp}"
}

# Source: Google Compute
source "googlecompute" "main" {
  project_id = var.project_id
  zone       = var.zone

  # Source image
  source_image_family  = var.source_image_family
  source_image_project_id = [var.source_image_project]

  # Machine configuration
  machine_type = var.machine_type

  # Disk configuration
  disk_size = var.disk_size
  disk_type = var.disk_type

  # Image output
  image_name        = local.image_name
  image_family      = var.image_family
  image_description = "Hardened Debian 12 with Docker and common tools"

  # Network
  network = "default"

  # SSH
  ssh_username = "packer"

  # Labels
  image_labels = {
    environment = "prod"
    managed-by  = "packer"
    build-time  = lower(local.timestamp)
  }

  labels = {
    purpose = "packer-build"
  }
}

# Build
build {
  sources = ["source.googlecompute.main"]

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
      "sudo apt-get install -y netcat-openbsd dnsutils",
      "sudo apt-get install -y apt-transport-https ca-certificates gnupg"
    ]
  }

  # Install Docker
  provisioner "shell" {
    inline = [
      "echo '=== Installing Docker ==='",
      "curl -fsSL https://download.docker.com/linux/debian/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg",
      "echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian bookworm stable' | sudo tee /etc/apt/sources.list.d/docker.list",
      "sudo apt-get update",
      "sudo apt-get install -y docker-ce docker-ce-cli containerd.io",
      "sudo systemctl enable docker",
      "sudo usermod -aG docker packer"
    ]
  }

  # Install Google Cloud SDK (usually pre-installed)
  provisioner "shell" {
    inline = [
      "echo '=== Verifying Google Cloud SDK ==='",
      "gcloud version || (echo 'Installing gcloud...' && curl https://sdk.cloud.google.com | bash)"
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

  # Install Terraform
  provisioner "shell" {
    inline = [
      "echo '=== Installing Terraform ==='",
      "wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg",
      "echo 'deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com bookworm main' | sudo tee /etc/apt/sources.list.d/hashicorp.list",
      "sudo apt-get update",
      "sudo apt-get install -y terraform"
    ]
  }

  # Security hardening
  provisioner "shell" {
    inline = [
      "echo '=== Security hardening ==='",
      
      "# Disable root login",
      "sudo sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config",
      
      "# Disable password authentication",
      "sudo sed -i 's/^#PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config",
      "sudo sed -i 's/^PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config",
      
      "# Set SSH timeout",
      "echo 'ClientAliveInterval 300' | sudo tee -a /etc/ssh/sshd_config",
      "echo 'ClientAliveCountMax 2' | sudo tee -a /etc/ssh/sshd_config",
      
      "# Kernel hardening",
      "echo 'net.ipv4.conf.all.send_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.default.send_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.all.accept_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.conf.default.accept_redirects = 0' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "echo 'net.ipv4.icmp_echo_ignore_broadcasts = 1' | sudo tee -a /etc/sysctl.d/99-security.conf",
      "sudo sysctl --system"
    ]
  }

  # Install Ops Agent (replaces legacy monitoring/logging agents)
  provisioner "shell" {
    inline = [
      "echo '=== Installing Ops Agent ==='",
      "curl -sSO https://dl.google.com/cloudagents/add-google-cloud-ops-agent-repo.sh",
      "sudo bash add-google-cloud-ops-agent-repo.sh --also-install",
      "rm add-google-cloud-ops-agent-repo.sh"
    ]
  }

  # Cleanup
  provisioner "shell" {
    inline = [
      "echo '=== Cleanup ==='",
      "sudo apt-get clean",
      "sudo rm -rf /var/cache/apt/*",
      "sudo rm -rf /tmp/*",
      "sudo rm -rf /var/log/*",
      "history -c"
    ]
  }
}
