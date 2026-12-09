variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Informe o ID esperado da conta AWS."
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "secondary_region" {
  type    = string
  default = "us-west-2"
}

variable "role" {
  type    = string
  default = "primary"
  validation {
    condition     = contains(["primary", "standby"], var.role)
    error_message = "Use primary ou standby."
  }
}

variable "source_db_arn" {
  type    = string
  default = null
}

variable "promoted" {
  type    = bool
  default = false
}

variable "lab_role" {
  type    = string
  default = "LabRole"
}

variable "node_type" {
  type    = string
  default = "t3.medium"
}

variable "primary_nodes" {
  type    = number
  default = 1
}

variable "db_class" {
  type    = string
  default = "db.t3.micro"
}

variable "replicate_volunteers" {
  type    = bool
  default = true
}

variable "dr_method" {
  type    = string
  default = "backup"
  validation {
    condition     = contains(["backup", "replica"], var.dr_method)
    error_message = "Use backup ou replica."
  }
}
