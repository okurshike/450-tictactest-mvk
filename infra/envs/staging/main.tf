# Umgebung staging: eigenes Verzeichnis = eigener State (terraform.tfstate hier, nicht im Repository).
# Die Ressourcen stehen nur einmal in modules/tictactest.
# shortcut: State liegt lokal und ist nicht geteilt, bei Arbeit im Team auf ein S3-Backend wechseln

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { Project = "tictactest", Environment = "staging" }
  }
}

variable "ssh_cidr" {
  type        = string
  description = "Eigene IP für SSH, z. B. 203.0.113.7/32"
}

module "tictactest" {
  source      = "../../modules/tictactest"
  environment = "staging"
  # Alte Namen behalten: neue Namen für Key Pair und Security Group würden die Instanz neu erstellen
  resource_name = "tictactest"
  ssh_cidr      = var.ssh_cidr
}

# Übernahme der bestehenden Umgebung (früher infra/): neue Adressen im Modul, gleiche Objekte in AWS.
# Ohne diese Blöcke würde tofu plan alles löschen und neu erstellen.
moved {
  from = random_id.frontend_bucket
  to   = module.tictactest.random_id.frontend_bucket
}
moved {
  from = terraform_data.frontend_bucket
  to   = module.tictactest.terraform_data.frontend_bucket
}
moved {
  from = aws_s3_bucket_website_configuration.frontend
  to   = module.tictactest.aws_s3_bucket_website_configuration.frontend
}
moved {
  from = aws_s3_bucket_public_access_block.frontend
  to   = module.tictactest.aws_s3_bucket_public_access_block.frontend
}
moved {
  from = aws_s3_bucket_policy.frontend
  to   = module.tictactest.aws_s3_bucket_policy.frontend
}
moved {
  from = aws_s3_object.config
  to   = module.tictactest.aws_s3_object.config
}
moved {
  from = aws_key_pair.tictactest
  to   = module.tictactest.aws_key_pair.tictactest
}
moved {
  from = aws_security_group.tictactest
  to   = module.tictactest.aws_security_group.tictactest
}
moved {
  from = aws_instance.tictactest
  to   = module.tictactest.aws_instance.tictactest
}
moved {
  from = aws_eip.tictactest
  to   = module.tictactest.aws_eip.tictactest
}
moved {
  from = aws_eip_association.tictactest
  to   = module.tictactest.aws_eip_association.tictactest
}
