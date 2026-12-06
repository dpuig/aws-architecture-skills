# Diagram fixture: resources built inside child modules.
#
# Every placement here crosses a module boundary, which is the path a
# module-composed architecture takes and the renderer previously could not
# follow. What run.sh asserts:
#
#   module subnets          inside aws_vpc.main, via var.vpc_id
#   aws_lb.app              spans the app tier's AZs, via a module output
#   aws_instance.pinned     placement UNKNOWN: it narrows a module output to
#                           one key, which plan.json cannot resolve. Drawing it
#                           across both AZs would show a single-AZ instance as
#                           multi-AZ.
#   rule -> module SG       an edge into a module, from the root
#   module.edge (no key)    a single-instance module output resolves too

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region                      = "eu-west-1"
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
}

module "net" {
  for_each = {
    app  = { a = "10.0.1.0/24", b = "10.0.2.0/24" }
    data = { a = "10.0.11.0/24", b = "10.0.12.0/24" }
  }
  source = "./modules/net"
  vpc_id = aws_vpc.main.id
  cidrs  = each.value
}

module "edge" {
  source = "./modules/edge"
  vpc_id = aws_vpc.main.id
}

resource "aws_lb" "app" {
  name               = "app"
  internal           = true
  load_balancer_type = "application"
  subnets            = module.net["app"].subnet_ids
  security_groups    = [module.edge.security_group_id]
}

resource "aws_instance" "pinned" {
  ami           = "ami-12345678"
  instance_type = "t3.micro"
  subnet_id     = module.net["data"].subnet_by_az["a"]
}

resource "aws_vpc_security_group_ingress_rule" "app_from_edge" {
  security_group_id            = module.net["app"].security_group_id
  referenced_security_group_id = module.edge.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "app tier from edge"
}
