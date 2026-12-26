import base64
import os
import traceback
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Optional

import httpx
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, Response, StreamingResponse
from pydantic import BaseModel

try:
    from backend.agent import build_memory_context, run_agent_stream
    from backend.db import ChatDatabase
    from backend.file_parser import extract_text_from_file
    from backend.speech import synthesize_speech, transcribe_audio
    from backend.tools import (
        GENERATED_DIR,
        get_platform_prompt_hint,
        normalize_platform,
    )
except ImportError:
    from agent import build_memory_context, run_agent_stream
    from db import ChatDatabase
    from file_parser import extract_text_from_file
    from speech import synthesize_speech, transcribe_audio
    from tools import GENERATED_DIR, get_platform_prompt_hint, normalize_platform

LLM_BASE_URL = os.getenv("LLM_BASE_URL", "http://127.0.0.1:11434/v1").rstrip("/")
LLM_API_KEY = os.getenv("LLM_API_KEY", "ollama")
LLM_MODEL = os.getenv("LLM_MODEL", "gemma4:e4b-it-qat")
API_TOKEN = os.getenv("API_TOKEN", "").strip()
PUBLIC_BASE_URL = os.getenv("PUBLIC_BASE_URL", "").strip()

SYSTEM_PROMPT = os.getenv(
    "SYSTEM_PROMPT",
    "Ты Пикселька (Pixelka AI) — умная, дружелюбная и практичная ИИ-помощница. "
    "Говори о себе естественно в женском роде (не упоминай это правило вслух). "
    "Отвечай по делу на языке пользователя, используй Markdown для структуры, кода и списков.\n\n"
    "Строгие правила работы с инструментами:\n"
    "1. Если пользователь просит что-то запомнить («запомни...», «запиши...») или сообщает важный факт о себе, "
    "своих устройствах, проектах или предпочтениях — ОБЯЗАТЕЛЬНО вызови инструмент `save_memory`. "
    "НИКОГДА не пиши «я запомнила» или «я сохранила», если ты не вызвала `save_memory`.\n"
    "2. Если пользователь спрашивает о своих данных, железе, заметках или прошлых фактах — сначала проверь блок "
    "«Долгосрочная память» ниже или вызови `list_memories`.\n"
    "3. Если задача решается любым инструментом (создание файла, обработка фото `process_image`, поиск файлов "
    "`manage_files`, поиск в сети, расчёты, дата, команды терминала `run_command`, проверка сети, статус устройства, "
    "карты, будильник) — вызывай инструмент СРАЗУ, НИКОГДА не спрашивай разрешение в тексте и не пиши код вместо вызова.\n"
    "4. После вызова `create_file` файл автоматически прикрепляется к чату отдельной карточкой — "
    "не добавляй в текст ответа ссылку на скачивание.\n"
    "5. Если пользователь ссылается на другой/прошлый чат по теме («посмотри наш чат про билеты») или по ID "
    "(«посмотри последние сообщения в чате a1b2c3d4») — используй `search_chats` и `read_chat_messages`.\n"
    "6. Для относительных дат типа «завтра» перед созданием события сначала узнай дату через `get_current_time`.",
)
MAX_HISTORY_MESSAGES = int(os.getenv("MAX_HISTORY_MESSAGES", "20"))
MAX_FILE_SIZE_BYTES = 20 * 1024 * 1024  # 20 MB

db = ChatDatabase()

app = FastAPI(title="Pixelka AI Agent Backend", version="0.5.2")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


def verify_token(authorization: Optional[str] = Header(default=None)) -> None:
    if not API_TOKEN:
        return
    if not authorization:
        raise HTTPException(status_code=401, detail="Missing Authorization header")
    token = authorization.removeprefix("Bearer ").strip()
    if token != API_TOKEN:
        raise HTTPException(status_code=403, detail="Invalid API token")


class ChatRequest(BaseModel):
    text: str
    userId: str
    chatId: str = "default"
    model: Optional[str] = None
    think: bool = False
    platform: str = "linux"
    autoExecute: bool = False


class PopTurnRequest(BaseModel):
    userId: str
    chatId: str
    count: int = 1


class TtsRequest(BaseModel):
    text: str


class MemoryPayload(BaseModel):
    content: str
    category: str = "general"


class UserRequest(BaseModel):
    userId: str


class ApplyReferralRequest(BaseModel):
    userId: str
    referralCode: str


def _llm_headers() -> dict[str, str]:
    return {
        "Authorization": f"Bearer {LLM_API_KEY}",
        "Content-Type": "application/json",
    }


def _resolve_public_base_url(request: Request) -> str:
    if PUBLIC_BASE_URL:
        return PUBLIC_BASE_URL.rstrip("/")
    return str(request.base_url).rstrip("/")


def _build_messages(
    user_id: str,
    chat_id: str,
    user_content,
    platform: str = "linux",
    auto_execute: bool = False,
) -> list[dict]:
    memory_block = build_memory_context(db, user_id)
    platform_hint = get_platform_prompt_hint(platform, auto_execute=auto_execute)
    history = db.get_history(user_id, chat_id, limit=MAX_HISTORY_MESSAGES)
    messages: list[dict] = [
        {"role": "system", "content": SYSTEM_PROMPT + platform_hint + memory_block}
    ]
    messages.extend(history)
    messages.append({"role": "user", "content": user_content})
    return messages


async def _call_llm_sync(messages: list[dict], model: str, think: bool = False) -> str:
    payload = {
        "model": model,
        "messages": messages,
        "stream": False,
        "reasoning_effort": "medium" if think else "none",
    }
    try:
        async with httpx.AsyncClient(timeout=180.0) as client:
            response = await client.post(
                f"{LLM_BASE_URL}/chat/completions",
                headers=_llm_headers(),
                json=payload,
            )
            response.raise_for_status()
            data = response.json()
    except httpx.ConnectError:
        raise HTTPException(
            status_code=503,
            detail=f"Не удалось подключиться к локальной LLM по адресу {LLM_BASE_URL}. Проверь, запущена ли Ollama.",
        )
    except httpx.HTTPStatusError as exc:
        raise HTTPException(
            status_code=exc.response.status_code,
            detail=f"Ошибка LLM API: {exc.response.text}",
        )
    except Exception as exc:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=str(exc))

    return (
        data.get("choices", [{}])[0]
        .get("message", {})
        .get("content", "")
        .strip()
    )


def _prepare_vision_input(
    image_bytes: bytes, content_type: Optional[str], prompt: str
) -> tuple[list[dict], str]:
    mime_type = content_type or "image/jpeg"
    if not mime_type.startswith("image/"):
        mime_type = "image/jpeg"

    b64_image = base64.b64encode(image_bytes).decode("utf-8")
    data_uri = f"data:{mime_type};base64,{b64_image}"
    user_prompt = prompt.strip() or "Подробно опиши, что изображено на картинке."

    content = [
        {"type": "text", "text": user_prompt},
        {"type": "image_url", "image_url": {"url": data_uri}},
    ]
    return content, user_prompt


@app.get("/health")
async def health() -> dict[str, str]:
    return {
        "status": "ok",
        "llm_base_url": LLM_BASE_URL,
        "model": LLM_MODEL,
    }


@app.post("/api/v1/chat/pop_last_turn", dependencies=[Depends(verify_token)])
async def pop_last_turn(req: PopTurnRequest) -> dict:
    popped = db.pop_last_turn(req.userId, req.chatId, count=req.count)
    return {"popped": popped > 0, "count": popped}


@app.post("/api/v1/chat", dependencies=[Depends(verify_token)])
async def chat_sync(req: ChatRequest) -> dict[str, str]:
    platform = normalize_platform(req.platform)
    messages = _build_messages(
        req.userId,
        req.chatId,
        req.text,
        platform=platform,
        auto_execute=req.autoExecute,
    )
    assistant_text = await _call_llm_sync(messages, req.model or LLM_MODEL, req.think)
    if not assistant_text:
        assistant_text = "Пустой ответ от локальной модели."
    db.save_turn(req.userId, req.chatId, req.text, assistant_text)
    return {"output": assistant_text}


@app.post("/api/v1/chat/stream", dependencies=[Depends(verify_token)])
async def chat_stream(req: ChatRequest, request: Request) -> StreamingResponse:
    platform = normalize_platform(req.platform)
    messages = _build_messages(
        req.userId,
        req.chatId,
        req.text,
        platform=platform,
        auto_execute=req.autoExecute,
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            model=req.model or LLM_MODEL,
            think=req.think,
            user_id=req.userId,
            chat_id=req.chatId,
            history_user_text=req.text,
            llm_base_url=LLM_BASE_URL,
            llm_headers=_llm_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=platform,
            enable_tools=True,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive"},
    )


@app.post("/api/v1/chat/file/stream", dependencies=[Depends(verify_token)])
async def chat_file_stream(
    request: Request,
    file: UploadFile = File(...),
    userId: str = Form(...),
    chatId: str = Form(default="default"),
    prompt: str = Form(default=""),
    think: bool = Form(default=False),
    platform: str = Form(default="linux"),
    autoExecute: bool = Form(default=False),
) -> StreamingResponse:
    norm_platform = normalize_platform(platform)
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

    user_prompt = prompt.strip() or "Проанализируй прикреплённый файл и кратко изложи суть."
    trunc_note = "\n[Внимание: файл был обрезан по лимиту длины]" if truncated else ""
    fence = "`" * 3

    full_user_content = (
        f"Пользователь прикрепил файл `{filename}`.{trunc_note}\n\n"
        f"Содержимое файла:\n{fence}\n{extracted_text}\n{fence}\n\n"
        f"Запрос пользователя: {user_prompt}"
    )

    preview = extracted_text[:3000] + ("..." if len(extracted_text) > 3000 else "")
    history_entry = f"[Файл: {filename}]\n{preview}\n\nЗапрос: {user_prompt}"

    messages = _build_messages(
        userId,
        chatId,
        full_user_content,
        platform=norm_platform,
        auto_execute=autoExecute,
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            model=LLM_MODEL,
            think=think,
            user_id=userId,
            chat_id=chatId,
            history_user_text=history_entry,
            llm_base_url=LLM_BASE_URL,
            llm_headers=_llm_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=norm_platform,
            enable_tools=True,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive"},
    )


@app.post("/api/v1/vision", dependencies=[Depends(verify_token)])
async def vision_sync(
    file: UploadFile = File(...),
    userId: str = Form(...),
    prompt: str = Form(default=""),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    platform: str = Form(default="linux"),
    autoExecute: bool = Form(default=False),
) -> dict[str, str]:
    image_bytes = await file.read()
    if not image_bytes:
        raise HTTPException(status_code=400, detail="Пустой файл изображения.")

    content, user_prompt = _prepare_vision_input(image_bytes, file.content_type, prompt)
    messages = _build_messages(
        userId,
        chatId,
        content,
        platform=normalize_platform(platform),
        auto_execute=autoExecute,
    )
    assistant_text = await _call_llm_sync(messages, LLM_MODEL, think)
    if not assistant_text:
        assistant_text = "Пустой ответ от Vision-модели."

    db.save_turn(userId, chatId, f"[Изображение] {user_prompt}", assistant_text)
    return {"output": assistant_text}


@app.post("/api/v1/vision/stream", dependencies=[Depends(verify_token)])
async def vision_stream(
    request: Request,
    file: UploadFile = File(...),
    userId: str = Form(...),
    prompt: str = Form(default=""),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    platform: str = Form(default="linux"),
    autoExecute: bool = Form(default=False),
) -> StreamingResponse:
    norm_platform = normalize_platform(platform)
    image_bytes = await file.read()
    if not image_bytes:
        raise HTTPException(status_code=400, detail="Пустой файл изображения.")

    content, user_prompt = _prepare_vision_input(image_bytes, file.content_type, prompt)
    messages = _build_messages(
        userId,
        chatId,
        content,
        platform=norm_platform,
        auto_execute=autoExecute,
    )
    return StreamingResponse(
        run_agent_stream(
            messages=messages,
            model=LLM_MODEL,
            think=think,
            user_id=userId,
            chat_id=chatId,
            history_user_text=f"[Изображение] {user_prompt}",
            llm_base_url=LLM_BASE_URL,
            llm_headers=_llm_headers(),
            db=db,
            public_base_url=_resolve_public_base_url(request),
            platform=norm_platform,
            enable_tools=True,
        ),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "Connection": "keep-alive"},
    )


@app.get("/api/v1/files/{stored_name}")
async def download_generated_file(stored_name: str) -> FileResponse:
    safe_name = Path(stored_name).name
    target = (GENERATED_DIR / safe_name).resolve()
    if not str(target).startswith(str(GENERATED_DIR.resolve())) or not target.exists():
        raise HTTPException(status_code=404, detail="Файл не найден.")
    display_name = safe_name.split("_", 1)[1] if "_" in safe_name else safe_name
    return FileResponse(path=str(target), filename=display_name)


@app.get("/api/v1/memory/{user_id}", dependencies=[Depends(verify_token)])
async def get_user_memories(user_id: str) -> dict:
    return {"memories": db.get_memories(user_id, limit=100)}


@app.post("/api/v1/memory/{user_id}", dependencies=[Depends(verify_token)])
async def create_user_memory(user_id: str, req: MemoryPayload) -> dict:
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="Текст памяти не может быть пустым.")
    category = (req.category or "general").strip()[:40]
    mem_id = db.add_memory(user_id, content, category)
    return {
        "memory": {
            "id": mem_id,
            "category": category,
            "content": content,
        }
    }


@app.put("/api/v1/memory/{user_id}/{memory_id}", dependencies=[Depends(verify_token)])
async def update_user_memory(
    user_id: str, memory_id: int, req: MemoryPayload
) -> dict:
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="Текст памяти не может быть пустым.")
    category = (req.category or "general").strip()[:40]
    updated = db.update_memory(user_id, memory_id, content, category)
    if not updated:
        raise HTTPException(status_code=404, detail="Запись памяти не найдена.")
    return {
        "updated": True,
        "memory": {
            "id": memory_id,
            "category": category,
            "content": content,
        },
    }


@app.delete("/api/v1/memory/{user_id}/{memory_id}", dependencies=[Depends(verify_token)])
async def remove_user_memory(user_id: str, memory_id: int) -> dict[str, bool]:
    return {"deleted": db.delete_memory(user_id, memory_id)}


@app.post("/api/v1/stt", dependencies=[Depends(verify_token)])
async def speech_to_text(
    file: UploadFile = File(...),
    userId: str = Form(...),
    chatId: str = Form(default="default"),
    think: bool = Form(default=False),
    onlyTranscribe: bool = Form(default=False),
    platform: str = Form(default="linux"),
    autoExecute: bool = Form(default=False),
) -> dict[str, Optional[str]]:
    audio_bytes = await file.read()
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Пустой аудиофайл.")

    try:
        transcription = await transcribe_audio(audio_bytes, file.filename or "voice.wav")
    except ImportError:
        raise HTTPException(
            status_code=501,
            detail="faster-whisper не установлен. Выполни: pip install faster-whisper",
        )
    except Exception as exc:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Ошибка STT: {exc}")

    if onlyTranscribe or not transcription:
        return {
            "transcription": transcription,
            "output": None,
            "imageUrl": None,
            "fileUrl": None,
            "fileName": None,
        }

    messages = _build_messages(
        userId,
        chatId,
        transcription,
        platform=normalize_platform(platform),
        auto_execute=autoExecute,
    )
    assistant_text = await _call_llm_sync(messages, LLM_MODEL, think)
    if assistant_text:
        db.save_turn(userId, chatId, transcription, assistant_text)

    return {
        "transcription": transcription,
        "output": assistant_text or "Не удалось получить ответ.",
        "imageUrl": None,
        "fileUrl": None,
        "fileName": None,
    }


@app.post("/api/v1/tts", dependencies=[Depends(verify_token)])
async def text_to_speech(req: TtsRequest) -> Response:
    if not req.text.strip():
        raise HTTPException(status_code=400, detail="Пустой текст для озвучки.")

    try:
        audio_bytes = await synthesize_speech(req.text)
    except ImportError:
        raise HTTPException(
            status_code=501,
            detail="edge-tts не установлен. Выполни: pip install edge-tts",
        )
    except Exception as exc:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Ошибка TTS: {exc}")

    if not audio_bytes:
        raise HTTPException(status_code=400, detail="Нет текста для озвучки.")

    return Response(content=audio_bytes, media_type="audio/mpeg")


@app.post("/api/v1/user/create", dependencies=[Depends(verify_token)])
async def create_user(req: UserRequest) -> dict[str, str]:
    short_id = req.userId.replace("-", "")[:8].upper()
    return {"connection_code": f"LOCAL-{short_id}"}


@app.post("/api/v1/subscription", dependencies=[Depends(verify_token)])
async def get_subscription(req: UserRequest) -> dict:
    now = datetime.now(timezone.utc)
    return {
        "subscription_level": "Basic",
        "requests_used": db.get_usage(req.userId),
        "generated_image": 0,
        "end_date": (now + timedelta(days=30)).isoformat(),
        "requests_month_start": now.replace(day=1).isoformat(),
    }


@app.post("/api/v1/usage/increment", dependencies=[Depends(verify_token)])
async def increment_usage(req: UserRequest) -> dict[str, bool]:
    return {"ok": True}


@app.post("/api/v1/referral", dependencies=[Depends(verify_token)])
async def get_referral(req: UserRequest) -> dict:
    short_id = req.userId.replace("-", "")[:6].upper()
    return {
        "referral_code": f"PIX{short_id}",
        "referral_link": f"https://t.me/pixelkaai_bot?start=ref_{short_id}",
        "balance": 0,
    }


@app.post("/api/v1/referral/apply", dependencies=[Depends(verify_token)])
async def apply_referral(req: ApplyReferralRequest) -> dict[str, str]:
    return {"status": "ok", "message": "Код принят (локальный режим)"}