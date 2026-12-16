variable "prefix" {
  description = "Variant resource prefix: start of every resource name"
  type        = string
  default     = "dv-dinmukhamed-suleim-3523"
}

variable "region" {
  description = "AWS region (Learner Lab allows us-east-1 and us-west-2)"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Variant VPC range; every subnet is carved from it"
  type        = string
  default     = "10.43.0.0/16"
}

variable "instance_type" {
  description = "EC2 type of both k3s nodes"
  type        = string
  default     = "t3.large"
}

variable "k3s_channel" {
  description = "k3s release channel"
  type        = string
  default     = "stable"
}

variable "namespace" {
  description = "Kubernetes namespace of the app"
  type        = string
  default     = "dv-dinmukhamed-suleim-3523"
}

variable "instance_profile" {
  description = "Learner Lab cannot create IAM roles: nodes use the lab's existing instance profile"
  type        = string
  default     = "LabInstanceProfile"
}

variable "backup_retention_days" {
  description = "Variant: delete backups older than this many days"
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "CloudWatch log retention"
  type        = number
  default     = 14
}
