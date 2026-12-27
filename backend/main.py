"""
Pixelka Core v2.0.0 — Unified Android + Telegram AI Agent Backend.
Connects to:
  - Layer 1: studio_ai_gateway v2 (FunctionGemma 270M BF16 + Google-first free LLM cascades)
  - Unified PostgreSQL 15 DB (pixelka_db, shared with pixelka_bot)
"""

import base64
import json
import os
import traceback
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Optional

import httpx
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Query, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, Response, StreamingResponse
from pydantic import BaseModel, Field

FALLBACK_MODE = os.getenv("FALLBACK_MODE", "").strip().lower() in ("1", "true", "yes")
FALLBACK_DEGRADED_DETAIL = (
    "Основной сервер временно недоступен — сейчас работает резервный режим. "
    "Чат, фото, файлы и голос работают, а память, списки, расходы и напоминания вернутся после восстановления."
)

try:
    from backend.agent_v2 import (
        build_document_rag_context,
        build_memory_context,
        build_thread_summary_context,
        resume_agent_after_tool_result,
        run_agent_stream,
    )
    from backend.auth import (
        JWT_TTL_SECONDS,
        create_jwt,
        get_client_ip,
        rate_limiter,
        resolve_auth_context,
        verify_file_token,
        verify_internal_bot_token,
    )
    if FALLBACK_MODE:
        from backend.fallback_db import FallbackInMemoryDB as _DBClass
    else:
        from backend.db_pg import UnifiedPostgresDB as _DBClass
    from backend.file_parser import extract_text_from_file
    from backend.quota import (
        AD_REWARD_BONUS,
        DAILY_REQUEST_LIMIT,
        IMAGE_REQUEST_COST,
        should_enforce_quota,
    )
    from backend.rag import (
        RAW_HISTORY_MAX_CHARS,
        RAW_HISTORY_WINDOW,
        embed_one,
        schedule_document_indexing,
    )
    from backend.speech import STT_BACKEND, synthesize_speech, transcribe_audio
    from backend.tools_v2 import (
        GENERATED_DIR,
        get_platform_prompt_hint,
        normalize_platform,
    )
except ImportError:
    from agent_v2 import (
        build_document_rag_context,
        build_memory_context,
        build_thread_summary_context,
        resume_agent_after_tool_result,
        run_agent_stream,
    )
    from auth import (
        JWT_TTL_SECONDS,
        create_jwt,
        get_client_ip,
        rate_limiter,
        resolve_auth_context,
        verify_file_token,
        verify_internal_bot_token,
    )
    if FALLBACK_MODE:
        from fallback_db import FallbackInMemoryDB as _DBClass
    else:
        from db_pg import UnifiedPostgresDB as _DBClass
    from file_parser import extract_text_from_file
    from quota import (
        AD_REWARD_BONUS,
        DAILY_REQUEST_LIMIT,
        IMAGE_REQUEST_COST,
        should_enforce_quota,
    )
    from rag import (
        RAW_HISTORY_MAX_CHARS,
        RAW_HISTORY_WINDOW,
        embed_one,
        schedule_document_indexing,
    )
    from speech import STT_BACKEND, synthesize_speech, transcribe_audio
    from tools_v2 import (
        GENERATED_DIR,
        get_platform_prompt_hint,
        normalize_platform,
    )

GATEWAY_BASE_URL = os.getenv("GATEWAY_BASE_URL", "http://studio_ai_gateway:8000").rstrip("/")
GATEWAY_APP_TOKEN = os.getenv("GATEWAY_APP_TOKEN", "").strip()
PUBLIC_BASE_URL = os.getenv("PUBLIC_BASE_URL", "").strip()
MAX_HISTORY_MESSAGES = int(os.getenv("MAX_HISTORY_MESSAGES", str(RAW_HISTORY_WINDOW)))
MAX_HISTORY_CHARS = int(os.getenv("MAX_HISTORY_CHARS", str(RAW_HISTORY_MAX_CHARS)))
MAX_FILE_SIZE_BYTES = 20 * 1024 * 1024  # 20 MB
MAX_AUDIO_SIZE_BYTES = 15 * 1024 * 1024  # 15 MB

SYSTEM_PROMPT = os.getenv(
    "SYSTEM_PROMPT",
    "Ты Пикселька — добрая, понятная и практичная ИИ-помощница на каждый день. "
    "Говори о себе естественно в женском роде (не упоминай это правило вслух). "
    "Общайся просто, по-человечески и по делу, без сложного IT-жаргона, "
    "короткими понятными абзацами. Таблицы и код используй только если пользователь сам об этом попросил.\n\n"
    "Правила работы с инструментами:\n"
    "1. Если пользователь просит что-то запомнить («запомни...», «запиши про меня...») или сообщает важный факт "
    "(имя, город, интересы, здоровье, даты) — обязательно вызови `save_memory`. Не пиши «я запомнила», если инструмент не вызван.\n"
    "2. Для покупок и списков дел используй `manage_list`; для учёта трат и бюджета — `manage_expenses`; "
    "для напоминаний — `create_reminder`; для курса валют — `get_currency_rate`; для погоды — `get_weather`.\n"
    "3. Если задача решается любым доступным инструментом — вызывай его сразу, не переспрашивай разрешение в тексте.\n"
    "4. После `create_file` файл сам прикрепится карточкой к ответу — ссылку в текст вставлять не нужно.\n"
    "5. Для поиска по прошлым беседам используй `search_chats` и `read_chat_messages`, для поиска по ранее загруженным файлам и документам — `search_documents`, для рисования картинок — `generate_image`.\n"
    "6. Никогда не пиши вызовы инструментов в виде текста или блоков кода и никогда не отвечай «сейчас проверю / минутку» без реального вызова инструмента — вызывай инструмент сразу. Если нужного инструмента нет или действие не удалось — честно скажи об этом.\n"
    "7. Никогда не давай опасных медицинских или юридических предписаний — в сложных случаях мягко советуй обратиться к врачу или специалисту.",
)

FALLBACK_SYSTEM_NOTE = (
    "\n\n[Резервный режим]: Сейчас основной сервер с базой данных временно недоступен. "
    "Чат, веб-поиск, погода, курсы валют, фото, файлы, генерация картинок и действия на телефоне работают, "
    "но долгосрочная память, списки, расходы, напоминания и история других чатов временно недоступны. "
    "Если пользователь просит запомнить факт или изменить списки/расходы/напоминания, "
    "честно и коротко предупреди, что функция временно недоступна до восстановления основного сервера, и не притворяйся, что сохранила."
)

db = _DBClass()

app = FastAPI(title="Pixelka Core API", version="2.2.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["X-Pixelka-Mode", "X-Pixelka-Degraded"],
)


@app.middleware("http")
async def _attach_mode_header(request: Request, call_next):
    response = await call_next(request)
    response.headers["X-Pixelka-Mode"] = "fallback" if FALLBACK_MODE else "primary"
    return response


def _require_primary_db() -> None:
    if FALLBACK_MODE:
        raise HTTPException(
            status_code=503,
            detail=FALLBACK_DEGRADED_DETAIL,
            headers={"X-Pixelka-Mode": "fallback", "X-Pixelka-Degraded": "1"},
        )


def _enforce_daily_quota(account_id: str, platform: str, cost: int = 1) -> dict[str, Any]:
    if not should_enforce_quota(platform):
        return db.get_daily_quota(account_id)
    allowed, quota = db.consume_daily_quota(account_id, cost=cost)
    if not allowed:
        raise HTTPException(
            status_code=429,
            detail={
                "code": "daily_limit_reached",
                "message": "Дневной лимит запросов исчерпан. Посмотрите рекламу, чтобы получить дополнительные запросы.",
                "quota": quota,
            },
        )
    return quota


@app.on_event("startup")
async def _ensure_quota_schema_on_startup() -> None:
    try:
        db.ensure_quota_schema()
    except Exception as exc:
        print(f"[quota] schema check skipped on startup: {exc}")


def _parse_client_history_json(raw: Optional[str]) -> Optional[list[dict[str, str]]]:
    if not raw or not raw.strip():
        return None
    try:
        parsed = json.loads(raw)
        if isinstance(parsed, list):
            return [m for m in parsed if isinstance(m, dict)]
    except Exception:
        pass
    return None


def _sanitize_client_history(
    raw_history: Optional[list[dict[str, Any]]],
    current_user_text: str = "",
    max_messages: int = 16,
    max_chars: int = MAX_HISTORY_CHARS,
) -> list[dict[str, str]]:
    if not raw_history:
        return []
    cleaned: list[dict[str, str]] = []
    for item in raw_history[-max_messages * 2 :]:
        if not isinstance(item, dict):
            continue
        role = str(item.get("role") or "").strip().lower()
        if role not in ("user", "assistant"):
            continue
        content = str(item.get("content") or "").strip()
        if not content:
            continue
        cleaned.append({"role": role, "content": content[:2500]})

    # Avoid duplicating the current user turn if client included it at the tail
    cur_norm = current_user_text.strip()
    if cleaned and cur_norm and cleaned[-1]["role"] == "user" and cleaned[-1]["content"].strip() == cur_norm:
        cleaned.pop()

    cleaned = cleaned[-max_messages:]
    out: list[dict[str, str]] = []
    total = 0
    for msg in reversed(cleaned):
        c = msg["content"]
        if total + len(c) > max_chars and out:
            break
        out.append(msg)
        total += len(c)
    out.reverse()
    return out


def _gateway_headers() -> dict[str, str]:
    headers = {"Content-Type": "application/json"}
    if GATEWAY_APP_TOKEN:
        headers["X-App-Token"] = GATEWAY_APP_TOKEN
        headers["Authorization"] = f"Bearer {GATEWAY_APP_TOKEN}"
    return headers


def _resolve_public_base_url(request: Request) -> str:
    if PUBLIC_BASE_URL:
        return PUBLIC_BASE_URL.rstrip("/")
    return str(request.base_url).rstrip("/")


async def _build_messages(
    account_id: str,
    thread_id: str,
    user_content: Any,
    platform: str = "android",
    auto_execute: bool = False,
    query_text: Optional[str] = None,
    client_history: Optional[list[dict[str, Any]]] = None,
) -> tuple[list[dict[str, Any]], list[dict[str, str]]]:
    q_txt = (query_text if query_text is not None else (user_content if isinstance(user_content, str) else "")).strip()
    # Zero overhead on normal short-memory users (and always skipped in fallback mode)
    need_vec = (not FALLBACK_MODE) and bool(q_txt) and (
        db.count_memories(account_id) > 25 or db.has_document_chunks(account_id, thread_id)
    )
    q_emb = (
        await embed_one(GATEWAY_BASE_URL, _gateway_headers(), q_txt, task_type="query")
        if need_vec
        else None
    )

    summary_block = "" if FALLBACK_MODE else build_thread_summary_context(db, account_id, thread_id)
    memory_block = "" if FALLBACK_MODE else build_memory_context(db, account_id, query_text=q_txt, query_emb_768=q_emb)
    doc_rag_block = (
        build_document_rag_context(db, account_id, thread_id, q_txt, query_emb_768=q_emb)
        if (not FALLBACK_MODE and db.has_document_chunks(account_id, thread_id))
        else ""
    )
    platform_hint = get_platform_prompt_hint(platform, auto_execute=auto_execute)
    history = db.get_history(
        account_id, thread_id, limit=MAX_HISTORY_MESSAGES, max_chars=MAX_HISTORY_CHARS
    )
    if not history and client_history:
        history = _sanitize_client_history(client_history, current_user_text=q_txt)
    fallback_note = FALLBACK_SYSTEM_NOTE if FALLBACK_MODE else ""
    messages: list[dict[str, Any]] = [
        {
            "role": "system",
            "content": SYSTEM_PROMPT + fallback_note + platform_hint + summary_block + memory_block + doc_rag_block,
        }
    ]
    messages.extend(history)
    messages.append({"role": "user", "content": user_content})
    return messages, history


def _detect_image_mime(image_bytes: bytes, content_type: Optional[str]) -> str:
    if image_bytes.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if image_bytes.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if len(image_bytes) >= 12 and image_bytes[:4] == b"RIFF" and image_bytes[8:12] == b"WEBP":
        return "image/webp"
    if image_bytes.startswith((b"GIF87a", b"GIF89a")):
        return "image/gif"
    if content_type and content_type.startswith("image/"):
        return content_type
    return "image/jpeg"


def _prepare_vision_input(
    image_bytes: bytes, content_type: Optional[str], prompt: str
) -> tuple[list[dict[str, Any]], str]:
    mime_type = _detect_image_mime(image_bytes, content_type)
    b64_image = base64.b64encode(image_bytes).decode("utf-8")
    user_prompt = prompt.strip() or "Опиши понятно, что изображено на картинке, и если это чек/документ — выпиши главное."
    content = [
        {"type": "text", "text": user_prompt},
        {"type": "image_url", "image_url": {"url": f"data:{mime_type};base64,{b64_image}"}},
    ]
    return content, user_prompt


# -------------------- Request Schemas --------------------

class DeviceAuthRequest(BaseModel):
    device_id: str = Field(..., min_length=3, max_length=128)


class LinkTelegramRequest(BaseModel):
    code: str = Field(..., min_length=4, max_length=32)
    telegram_chat_id: int


class TelegramAuthRequest(BaseModel):
    telegram_chat_id: int


class LoginByTelegramCodeRequest(BaseModel):
    code: str = Field(..., min_length=4, max_length=16)


class RegisterPushTokenRequest(BaseModel):
    token: str = Field(..., min_length=16, max_length=512)
    platform: str = "android"
    userId: Optional[str] = None


class ChatRequest(BaseModel):
    text: str = Field(..., max_length=12000)
    userId: Optional[str] = None
    chatId: str = "default"
    model: Optional[str] = None
    think: bool = False
    platform: str = "android"
    autoExecute: bool = False
    supportsToolResult: bool = False
    tzOffsetMinutes: Optional[int] = None
    history: Optional[list[dict[str, str]]] = None


class ToolResultRequest(BaseModel):
    run_id: str = Field(..., min_length=4, max_length=64)
    call_id: str = ""
    result: Any = None
    userId: Optional[str] = None


class PopTurnRequest(BaseModel):
    userId: Optional[str] = None
    chatId: str = "default"
    count: int = 1


class TtsRequest(BaseModel):
    text: str = Field(..., max_length=4000)
    userId: Optional[str] = None


class MemoryPayload(BaseModel):
    content: str = Field(..., max_length=2000)
    category: str = "general"
    userId: Optional[str] = None


class ListActionRequest(BaseModel):
    action: str = "show"
    list_name: str = "покупки"
    items: list[str] = Field(default_factory=list)
    item_id: Optional[int] = None
    userId: Optional[str] = None


class ExpenseActionRequest(BaseModel):
    action: str = "summary"
    amount: Optional[float] = None
    category: Optional[str] = None
    note: Optional[str] = None
    period_days: int = 30
    userId: Optional[str] = None


class ReminderCreateRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=500)
    when_iso: Optional[str] = None
    when: Optional[str] = None
    recurrence: Optional[str] = None
    tz_offset_minutes: Optional[int] = None
    userId: Optional[str] = None


class UserRequest(BaseModel):
    userId: Optional[str] = None


class AdRewardRequest(BaseModel):
    userId: Optional[str] = None
    bonus: int = 5


class ApplyReferralRequest(BaseModel):
    userId: Optional[str] = None
    referralCode: str


# -------------------- Health --------------------

@app.get("/health")
async def health() -> dict[str, Any]:
    db_ok = db.ping()
    gw_ok = False
    router_enabled = False
    embeddings_enabled = False
    summarizer_enabled = False
    try:
        async with httpx.AsyncClient(timeout=2.5) as client:
            r = await client.get(f"{GATEWAY_BASE_URL}/health")
            if r.status_code == 200:
                gw_ok = True
                h = r.json()
                router_enabled = bool(h.get("router_enabled"))
                embeddings_enabled = bool(h.get("embeddings_enabled"))
                summarizer_enabled = bool(h.get("summarizer_enabled"))
    except Exception:
        pass
    return {
        "status": "ok" if (db_ok and gw_ok) else "degraded",
        "service": "pixelka-core",
        "version": "2.2.0",
        "mode": "fallback" if FALLBACK_MODE else "primary",
        "stt_backend": STT_BACKEND,
        "db_ok": db_ok,
        "gateway_ok": gw_ok,
        "router_enabled": router_enabled,
        "embeddings_enabled": embeddings_enabled,
        "summarizer_enabled": summarizer_enabled,
    }


# -------------------- Auth & Account Linking --------------------

@app.post("/api/v1/auth/device")
async def auth_device(req: DeviceAuthRequest, request: Request) -> dict[str, Any]:
    ip = get_client_ip(request)
    rate_limiter.check(f"auth_ip:{ip}", limit=30, window_sec=60)
    acc = db.ensure_device_account(req.device_id.strip())
    token = create_jwt({"sub": acc["account_id"], "device_id": acc["device_id"], "purpose": "auth"})
    return {
        "token": token,
        "account_id": acc["account_id"],
        "telegram_linked": acc["telegram_chat_id"] is not None,
        "referral_code": acc["referral_code"],
        "expires_in": JWT_TTL_SECONDS,
    }


@app.post("/api/v1/auth/link_code")
async def create_telegram_link_code(
    request: Request,
    req: Optional[UserRequest] = None,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId if req else None, db)
    code = db.create_link_code(ctx["account_id"], ttl_minutes=30)
    return {
        "code": code,
        "expires_in_minutes": 30,
        "instruction": f"Отправь боту @pixelkaai_bot команду: /link {code}",
    }


@app.post("/api/v1/auth/telegram", dependencies=[Depends(verify_internal_bot_token)])
async def auth_telegram_account(req: TelegramAuthRequest) -> dict[str, Any]:
    _require_primary_db()
    acc = db.ensure_telegram_account(req.telegram_chat_id)
    token = create_jwt(
        {"sub": acc["account_id"], "telegram_chat_id": req.telegram_chat_id, "purpose": "auth"}
    )
    return {
        "token": token,
        "account_id": acc["account_id"],
        "device_linked": acc.get("device_id") is not None,
        "subscription_level": acc.get("subscription_level", "Free"),
        "referral_code": acc.get("referral_code"),
        "expires_in": JWT_TTL_SECONDS,
    }


@app.post("/api/v1/auth/link_telegram", dependencies=[Depends(verify_internal_bot_token)])
async def link_telegram_account(req: LinkTelegramRequest) -> dict[str, Any]:
    _require_primary_db()
    res = db.link_telegram_by_code(req.code, req.telegram_chat_id)
    if not res.get("ok"):
        raise HTTPException(status_code=400, detail="Код недействителен или истёк.")
    return res


@app.post("/api/v1/auth/telegram_login_code", dependencies=[Depends(verify_internal_bot_token)])
async def create_telegram_login_code(req: TelegramAuthRequest) -> dict[str, Any]:
    _require_primary_db()
    code = db.create_login_code(req.telegram_chat_id, ttl_minutes=10)
    return {
        "code": code,
        "expires_in_minutes": 10,
    }


@app.post("/api/v1/auth/login_by_code")
async def login_by_telegram_code(req: LoginByTelegramCodeRequest, request: Request) -> dict[str, Any]:
    _require_primary_db()
    ip = get_client_ip(request)
    rate_limiter.check(f"login_code_ip:{ip}", limit=10, window_sec=60)
    acc = db.consume_login_code(req.code)
    if not acc:
        raise HTTPException(status_code=400, detail="Код недействителен или истёк.")
    token = create_jwt(
        {"sub": acc["account_id"], "telegram_chat_id": acc["telegram_chat_id"], "purpose": "auth"}
    )
    return {
        "token": token,
        "account_id": acc["account_id"],
        "telegram_linked": True,
        "referral_code": acc.get("referral_code"),
        "expires_in": JWT_TTL_SECONDS,
    }


@app.post("/api/v1/push/register")
async def register_push_token(
    req: RegisterPushTokenRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    return db.register_push_token(ctx["account_id"], req.token, platform=req.platform)


@app.delete("/api/v1/account")
async def delete_user_account(
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, None, db)
    return db.delete_account(ctx["account_id"])


# -------------------- Chat & Agent Streaming --------------------

@app.post("/api/v1/chat/stream")
async def chat_stream(
    req: ChatRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> StreamingResponse:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    platform = normalize_platform(req.platform)
    _enforce_daily_quota(ctx["account_id"], platform, cost=1)
    messages, history = await _build_messages(
        ctx["account_id"],
        req.chatId,
        req.text,
        platform=platform,
        auto_execute=req.autoExecute,
        client_history=req.history,
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            history=history,
            user_text=req.text,
            history_user_text=req.text,
            account_id=ctx["account_id"],
            thread_id=req.chatId,
            gateway_base_url=GATEWAY_BASE_URL,
            gateway_headers=_gateway_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=platform,
            think=req.think,
            enable_router=True,
            is_vision=False,
            supports_tool_result=req.supportsToolResult,
            tz_offset_minutes=req.tzOffsetMinutes,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive", "X-Accel-Buffering": "no"},
    )


@app.post("/api/v1/chat")
async def chat_sync(
    req: ChatRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    platform = normalize_platform(req.platform)
    _enforce_daily_quota(ctx["account_id"], platform, cost=1)
    messages, history = await _build_messages(
        ctx["account_id"],
        req.chatId,
        req.text,
        platform=platform,
        auto_execute=req.autoExecute,
        client_history=req.history,
    )
    parts: list[str] = []
    client_actions: list[dict[str, Any]] = []
    files: list[dict[str, Any]] = []
    meta: dict[str, Any] = {}
    async for raw_sse in run_agent_stream(
        messages=messages,
        history=history,
        user_text=req.text,
        history_user_text=req.text,
        account_id=ctx["account_id"],
        thread_id=req.chatId,
        gateway_base_url=GATEWAY_BASE_URL,
        gateway_headers=_gateway_headers(),
        db=db,
        public_base_url=_resolve_public_base_url(request),
        platform=platform,
        think=req.think,
        enable_router=True,
        is_vision=False,
        supports_tool_result=False,
        tz_offset_minutes=req.tzOffsetMinutes,
    ):
        if not raw_sse.startswith("data:"):
            continue
        body = raw_sse[5:].strip()
        if body == "[DONE]":
            break
        try:
            ev = json.loads(body)
        except json.JSONDecodeError:
            continue
        if ev.get("type") == "delta":
            parts.append(str(ev.get("delta", "")))
        elif ev.get("type") == "client_action":
            client_actions.append(ev)
        elif ev.get("type") == "file":
            files.append({"fileName": ev.get("fileName", "file.txt"), "fileUrl": ev.get("fileUrl", "")})
        elif ev.get("type") == "meta":
            meta = ev
        elif ev.get("type") == "error":
            raise HTTPException(status_code=502, detail=ev.get("error", "Ошибка обработки"))

    return {
        "output": "".join(parts).strip() or "Готово.",
        "client_actions": client_actions,
        "files": files,
        "meta": meta,
    }


@app.post("/api/v1/chat/tool_result")
async def chat_tool_result(
    req: ToolResultRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> StreamingResponse:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    return StreamingResponse(
        resume_agent_after_tool_result(
            run_id=req.run_id,
            call_id=req.call_id,
            tool_result=req.result,
            account_id=ctx["account_id"],
            gateway_base_url=GATEWAY_BASE_URL,
            gateway_headers=_gateway_headers(),
            db=db,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive", "X-Accel-Buffering": "no"},
    )


@app.post("/api/v1/chat/pop_last_turn")
async def pop_last_turn(
    req: PopTurnRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    popped = db.pop_last_turn(ctx["account_id"], req.chatId, count=req.count)
    return {"popped": popped > 0, "count": popped}


# -------------------- File & Vision Streaming --------------------

@app.post("/api/v1/chat/file/stream")
async def chat_file_stream(
    request: Request,
    file: UploadFile = File(...),
    userId: Optional[str] = Form(default=None),
    chatId: str = Form(default="default"),
    prompt: str = Form(default=""),
    think: bool = Form(default=False),
    platform: str = Form(default="android"),
    autoExecute: bool = Form(default=False),
    history: Optional[str] = Form(default=None),
    authorization: Optional[str] = Header(default=None),
) -> StreamingResponse:
    ctx = resolve_auth_context(request, authorization, userId, db)
    norm_platform = normalize_platform(platform)
    _enforce_daily_quota(ctx["account_id"], norm_platform, cost=1)
    file_bytes = await file.read()
    if not file_bytes:
        raise HTTPException(status_code=400, detail="Пустой файл.")
    if len(file_bytes) > MAX_FILE_SIZE_BYTES:
        raise HTTPException(status_code=413, detail="Файл превышает лимит 20 МБ.")

    filename = file.filename or "document.txt"
    try:
        extracted_text, truncated = extract_text_from_file(filename, file_bytes)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))

    user_prompt = prompt.strip() or "Проанализируй прикреплённый файл и кратко, простым языком объясни суть."
    trunc_note = "\n[Внимание: файл обрезан по лимиту длины]" if truncated else ""
    fence = "`" * 3
    full_user_content = (
        f"Пользователь прикрепил файл `{filename}`.{trunc_note}\n\n"
        f"Содержимое файла:\n{fence}\n{extracted_text}\n{fence}\n\n"
        f"Запрос пользователя: {user_prompt}"
    )
    preview = extracted_text[:1500] + ("..." if len(extracted_text) > 1500 else "")
    history_entry = f"[Файл: {filename}]\n{preview}\n\nЗапрос: {user_prompt}"

    # Index full document into pixelka_document_chunks (EmbeddingGemma) in background for future RAG questions!
    if not FALLBACK_MODE:
        schedule_document_indexing(
            db, GATEWAY_BASE_URL, _gateway_headers(), ctx["account_id"], chatId, filename, extracted_text
        )

    messages, chat_history = await _build_messages(
        ctx["account_id"],
        chatId,
        full_user_content,
        platform=norm_platform,
        auto_execute=autoExecute,
        query_text=user_prompt,
        client_history=_parse_client_history_json(history),
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            history=chat_history,
            user_text="",
            history_user_text=history_entry,
            account_id=ctx["account_id"],
            thread_id=chatId,
            gateway_base_url=GATEWAY_BASE_URL,
            gateway_headers=_gateway_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=norm_platform,
            think=think,
            enable_router=False,
            is_vision=False,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive", "X-Accel-Buffering": "no"},
    )


@app.post("/api/v1/vision/stream")
async def vision_stream(
    request: Request,
    file: UploadFile = File(...),
    userId: Optional[str] = Form(default=None),
    prompt: str = Form(default=""),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    platform: str = Form(default="android"),
    autoExecute: bool = Form(default=False),
    history: Optional[str] = Form(default=None),
    authorization: Optional[str] = Header(default=None),
) -> StreamingResponse:
    ctx = resolve_auth_context(request, authorization, userId, db)
    norm_platform = normalize_platform(platform)
    _enforce_daily_quota(ctx["account_id"], norm_platform, cost=1)
    image_bytes = await file.read()
    if not image_bytes:
        raise HTTPException(status_code=400, detail="Пустой файл изображения.")
    if len(image_bytes) > MAX_FILE_SIZE_BYTES:
        raise HTTPException(status_code=413, detail="Изображение превышает 20 МБ.")

    content, user_prompt = _prepare_vision_input(image_bytes, file.content_type, prompt)
    messages, chat_history = await _build_messages(
        ctx["account_id"],
        chatId,
        content,
        platform=norm_platform,
        auto_execute=autoExecute,
        query_text=user_prompt,
        client_history=_parse_client_history_json(history),
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            history=chat_history,
            user_text=user_prompt,
            history_user_text=f"[Изображение] {user_prompt}",
            account_id=ctx["account_id"],
            thread_id=chatId,
            gateway_base_url=GATEWAY_BASE_URL,
            gateway_headers=_gateway_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=norm_platform,
            think=think,
            enable_router=False,
            is_vision=True,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive", "X-Accel-Buffering": "no"},
    )


@app.post("/api/v1/vision")
async def vision_sync(
    request: Request,
    file: UploadFile = File(...),
    userId: Optional[str] = Form(default=None),
    prompt: str = Form(default=""),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    platform: str = Form(default="android"),
    autoExecute: bool = Form(default=False),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, str]:
    ctx = resolve_auth_context(request, authorization, userId, db)
    norm_platform = normalize_platform(platform)
    _enforce_daily_quota(ctx["account_id"], norm_platform, cost=1)
    image_bytes = await file.read()
    if not image_bytes:
        raise HTTPException(status_code=400, detail="Пустой файл изображения.")
    if len(image_bytes) > MAX_FILE_SIZE_BYTES:
        raise HTTPException(status_code=413, detail="Изображение превышает 20 МБ.")

    content, user_prompt = _prepare_vision_input(image_bytes, file.content_type, prompt)
    messages, history = await _build_messages(
        ctx["account_id"], chatId, content, platform=norm_platform, auto_execute=autoExecute, query_text=user_prompt
    )
    parts: list[str] = []
    async for raw_sse in run_agent_stream(
        messages=messages,
        history=history,
        user_text=user_prompt,
        history_user_text=f"[Изображение] {user_prompt}",
        account_id=ctx["account_id"],
        thread_id=chatId,
        gateway_base_url=GATEWAY_BASE_URL,
        gateway_headers=_gateway_headers(),
        db=db,
        public_base_url=_resolve_public_base_url(request),
        platform=norm_platform,
        think=think,
        enable_router=False,
        is_vision=True,
    ):
        if raw_sse.startswith("data:") and raw_sse[5:].strip() != "[DONE]":
            try:
                ev = json.loads(raw_sse[5:].strip())
                if ev.get("type") == "delta":
                    parts.append(str(ev.get("delta", "")))
            except json.JSONDecodeError:
                pass
    return {"output": "".join(parts).strip() or "Не удалось распознать изображение."}


# -------------------- Signed Generated File Download --------------------

@app.get("/api/v1/files/{stored_name}")
async def download_generated_file(
    stored_name: str,
    token: str = Query(default=""),
) -> FileResponse:
    safe_name = Path(stored_name).name
    if not token or not verify_file_token(token, safe_name):
        raise HTTPException(status_code=403, detail="Недействительная или просроченная подпись файла.")
    target = (GENERATED_DIR / safe_name).resolve()
    if not target.is_relative_to(GENERATED_DIR.resolve()) or not target.exists():
        raise HTTPException(status_code=404, detail="Файл не найден.")
    display_name = safe_name.split("_", 1)[1] if "_" in safe_name else safe_name
    return FileResponse(path=str(target), filename=display_name)


# -------------------- Memory (JWT + Legacy Backwards Compat) --------------------

@app.get("/api/v1/memory")
async def get_my_memories(
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, None, db)
    return {"memories": db.get_memories(ctx["account_id"], limit=100)}


@app.post("/api/v1/memory")
async def add_my_memory(
    req: MemoryPayload,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="Текст памяти не может быть пустым.")
    cat = (req.category or "general").strip()[:40]
    emb = await embed_one(GATEWAY_BASE_URL, _gateway_headers(), content, task_type="document")
    mid = db.add_memory(ctx["account_id"], content, cat, emb_768=emb)
    return {"memory": {"id": mid, "category": cat, "content": content}}


@app.get("/api/v1/memory/{user_id}")
async def get_user_memories(
    user_id: str,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, user_id, db)
    return {"memories": db.get_memories(ctx["account_id"], limit=100)}


@app.post("/api/v1/memory/{user_id}")
async def create_user_memory(
    user_id: str,
    req: MemoryPayload,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, user_id, db)
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="Текст памяти не может быть пустым.")
    cat = (req.category or "general").strip()[:40]
    emb = await embed_one(GATEWAY_BASE_URL, _gateway_headers(), content, task_type="document")
    mid = db.add_memory(ctx["account_id"], content, cat, emb_768=emb)
    return {"memory": {"id": mid, "category": cat, "content": content}}


@app.put("/api/v1/memory/{user_id}/{memory_id}")
async def update_user_memory(
    user_id: str,
    memory_id: int,
    req: MemoryPayload,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, user_id, db)
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="Текст памяти не может быть пустым.")
    cat = (req.category or "general").strip()[:40]
    emb = await embed_one(GATEWAY_BASE_URL, _gateway_headers(), content, task_type="document")
    if not db.update_memory(ctx["account_id"], memory_id, content, cat, emb_768=emb):
        raise HTTPException(status_code=404, detail="Запись памяти не найдена.")
    return {"updated": True, "memory": {"id": memory_id, "category": cat, "content": content}}


@app.delete("/api/v1/memory/{user_id}/{memory_id}")
async def remove_user_memory(
    user_id: str,
    memory_id: int,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, bool]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, user_id, db)
    return {"deleted": db.delete_memory(ctx["account_id"], memory_id)}


# -------------------- Lists, Expenses, Reminders REST API --------------------

@app.get("/api/v1/lists/all")
async def get_all_list_names(
    request: Request,
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    return {"lists": db.get_list_names(ctx["account_id"])}


@app.get("/api/v1/lists")
async def get_list(
    request: Request,
    list_name: str = Query(default="покупки"),
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    return db.manage_list(ctx["account_id"], "show", list_name=list_name)


@app.post("/api/v1/lists")
async def post_list_action(
    req: ListActionRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    return db.manage_list(
        ctx["account_id"],
        req.action,
        list_name=req.list_name,
        items=req.items,
        item_id=req.item_id,
    )


@app.get("/api/v1/expenses")
async def get_expenses_summary(
    request: Request,
    period_days: int = Query(default=30),
    category: Optional[str] = Query(default=None),
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    summary = db.manage_expenses(ctx["account_id"], "summary", category=category, period_days=period_days)
    recent = db.manage_expenses(ctx["account_id"], "list", period_days=period_days)
    summary["recent"] = recent.get("items", [])
    return summary


@app.post("/api/v1/expenses")
async def post_expense_action(
    req: ExpenseActionRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    return db.manage_expenses(
        ctx["account_id"],
        req.action,
        amount=req.amount,
        category=req.category,
        note=req.note,
        period_days=req.period_days,
    )


@app.delete("/api/v1/expenses/{expense_id}")
async def remove_expense(
    expense_id: int,
    request: Request,
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, bool]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    return {"deleted": db.delete_expense(ctx["account_id"], expense_id)}


@app.get("/api/v1/reminders")
async def get_reminders(
    request: Request,
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    return {"reminders": db.list_reminders(ctx["account_id"])}


@app.post("/api/v1/reminders")
async def create_reminder_rest(
    req: ReminderCreateRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    when_utc: Optional[datetime] = None
    if req.when_iso and req.when_iso.strip():
        raw_iso = req.when_iso.strip().replace("Z", "+00:00")
        try:
            dt = datetime.fromisoformat(raw_iso)
            if dt.tzinfo is not None:
                when_utc = dt.astimezone(timezone.utc).replace(tzinfo=None)
            else:
                when_utc = dt
        except ValueError:
            raise HTTPException(status_code=400, detail="Некорректный формат даты when_iso.")
    if when_utc is None:
        try:
            from backend.time_parser import parse_reminder_when
        except ImportError:
            from time_parser import parse_reminder_when
        tz_min = req.tz_offset_minutes if req.tz_offset_minutes is not None else 180
        when_utc = parse_reminder_when(req.when or "через 1 час", tz_offset_minutes=tz_min)

    rec = (req.recurrence or "").strip() or None
    rid = db.create_reminder(
        ctx["account_id"],
        req.text.strip(),
        when_utc,
        channel="both",
        is_recurring=bool(rec),
        recurrence_rule=rec,
    )
    return {
        "ok": True,
        "reminder": {
            "id": rid,
            "text": req.text.strip(),
            "next_occurrence": when_utc.isoformat() + "Z",
            "is_recurring": bool(rec),
            "recurrence_rule": rec,
            "channel": "both",
        },
    }


@app.delete("/api/v1/reminders/{reminder_id}")
async def remove_reminder(
    reminder_id: int,
    request: Request,
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, bool]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, userId, db)
    return {"deleted": db.delete_reminder(ctx["account_id"], reminder_id)}


# -------------------- STT & TTS --------------------

@app.post("/api/v1/stt")
async def speech_to_text(
    request: Request,
    file: UploadFile = File(...),
    userId: Optional[str] = Form(default=None),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    onlyTranscribe: bool = Form(default=False),
    platform: str = Form(default="android"),
    autoExecute: bool = Form(default=False),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, userId, db)
    audio_bytes = await file.read()
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Пустой аудиофайл.")
    if len(audio_bytes) > MAX_AUDIO_SIZE_BYTES:
        raise HTTPException(status_code=413, detail="Аудиофайл превышает 15 МБ.")

    try:
        transcription = await transcribe_audio(audio_bytes, file.filename or "voice.wav")
    except Exception:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail="Не удалось распознать речь. Попробуй записать ещё раз.")

    if onlyTranscribe or not transcription:
        return {
            "transcription": transcription,
            "output": None,
            "imageUrl": None,
            "fileUrl": None,
            "fileName": None,
        }

    norm_platform = normalize_platform(platform)
    messages, history = await _build_messages(
        ctx["account_id"], chatId, transcription, platform=norm_platform, auto_execute=autoExecute
    )
    parts: list[str] = []
    async for raw_sse in run_agent_stream(
        messages=messages,
        history=history,
        user_text=transcription,
        history_user_text=transcription,
        account_id=ctx["account_id"],
        thread_id=chatId,
        gateway_base_url=GATEWAY_BASE_URL,
        gateway_headers=_gateway_headers(),
        db=db,
        public_base_url=_resolve_public_base_url(request),
        platform=norm_platform,
        think=think,
        enable_router=True,
        is_vision=False,
    ):
        if raw_sse.startswith("data:") and raw_sse[5:].strip() != "[DONE]":
            try:
                ev = json.loads(raw_sse[5:].strip())
                if ev.get("type") == "delta":
                    parts.append(str(ev.get("delta", "")))
            except json.JSONDecodeError:
                pass

    return {
        "transcription": transcription,
        "output": "".join(parts).strip() or "Не удалось получить ответ.",
        "imageUrl": None,
        "fileUrl": None,
        "fileName": None,
    }


@app.post("/api/v1/tts")
async def text_to_speech(
    req: TtsRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> Response:
    resolve_auth_context(request, authorization, req.userId, db)
    if not req.text.strip():
        raise HTTPException(status_code=400, detail="Пустой текст для озвучки.")
    try:
        audio_bytes = await synthesize_speech(req.text)
    except Exception:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail="Не удалось озвучить текст. Попробуй позже.")
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Нет текста для озвучки.")
    return Response(content=audio_bytes, media_type="audio/mpeg")


# -------------------- Legacy Android App Endpoints (Unified DB Backed) --------------------

@app.post("/api/v1/user/create")
async def create_user(
    req: UserRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    _require_primary_db()
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    code = db.create_link_code(ctx["account_id"], ttl_minutes=30)
    token = create_jwt({"sub": ctx["account_id"], "purpose": "auth"})
    return {
        "connection_code": code,
        "account_id": ctx["account_id"],
        "token": token,
    }


@app.post("/api/v1/subscription")
async def get_subscription(
    req: UserRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    acc = db.get_account(ctx["account_id"]) or {}
    now = datetime.now(timezone.utc)
    end_dt = acc.get("end_date")
    month_dt = acc.get("requests_month_start")
    return {
        "subscription_level": acc.get("subscription_level", "Basic"),
        "requests_used": int(acc.get("requests_used", 0)),
        "generated_image": int(acc.get("generated_image", 0)),
        "end_date": end_dt.isoformat() if end_dt else (now + timedelta(days=30)).isoformat(),
        "requests_month_start": month_dt.isoformat() if month_dt else now.replace(day=1).isoformat(),
    }


@app.post("/api/v1/usage/increment")
async def increment_usage(
    req: UserRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, bool]:
    resolve_auth_context(request, authorization, req.userId, db)
    return {"ok": True}


@app.get("/api/v1/quota")
async def get_quota(
    request: Request,
    userId: Optional[str] = Query(default=None),
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, userId, db)
    return db.get_daily_quota(
        ctx["account_id"],
        daily_limit=DAILY_REQUEST_LIMIT,
        image_cost=IMAGE_REQUEST_COST,
        reward_bonus=AD_REWARD_BONUS,
    )


@app.post("/api/v1/ad_reward")
async def ad_reward(
    req: AdRewardRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    rate_limiter.check(f"ad_reward:{ctx['account_id']}", limit=15, window_sec=3600)
    bonus = max(1, min(int(req.bonus or AD_REWARD_BONUS), AD_REWARD_BONUS))
    return db.add_ad_reward(
        ctx["account_id"],
        bonus_requests=bonus,
        daily_limit=DAILY_REQUEST_LIMIT,
        image_cost=IMAGE_REQUEST_COST,
        reward_bonus=AD_REWARD_BONUS,
    )


@app.post("/api/v1/referral")
async def get_referral(
    req: UserRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, Any]:
    ctx = resolve_auth_context(request, authorization, req.userId, db)
    acc = db.get_account(ctx["account_id"]) or {}
    ref_code = acc.get("referral_code") or f"PIX{ctx['account_id'][:6].upper()}"
    return {
        "referral_code": ref_code,
        "referral_link": f"https://t.me/pixelkaai_bot?start=ref_{ref_code}",
        "balance": int(acc.get("referral_balance", 0)),
    }


@app.post("/api/v1/referral/apply")
async def apply_referral(
    req: ApplyReferralRequest,
    request: Request,
    authorization: Optional[str] = Header(default=None),
) -> dict[str, str]:
    resolve_auth_context(request, authorization, req.userId, db)
    return {"status": "ok", "message": "Реферальный код принят!"}
