output "harness_name" {
  value = aws_bedrockagentcore_harness.ops_assistant.harness_name
}

output "harness_arn" {
  value = aws_bedrockagentcore_harness.ops_assistant.arn
}

output "harness_tools" {
  description = "What the agent can use right now. Empty before step 2."
  value       = local.allowed_tools
}

output "orders_api_function" {
  value = aws_lambda_function.orders_api.function_name
}

output "orders_api_log_group" {
  value = aws_cloudwatch_log_group.orders_api.name
}

output "ops_gateway_arn" {
  value = aws_bedrockagentcore_gateway.ops.gateway_arn
}

output "ops_gateway_url" {
  value = aws_bedrockagentcore_gateway.ops.gateway_url
}

# ---------- values you need for the consent portal (console step) ----------
output "github_gateway_id" {
  value = try(aws_bedrockagentcore_gateway.github[0].gateway_id, null)
}

output "github_oauth_callback_url" {
  description = "Paste into your GitHub OAuth App as the Authorization callback URL."
  value       = try(aws_bedrockagentcore_oauth2_credential_provider.github[0].callback_url, null)
}

output "cognito_oidc_provider_name" {
  description = "Pick this as the IdP credential provider when you create the consent portal."
  value       = try(aws_bedrockagentcore_oauth2_credential_provider.cognito[0].name, null)
}

output "cognito_app_client_id" {
  description = "Use as the audience when you create the consent portal."
  value       = try(aws_cognito_user_pool_client.demo[0].id, null)
}

output "cognito_hosted_domain" {
  value = try("https://${aws_cognito_user_pool_domain.demo[0].domain}.auth.${local.region}.amazoncognito.com", null)
}

output "console_links" {
  value = {
    agentcore     = "https://console.aws.amazon.com/bedrock-agentcore/home?region=${local.region}"
    observability = "https://console.aws.amazon.com/bedrock-agentcore/observability?region=${local.region}"
    genai_cw      = "https://console.aws.amazon.com/cloudwatch/home?region=${local.region}#/gen-ai-observability/agent-core/agents"
    orders_logs   = "https://console.aws.amazon.com/cloudwatch/home?region=${local.region}#logsV2:log-groups/log-group/${replace(aws_cloudwatch_log_group.orders_api.name, "/", "$252F")}"
  }
}
