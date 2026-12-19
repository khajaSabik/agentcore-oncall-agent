variable "region" {
  description = "AWS region for the demo. us-east-1 is safest for the cost visibility preview."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Prefix for every resource name."
  type        = string
  default     = "rwp"
}

variable "model_id" {
  description = "Bedrock model for the harness. Must be enabled in your account."
  type        = string
  default     = "global.amazon.ergo-1.0"
}

# ---------- live demo switches ----------
variable "attach_ops_gateway" {
  description = "Step 2 of the demo: give the harness the get_errors tool. Start false, flip to true on stage."
  type        = bool
  default     = false
}

variable "enable_github" {
  description = "Create the GitHub consent path (Cognito, JWT gateway, GitHub OAuth). Needs github_client_id and github_client_secret."
  type        = bool
  default     = true
}

variable "attach_github_gateway" {
  description = "Step 3 of the demo: give the harness the create_issue tool through the JWT gateway. Verify in a dry run."
  type        = bool
  default     = false
}

variable "github_gateway_grant_type" {
  description = "Grant type the harness uses to get a token for the JWT gateway. Verify in your dry run."
  type        = string
  default     = "AUTHORIZATION_CODE"
}

# ---------- GitHub ----------
variable "github_client_id" {
  description = "Client ID of your GitHub OAuth App."
  type        = string
  default     = ""
}

variable "github_client_secret" {
  description = "Client secret of your GitHub OAuth App. Pass with TF_VAR_github_client_secret, never commit it."
  type        = string
  default     = ""
  sensitive   = true
}

variable "github_repo" {
  description = "Demo repo as owner/name, used in the system prompt."
  type        = string
  default     = "your-github-user/orders-api-demo"
}

variable "github_scopes" {
  description = "GitHub OAuth scopes the agent asks the user to consent to."
  type        = list(string)
  default     = ["public_repo"]
}

# ---------- Cognito / consent portal ----------
variable "demo_user_email" {
  description = "Email of the demo user in Cognito. Cognito emails a temporary password."
  type        = string
  default     = ""
}

variable "consent_portal_url" {
  description = "Fill in after you create the consent portal in the console, then apply again. Adds <url>/callback to Cognito."
  type        = string
  default     = ""
}

# ---------- observability ----------
variable "enable_transaction_search" {
  description = "Turn on CloudWatch Transaction Search (account and region wide). Set false if it is already on."
  type        = bool
  default     = true
}
