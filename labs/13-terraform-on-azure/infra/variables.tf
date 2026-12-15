variable "prefix" {
  description = "Short prefix for resource names, 3 to 8 lowercase letters or digits."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.prefix))
    error_message = "The prefix must be 3 to 8 lowercase letters or digits."
  }
}

variable "environment" {
  description = "Environment name. Drives naming and tags."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "The environment must be dev, test or prod."
  }
}

variable "location" {
  description = "Azure region for the resources."
  type        = string
}

variable "address_space" {
  description = "Address space of the virtual network."
  type        = string
  default     = "10.60.0.0/22"
}

variable "subnets" {
  description = "Subnets to create, as name => prefix length added to the address space (for example 2 makes a /24 out of a /22)."
  type        = map(number)
  default = {
    app  = 2
    data = 2
  }
}

variable "tags" {
  description = "Extra tags. Environment and ManagedBy are always added."
  type        = map(string)
  default     = {}
}
