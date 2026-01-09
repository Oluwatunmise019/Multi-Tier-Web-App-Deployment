# Variables for SSL/TLS
variable "domain_name" {
  type        = string
  description = "Domain name for SSL certificate (e.g., example.com)"
  default     = null
}

variable "create_certificate" {
  type        = bool
  description = "Whether to create ACM certificate (requires domain_name)"
  default     = false
}

# ACM Certificate
resource "aws_acm_certificate" "main" {
  count = var.create_certificate && var.domain_name != null ? 1 : 0

  domain_name       = var.domain_name
  subject_alternative_names = ["*.${var.domain_name}"]
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-certificate"
    Tier = "security"
  })
}

# Self-signed certificate for testing (when no domain provided)
resource "aws_acm_certificate" "self_signed" {
  count = var.create_certificate == false || var.domain_name == null ? 1 : 0

  private_key      = tls_private_key.main[0].private_key_pem
  certificate_body = tls_self_signed_cert.main[0].cert_pem

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-self-signed-cert"
    Tier = "security"
  })
}

# TLS private key for self-signed certificate
resource "tls_private_key" "main" {
  count = var.create_certificate == false || var.domain_name == null ? 1 : 0

  algorithm = "RSA"
  rsa_bits  = 2048
}

# Self-signed certificate
resource "tls_self_signed_cert" "main" {
  count = var.create_certificate == false || var.domain_name == null ? 1 : 0

  private_key_pem = tls_private_key.main[0].private_key_pem

  subject {
    common_name  = "localhost"
    organization = var.project_name
  }

  validity_period_hours = 8760 # 1 year

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth",
  ]
}

# Certificate validation (for real domain certificates)
resource "aws_acm_certificate_validation" "main" {
  count = var.create_certificate && var.domain_name != null ? 1 : 0

  certificate_arn = aws_acm_certificate.main[0].arn

  timeouts {
    create = "5m"
  }
}

# Local value to select the correct certificate
locals {
  certificate_arn = var.create_certificate && var.domain_name != null ? aws_acm_certificate_validation.main[0].certificate_arn : aws_acm_certificate.self_signed[0].arn
}