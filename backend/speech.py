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
TTS_VOICE_RU = os.getenv("TTS_VOICE_RU", "ru-RU-SvetlanaNeural")
TTS_VOICE_EN = os.getenv("TTS_VOICE_EN", "en-US-AriaNeural")

_whisper_model = None
_whisper_lock = threading.Lock()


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
    return await asyncio.to_thread(_transcribe_sync, audio_bytes, filename)


def _clean_for_tts(text: str) -> str:
    text = re.sub(r"<think>[\s\S]*?</think>", "", text)
    text = re.sub(r"```[\s\S]*?```", " блок кода ", text)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    text = re.sub(r"[#*_~>]", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^\)]+\)", r"\1", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


async def synthesize_speech(text: str) -> bytes:
    import edge_tts

    clean_text = _clean_for_tts(text)
    if not clean_text:
        return b""

    has_cyrillic = bool(re.search(r"[А-Яа-яЁё]", clean_text))
    voice = TTS_VOICE_RU if has_cyrillic else TTS_VOICE_EN

    last_error: Exception | None = None
    for attempt in range(3):
        try:
            communicate = edge_tts.Communicate(clean_text, voice)
            buffer = io.BytesIO()
            async for chunk in communicate.stream():
                if chunk["type"] == "audio":
                    buffer.write(chunk["data"])
            audio = buffer.getvalue()
            if audio:
                return audio
        except Exception as exc:
            last_error = exc
        if attempt < 2:
            await asyncio.sleep(0.5 * (attempt + 1))

    if last_error is not None:
        raise last_error
    return b""