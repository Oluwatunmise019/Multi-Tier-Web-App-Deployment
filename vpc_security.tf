# Default VPC Security Group - Restrict all traffic
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  # No ingress or egress rules - block all traffic
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-default-sg-restricted"
    Tier = "security"
  })
}