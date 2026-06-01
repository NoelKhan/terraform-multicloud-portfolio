variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_name" {
  type    = string
  default = "tf-portfolio"
}

variable "environment" {
  type    = string
  default = "staging"
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for ALB HTTPS listener (us-east-1)"
  type        = string
  default     = ""
}
