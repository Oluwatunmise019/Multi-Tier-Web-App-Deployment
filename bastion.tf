# Bastion Host (Optional - for management access)
resource "aws_instance" "bastion" {
  count = length(var.allowed_ssh_cidrs) > 0 ? 1 : 0

  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = "t3.nano"
  key_name                    = var.key_pair_name
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.bastion.id]
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.bastion[0].name

  user_data = base64encode(<<-EOF
    #!/bin/bash
    dnf update -y
    dnf install -y mysql

    # Create a simple management script
    cat << 'SCRIPT' > /home/ec2-user/connect-to-db.sh
    #!/bin/bash
    mysql -h ${aws_db_instance.main.endpoint} -u admin -p multitierapp
    SCRIPT

    chmod +x /home/ec2-user/connect-to-db.sh
    chown ec2-user:ec2-user /home/ec2-user/connect-to-db.sh
  EOF
  )

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-bastion"
    Tier = "management"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# IAM Role for Bastion Host
resource "aws_iam_role" "bastion" {
  count = length(var.allowed_ssh_cidrs) > 0 ? 1 : 0

  name = "${local.name_prefix}-bastion-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-bastion-role"
    Tier = "security"
  })
}

# IAM Instance Profile for Bastion
resource "aws_iam_instance_profile" "bastion" {
  count = length(var.allowed_ssh_cidrs) > 0 ? 1 : 0

  name = "${local.name_prefix}-bastion-profile"
  role = aws_iam_role.bastion[0].name

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-bastion-profile"
    Tier = "security"
  })
}

# Variable for key pair (optional)
variable "key_pair_name" {
  type        = string
  description = "Name of the EC2 key pair for bastion host access"
  default     = null
}