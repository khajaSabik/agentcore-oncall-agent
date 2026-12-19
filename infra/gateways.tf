# ---------- service role that both gateways use to reach their targets ----------
resource "aws_iam_role" "gateway" {
  name = "${local.prefix}-agentcore-gateway"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "bedrock-agentcore.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "gateway" {
  role = aws_iam_role.gateway.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = [aws_lambda_function.get_errors.arn, aws_lambda_function.orders_api.arn] }],
      [for st in local.gateway_github_statements : st if var.enable_github],
    )
  })
}

locals {
  gateway_github_statements = [
    {
      # fetch the user's GitHub token from the AgentCore token vault
      Effect = "Allow"
      Action = [
        "bedrock-agentcore:GetWorkloadAccessToken",
        "bedrock-agentcore:GetWorkloadAccessTokenForJWT",
        "bedrock-agentcore:GetWorkloadAccessTokenForUserId",
        "bedrock-agentcore:GetResourceOauth2Token",
      ]
      Resource = ["*"]
    },
    {
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [try(aws_bedrockagentcore_oauth2_credential_provider.github[0].client_secret_arn, "*")]
    },
  ]
}

# ---------- Gateway 1: ops tools, IAM inbound auth (simplest for a harness) ----------
resource "aws_bedrockagentcore_gateway" "ops" {
  name            = "${local.prefix}-ops-tools-gw"
  description     = "Ops tools for the Ops Assistant demo"
  role_arn        = aws_iam_role.gateway.arn
  authorizer_type = "AWS_IAM"
  protocol_type   = "MCP"
}

resource "aws_bedrockagentcore_gateway_target" "get_errors" {
  name               = "ops"
  gateway_identifier = aws_bedrockagentcore_gateway.ops.gateway_id
  description        = "Reads orders-api error logs"

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      lambda {
        lambda_arn = aws_lambda_function.get_errors.arn

        tool_schema {
          inline_payload {
            name        = "get_errors"
            description = "Get the most frequent ERROR log lines of the orders-api service in the last N minutes. Use this first to find out why orders-api is failing."

            input_schema {
              type = "object"

              property {
                name        = "minutes"
                type        = "integer"
                description = "Look-back window in minutes. Default 60."
                required    = false
              }
            }
          }
        }
      }
    }
  }
}

# Second tool on the same gateway: look up one order through the real orders-api (read-only GetItem)
resource "aws_bedrockagentcore_gateway_target" "get_order" {
  name               = "orders"
  gateway_identifier = aws_bedrockagentcore_gateway.ops.gateway_id
  description        = "Looks up one order through the live orders-api"

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      lambda {
        lambda_arn = aws_lambda_function.orders_api.arn

        tool_schema {
          inline_payload {
            name        = "get_order"
            description = "Get one order by its ID by calling the live orders-api service. Read-only. Returns the order (customer, item, status, city) when the service is healthy, or an error when it is failing. Use it to check an order's status or to confirm the service works after a fix."

            input_schema {
              type = "object"

              property {
                name        = "order_id"
                type        = "string"
                description = "The order ID, for example 42"
                required    = true
              }
            }
          }
        }
      }
    }
  }
}

# ---------- Gateway 2: GitHub, Cognito JWT inbound auth (needed for the consent portal) ----------
resource "aws_bedrockagentcore_gateway" "github" {
  count = var.enable_github ? 1 : 0

  name            = "${local.prefix}-github-gw"
  description     = "GitHub actions on behalf of the signed-in user"
  role_arn        = aws_iam_role.gateway.arn
  authorizer_type = "CUSTOM_JWT"
  protocol_type   = "MCP"

  authorizer_configuration {
    custom_jwt_authorizer {
      discovery_url   = local.cognito_discovery_url
      allowed_clients = [aws_cognito_user_pool_client.demo[0].id]
    }
  }
}

locals {
  # Minimal OpenAPI for one GitHub call: create an issue
  github_openapi = {
    openapi = "3.0.1"
    info    = { title = "GitHub Issues (demo)", version = "1.0.0" }
    servers = [{ url = "https://api.github.com" }]
    paths = {
      "/repos/{owner}/{repo}/issues" = {
        post = {
          operationId = "create_issue"
          summary     = "Create a GitHub issue in a repository, as the signed-in user"
          parameters = [
            { name = "owner", in = "path", required = true, schema = { type = "string" }, description = "Repository owner" },
            { name = "repo", in = "path", required = true, schema = { type = "string" }, description = "Repository name" },
          ]
          requestBody = {
            required = true
            content = {
              "application/json" = {
                schema = {
                  type     = "object"
                  required = ["title"]
                  properties = {
                    title = { type = "string", description = "Short issue title" }
                    body  = { type = "string", description = "Issue description in markdown: root cause, evidence, suggested fix" }
                  }
                }
              }
            }
          }
          responses = { "201" = { description = "Issue created" } }
        }
      }
    }
  }
}

resource "aws_bedrockagentcore_gateway_target" "github" {
  count = var.enable_github ? 1 : 0

  name               = "github"
  gateway_identifier = aws_bedrockagentcore_gateway.github[0].gateway_id
  description        = "Create GitHub issues with the user's own OAuth token"

  credential_provider_configuration {
    oauth {
      provider_arn       = aws_bedrockagentcore_oauth2_credential_provider.github[0].credential_provider_arn
      scopes             = var.github_scopes
      grant_type         = "AUTHORIZATION_CODE" # 3-legged: the user must consent
      default_return_url = var.consent_portal_url != "" ? var.consent_portal_url : null
    }
  }

  target_configuration {
    mcp {
      open_api_schema {
        inline_payload {
          payload = jsonencode(local.github_openapi)
        }
      }
    }
  }
}
