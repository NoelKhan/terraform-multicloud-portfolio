# AWS EC2 Module Outputs

# ============================================================================
# Launch Template
# ============================================================================

output "launch_template_id" {
  description = "ID of the launch template"
  value       = aws_launch_template.instance.id
}

output "launch_template_arn" {
  description = "ARN of the launch template"
  value       = aws_launch_template.instance.arn
}

output "launch_template_latest_version" {
  description = "Latest version of the launch template"
  value       = aws_launch_template.instance.latest_version
}

# ============================================================================
# Auto Scaling Group
# ============================================================================

output "asg_id" {
  description = "ID of the Auto Scaling Group"
  value       = var.create_asg ? aws_autoscaling_group.instance[0].id : null
}

output "asg_arn" {
  description = "ARN of the Auto Scaling Group"
  value       = var.create_asg ? aws_autoscaling_group.instance[0].arn : null
}

output "asg_name" {
  description = "Name of the Auto Scaling Group"
  value       = var.create_asg ? aws_autoscaling_group.instance[0].name : null
}

# ============================================================================
# Standalone Instance
# ============================================================================

output "instance_id" {
  description = "ID of the standalone EC2 instance"
  value       = var.create_asg ? null : aws_instance.standalone[0].id
}

output "instance_arn" {
  description = "ARN of the standalone EC2 instance"
  value       = var.create_asg ? null : aws_instance.standalone[0].arn
}

output "instance_private_ip" {
  description = "Private IP of the standalone EC2 instance"
  value       = var.create_asg ? null : aws_instance.standalone[0].private_ip
}

output "instance_public_ip" {
  description = "Public IP of the standalone EC2 instance"
  value       = !var.create_asg && var.associate_public_ip ? aws_eip.instance[0].public_ip : null
}

# ============================================================================
# Security Groups
# ============================================================================

output "security_group_id" {
  description = "ID of the instance security group"
  value       = aws_security_group.instance.id
}

output "security_group_arn" {
  description = "ARN of the instance security group"
  value       = aws_security_group.instance.arn
}

output "alb_security_group_id" {
  description = "ID of the ALB security group"
  value       = var.create_alb ? aws_security_group.alb[0].id : null
}

# ============================================================================
# IAM
# ============================================================================

output "instance_role_arn" {
  description = "ARN of the instance IAM role"
  value       = aws_iam_role.instance.arn
}

output "instance_role_name" {
  description = "Name of the instance IAM role"
  value       = aws_iam_role.instance.name
}

output "instance_profile_arn" {
  description = "ARN of the instance profile"
  value       = aws_iam_instance_profile.instance.arn
}

output "instance_profile_name" {
  description = "Name of the instance profile"
  value       = aws_iam_instance_profile.instance.name
}

# ============================================================================
# SSH Key
# ============================================================================

output "key_pair_name" {
  description = "Name of the SSH key pair"
  value       = var.create_key_pair && var.public_key != "" ? aws_key_pair.instance[0].key_name : var.key_name
}

output "key_pair_id" {
  description = "ID of the SSH key pair"
  value       = var.create_key_pair && var.public_key != "" ? aws_key_pair.instance[0].id : null
}

# ============================================================================
# Load Balancer
# ============================================================================

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = var.create_alb ? aws_lb.alb[0].arn : null
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = var.create_alb ? aws_lb.alb[0].dns_name : null
}

output "alb_zone_id" {
  description = "Zone ID of the Application Load Balancer"
  value       = var.create_alb ? aws_lb.alb[0].zone_id : null
}

output "target_group_arn" {
  description = "ARN of the target group"
  value       = var.create_alb ? aws_lb_target_group.alb[0].arn : null
}

output "target_group_name" {
  description = "Name of the target group"
  value       = var.create_alb ? aws_lb_target_group.alb[0].name : null
}

# ============================================================================
# AMI Information
# ============================================================================

output "ami_id" {
  description = "AMI ID used for instances"
  value       = local.ami_id
}

output "amazon_linux_2023_ami_id" {
  description = "Latest Amazon Linux 2023 AMI ID"
  value       = data.aws_ami.amazon_linux_2023.id
}

output "ubuntu_22_04_ami_id" {
  description = "Latest Ubuntu 22.04 LTS AMI ID"
  value       = data.aws_ami.ubuntu_22_04.id
}
