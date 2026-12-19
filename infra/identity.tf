# ---------- Cognito: the identity provider for the JWT gateway and the consent portal ----------
resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "aws_cognito_user_pool" "demo" {
  count = var.enable_github ? 1 : 0

  name                     = "${local.prefix}-consent-users"
  auto_verified_attributes = ["email"]

  admin_create_user_config {
    allow_admin_create_user_only = true
  }
}

resource "aws_cognito_user_pool_domain" "demo" {
  count = var.enable_github ? 1 : 0

  domain       = "${local.prefix}-consent-${random_string.suffix.result}"
  user_pool_id = aws_cognito_user_pool.demo[0].id
}

resource "aws_cognito_user_pool_client" "demo" {
  count = var.enable_github ? 1 : 0

  name                                 = "${local.prefix}-consent-client"
  user_pool_id                         = aws_cognito_user_pool.demo[0].id
  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  explicit_auth_flows                  = ["ALLOW_USER_SRP_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]

  # The consent portal callback is added once you know the portal URL (second apply).
  callback_urls = var.consent_portal_url != "" ? ["${trimsuffix(var.consent_portal_url, "/")}/callback"] : ["https://localhost/callback"]
}

resource "aws_cognito_user" "demo" {
  count = var.enable_github && var.demo_user_email != "" ? 1 : 0

  user_pool_id             = aws_cognito_user_pool.demo[0].id
  username                 = "demo"
  desired_delivery_mediums = ["EMAIL"] # Cognito emails a temporary password
  attributes = {
    email          = var.demo_user_email
    email_verified = "true"
  }
}

locals {
  cognito_discovery_url = var.enable_github ? "https://cognito-idp.${local.region}.amazonaws.com/${aws_cognito_user_pool.demo[0].id}/.well-known/openid-configuration" : ""
}

# ---------- AgentCore Identity: OIDC provider for Cognito (consent portal prerequisite) ----------
resource "aws_bedrockagentcore_oauth2_credential_provider" "cognito" {
  count = var.enable_github ? 1 : 0

  name                       = "${local.prefix}-cognito-oidc"
  credential_provider_vendor = "CustomOauth2"

  oauth2_provider_config {
    custom_oauth2_provider_config {
      client_id     = aws_cognito_user_pool_client.demo[0].id
      client_secret = aws_cognito_user_pool_client.demo[0].client_secret

      oauth_discovery {
        discovery_url = local.cognito_discovery_url
      }
    }
  }
}

# ---------- AgentCore Identity: GitHub outbound OAuth ----------
resource "aws_bedrockagentcore_oauth2_credential_provider" "github" {
  count = var.enable_github ? 1 : 0

  name                       = "${local.prefix}-github-oauth"
  credential_provider_vendor = "GithubOauth2"

  oauth2_provider_config {
    github_oauth2_provider_config {
      client_id     = var.github_client_id
      client_secret = var.github_client_secret
    }
  }

  lifecycle {
    precondition {
      condition     = var.github_client_id != "" && var.github_client_secret != ""
      error_message = "enable_github is true: set github_client_id in terraform.tfvars and TF_VAR_github_client_secret in your shell, or set enable_github = false."
    }
  }
}
