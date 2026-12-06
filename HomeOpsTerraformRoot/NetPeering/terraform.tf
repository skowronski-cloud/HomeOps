terraform {
  required_providers {
    routeros = {
      source = "terraform-routeros/routeros"
    }
    restapi = {
      source = "Mastercard/restapi"
    }
    random = {
      source = "hashicorp/random"
    }
    kubernetes = {
      source = "hashicorp/kubernetes"
    }
  }
}
