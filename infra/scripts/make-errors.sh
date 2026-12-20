#!/usr/bin/env bash
# Calls the buggy orders-api N times so its log group has fresh ERROR lines.
# Usage: ./scripts/make-errors.sh [count] [region]
set -euo pipefail
COUNT="${1:-25}"
REGION="${2:-us-east-1}"
cd "$(dirname "$0")/.."
FN=$(terraform output -raw orders_api_function)
for i in $(seq 1 "$COUNT"); do
  aws lambda invoke --function-name "$FN" --region "$REGION" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"order_id":"42"}' /tmp/orders-api-out.json > /dev/null
done
echo "Invoked $FN $COUNT times. Errors should now be in the log group."
