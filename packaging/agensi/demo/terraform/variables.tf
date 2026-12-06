variable "aws_region" {
  description = "Deployment Region, from the brief."
  type        = string
  default     = "us-east-1"
}

variable "workload" {
  type    = string
  default = "customer-api"
}

variable "criticality" {
  description = "Tier from the brief. Drives ecs-canary capacity and health routing."
  type        = number
  default     = 1
}

variable "account_id" {
  description = "ASSUMPTION: target account ID, not given in the brief. Planning value only."
  type        = string
  default     = "111122223333"
}

variable "api_domain" {
  description = "ASSUMPTION: public hostname for the API, not given in the brief."
  type        = string
  default     = "api.example.com"
}

variable "image_tag" {
  description = "Immutable image tag of the release being deployed."
  type        = string
  default     = "1.0.0"
}

variable "container_port" {
  type    = number
  default = 8443
}

variable "db_app_user" {
  description = "Database role the API connects as, via IAM authentication."
  type        = string
  default     = "api_app"
}

variable "cloudfront_origin_prefix_list_id" {
  description = "AWS-managed prefix list com.amazonaws.global.cloudfront.origin-facing in the Region. Verify before applying."
  type        = string
  default     = "pl-3b927c52"
}

variable "elb_log_account_id" {
  description = "Elastic Load Balancing log-delivery account for the Region (us-east-1)."
  type        = string
  default     = "127311923021"
}
