"""Read-only, business-scoped AutoLedger AI assistant.

The model never receives database credentials and cannot execute SQL or mutate data.
Only a small permission-filtered business summary is sent to the Gemini API.
"""
import logging
import os

import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from psycopg2.extras import RealDictCursor

from backend.database import get_connection
from backend.security import get_business_context, has_permission

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/assistant", tags=["AI Assistant"])


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=2000)


def _columns(cursor, table_name: str) -> set[str]:
    cursor.execute(
        """
        SELECT column_name
        FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = %s
        """,
        (table_name,),
    )
    return {row["column_name"] for row in cursor.fetchall()}


def _business_snapshot(user: dict) -> dict:
    """Build only permission-approved, business-filtered aggregates."""
    business_id = user["business_id"]
    permissions = set(user.get("permissions", []))
    snapshot: dict = {
        "business_id": business_id,
        "role": user.get("role_name"),
        "data_scope": "Only aggregates from the selected active business are included.",
    }

    conn = get_connection()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            table_columns = {
                table: _columns(cur, table)
                for table in (
                    "suppliers", "customers", "purchases", "sales",
                    "purchase_items", "sale_items", "payments", "vehicle_inventory",
                )
            }

            if "suppliers.read" in permissions and {"supplier_id", "business_id"} <= table_columns["suppliers"]:
                cur.execute("SELECT COUNT(*) AS total FROM suppliers WHERE business_id = %s", (business_id,))
                snapshot["suppliers"] = dict(cur.fetchone())

            if "customers.read" in permissions and {"customer_id", "business_id"} <= table_columns["customers"]:
                cur.execute("SELECT COUNT(*) AS total FROM customers WHERE business_id = %s", (business_id,))
                snapshot["customers"] = dict(cur.fetchone())

            if "purchases.read" in permissions and {"purchase_id", "business_id", "total_amount"} <= table_columns["purchases"]:
                cur.execute(
                    """
                    SELECT COUNT(*) AS count,
                           COALESCE(SUM(total_amount), 0) AS total_amount
                    FROM purchases WHERE business_id = %s
                    """,
                    (business_id,),
                )
                snapshot["purchases"] = dict(cur.fetchone())

            if "sales.read" in permissions and {"sale_id", "business_id", "total_amount"} <= table_columns["sales"]:
                cur.execute(
                    """
                    SELECT COUNT(*) AS count,
                           COALESCE(SUM(total_amount), 0) AS total_amount
                    FROM sales WHERE business_id = %s
                    """,
                    (business_id,),
                )
                snapshot["sales"] = dict(cur.fetchone())

            if "payments.read" in permissions and {"payment_id", "business_id", "amount"} <= table_columns["payments"]:
                cur.execute(
                    """
                    SELECT COUNT(*) AS count, COALESCE(SUM(amount), 0) AS total_amount
                    FROM payments WHERE business_id = %s
                    """,
                    (business_id,),
                )
                snapshot["payments"] = dict(cur.fetchone())

            # Prefer the authoritative, tenant-scoped inventory table when it
            # is installed. Do not infer stock from the global vehicle registry.
            inventory_columns = table_columns["vehicle_inventory"]
            if (
                "inventory.read" in permissions
                and {"vehicle_id", "business_id", "stock_status"} <= inventory_columns
            ):
                cur.execute(
                    """
                    SELECT COUNT(*) AS total,
                           COUNT(*) FILTER (WHERE stock_status = 'AVAILABLE') AS available,
                           COUNT(*) FILTER (WHERE stock_status = 'RESERVED') AS reserved,
                           COUNT(*) FILTER (WHERE stock_status = 'SOLD') AS sold,
                           COUNT(*) FILTER (WHERE stock_status = 'UNDER_MAINTENANCE') AS under_maintenance,
                           COALESCE(SUM(asking_price) FILTER (WHERE stock_status = 'AVAILABLE'), 0) AS available_asking_value
                    FROM vehicle_inventory
                    WHERE business_id = %s
                    """,
                    (business_id,),
                )
                snapshot["inventory"] = dict(cur.fetchone())

            # Older approved schemas may not have a tenant-scoped inventory
            # table yet. In that case, report only transaction-derived counts
            # and label them as inferred rather than treating them as stock.
            if (
                "inventory.read" in permissions
                and not (
                    {"vehicle_id", "business_id", "stock_status"} <= table_columns["vehicle_inventory"]
                )
                and {"purchase_id", "business_id", "purchase_status"} <= table_columns["purchases"]
                and {"purchase_id", "vehicle_id", "business_id"} <= table_columns["purchase_items"]
                and {"sale_id", "business_id", "sale_status"} <= table_columns["sales"]
                and {"sale_id", "vehicle_id", "business_id"} <= table_columns["sale_items"]
            ):
                cur.execute(
                    """
                    WITH bought AS (
                        SELECT DISTINCT pi.vehicle_id
                        FROM purchase_items pi
                        JOIN purchases p ON p.purchase_id = pi.purchase_id
                        WHERE p.business_id = %s AND pi.business_id = %s
                          AND p.purchase_status = 'RECEIVED'
                    ),
                    sold AS (
                        SELECT DISTINCT si.vehicle_id
                        FROM sale_items si
                        JOIN sales s ON s.sale_id = si.sale_id
                        WHERE s.business_id = %s AND si.business_id = %s
                          AND s.sale_status = 'COMPLETED'
                    )
                    SELECT COUNT(*) AS acquired_vehicles,
                           COUNT(*) FILTER (WHERE sold.vehicle_id IS NULL) AS inferred_unsold_vehicles,
                           COUNT(*) FILTER (WHERE sold.vehicle_id IS NOT NULL) AS sold_vehicles
                    FROM bought
                    LEFT JOIN sold USING (vehicle_id)
                    """,
                    (business_id, business_id, business_id, business_id),
                )
                snapshot["inventory_transaction_summary"] = dict(cur.fetchone())
                snapshot["inventory_note"] = (
                    "Unsold stock is inferred from this business's received purchases minus its completed sales; "
                    "it is not a substitute for verified vehicle_inventory status."
                )
    finally:
        conn.close()

    return snapshot



@router.post("/chat")
def chat(payload: ChatRequest, user=Depends(get_business_context)):
    allowed = {
        "vehicles.read", "inventory.read", "suppliers.read", "customers.read",
        "purchases.read", "sales.read", "payments.read", "reports.financial",
    }
    if not (set(user.get("permissions", [])) & allowed or "*" in user.get("permissions", [])):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN,
            detail="Your business role does not have permission to use the AutoLedger assistant.")

    api_key = os.getenv("GROQ_API_KEY", "").strip()
    if not api_key:
        raise HTTPException(status_code=503,
            detail="Groq is not configured. Add GROQ_API_KEY to .env and restart AutoLedger.")

    try:
        snapshot = _business_snapshot(user)
    except Exception as exc:
        logger.exception("Could not build AutoLedger assistant context")
        raise HTTPException(status_code=503,
            detail="Business data is temporarily unavailable to the assistant.") from exc

    model = os.getenv("GROQ_MODEL", "openai/gpt-oss-120b").strip()
    system_prompt = (
        "You are AutoLedger Assistant. Answer in the same language as the user, including Roman Urdu. "
        "Use only the supplied permission-filtered business summary for factual figures. Never invent "
        "counts, prices, names, vehicles, or transactions. Clearly label inferred inventory values. "
        "Never request passwords, API keys, or secrets. Never generate or execute SQL. "
        "You are read-only: cannot create, edit, delete, approve, sell, purchase, or pay for anything. "
        "Never claim to have changed records. Respect the selected business and user's role."
    )

    import json
    user_content = (
        "Permission-filtered business summary (JSON): "
        + json.dumps(snapshot, default=str)
        + "\n\nUser question: " + payload.message.strip()
    )

    try:
        response = httpx.post(
            "https://api.groq.com/openai/v1/chat/completions",
            headers={"Authorization": f"Bearer {api_key}",
                     "Content-Type": "application/json"},
            json={
                "model": model,
                "messages": [
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_content},
                ],
                "temperature": 0.2,
                "max_tokens": 1200,
            },
            timeout=60.0,
        )
        if response.status_code >= 400:
            try:
                error_detail = response.json().get("error", {}).get("message", "Unknown Groq error")
            except (ValueError, AttributeError):
                error_detail = "Could not read Groq error response"
            logger.error("Groq assistant failed HTTP %s: %s",
                         response.status_code, str(error_detail)[:1000])
            raise HTTPException(status_code=502,
                detail="Groq could not complete the request. Check API access and model configuration.")

        body = response.json()
        answer = body["choices"][0]["message"]["content"].strip()
        if not answer:
            raise ValueError("Empty Groq assistant response")
        return {"answer": answer, "model": model}

    except HTTPException:
        raise
    except (httpx.HTTPError, KeyError, IndexError, TypeError, ValueError) as exc:
        logger.exception("AutoLedger Groq assistant request failed")
        raise HTTPException(status_code=502,
            detail="The AI assistant could not reach Groq. Try again shortly.") from exc
