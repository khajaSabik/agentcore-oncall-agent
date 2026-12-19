"""orders-api: a tiny service with a planted bug for the demo.

DB_TABLE points to a table that does not exist, so every call logs an ERROR.
"""
import os

import boto3

ddb = boto3.resource("dynamodb")


def lambda_handler(event, context):
    table = os.environ["DB_TABLE"]
    order_id = str((event or {}).get("order_id", "1"))
    try:
        resp = ddb.Table(table).get_item(Key={"order_id": order_id})
        order = resp.get("Item")
        if order is None:
            return {"ok": False, "order_id": order_id, "message": "order not found"}
        return {"ok": True, "order": order}
    except Exception as exc:  # demo: log and fail loudly
        print(f"ERROR orders-api: failed to read table {table} for order {order_id}: {exc}")
        if _called_by_agentcore_gateway(context):
            # Gateway hides raised errors as "internal error"; return the real reason so the agent can see it
            return {"ok": False, "order_id": order_id, "error": f"{type(exc).__name__}: {exc}", "table": table}
        raise


def _called_by_agentcore_gateway(context) -> bool:
    custom = getattr(getattr(context, "client_context", None), "custom", None) or {}
    return any("bedrockAgentCore" in key for key in custom)
