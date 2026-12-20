# Console demo (stage version, about 8 minutes)

Everything is already deployed. On stage you only click. No terraform, no terminal.
Region: **us-east-1**. Agent: `rwp_ops_assistant` on **Amazon Ergo 1.0**.

## Reset to the broken state (any time before the talk)

Puts `DB_TABLE` back to `orders-prod-old` (only the two Lambdas change, a few seconds, the harness is not touched):

```bash
terraform apply -auto-approve
```

Check it:

```bash
aws lambda get-function-configuration --function-name rwp-orders-api --region us-east-1 --query "Environment.Variables.DB_TABLE" --output text
```

Must print `orders-prod-old`. After this, do not run terraform again until the talk is over.

## 15 minutes before

Refill the logs (the tool looks back 60 minutes):

```bash
for i in $(seq 25); do aws lambda invoke --function-name rwp-orders-api --payload '{"order_id":"42"}' --cli-binary-format raw-in-base64-out /tmp/out.json --region us-east-1 >/dev/null; done
```

Open these tabs, logged in:

| Tab | Page |
|---|---|
| 1 | Lambda > `rwp-orders-api` > Configuration > Environment variables |
| 2 | Bedrock AgentCore > **Playground** > harness `rwp_ops_assistant`, endpoint `DEFAULT` |
| 3 | Bedrock AgentCore > Resources > **Gateways** > `rwp-ops-tools-gw` > target `ops` |
| 4 | Bedrock AgentCore > **Observability** |

## On stage

**1. The bug (1 min).** Tab 1: `DB_TABLE = orders-prod-old`.
Say: "This table does not exist. I broke it on purpose. Customers see failed orders."

**2. The agent (1 min).** Tab 2, **Configs** panel: Model `Ergo 1.0`, the system prompt, Tools `ops_tools`.
Say: "This is the whole agent. A model, a prompt, one tool. No server, no container, no code."

**3. Ask (2 min).** Tab 2, **New session**, type:

```text
Why are my orders failing?
```

Point at **Agent trace (1 step) > Ops Get Errors**. Click it: Input `{"minutes":60}`, Output `error_count`, `top_errors`.
Say: "Nobody told it which tool to use. It decided to read the logs, found the errors, and named the root cause and the exact line of code."

**4. Memory (1 min).** Same session, type:

```text
How do I fix it?
```

Say: "Same session, it remembers what it found. That is AgentCore Memory, created automatically for this agent."

**5. The tool (1 min).** Tab 3: the `get_errors` schema behind the gateway.
Say: "The tool is a normal Lambda. Gateway turns it into an MCP tool, with IAM auth. The agent can read logs, nothing else."

**5b. Fix it live (2 min).** Lambda > `rwp-orders-api` > **Configuration** > **Environment variables** > **Edit** > `DB_TABLE` = `orders-prod` > **Save** (wait for the green banner).
Then **Test** tab > `{"order_id":"42"}` > green result: Rahim, Laptop stand, SHIPPED, Dhaka.
Playground > **New session** > `What is the status of order 42?` > the agent calls `get_order` and confirms SHIPPED.
Say: "The agent found it, I fixed one setting, the agent confirms the customer's order works."

**6. Trace and cost (2 min).** Tab 2: **View observability** (top of the chat), or Tab 4 > newest session.
Show tokens (about 1,300), latency (about 3.6 s), and the spans: model call, tool call, model call.
Say: "Every step is traced. This is what one answer cost. Cost view is in preview, the numbers are estimates."

Back to slides.

## If something breaks

| Problem | Do this |
|---|---|
| "No errors found" | Refill the logs (command above), ask again |
| Playground slow or down | Play the backup recording |
| Agent answers without the tool | Ask: "Use your tools to check the orders-api logs and tell me why orders fail" |
