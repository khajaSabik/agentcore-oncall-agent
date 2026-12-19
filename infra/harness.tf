# ---------- execution role for the harness ----------
resource "aws_iam_role" "harness" {
  name = "${local.prefix}-ops-assistant-harness"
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

resource "aws_iam_role_policy" "harness" {
  role = aws_iam_role.harness.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # global inference profiles route across regions, so model ARNs are not region-pinned
        Sid      = "InvokeModel"
        Effect   = "Allow"
        Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
        Resource = "*"
      },
      {
        Sid      = "CallOnlyOurGateways"
        Effect   = "Allow"
        Action   = "bedrock-agentcore:InvokeGateway"
        Resource = concat([aws_bedrockagentcore_gateway.ops.gateway_arn], aws_bedrockagentcore_gateway.github[*].gateway_arn)
      },
      {
        # the harness creates its own short-term memory (memory/<harness_name>-xxxx) and reads it on every turn
        Sid    = "OwnMemory"
        Effect = "Allow"
        Action = [
          "bedrock-agentcore:CreateEvent",
          "bedrock-agentcore:GetEvent",
          "bedrock-agentcore:ListEvents",
          "bedrock-agentcore:DeleteEvent",
          "bedrock-agentcore:ListSessions",
          "bedrock-agentcore:ListActors",
          "bedrock-agentcore:GetMemory",
          "bedrock-agentcore:RetrieveMemoryRecords",
          "bedrock-agentcore:ListMemoryRecords",
        ]
        Resource = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:memory/${local.prefix}_ops_assistant-*"
      },
      {
        Sid    = "UserScopedTokens"
        Effect = "Allow"
        Action = [
          "bedrock-agentcore:GetWorkloadAccessToken",
          "bedrock-agentcore:GetWorkloadAccessTokenForJWT",
          "bedrock-agentcore:GetWorkloadAccessTokenForUserId",
          "bedrock-agentcore:GetResourceOauth2Token",
        ]
        Resource = "*"
      },
      {
        Sid      = "Observability"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams", "xray:PutTraceSegments", "xray:PutTelemetryRecords", "cloudwatch:PutMetricData"]
        Resource = "*"
      },
    ]
  })
}

# ---------- the agent: config only ----------
locals {
  ops_tool_name    = "ops_tools"
  github_tool_name = "github_tools"
  attach_github    = var.enable_github && var.attach_github_gateway

  allowed_tools = concat(
    var.attach_ops_gateway ? ["@${local.ops_tool_name}"] : [],
    local.attach_github ? ["@${local.github_tool_name}"] : [],
  )

  system_prompt = <<-EOT
    You are an on-call assistant for the orders-api service.
    When asked why something fails, call the get_errors tool first, then explain the root cause in at most 3 lines with the evidence.
    If you have no tool that shows logs, say clearly that you cannot see production data and do not guess.
    Only create a GitHub issue when the user asks, in repository ${var.github_repo}. Put the root cause, evidence and a suggested fix in the body.
    Never invent log lines.
  EOT
}

resource "aws_bedrockagentcore_harness" "ops_assistant" {
  harness_name       = "${local.prefix}_ops_assistant"
  execution_role_arn = aws_iam_role.harness.arn
  max_iterations     = 20
  timeout_seconds    = 300
  allowed_tools      = length(local.allowed_tools) > 0 ? local.allowed_tools : null

  model {
    bedrock_model_config {
      model_id = var.model_id
    }
  }

  system_prompt {
    text = local.system_prompt
  }

  # Demo step 2: terraform apply -var attach_ops_gateway=true
  dynamic "tool" {
    for_each = var.attach_ops_gateway ? [1] : []
    content {
      type = "agentcore_gateway"
      name = local.ops_tool_name
      config {
        agentcore_gateway {
          gateway_arn = aws_bedrockagentcore_gateway.ops.gateway_arn
          outbound_auth {
            aws_iam = true
          }
        }
      }
    }
  }

  # Demo step 3 (verify in a dry run): JWT gateway reached with an OAuth token from Cognito
  dynamic "tool" {
    for_each = local.attach_github ? [1] : []
    content {
      type = "agentcore_gateway"
      name = local.github_tool_name
      config {
        agentcore_gateway {
          gateway_arn = aws_bedrockagentcore_gateway.github[0].gateway_arn
          outbound_auth {
            oauth {
              provider_arn       = aws_bedrockagentcore_oauth2_credential_provider.cognito[0].credential_provider_arn
              scopes             = ["openid"]
              grant_type         = var.github_gateway_grant_type
              default_return_url = var.consent_portal_url != "" ? var.consent_portal_url : null
            }
          }
        }
      }
    }
  }

  depends_on = [aws_iam_role_policy.harness]
}
