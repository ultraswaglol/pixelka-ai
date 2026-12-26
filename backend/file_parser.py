import io
import os
import zipfile
from pathlib import Path

MAX_FILE_CHARS = int(os.getenv("MAX_FILE_CHARS", "30000"))
MAX_ZIP_UNCOMPRESSED_BYTES = int(os.getenv("MAX_ZIP_UNCOMPRESSED_BYTES", str(50 * 1024 * 1024)))
MAX_ZIP_ENTRIES = int(os.getenv("MAX_ZIP_ENTRIES", "2000"))
MAX_PDF_PAGES = int(os.getenv("MAX_PDF_PAGES", "150"))

TEXT_EXTENSIONS = {
    ".txt", ".md", ".csv", ".json", ".xml", ".yaml", ".yml",
    ".py", ".dart", ".js", ".ts", ".html", ".css", ".c", ".cpp",
    ".h", ".java", ".kt", ".rs", ".go", ".sh", ".sql", ".log", ".rtf",
}


def _decode_text_bytes(data: bytes) -> str:
    for encoding in ("utf-8", "cp1251", "latin-1"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    return data.decode("utf-8", errors="replace")


def extract_text_from_file(filename: str, data: bytes) -> tuple[str, bool]:
    """Возвращает (извлечённый_текст, был_ли_обрезан)."""
    ext = Path(filename).suffix.lower()

    if ext == ".pdf":
        from pypdf import PdfReader

        reader = PdfReader(io.BytesIO(data))
        pages_text: list[str] = []
        total_chars = 0
        for idx, page in enumerate(reader.pages[:MAX_PDF_PAGES], start=1):
            text = (page.extract_text() or "").strip()
            if text:
                pages_text.append(f"--- Страница {idx} ---\n{text}")
                total_chars += len(text)
                if total_chars > MAX_FILE_CHARS * 2:
                    break
        extracted = "\n\n".join(pages_text)

    elif ext == ".docx":
        # Guard against ZIP-bomb decompression attacks before handing to python-docx
        try:
            with zipfile.ZipFile(io.BytesIO(data)) as zf:
                infos = zf.infolist()
                if len(infos) > MAX_ZIP_ENTRIES:
                    raise ValueError("Слишком сложная структура DOCX-файла.")
                total_uncompressed = sum(i.file_size for i in infos)
                if total_uncompressed > MAX_ZIP_UNCOMPRESSED_BYTES:
                    raise ValueError("Распакованный DOCX превышает допустимый размер.")
        except zipfile.BadZipFile:
            raise ValueError("Файл DOCX повреждён или имеет неверный формат.")

        from docx import Document

        doc = Document(io.BytesIO(data))
        parts: list[str] = [p.text.strip() for p in doc.paragraphs if p.text.strip()]
        for table in doc.tables:
            for row in table.rows:
                cells = [cell.text.strip().replace("\n", " ") for cell in row.cells]
                if any(cells):
                    parts.append(" | ".join(cells))
        extracted = "\n".join(parts)

    elif ext == ".doc":
        raise ValueError(
            "Старый бинарный формат .doc не поддерживается напрямую. "
            "Сохраните файл в .docx или .pdf."
        )

    elif ext in TEXT_EXTENSIONS or ext == "":
        extracted = _decode_text_bytes(data)

    else:
        if b"\x00" in data[:2048]:
            raise ValueError(f"Формат файла {ext} не поддерживается.")
        extracted = _decode_text_bytes(data)

    extracted = extracted.strip()
    if not extracted:
        raise ValueError(
            "Не удалось извлечь текст из файла (возможно, файл пустой или это PDF-скан без текстового слоя)."
        )

    truncated = len(extracted) > MAX_FILE_CHARS
    if truncated:
        extracted = extracted[:MAX_FILE_CHARS]

    return extracted, truncated