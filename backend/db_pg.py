"""
Unified PostgreSQL database adapter for pixelka_core & pixelka_bot (pixelka_db).
Uses psycopg 3 with clean transactions and Russian full-text search on pixelka_user_facts.
"""

import os
import re
import secrets
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import Any, Optional

import psycopg
from psycopg.rows import dict_row

try:
    from backend.quota import (
        AD_REWARD_BONUS,
        DAILY_REQUEST_LIMIT,
        IMAGE_REQUEST_COST,
        build_quota_payload,
        utc_today,
    )
except ImportError:
    from quota import (
        AD_REWARD_BONUS,
        DAILY_REQUEST_LIMIT,
        IMAGE_REQUEST_COST,
        build_quota_payload,
        utc_today,
    )

DATABASE_URL = os.getenv("DATABASE_URL", "").strip().replace("postgresql+asyncpg://", "postgresql://")


class UnifiedPostgresDB:
    def __init__(self, dsn: str = DATABASE_URL) -> None:
        self.dsn = dsn
        self._quota_schema_ready = False

    def _connect(self) -> psycopg.Connection:
        if not self.dsn:
            raise RuntimeError("DATABASE_URL environment variable is required")
        return psycopg.connect(self.dsn, row_factory=dict_row, connect_timeout=5)

    def ensure_quota_schema(self) -> None:
        if self._quota_schema_ready or not self.dsn:
            return
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    ALTER TABLE pixelka_accounts
                        ADD COLUMN IF NOT EXISTS daily_requests_used INTEGER NOT NULL DEFAULT 0,
                        ADD COLUMN IF NOT EXISTS daily_bonus_requests INTEGER NOT NULL DEFAULT 0,
                        ADD COLUMN IF NOT EXISTS daily_reset_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'utc')::date
                    """
                )
            conn.commit()
        self._quota_schema_ready = True

    def ping(self) -> bool:
        try:
            with self._connect() as conn:
                with conn.cursor() as cur:
                    cur.execute("SELECT 1")
            return True
        except Exception:
            return False

    # -------------------- Accounts & Telegram Link --------------------

    def ensure_device_account(self, device_id: str) -> dict[str, Any]:
        ref_code = f"PIX{secrets.token_hex(4).upper()}"
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO pixelka_accounts (device_id, referral_code)
                    VALUES (%s, %s)
                    ON CONFLICT (device_id) DO UPDATE SET updated_at = (NOW() AT TIME ZONE 'utc')
                    RETURNING id::text AS account_id, telegram_chat_id, device_id,
                              subscription_level, requests_used, generated_image,
                              end_date, requests_month_start, referral_code, referral_balance
                    """,
                    (device_id, ref_code),
                )
                row = cur.fetchone()
            conn.commit()
        return dict(row)

    def ensure_telegram_account(self, telegram_chat_id: int) -> dict[str, Any]:
        """Creates or fetches a unified pixelka_accounts row for a Telegram user, syncing legacy subscription/facts if present."""
        ref_code = f"PIX{secrets.token_hex(4).upper()}"
        with self._connect() as conn:
            with conn.cursor() as cur:
                # Check legacy pixelka_subscriptions for subscription level / referral code
                cur.execute(
                    """
                    SELECT subscription_level, start_date, end_date, requests_used,
                           requests_month_start, generated_image, referral_code,
                           referred_by, referral_balance, response_mode
                    FROM pixelka_subscriptions
                    WHERE chat_id = %s
                    """,
                    (telegram_chat_id,),
                )
                sub = cur.fetchone()
                sub_level = (sub["subscription_level"] if sub and sub.get("subscription_level") else "Free")
                sub_ref = (sub["referral_code"] if sub and sub.get("referral_code") else None) or ref_code
                # Avoid referral_code unique collision with another account
                cur.execute(
                    "SELECT 1 FROM pixelka_accounts WHERE referral_code = %s AND (telegram_chat_id IS NULL OR telegram_chat_id <> %s)",
                    (sub_ref, telegram_chat_id),
                )
                if cur.fetchone():
                    sub_ref = ref_code

                cur.execute(
                    """
                    INSERT INTO pixelka_accounts (
                        telegram_chat_id, subscription_level, start_date, end_date,
                        requests_used, requests_month_start, generated_image,
                        referral_code, referred_by, referral_balance, response_mode
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (telegram_chat_id) DO UPDATE SET
                        subscription_level = CASE
                            WHEN EXCLUDED.subscription_level = 'Basic' THEN 'Basic'
                            ELSE pixelka_accounts.subscription_level
                        END,
                        end_date = COALESCE(EXCLUDED.end_date, pixelka_accounts.end_date),
                        updated_at = (NOW() AT TIME ZONE 'utc')
                    RETURNING id::text AS account_id, telegram_chat_id, device_id,
                              subscription_level, requests_used, generated_image,
                              end_date, requests_month_start, referral_code, referral_balance
                    """,
                    (
                        telegram_chat_id,
                        sub_level,
                        sub.get("start_date") if sub else None,
                        sub.get("end_date") if sub else None,
                        int(sub.get("requests_used") or 0) if sub else 0,
                        sub.get("requests_month_start") if sub else None,
                        int(sub.get("generated_image") or 0) if sub else 0,
                        sub_ref,
                        sub.get("referred_by") if sub else None,
                        int(sub.get("referral_balance") or 0) if sub else 0,
                        (sub.get("response_mode") or "auto") if sub else "auto",
                    ),
                )
                row = cur.fetchone()
                acc_id = row["account_id"]

                # Backfill any legacy Telegram rows (messages/facts/reminders) missing account_id
                for tbl in ("pixelka_messages", "pixelka_user_facts", "pixelka_reminders"):
                    cur.execute(
                        f"UPDATE {tbl} SET account_id = %s::uuid WHERE chat_id = %s AND account_id IS NULL",
                        (acc_id, telegram_chat_id),
                    )
            conn.commit()
        return dict(row)

    def get_account(self, account_id: str) -> Optional[dict[str, Any]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id::text AS account_id, telegram_chat_id, device_id,
                           subscription_level, requests_used, generated_image,
                           end_date, requests_month_start, referral_code, referral_balance
                    FROM pixelka_accounts
                    WHERE id = %s::uuid
                    """,
                    (account_id,),
                )
                row = cur.fetchone()
        return dict(row) if row else None

    def create_link_code(self, account_id: str, ttl_minutes: int = 30) -> str:
        code = "PX-" + secrets.token_hex(3).upper()
        expires = datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(minutes=ttl_minutes)
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO pixelka_link_codes (code, account_id, expires_at)
                    VALUES (%s, %s::uuid, %s)
                    """,
                    (code, account_id, expires),
                )
            conn.commit()
        return code

    def link_telegram_by_code(self, code: str, telegram_chat_id: int) -> dict[str, Any]:
        """Merges Android account and Telegram bot account into one unified account_id."""
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT code, account_id::text AS android_acc_id, expires_at, used_at
                    FROM pixelka_link_codes WHERE code = %s
                    """,
                    (code.strip().upper(),),
                )
                link = cur.fetchone()
                if not link or link["used_at"] is not None or link["expires_at"] < now:
                    return {"ok": False, "reason": "invalid_or_expired_code"}

                android_acc_id = link["android_acc_id"]

                cur.execute(
                    "SELECT id::text AS tg_acc_id FROM pixelka_accounts WHERE telegram_chat_id = %s",
                    (telegram_chat_id,),
                )
                tg_acc = cur.fetchone()
                if tg_acc and tg_acc["tg_acc_id"] != android_acc_id:
                    target_id = tg_acc["tg_acc_id"]
                    cur.execute("SELECT device_id FROM pixelka_accounts WHERE id = %s::uuid", (android_acc_id,))
                    dev_row = cur.fetchone()
                    dev_id = dev_row["device_id"] if dev_row else None

                    for tbl in (
                        "pixelka_messages",
                        "pixelka_user_facts",
                        "pixelka_reminders",
                        "pixelka_lists",
                        "pixelka_expenses",
                        "pixelka_document_chunks",
                    ):
                        cur.execute(f"UPDATE {tbl} SET account_id = %s::uuid WHERE account_id = %s::uuid", (target_id, android_acc_id))
                    cur.execute(
                        """
                        INSERT INTO pixelka_thread_summaries (account_id, thread_id, summary, summarized_up_to_id, updated_at)
                        SELECT %s::uuid, thread_id, summary, summarized_up_to_id, updated_at
                        FROM pixelka_thread_summaries WHERE account_id = %s::uuid
                        ON CONFLICT (account_id, thread_id) DO NOTHING
                        """,
                        (target_id, android_acc_id),
                    )
                    cur.execute("DELETE FROM pixelka_thread_summaries WHERE account_id = %s::uuid", (android_acc_id,))
                    cur.execute("SELECT to_regclass('public.pixelka_push_tokens') AS reg")
                    if cur.fetchone()["reg"] is not None:
                        cur.execute(
                            """
                            INSERT INTO pixelka_push_tokens (account_id, token, platform, updated_at)
                            SELECT %s::uuid, token, platform, updated_at
                            FROM pixelka_push_tokens WHERE account_id = %s::uuid
                            ON CONFLICT (account_id, token) DO NOTHING
                            """,
                            (target_id, android_acc_id),
                        )
                        cur.execute("DELETE FROM pixelka_push_tokens WHERE account_id = %s::uuid", (android_acc_id,))
                    for tbl in ("pixelka_messages", "pixelka_user_facts", "pixelka_reminders"):
                        cur.execute(f"UPDATE {tbl} SET chat_id = %s WHERE account_id = %s::uuid AND chat_id IS NULL", (telegram_chat_id, target_id))
                    cur.execute("UPDATE pixelka_link_codes SET used_at = %s WHERE code = %s", (now, link["code"]))
                    cur.execute("DELETE FROM pixelka_accounts WHERE id = %s::uuid", (android_acc_id,))
                    if dev_id:
                        cur.execute("UPDATE pixelka_accounts SET device_id = %s, updated_at = %s WHERE id = %s::uuid", (dev_id, now, target_id))
                    final_id = target_id
                else:
                    cur.execute(
                        "UPDATE pixelka_accounts SET telegram_chat_id = %s, updated_at = %s WHERE id = %s::uuid",
                        (telegram_chat_id, now, android_acc_id),
                    )
                    for tbl in ("pixelka_messages", "pixelka_user_facts", "pixelka_reminders"):
                        cur.execute(f"UPDATE {tbl} SET chat_id = %s WHERE account_id = %s::uuid AND chat_id IS NULL", (telegram_chat_id, android_acc_id))
                    cur.execute("UPDATE pixelka_link_codes SET used_at = %s WHERE code = %s", (now, link["code"]))
                    final_id = android_acc_id
            conn.commit()
        return {"ok": True, "account_id": final_id}

    def create_login_code(self, telegram_chat_id: int, ttl_minutes: int = 10) -> str:
        """Creates a short-lived 6-digit login code for restoring a Telegram account on Android."""
        acc = self.ensure_telegram_account(telegram_chat_id)
        expires = datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(minutes=ttl_minutes)
        with self._connect() as conn:
            with conn.cursor() as cur:
                for _ in range(10):
                    digits = f"{secrets.randbelow(1_000_000):06d}"
                    db_code = f"LG-{digits}"
                    cur.execute(
                        """
                        INSERT INTO pixelka_link_codes (code, account_id, expires_at)
                        VALUES (%s, %s::uuid, %s)
                        ON CONFLICT (code) DO NOTHING
                        RETURNING code
                        """,
                        (db_code, acc["account_id"], expires),
                    )
                    if cur.fetchone():
                        conn.commit()
                        return digits
        raise RuntimeError("Could not generate unique login code")

    def consume_login_code(self, code: str) -> Optional[dict[str, Any]]:
        """Atomically validates and consumes a Telegram login code, returning the linked account."""
        cleaned = re.sub(r"[^0-9A-Za-z]", "", (code or "").strip().upper())
        if cleaned.startswith("LG"):
            cleaned = cleaned[2:]
        if not re.fullmatch(r"\d{6}", cleaned):
            return None
        db_code = f"LG-{cleaned}"
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    UPDATE pixelka_link_codes
                    SET used_at = %s
                    WHERE code = %s AND used_at IS NULL AND expires_at >= %s
                    RETURNING account_id::text AS account_id
                    """,
                    (now, db_code, now),
                )
                link = cur.fetchone()
                if not link:
                    return None
                cur.execute(
                    """
                    SELECT id::text AS account_id, telegram_chat_id, device_id,
                           subscription_level, requests_used, generated_image,
                           end_date, requests_month_start, referral_code, referral_balance
                    FROM pixelka_accounts
                    WHERE id = %s::uuid AND telegram_chat_id IS NOT NULL
                    """,
                    (link["account_id"],),
                )
                acc = cur.fetchone()
            conn.commit()
        return dict(acc) if acc else None

    def get_usage(self, account_id: str) -> int:
        acc = self.get_account(account_id)
        return int(acc["requests_used"]) if acc else 0

    def get_daily_quota(
        self,
        account_id: str,
        *,
        daily_limit: int = DAILY_REQUEST_LIMIT,
        image_cost: int = IMAGE_REQUEST_COST,
        reward_bonus: int = AD_REWARD_BONUS,
    ) -> dict[str, Any]:
        self.ensure_quota_schema()
        today = utc_today()
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT daily_requests_used, daily_bonus_requests, daily_reset_date
                    FROM pixelka_accounts
                    WHERE id = %s::uuid
                    """,
                    (account_id,),
                )
                row = cur.fetchone()
                if not row:
                    return build_quota_payload(
                        used_today=0,
                        bonus_today=0,
                        daily_limit=daily_limit,
                        image_cost=image_cost,
                        reward_bonus=reward_bonus,
                        today=today,
                    )
                reset_date = row.get("daily_reset_date")
                if reset_date is None or reset_date < today:
                    cur.execute(
                        """
                        UPDATE pixelka_accounts
                        SET daily_requests_used = 0,
                            daily_bonus_requests = 0,
                            daily_reset_date = %s,
                            updated_at = (NOW() AT TIME ZONE 'utc')
                        WHERE id = %s::uuid
                        """,
                        (today, account_id),
                    )
                    conn.commit()
                    used_today = 0
                    bonus_today = 0
                else:
                    used_today = int(row.get("daily_requests_used") or 0)
                    bonus_today = int(row.get("daily_bonus_requests") or 0)
        return build_quota_payload(
            used_today=used_today,
            bonus_today=bonus_today,
            daily_limit=daily_limit,
            image_cost=image_cost,
            reward_bonus=reward_bonus,
            today=today,
        )

    def consume_daily_quota(
        self,
        account_id: str,
        *,
        cost: int = 1,
        daily_limit: int = DAILY_REQUEST_LIMIT,
        image_cost: int = IMAGE_REQUEST_COST,
        reward_bonus: int = AD_REWARD_BONUS,
    ) -> tuple[bool, dict[str, Any]]:
        self.ensure_quota_schema()
        cost = max(0, int(cost))
        today = utc_today()
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT daily_requests_used, daily_bonus_requests, daily_reset_date
                    FROM pixelka_accounts
                    WHERE id = %s::uuid
                    FOR UPDATE
                    """,
                    (account_id,),
                )
                row = cur.fetchone()
                if not row:
                    return True, build_quota_payload(
                        used_today=0,
                        bonus_today=0,
                        daily_limit=daily_limit,
                        image_cost=image_cost,
                        reward_bonus=reward_bonus,
                        today=today,
                    )

                reset_date = row.get("daily_reset_date")
                if reset_date is None or reset_date < today:
                    used_today = 0
                    bonus_today = 0
                else:
                    used_today = int(row.get("daily_requests_used") or 0)
                    bonus_today = int(row.get("daily_bonus_requests") or 0)

                total_limit = max(0, int(daily_limit)) + bonus_today
                remaining = max(0, total_limit - used_today)
                if remaining < cost:
                    if reset_date is None or reset_date < today:
                        cur.execute(
                            """
                            UPDATE pixelka_accounts
                            SET daily_requests_used = 0,
                                daily_bonus_requests = 0,
                                daily_reset_date = %s,
                                updated_at = (NOW() AT TIME ZONE 'utc')
                            WHERE id = %s::uuid
                            """,
                            (today, account_id),
                        )
                        conn.commit()
                    return False, build_quota_payload(
                        used_today=used_today,
                        bonus_today=bonus_today,
                        daily_limit=daily_limit,
                        image_cost=image_cost,
                        reward_bonus=reward_bonus,
                        today=today,
                    )

                new_used = used_today + cost
                cur.execute(
                    """
                    UPDATE pixelka_accounts
                    SET daily_requests_used = %s,
                        daily_bonus_requests = %s,
                        daily_reset_date = %s,
                        updated_at = (NOW() AT TIME ZONE 'utc')
                    WHERE id = %s::uuid
                    """,
                    (new_used, bonus_today, today, account_id),
                )
            conn.commit()
        return True, build_quota_payload(
            used_today=new_used,
            bonus_today=bonus_today,
            daily_limit=daily_limit,
            image_cost=image_cost,
            reward_bonus=reward_bonus,
            today=today,
        )

    def add_ad_reward(
        self,
        account_id: str,
        bonus_requests: int = AD_REWARD_BONUS,
        *,
        daily_limit: int = DAILY_REQUEST_LIMIT,
        image_cost: int = IMAGE_REQUEST_COST,
        reward_bonus: int = AD_REWARD_BONUS,
    ) -> dict[str, Any]:
        self.ensure_quota_schema()
        bonus_requests = max(1, int(bonus_requests))
        today = utc_today()
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT daily_requests_used, daily_bonus_requests, daily_reset_date, requests_used
                    FROM pixelka_accounts
                    WHERE id = %s::uuid
                    FOR UPDATE
                    """,
                    (account_id,),
                )
                row = cur.fetchone()
                if not row:
                    quota = build_quota_payload(
                        used_today=0,
                        bonus_today=bonus_requests,
                        daily_limit=daily_limit,
                        image_cost=image_cost,
                        reward_bonus=reward_bonus,
                        today=today,
                    )
                    return {
                        "ok": True,
                        "bonus_requests": bonus_requests,
                        "requests_used": 0,
                        "quota": quota,
                    }

                reset_date = row.get("daily_reset_date")
                if reset_date is None or reset_date < today:
                    used_today = 0
                    bonus_today = bonus_requests
                else:
                    used_today = int(row.get("daily_requests_used") or 0)
                    bonus_today = int(row.get("daily_bonus_requests") or 0) + bonus_requests

                legacy_used = max(0, int(row.get("requests_used") or 0) - bonus_requests)
                cur.execute(
                    """
                    UPDATE pixelka_accounts
                    SET daily_requests_used = %s,
                        daily_bonus_requests = %s,
                        daily_reset_date = %s,
                        requests_used = %s,
                        updated_at = (NOW() AT TIME ZONE 'utc')
                    WHERE id = %s::uuid
                    """,
                    (used_today, bonus_today, today, legacy_used, account_id),
                )
            conn.commit()
        quota = build_quota_payload(
            used_today=used_today,
            bonus_today=bonus_today,
            daily_limit=daily_limit,
            image_cost=image_cost,
            reward_bonus=reward_bonus,
            today=today,
        )
        return {
            "ok": True,
            "bonus_requests": bonus_requests,
            "requests_used": legacy_used,
            "quota": quota,
        }

    # -------------------- Messages & History --------------------

    def get_history(
        self,
        account_id: str,
        thread_id: str,
        limit: int = 20,
        max_chars: int = 16000,
    ) -> list[dict[str, str]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT role, content FROM (
                        SELECT id, role, content
                        FROM pixelka_messages
                        WHERE account_id = %s::uuid AND thread_id = %s
                        ORDER BY id DESC
                        LIMIT %s
                    ) sub
                    ORDER BY id ASC
                    """,
                    (account_id, thread_id, limit),
                )
                rows = cur.fetchall()
        msgs = [{"role": r["role"], "content": r["content"]} for r in rows]
        if max_chars <= 0 or len(msgs) <= 4:
            return msgs
        # Trim oldest messages beyond char budget while always keeping at least the last 4 messages
        kept: list[dict[str, str]] = []
        used = 0
        for m in reversed(msgs):
            clen = len(m["content"] or "")
            if len(kept) >= 4 and used + clen > max_chars:
                break
            kept.append(m)
            used += clen
        kept.reverse()
        return kept

    def save_turn(
        self,
        account_id: str,
        thread_id: str,
        user_text: str,
        assistant_text: str,
    ) -> list[tuple[int, str]]:
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        created: list[tuple[int, str]] = []
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT telegram_chat_id FROM pixelka_accounts WHERE id = %s::uuid", (account_id,))
                acc = cur.fetchone()
                tg_id = acc["telegram_chat_id"] if acc else None
                for role, text in (("user", user_text), ("assistant", assistant_text)):
                    cur.execute(
                        """
                        INSERT INTO pixelka_messages (chat_id, account_id, thread_id, role, content, created_at)
                        VALUES (%s, %s::uuid, %s, %s, %s, %s)
                        RETURNING id
                        """,
                        (tg_id, account_id, thread_id, role, text, now),
                    )
                    created.append((int(cur.fetchone()["id"]), text))
                cur.execute(
                    "UPDATE pixelka_accounts SET requests_used = requests_used + 1, updated_at = %s WHERE id = %s::uuid",
                    (now, account_id),
                )
                if tg_id is not None:
                    cur.execute(
                        "UPDATE pixelka_subscriptions SET requests_used = requests_used + 1, last_message_at = %s WHERE chat_id = %s",
                        (now, tg_id),
                    )
            conn.commit()
        return created

    def update_message_embeddings(self, pairs: list[tuple[int, list[float]]]) -> None:
        if not pairs:
            return
        with self._connect() as conn:
            with conn.cursor() as cur:
                for mid, vec in pairs:
                    lit = "[" + ",".join(f"{float(x):.6f}" for x in vec) + "]"
                    cur.execute(
                        "UPDATE pixelka_messages SET emb_768 = %s::vector WHERE id = %s",
                        (lit, int(mid)),
                    )
            conn.commit()

    def pop_last_turn(self, account_id: str, thread_id: str, count: int = 1) -> int:
        turns = max(1, min(int(count or 1), 20))
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, role FROM pixelka_messages
                    WHERE account_id = %s::uuid AND thread_id = %s
                    ORDER BY id DESC LIMIT %s
                    """,
                    (account_id, thread_id, turns * 2),
                )
                rows = cur.fetchall()
                ids: list[int] = []
                i = 0
                deleted = 0
                while i < len(rows) and deleted < turns:
                    if rows[i]["role"] == "assistant":
                        ids.append(int(rows[i]["id"]))
                        if i + 1 < len(rows) and rows[i + 1]["role"] == "user":
                            ids.append(int(rows[i + 1]["id"]))
                            i += 2
                        else:
                            i += 1
                        deleted += 1
                    else:
                        break
                if ids:
                    cur.execute("DELETE FROM pixelka_messages WHERE id = ANY(%s)", (ids,))
            conn.commit()
        return deleted

    def search_chats(
        self,
        account_id: str,
        query: Optional[str] = None,
        limit: int = 8,
        query_emb_768: Optional[list[float]] = None,
    ) -> list[dict[str, Any]]:
        max_chats = max(1, min(int(limit or 8), 15))
        clean_q = (query or "").strip()
        with self._connect() as conn:
            with conn.cursor() as cur:
                if not clean_q:
                    cur.execute(
                        """
                        SELECT thread_id AS chat_id, COUNT(*) AS message_count,
                               MAX(created_at) AS last_message_at,
                               (ARRAY_AGG(content ORDER BY id ASC))[1] AS preview
                        FROM pixelka_messages
                        WHERE account_id = %s::uuid
                        GROUP BY thread_id
                        ORDER BY MAX(id) DESC
                        LIMIT %s
                        """,
                        (account_id, max_chats),
                    )
                    rows = cur.fetchall()
                    results = [
                        {
                            "chat_id": r["chat_id"],
                            "short_id": r["chat_id"][:8],
                            "message_count": int(r["message_count"]),
                            "last_message_at": r["last_message_at"].isoformat() if r["last_message_at"] else "",
                            "preview": (r["preview"] or "")[:160],
                        }
                        for r in rows
                    ]
                    self._attach_thread_summaries(cur, account_id, results)
                    return results

                # Hybrid RRF: Russian FTS + EmbeddingGemma cosine similarity
                rrf_scores: dict[str, float] = {}
                best_meta: dict[str, dict[str, Any]] = {}

                cur.execute(
                    """
                    SELECT thread_id AS chat_id, MAX(created_at) AS last_message_at,
                           (ARRAY_AGG(content ORDER BY id DESC))[1] AS matched_snippet,
                           COUNT(*) AS hits
                    FROM pixelka_messages
                    WHERE account_id = %s::uuid
                      AND (to_tsvector('russian', content) @@ plainto_tsquery('russian', %s) OR content ILIKE %s)
                    GROUP BY thread_id
                    ORDER BY hits DESC, MAX(id) DESC
                    LIMIT %s
                    """,
                    (account_id, clean_q, f"%{clean_q}%", max_chats * 2),
                )
                for rank, r in enumerate(cur.fetchall(), 1):
                    cid = r["chat_id"]
                    rrf_scores[cid] = rrf_scores.get(cid, 0.0) + 1.0 / (60.0 + rank)
                    best_meta[cid] = {
                        "chat_id": cid,
                        "short_id": cid[:8],
                        "last_message_at": r["last_message_at"].isoformat() if r["last_message_at"] else "",
                        "matched_snippet": (r["matched_snippet"] or "").replace("\n", " ")[:180],
                    }

                if query_emb_768:
                    lit = "[" + ",".join(f"{float(x):.6f}" for x in query_emb_768) + "]"
                    cur.execute(
                        """
                        SELECT thread_id AS chat_id, content, created_at,
                               1 - (emb_768 <=> %s::vector) AS sim
                        FROM pixelka_messages
                        WHERE account_id = %s::uuid AND emb_768 IS NOT NULL
                        ORDER BY emb_768 <=> %s::vector
                        LIMIT %s
                        """,
                        (lit, account_id, lit, max_chats * 4),
                    )
                    seen_vec_threads: set[str] = set()
                    vec_rank = 0
                    for r in cur.fetchall():
                        sim = float(r["sim"] or 0.0)
                        if sim < 0.28:
                            continue
                        cid = r["chat_id"]
                        if cid in seen_vec_threads:
                            continue
                        seen_vec_threads.add(cid)
                        vec_rank += 1
                        rrf_scores[cid] = rrf_scores.get(cid, 0.0) + 1.2 / (60.0 + vec_rank)
                        if cid not in best_meta:
                            best_meta[cid] = {
                                "chat_id": cid,
                                "short_id": cid[:8],
                                "last_message_at": r["created_at"].isoformat() if r["created_at"] else "",
                                "matched_snippet": (r["content"] or "").replace("\n", " ")[:180],
                                "semantic_sim": round(sim, 3),
                            }
                        else:
                            best_meta[cid]["semantic_sim"] = round(sim, 3)

                ordered = sorted(rrf_scores.keys(), key=lambda c: rrf_scores[c], reverse=True)[:max_chats]
                results = [best_meta[c] for c in ordered]
                self._attach_thread_summaries(cur, account_id, results)
                return results

    @staticmethod
    def _attach_thread_summaries(cur: psycopg.Cursor, account_id: str, chat_items: list[dict[str, Any]]) -> None:
        if not chat_items:
            return
        ids = [c["chat_id"] for c in chat_items if c.get("chat_id")]
        if not ids:
            return
        cur.execute(
            """
            SELECT thread_id, summary FROM pixelka_thread_summaries
            WHERE account_id = %s::uuid AND thread_id = ANY(%s)
            """,
            (account_id, ids),
        )
        smap = {r["thread_id"]: (r["summary"] or "").strip() for r in cur.fetchall() if r.get("summary")}
        for item in chat_items:
            s = smap.get(item["chat_id"])
            if s:
                item["summary"] = s[:450]

    def read_chat_context(
        self,
        account_id: str,
        chat_id_or_prefix: str,
        limit: int = 12,
    ) -> Optional[dict[str, Any]]:
        """
        Reads a past chat compactly:
          - If a rolling summary exists in pixelka_thread_summaries -> returns compressed `summary`
            + up to 10 most recent raw messages (full picture, minimal tokens).
          - Otherwise (short chat) -> returns up to 16 recent raw messages.
        """
        clean_id = (chat_id_or_prefix or "").strip().strip("`'\"<>")
        if not clean_id:
            return None
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT thread_id, COUNT(*) AS total_messages
                    FROM pixelka_messages
                    WHERE account_id = %s::uuid AND (thread_id = %s OR lower(thread_id) LIKE %s)
                    GROUP BY thread_id
                    ORDER BY (thread_id = %s) DESC, MAX(id) DESC
                    LIMIT 1
                    """,
                    (account_id, clean_id, f"{clean_id.lower()}%", clean_id),
                )
                row = cur.fetchone()
                if not row:
                    return None
                resolved = row["thread_id"]
                total_msgs = int(row["total_messages"])

                cur.execute(
                    """
                    SELECT summary, summarized_up_to_id
                    FROM pixelka_thread_summaries
                    WHERE account_id = %s::uuid AND thread_id = %s
                    """,
                    (account_id, resolved),
                )
                srow = cur.fetchone()
                summary = (srow["summary"] or "").strip() if srow and srow.get("summary") else None
                up_to_id = int(srow["summarized_up_to_id"]) if srow and srow.get("summarized_up_to_id") else 0

                if summary:
                    recent_limit = max(4, min(int(limit or 10), 10))
                    cur.execute(
                        """
                        SELECT role, content, created_at FROM (
                            SELECT id, role, content, created_at
                            FROM pixelka_messages
                            WHERE account_id = %s::uuid AND thread_id = %s AND id > %s
                            ORDER BY id DESC LIMIT %s
                        ) sub
                        ORDER BY id ASC
                        """,
                        (account_id, resolved, up_to_id, recent_limit),
                    )
                    msgs = cur.fetchall()
                else:
                    recent_limit = max(1, min(int(limit or 16), 25))
                    cur.execute(
                        """
                        SELECT role, content, created_at FROM (
                            SELECT id, role, content, created_at
                            FROM pixelka_messages
                            WHERE account_id = %s::uuid AND thread_id = %s
                            ORDER BY id DESC LIMIT %s
                        ) sub
                        ORDER BY id ASC
                        """,
                        (account_id, resolved, recent_limit),
                    )
                    msgs = cur.fetchall()

        formatted_msgs = [
            {
                "role": m["role"],
                "content": (m["content"] or "")[:1500],
                "created_at": m["created_at"].isoformat() if m["created_at"] else "",
            }
            for m in msgs
        ]
        out: dict[str, Any] = {
            "chat_id": resolved,
            "total_messages": total_msgs,
            "messages": formatted_msgs,
            "count": len(formatted_msgs),
        }
        if summary:
            out["summary"] = summary
        return out

    def read_chat_messages(self, account_id: str, chat_id_or_prefix: str, limit: int = 12) -> tuple[Optional[str], list[dict[str, str]]]:
        clean_id = (chat_id_or_prefix or "").strip().strip("`'\"<>")
        if not clean_id:
            return None, []
        max_msgs = max(1, min(int(limit or 12), 25))
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT thread_id FROM pixelka_messages
                    WHERE account_id = %s::uuid AND (thread_id = %s OR lower(thread_id) LIKE %s)
                    GROUP BY thread_id
                    ORDER BY (thread_id = %s) DESC, MAX(id) DESC
                    LIMIT 1
                    """,
                    (account_id, clean_id, f"{clean_id.lower()}%", clean_id),
                )
                row = cur.fetchone()
                if not row:
                    return None, []
                resolved = row["thread_id"]
                cur.execute(
                    """
                    SELECT role, content, created_at FROM (
                        SELECT id, role, content, created_at
                        FROM pixelka_messages
                        WHERE account_id = %s::uuid AND thread_id = %s
                        ORDER BY id DESC LIMIT %s
                    ) sub
                    ORDER BY id ASC
                    """,
                    (account_id, resolved, max_msgs),
                )
                msgs = cur.fetchall()
        return resolved, [
            {
                "role": m["role"],
                "content": (m["content"] or "")[:2000],
                "created_at": m["created_at"].isoformat() if m["created_at"] else "",
            }
            for m in msgs
        ]

    # -------------------- Long-Term Memory (Hybrid RRF + Semantic Dedup) --------------------

    def count_memories(self, account_id: str) -> int:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT COUNT(*) AS cnt FROM pixelka_user_facts WHERE account_id = %s::uuid",
                    (account_id,),
                )
                row = cur.fetchone()
        return int(row["cnt"]) if row else 0

    def add_memory(
        self,
        account_id: str,
        content: str,
        category: str = "general",
        emb_768: Optional[list[float]] = None,
    ) -> int:
        clean = content.strip()
        cat = (category or "general").strip()[:40]
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        lit = ("[" + ",".join(f"{float(x):.6f}" for x in emb_768) + "]") if emb_768 else None
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT telegram_chat_id FROM pixelka_accounts WHERE id = %s::uuid", (account_id,))
                acc = cur.fetchone()
                tg_id = acc["telegram_chat_id"] if acc else None

                # 1. Exact case-insensitive duplicate check
                cur.execute(
                    "SELECT id FROM pixelka_user_facts WHERE account_id = %s::uuid AND lower(fact) = lower(%s) LIMIT 1",
                    (account_id, clean),
                )
                existing = cur.fetchone()
                if existing:
                    if lit:
                        cur.execute(
                            "UPDATE pixelka_user_facts SET emb_768 = %s::vector WHERE id = %s AND emb_768 IS NULL",
                            (lit, int(existing["id"])),
                        )
                        conn.commit()
                    return int(existing["id"])

                # 2. Semantic duplicate check (cosine >= 0.88) via EmbeddingGemma
                if lit:
                    cur.execute(
                        """
                        SELECT id, 1 - (emb_768 <=> %s::vector) AS sim
                        FROM pixelka_user_facts
                        WHERE account_id = %s::uuid AND emb_768 IS NOT NULL
                        ORDER BY emb_768 <=> %s::vector
                        LIMIT 1
                        """,
                        (lit, account_id, lit),
                    )
                    near = cur.fetchone()
                    if near and float(near["sim"] or 0.0) >= 0.88:
                        cur.execute(
                            "UPDATE pixelka_user_facts SET fact = %s, category = %s, emb_768 = %s::vector WHERE id = %s",
                            (clean, cat, lit, int(near["id"])),
                        )
                        conn.commit()
                        return int(near["id"])

                cur.execute(
                    """
                    INSERT INTO pixelka_user_facts (chat_id, account_id, category, fact, emb_768, created_at)
                    VALUES (%s, %s::uuid, %s, %s, %s::vector, %s)
                    RETURNING id
                    """,
                    (tg_id, account_id, cat, clean, lit, now),
                )
                fact_id = int(cur.fetchone()["id"])
            conn.commit()
        return fact_id

    def update_memory(
        self,
        account_id: str,
        memory_id: int,
        content: str,
        category: str = "general",
        emb_768: Optional[list[float]] = None,
    ) -> bool:
        clean = content.strip()
        if not clean:
            return False
        lit = ("[" + ",".join(f"{float(x):.6f}" for x in emb_768) + "]") if emb_768 else None
        with self._connect() as conn:
            with conn.cursor() as cur:
                if lit:
                    cur.execute(
                        "UPDATE pixelka_user_facts SET fact = %s, category = %s, emb_768 = %s::vector WHERE account_id = %s::uuid AND id = %s",
                        (clean, (category or "general")[:40], lit, account_id, memory_id),
                    )
                else:
                    cur.execute(
                        "UPDATE pixelka_user_facts SET fact = %s, category = %s WHERE account_id = %s::uuid AND id = %s",
                        (clean, (category or "general")[:40], account_id, memory_id),
                    )
                ok = cur.rowcount > 0
            conn.commit()
        return ok

    def get_memories(
        self,
        account_id: str,
        query: Optional[str] = None,
        limit: int = 30,
        query_emb_768: Optional[list[float]] = None,
    ) -> list[dict[str, Any]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                if query and query.strip():
                    q = query.strip()
                    rrf: dict[int, float] = {}
                    rows_by_id: dict[int, dict[str, Any]] = {}
                    cur.execute(
                        """
                        SELECT id, category, fact AS content, created_at
                        FROM pixelka_user_facts
                        WHERE account_id = %s::uuid
                          AND (to_tsvector('russian', fact) @@ plainto_tsquery('russian', %s) OR fact ILIKE %s)
                        ORDER BY id DESC LIMIT %s
                        """,
                        (account_id, q, f"%{q}%", limit),
                    )
                    for rank, r in enumerate(cur.fetchall(), 1):
                        fid = int(r["id"])
                        rrf[fid] = rrf.get(fid, 0.0) + 1.0 / (60.0 + rank)
                        rows_by_id[fid] = dict(r)
                    if query_emb_768:
                        lit = "[" + ",".join(f"{float(x):.6f}" for x in query_emb_768) + "]"
                        cur.execute(
                            """
                            SELECT id, category, fact AS content, created_at,
                                   1 - (emb_768 <=> %s::vector) AS sim
                            FROM pixelka_user_facts
                            WHERE account_id = %s::uuid AND emb_768 IS NOT NULL
                            ORDER BY emb_768 <=> %s::vector
                            LIMIT %s
                            """,
                            (lit, account_id, lit, limit),
                        )
                        for rank, r in enumerate(cur.fetchall(), 1):
                            if float(r["sim"] or 0.0) < 0.25:
                                continue
                            fid = int(r["id"])
                            rrf[fid] = rrf.get(fid, 0.0) + 1.2 / (60.0 + rank)
                            rows_by_id.setdefault(fid, dict(r))
                    ordered_ids = sorted(rrf.keys(), key=lambda x: rrf[x], reverse=True)[:limit]
                    rows = [rows_by_id[fid] for fid in ordered_ids]
                else:
                    cur.execute(
                        """
                        SELECT id, category, fact AS content, created_at
                        FROM pixelka_user_facts
                        WHERE account_id = %s::uuid
                        ORDER BY id DESC LIMIT %s
                        """,
                        (account_id, limit),
                    )
                    rows = list(reversed(cur.fetchall()))
        return [
            {
                "id": int(r["id"]),
                "category": r["category"] or "general",
                "content": r["content"],
                "created_at": r["created_at"].isoformat() if r["created_at"] else "",
            }
            for r in rows
        ]

    def get_context_memories(
        self,
        account_id: str,
        query_text: Optional[str] = None,
        query_emb_768: Optional[list[float]] = None,
        *,
        full_threshold: int = 25,
        recent_n: int = 10,
        top_k: int = 15,
    ) -> list[dict[str, Any]]:
        """
        Smart memory retrieval:
          - <= 25 total facts: returns ALL facts (100% recall, zero vector overhead).
          - > 25 total facts: returns 10 most recent + top-15 Hybrid RRF relevant facts!
        """
        total = self.count_memories(account_id)
        if total == 0:
            return []
        if total <= full_threshold:
            return self.get_memories(account_id, limit=full_threshold)

        recent = self.get_memories(account_id, limit=recent_n)
        seen = {m["id"] for m in recent}
        merged = list(recent)
        if query_text and query_text.strip():
            relevant = self.get_memories(
                account_id,
                query=query_text,
                limit=top_k,
                query_emb_768=query_emb_768,
            )
            for m in relevant:
                if m["id"] not in seen:
                    seen.add(m["id"])
                    merged.append(m)
        return merged

    # -------------------- Document RAG Chunks --------------------

    def has_document_chunks(self, account_id: str, thread_id: Optional[str] = None) -> bool:
        with self._connect() as conn:
            with conn.cursor() as cur:
                if thread_id:
                    cur.execute(
                        "SELECT 1 FROM pixelka_document_chunks WHERE account_id = %s::uuid AND thread_id = %s LIMIT 1",
                        (account_id, thread_id),
                    )
                else:
                    cur.execute(
                        "SELECT 1 FROM pixelka_document_chunks WHERE account_id = %s::uuid LIMIT 1",
                        (account_id,),
                    )
                return cur.fetchone() is not None

    def save_document_chunks(
        self,
        account_id: str,
        thread_id: str,
        filename: str,
        chunks: list[str],
        vecs: list[Optional[list[float]]],
    ) -> int:
        if not chunks:
            return 0
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        fname = (filename or "document.txt").strip()[:255]
        with self._connect() as conn:
            with conn.cursor() as cur:
                # Replace prior chunks for the same filename in this thread
                cur.execute(
                    "DELETE FROM pixelka_document_chunks WHERE account_id = %s::uuid AND thread_id = %s AND filename = %s",
                    (account_id, thread_id, fname),
                )
                for idx, (chunk_txt, vec) in enumerate(zip(chunks, vecs)):
                    lit = ("[" + ",".join(f"{float(x):.6f}" for x in vec) + "]") if vec else None
                    cur.execute(
                        """
                        INSERT INTO pixelka_document_chunks (account_id, thread_id, filename, chunk_index, content, emb_768, created_at)
                        VALUES (%s::uuid, %s, %s, %s, %s, %s::vector, %s)
                        """,
                        (account_id, thread_id, fname, idx, chunk_txt, lit, now),
                    )
            conn.commit()
        return len(chunks)

    def search_document_chunks(
        self,
        account_id: str,
        query: str,
        query_emb_768: Optional[list[float]] = None,
        *,
        thread_id: Optional[str] = None,
        filename: Optional[str] = None,
        limit: int = 5,
    ) -> list[dict[str, Any]]:
        clean_q = (query or "").strip()
        max_n = max(1, min(int(limit or 5), 10))
        where_extra = []
        base_params: list[Any] = [account_id]
        if thread_id:
            where_extra.append("AND thread_id = %s")
            base_params.append(thread_id)
        if filename and filename.strip():
            where_extra.append("AND filename ILIKE %s")
            base_params.append(f"%{filename.strip()}%")
        extra_sql = " ".join(where_extra)

        rrf: dict[int, float] = {}
        rows_by_id: dict[int, dict[str, Any]] = {}

        with self._connect() as conn:
            with conn.cursor() as cur:
                if clean_q:
                    cur.execute(
                        f"""
                        SELECT id, filename, chunk_index, content, thread_id
                        FROM pixelka_document_chunks
                        WHERE account_id = %s::uuid {extra_sql}
                          AND (to_tsvector('russian', content) @@ plainto_tsquery('russian', %s) OR content ILIKE %s)
                        ORDER BY id DESC
                        LIMIT %s
                        """,
                        (*base_params, clean_q, f"%{clean_q}%", max_n * 2),
                    )
                    for rank, r in enumerate(cur.fetchall(), 1):
                        cid = int(r["id"])
                        rrf[cid] = rrf.get(cid, 0.0) + 1.0 / (60.0 + rank)
                        rows_by_id[cid] = dict(r)

                if query_emb_768:
                    lit = "[" + ",".join(f"{float(x):.6f}" for x in query_emb_768) + "]"
                    cur.execute(
                        f"""
                        SELECT id, filename, chunk_index, content, thread_id,
                               1 - (emb_768 <=> %s::vector) AS sim
                        FROM pixelka_document_chunks
                        WHERE account_id = %s::uuid {extra_sql} AND emb_768 IS NOT NULL
                        ORDER BY emb_768 <=> %s::vector
                        LIMIT %s
                        """,
                        (lit, *base_params, lit, max_n * 2),
                    )
                    for rank, r in enumerate(cur.fetchall(), 1):
                        sim = float(r["sim"] or 0.0)
                        if sim < 0.22:
                            continue
                        cid = int(r["id"])
                        rrf[cid] = rrf.get(cid, 0.0) + 1.3 / (60.0 + rank)
                        item = rows_by_id.setdefault(cid, dict(r))
                        item["sim"] = round(sim, 3)

        ordered = sorted(rrf.keys(), key=lambda x: rrf[x], reverse=True)[:max_n]
        return [
            {
                "filename": rows_by_id[cid]["filename"],
                "chunk_index": int(rows_by_id[cid]["chunk_index"]),
                "content": rows_by_id[cid]["content"],
                "thread_id": rows_by_id[cid]["thread_id"],
                "sim": rows_by_id[cid].get("sim"),
            }
            for cid in ordered
        ]

    # -------------------- Thread Rolling Summaries --------------------

    def get_thread_summary(self, account_id: str, thread_id: str) -> Optional[dict[str, Any]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT summary, summarized_up_to_id, updated_at
                    FROM pixelka_thread_summaries
                    WHERE account_id = %s::uuid AND thread_id = %s
                    """,
                    (account_id, thread_id),
                )
                row = cur.fetchone()
        return dict(row) if row else None

    def get_unsummarized_overflow_messages(
        self,
        account_id: str,
        thread_id: str,
        keep_recent: int = 20,
    ) -> list[dict[str, Any]]:
        """Returns older messages in (account_id, thread_id) that fell out of keep_recent and haven't been summarized yet."""
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT summarized_up_to_id FROM pixelka_thread_summaries
                    WHERE account_id = %s::uuid AND thread_id = %s
                    """,
                    (account_id, thread_id),
                )
                srow = cur.fetchone()
                up_to = int(srow["summarized_up_to_id"]) if srow else 0

                cur.execute(
                    """
                    SELECT id FROM pixelka_messages
                    WHERE account_id = %s::uuid AND thread_id = %s
                    ORDER BY id DESC
                    LIMIT %s
                    """,
                    (account_id, thread_id, keep_recent),
                )
                recent_ids = [int(r["id"]) for r in cur.fetchall()]
                if len(recent_ids) < keep_recent:
                    return []
                cutoff_id = min(recent_ids)

                cur.execute(
                    """
                    SELECT id, role, content FROM pixelka_messages
                    WHERE account_id = %s::uuid AND thread_id = %s
                      AND id > %s AND id < %s
                    ORDER BY id ASC
                    """,
                    (account_id, thread_id, up_to, cutoff_id),
                )
                return [dict(r) for r in cur.fetchall()]

    def upsert_thread_summary(
        self,
        account_id: str,
        thread_id: str,
        summary: str,
        summarized_up_to_id: int,
    ) -> None:
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO pixelka_thread_summaries (account_id, thread_id, summary, summarized_up_to_id, updated_at)
                    VALUES (%s::uuid, %s, %s, %s, %s)
                    ON CONFLICT (account_id, thread_id)
                    DO UPDATE SET summary = EXCLUDED.summary,
                                  summarized_up_to_id = EXCLUDED.summarized_up_to_id,
                                  updated_at = EXCLUDED.updated_at
                    """,
                    (account_id, thread_id, summary.strip(), int(summarized_up_to_id), now),
                )
            conn.commit()

    def delete_memory(self, account_id: str, memory_id: int) -> bool:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute("DELETE FROM pixelka_user_facts WHERE account_id = %s::uuid AND id = %s", (account_id, memory_id))
                ok = cur.rowcount > 0
            conn.commit()
        return ok

    # -------------------- Reminders (Synced with pixelka_bot) --------------------

    def create_reminder(
        self,
        account_id: str,
        text: str,
        next_occurrence: datetime,
        *,
        channel: str = "both",
        is_recurring: bool = False,
        recurrence_rule: Optional[str] = None,
    ) -> int:
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        when_naive = next_occurrence.replace(tzinfo=None) if next_occurrence.tzinfo else next_occurrence
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT telegram_chat_id FROM pixelka_accounts WHERE id = %s::uuid", (account_id,))
                acc = cur.fetchone()
                tg_id = acc["telegram_chat_id"] if acc else None
                cur.execute(
                    """
                    INSERT INTO pixelka_reminders
                        (chat_id, account_id, reminder_text, next_occurrence, is_recurring, recurrence_rule, channel, created_at)
                    VALUES (%s, %s::uuid, %s, %s, %s, %s, %s, %s)
                    RETURNING id
                    """,
                    (tg_id, account_id, text.strip(), when_naive, is_recurring, recurrence_rule, channel, now),
                )
                rid = int(cur.fetchone()["id"])
            conn.commit()
        return rid

    def list_reminders(self, account_id: str, limit: int = 50) -> list[dict[str, Any]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, reminder_text, next_occurrence, is_recurring, recurrence_rule, channel
                    FROM pixelka_reminders
                    WHERE account_id = %s::uuid
                    ORDER BY next_occurrence ASC LIMIT %s
                    """,
                    (account_id, limit),
                )
                rows = cur.fetchall()
        return [
            {
                "id": int(r["id"]),
                "text": r["reminder_text"],
                "next_occurrence": (r["next_occurrence"].isoformat() + "Z") if r["next_occurrence"] else "",
                "is_recurring": bool(r["is_recurring"]),
                "recurrence_rule": r["recurrence_rule"],
                "channel": r["channel"],
            }
            for r in rows
        ]

    def delete_reminder(self, account_id: str, reminder_id: int) -> bool:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "DELETE FROM pixelka_reminders WHERE account_id = %s::uuid AND id = %s",
                    (account_id, int(reminder_id)),
                )
                ok = cur.rowcount > 0
            conn.commit()
        return ok

    def delete_reminder_smart(
        self,
        account_id: str,
        *,
        reminder_id: Optional[int] = None,
        query: Optional[str] = None,
        delete_last: bool = False,
        delete_all: bool = False,
    ) -> dict[str, Any]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                if delete_all:
                    cur.execute(
                        "DELETE FROM pixelka_reminders WHERE account_id = %s::uuid RETURNING id, reminder_text",
                        (account_id,),
                    )
                    rows = cur.fetchall()
                    conn.commit()
                    return {
                        "ok": len(rows) > 0,
                        "deleted_count": len(rows),
                        "deleted": [{"id": int(r["id"]), "text": r["reminder_text"]} for r in rows],
                    }

                target: Optional[dict[str, Any]] = None
                if reminder_id is not None:
                    cur.execute(
                        "SELECT id, reminder_text FROM pixelka_reminders WHERE account_id = %s::uuid AND id = %s",
                        (account_id, int(reminder_id)),
                    )
                    target = cur.fetchone()
                elif query and query.strip():
                    q = query.strip()
                    cur.execute(
                        """
                        SELECT id, reminder_text FROM pixelka_reminders
                        WHERE account_id = %s::uuid AND reminder_text ILIKE %s
                        ORDER BY id DESC LIMIT 1
                        """,
                        (account_id, f"%{q}%"),
                    )
                    target = cur.fetchone()
                    if not target:
                        # Token stem fallback for Russian inflections (e.g. 'стоматолога' vs 'стоматологу')
                        words = [w for w in re.findall(r"[а-яёa-z0-9]+", q.lower()) if len(w) >= 4]
                        for w in words:
                            stem = w[:5] if len(w) >= 6 else w[:4]
                            cur.execute(
                                """
                                SELECT id, reminder_text FROM pixelka_reminders
                                WHERE account_id = %s::uuid AND reminder_text ILIKE %s
                                ORDER BY id DESC LIMIT 1
                                """,
                                (account_id, f"%{stem}%"),
                            )
                            target = cur.fetchone()
                            if target:
                                break
                if not target and (delete_last or (reminder_id is None and not (query and query.strip()))):
                    cur.execute(
                        """
                        SELECT id, reminder_text FROM pixelka_reminders
                        WHERE account_id = %s::uuid
                        ORDER BY id DESC LIMIT 1
                        """,
                        (account_id,),
                    )
                    target = cur.fetchone()

                if not target:
                    return {"ok": False, "error": "Подходящее напоминание не найдено."}

                cur.execute(
                    "DELETE FROM pixelka_reminders WHERE account_id = %s::uuid AND id = %s",
                    (account_id, int(target["id"])),
                )
                conn.commit()
                return {
                    "ok": True,
                    "deleted_count": 1,
                    "deleted": [{"id": int(target["id"]), "text": target["reminder_text"]}],
                }

    def update_reminder_smart(
        self,
        account_id: str,
        *,
        reminder_id: Optional[int] = None,
        query: Optional[str] = None,
        new_text: Optional[str] = None,
        new_when_utc: Optional[datetime] = None,
        new_recurrence: Optional[str] = None,
    ) -> dict[str, Any]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                target = None
                if reminder_id is not None:
                    cur.execute(
                        """
                        SELECT id, reminder_text, next_occurrence, is_recurring, recurrence_rule
                        FROM pixelka_reminders
                        WHERE account_id = %s::uuid AND id = %s
                        """,
                        (account_id, int(reminder_id)),
                    )
                    target = cur.fetchone()
                elif query and query.strip():
                    q = query.strip()
                    cur.execute(
                        """
                        SELECT id, reminder_text, next_occurrence, is_recurring, recurrence_rule
                        FROM pixelka_reminders
                        WHERE account_id = %s::uuid AND reminder_text ILIKE %s
                        ORDER BY id DESC LIMIT 1
                        """,
                        (account_id, f"%{q}%"),
                    )
                    target = cur.fetchone()
                    if not target:
                        words = [w for w in re.findall(r"[а-яёa-z0-9]+", q.lower()) if len(w) >= 4]
                        for w in words:
                            stem = w[:5] if len(w) >= 6 else w[:4]
                            cur.execute(
                                """
                                SELECT id, reminder_text, next_occurrence, is_recurring, recurrence_rule
                                FROM pixelka_reminders
                                WHERE account_id = %s::uuid AND reminder_text ILIKE %s
                                ORDER BY id DESC LIMIT 1
                                """,
                                (account_id, f"%{stem}%"),
                            )
                            target = cur.fetchone()
                            if target:
                                break
                if not target:
                    cur.execute(
                        """
                        SELECT id, reminder_text, next_occurrence, is_recurring, recurrence_rule
                        FROM pixelka_reminders
                        WHERE account_id = %s::uuid
                        ORDER BY id DESC LIMIT 1
                        """,
                        (account_id,),
                    )
                    target = cur.fetchone()

                if not target:
                    return {"ok": False, "error": "Нет напоминаний для изменения."}

                upd_text = new_text.strip() if (new_text and new_text.strip()) else target["reminder_text"]
                upd_when = (
                    (new_when_utc.replace(tzinfo=None) if new_when_utc.tzinfo else new_when_utc)
                    if new_when_utc is not None
                    else target["next_occurrence"]
                )
                if new_recurrence is not None:
                    rec_clean = new_recurrence.strip()
                    upd_rec = rec_clean or None
                    upd_is_rec = bool(rec_clean)
                else:
                    upd_rec = target["recurrence_rule"]
                    upd_is_rec = bool(target["is_recurring"])

                cur.execute(
                    """
                    UPDATE pixelka_reminders
                    SET reminder_text = %s,
                        next_occurrence = %s,
                        is_recurring = %s,
                        recurrence_rule = %s
                    WHERE account_id = %s::uuid AND id = %s
                    RETURNING id, reminder_text, next_occurrence, is_recurring, recurrence_rule
                    """,
                    (upd_text, upd_when, upd_is_rec, upd_rec, account_id, int(target["id"])),
                )
                r = cur.fetchone()
                conn.commit()
                return {
                    "ok": True,
                    "reminder": {
                        "id": int(r["id"]),
                        "text": r["reminder_text"],
                        "next_occurrence": (r["next_occurrence"].isoformat() + "Z") if r["next_occurrence"] else "",
                        "is_recurring": bool(r["is_recurring"]),
                        "recurrence_rule": r["recurrence_rule"],
                    },
                }

    # -------------------- Smart Lists (Shopping / Todo) --------------------

    def get_list_names(self, account_id: str) -> list[dict[str, Any]]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT list_name,
                           COUNT(*) AS total,
                           COUNT(*) FILTER (WHERE NOT is_done) AS active
                    FROM pixelka_lists
                    WHERE account_id = %s::uuid
                    GROUP BY list_name
                    ORDER BY MAX(id) DESC
                    """,
                    (account_id,),
                )
                rows = cur.fetchall()
        return [
            {
                "name": r["list_name"],
                "total": int(r["total"]),
                "active": int(r["active"]),
            }
            for r in rows
        ]

    def manage_list(
        self,
        account_id: str,
        action: str,
        list_name: str = "покупки",
        items: Optional[list[str]] = None,
        item_id: Optional[int] = None,
    ) -> dict[str, Any]:
        lname = (list_name or "покупки").strip().lower()[:80]
        clean_items = [str(x).strip() for x in (items or []) if str(x).strip()]
        with self._connect() as conn:
            with conn.cursor() as cur:
                if action == "add":
                    added = []
                    for it in clean_items:
                        cur.execute(
                            """
                            INSERT INTO pixelka_lists (account_id, list_name, item_text)
                            VALUES (%s::uuid, %s, %s)
                            """,
                            (account_id, lname, it),
                        )
                        added.append(it)
                    conn.commit()
                    return {"ok": True, "action": "add", "list_name": lname, "added": added, "items": self._fetch_list(cur, account_id, lname)}
                if action == "toggle_id" and item_id is not None:
                    cur.execute(
                        """
                        UPDATE pixelka_lists
                        SET is_done = NOT is_done
                        WHERE account_id = %s::uuid AND id = %s
                        RETURNING list_name
                        """,
                        (account_id, int(item_id)),
                    )
                    r = cur.fetchone()
                    conn.commit()
                    target_list = r["list_name"] if r else lname
                    return {"ok": bool(r), "action": "toggle_id", "list_name": target_list, "items": self._fetch_list(cur, account_id, target_list)}
                if action == "remove_id" and item_id is not None:
                    cur.execute(
                        """
                        DELETE FROM pixelka_lists
                        WHERE account_id = %s::uuid AND id = %s
                        RETURNING list_name
                        """,
                        (account_id, int(item_id)),
                    )
                    r = cur.fetchone()
                    conn.commit()
                    target_list = r["list_name"] if r else lname
                    return {"ok": bool(r), "action": "remove_id", "list_name": target_list, "items": self._fetch_list(cur, account_id, target_list)}
                if action == "clear_done":
                    cur.execute(
                        "DELETE FROM pixelka_lists WHERE account_id = %s::uuid AND list_name = %s AND is_done = TRUE",
                        (account_id, lname),
                    )
                    removed = cur.rowcount
                    conn.commit()
                    return {"ok": True, "action": "clear_done", "list_name": lname, "removed": removed, "items": self._fetch_list(cur, account_id, lname)}
                if action in ("check", "remove"):
                    affected = 0
                    for it in clean_items:
                        if action == "check":
                            cur.execute(
                                "UPDATE pixelka_lists SET is_done = TRUE WHERE account_id = %s::uuid AND list_name = %s AND item_text ILIKE %s",
                                (account_id, lname, f"%{it}%"),
                            )
                        else:
                            cur.execute(
                                "DELETE FROM pixelka_lists WHERE account_id = %s::uuid AND list_name = %s AND item_text ILIKE %s",
                                (account_id, lname, f"%{it}%"),
                            )
                        affected += cur.rowcount
                    conn.commit()
                    return {"ok": True, "action": action, "list_name": lname, "affected": affected, "items": self._fetch_list(cur, account_id, lname)}
                if action == "clear":
                    cur.execute("DELETE FROM pixelka_lists WHERE account_id = %s::uuid AND list_name = %s", (account_id, lname))
                    removed = cur.rowcount
                    conn.commit()
                    return {"ok": True, "action": "clear", "list_name": lname, "removed": removed, "items": []}
                # default: show
                return {"ok": True, "action": "show", "list_name": lname, "items": self._fetch_list(cur, account_id, lname)}

    @staticmethod
    def _fetch_list(cur: psycopg.Cursor, account_id: str, lname: str) -> list[dict[str, Any]]:
        cur.execute(
            """
            SELECT id, item_text, is_done FROM pixelka_lists
            WHERE account_id = %s::uuid AND list_name = %s
            ORDER BY is_done ASC, id ASC
            """,
            (account_id, lname),
        )
        return [{"id": int(r["id"]), "text": r["item_text"], "done": bool(r["is_done"])} for r in cur.fetchall()]

    # -------------------- Personal Expenses --------------------

    def manage_expenses(
        self,
        account_id: str,
        action: str,
        *,
        amount: Optional[float] = None,
        category: Optional[str] = None,
        note: Optional[str] = None,
        period_days: int = 30,
    ) -> dict[str, Any]:
        with self._connect() as conn:
            with conn.cursor() as cur:
                if action == "add":
                    if amount is None or amount <= 0:
                        return {"ok": False, "error": "Укажи положительную сумму расхода."}
                    cat = (category or "разное").strip().lower()[:60]
                    cur.execute(
                        """
                        INSERT INTO pixelka_expenses (account_id, amount, category, note)
                        VALUES (%s::uuid, %s, %s, %s)
                        RETURNING id, amount, category, note, spent_at
                        """,
                        (account_id, Decimal(str(round(float(amount), 2))), cat, (note or "").strip()[:300] or None),
                    )
                    r = cur.fetchone()
                    conn.commit()
                    return {
                        "ok": True,
                        "action": "add",
                        "expense": {
                            "id": int(r["id"]),
                            "amount": float(r["amount"]),
                            "category": r["category"],
                            "note": r["note"],
                            "spent_at": r["spent_at"].isoformat(),
                        },
                    }
                if action == "update_last":
                    cur.execute(
                        """
                        SELECT id, amount, category, note
                        FROM pixelka_expenses
                        WHERE account_id = %s::uuid
                        ORDER BY id DESC LIMIT 1
                        """,
                        (account_id,),
                    )
                    last_row = cur.fetchone()
                    if not last_row:
                        return {"ok": False, "error": "Нет записей расходов для изменения."}
                    new_amount = (
                        Decimal(str(round(float(amount), 2)))
                        if (amount is not None and amount > 0)
                        else last_row["amount"]
                    )
                    new_cat = (
                        category.strip().lower()[:60]
                        if (category and category.strip())
                        else last_row["category"]
                    )
                    new_note = (
                        note.strip()[:300]
                        if (note is not None and note.strip())
                        else last_row["note"]
                    )
                    cur.execute(
                        """
                        UPDATE pixelka_expenses
                        SET amount = %s, category = %s, note = %s
                        WHERE id = %s
                        RETURNING id, amount, category, note, spent_at
                        """,
                        (new_amount, new_cat, new_note, int(last_row["id"])),
                    )
                    r = cur.fetchone()
                    conn.commit()
                    return {
                        "ok": True,
                        "action": "update_last",
                        "expense": {
                            "id": int(r["id"]),
                            "amount": float(r["amount"]),
                            "category": r["category"],
                            "note": r["note"],
                            "spent_at": r["spent_at"].isoformat() + "Z",
                        },
                    }
                if action == "delete_last":
                    cur.execute(
                        """
                        DELETE FROM pixelka_expenses
                        WHERE id = (
                            SELECT id FROM pixelka_expenses
                            WHERE account_id = %s::uuid
                            ORDER BY id DESC LIMIT 1
                        )
                        RETURNING id, amount, category
                        """,
                        (account_id,),
                    )
                    r = cur.fetchone()
                    conn.commit()
                    return {
                        "ok": bool(r),
                        "deleted": (
                            {
                                "id": int(r["id"]),
                                "amount": float(r["amount"]),
                                "category": r["category"],
                            }
                            if r
                            else None
                        ),
                    }

                since = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(days=max(1, min(int(period_days or 30), 365)))
                if action == "list":
                    cur.execute(
                        """
                        SELECT id, amount, category, note, spent_at
                        FROM pixelka_expenses
                        WHERE account_id = %s::uuid AND spent_at >= %s
                        ORDER BY spent_at DESC LIMIT 50
                        """,
                        (account_id, since),
                    )
                    rows = cur.fetchall()
                    return {
                        "ok": True,
                        "action": "list",
                        "period_days": period_days,
                        "items": [
                            {
                                "id": int(r["id"]),
                                "amount": float(r["amount"]),
                                "category": r["category"],
                                "note": r["note"],
                                "spent_at": r["spent_at"].isoformat() + "Z",
                            }
                            for r in rows
                        ],
                    }

                # summary
                if category:
                    cur.execute(
                        """
                        SELECT category, SUM(amount) AS total, COUNT(*) AS cnt
                        FROM pixelka_expenses
                        WHERE account_id = %s::uuid AND spent_at >= %s AND category ILIKE %s
                        GROUP BY category
                        ORDER BY total DESC
                        """,
                        (account_id, since, f"%{category.strip()}%"),
                    )
                else:
                    cur.execute(
                        """
                        SELECT category, SUM(amount) AS total, COUNT(*) AS cnt
                        FROM pixelka_expenses
                        WHERE account_id = %s::uuid AND spent_at >= %s
                        GROUP BY category
                        ORDER BY total DESC
                        """,
                        (account_id, since),
                    )
                rows = cur.fetchall()
                by_cat = [{"category": r["category"], "total": float(r["total"]), "count": int(r["cnt"])} for r in rows]
                grand = round(sum(x["total"] for x in by_cat), 2)
                return {
                    "ok": True,
                    "action": "summary",
                    "period_days": period_days,
                    "total_rub": grand,
                    "by_category": by_cat,
                }

    def delete_expense(self, account_id: str, expense_id: int) -> bool:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "DELETE FROM pixelka_expenses WHERE account_id = %s::uuid AND id = %s",
                    (account_id, int(expense_id)),
                )
                ok = cur.rowcount > 0
            conn.commit()
        return ok

    # -------------------- Layer-0 Router Telemetry --------------------

    def ensure_router_logs_table(self) -> None:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    CREATE TABLE IF NOT EXISTS pixelka_router_logs (
                        id BIGSERIAL PRIMARY KEY,
                        created_at TIMESTAMP NOT NULL DEFAULT (NOW() AT TIME ZONE 'utc'),
                        account_id UUID NULL,
                        thread_id TEXT NULL,
                        platform TEXT NOT NULL DEFAULT 'android',
                        user_text TEXT NOT NULL,
                        router_action TEXT NULL,
                        router_tool TEXT NULL,
                        router_args JSONB NULL,
                        router_ms INTEGER NULL,
                        fast_path_used BOOLEAN NOT NULL DEFAULT FALSE,
                        final_route TEXT NULL,
                        escalated_reason TEXT NULL,
                        cloud_tool_calls JSONB NULL
                    );
                    CREATE INDEX IF NOT EXISTS idx_pixelka_router_logs_created_at
                        ON pixelka_router_logs (created_at DESC);
                    """
                )
            conn.commit()

    def log_router_decision(
        self,
        *,
        account_id: Optional[str],
        thread_id: Optional[str],
        platform: str,
        user_text: str,
        router_action: Optional[str],
        router_tool: Optional[str],
        router_args: Optional[dict[str, Any]],
        router_ms: Optional[int],
        fast_path_used: bool,
        final_route: Optional[str],
        escalated_reason: Optional[str] = None,
        cloud_tool_calls: Optional[list[dict[str, Any]]] = None,
    ) -> None:
        import json

        if not getattr(self, "_router_logs_ready", False):
            self.ensure_router_logs_table()
            self._router_logs_ready = True
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO pixelka_router_logs (
                        account_id, thread_id, platform, user_text,
                        router_action, router_tool, router_args, router_ms,
                        fast_path_used, final_route, escalated_reason, cloud_tool_calls
                    )
                    VALUES (%s::uuid, %s, %s, %s, %s, %s, %s::jsonb, %s, %s, %s, %s, %s::jsonb)
                    """,
                    (
                        account_id,
                        thread_id,
                        platform,
                        user_text[:4000],
                        router_action,
                        router_tool,
                        json.dumps(router_args, ensure_ascii=False) if router_args is not None else None,
                        router_ms,
                        bool(fast_path_used),
                        final_route,
                        escalated_reason,
                        json.dumps(cloud_tool_calls, ensure_ascii=False) if cloud_tool_calls else None,
                    ),
                )
            conn.commit()

    # -------------------- Push Tokens (FCM) & Account Deletion --------------------

    def ensure_push_tokens_table(self) -> None:
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    CREATE TABLE IF NOT EXISTS pixelka_push_tokens (
                        id BIGSERIAL PRIMARY KEY,
                        account_id UUID NOT NULL,
                        token TEXT NOT NULL,
                        platform TEXT NOT NULL DEFAULT 'android',
                        updated_at TIMESTAMP NOT NULL DEFAULT (NOW() AT TIME ZONE 'utc'),
                        UNIQUE (account_id, token)
                    );
                    CREATE INDEX IF NOT EXISTS idx_pixelka_push_tokens_account
                        ON pixelka_push_tokens (account_id);
                    """
                )
            conn.commit()

    def register_push_token(
        self, account_id: str, token: str, platform: str = "android"
    ) -> dict[str, Any]:
        if not getattr(self, "_push_tokens_ready", False):
            self.ensure_push_tokens_table()
            self._push_tokens_ready = True
        clean_token = token.strip()
        with self._connect() as conn:
            with conn.cursor() as cur:
                # Rebind token to the latest signed-in account on this device
                cur.execute(
                    "DELETE FROM pixelka_push_tokens WHERE token = %s AND account_id <> %s::uuid",
                    (clean_token, account_id),
                )
                cur.execute(
                    """
                    INSERT INTO pixelka_push_tokens (account_id, token, platform, updated_at)
                    VALUES (%s::uuid, %s, %s, (NOW() AT TIME ZONE 'utc'))
                    ON CONFLICT (account_id, token) DO UPDATE
                    SET platform = EXCLUDED.platform,
                        updated_at = (NOW() AT TIME ZONE 'utc')
                    """,
                    (account_id, clean_token, (platform or "android").strip().lower()[:24]),
                )
            conn.commit()
        return {"ok": True}

    def get_push_tokens(self, account_id: str) -> list[str]:
        if not getattr(self, "_push_tokens_ready", False):
            self.ensure_push_tokens_table()
            self._push_tokens_ready = True
        with self._connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT token FROM pixelka_push_tokens WHERE account_id = %s::uuid ORDER BY updated_at DESC",
                    (account_id,),
                )
                rows = cur.fetchall()
        return [str(r["token"]) for r in rows if r.get("token")]

    def delete_account(self, account_id: str) -> dict[str, Any]:
        """Permanently deletes an account and all associated user data."""
        with self._connect() as conn:
            with conn.cursor() as cur:
                for tbl in (
                    "pixelka_messages",
                    "pixelka_user_facts",
                    "pixelka_reminders",
                    "pixelka_lists",
                    "pixelka_expenses",
                    "pixelka_document_chunks",
                    "pixelka_thread_summaries",
                    "pixelka_link_codes",
                ):
                    cur.execute(f"DELETE FROM {tbl} WHERE account_id = %s::uuid", (account_id,))
                for opt_tbl in ("pixelka_push_tokens", "pixelka_router_logs"):
                    cur.execute("SELECT to_regclass(%s) AS reg", (f"public.{opt_tbl}",))
                    if cur.fetchone()["reg"] is not None:
                        cur.execute(
                            f"DELETE FROM {opt_tbl} WHERE account_id = %s::uuid",
                            (account_id,),
                        )
                cur.execute("DELETE FROM pixelka_accounts WHERE id = %s::uuid", (account_id,))
                deleted = cur.rowcount > 0
            conn.commit()
        return {"ok": True, "deleted": deleted}
