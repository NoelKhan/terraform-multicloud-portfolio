# Packer Template for AWS AMI
# Creates hardened Amazon Linux 2023 AMI with Docker and common tools

packer {
  required_plugins {
    amazon = {
      version = ">= 1.2.0"
      source  = "github.com/hashicorp/amazon"
    }
    ansible = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/ansible"
    }
  }
}

# Variables
variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "ami_name_prefix" {
  type    = string
  default = "portfolio-base"
}

variable "ami_description" {
  type    = string
  default = "Hardened Amazon Linux 2023 with Docker and common tools"
}

variable "ssh_username" {
  type    = string
  default = "ec2-user"
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "owner" {
  type    = string
  default = "platform-team"
}

# Locals
locals {
  timestamp = regex_replace(timestamp(), "[- TZ:]", "")
  ami_name  = "${var.ami_name_prefix}-${local.timestamp}"
}

# Data source for latest Amazon Linux 2023
data "amazon-ami" "amazon_linux" {
  filters = {
    name                = "al2023-ami-*-x86_64"
    virtualization-type = "hvm"
    root-device-type    = "ebs"
  }
  most_recent = true
  owners      = ["amazon"]
  region      = var.aws_region
}

# Builder
source "amazon-ebs" "main" {
  ami_name        = local.ami_name
  ami_description = var.ami_description
  instance_type   = var.instance_type
  region          = var.aws_region
  source_ami      = data.amazon-ami.amazon_linux.id

  ssh_username = var.ssh_username

  # Use default VPC for building
  associate_public_ip_address = true

  # AMI configuration
  ami_virtualization_type = "hvm"
  
  # EBS configuration
  launch_block_device_mappings {
    device_name           = "/dev/xvda"
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  # Tags
  tags = {
    Name          = local.ami_name
    Environment   = var.environment
    Owner         = var.owner
    SourceAMI     = "{{ .SourceAMI }}"
    SourceAMIName = "{{ .SourceAMIName }}"
    BuildTime     = local.timestamp
    ManagedBy     = "packer"
  }

  run_tags = {
    Name = "packer-builder-${local.ami_name}"
  }
}

# Build
build {
  sources = ["source.amazon-ebs.main"]

  # System updates
  provisioner "shell" {
    inline = [
      "echo '=== Updating system packages ==='",
      "sudo dnf update -y",
      "sudo dnf upgrade -y"
    ]
  }

  # Install base packages
  provisioner "shell" {
    inline = [
      "echo '=== Installing base packages ==='",
      "sudo dnf install -y git curl wget vim htop",
      "sudo dnf install -y jq tree unzip tar",
      "sudo dnf install -y nc telnet bind-utils"
    ]
  }

  # Install Docker
  provisioner "shell" {
    inline = [
      "echo '=== Installing Docker ==='",
      "sudo dnf install -y docker",
      "sudo systemctl enable docker",
      "sudo usermod -aG docker ${var.ssh_username}"
    ]
  }

  # Install AWS CLI v2
  provisioner "shell" {
    inline = [
      "echo '=== Installing AWS CLI v2 ==='",
      "curl -fsSL 'https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip' -o '/tmp/awscliv2.zip'",
      "unzip -q /tmp/awscliv2.zip -d /tmp",
      "sudo /tmp/aws/install",
      "rm -rf /tmp/aws /tmp/awscliv2.zip"
    ]
  }

  # Install kubectl
  provisioner "shell" {
    inline = [
      "echo '=== Installing kubectl ==='",
      "curl -fsSL -o /tmp/kubectl 'https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl'",
      "sudo install -o root -g root -m 0755 /tmp/kubectl /usr/local/bin/kubectl",
      "rm /tmp/kubectl"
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

  # CloudWatch agent
  provisioner "shell" {
    inline = [
      "echo '=== Installing CloudWatch agent ==='",
      "sudo dnf install -y amazon-cloudwatch-agent"
    ]
  }

  # SSM agent (usually pre-installed)
  provisioner "shell" {
    inline = [
      "echo '=== Ensuring SSM agent is installed ==='",
      "sudo dnf install -y amazon-ssm-agent",
      "sudo systemctl enable amazon-ssm-agent"
    ]
  }

  # Cleanup
  provisioner "shell" {
    inline = [
      "echo '=== Cleanup ==='",
      "sudo dnf clean all",
      "sudo rm -rf /var/cache/dnf",
      "sudo rm -rf /tmp/*",
      "sudo rm -rf /var/log/*",
      "history -c"
    ]
  }

  # Validate
  post-processor "manifest" {
    output     = "manifest.json"
    strip_path = true
  }
}
