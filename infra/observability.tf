# ---------- CloudWatch Transaction Search (spans as structured logs) ----------
# Account and region wide. Set enable_transaction_search = false if it is already on.
resource "aws_cloudwatch_log_resource_policy" "xray_spans" {
  count = var.enable_transaction_search ? 1 : 0

  policy_name = "${local.prefix}-transaction-search"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "TransactionSearchXRayAccess"
      Effect    = "Allow"
      Principal = { Service = "xray.amazonaws.com" }
      Action    = "logs:PutLogEvents"
      Resource = [
        "arn:aws:logs:${local.region}:${local.account_id}:log-group:aws/spans:*",
        "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/application-signals/data:*",
      ]
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:aws:xray:${local.region}:${local.account_id}:*" }
        StringEquals = { "aws:SourceAccount" = local.account_id }
      }
    }]
  })
}

resource "aws_xray_trace_segment_destination" "this" {
  count       = var.enable_transaction_search ? 1 : 0
  destination = "CloudWatchLogs"
  depends_on  = [aws_cloudwatch_log_resource_policy.xray_spans]
}

# ---------- gateway traces to X-Ray (shows up in AgentCore Observability) ----------
locals {
  traced_gateways = merge(
    { ops = aws_bedrockagentcore_gateway.ops.gateway_arn },
    var.enable_github ? { github = aws_bedrockagentcore_gateway.github[0].gateway_arn } : {},
  )
}

resource "aws_cloudwatch_log_delivery_destination" "xray" {
  name                      = "${local.prefix}-gateway-traces"
  delivery_destination_type = "XRAY"
}

resource "aws_cloudwatch_log_delivery_source" "gateway_traces" {
  for_each = local.traced_gateways

  name         = "${local.prefix}-${each.key}-gw-traces"
  log_type     = "TRACES"
  resource_arn = each.value
}

resource "aws_cloudwatch_log_delivery" "gateway_traces" {
  for_each = local.traced_gateways

  delivery_source_name     = aws_cloudwatch_log_delivery_source.gateway_traces[each.key].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.xray.arn

  # X-Ray delivery only works once traces go to CloudWatch Logs (takes up to ~6 min)
  depends_on = [aws_xray_trace_segment_destination.this]
}
