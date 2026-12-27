"""
Pixelka Core v2 — Two-layer Agent Orchestrator:
  Layer 0: Local FunctionGemma 270M BF16 router via studio_ai_gateway (/v1/route)
           -> Direct 0-quota fast paths (alarm, timer, reminder, calendar, maps, Open-Meteo weather)
           -> Deterministic Russian time post-processing (time_parser.py)
  Layer 1: Cloud LLM via studio_ai_gateway (/v1/chat/completions, Google-first free cascade)
           -> Narrow route-specific tool subsets (fewer tokens, higher precision)
           -> Multi-step server tool loop + two-phase client tool_result continuation
"""

import json
import os
import re
import time
import traceback
import uuid
from datetime import timedelta
from typing import Any, AsyncGenerator, Optional

import httpx

try:
    from backend.rag import (
        schedule_message_embeddings,
        schedule_rolling_summary,
    )
    from backend.time_parser import (
        has_any_duration_hint,
        has_any_time_hint,
        parse_reminder_when,
        refine_alarm_args,
        refine_timer_args,
        timer_total_seconds,
    )
    from backend.tools_v2 import (
        CLIENT_RESULT_TOOLS,
        DEFAULT_TZ_OFFSET,
        MOBILE_PLATFORMS,
        ROUTER_TOOLS_SCHEMA,
        build_client_action,
        execute_tool,
        fetch_weather_open_meteo,
        format_timer_seconds,
        format_weather_reply,
        generate_and_store_image,
        get_tool_label,
        get_tools_for_route,
        normalize_platform,
    )
except ImportError:
    from rag import (
        schedule_message_embeddings,
        schedule_rolling_summary,
    )
    from time_parser import (
        has_any_duration_hint,
        has_any_time_hint,
        parse_reminder_when,
        refine_alarm_args,
        refine_timer_args,
        timer_total_seconds,
    )
    from tools_v2 import (
        CLIENT_RESULT_TOOLS,
        DEFAULT_TZ_OFFSET,
        MOBILE_PLATFORMS,
        ROUTER_TOOLS_SCHEMA,
        build_client_action,
        execute_tool,
        fetch_weather_open_meteo,
        format_timer_seconds,
        format_weather_reply,
        generate_and_store_image,
        get_tool_label,
        get_tools_for_route,
        normalize_platform,
    )

MAX_TOOL_STEPS = int(os.getenv("MAX_TOOL_STEPS", "5"))
ROUTER_TIMEOUT_SEC = float(os.getenv("ROUTER_TIMEOUT_SEC", "4.5"))
PENDING_RUN_TTL_SEC = int(os.getenv("PENDING_RUN_TTL_SEC", "300"))
DIRECT_FAST_TOOLS = {
    "set_alarm",
    "set_timer",
    "create_reminder",
    "create_calendar_event",
    "get_weather",
    "open_maps",
}

# In-memory TTL store for two-phase client tool results (/api/v1/chat/tool_result)
_PENDING_RUNS: dict[str, dict[str, Any]] = {}


def _gc_pending_runs() -> None:
    now = time.monotonic()
    expired = [rid for rid, st in _PENDING_RUNS.items() if now - st["created_at"] > PENDING_RUN_TTL_SEC]
    for rid in expired:
        _PENDING_RUNS.pop(rid, None)


def _sse(payload: dict[str, Any]) -> str:
    return f"data: {json.dumps(payload, ensure_ascii=False)}\n\n"


def build_memory_context(
    db: Any,
    account_id: str,
    query_text: Optional[str] = None,
    query_emb_768: Optional[list[float]] = None,
) -> str:
    try:
        memories = db.get_context_memories(
            account_id,
            query_text=query_text,
            query_emb_768=query_emb_768,
            full_threshold=25,
            recent_n=10,
            top_k=15,
        )
    except Exception:
        return ""
    if not memories:
        return ""
    lines = [f"- [id={m['id']}] ({m['category']}) {m['content']}" for m in memories]
    return (
        "\n\nВАЖНО — Долгосрочная память о пользователе (ты УЖЕ знаешь эти факты о собеседнике; "
        "ОБЯЗАТЕЛЬНО учитывай их в ответах на личные вопросы о здоровье, аллергиях, городе, семье, предпочтениях "
        "и НИКОГДА не говори «я не знаю», если ответ есть ниже):\n"
        + "\n".join(lines)
    )


def build_thread_summary_context(db: Any, account_id: str, thread_id: str) -> str:
    try:
        row = db.get_thread_summary(account_id, thread_id)
    except Exception:
        return ""
    summary = (row.get("summary") or "").strip() if row else ""
    if not summary:
        return ""
    return (
        "\n\nКраткое содержание более ранней части этого чата (учитывай эти факты и цифры, "
        "не проси пользователя повторять их):\n"
        + summary
    )


def build_document_rag_context(
    db: Any,
    account_id: str,
    thread_id: str,
    query_text: Optional[str],
    query_emb_768: Optional[list[float]] = None,
) -> str:
    if not query_text or not query_text.strip():
        return ""
    try:
        chunks = db.search_document_chunks(
            account_id,
            query_text,
            query_emb_768=query_emb_768,
            thread_id=thread_id,
            limit=3,
        )
    except Exception:
        return ""
    if not chunks:
        return ""
    parts = [
        f"[{c['filename']} #{c['chunk_index'] + 1}]:\n{c['content']}"
        for c in chunks
    ]
    return (
        "\n\nРелевантные фрагменты ранее прикреплённых в этом чате документов "
        "(используй их для точного ответа пользователю):\n"
        + "\n---\n".join(parts)
    )


def _save_turn_and_schedule_bg(
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    account_id: str,
    thread_id: str,
    user_text: str,
    assistant_text: str,
) -> None:
    created = db.save_turn(account_id, thread_id, user_text, assistant_text)
    if getattr(db, "is_fallback", False):
        return
    if created:
        schedule_message_embeddings(db, gateway_base_url, gateway_headers, created)
    schedule_rolling_summary(db, gateway_base_url, gateway_headers, account_id, thread_id)


def _parse_arguments(raw: Any) -> dict[str, Any]:
    if isinstance(raw, dict):
        return raw
    text = str(raw or "").strip()
    if not text:
        return {}
    try:
        parsed = json.loads(text)
        return parsed if isinstance(parsed, dict) else {"value": parsed}
    except json.JSONDecodeError:
        return {}


_NEW_TOPIC_PREFIX_RE = re.compile(
    r"^(?:расскажи|объясни|что\s+такое|кто\s+такой|почему|зачем|как\s+устроен|как\s+работает|"
    r"напиши|придумай|посоветуй|переведи|поставь|засеки|разбуди|напомни|какая\s+погода|"
    r"погода\s+в|курс\s+|открой\s+|создай\s+|запомни|покажи\s+на\s+карте|добавь\s+в\s+список|запиши\s+расход)\b",
    re.IGNORECASE,
)
_FOLLOWUP_PREFIX_RE = re.compile(
    r"^(?:а\s+|и\s+ещ[её]|ещ[её]\s+|нет[,\s]|да[,\s]|лучше\s+|тогда\s+|поменяй|измени|перенеси|отмени|убери|туда\b|там\b)",
    re.IGNORECASE,
)
_ANAPHORA_RE = re.compile(
    r"\b(?:туда|там|оттуда|него|не[её]|этого|этой|эту|этот|этом|их|его|е[её]|такой\s+же|тоже)\b",
    re.IGNORECASE,
)
_INFO_QUESTION_RE = re.compile(
    r"(?:^(?:расскажи(?:\s+про|\s+о|\s+мне)?|объясни|что\s+такое|кто\s+такой|как\s+устроен|как\s+работает|почему|зачем)\b|"
    r"на\s+карте\s+мира|политической\s+карте|физической\s+карте)",
    re.IGNORECASE,
)

# Deterministic guard distinguishing reminder MANAGEMENT (delete/cancel/move/edit/list)
# from genuine reminder CREATION (e.g. 'напомни завтра отменить подписку').
_REM_NEGATION_RE = re.compile(
    r"\bне\s+(?:надо\s+|нужно\s+)?напомина(?:й|ть)\b",
    re.IGNORECASE,
)
_REM_CREATE_PREFIX_RE = re.compile(
    r"^\s*(?:(?:привет|пикселька|слушай|эй|пожалуйста)[,!\s]+)*"
    r"(?:напомни(?:\s+мне)?|поставь\s+(?:мне\s+)?напоминан\w*|создай\s+(?:мне\s+)?напоминан\w*|"
    r"добавь\s+(?:мне\s+)?напоминан\w*|запиши\s+(?:мне\s+)?напоминан\w*|сделай\s+(?:мне\s+)?напоминан\w*)\b",
    re.IGNORECASE,
)
_REM_NOUN_RE = re.compile(r"\bнапоминан\w*", re.IGNORECASE)
_REM_MGMT_VERB_RE = re.compile(
    r"\b(?:удал\w*|убер\w*|убра\w*|отмен\w*|очист\w*|сотр\w*|стер\w*|выключ\w*|отключ\w*|"
    r"перенес\w*|сдвин\w*|отлож\w*|поменя\w*|измен\w*|исправ\w*|отредактир\w*|переимен\w*|"
    r"покаж\w*|провер\w*|вывед\w*|список|какие|сколько|есть\s+ли|"
    r"что\s+(?:у\s+меня\s+)?(?:в|с|по)\s+напоминан\w*)\b",
    re.IGNORECASE,
)
_REM_CORRECTION_PREFIX_RE = re.compile(
    r"^\s*(?:нет[,\s]+|лучше\s+|а\s+лучше\s+|давай\s+лучше\s+|не[,\s]+давай\s+)",
    re.IGNORECASE,
)


_REM_OTHER_ENTITY_RE = re.compile(
    r"\b(?:будильник\w*|таймер\w*|календар\w*|встреч\w*|список|списк\w*|покупк\w*|расход\w*|трат\w*|памят\w*)\b",
    re.IGNORECASE,
)


_IMG_GEN_TRIGGER_RE = re.compile(
    r"(?:^|\s|[!,])(?:"
    r"нарисуй\b|"
    r"изобрази\b|"
    r"сгенерируй\s+(?:мне\s+)?(?:[\w-]+\s+){0,2}(?:картин\w*|изображени\w*|рисун\w*|арт\b|открытк\w*|обои\b|аватар\w*|логотип\w*|иллюстрац\w*|фото(?:графи\w*)?\b|карикатур\w*|шарж\w*|портрет\w*|пейзаж\w*|мем\w*|комикс\w*|постер\w*|плакат\w*|баннер\w*|обложк\w*|стикер\w*|эскиз\w*)|"
    r"(?:создай|сделай|набросай)\s+(?:мне\s+)?(?:[\w-]+\s+){0,2}"
    r"(?:картин\w*|изображени\w*|рисун\w*|арт\b|открытк\w*|обои\b|аватар\w*|логотип\w*|иллюстрац\w*|фото(?:графи\w*)?\b|карикатур\w*|шарж\w*|портрет\w*|пейзаж\w*|мем\w*|комикс\w*|постер\w*|плакат\w*|баннер\w*|обложк\w*|стикер\w*|эскиз\w*)"
    r")",
    re.IGNORECASE,
)
_IMG_GEN_EXCLUDE_RE = re.compile(
    r"^\s*(?:как\s+(?:нарисовать|сгенерировать|создать|сделать)|почему|объясни|расскажи|напомни|поставь|добавь\s+в\s+список)\b",
    re.IGNORECASE,
)
_CHAT_HISTORY_QUERY_RE = re.compile(
    r"(?:о\s+ч[её]м\s+мы\s+(?:говорили|общались|переписывались)|"
    r"(?:в|из|про)\s+(?:этом|том|прошл\w+|старом|другом|предыдущ\w+)\s+(?:чат\w*|разговор\w*|бесед\w*|диалог\w*|переписк\w*)|"
    r"(?:прочитай|покажи|найди|посмотри|открой)\s+(?:мой\s+|мои\s+|прошл\w+\s+|стар\w+\s+)?(?:чат\w*|переписк\w*|разговор\w*|диалог\w*)|"
    r"что\s+ты\s+(?:обо\s+мне\s+)?помнишь|"
    r"(?:\b[0-9a-f]{6,12}\b.*(?:чат|разговор|говорил|переписк|бесед|покажи|прочитай)|(?:чат|разговор|говорил|переписк|бесед|покажи|прочитай).*\b[0-9a-f]{6,12}\b))",
    re.IGNORECASE,
)


def is_image_generation_request(user_text: str) -> bool:
    clean = (user_text or "").strip()
    if not clean or len(clean) < 7:
        return False
    if _IMG_GEN_EXCLUDE_RE.search(clean):
        return False
    return bool(_IMG_GEN_TRIGGER_RE.search(clean))


def is_reminder_management_request(
    user_text: str,
    history: Optional[list[dict[str, str]]] = None,
) -> bool:
    """
    Returns True if the user wants to DELETE, CANCEL, MOVE/RESCHEDULE, EDIT, or LIST reminders,
    and False if the user wants to CREATE a new reminder (even if the task itself says
    'напомни отменить подписку' or 'напомни удалить старые фото').
    """
    clean = (user_text or "").strip()
    if not clean:
        return False

    # 1. Explicit negation ('не напоминай про врача', 'больше не надо напоминать')
    if _REM_NEGATION_RE.search(clean):
        return True

    # 2. Explicit creation prefix ('напомни ...', 'поставь напоминание ...') -> CREATE, not management
    if _REM_CREATE_PREFIX_RE.search(clean):
        return False

    # 3. Management verb + reminder noun anywhere ('удали последнее напоминание', 'перенеси напоминание на 10', 'какие напоминания?')
    if _REM_NOUN_RE.search(clean) and _REM_MGMT_VERB_RE.search(clean):
        return True

    # 4. Context-dependent follow-up right after a reminder turn ('удали его', 'перенеси на 10 утра', 'нет, лучше на 11')
    # Never hijack if the user explicitly switched to another entity (alarm, timer, list, expense, memory).
    if history and not _REM_OTHER_ENTITY_RE.search(clean):
        recent_ctx = " ".join(str(m.get("content", "")) for m in history[-2:])
        if _REM_NOUN_RE.search(recent_ctx) or re.search(r"\bнапомни\b", recent_ctx, re.IGNORECASE):
            if _REM_MGMT_VERB_RE.search(clean) or _REM_CORRECTION_PREFIX_RE.search(clean):
                return True

    return False


def _needs_router_history(user_text: str) -> bool:
    """
    Passes prior chat turns to 270M router ONLY on genuine follow-ups / anaphora
    (e.g. 'А в Питере?', 'Нет, лучше на 10 минут', 'И ещё молоко').
    Prevents 270M attention inertia when the user switches to a fresh topic!
    """
    clean = user_text.strip()
    if not clean:
        return False
    if _NEW_TOPIC_PREFIX_RE.search(clean):
        return False
    if _FOLLOWUP_PREFIX_RE.search(clean):
        return True
    if _ANAPHORA_RE.search(clean):
        return True
    words = re.findall(r"[а-яёa-z0-9]+", clean.lower())
    return len(words) <= 2


async def _call_layer0_router(
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    user_text: str,
    history: list[dict[str, str]],
) -> dict[str, Any]:
    """Calls studio_ai_gateway POST /v1/route (FunctionGemma 270M BF16)."""
    use_hist = bool(history) and _needs_router_history(user_text)
    compact_history = (
        [
            {"role": m["role"], "content": str(m.get("content", ""))[:300]}
            for m in history[-2:]
            if m.get("role") in ("user", "assistant") and m.get("content")
        ]
        if use_hist
        else []
    )
    payload = {
        "text": user_text,
        "history": compact_history,
        "tools": ROUTER_TOOLS_SCHEMA,
    }
    try:
        async with httpx.AsyncClient(timeout=ROUTER_TIMEOUT_SEC) as client:
            resp = await client.post(
                f"{gateway_base_url}/v1/route",
                headers=gateway_headers,
                json=payload,
            )
            if resp.status_code == 200:
                return resp.json()
    except Exception:
        pass
    return {"action": "cloud_chat", "reason": "router_error:unreachable", "latency_ms": 0.0}


def _sanitize_label(raw_label: Any, user_text: str) -> str:
    """Prevents 270M router from leaking labels from earlier chat history (e.g. 'Вокзал')."""
    lbl = str(raw_label or "").strip()
    if not lbl:
        return ""
    low_u = user_text.lower()
    words = [w for w in re.findall(r"[а-яёa-z0-9]+", lbl.lower()) if len(w) >= 3]
    if not words:
        return ""
    for w in words:
        stem = w[:4] if len(w) >= 5 else w[:3]
        if stem in low_u:
            return lbl
    return ""


_RECURRENCE_PATTERNS: list[tuple[re.Pattern[str], Optional[str]]] = [
    (re.compile(r"\b(?:каждый\s+день|ежедневн\w*)\b", re.IGNORECASE), "каждый день"),
    (re.compile(r"\b(?:каждые\s+будни|по\s+будням|в\s+будни)\b", re.IGNORECASE), "по будням"),
    (re.compile(r"\b(?:каждую\s+неделю|еженедельн\w*)\b", re.IGNORECASE), "каждую неделю"),
    (re.compile(r"\b(?:каждый\s+месяц|ежемесячн\w*)\b", re.IGNORECASE), "каждый месяц"),
    (
        re.compile(
            r"\bкажд(?:ый|ую|ое)\s+(?:понедельник|вторник|среду|четверг|пятницу|субботу|воскресенье)\b",
            re.IGNORECASE,
        ),
        None,
    ),
    (
        re.compile(
            r"\bпо\s+(?:понедельникам|вторникам|средам|четвергам|пятницам|субботам|воскресеньям)\b",
            re.IGNORECASE,
        ),
        None,
    ),
    (re.compile(r"\bкаждое\s+\d{1,2}(?:-?е)?\s+числ[ао]\b", re.IGNORECASE), None),
]


def _infer_recurrence(user_text: str) -> Optional[str]:
    """Deterministically extracts Russian recurrence rules missed by the 270M router."""
    clean = (user_text or "").strip()
    if not clean:
        return None
    for pat, normalized in _RECURRENCE_PATTERNS:
        m = pat.search(clean)
        if m:
            return normalized or m.group(0).strip().lower()
    return None


def _reminder_text_is_grounded(reminder_text: str, user_text: str) -> bool:
    """Rejects fast-path reminder texts containing hallucinated words absent from user_text."""
    low_u = (user_text or "").lower().replace("ё", "е")
    words = [
        w
        for w in re.findall(r"[а-яёa-z0-9]+", (reminder_text or "").lower().replace("ё", "е"))
        if len(w) >= 4
    ]
    if not words:
        return True
    for w in words:
        stem = w[:4] if len(w) >= 5 else w[:3]
        if stem not in low_u:
            return False
    return True


async def _try_fast_path(
    *,
    tool_name: str,
    raw_args: dict[str, Any],
    user_text: str,
    history: list[dict[str, str]],
    account_id: str,
    thread_id: str,
    platform: str,
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    tz_offset_minutes: int = DEFAULT_TZ_OFFSET * 60,
) -> Optional[list[dict[str, Any]]]:
    """
    Attempts to handle a Layer-0 direct tool with 0 cloud quota.
    Returns list of SSE event dicts + saves turn on success, or None to escalate to cloud.
    """
    call_id = f"fg_{uuid.uuid4().hex[:8]}"
    label = get_tool_label(tool_name)

    # Never hijack an informational question ('расскажи про...', 'что такое...') into a device action
    if _INFO_QUESTION_RE.search(user_text.strip()) and tool_name != "get_weather":
        return None

    if tool_name == "set_alarm":
        if platform not in MOBILE_PLATFORMS:
            return None
        if not has_any_time_hint(user_text):
            return None
        args = refine_alarm_args(user_text, raw_args, tz_offset_minutes=tz_offset_minutes)
        try:
            hour = int(args.get("hour"))
            minute = int(args.get("minute", 0))
        except (TypeError, ValueError):
            return None
        if not (0 <= hour <= 23 and 0 <= minute <= 59):
            return None
        label_txt = _sanitize_label(args.get("label"), user_text)
        _, summary, evt = build_client_action("set_alarm", {"hour": hour, "minute": minute, "label": label_txt})
        reply = f"Ставлю будильник на {hour:02d}:{minute:02d}" + (f" ({label_txt})." if label_txt else ".")
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        return [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": evt["params"]},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": True},
            evt,
            {"type": "delta", "delta": reply},
        ]

    if tool_name == "set_timer":
        if platform not in MOBILE_PLATFORMS:
            return None
        if not has_any_duration_hint(user_text):
            return None
        args = refine_timer_args(user_text, raw_args)
        total = timer_total_seconds(args)
        if total <= 0:
            return None
        label_txt = _sanitize_label(args.get("label"), user_text)
        _, summary, evt = build_client_action("set_timer", {"seconds": total, "label": label_txt})
        pretty = format_timer_seconds(total)
        reply = f"Запускаю таймер на {pretty}" + (f" ({label_txt})." if label_txt else ".")
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        return [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": evt["params"]},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": True},
            evt,
            {"type": "delta", "delta": reply},
        ]

    if tool_name == "create_reminder":
        if is_reminder_management_request(user_text, history):
            return None
        text = str(raw_args.get("text", "")).strip()
        when = str(raw_args.get("when", "")).strip()
        recurrence = str(raw_args.get("recurrence", "")).strip() or _infer_recurrence(user_text)
        if not text:
            return None
        # Escalate to cloud LLM if the 270M router hallucinated words not in user_text
        if not _reminder_text_is_grounded(text, user_text):
            return None
        # Prefer deterministic relative offset directly from user_text over 270M's hallucinated 'when'
        try:
            from backend.time_parser import _extract_relative_delta
        except ImportError:
            from time_parser import _extract_relative_delta
        when_source = user_text if _extract_relative_delta(user_text.lower()) is not None else (when or user_text or "через 1 час")
        when_utc = parse_reminder_when(when_source, tz_offset_minutes=tz_offset_minutes)
        rid = db.create_reminder(
            account_id,
            text,
            when_utc,
            channel="both",
            is_recurring=bool(recurrence),
            recurrence_rule=recurrence,
        )
        when_local = (when_utc + timedelta(minutes=tz_offset_minutes)).strftime("%d.%m.%Y в %H:%M")
        _, summary, evt = build_client_action(
            "create_reminder",
            {
                "id": rid,
                "text": text,
                "when": when or when_local,
                "when_iso": when_utc.isoformat() + "Z",
                "recurrence": recurrence or "",
            },
        )
        rec_part = f" ({recurrence})" if recurrence else ""
        reply = f"Записала напоминание: «{text}» — {when_local}{rec_part}."
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        events: list[dict[str, Any]] = [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": raw_args},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": True},
        ]
        if platform in MOBILE_PLATFORMS:
            events.append(evt)
        events.append({"type": "delta", "delta": reply})
        return events

    if tool_name == "create_calendar_event":
        if platform not in MOBILE_PLATFORMS:
            return None
        ev_title = str(raw_args.get("title", "")).strip()
        start_when = str(raw_args.get("start_when", "")).strip()
        location = _sanitize_label(raw_args.get("location"), user_text)
        if not ev_title or not start_when:
            return None
        when_utc = parse_reminder_when(start_when, tz_offset_minutes=tz_offset_minutes)
        when_local_dt = when_utc + timedelta(minutes=tz_offset_minutes)
        sign = "+" if tz_offset_minutes >= 0 else "-"
        abs_m = abs(tz_offset_minutes)
        tz_str = f"{sign}{abs_m // 60:02d}:{abs_m % 60:02d}"
        start_iso = when_local_dt.strftime(f"%Y-%m-%dT%H:%M:00{tz_str}")
        _, summary, evt = build_client_action(
            "create_calendar_event",
            {"title": ev_title, "start_iso": start_iso, "start_when": start_when, "location": location},
        )
        loc_part = f", место: {location}" if location else ""
        reply = f"Добавляю в календарь: «{ev_title}» ({when_local_dt.strftime('%d.%m.%Y %H:%M')}{loc_part})."
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        return [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": evt["params"]},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": True},
            evt,
            {"type": "delta", "delta": reply},
        ]

    if tool_name == "open_maps":
        query = str(raw_args.get("query", "")).strip()
        if not query or platform == "telegram":
            return None
        _, summary, evt = build_client_action("open_maps", {"query": query})
        reply = f"Открываю на карте: {query}."
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        return [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": evt["params"]},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": True},
            evt,
            {"type": "delta", "delta": reply},
        ]

    if tool_name == "get_weather":
        city = raw_args.get("city")
        w = await fetch_weather_open_meteo(city, db=db, account_id=account_id)
        if w.get("escalate"):
            return None  # Clean escalation to cloud search!
        reply = format_weather_reply(w)
        summary = f"{w['city']}: {w['temp_c']:+.0f}°C" if w.get("ok") else "Уточнение города"
        _save_turn_and_schedule_bg(db, gateway_base_url, gateway_headers, account_id, thread_id, user_text, reply)
        return [
            {"type": "tool_start", "id": call_id, "name": tool_name, "label": label, "args": {"city": city or ""}},
            {"type": "tool_end", "id": call_id, "name": tool_name, "label": label, "summary": summary, "ok": bool(w.get("ok"))},
            {"type": "delta", "delta": reply},
        ]

    return None


async def _run_cloud_loop(
    *,
    working_messages: list[dict[str, Any]],
    model: str,
    tools: list[dict[str, Any]],
    think: bool,
    account_id: str,
    thread_id: str,
    history_user_text: str,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    db: Any,
    public_base_url: str,
    platform: str,
    supports_tool_result: bool = False,
    tz_offset_minutes: int = DEFAULT_TZ_OFFSET * 60,
    require_first_tool: bool = False,
) -> AsyncGenerator[str, None]:
    final_reply_parts: list[str] = []
    emitted_any_delta = False
    had_error = False
    paused_for_client = False
    last_tool_summary = ""
    tools_active = bool(tools)

    try:
        async with httpx.AsyncClient(timeout=180.0) as client:
            for step in range(MAX_TOOL_STEPS):
                payload: dict[str, Any] = {
                    "model": model,
                    "messages": working_messages,
                    "stream": True,
                }
                if tools_active:
                    payload["tools"] = tools
                    if require_first_tool and step == 0:
                        payload["tool_choice"] = "required"

                step_text_parts: list[str] = []
                tool_calls_acc: dict[int, dict[str, str]] = {}

                async with client.stream(
                    "POST",
                    f"{gateway_base_url}/v1/chat/completions",
                    headers=gateway_headers,
                    json=payload,
                ) as response:
                    if response.status_code >= 400:
                        err_body = (await response.aread()).decode("utf-8", errors="ignore")
                        raise RuntimeError(f"Ошибка шлюза ({response.status_code}): {err_body[:300]}")

                    async for line in response.aiter_lines():
                        if not line or not line.startswith("data:"):
                            continue
                        raw = line[len("data:"):].strip()
                        if raw == "[DONE]":
                            break
                        try:
                            chunk = json.loads(raw)
                        except json.JSONDecodeError:
                            continue

                        choices = chunk.get("choices") or []
                        if not choices:
                            continue
                        delta_obj = choices[0].get("delta") or {}

                        reasoning = delta_obj.get("reasoning") or delta_obj.get("reasoning_content")
                        if reasoning and think:
                            yield _sse({"type": "thinking", "thinking": reasoning})

                        delta_tool_calls = delta_obj.get("tool_calls")
                        if delta_tool_calls:
                            for fallback_idx, tc in enumerate(delta_tool_calls):
                                idx = int(tc.get("index", fallback_idx))
                                entry = tool_calls_acc.setdefault(idx, {"id": "", "name": "", "arguments": ""})
                                if tc.get("id"):
                                    entry["id"] = str(tc["id"])
                                fn = tc.get("function") or {}
                                if fn.get("name"):
                                    entry["name"] += str(fn["name"])
                                if "arguments" in fn and fn["arguments"] is not None:
                                    arg_val = fn["arguments"]
                                    if isinstance(arg_val, dict):
                                        entry["arguments"] = json.dumps(arg_val, ensure_ascii=False)
                                    else:
                                        entry["arguments"] += str(arg_val)

                        delta_content = delta_obj.get("content")
                        if delta_content:
                            if emitted_any_delta and not step_text_parts and not delta_content.startswith("\n"):
                                step_text_parts.append("\n\n")
                                final_reply_parts.append("\n\n")
                                yield _sse({"type": "delta", "delta": "\n\n"})
                            step_text_parts.append(delta_content)
                            final_reply_parts.append(delta_content)
                            emitted_any_delta = True
                            yield _sse({"type": "delta", "delta": delta_content})

                if not tool_calls_acc:
                    break

                ordered_calls: list[dict[str, str]] = []
                for idx in sorted(tool_calls_acc.keys()):
                    entry = tool_calls_acc[idx]
                    tname = entry["name"].strip()
                    if not tname:
                        continue
                    ordered_calls.append(
                        {
                            "id": entry["id"] or f"call_{step}_{idx}",
                            "name": tname,
                            "arguments": entry["arguments"] or "{}",
                        }
                    )

                if not ordered_calls:
                    break

                working_messages.append(
                    {
                        "role": "assistant",
                        "content": "".join(step_text_parts),
                        "tool_calls": [
                            {
                                "id": tc["id"],
                                "type": "function",
                                "function": {"name": tc["name"], "arguments": tc["arguments"]},
                            }
                            for tc in ordered_calls
                        ],
                    }
                )

                for tc in ordered_calls:
                    tool_name = tc["name"]
                    call_id = tc["id"]
                    label = get_tool_label(tool_name)
                    parsed_args = _parse_arguments(tc["arguments"])

                    yield _sse(
                        {
                            "type": "tool_start",
                            "id": call_id,
                            "name": tool_name,
                            "label": label,
                            "args": parsed_args,
                        }
                    )

                    # Two-phase client result pause when client explicitly supports /tool_result
                    if supports_tool_result and tool_name in CLIENT_RESULT_TOOLS:
                        _gc_pending_runs()
                        run_id = f"run_{uuid.uuid4().hex[:12]}"
                        _, summary, action_evt = build_client_action(
                            tool_name, parsed_args, run_id=run_id, call_id=call_id
                        )
                        _PENDING_RUNS[run_id] = {
                            "account_id": account_id,
                            "thread_id": thread_id,
                            "working_messages": list(working_messages),
                            "model": model,
                            "tools": tools,
                            "think": think,
                            "history_user_text": history_user_text,
                            "public_base_url": public_base_url,
                            "platform": platform,
                            "expected_call_id": call_id,
                            "tool_name": tool_name,
                            "created_at": time.monotonic(),
                        }
                        yield _sse(action_evt)
                        yield _sse(
                            {
                                "type": "awaiting_tool_result",
                                "run_id": run_id,
                                "call_id": call_id,
                                "tool_name": tool_name,
                                "summary": summary,
                            }
                        )
                        paused_for_client = True
                        break

                    result_dict, summary, ok, extra_events = await execute_tool(
                        name=tool_name,
                        arguments=parsed_args,
                        account_id=account_id,
                        db=db,
                        public_base_url=public_base_url,
                        call_id=call_id,
                        gateway_base_url=gateway_base_url,
                        gateway_headers=gateway_headers,
                        tz_offset_minutes=tz_offset_minutes,
                    )

                    if ok and summary:
                        last_tool_summary = summary

                    yield _sse(
                        {
                            "type": "tool_end",
                            "id": call_id,
                            "name": tool_name,
                            "label": label,
                            "summary": summary,
                            "ok": ok,
                        }
                    )
                    for evt in extra_events:
                        yield _sse(evt)

                    working_messages.append(
                        {
                            "role": "tool",
                            "tool_call_id": call_id,
                            "name": tool_name,
                            "content": json.dumps(result_dict, ensure_ascii=False, default=str),
                        }
                    )

                if paused_for_client:
                    break

    except httpx.ConnectError:
        had_error = True
        yield _sse({"type": "error", "error": "Не удалось подключиться к AI-шлюзу. Попробуй через несколько секунд."})
    except Exception:
        had_error = True
        traceback.print_exc()
        yield _sse({"type": "error", "error": "Временная ошибка обработки запроса. Попробуй ещё раз."})
    finally:
        full_reply = "".join(final_reply_parts).strip()
        if not full_reply and not had_error and not paused_for_client and last_tool_summary:
            full_reply = f"Готово! {last_tool_summary}."
            yield _sse({"type": "delta", "delta": full_reply})
        if full_reply and not had_error and not paused_for_client:
            _save_turn_and_schedule_bg(
                db,
                gateway_base_url,
                gateway_headers,
                account_id,
                thread_id,
                history_user_text,
                full_reply,
            )
        yield "data: [DONE]\n\n"


def _schedule_router_log(db: Any, **kwargs: Any) -> None:
    if getattr(db, "is_fallback", False) or not hasattr(db, "log_router_decision"):
        return
    import asyncio

    async def _write() -> None:
        try:
            await asyncio.to_thread(db.log_router_decision, **kwargs)
        except Exception:
            pass

    try:
        asyncio.create_task(_write())
    except RuntimeError:
        pass


async def run_agent_stream(
    *,
    messages: list[dict[str, Any]],
    history: list[dict[str, str]],
    user_text: str,
    history_user_text: str,
    account_id: str,
    thread_id: str,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    db: Any,
    public_base_url: str,
    platform: str = "android",
    think: bool = False,
    enable_router: bool = True,
    is_vision: bool = False,
    supports_tool_result: bool = False,
    tz_offset_minutes: Optional[int] = None,
) -> AsyncGenerator[str, None]:
    norm_platform = normalize_platform(platform)
    is_fallback = bool(getattr(db, "is_fallback", False))
    eff_tz_min = tz_offset_minutes if tz_offset_minutes is not None else (DEFAULT_TZ_OFFSET * 60)

    # 1. Vision requests go straight to studio/vision (no Layer-0 text router)
    if is_vision:
        low_p = (user_text or "").lower()
        needs_vision_tools = (not is_fallback) and bool(
            re.search(r"(запиш|добав|сохран|расход|чек|список|запомн|потрат)", low_p)
        )
        tools = (
            get_tools_for_route("route_lists_expenses", norm_platform, fallback_mode=is_fallback)
            + get_tools_for_route("route_memory", norm_platform, fallback_mode=is_fallback)
            if needs_vision_tools
            else []
        )
        yield _sse({
            "type": "meta",
            "route": "vision",
            "fast_path": False,
            "model": "studio/vision",
            "tools_count": len(tools),
            "mode": "fallback" if is_fallback else "primary",
        })
        async for chunk in _run_cloud_loop(
            working_messages=list(messages),
            model="studio/vision",
            tools=tools,
            think=think,
            account_id=account_id,
            thread_id=thread_id,
            history_user_text=history_user_text,
            gateway_base_url=gateway_base_url,
            gateway_headers=gateway_headers,
            db=db,
            public_base_url=public_base_url,
            platform=norm_platform,
            supports_tool_result=supports_tool_result,
        ):
            yield chunk
        return

    # 2. Layer-0 FunctionGemma 270M BF16 Routing
    route = "route_multi"
    sub_intent: Optional[str] = None
    router_ms = 0
    action = ""
    tool_name = ""
    raw_args: dict[str, Any] = {}
    escalated_reason: Optional[str] = None
    router_called = False

    if enable_router and not is_fallback and user_text.strip():
        router_called = True
        t0 = time.monotonic()
        r = await _call_layer0_router(gateway_base_url, gateway_headers, user_text, history)
        router_ms = int(r.get("latency_ms") or ((time.monotonic() - t0) * 1000))
        action = str(r.get("action") or "cloud_chat")
        tool_name = str(r.get("tool_name") or "").strip()
        raw_args = _parse_arguments(r.get("arguments"))

        # Native v3 direct fast-path #7: generate_image (with lightweight fallback if router said chat on an explicit draw trigger)
        is_native_img = (
            action == "tool_call"
            and tool_name == "generate_image"
            and not _IMG_GEN_EXCLUDE_RE.search(user_text.strip())
        )
        is_fallback_img = (action != "tool_call" or tool_name == "route_chat") and is_image_generation_request(user_text)

        if is_native_img or is_fallback_img:
            img_prompt = str(raw_args.get("prompt") or "").strip() if is_native_img else ""
            if len(img_prompt) < 3:
                img_prompt = user_text.strip()
            call_id = f"img_{uuid.uuid4().hex[:8]}"
            _schedule_router_log(
                db,
                account_id=account_id,
                thread_id=thread_id,
                platform=norm_platform,
                user_text=user_text,
                router_action=action,
                router_tool=tool_name or None,
                router_args=raw_args or None,
                router_ms=router_ms,
                fast_path_used=True,
                final_route="direct:generate_image",
                escalated_reason=None if is_native_img else "fallback_img_trigger",
            )
            yield _sse(
                {
                    "type": "meta",
                    "route": "direct:generate_image",
                    "fast_path": True,
                    "router_ms": router_ms,
                }
            )
            yield _sse(
                {
                    "type": "tool_start",
                    "id": call_id,
                    "name": "generate_image",
                    "label": get_tool_label("generate_image"),
                    "args": {"prompt": img_prompt},
                }
            )
            img_res = await generate_and_store_image(
                prompt=img_prompt,
                gateway_base_url=gateway_base_url,
                gateway_headers=gateway_headers,
                public_base_url=public_base_url,
                account_id=account_id,
                db=db,
                platform=norm_platform,
            )
            if img_res.get("ok"):
                yield _sse(
                    {
                        "type": "tool_end",
                        "id": call_id,
                        "name": "generate_image",
                        "label": get_tool_label("generate_image"),
                        "summary": f"Готово ({img_res['short_model']})",
                        "ok": True,
                    }
                )
                yield _sse({"type": "delta", "delta": f"IMAGE_URL::{img_res['image_url']}"})
                _save_turn_and_schedule_bg(
                    db,
                    gateway_base_url,
                    gateway_headers,
                    account_id,
                    thread_id,
                    history_user_text,
                    f"[Сгенерировано изображение по запросу: {img_prompt[:200]}]",
                )
            else:
                err_txt = img_res.get("error") or "Не удалось сгенерировать картинку, попробуй ещё раз."
                yield _sse(
                    {
                        "type": "tool_end",
                        "id": call_id,
                        "name": "generate_image",
                        "label": get_tool_label("generate_image"),
                        "summary": "Ошибка генерации",
                        "ok": False,
                    }
                )
                yield _sse({"type": "delta", "delta": err_txt})
            yield "data: [DONE]\n\n"
            return

        # Native v3 route_reminders + safety-net guard if 270M ever confuses delete/move with create_reminder/set_alarm/chat
        if (action == "tool_call" and tool_name == "route_reminders") or is_reminder_management_request(user_text, history):
            route = "route_reminders"
            if not (action == "tool_call" and tool_name == "route_reminders"):
                escalated_reason = "reminder_mgmt_guard"
        elif action == "tool_call" and tool_name in DIRECT_FAST_TOOLS:
            fast_events = await _try_fast_path(
                tool_name=tool_name,
                raw_args=raw_args,
                user_text=user_text,
                history=history,
                account_id=account_id,
                thread_id=thread_id,
                platform=norm_platform,
                db=db,
                gateway_base_url=gateway_base_url,
                gateway_headers=gateway_headers,
                tz_offset_minutes=eff_tz_min,
            )
            if fast_events is not None:
                _schedule_router_log(
                    db,
                    account_id=account_id,
                    thread_id=thread_id,
                    platform=norm_platform,
                    user_text=user_text,
                    router_action=action,
                    router_tool=tool_name or None,
                    router_args=raw_args or None,
                    router_ms=router_ms,
                    fast_path_used=True,
                    final_route=f"direct:{tool_name}",
                )
                yield _sse(
                    {
                        "type": "meta",
                        "route": f"direct:{tool_name}",
                        "fast_path": True,
                        "router_ms": router_ms,
                    }
                )
                for ev in fast_events:
                    yield _sse(ev)
                yield "data: [DONE]\n\n"
                return
            # Escalated from fast path (e.g., unknown city, informational question, ungrounded text, or desktop alarm)
            if _INFO_QUESTION_RE.search(user_text.strip()):
                route = "route_chat"
                escalated_reason = "info_question_guard"
            elif tool_name == "create_reminder" and not _reminder_text_is_grounded(str(raw_args.get("text", "")), user_text):
                route = "route_multi"
                escalated_reason = "ungrounded_reminder_text"
            elif tool_name == "get_weather":
                route = "route_search"
                escalated_reason = "fast_path_declined"
            else:
                route = "route_multi"
                escalated_reason = "fast_path_declined"
        elif action == "tool_call" and tool_name:
            route = tool_name
            if tool_name == "route_lists_expenses":
                sub_intent = str(raw_args.get("sub_intent") or "").strip().lower() or None
        else:
            reason = str(r.get("reason") or "")
            if reason.startswith("router_error:") or reason == "router_disabled":
                route = "route_multi"
                escalated_reason = reason
            else:
                route = "route_chat"

        # Lightweight deterministic safety-net for file creation, URLs, chat-history queries, or entity edits/deletes
        if route == "route_chat":
            low_u = user_text.lower()
            recent_ctx = " ".join(str(m.get("content", "")).lower() for m in history[-2:])
            if _CHAT_HISTORY_QUERY_RE.search(user_text):
                route = "route_memory"
                escalated_reason = "chat_history_guard"
            elif re.search(r"\.(txt|csv|docx|md|json)\b", low_u) or re.search(
                r"(?:создай|сделай|сохрани|сформируй)\s+[\w\s]{0,20}(?:файл|документ|таблиц)", low_u
            ):
                route = "route_device_files"
                escalated_reason = "file_guard"
            elif re.search(r"https?://", low_u):
                route = "route_search"
                escalated_reason = "url_guard"
            elif re.search(
                r"\b(поменяй|измени|исправь|переименуй|удали|убери|отмени|перенеси|обнови|отредактируй)\b",
                low_u,
            ) and (
                re.search(r"(трат|расход|покупк|список|списк|напоминан|памят|запис|описан|пометк|категор|сумм|пункт)", low_u)
                or re.search(r"(трат|расход|покупк|список|списк|напоминан|запомнил|записал)", recent_ctx)
            ):
                escalated_reason = "entity_edit_guard"
                if re.search(r"(трат|расход|покупк|список|списк|описан|пометк|категор|сумм|пункт)", low_u + " " + recent_ctx):
                    route = "route_lists_expenses"
                else:
                    route = "route_multi"

    # 3. Cloud execution via studio_ai_gateway v2 with narrow tool subset
    tools = get_tools_for_route(route, norm_platform, sub_intent=sub_intent, fallback_mode=is_fallback)
    cloud_model = "studio/agent_tools" if tools else "studio/chat"

    yield _sse(
        {
            "type": "meta",
            "route": route,
            "sub_intent": sub_intent,
            "fast_path": False,
            "router_ms": router_ms,
            "model": cloud_model,
            "tools_count": len(tools),
            "mode": "fallback" if is_fallback else "primary",
        }
    )

    cloud_tool_calls: list[dict[str, Any]] = []
    try:
        async for chunk in _run_cloud_loop(
            working_messages=list(messages),
            model=cloud_model,
            tools=tools,
            think=think,
            account_id=account_id,
            thread_id=thread_id,
            history_user_text=history_user_text,
            gateway_base_url=gateway_base_url,
            gateway_headers=gateway_headers,
            db=db,
            public_base_url=public_base_url,
            platform=norm_platform,
            supports_tool_result=supports_tool_result,
            tz_offset_minutes=eff_tz_min,
            require_first_tool=(route in ("route_reminders", "route_lists_expenses", "route_memory")),
        ):
            if chunk.startswith("data: ") and '"tool_start"' in chunk:
                try:
                    ev = json.loads(chunk[6:].strip())
                    if ev.get("type") == "tool_start":
                        cloud_tool_calls.append({"name": ev.get("name"), "args": ev.get("args")})
                except Exception:
                    pass
            yield chunk
    finally:
        if router_called:
            _schedule_router_log(
                db,
                account_id=account_id,
                thread_id=thread_id,
                platform=norm_platform,
                user_text=user_text,
                router_action=action,
                router_tool=tool_name or None,
                router_args=raw_args or None,
                router_ms=router_ms,
                fast_path_used=False,
                final_route=route,
                escalated_reason=escalated_reason,
                cloud_tool_calls=cloud_tool_calls or None,
            )


async def resume_agent_after_tool_result(
    *,
    run_id: str,
    call_id: str,
    tool_result: Any,
    account_id: str,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    db: Any,
) -> AsyncGenerator[str, None]:
    _gc_pending_runs()
    state = _PENDING_RUNS.pop(run_id, None)
    if not state or state["account_id"] != account_id:
        yield _sse({"type": "error", "error": "Сессия инструмента не найдена или истекла."})
        yield "data: [DONE]\n\n"
        return

    tool_name = state["tool_name"]
    label = get_tool_label(tool_name)
    resolved_call_id = call_id or state["expected_call_id"]
    content_str = (
        json.dumps(tool_result, ensure_ascii=False)
        if not isinstance(tool_result, str)
        else tool_result
    )

    yield _sse(
        {
            "type": "tool_end",
            "id": resolved_call_id,
            "name": tool_name,
            "label": label,
            "summary": "Получены данные с устройства",
            "ok": True,
        }
    )

    working_messages = list(state["working_messages"])
    working_messages.append(
        {
            "role": "tool",
            "tool_call_id": resolved_call_id,
            "name": tool_name,
            "content": content_str[:8000],
        }
    )

    async for chunk in _run_cloud_loop(
        working_messages=working_messages,
        model=state["model"],
        tools=state["tools"],
        think=state["think"],
        account_id=account_id,
        thread_id=state["thread_id"],
        history_user_text=state["history_user_text"],
        gateway_base_url=gateway_base_url,
        gateway_headers=gateway_headers,
        db=db,
        public_base_url=state["public_base_url"],
        platform=state["platform"],
        supports_tool_result=True,
    ):
        yield chunk
