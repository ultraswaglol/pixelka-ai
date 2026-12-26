"""
Lightweight HS256 JWT authentication, device/account resolution,
file download signing, and per-account/IP sliding-window rate limiting.
Zero heavy crypto dependencies (stdlib hmac + hashlib only).
"""

import base64
import hashlib
import hmac
import json
import os
import time
from collections import defaultdict, deque
from typing import Any, Optional

from fastapi import Header, HTTPException, Request

ALLOW_INSECURE_DEV_AUTH = os.getenv("ALLOW_INSECURE_DEV_AUTH", "").strip().lower() in ("1", "true", "yes")
JWT_SECRET = os.getenv("JWT_SECRET", "").strip() or os.getenv("API_TOKEN", "").strip()
API_TOKEN = os.getenv("API_TOKEN", "").strip()
INTERNAL_BOT_TOKEN = os.getenv("INTERNAL_BOT_TOKEN", "").strip() or API_TOKEN
JWT_TTL_SECONDS = int(os.getenv("JWT_TTL_SECONDS", str(30 * 86400)))  # 30 days


def _require_jwt_secret() -> str:
    if JWT_SECRET:
        return JWT_SECRET
    if ALLOW_INSECURE_DEV_AUTH:
        return "dev-insecure-local-only"
    raise HTTPException(status_code=503, detail="Сервер аутентификации не настроен (отсутствует JWT_SECRET).")


def _b64u_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64u_decode(data: str) -> bytes:
    pad = "=" * (-len(data) % 4)
    return base64.urlsafe_b64decode(data + pad)


def create_jwt(payload: dict[str, Any], ttl_seconds: int = JWT_TTL_SECONDS) -> str:
    secret = _require_jwt_secret()
    now = int(time.time())
    body = {**payload, "iat": now, "exp": now + ttl_seconds}
    hdr_b64 = _b64u_encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode("utf-8"))
    pay_b64 = _b64u_encode(json.dumps(body, separators=(",", ":"), ensure_ascii=False).encode("utf-8"))
    signing_input = f"{hdr_b64}.{pay_b64}".encode("ascii")
    sig = hmac.new(secret.encode("utf-8"), signing_input, hashlib.sha256).digest()
    return f"{hdr_b64}.{pay_b64}.{_b64u_encode(sig)}"


def verify_jwt(token: str) -> Optional[dict[str, Any]]:
    secret = JWT_SECRET or ("dev-insecure-local-only" if ALLOW_INSECURE_DEV_AUTH else "")
    if not secret:
        return None
    parts = token.strip().split(".")
    if len(parts) != 3:
        return None
    hdr_b64, pay_b64, sig_b64 = parts
    signing_input = f"{hdr_b64}.{pay_b64}".encode("ascii")
    expected_sig = hmac.new(secret.encode("utf-8"), signing_input, hashlib.sha256).digest()
    try:
        actual_sig = _b64u_decode(sig_b64)
        if not hmac.compare_digest(expected_sig, actual_sig):
            return None
        payload = json.loads(_b64u_decode(pay_b64).decode("utf-8"))
    except Exception:
        return None
    if not isinstance(payload, dict):
        return None
    if int(payload.get("exp", 0)) < int(time.time()):
        return None
    return payload


def sign_file_token(stored_name: str, account_id: str, ttl_seconds: int = 86400 * 7) -> str:
    return create_jwt({"purpose": "file", "file": stored_name, "sub": account_id}, ttl_seconds=ttl_seconds)


def verify_file_token(token: str, stored_name: str) -> bool:
    claims = verify_jwt(token)
    return bool(claims and claims.get("purpose") == "file" and claims.get("file") == stored_name)


class RateLimiter:
    def __init__(self) -> None:
        self._buckets: dict[str, deque[float]] = defaultdict(deque)
        self._last_gc = time.monotonic()

    def check(self, key: str, limit: int, window_sec: int) -> None:
        now = time.monotonic()
        if now - self._last_gc > 300:
            stale = [k for k, dq in self._buckets.items() if not dq or now - dq[-1] > 86400]
            for k in stale:
                self._buckets.pop(k, None)
            self._last_gc = now

        dq = self._buckets[key]
        cutoff = now - window_sec
        while dq and dq[0] < cutoff:
            dq.popleft()
        if len(dq) >= limit:
            raise HTTPException(
                status_code=429,
                detail="Слишком много запросов. Подожди немного и попробуй снова.",
            )
        dq.append(now)


rate_limiter = RateLimiter()


def get_client_ip(request: Request) -> str:
    return (
        request.headers.get("x-forwarded-for", "").split(",")[0].strip()
        or request.headers.get("x-real-ip", "").strip()
        or (request.client.host if request.client else "unknown")
    )


def extract_bearer(authorization: Optional[str]) -> str:
    if not authorization:
        return ""
    raw = authorization.strip()
    if raw.lower().startswith("bearer "):
        return raw[7:].strip()
    return raw


def verify_internal_bot_token(authorization: Optional[str] = Header(default=None)) -> None:
    if not INTERNAL_BOT_TOKEN:
        if ALLOW_INSECURE_DEV_AUTH:
            return
        raise HTTPException(status_code=503, detail="Internal bot token is not configured")
    token = extract_bearer(authorization)
    if not token or not hmac.compare_digest(token, INTERNAL_BOT_TOKEN):
        raise HTTPException(status_code=403, detail="Invalid internal bot token")


def resolve_auth_context(
    request: Request,
    authorization: Optional[str],
    fallback_device_id: Optional[str],
    db: Any,
) -> dict[str, Any]:
    """
    Resolves authenticated account_id:
      1. Preferred: valid JWT (`Bearer <jwt>`) -> account_id strictly from JWT `sub`.
      2. Backwards-compat for legacy APK: static `API_TOKEN` + `userId` -> maps `userId` as `device_id`.
    Applies per-account and per-IP rate limits.
    """
    token = extract_bearer(authorization)
    account_id: Optional[str] = None
    auth_mode = "jwt"

    if token:
        claims = verify_jwt(token)
        if claims and claims.get("sub") and claims.get("purpose", "auth") == "auth":
            account_id = str(claims["sub"])
        elif API_TOKEN and hmac.compare_digest(token, API_TOKEN):
            auth_mode = "legacy_token"
            if not fallback_device_id:
                raise HTTPException(status_code=400, detail="Missing userId for legacy token auth")
            acc = db.ensure_device_account(fallback_device_id)
            account_id = acc["account_id"]
        else:
            raise HTTPException(status_code=401, detail="Недействительный или просроченный токен.")
    elif ALLOW_INSECURE_DEV_AUTH and not API_TOKEN:
        # Explicit local dev opt-in only (fail-closed by default)
        auth_mode = "dev_open"
        dev_id = fallback_device_id or "dev-local-user"
        acc = db.ensure_device_account(dev_id)
        account_id = acc["account_id"]
    else:
        raise HTTPException(status_code=401, detail="Требуется заголовок Authorization.")

    ip = get_client_ip(request)
    rate_limiter.check(f"acc_m:{account_id}", limit=25, window_sec=60)
    rate_limiter.check(f"acc_d:{account_id}", limit=300, window_sec=86400)
    rate_limiter.check(f"ip_m:{ip}", limit=60, window_sec=60)

    return {"account_id": account_id, "auth_mode": auth_mode, "client_ip": ip}
