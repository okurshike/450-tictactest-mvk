terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

# Der Provider (Region, Tags Environment/Project) kommt aus dem Root-Modul der Umgebung (infra/envs/*).

locals {
  # Namen, die AWS nur mit Neuerstellung ändern kann (Key Pair, Security Group, Bucket)
  name = coalesce(var.resource_name, "tictactest-${var.environment}")
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# Im Learner Lab sind eigene IAM-Rollen verboten. Das vorhandene Profil gibt der Instanz
# AWS-Zugriff (z. B. für SSM) ohne Access Keys auf der Instanz.
data "aws_iam_instance_profile" "lab" {
  name = "LabInstanceProfile"
}

resource "aws_key_pair" "tictactest" {
  key_name   = local.name
  public_key = file(pathexpand(var.public_key_path))
}

resource "aws_security_group" "tictactest" {
  name        = local.name
  description = "TicTacTest web console"

  # nginx: Webkonsole und Versionsabfrage, muss für alle Spielenden offen sein
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Nur zur Fehlersuche, nur von der eigenen IP, und nur wenn ssh_cidr gesetzt ist (prod: nie).
  # ttyd (7681) ist nicht offen, nur über nginx erreichbar.
  dynamic "ingress" {
    for_each = var.ssh_cidr == null ? [] : [var.ssh_cidr]
    content {
      description = "SSH"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = [ingress.value]
    }
  }

  # Pakete, ttyd, JARs von GitHub und SSM brauchen ausgehende Verbindungen
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "tictactest" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.tictactest.key_name
  vpc_security_group_ids = [aws_security_group.tictactest.id]
  iam_instance_profile   = data.aws_iam_instance_profile.lab.name

  # Richtet nur die Laufzeit ein. Welche Version läuft, entscheidet das Deployment
  # (/etc/tictactest.env), deshalb steht hier keine Version.
  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    github_repo     = var.github_repo
    ttyd_version    = var.ttyd_version
    ttyd_sha256     = var.ttyd_sha256
    frontend_origin = "http://${aws_s3_bucket_website_configuration.frontend.website_endpoint}"
  })
  # user_data läuft nur beim ersten Start. Ohne Neuerstellung würde eine Änderung nie wirken.
  user_data_replace_on_change = true

  # EC2-Löschschutz: tofu destroy und Terminate in der Konsole schlagen fehl, bis er abgeschaltet ist
  disable_api_termination = var.protect

  # most_recent liefert nach jedem neuen Amazon-Linux-Image eine andere AMI, das würde die Instanz
  # bei jedem plan ersetzen. Neues Image nur gezielt: tofu apply -replace=module.tictactest.aws_instance.tictactest
  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "tictactest-${var.environment}"
  }
}

# Feste Adresse: überlebt Neustarts im Learner Lab und sogar eine neu erstellte Instanz
resource "aws_eip" "tictactest" {
  domain = "vpc"
  tags = {
    Name = "tictactest-${var.environment}"
  }
}

resource "aws_eip_association" "tictactest" {
  instance_id   = aws_instance.tictactest.id
  allocation_id = aws_eip.tictactest.id
}
