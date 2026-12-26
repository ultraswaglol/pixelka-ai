"""
Pixelka Core v2.1 — Local Google EmbeddingGemma 300M RAG & Local Gemma 4 E2B Rolling Summary.
Zero cloud quota cost, zero user-facing latency for background indexing & summarization.
"""

from __future__ import annotations

import asyncio
import logging
import os
import re
from typing import Any, Optional

import httpx

logger = logging.getLogger("pixelka_rag")

RAW_HISTORY_WINDOW = int(os.getenv("RAW_HISTORY_WINDOW", "20"))
RAW_HISTORY_MAX_CHARS = int(os.getenv("RAW_HISTORY_MAX_CHARS", "16000"))
SUMMARY_BATCH_THRESHOLD = int(os.getenv("SUMMARY_BATCH_THRESHOLD", "10"))
DOC_CHUNK_SIZE = int(os.getenv("DOC_CHUNK_SIZE", "1000"))
DOC_CHUNK_OVERLAP = int(os.getenv("DOC_CHUNK_OVERLAP", "150"))
DOC_MAX_CHUNKS = int(os.getenv("DOC_MAX_CHUNKS", "80"))

_SUMMARY_SEMAPHORE = asyncio.Semaphore(1)
_ACTIVE_SUMMARY_THREADS: set[tuple[str, str]] = set()
_BACKGROUND_TASKS: set[asyncio.Task[Any]] = set()

_SUMMARY_SYSTEM_PROMPT = (
    "Ты делаешь компактную фактическую выжимку старой части переписки между пользователем и ИИ-помощницей Пикселькой.\n"
    "СТРОГИЕ ПРАВИЛА:\n"
    "1. Сохраняй ВСЕ конкретные числа, суммы, даты, имена, адреса, номера, названия лекарств/товаров, договорённости и принятые решения.\n"
    "2. Если в диалоге разбирался документ — сохрани его ключевые цифры и выводы.\n"
    "3. Пиши коротким маркированным списком на русском языке (6–12 пунктов, максимум 1200 символов).\n"
    "4. Ничего не выдумывай и не добавляй вступлений вроде «Вот выжимка:». Сразу пункты."
)


def _track_task(task: asyncio.Task[Any]) -> None:
    _BACKGROUND_TASKS.add(task)
    task.add_done_callback(_BACKGROUND_TASKS.discard)


def vec_to_pg_literal(vec: Optional[list[float]]) -> Optional[str]:
    if not vec:
        return None
    return "[" + ",".join(f"{float(x):.6f}" for x in vec) + "]"


async def embed_texts(
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    texts: list[str],
    *,
    task_type: str = "document",
    timeout: float = 15.0,
) -> list[Optional[list[float]]]:
    """Computes L2-normalized 768-dim local EmbeddingGemma vectors via studio_ai_gateway."""
    if not texts:
        return []
    out: list[Optional[list[float]]] = [None] * len(texts)
    batch_size = 16
    try:
        async with httpx.AsyncClient(timeout=timeout) as client:
            for start in range(0, len(texts), batch_size):
                batch = [str(t or "").strip()[:3000] for t in texts[start : start + batch_size]]
                resp = await client.post(
                    f"{gateway_base_url}/v1/embeddings",
                    headers=gateway_headers,
                    json={
                        "model": "studio/embeddinggemma",
                        "input": batch,
                        "task_type": task_type,
                    },
                )
                if resp.status_code != 200:
                    logger.warning("embed_texts HTTP %d", resp.status_code)
                    continue
                items = resp.json().get("data") or []
                for idx, item in enumerate(items):
                    emb = item.get("embedding")
                    if isinstance(emb, list) and len(emb) == 768 and start + idx < len(out):
                        out[start + idx] = emb
    except Exception as exc:
        logger.warning("embed_texts failed: %s", exc)
    return out


async def embed_one(
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    text: str,
    *,
    task_type: str = "query",
    timeout: float = 6.0,
) -> Optional[list[float]]:
    if not (text or "").strip():
        return None
    res = await embed_texts(gateway_base_url, gateway_headers, [text], task_type=task_type, timeout=timeout)
    return res[0] if res else None


def chunk_document(
    text: str,
    chunk_size: int = DOC_CHUNK_SIZE,
    overlap: int = DOC_CHUNK_OVERLAP,
    max_chunks: int = DOC_MAX_CHUNKS,
) -> list[str]:
    """Splits a document into overlapping semantic chunks respecting paragraph/sentence boundaries."""
    clean = re.sub(r"\r\n?", "\n", text or "").strip()
    if not clean:
        return []
    if len(clean) <= chunk_size:
        return [clean]

    paragraphs = [p.strip() for p in re.split(r"\n{2,}", clean) if p.strip()]
    chunks: list[str] = []
    buf = ""

    def _flush(s: str) -> None:
        s = s.strip()
        if s and len(chunks) < max_chunks:
            chunks.append(s)

    for para in paragraphs:
        if len(chunks) >= max_chunks:
            break
        if len(para) > chunk_size:
            if buf:
                _flush(buf)
                buf = ""
            step = max(200, chunk_size - overlap)
            for i in range(0, len(para), step):
                if len(chunks) >= max_chunks:
                    break
                piece = para[i : i + chunk_size].strip()
                if piece:
                    chunks.append(piece)
            continue

        if not buf:
            buf = para
        elif len(buf) + 2 + len(para) <= chunk_size:
            buf = buf + "\n\n" + para
        else:
            _flush(buf)
            tail = buf[-overlap:].strip() if overlap > 0 and len(buf) > overlap else ""
            buf = (tail + "\n\n" + para).strip() if tail else para

    if buf and len(chunks) < max_chunks:
        _flush(buf)

    return chunks[:max_chunks]


def schedule_message_embeddings(
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    items: list[tuple[int, str]],
) -> None:
    """Asynchronously embeds saved messages into pixelka_messages.emb_768 (0ms user latency)."""
    valid = [(mid, txt) for mid, txt in items if mid and (txt or "").strip()]
    if not valid:
        return

    async def _run() -> None:
        try:
            vecs = await embed_texts(
                gateway_base_url,
                gateway_headers,
                [txt for _, txt in valid],
                task_type="document",
                timeout=20.0,
            )
            pairs = [(mid, vec) for (mid, _), vec in zip(valid, vecs) if vec is not None]
            if pairs:
                await asyncio.to_thread(db.update_message_embeddings, pairs)
        except Exception as exc:
            logger.warning("Background message embedding failed: %s", exc)

    try:
        loop = asyncio.get_running_loop()
        _track_task(loop.create_task(_run()))
    except RuntimeError:
        pass


def schedule_document_indexing(
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    account_id: str,
    thread_id: str,
    filename: str,
    full_text: str,
) -> None:
    """Chunks & embeds an uploaded document in background into pixelka_document_chunks."""
    chunks = chunk_document(full_text)
    if not chunks:
        return

    async def _run() -> None:
        try:
            vecs = await embed_texts(
                gateway_base_url,
                gateway_headers,
                chunks,
                task_type="document",
                timeout=30.0,
            )
            await asyncio.to_thread(
                db.save_document_chunks,
                account_id,
                thread_id,
                filename,
                chunks,
                vecs,
            )
            logger.info("Indexed document '%s': %d chunks (account=%s)", filename, len(chunks), account_id[:8])
        except Exception as exc:
            logger.warning("Background document indexing failed: %s", exc)

    try:
        loop = asyncio.get_running_loop()
        _track_task(loop.create_task(_run()))
    except RuntimeError:
        pass


async def run_rolling_summary_once(
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    account_id: str,
    thread_id: str,
    *,
    keep_recent: int = RAW_HISTORY_WINDOW,
    batch_threshold: int = SUMMARY_BATCH_THRESHOLD,
) -> bool:
    """
    Updates pixelka_thread_summaries using local Gemma 4 E2B when >= batch_threshold
    older messages have overflowed the raw history window. Returns True if updated.
    """
    key = (account_id, thread_id)
    if key in _ACTIVE_SUMMARY_THREADS:
        return False

    overflow = await asyncio.to_thread(
        db.get_unsummarized_overflow_messages, account_id, thread_id, keep_recent
    )
    if len(overflow) < batch_threshold:
        return False

    _ACTIVE_SUMMARY_THREADS.add(key)
    try:
        async with _SUMMARY_SEMAPHORE:
            # Re-check after acquiring semaphore
            overflow = await asyncio.to_thread(
                db.get_unsummarized_overflow_messages, account_id, thread_id, keep_recent
            )
            if len(overflow) < batch_threshold:
                return False

            # Summarize up to 20 overflow messages per batch to keep local prompt crisp
            batch = overflow[:20]
            new_up_to_id = int(batch[-1]["id"])
            existing = await asyncio.to_thread(db.get_thread_summary, account_id, thread_id)
            prev_summary = (existing.get("summary") or "").strip() if existing else ""

            lines = []
            for m in batch:
                who = "Пользователь" if m["role"] == "user" else "Пикселька"
                snippet = re.sub(r"\s+", " ", str(m["content"] or "")).strip()[:600]
                lines.append(f"{who}: {snippet}")

            user_prompt = ""
            if prev_summary:
                user_prompt += f"Предыдущая выжимка диалога:\n{prev_summary}\n\n"
            user_prompt += (
                "Новые сообщения, которые нужно объединить с выжимкой (сохрани все числа, даты, имена, адреса и решения):\n"
                + "\n".join(lines)
                + "\n\nОбновлённая краткая выжимка:"
            )

            async with httpx.AsyncClient(timeout=95.0) as client:
                resp = await client.post(
                    f"{gateway_base_url}/v1/chat/completions",
                    headers=gateway_headers,
                    json={
                        "model": "studio/local_summary",
                        "messages": [
                            {"role": "system", "content": _SUMMARY_SYSTEM_PROMPT},
                            {"role": "user", "content": user_prompt},
                        ],
                        "stream": False,
                        "max_tokens": 512,
                        "temperature": 0.2,
                    },
                )
                if resp.status_code != 200:
                    logger.warning("Rolling summary HTTP %d", resp.status_code)
                    return False
                data = resp.json()

            new_summary = (
                ((data.get("choices") or [{}])[0].get("message") or {}).get("content") or ""
            ).strip()
            new_summary = re.sub(r"<thought>[\s\S]*?</thought>", "", new_summary).strip()
            if len(new_summary) < 20:
                return False

            await asyncio.to_thread(
                db.upsert_thread_summary,
                account_id,
                thread_id,
                new_summary[:2000],
                new_up_to_id,
            )
            logger.info(
                "Rolling summary updated account=%s thread=%s up_to=%d len=%d model=%s",
                account_id[:8],
                thread_id[:16],
                new_up_to_id,
                len(new_summary),
                data.get("model", "unknown"),
            )
            return True
    except Exception as exc:
        logger.warning("Rolling summary failed: %s", exc)
        return False
    finally:
        _ACTIVE_SUMMARY_THREADS.discard(key)


def schedule_rolling_summary(
    db: Any,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    account_id: str,
    thread_id: str,
) -> None:
    try:
        loop = asyncio.get_running_loop()
        _track_task(
            loop.create_task(
                run_rolling_summary_once(
                    db, gateway_base_url, gateway_headers, account_id, thread_id
                )
            )
        )
    except RuntimeError:
        pass
