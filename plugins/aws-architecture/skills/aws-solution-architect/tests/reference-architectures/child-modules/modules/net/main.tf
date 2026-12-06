variable "vpc_id" {
  type = string
}

variable "cidrs" {
  type = map(string)
}

resource "aws_subnet" "this" {
  for_each                = var.cidrs
  vpc_id                  = var.vpc_id
  cidr_block              = each.value
  availability_zone       = "eu-west-1${each.key}"
  map_public_ip_on_launch = false
}

resource "aws_security_group" "this" {
  vpc_id      = var.vpc_id
  description = "tier"
}

output "subnet_ids" {
  value = [for s in aws_subnet.this : s.id]
}

output "subnet_by_az" {
  value = { for k, s in aws_subnet.this : k => s.id }
}

output "security_group_id" {
  value = aws_security_group.this.id
}

# Indexed by each.key: plan.json records `aws_subnet.this` plus `each.key`, with
# the key lost. The association must render as placement unknown, never as
# spanning every subnet of the collection.
resource "aws_route_table" "this" {
  for_each = var.cidrs
  vpc_id   = var.vpc_id
}

resource "aws_route_table_association" "this" {
  for_each       = var.cidrs
  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.this[each.key].id
}
