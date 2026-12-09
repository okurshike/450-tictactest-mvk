# Umgebung prod: eigenes Verzeichnis = eigener State. Ein tofu destroy in envs/staging kennt nichts von hier.
# shortcut: State liegt lokal und ist nicht geteilt, bei Arbeit im Team auf ein S3-Backend wechseln

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { Project = "tictactest", Environment = "prod" }
  }
}

module "tictactest" {
  source      = "../../modules/tictactest"
  environment = "prod"
  # Kein ssh_cidr: Port 22 ist auf prod zu, Deployments laufen über SSM
  protect = true # Löschschutz der Instanz, Versionierung des Buckets
}
