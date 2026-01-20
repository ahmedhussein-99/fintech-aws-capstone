# 1. الحصول على قائمة بالـ Availability Zones المتاحة في المنطقة
data "aws_availability_zones" "available" {}

# 2. بناء الشبكة (VPC)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.0.0"

  name = "${var.project_name}-vpc"
  cidr = var.vpc_cidr

  # هنستخدم أول منطقتين متاحين (us-east-1a و us-east-1b)
  azs              = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnets   = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets  = ["10.0.11.0/24", "10.0.12.0/24"]
  database_subnets = ["10.0.21.0/24", "10.0.22.0/24"]

  create_database_subnet_group = true
  
  enable_nat_gateway = true
  single_nat_gateway = true # لتوفير التكلفة (NAT Gateway واحد لجميع المناطق)
  
  enable_dns_hostnames = true
  enable_dns_support   = true
}

# 3. بناء الـ VPC Endpoints (للأمان)
module "vpc_endpoints" {
  source  = "terraform-aws-modules/vpc/aws//modules/vpc-endpoints"
  version = "5.0.0"

  vpc_id = module.vpc.vpc_id

  endpoints = {
    s3 = {
      service      = "s3"
      service_type = "Gateway"
      route_table_ids = flatten([
        module.vpc.public_route_table_ids,
        module.vpc.private_route_table_ids
      ])
      tags = { Name = "${var.project_name}-s3-endpoint" }
    },
    secretsmanager = {
      service             = "secretsmanager"
      private_dns_enabled = true
      subnet_ids          = module.vpc.private_subnets
      security_group_ids  = [aws_security_group.vpc_endpoints.id]
    }
  }
}

# 4. Security Group خاص بالـ Endpoints
resource "aws_security_group" "vpc_endpoints" {
  name        = "${var.project_name}-vpc-endpoints-sg"
  description = "Allow TLS inbound traffic for VPC endpoints"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "TLS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }
}