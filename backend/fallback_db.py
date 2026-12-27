"""
Lightweight in-memory fallback database for Pixelka Core (FALLBACK_MODE=true).
Runs with zero PostgreSQL / pgvector dependency on low-RAM failover VPS instances.
Provides:
  - Stateless/deterministic device account IDs (UUIDv5) compatible with shared JWT_SECRET
  - Bounded LRU conversation history ring buffer for active failover sessions
  - Clean no-op stubs for memory/RAG/summarization/router logging
"""

from __future__ import annotations

import threading
import uuid
from collections import OrderedDict
from datetime import date
from typing import Any, Optional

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

_FALLBACK_NS = uuid.UUID("6f8d4e9a-3c2b-4a71-9e10-5b8d2c1a9f04")


class FallbackInMemoryDB:
    is_fallback: bool = True

    def __init__(self, max_threads: int = 250, max_messages_per_thread: int = 40) -> None:
        self._lock = threading.Lock()
        self._max_threads = max(20, max_threads)
        self._max_messages_per_thread = max(8, max_messages_per_thread)
        self._threads: OrderedDict[tuple[str, str], list[dict[str, str]]] = OrderedDict()
        # account_id -> (reset_date, used_today, bonus_today)
        self._quotas: OrderedDict[str, tuple[date, int, int]] = OrderedDict()

    def ping(self) -> bool:
        return True

    def ensure_quota_schema(self) -> None:
        return None

    def ensure_device_account(self, device_id: str) -> dict[str, Any]:
        clean = (device_id or "anonymous").strip()
        acc_id = str(uuid.uuid5(_FALLBACK_NS, f"pixelka-fallback:{clean}"))
        return {
            "account_id": acc_id,
            "telegram_chat_id": None,
            "device_id": clean,
            "subscription_level": "Free",
            "requests_used": 0,
            "generated_image": 0,
            "end_date": None,
            "requests_month_start": None,
            "referral_code": f"PIX{acc_id.replace('-', '')[:8].upper()}",
            "referral_balance": 0,
        }

    def get_account(self, account_id: str) -> Optional[dict[str, Any]]:
        clean = (account_id or "").strip()
        return {
            "account_id": clean,
            "telegram_chat_id": None,
            "device_id": None,
            "subscription_level": "Free",
            "requests_used": 0,
            "generated_image": 0,
            "end_date": None,
            "requests_month_start": None,
            "referral_code": f"PIX{clean.replace('-', '')[:8].upper()}" if clean else "PIXFALLBACK",
            "referral_balance": 0,
        }

    def register_push_token(
        self, account_id: str, token: str, platform: str = "android"
    ) -> dict[str, Any]:
        return {"ok": False, "fallback": True}

    def _get_quota_state_locked(self, account_id: str, today: date) -> tuple[int, int]:
        entry = self._quotas.get(account_id)
        if not entry or entry[0] < today:
            self._quotas[account_id] = (today, 0, 0)
            self._quotas.move_to_end(account_id)
            while len(self._quotas) > 2000:
                self._quotas.popitem(last=False)
            return 0, 0
        self._quotas.move_to_end(account_id)
        return entry[1], entry[2]

    def get_daily_quota(
        self,
        account_id: str,
        *,
        daily_limit: int = DAILY_REQUEST_LIMIT,
        image_cost: int = IMAGE_REQUEST_COST,
        reward_bonus: int = AD_REWARD_BONUS,
    ) -> dict[str, Any]:
        today = utc_today()
        with self._lock:
            used_today, bonus_today = self._get_quota_state_locked(account_id, today)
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
        cost = max(0, int(cost))
        today = utc_today()
        with self._lock:
            used_today, bonus_today = self._get_quota_state_locked(account_id, today)
            total_limit = max(0, int(daily_limit)) + bonus_today
            remaining = max(0, total_limit - used_today)
            if remaining < cost:
                return False, build_quota_payload(
                    used_today=used_today,
                    bonus_today=bonus_today,
                    daily_limit=daily_limit,
                    image_cost=image_cost,
                    reward_bonus=reward_bonus,
                    today=today,
                )
            new_used = used_today + cost
            self._quotas[account_id] = (today, new_used, bonus_today)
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
        bonus_requests = max(1, int(bonus_requests))
        today = utc_today()
        with self._lock:
            used_today, bonus_today = self._get_quota_state_locked(account_id, today)
            bonus_today += bonus_requests
            self._quotas[account_id] = (today, used_today, bonus_today)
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
            "fallback": True,
            "bonus_requests": bonus_requests,
            "quota": quota,
        }

    # -------------------- Ephemeral Bounded History --------------------

    def get_history(
        self,
        account_id: str,
        thread_id: str,
        limit: int = 20,
        max_chars: int = 16000,
    ) -> list[dict[str, str]]:
        key = (account_id, thread_id)
        with self._lock:
            items = self._threads.get(key)
            if not items:
                return []
            self._threads.move_to_end(key)
            tail = items[-limit:] if limit > 0 else list(items)

        out: list[dict[str, str]] = []
        total_chars = 0
        for msg in reversed(tail):
            content = msg.get("content", "")
            if total_chars + len(content) > max_chars and out:
                break
            out.append({"role": msg["role"], "content": content})
            total_chars += len(content)
        out.reverse()
        return out

    def save_turn(
        self,
        account_id: str,
        thread_id: str,
        user_text: str,
        assistant_text: str,
    ) -> list[tuple[int, str]]:
        key = (account_id, thread_id)
        with self._lock:
            items = self._threads.get(key)
            if items is None:
                items = []
                self._threads[key] = items
            else:
                self._threads.move_to_end(key)

            if user_text and user_text.strip():
                items.append({"role": "user", "content": user_text.strip()[:4000]})
            if assistant_text and assistant_text.strip():
                items.append({"role": "assistant", "content": assistant_text.strip()[:6000]})

            if len(items) > self._max_messages_per_thread:
                del items[: len(items) - self._max_messages_per_thread]

            while len(self._threads) > self._max_threads:
                self._threads.popitem(last=False)
        return []

    def pop_last_turn(self, account_id: str, thread_id: str, count: int = 1) -> int:
        key = (account_id, thread_id)
        popped = 0
        with self._lock:
            items = self._threads.get(key)
            if not items:
                return 0
            for _ in range(max(1, count)):
                if not items:
                    break
                if items[-1]["role"] == "assistant":
                    items.pop()
                    popped += 1
                if items and items[-1]["role"] == "user":
                    items.pop()
                    popped += 1
        return popped

    # -------------------- No-op Stubs for Primary-Only Features --------------------

    def count_memories(self, account_id: str) -> int:
        return 0

    def get_context_memories(
        self,
        account_id: str,
        query_text: Optional[str] = None,
        query_emb_768: Optional[list[float]] = None,
        full_threshold: int = 25,
        recent_n: int = 10,
        top_k: int = 15,
    ) -> list[dict[str, Any]]:
        return []

    def get_memories(
        self,
        account_id: str,
        limit: int = 100,
        query: Optional[str] = None,
        query_emb_768: Optional[list[float]] = None,
    ) -> list[dict[str, Any]]:
        return []

    def get_thread_summary(self, account_id: str, thread_id: str) -> Optional[dict[str, Any]]:
        return None

    def has_document_chunks(self, account_id: str, thread_id: str) -> bool:
        return False

    def search_document_chunks(
        self,
        account_id: str,
        query_text: str,
        query_emb_768: Optional[list[float]] = None,
        thread_id: Optional[str] = None,
        filename: Optional[str] = None,
        limit: int = 3,
    ) -> list[dict[str, Any]]:
        return []

    def log_router_decision(self, **kwargs: Any) -> None:
        return None
