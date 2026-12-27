"""
Shared daily request quota configuration and helpers for Pixelka Core.
"""

from __future__ import annotations

import os
from datetime import date, datetime, timedelta, timezone
from typing import Any

DAILY_REQUEST_LIMIT: int = max(1, int(os.getenv("DAILY_REQUEST_LIMIT", "20")))
IMAGE_REQUEST_COST: int = max(1, int(os.getenv("IMAGE_REQUEST_COST", "3")))
AD_REWARD_BONUS: int = max(1, int(os.getenv("AD_REWARD_BONUS", "20")))

_RAW_ENFORCE_PLATFORMS = os.getenv("DAILY_QUOTA_ENFORCE_PLATFORMS", "android,ios")
DAILY_QUOTA_ENFORCE_PLATFORMS: set[str] = {
    p.strip().lower() for p in _RAW_ENFORCE_PLATFORMS.split(",") if p.strip()
}


def should_enforce_quota(platform: str | None) -> bool:
    if not DAILY_QUOTA_ENFORCE_PLATFORMS:
        return False
    norm = (platform or "").strip().lower()
    return norm in DAILY_QUOTA_ENFORCE_PLATFORMS


def utc_today() -> date:
    return datetime.now(timezone.utc).date()


def next_utc_midnight_iso(today: date | None = None) -> str:
    d = today or utc_today()
    nxt = datetime(d.year, d.month, d.day, tzinfo=timezone.utc) + timedelta(days=1)
    return nxt.isoformat()


def build_quota_payload(
    *,
    used_today: int,
    bonus_today: int,
    daily_limit: int = DAILY_REQUEST_LIMIT,
    image_cost: int = IMAGE_REQUEST_COST,
    reward_bonus: int = AD_REWARD_BONUS,
    today: date | None = None,
) -> dict[str, Any]:
    used = max(0, int(used_today))
    bonus = max(0, int(bonus_today))
    total_limit = max(0, int(daily_limit)) + bonus
    remaining = max(0, total_limit - used)
    return {
        "daily_limit": int(daily_limit),
        "bonus_today": bonus,
        "total_limit": total_limit,
        "used_today": used,
        "remaining": remaining,
        "image_cost": int(image_cost),
        "reward_bonus": int(reward_bonus),
        "resets_at": next_utc_midnight_iso(today),
    }
