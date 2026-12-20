# Hire an On-Call Agent: Live on Amazon Bedrock AgentCore

An Ops Assistant agent that finds why a service is failing, built on Amazon Bedrock AgentCore with Terraform.

`orders-api` has a planted bug: its setting `DB_TABLE` points to `orders-prod-old`, a table that does not exist. You ask the agent about order 42. It calls its tools, reads the logs and names the wrong table. You fix the setting, and the agent confirms order 42 is SHIPPED.

Shown at the re:Invent 2026 Watch & Build Party Dhaka and AWS Student Community Day Dhaka 2026.

![Architecture](docs/architecture.svg)

## What is in this repo

| Path | What it is |
|---|---|
| `infra/` | Terraform for the whole demo: Lambda tools, Gateway, Harness, Observability |
| `infra/src/` | `orders_api.py` (the app with the bug) and `get_errors.py` (the log tool) |
| `infra/scripts/` | `ask.py` (chat with the agent from a terminal), `make-errors.sh` (fill the logs; `make-errors.ps1` for Windows) |
| `docs/BUILD-FROM-SCRATCH.md` | Build the whole demo in a fresh account, with every command, and what runs where |
| `docs/architecture.svg` | The architecture diagram |
| `slides/student-day/index.html` | The Student Community Day deck as a web page. Open it in a browser, use the arrow keys |
| `slides/agentcore-watch-party-2026.pptx` | The Watch Party deck |

## AgentCore parts used

| Part | In this demo |
|---|---|
| Harness | `rwp_ops_assistant`: model Amazon Ergo 1.0, a system prompt, one gateway, 20 steps max |
| Gateway | `rwp-ops-tools-gw`: MCP, IAM auth, tools `get_errors` and `get_order` |
| Memory | Created by the harness: short-term chat plus semantic and summary records |
| Identity | IAM roles. The Cognito and GitHub OAuth path is in `identity.tf` but off (`enable_github = false`) |
| Observability | Traces and cost per session in CloudWatch and X-Ray |

## Run it

You need an AWS account (us-east-1), Terraform 1.9+, an AWS CLI that knows AgentCore, Python 3.12 and Bedrock access to the model in `model_id`. Commands are bash (Linux, macOS or WSL). The full walkthrough is in [docs/BUILD-FROM-SCRATCH.md](docs/BUILD-FROM-SCRATCH.md).

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # edit it
terraform init
terraform apply
./scripts/make-errors.sh
```

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -U boto3
python scripts/ask.py "What is the status of order 42?"
python scripts/ask.py "Why is it failing? Check the orders-api logs."
```

Fix the bug, then ask about order 42 again:

```bash
aws lambda update-function-configuration --function-name rwp-orders-api \
  --environment "Variables={DB_TABLE=orders-prod}"
```

When you are done:

```bash
terraform destroy
```

## Make it proactive

The demo is reactive: a person asks first. A proactive version would use a CloudWatch alarm and an EventBridge rule to start a small Lambda that asks the same agent and sends the root cause to the on-call engineer by SNS. That part is not in this repo yet.

## Safety notes

- Never commit `terraform.tfvars`, `*.tfstate` or secrets. `.gitignore` blocks them.
- Pass the GitHub client secret only as an environment variable: `export TF_VAR_github_client_secret=...`.
- The agent reads production data but never changes it. A human applies the fix.
