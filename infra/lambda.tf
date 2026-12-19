# ---------- orders-api: the service with the planted bug ----------
data "archive_file" "orders_api" {
  type        = "zip"
  source_file = "${path.module}/src/orders_api.py"
  output_path = "${path.module}/.build/orders_api.zip"
}

resource "aws_cloudwatch_log_group" "orders_api" {
  name              = "/aws/lambda/${local.prefix}-orders-api"
  retention_in_days = 3
}

resource "aws_iam_role" "orders_api" {
  name = "${local.prefix}-orders-api"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "orders_api" {
  role = aws_iam_role.orders_api.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.orders_api.arn}:*" },
      { Effect = "Allow", Action = "dynamodb:GetItem", Resource = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/*" },
    ]
  })
}

resource "aws_lambda_function" "orders_api" {
  function_name    = "${local.prefix}-orders-api"
  role             = aws_iam_role.orders_api.arn
  runtime          = "python3.12"
  handler          = "orders_api.lambda_handler"
  filename         = data.archive_file.orders_api.output_path
  source_code_hash = data.archive_file.orders_api.output_base64sha256
  timeout          = 10

  environment {
    variables = {
      DB_TABLE = "orders-prod-old" # the planted bug: this table does not exist
    }
  }

  depends_on = [aws_cloudwatch_log_group.orders_api]
}

# ---------- get_errors: the tool the agent calls ----------
data "archive_file" "get_errors" {
  type        = "zip"
  source_file = "${path.module}/src/get_errors.py"
  output_path = "${path.module}/.build/get_errors.zip"
}

resource "aws_cloudwatch_log_group" "get_errors" {
  name              = "/aws/lambda/${local.prefix}-get-errors"
  retention_in_days = 3
}

resource "aws_iam_role" "get_errors" {
  name = "${local.prefix}-get-errors"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "get_errors" {
  role = aws_iam_role.get_errors.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.get_errors.arn}:*" },
      # read-only, and only the one log group it needs
      { Effect = "Allow", Action = "logs:FilterLogEvents", Resource = "${aws_cloudwatch_log_group.orders_api.arn}:*" },
    ]
  })
}

resource "aws_lambda_function" "get_errors" {
  function_name    = "${local.prefix}-get-errors"
  role             = aws_iam_role.get_errors.arn
  runtime          = "python3.12"
  handler          = "get_errors.lambda_handler"
  filename         = data.archive_file.get_errors.output_path
  source_code_hash = data.archive_file.get_errors.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      TARGET_LOG_GROUP = aws_cloudwatch_log_group.orders_api.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.get_errors]
}
