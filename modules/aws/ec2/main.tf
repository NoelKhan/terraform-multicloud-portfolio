# AWS EC2 Module
# Production-ready EC2 instances with Auto Scaling Groups

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# ============================================================================
# Data Sources
# ============================================================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Get latest Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Get latest Ubuntu 22.04 LTS AMI
data "aws_ami" "ubuntu_22_04" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ============================================================================
# Local Variables
# ============================================================================

locals {
  name = "${var.name}-ec2"

  common_tags = merge(var.tags, {
    Module      = "ec2"
    ManagedBy   = "terraform"
    Environment = var.environment
  })

  # Select AMI based on configuration
  ami_id = var.ami_id != "" ? var.ami_id : (
    var.ami_type == "amazon_linux_2023" ? data.aws_ami.amazon_linux_2023.id :
    var.ami_type == "ubuntu_22_04" ? data.aws_ami.ubuntu_22_04.id :
    data.aws_ami.amazon_linux_2023.id
  )
}

# ============================================================================
# IAM Role for EC2 Instances
# ============================================================================

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "instance" {
  name               = "${local.name}-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  role       = aws_iam_role.instance.name
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
  role       = aws_iam_role.instance.name
}

resource "aws_iam_instance_profile" "instance" {
  name = "${local.name}-profile"
  role = aws_iam_role.instance.name

  tags = local.common_tags
}

# Custom IAM policy for additional permissions
resource "aws_iam_role_policy" "custom" {
  count = length(var.custom_iam_policy) > 0 ? 1 : 0

  name   = "${local.name}-custom-policy"
  role   = aws_iam_role.instance.id
  policy = var.custom_iam_policy
}

# ============================================================================
# Security Group
# ============================================================================

resource "aws_security_group" "instance" {
  name        = "${local.name}-sg"
  description = "Security group for ${local.name} instances"
  vpc_id      = var.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.name}-sg"
  })
}

resource "aws_security_group_rule" "egress" {
  type              = "egress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.instance.id
  description       = "Allow all outbound traffic"
}

resource "aws_security_group_rule" "ingress_rules" {
  for_each = { for idx, rule in var.ingress_rules : idx => rule }

  type              = "ingress"
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  protocol          = each.value.protocol
  cidr_blocks       = each.value.cidr_blocks
  security_group_id = aws_security_group.instance.id
  description       = each.value.description
}

# ============================================================================
# SSH Key Pair
# ============================================================================

resource "aws_key_pair" "instance" {
  count = var.create_key_pair && var.public_key != "" ? 1 : 0

  key_name   = "${local.name}-key"
  public_key = var.public_key

  tags = local.common_tags
}

# ============================================================================
# Launch Template
# ============================================================================

resource "aws_launch_template" "instance" {
  name_prefix = "${local.name}-"
  description = "Launch template for ${local.name} instances"

  image_id      = local.ami_id
  instance_type = var.instance_type
  key_name      = var.create_key_pair && var.public_key != "" ? aws_key_pair.instance[0].key_name : var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.instance.name
  }

  vpc_security_group_ids = [aws_security_group.instance.id]

  user_data = var.user_data != "" ? base64encode(var.user_data) : null

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = var.root_volume_type
      encrypted             = true
      delete_on_termination = true
      throughput            = var.root_volume_type == "gp3" ? var.root_volume_throughput : null
      iops                  = contains(["gp3", "io1", "io2"], var.root_volume_type) ? var.root_volume_iops : null
    }
  }

  dynamic "block_device_mappings" {
    for_each = var.additional_volumes

    content {
      device_name = block_device_mappings.value.device_name

      ebs {
        volume_size           = block_device_mappings.value.size
        volume_type           = block_device_mappings.value.type
        encrypted             = true
        delete_on_termination = block_device_mappings.value.delete_on_termination
      }
    }
  }

  monitoring {
    enabled = var.enable_detailed_monitoring
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${local.name}-instance"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${local.name}-volume"
    })
  }

  tags = local.common_tags

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================================
# Auto Scaling Group
# ============================================================================

resource "aws_autoscaling_group" "instance" {
  count = var.create_asg ? 1 : 0

  name                = "${local.name}-asg"
  vpc_zone_identifier = var.subnet_ids
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size
  desired_capacity    = var.asg_desired_capacity

  launch_template {
    id      = aws_launch_template.instance.id
    version = "$Latest"
  }

  health_check_type         = var.health_check_type
  health_check_grace_period = var.health_check_grace_period

  target_group_arns = var.target_group_arns

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "${local.name}-asg-instance"
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }
}

# ============================================================================
# Auto Scaling Policies
# ============================================================================

resource "aws_autoscaling_policy" "scale_up" {
  count = var.create_asg && var.enable_autoscaling_policies ? 1 : 0

  name                   = "${local.name}-scale-up"
  scaling_adjustment     = var.scale_up_adjustment
  adjustment_type        = "ChangeInCapacity"
  cooldown               = var.scale_up_cooldown
  autoscaling_group_name = aws_autoscaling_group.instance[0].name
}

resource "aws_autoscaling_policy" "scale_down" {
  count = var.create_asg && var.enable_autoscaling_policies ? 1 : 0

  name                   = "${local.name}-scale-down"
  scaling_adjustment     = var.scale_down_adjustment
  adjustment_type        = "ChangeInCapacity"
  cooldown               = var.scale_down_cooldown
  autoscaling_group_name = aws_autoscaling_group.instance[0].name
}

# CPU-based scaling
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  count = var.create_asg && var.enable_autoscaling_policies ? 1 : 0

  alarm_name          = "${local.name}-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_high_threshold
  alarm_description   = "Scale up when CPU exceeds ${var.cpu_high_threshold}%"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.instance[0].name
  }

  alarm_actions = [aws_autoscaling_policy.scale_up[0].arn]

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  count = var.create_asg && var.enable_autoscaling_policies ? 1 : 0

  alarm_name          = "${local.name}-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_low_threshold
  alarm_description   = "Scale down when CPU is below ${var.cpu_low_threshold}%"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.instance[0].name
  }

  alarm_actions = [aws_autoscaling_policy.scale_down[0].arn]

  tags = local.common_tags
}

# ============================================================================
# Standalone EC2 Instance (when not using ASG)
# ============================================================================

resource "aws_instance" "standalone" {
  count = var.create_asg ? 0 : 1

  launch_template {
    id      = aws_launch_template.instance.id
    version = "$Latest"
  }

  subnet_id = var.subnet_ids[0]

  tags = merge(local.common_tags, {
    Name = "${local.name}-instance"
  })
}

# ============================================================================
# Elastic IP (for standalone instance)
# ============================================================================

resource "aws_eip" "instance" {
  count = !var.create_asg && var.associate_public_ip ? 1 : 0

  instance = aws_instance.standalone[0].id
  domain   = "vpc"

  tags = merge(local.common_tags, {
    Name = "${local.name}-eip"
  })
}

# ============================================================================
# Application Load Balancer
# ============================================================================

resource "aws_lb" "alb" {
  count = var.create_alb ? 1 : 0

  name               = "${local.name}-alb"
  internal           = var.alb_internal
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb[0].id]
  subnets            = var.alb_subnet_ids

  enable_deletion_protection = var.environment == "prod"

  access_logs {
    bucket  = var.alb_access_logs_bucket
    prefix  = "${local.name}-alb"
    enabled = var.alb_access_logs_bucket != ""
  }

  tags = merge(local.common_tags, {
    Name = "${local.name}-alb"
  })
}

resource "aws_security_group" "alb" {
  count = var.create_alb ? 1 : 0

  name        = "${local.name}-alb-sg"
  description = "Security group for ${local.name} ALB"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP"
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name}-alb-sg"
  })
}

resource "aws_lb_target_group" "alb" {
  count = var.create_alb ? 1 : 0

  name     = "${local.name}-tg"
  port     = var.app_port
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    path                = var.health_check_path
    port                = "traffic-port"
    interval            = 30
    matcher             = "200-299"
  }

  tags = merge(local.common_tags, {
    Name = "${local.name}-tg"
  })
}

resource "aws_lb_listener" "http" {
  count = var.create_alb ? 1 : 0

  load_balancer_arn = aws_lb.alb[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = var.alb_certificate_arn != "" ? "redirect" : "forward"

    dynamic "redirect" {
      for_each = var.alb_certificate_arn != "" ? [1] : []
      content {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }

    dynamic "forward" {
      for_each = var.alb_certificate_arn == "" ? [1] : []
      content {
        target_group {
          arn = aws_lb_target_group.alb[0].arn
        }
      }
    }
  }

  tags = local.common_tags
}

resource "aws_lb_listener" "https" {
  count = var.create_alb && var.alb_certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.alb[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.alb_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.alb[0].arn
  }

  tags = local.common_tags
}
