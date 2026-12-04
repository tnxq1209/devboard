# DevBoard AWS Secrets Manager
#
# Uses the existing root AWS provider, backend, and var.region.
# Secret values are supplied through TF_VAR_* environment variables.
# Terraform 1.11+ and AWS provider 6.x support secret_string_wo.

variable "secrets_postgres_user" {
  description = "PostgreSQL username stored in Secrets Manager."
  type        = string
  sensitive   = true
}

variable "secrets_postgres_password" {
  description = "PostgreSQL password stored in Secrets Manager."
  type        = string
  sensitive   = true
}

variable "secrets_postgres_db" {
  description = "PostgreSQL database name stored in Secrets Manager."
  type        = string
  sensitive   = true
}

variable "secrets_cloudflare_api_token" {
  description = "Cloudflare API token used by ExternalDNS and cert-manager."
  type        = string
  sensitive   = true
}

# Increment the relevant version when rotating/updating a secret value.
variable "secrets_postgres_version" {
  description = "Version counter used to publish PostgreSQL secret updates."
  type        = number
  default     = 1
}

variable "secrets_cloudflare_version" {
  description = "Version counter used to publish Cloudflare secret updates."
  type        = number
  default     = 1
}
# Creates secret container in AWS Secrets Manager. Actual secret values are passed through aws_secretsmanager_secret_version resources below.
resource "aws_secretsmanager_secret" "postgres_credentials" {
  name                    = "devboard/postgres-credentials"
  description             = "DevBoard PostgreSQL credentials consumed by External Secrets Operator."
  recovery_window_in_days = 7

  tags = {
    Project     = "DevBoard"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}
# Actual secret password is passed through here and stores the actual secret value.
resource "aws_secretsmanager_secret_version" "postgres_credentials" {
  secret_id = aws_secretsmanager_secret.postgres_credentials.id

  secret_string_wo = jsonencode({
    POSTGRES_USER     = var.secrets_postgres_user
    POSTGRES_PASSWORD = var.secrets_postgres_password
    POSTGRES_DB       = var.secrets_postgres_db
  })

  secret_string_wo_version = var.secrets_postgres_version
}

# Creates secret container in AWS Secrets Manager. Actual secret values are passed through aws_secretsmanager_secret_version resources below.
resource "aws_secretsmanager_secret" "cloudflare_api_token" {
  name                    = "devboard/cloudflare-api-token"
  description             = "Cloudflare API token consumed by ExternalDNS and cert-manager."
  recovery_window_in_days = 7

  tags = {
    Project     = "DevBoard"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Actual secret token is passed through here and stores the actual secret value.
resource "aws_secretsmanager_secret_version" "cloudflare_api_token" {
  secret_id = aws_secretsmanager_secret.cloudflare_api_token.id

  secret_string_wo = jsonencode({
    api-token = var.secrets_cloudflare_api_token
  })

  secret_string_wo_version = var.secrets_cloudflare_version
}
