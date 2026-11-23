# Route 53 hosted zone for emperioautos.online.
#
# Kept in its own state on purpose: destroying the EKS cluster must never
# delete the zone, or the domain's name servers would change.
#
# Apply once by hand (not run by the pipeline):
#   cd bootstrap
#   terraform init
#   terraform apply
# Then copy the 4 name servers from the output into Namecheap
# (Domain List > Manage > Nameservers > Custom DNS).

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "final-project-26-bucket"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-north-1"
}

resource "aws_route53_zone" "main" {
  name    = "emperioautos.online"
  comment = "Pod 4 shop domain. Records are written by ExternalDNS in the EKS cluster."

  lifecycle {
    prevent_destroy = true
  }
}

output "name_servers" {
  description = "Paste these 4 name servers into Namecheap"
  value       = aws_route53_zone.main.name_servers
}

output "zone_id" {
  value = aws_route53_zone.main.zone_id
}
