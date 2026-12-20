# Build it from scratch

This guide builds the whole demo in a fresh AWS account, step by step, in a Linux or macOS terminal (bash). On Windows, use WSL.
Time: about 30 minutes. Cost: a few cents if you destroy it the same day.

## 1. What runs where

There is no website and no server in this demo. Everything is a managed AWS service.

| Piece | What it really is | Where it runs | Who calls it |
|---|---|---|---|
| `orders-api` | The "application". A Python Lambda (`src/orders_api.py`) that reads one order from DynamoDB | AWS Lambda | You (`scripts/make-errors.sh`) and the agent (tool `get_order`) |
| `orders-prod` | The real orders table with order 42 and 101 | DynamoDB | `orders-api` |
| `orders-prod-old` | Does not exist. That is the bug | Nowhere | `orders-api` tries and fails |
| `get_errors` | A second Lambda (`src/get_errors.py`). Reads the `orders-api` log group and returns the top 5 ERROR lines | AWS Lambda | The agent only (tool `get_errors`) |
| Log group | `/aws/lambda/rwp-orders-api`. Every failed call writes an ERROR line here | CloudWatch Logs | `orders-api` writes, `get_errors` reads |
| Gateway | `rwp-ops-tools-gw`. Turns the two Lambdas into MCP tools | AgentCore | The harness |
| Harness | `rwp_ops_assistant`. The agent: model + system prompt + tools. No code | AgentCore (managed microVM per session) | You, through `ask.py` or the console |
| Memory | Created by the harness. Short-term chat plus long-term facts and summaries | AgentCore | The harness |
| Traces | Every model call and tool call, with time and cost | CloudWatch, X-Ray | You, in the console |

### The request path

```text
You (laptop)
  │  python scripts/ask.py "Why is orders-api failing?"
  │  = boto3 bedrock-agentcore invoke_harness (signed with your IAM user)
  ▼
Harness  rwp_ops_assistant  (model Amazon Ergo 1.0 + system prompt)
  │  model decides: "I need a tool"
  │  signed with the harness IAM role
  ▼
Gateway  rwp-ops-tools-gw  (MCP, AWS_IAM)
  │  tool name ops___get_errors      tool name orders___get_order
  ▼                                  ▼
Lambda get_errors                    Lambda orders-api
  │  logs:FilterLogEvents              │  dynamodb:GetItem
  ▼                                  ▼
CloudWatch log group                 DynamoDB table (DB_TABLE)
```

The answer goes back the same way. The harness saves the chat in memory and sends traces to CloudWatch.

### Who is allowed to do what (IAM)

| Role | Can do | Cannot do |
|---|---|---|
| Harness role | Call the model, call only `rwp-ops-tools-gw`, read only its own memory | Call Lambda directly, change anything |
| Gateway role | Invoke only the two Lambdas | Anything else |
| `get_errors` role | Read only the `orders-api` log group | Read other logs, touch DynamoDB |
| `orders-api` role | `GetItem` on DynamoDB | Write or delete items |

So the agent can find the bug but cannot fix it. A human fixes it.

## 2. Before you start

Install these once:

| Tool | Check |
|---|---|
| AWS CLI v2 | `aws --version` |
| Terraform 1.9 or newer | `terraform version` |
| Python 3.12 | `python3 --version` |
| Git | `git --version` |

Then:

1. Sign in with an IAM user or SSO profile that can create IAM roles, Lambda, DynamoDB, CloudWatch and AgentCore resources.
2. Use region `us-east-1`.
3. In the Bedrock console, open **Model access** and make sure **Amazon Ergo 1.0** is available.

```bash
aws configure
```

```bash
aws sts get-caller-identity
```

## 3. Get the code

```bash
git clone https://github.com/khajaSabik/agentcore-oncall-agent.git
```

```bash
cd agentcore-oncall-agent/infra
```

## 4. Settings

```bash
cp terraform.tfvars.example terraform.tfvars
```

Open `terraform.tfvars` and keep it simple for the first build:

```hcl
region      = "us-east-1"
name_prefix = "rwp"
model_id    = "global.amazon.ergo-1.0"

enable_github      = false   # GitHub OAuth path off
attach_ops_gateway = false   # agent starts with no tools

# false if Transaction Search is already on in this account
enable_transaction_search = true
```

`terraform.tfvars` is in `.gitignore`. Never commit it.

## 5. Build the infrastructure

```bash
terraform init
```

```bash
terraform plan
```

```bash
terraform apply
```

Type `yes`. This creates the table, both Lambdas, the gateway, the harness and the trace settings.

Check the outputs:

```bash
terraform output
```

## 6. Make the app fail

Call `orders-api` 25 times so its log group has fresh ERROR lines:

```bash
chmod +x scripts/make-errors.sh
./scripts/make-errors.sh
```

The script is just this loop:

```bash
FN=$(terraform output -raw orders_api_function)
for i in $(seq 1 25); do
  aws lambda invoke --function-name "$FN" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"order_id":"42"}' /tmp/out.json > /dev/null
done
```

See the errors yourself:

```bash
aws logs filter-log-events --log-group-name /aws/lambda/rwp-orders-api \
  --filter-pattern ERROR --max-items 3 --query "events[].message"
```

You should see `ResourceNotFoundException` for table `orders-prod-old`.

## 7. Talk to the agent with no tools

```bash
python3 -m venv .venv
```

```bash
source .venv/bin/activate
```

```bash
pip install -U boto3
```

```bash
python scripts/ask.py --new "Why is orders-api failing?"
```

Expected: the agent says it cannot see production data. Lesson: without tools, an agent is blind.

## 8. Give the agent its tools

```bash
terraform apply -var attach_ops_gateway=true
```

Ask again in the same session:

```bash
python scripts/ask.py "Why is orders-api failing? Check the logs."
```

Expected: you see `[tool] get_errors`, then a short root cause: `DB_TABLE` points to `orders-prod-old`, which does not exist.

```bash
python scripts/ask.py "What is the status of order 42?"
```

Expected: `[tool] get_order` returns an error, because the app is still broken.

## 9. Fix it as a human

```bash
aws lambda update-function-configuration --function-name rwp-orders-api \
  --environment "Variables={DB_TABLE=orders-prod}" --query "Environment"
```

```bash
python scripts/ask.py "Check order 42 again."
```

Expected: order 42, Rahim, Laptop stand, **SHIPPED**.

Note: the next `terraform apply` puts the bug back, because `lambda.tf` sets `DB_TABLE = "orders-prod-old"`. That is on purpose, so you can run the demo again.

## 10. Look inside

```bash
terraform output console_links
```

| Link | What you see |
|---|---|
| `observability` | Sessions, traces and spans: every model call and tool call, with time |
| `genai_cw` | Token use and cost per session |
| `agentcore` | The harness, gateway and memory in the AgentCore console |

Memory records (long-term facts the agent saved):

```bash
aws bedrock-agentcore-control list-memories --query "memories[].id"
```

```bash
aws bedrock-agentcore list-memory-records --memory-id <memory-id> \
  --namespace /actors/default/facts/ --query "memoryRecordSummaries[].content.text"
```

## 11. Clean up

```bash
terraform destroy
```

Also delete the memory the harness created, if it is still listed:

```bash
aws bedrock-agentcore-control list-memories --query "memories[].id"
```

## 12. If something breaks

| Problem | Fix |
|---|---|
| `invoke_harness` not found | `pip install -U boto3`, the AgentCore API is new |
| `AccessDeniedException` on the model | Enable the model in Bedrock Model access, or change `model_id` |
| Transaction Search error on apply | Set `enable_transaction_search = false`, it is already on |
| Agent says no errors | Run `./scripts/make-errors.sh` again. `get_errors` reads the last 60 minutes only |
| Agent still says "cannot see data" after step 8 | Start a new session: `python scripts/ask.py --new "..."` |
| Windows: `/aws/...` paths fail in Git Bash | Use WSL, or put `MSYS_NO_PATHCONV=1` before the command |
