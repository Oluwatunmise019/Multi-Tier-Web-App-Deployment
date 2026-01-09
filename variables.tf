# Project Configuration
variable "project_name" {
  type        = string
  description = "Name of the project used for resource naming and tagging"
  default     = "multi-tier-app"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]*[a-zA-Z0-9]$", var.project_name))
    error_message = "Project name must start with a letter, contain only letters, numbers, and hyphens, and end with a letter or number."
  }
}

variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod)"
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  type        = string
  description = "AWS region for deployment"
  default     = "us-east-1"
}

# Network Configuration
variable "vpc_cidr" {
  type        = string
  description = "CIDR block for VPC"
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "VPC CIDR must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  type        = list(string)
  description = "List of availability zones for multi-AZ deployment"
  default     = ["us-east-1a", "us-east-1b"]

  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "At least two availability zones are required for high availability."
  }
}

# Application Configuration
variable "app_port" {
  type        = number
  description = "Port on which the application runs"
  default     = 8080

  validation {
    condition     = var.app_port > 0 && var.app_port <= 65535
    error_message = "Application port must be between 1 and 65535."
  }
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type for application servers"
  default     = "t3.micro"
}

variable "min_size" {
  type        = number
  description = "Minimum number of instances in Auto Scaling Group"
  default     = 2
}

variable "max_size" {
  type        = number
  description = "Maximum number of instances in Auto Scaling Group"
  default     = 6
}

variable "desired_capacity" {
  type        = number
  description = "Desired number of instances in Auto Scaling Group"
  default     = 2

  validation {
    condition     = var.desired_capacity >= var.min_size && var.desired_capacity <= var.max_size
    error_message = "Desired capacity must be between min_size and max_size."
  }
}

# Database Configuration
variable "db_instance_class" {
  type        = string
  description = "RDS instance class for database"
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  type        = number
  description = "Storage size for RDS instance in GB"
  default     = 20

  validation {
    condition     = var.db_allocated_storage >= 20 && var.db_allocated_storage <= 65536
    error_message = "Database storage must be between 20 GB and 65536 GB."
  }
}

variable "db_engine_version" {
  type        = string
  description = "MySQL engine version"
  default     = "8.0"
}

variable "enable_monitoring" {
  type        = bool
  description = "Enable enhanced monitoring for resources"
  default     = true
}

variable "enable_deletion_protection" {
  type        = bool
  description = "Enable deletion protection for critical resources"
  default     = true
}

variable "allowed_ssh_cidrs" {
  type        = list(string)
  description = "List of CIDR blocks allowed to SSH to bastion host"
  default     = [] # Empty list disables SSH access - add your organization's IP ranges

  validation {
    condition = alltrue([
      for cidr in var.allowed_ssh_cidrs : can(cidrhost(cidr, 0))
    ])
    error_message = "All elements must be valid CIDR blocks."
  }
}