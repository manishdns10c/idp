variable "bucket_name" {
  type        = string
  description = "Globally unique S3 bucket name"
}

variable "environment" {
  type        = string
  description = "Deployment environment"
  validation {
    condition     = contains(["dev", "staging", "production"], var.environment)
    error_message = "environment must be dev, staging, or production"
  }
}

variable "owner" {
  type        = string
  description = "Owning team or individual"
}

variable "versioning_enabled" {
  type        = bool
  description = "Enable S3 versioning"
  default     = false
}

variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "us-east-1"
}

variable "state_bucket" {
  type        = string
  description = "Terraform state S3 bucket (used for reference only)"
  default     = ""
}

variable "state_region" {
  type        = string
  description = "Terraform state S3 bucket region (used for reference only)"
  default     = ""
}
