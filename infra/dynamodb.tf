# ---------- the CORRECT table, for the "fix it live" moment ----------
# orders-api points at orders-prod-old (missing). On stage, change DB_TABLE to orders-prod in the console.
# A later `terraform apply` puts the bug back (DB_TABLE is managed in lambda.tf).
resource "aws_dynamodb_table" "orders" {
  name         = "orders-prod"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }
}

# Sample orders (strings only, so the Lambda can return them as JSON)
locals {
  sample_orders = {
    "42"  = { customer = "Rahim", item = "Laptop stand", status = "SHIPPED", city = "Dhaka" }
    "101" = { customer = "Karim", item = "USB-C hub", status = "PROCESSING", city = "Chattogram" }
  }
}

resource "aws_dynamodb_table_item" "orders" {
  for_each   = local.sample_orders
  table_name = aws_dynamodb_table.orders.name
  hash_key   = aws_dynamodb_table.orders.hash_key

  item = jsonencode({
    order_id = { S = each.key }
    customer = { S = each.value.customer }
    item     = { S = each.value.item }
    status   = { S = each.value.status }
    city     = { S = each.value.city }
  })
}

output "orders_table" {
  value = aws_dynamodb_table.orders.name
}
