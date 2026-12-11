terraform {
  required_version = ">= 1.5.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "ci_demo" {
  content  = "Terraform CI/CD pipeline validation test"
  filename          = "${path.module}/output.txt"
}