"""
End-to-end tests for Pixelka unified account linking (Android <-> Telegram),
reverse /login code restoration, FCM push token binding/migration, and full account deletion.
Uses isolated synthetic IDs and cleans up all test rows in finally.
"""

from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from agent_v2 import _infer_recurrence, _reminder_text_is_grounded
from db_pg import UnifiedPostgresDB


def run_all() -> None:
    db = UnifiedPostgresDB()
    db.ensure_push_tokens_table()
    db.ensure_router_logs_table()

    suffix = secrets.token_hex(6)
    dev_id = f"test-dev-{suffix}"
    tg_chat_id = 9_900_000_000 + secrets.randbelow(80_000_000)
    push_tok_1 = f"fcm_test_token_1_{suffix}_" + "a" * 24
    push_tok_2 = f"fcm_test_token_2_{suffix}_" + "b" * 24

    created_account_ids: list[str] = []
    try:
        # 1. Guest device account + data + push token
        dev_acc = db.ensure_device_account(dev_id)
        dev_acc_id = dev_acc["account_id"]
        created_account_ids.append(dev_acc_id)
        assert dev_acc["telegram_chat_id"] is None

        db.register_push_token(dev_acc_id, push_tok_1, platform="android")
        assert push_tok_1 in db.get_push_tokens(dev_acc_id)

        when_utc = datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(hours=2)
        rem_id = db.create_reminder(
            dev_acc_id,
            "тест напоминания",
            when_utc,
            is_recurring=True,
            recurrence_rule="каждую субботу",
        )
        assert rem_id > 0

        # 2. Pre-existing Telegram account -> merge Android -> Telegram via /link code
        tg_acc = db.ensure_telegram_account(tg_chat_id)
        tg_acc_id = tg_acc["account_id"]
        created_account_ids.append(tg_acc_id)
        assert tg_acc_id != dev_acc_id

        link_code = db.create_link_code(dev_acc_id, ttl_minutes=10)
        res = db.link_telegram_by_code(link_code, tg_chat_id)
        assert res.get("ok") is True, f"link failed: {res}"
        unified_id = res["account_id"]
        assert unified_id == tg_acc_id

        # Link code must be one-time only
        reuse = db.link_telegram_by_code(link_code, tg_chat_id)
        assert reuse.get("ok") is False

        # Migrated reminder and push token must now belong to unified_id
        rems = db.list_reminders(unified_id)
        assert any(r["id"] == rem_id and r["recurrence_rule"] == "каждую субботу" for r in rems), rems
        assert push_tok_1 in db.get_push_tokens(unified_id)

        # 3. Reverse /login flow: Telegram -> new Android device
        login_code = db.create_login_code(tg_chat_id, ttl_minutes=10)
        assert len(login_code) == 6 and login_code.isdigit(), login_code

        restored = db.consume_login_code(login_code)
        assert restored is not None
        assert restored["account_id"] == unified_id
        assert int(restored["telegram_chat_id"]) == tg_chat_id

        # Login code must be one-time only + reject invalid codes
        assert db.consume_login_code(login_code) is None
        assert db.consume_login_code("000000") is None
        assert db.consume_login_code("bad") is None

        # 4. Register second FCM token on restored account
        db.register_push_token(unified_id, push_tok_2, platform="android")
        tokens = db.get_push_tokens(unified_id)
        assert push_tok_1 in tokens and push_tok_2 in tokens

        # 5. Router guards sanity check
        assert _infer_recurrence("каждую субботу в 9 утра напоминай мне о природе") == "каждую субботу"
        assert _reminder_text_is_grounded("опасностей природы", "каждую субботу в 9 утра напоминай мне о природе") is False
        assert _reminder_text_is_grounded("о природе", "каждую субботу в 9 утра напоминай мне о природе") is True

        # 6. Permanent account & data deletion
        del_res = db.delete_account(unified_id)
        assert del_res == {"ok": True, "deleted": True}, del_res
        assert db.get_account(unified_id) is None
        assert db.list_reminders(unified_id) == []
        assert db.get_push_tokens(unified_id) == []

        print("ALL_AUTH_ACCOUNT_TESTS_PASSED")
    finally:
        for aid in created_account_ids:
            try:
                db.delete_account(aid)
            except Exception:
                pass


if __name__ == "__main__":
    run_all()
