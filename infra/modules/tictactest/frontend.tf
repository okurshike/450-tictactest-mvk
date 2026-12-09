# Statisches Frontend als S3 Static Website. Öffentlich lesbar: hier darf nie etwas Geheimes liegen.
# Kein aws_s3_bucket: der Provider liest dabei immer die Object-Lock-Konfiguration,
# und das verbietet die Service Control Policy des Learner Labs (AccessDenied).
# Darum legt die AWS CLI den Bucket an und löscht ihn bei tofu destroy samt Inhalt.
# Zufälliger Suffix statt bucket_prefix: Bucket-Namen sind weltweit eindeutig
resource "random_id" "frontend_bucket" {
  byte_length = 4
}

resource "terraform_data" "frontend_bucket" {
  input            = "${local.name}-frontend-${random_id.frontend_bucket.hex}"
  triggers_replace = [random_id.frontend_bucket.hex] # neuer Name = neuer Bucket, sonst laufen die Provisioner nicht

  provisioner "local-exec" {
    command = "aws s3 mb s3://${self.input} --region ${var.region}"
  }
  provisioner "local-exec" {
    when    = destroy
    command = "aws s3 rb s3://${self.input} --force"
  }
}

resource "aws_s3_bucket_website_configuration" "frontend" {
  bucket = terraform_data.frontend_bucket.output
  index_document {
    suffix = "index.html"
  }
}

# Mit Versionierung lassen sich überschriebene oder gelöschte Dateien wiederherstellen (prod)
resource "aws_s3_bucket_versioning" "frontend" {
  count  = var.protect ? 1 : 0
  bucket = terraform_data.frontend_bucket.output
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = terraform_data.frontend_bucket.output
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "frontend" {
  bucket = terraform_data.frontend_bucket.output
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::${terraform_data.frontend_bucket.output}/*"
    }]
  })
  depends_on = [aws_s3_bucket_public_access_block.frontend]
}

# Nur die Infrastruktur kennt die Adresse der Instanz, darum schreibt OpenTofu config.js.
# Das Frontend-Deployment muss diese Datei auslassen (aws s3 sync --exclude config.js).
resource "aws_s3_object" "config" {
  bucket        = terraform_data.frontend_bucket.output
  key           = "config.js"
  content_type  = "application/javascript"
  cache_control = "no-store"
  content = templatefile("${path.module}/templates/config.js.tftpl", {
    console_url = "http://${aws_eip.tictactest.public_ip}/"
    version_url = "http://${aws_eip.tictactest.public_ip}/version"
    environment = var.environment
  })
}
