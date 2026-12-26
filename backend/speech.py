import asyncio
import io
import os
import re
import tempfile
import threading
from pathlib import Path

WHISPER_MODEL_NAME = os.getenv("WHISPER_MODEL", "small")
WHISPER_DEVICE = os.getenv("WHISPER_DEVICE", "cpu")
WHISPER_COMPUTE_TYPE = os.getenv("WHISPER_COMPUTE_TYPE", "int8")
WHISPER_CPU_THREADS = int(os.getenv("WHISPER_CPU_THREADS", "4"))
WHISPER_MAX_CONCURRENCY = int(os.getenv("WHISPER_MAX_CONCURRENCY", "2"))
TTS_VOICE_RU = os.getenv("TTS_VOICE_RU", "ru-RU-SvetlanaNeural")
TTS_VOICE_EN = os.getenv("TTS_VOICE_EN", "en-US-AriaNeural")
PROXY_URL = os.getenv("PROXY_URL", "").strip() or None

_whisper_model = None
_whisper_lock = threading.Lock()
_whisper_sem: asyncio.Semaphore | None = None


def _get_whisper_sem() -> asyncio.Semaphore:
    global _whisper_sem
    if _whisper_sem is None:
        _whisper_sem = asyncio.Semaphore(max(1, WHISPER_MAX_CONCURRENCY))
    return _whisper_sem


def _get_whisper_model():
    global _whisper_model
    if _whisper_model is not None:
        return _whisper_model

    with _whisper_lock:
        if _whisper_model is None:
            from faster_whisper import WhisperModel

            _whisper_model = WhisperModel(
                WHISPER_MODEL_NAME,
                device=WHISPER_DEVICE,
                compute_type=WHISPER_COMPUTE_TYPE,
                cpu_threads=WHISPER_CPU_THREADS,
            )
    return _whisper_model


def _decode_audio_to_16k_float32(path: str):
    """Декодирует любой аудиофайл через PyAV без устаревшего metadata_errors."""
    import av
    import numpy as np

    resampler = av.AudioResampler(format="s16", layout="mono", rate=16000)
    chunks: list[np.ndarray] = []

    with av.open(path, mode="r") as container:
        if not container.streams.audio:
            return np.zeros(0, dtype=np.float32)

        for frame in container.decode(audio=0):
            frame.pts = None
            for resampled in resampler.resample(frame):
                chunks.append(resampled.to_ndarray().reshape(-1))

        for resampled in resampler.resample(None):
            chunks.append(resampled.to_ndarray().reshape(-1))

    if not chunks:
        return np.zeros(0, dtype=np.float32)

    pcm16 = np.concatenate(chunks)
    return (pcm16.astype(np.float32) / 32768.0).clip(-1.0, 1.0)


def _transcribe_sync(audio_bytes: bytes, filename: str) -> str:
    import numpy as np

    ext = Path(filename or "audio.wav").suffix or ".wav"
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=ext, delete=False) as tmp:
            tmp.write(audio_bytes)
            tmp_path = tmp.name

        audio_array = _decode_audio_to_16k_float32(tmp_path)
        if audio_array.size == 0:
            return ""

        model = _get_whisper_model()
        segments, _ = model.transcribe(audio_array, vad_filter=True)
        text = " ".join(seg.text.strip() for seg in segments if seg.text.strip()).strip()

        # Если микрофон был тихим и VAD всё отрезал — пробуем без VAD
        if not text and float(np.max(np.abs(audio_array))) > 0.002:
            segments, _ = model.transcribe(audio_array, vad_filter=False)
            text = " ".join(
                seg.text.strip() for seg in segments if seg.text.strip()
            ).strip()

        return text
    finally:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.remove(tmp_path)
            except OSError:
                pass


async def transcribe_audio(audio_bytes: bytes, filename: str) -> str:
    async with _get_whisper_sem():
        return await asyncio.to_thread(_transcribe_sync, audio_bytes, filename)


def _clean_for_tts(text: str) -> str:
    text = re.sub(r"<think>[\s\S]*?</think>", "", text)
    text = re.sub(r"```[\s\S]*?```", " блок кода ", text)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    text = re.sub(r"\[([^\]]+)\]\([^\)]+\)", r"\1", text)
    text = re.sub(r"[#*_~>•▪▫●○■□◆◇★☆]", " ", text)
    # Strip emoji & non-BMP pictographs (edge-tts sometimes drops SSML streams with close 1006 on 4-byte emoji)
    text = re.sub(r"[\U00010000-\U0010FFFF\u2600-\u27BF\uFE0F\u200D]", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


async def _google_tts_fallback(clean_text: str, lang: str) -> bytes:
    """Zero-key HTTP fallback via Google Translate TTS when Edge WebSocket drops or hangs."""
    import httpx

    # Split into <=180-char chunks at sentence/word boundaries
    chunks: list[str] = []
    buf = ""
    for word in clean_text.split():
        if len(buf) + len(word) + 1 <= 180:
            buf = f"{buf} {word}".strip()
        else:
            if buf:
                chunks.append(buf)
            buf = word[:180]
    if buf:
        chunks.append(buf)

    audio_parts: list[bytes] = []
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/130.0.0.0 Safari/537.36"}
    for proxy_opt in ([None, PROXY_URL] if PROXY_URL else [None]):
        try:
            audio_parts.clear()
            async with httpx.AsyncClient(timeout=10.0, proxy=proxy_opt, headers=headers) as client:
                for ch in chunks[:12]:
                    resp = await client.get(
                        "https://translate.google.com/translate_tts",
                        params={"ie": "UTF-8", "client": "tw-ob", "tl": lang, "q": ch},
                    )
                    resp.raise_for_status()
                    if len(resp.content) > 256:
                        audio_parts.append(resp.content)
            if audio_parts:
                return b"".join(audio_parts)
        except Exception:
            continue
    return b""


async def synthesize_speech(text: str) -> bytes:
    import edge_tts

    clean_text = _clean_for_tts(text)
    if not clean_text:
        return b""

    has_cyrillic = bool(re.search(r"[А-Яа-яЁё]", clean_text))
    primary_voice = TTS_VOICE_RU if has_cyrillic else TTS_VOICE_EN
    alt_voice = "ru-RU-DmitryNeural" if has_cyrillic else "en-US-GuyNeural"
    lang = "ru" if has_cyrillic else "en"
    # Microsoft Edge Russian neural voices occasionally stall on '!' before rare proper nouns;
    # keep original text for attempt 1 and soften '!' -> '.' on retry.
    softened_text = re.sub(r"!+", ".", clean_text)

    attempts = (
        [
            (None, primary_voice, clean_text),
            (PROXY_URL, primary_voice, softened_text),
            (None, alt_voice, softened_text),
        ]
        if PROXY_URL
        else [
            (None, primary_voice, clean_text),
            (None, alt_voice, softened_text),
        ]
    )
    last_error: Exception | None = None
    for idx, (proxy_opt, voice, txt) in enumerate(attempts):
        try:
            async def _fetch_audio() -> bytes:
                communicate = edge_tts.Communicate(txt, voice, proxy=proxy_opt)
                buffer = io.BytesIO()
                async for chunk in communicate.stream():
                    if chunk["type"] == "audio":
                        buffer.write(chunk["data"])
                return buffer.getvalue()

            audio = await asyncio.wait_for(_fetch_audio(), timeout=7.0)
            if audio:
                return audio
        except Exception as exc:
            last_error = exc
        if idx < len(attempts) - 1:
            await asyncio.sleep(0.25)

    fallback_audio = await _google_tts_fallback(clean_text, lang)
    if fallback_audio:
        return fallback_audio

    if last_error is not None:
        raise last_error
    return b""