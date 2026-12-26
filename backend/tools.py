import ast
import asyncio
import ipaddress
import math
import operator
import os
import re
import socket
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urljoin, urlparse

import httpx

try:
    from backend.db import ChatDatabase
except ImportError:
    from db import ChatDatabase

GENERATED_DIR = Path(
    os.getenv("GENERATED_FILES_DIR", str(Path(__file__).parent / "data" / "generated"))
)
GENERATED_DIR.mkdir(parents=True, exist_ok=True)

TOOL_LABELS: dict[str, str] = {
    "save_memory": "Сохраняю в память",
    "list_memories": "Проверяю память",
    "delete_memory": "Удаляю из памяти",
    "search_chats": "Ищу среди прошлых чатов",
    "read_chat_messages": "Читаю историю чата",
    "get_current_time": "Проверяю дату и время",
    "calculate": "Вычисляю",
    "web_search": "Ищу в интернете",
    "fetch_url": "Читаю веб-страницу",
    "create_file": "Создаю файл",
    "manage_files": "Работаю с файлами",
    "process_image": "Обрабатываю изображение",
    "manage_archive": "Работаю с ZIP-архивом",
    "set_alarm": "Готовлю будильник",
    "set_timer": "Готовлю таймер",
    "create_calendar_event": "Готовлю событие в календаре",
    "open_maps": "Готовлю маршрут на карте",
    "draft_email": "Готовлю черновик письма",
    "draft_sms": "Готовлю черновик SMS",
    "open_url": "Готовлю ссылку",
    "toggle_flashlight": "Управление фонариком",
    "run_command": "Готовлю команду терминала",
    "get_device_status": "Запрос статуса устройства",
    "check_network": "Готовлю проверку сети",
}

ALL_PLATFORMS = {"android", "ios", "linux", "macos", "windows", "web", "telegram"}
DESKTOP_PLATFORMS = {"linux", "macos", "windows"}
MOBILE_PLATFORMS = {"android", "ios"}
NATIVE_IO_PLATFORMS = {"android", "ios", "linux", "macos", "windows"}
CLIENT_UI_PLATFORMS = {"android", "ios", "linux", "macos", "windows", "web"}

TOOL_PLATFORMS: dict[str, set[str]] = {
    # Серверные инструменты — доступны везде (включая Telegram)
    "save_memory": ALL_PLATFORMS,
    "list_memories": ALL_PLATFORMS,
    "delete_memory": ALL_PLATFORMS,
    "search_chats": ALL_PLATFORMS,
    "read_chat_messages": ALL_PLATFORMS,
    "get_current_time": ALL_PLATFORMS,
    "calculate": ALL_PLATFORMS,
    "web_search": ALL_PLATFORMS,
    "fetch_url": ALL_PLATFORMS,
    "create_file": ALL_PLATFORMS,
    # Кроссплатформенные клиентские действия
    "open_maps": CLIENT_UI_PLATFORMS,
    "draft_email": CLIENT_UI_PLATFORMS,
    "open_url": CLIENT_UI_PLATFORMS,
    # Чистые Dart-инструменты и диагностика (Android + iOS + Desktop)
    "manage_files": NATIVE_IO_PLATFORMS,
    "process_image": NATIVE_IO_PLATFORMS,
    "manage_archive": NATIVE_IO_PLATFORMS,
    "get_device_status": NATIVE_IO_PLATFORMS,
    "check_network": NATIVE_IO_PLATFORMS,
    # Только десктоп (терминал на машине пользователя)
    "run_command": DESKTOP_PLATFORMS,
    # Мобильные системные действия (Android / iOS)
    "set_alarm": MOBILE_PLATFORMS,
    "set_timer": MOBILE_PLATFORMS,
    "create_calendar_event": MOBILE_PLATFORMS,
    "draft_sms": MOBILE_PLATFORMS,
    "toggle_flashlight": MOBILE_PLATFORMS,
}

TOOL_SCHEMAS: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "save_memory",
            "description": (
                "Обязательный инструмент для сохранения факта о пользователе в постоянную память "
                "(железо, имя, предпочтения, проекты, даты, заметки)."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "content": {
                        "type": "string",
                        "description": "Краткая и чёткая формулировка факта.",
                    },
                    "category": {
                        "type": "string",
                        "description": "Категория: personal, preference, work, note, general.",
                    },
                },
                "required": ["content"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "list_memories",
            "description": "Ищет или выводит сохранённые факты из долгосрочной памяти пользователя.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "Необязательное ключевое слово для поиска.",
                    }
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "delete_memory",
            "description": "Удаляет запись из долгосрочной памяти по её числовому ID.",
            "parameters": {
                "type": "object",
                "properties": {
                    "memory_id": {
                        "type": "integer",
                        "description": "ID записи в памяти.",
                    }
                },
                "required": ["memory_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_chats",
            "description": (
                "Ищет другие чаты пользователя по ключевым словам или возвращает список последних "
                "чатов с их chat_id и превью."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "Ключевые слова или пустая строка для списка последних чатов.",
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Сколько чатов вернуть (1–15, по умолчанию 8).",
                    },
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_chat_messages",
            "description": (
                "Читает последние сообщения из указанного чата пользователя по полному chat_id "
                "или его префиксу (например, 8 символов)."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "chat_id": {
                        "type": "string",
                        "description": "Полный ID чата или его первые 8 символов.",
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Сколько последних сообщений прочитать (1–25, по умолчанию 12).",
                    },
                },
                "required": ["chat_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_current_time",
            "description": "Возвращает текущие дату, день недели и время.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "calculate",
            "description": "Точно вычисляет математическое выражение (арифметика, sqrt, sin, cos, log, pi, e).",
            "parameters": {
                "type": "object",
                "properties": {
                    "expression": {
                        "type": "string",
                        "description": "Математическое выражение, например '(1250 * 0.85) + sqrt(144)'.",
                    }
                },
                "required": ["expression"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "web_search",
            "description": "Ищет актуальную информацию в интернете (новости, курсы, погода, факты, документация).",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Поисковый запрос."},
                    "max_results": {
                        "type": "integer",
                        "description": "Количество результатов (1–8, по умолчанию 5).",
                    },
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "fetch_url",
            "description": "Загружает веб-страницу по URL и извлекает её основной текст.",
            "parameters": {
                "type": "object",
                "properties": {
                    "url": {
                        "type": "string",
                        "description": "Полный URL (http:// или https://).",
                    }
                },
                "required": ["url"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_file",
            "description": (
                "Создаёт готовый файл (txt, md, csv или docx) и автоматически прикрепляет его карточкой в чат."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "filename": {
                        "type": "string",
                        "description": "Имя файла с расширением, например 'plan.docx' или 'budget.csv'.",
                    },
                    "content": {
                        "type": "string",
                        "description": "Полное содержимое файла.",
                    },
                },
                "required": ["filename", "content"],
            },
        },
    },
    # --- Лёгкие кроссплатформенные Dart-инструменты (выполняются прямо на устройстве) ---
    {
        "type": "function",
        "function": {
            "name": "manage_files",
            "description": (
                "Работает с локальными папками прямо на устройстве (без терминала): "
                "mode='list' (список последних файлов), mode='find_large' (самые большие файлы), "
                "mode='search' (поиск файла по части имени). Вызывай сразу."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "mode": {
                        "type": "string",
                        "description": "Режим: 'list', 'find_large' или 'search'.",
                    },
                    "folder": {
                        "type": "string",
                        "description": "Папка: 'downloads', 'documents', 'pictures', 'desktop', 'outputs' или путь.",
                    },
                    "query": {
                        "type": "string",
                        "description": "Часть имени файла (только для mode='search').",
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Сколько файлов показать (1–30, по умолчанию 10).",
                    },
                },
                "required": ["mode"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "process_image",
            "description": (
                "Обрабатывает изображение прямо на устройстве: сжатие, изменение размера, поворот, "
                "чёрно-белый фильтр, конвертация JPG/PNG. Если пользователь имеет в виду последнее "
                "прикреплённое в чате фото — передай source_path='last_image' (или оставь пустым)."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "source_path": {
                        "type": "string",
                        "description": "Путь к файлу или 'last_image' для последнего фото в чате.",
                    },
                    "max_width": {
                        "type": "integer",
                        "description": "Максимальная ширина в пикселях (необязательно, например 1280).",
                    },
                    "quality": {
                        "type": "integer",
                        "description": "Качество JPG от 10 до 95 (по умолчанию 80).",
                    },
                    "format": {
                        "type": "string",
                        "description": "Итоговый формат: 'jpg' или 'png'.",
                    },
                    "grayscale": {
                        "type": "boolean",
                        "description": "true — сделать чёрно-белым.",
                    },
                    "rotate": {
                        "type": "integer",
                        "description": "Поворот в градусах: 0, 90, 180 или 270.",
                    },
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "manage_archive",
            "description": (
                "Работает с ZIP-архивами прямо на устройстве: mode='list' (посмотреть содержимое), "
                "mode='extract' (распаковать), mode='create' (упаковать файл или папку в ZIP). "
                "Для последнего прикреплённого файла в чате передай source_path='last_file'."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "mode": {
                        "type": "string",
                        "description": "Режим: 'list', 'extract' или 'create'.",
                    },
                    "source_path": {
                        "type": "string",
                        "description": "Путь к архиву/файлу/папке или 'last_file' для последнего файла в чате.",
                    },
                    "output_name": {
                        "type": "string",
                        "description": "Имя нового ZIP-файла (только для mode='create', необязательно).",
                    },
                },
                "required": ["mode"],
            },
        },
    },
    # --- Прочие клиентские действия ---
    {
        "type": "function",
        "function": {
            "name": "run_command",
            "description": (
                "Выполняет команду в локальном терминале на компьютере пользователя "
                "(например: 'ip neigh' для устройств в сети, 'df -h' для диска, 'free -h' для ОЗУ, "
                "'ping -c 3 ya.ru', 'uname -a'). "
                "Для поиска файлов, сжатия фото и ZIP предпочитай `manage_files`, `process_image`, `manage_archive`. "
                "ОБЯЗАТЕЛЬНО вызывай этот инструмент СРАЗУ — НИКОГДА не спрашивай разрешения текстом."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "command": {
                        "type": "string",
                        "description": "Точная shell-команда для выполнения на компьютере пользователя.",
                    },
                    "reason": {
                        "type": "string",
                        "description": "Короткое понятное описание, зачем нужна эта команда.",
                    },
                },
                "required": ["command"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_device_status",
            "description": (
                "Показывает состояние устройства пользователя: заряд батареи, свободную память/диск "
                "и локальный IP-адрес в сети. Вызывай сразу, без вопросов в тексте."
            ),
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "check_network",
            "description": (
                "Проверяет доступность хоста/сайта/сервера прямо с устройства пользователя "
                "(DNS-резолв + TCP-подключение к порту и время отклика в мс). Вызывай сразу."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "host": {
                        "type": "string",
                        "description": "Домен или IP-адрес, например 'ya.ru' или '192.168.1.1'.",
                    },
                    "port": {
                        "type": "integer",
                        "description": "TCP-порт для проверки (по умолчанию 443, для HTTP 80, для SSH 22).",
                    },
                },
                "required": ["host"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_alarm",
            "description": "Ставит будильник на телефоне пользователя на указанное время.",
            "parameters": {
                "type": "object",
                "properties": {
                    "hour": {"type": "integer", "description": "Час (0–23)."},
                    "minute": {"type": "integer", "description": "Минуты (0–59, по умолчанию 0)."},
                    "label": {"type": "string", "description": "Подпись будильника."},
                },
                "required": ["hour"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_timer",
            "description": "Запускает таймер обратного отсчёта на телефоне пользователя.",
            "parameters": {
                "type": "object",
                "properties": {
                    "seconds": {
                        "type": "integer",
                        "description": "Длительность в секундах (5 минут = 300).",
                    },
                    "label": {"type": "string", "description": "Подпись таймера."},
                },
                "required": ["seconds"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_calendar_event",
            "description": (
                "Создаёт событие в системном календаре телефона. Для относительных дат ('завтра') "
                "сначала узнай текущую дату через get_current_time."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "title": {"type": "string", "description": "Название события."},
                    "start_iso": {
                        "type": "string",
                        "description": "Начало в ISO 8601, например '2026-12-26T15:00:00'.",
                    },
                    "end_iso": {"type": "string", "description": "Окончание в ISO 8601."},
                    "description": {"type": "string", "description": "Описание события."},
                    "location": {"type": "string", "description": "Место проведения."},
                },
                "required": ["title", "start_iso"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "open_maps",
            "description": "Открывает адрес, место или маршрут на карте.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Адрес или название места."}
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "draft_email",
            "description": "Подготавливает черновик электронного письма.",
            "parameters": {
                "type": "object",
                "properties": {
                    "to": {"type": "string", "description": "Email получателя."},
                    "subject": {"type": "string", "description": "Тема письма."},
                    "body": {"type": "string", "description": "Текст письма."},
                },
                "required": ["body"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "draft_sms",
            "description": "Подготавливает черновик SMS-сообщения на телефоне.",
            "parameters": {
                "type": "object",
                "properties": {
                    "phone": {"type": "string", "description": "Номер телефона."},
                    "body": {"type": "string", "description": "Текст сообщения."},
                },
                "required": ["body"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "open_url",
            "description": "Открывает веб-ссылку в браузере устройства.",
            "parameters": {
                "type": "object",
                "properties": {
                    "url": {"type": "string", "description": "Полный URL (https://...)."}
                },
                "required": ["url"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "toggle_flashlight",
            "description": "Включает или выключает фонарик на смартфоне.",
            "parameters": {
                "type": "object",
                "properties": {
                    "enabled": {
                        "type": "boolean",
                        "description": "true — включить, false — выключить.",
                    }
                },
                "required": ["enabled"],
            },
        },
    },
]


def normalize_platform(platform: str | None) -> str:
    p = (platform or "linux").strip().lower()
    if p in ALL_PLATFORMS:
        return p
    return "linux"


def get_tools_for_platform(platform: str | None) -> list[dict[str, Any]]:
    norm = normalize_platform(platform)
    return [
        schema
        for schema in TOOL_SCHEMAS
        if norm in TOOL_PLATFORMS.get(schema["function"]["name"], ALL_PLATFORMS)
    ]


def get_platform_prompt_hint(
    platform: str | None, auto_execute: bool = False
) -> str:
    norm = normalize_platform(platform)
    exec_mode_hint = (
        " Режим автовыполнения ВКЛЮЧЁН: приложение сразу выполнит вызванный инструмент без подтверждения — "
        "НЕ спрашивай разрешение в тексте и НЕ проси нажимать кнопку «Выполнить»."
        if auto_execute
        else " НИКОГДА не спрашивай разрешение в тексте («хочешь, я выполню...?», «подтверди...») — "
        "СРАЗУ вызывай нужный инструмент, подтверждение покажет само приложение."
    )

    if norm in DESKTOP_PLATFORMS:
        return (
            f"\nТекущее устройство пользователя: компьютер ({norm}). "
            "Для поиска файлов, сжатия/ресайза/поворота картинок и ZIP-архивов используй встроенные "
            "`manage_files`, `process_image`, `manage_archive`. Для системных и сетевых проверок "
            "(`ip neigh`, `df -h`, `free -h`) СРАЗУ вызывай `run_command`. "
            "Для статуса устройства и проверки хоста/порта — `get_device_status` и `check_network`. "
            "Не предлагай мобильные действия вроде фонарика или SMS."
            + exec_mode_hint
        )
    if norm in MOBILE_PLATFORMS:
        return (
            f"\nТекущее устройство пользователя: смартфон ({norm}). "
            "Ты можешь работать с файлами, фото и архивами через `manage_files`, `process_image`, `manage_archive`, "
            "а также выполнять действия на телефоне через `set_alarm`, `set_timer`, `create_calendar_event`, "
            "`open_maps`, `draft_email`, `draft_sms`, `open_url`, `toggle_flashlight`, `get_device_status`, "
            "`check_network`."
            + exec_mode_hint
        )
    if norm == "telegram":
        return (
            "\nТекущий интерфейс: Telegram-бот. Используй только серверные инструменты "
            "(память, веб-поиск, калькулятор, чтение чатов, создание файлов)."
        )
    return (
        "\nТекущий интерфейс: веб-браузер. Доступны серверные инструменты, а также `open_maps`, "
        "`open_url` и `draft_email`."
        + exec_mode_hint
    )


def get_tool_label(name: str) -> str:
    return TOOL_LABELS.get(name, f"Инструмент: {name}")


_ALLOWED_BINOPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
}

_ALLOWED_UNARYOPS = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
}

_ALLOWED_FUNCS = {
    "abs": abs,
    "round": round,
    "min": min,
    "max": max,
    "sqrt": math.sqrt,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "log": math.log,
    "log10": math.log10,
    "ceil": math.ceil,
    "floor": math.floor,
}

_ALLOWED_CONSTS = {
    "pi": math.pi,
    "e": math.e,
}


def _safe_eval_math(expression: str) -> float | int:
    expr = expression.strip().replace("^", "**").replace(",", ".")

    def _eval_node(node: ast.AST):
        if isinstance(node, ast.Expression):
            return _eval_node(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            return node.value
        if isinstance(node, ast.Name) and node.id in _ALLOWED_CONSTS:
            return _ALLOWED_CONSTS[node.id]
        if isinstance(node, ast.UnaryOp) and type(node.op) in _ALLOWED_UNARYOPS:
            return _ALLOWED_UNARYOPS[type(node.op)](_eval_node(node.operand))
        if isinstance(node, ast.BinOp) and type(node.op) in _ALLOWED_BINOPS:
            left = _eval_node(node.left)
            right = _eval_node(node.right)
            if isinstance(node.op, ast.Pow) and abs(right) > 1000:
                raise ValueError("Слишком большая степень.")
            return _ALLOWED_BINOPS[type(node.op)](left, right)
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
            func = _ALLOWED_FUNCS.get(node.func.id)
            if func is None:
                raise ValueError(f"Функция '{node.func.id}' не разрешена.")
            args = [_eval_node(arg) for arg in node.args]
            return func(*args)
        raise ValueError("Неподдерживаемая операция в выражении.")

    tree = ast.parse(expr, mode="eval")
    return _eval_node(tree)


def _search_web_sync(query: str, max_results: int = 5) -> list[dict[str, str]]:
    from ddgs import DDGS

    has_cyrillic = bool(re.search(r"[А-Яа-яЁё]", query))
    region = "ru-ru" if has_cyrillic else "wt-wt"
    count = max(1, min(int(max_results or 5), 8))

    raw_results = DDGS(timeout=10).text(query, region=region, max_results=count)
    items: list[dict[str, str]] = []
    for item in raw_results or []:
        items.append(
            {
                "title": str(item.get("title", "")).strip(),
                "url": str(item.get("href", "") or item.get("link", "")).strip(),
                "snippet": str(item.get("body", "") or item.get("snippet", "")).strip(),
            }
        )
    return items


def _validate_public_url(url: str) -> None:
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        raise ValueError("URL должен начинаться с http:// или https://")

    hostname = parsed.hostname.strip().lower()
    if hostname in {"localhost", "localhost.localdomain"} or hostname.endswith(".local"):
        raise ValueError("Доступ к локальным адресам запрещён.")

    try:
        infos = socket.getaddrinfo(hostname, parsed.port or (443 if parsed.scheme == "https" else 80))
    except socket.gaierror as exc:
        raise ValueError(f"Не удалось разрешить хост '{hostname}': {exc}")

    for info in infos:
        ip_str = info[4][0]
        ip_obj = ipaddress.ip_address(ip_str)
        if (
            ip_obj.is_private
            or ip_obj.is_loopback
            or ip_obj.is_link_local
            or ip_obj.is_reserved
            or ip_obj.is_multicast
            or ip_obj.is_unspecified
        ):
            raise ValueError(f"Доступ к внутреннему/приватному адресу ({ip_str}) запрещён.")


async def _fetch_url_text(url: str) -> dict[str, Any]:
    from bs4 import BeautifulSoup

    await asyncio.to_thread(_validate_public_url, url)

    headers = {
        "User-Agent": (
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
            "(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
        )
    }
    current_url = url
    async with httpx.AsyncClient(
        timeout=15.0, follow_redirects=False, headers=headers
    ) as client:
        for _ in range(5):
            resp = await client.get(current_url)
            if resp.status_code in {301, 302, 303, 307, 308} and resp.headers.get("location"):
                next_url = urljoin(current_url, resp.headers["location"])
                await asyncio.to_thread(_validate_public_url, next_url)
                current_url = next_url
                continue
            break
        resp.raise_for_status()
        content_type = (resp.headers.get("content-type") or "").lower()
        if "text/html" in content_type or "<html" in resp.text[:500].lower():
            soup = BeautifulSoup(resp.text, "html.parser")
            for tag in soup(["script", "style", "noscript", "svg", "nav", "footer"]):
                tag.decompose()
            title = (soup.title.string or "").strip() if soup.title else ""
            text = re.sub(r"\n{3,}", "\n\n", soup.get_text(separator="\n"))
            lines = [line.strip() for line in text.splitlines() if line.strip()]
            clean_text = "\n".join(lines)
        else:
            title = ""
            clean_text = resp.text.strip()

    truncated = len(clean_text) > 8000
    return {
        "url": str(resp.url),
        "title": title,
        "text": clean_text[:8000],
        "truncated": truncated,
    }


def _create_generated_file(
    filename: str, content: str, public_base_url: str
) -> tuple[dict[str, Any], dict[str, Any]]:
    raw_name = Path(filename or "document.txt").name
    safe_stem = re.sub(r"[^A-Za-zА-Яа-яЁё0-9._-]", "_", Path(raw_name).stem).strip("._")
    if not safe_stem:
        safe_stem = "document"

    ext = Path(raw_name).suffix.lower()
    if ext not in {".txt", ".md", ".csv", ".docx", ".json"}:
        ext = ".txt"

    display_name = f"{safe_stem}{ext}"
    stored_name = f"{uuid.uuid4().hex[:10]}_{display_name}"
    target_path = GENERATED_DIR / stored_name

    if ext == ".docx":
        from docx import Document

        doc = Document()
        for line in content.splitlines():
            doc.add_paragraph(line)
        doc.save(str(target_path))
    else:
        target_path.write_text(content, encoding="utf-8")

    file_url = f"{public_base_url.rstrip('/')}/api/v1/files/{stored_name}"

    result = {
        "status": "ok",
        "fileName": display_name,
        "sizeBytes": target_path.stat().st_size,
        "attachedToChat": True,
        "note": "Файл уже прикреплён карточкой к сообщению, ссылку в текст добавлять не нужно.",
    }
    event = {
        "type": "file",
        "fileName": display_name,
        "fileUrl": file_url,
    }
    return result, event


def _format_timer_seconds(total_seconds: int) -> str:
    hours, rem = divmod(total_seconds, 3600)
    minutes, seconds = divmod(rem, 60)
    parts: list[str] = []
    if hours:
        parts.append(f"{hours} ч")
    if minutes:
        parts.append(f"{minutes} мин")
    if seconds or not parts:
        parts.append(f"{seconds} сек")
    return " ".join(parts)


def _format_iso_preview(iso_str: str) -> str:
    try:
        dt = datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
        return dt.strftime("%d.%m.%Y %H:%M")
    except ValueError:
        return iso_str


def _build_client_action(
    name: str, arguments: dict[str, Any]
) -> tuple[dict[str, Any], str, dict[str, Any]]:
    action_id = f"act_{uuid.uuid4().hex[:10]}"

    if name == "manage_files":
        mode = str(arguments.get("mode", "list")).strip().lower()
        folder = str(arguments.get("folder", "downloads")).strip() or "downloads"
        query = str(arguments.get("query", "")).strip()
        limit = max(1, min(30, int(arguments.get("limit", 10))))
        mode_titles = {
            "list": "Список файлов",
            "find_large": "Самые большие файлы",
            "search": "Поиск файлов",
        }
        title = f"{mode_titles.get(mode, 'Файлы')}: {folder}"
        subtitle = f"Поиск «{query}»" if mode == "search" and query else f"Показать до {limit} шт."
        params = {
            "mode": mode,
            "folder": folder,
            "query": query,
            "limit": limit,
        }

    elif name == "process_image":
        source_path = str(arguments.get("source_path", "last_image")).strip() or "last_image"
        raw_max_width = arguments.get("max_width")
        max_width = int(raw_max_width) if raw_max_width is not None else None
        quality = max(10, min(95, int(arguments.get("quality", 80))))
        fmt = str(arguments.get("format", "jpg")).strip().lower()
        if fmt not in {"jpg", "jpeg", "png"}:
            fmt = "jpg"
        fmt = "jpg" if fmt == "jpeg" else fmt
        grayscale = bool(arguments.get("grayscale", False))
        rotate = int(arguments.get("rotate", 0))

        ops: list[str] = []
        if max_width:
            ops.append(f"ширина ≤ {max_width}px")
        if fmt == "jpg":
            ops.append(f"JPG {quality}%")
        else:
            ops.append("PNG")
        if grayscale:
            ops.append("ч/б")
        if rotate % 360 != 0:
            ops.append(f"поворот {rotate}°")

        title = "Обработка изображения"
        subtitle = " • ".join(ops)
        params = {
            "source_path": source_path,
            "max_width": max_width,
            "quality": quality,
            "format": fmt,
            "grayscale": grayscale,
            "rotate": rotate,
        }

    elif name == "manage_archive":
        mode = str(arguments.get("mode", "list")).strip().lower()
        source_path = str(arguments.get("source_path", "last_file")).strip() or "last_file"
        output_name = str(arguments.get("output_name", "")).strip()
        mode_titles = {
            "list": "Содержимое ZIP",
            "extract": "Распаковать ZIP",
            "create": "Создать ZIP-архив",
        }
        title = mode_titles.get(mode, "ZIP-архив")
        subtitle = source_path if source_path != "last_file" else "Последний файл в чате"
        params = {
            "mode": mode,
            "source_path": source_path,
            "output_name": output_name,
        }

    elif name == "run_command":
        command = str(arguments.get("command", "")).strip()
        if not command:
            raise ValueError("Пустая команда для терминала.")
        reason = str(arguments.get("reason", "")).strip()
        title = reason or "Выполнить команду в терминале"
        subtitle = command
        params = {"command": command, "reason": reason}

    elif name == "get_device_status":
        title = "Статус устройства"
        subtitle = "Батарея, память и локальный IP"
        params = {}

    elif name == "check_network":
        host = str(arguments.get("host", "")).strip()
        if not host:
            raise ValueError("Не указан хост или IP для проверки.")
        port = max(1, min(65535, int(arguments.get("port", 443))))
        title = f"Проверка сети: {host}"
        subtitle = f"DNS и TCP-порт {port}"
        params = {"host": host, "port": port}

    elif name == "set_alarm":
        hour = max(0, min(23, int(arguments.get("hour", 8))))
        minute = max(0, min(59, int(arguments.get("minute", 0))))
        label = str(arguments.get("label", "")).strip()
        time_str = f"{hour:02d}:{minute:02d}"
        title = f"Будильник на {time_str}"
        subtitle = label or "Поставить будильник на устройстве"
        params = {"hour": hour, "minute": minute, "label": label}

    elif name == "set_timer":
        seconds = max(1, int(arguments.get("seconds", 60)))
        label = str(arguments.get("label", "")).strip()
        pretty = _format_timer_seconds(seconds)
        title = f"Таймер на {pretty}"
        subtitle = label or "Запустить таймер на устройстве"
        params = {"seconds": seconds, "label": label}

    elif name == "create_calendar_event":
        ev_title = str(arguments.get("title", "Событие")).strip() or "Событие"
        start_iso = str(arguments.get("start_iso", "")).strip()
        end_iso = str(arguments.get("end_iso", "")).strip()
        description = str(arguments.get("description", "")).strip()
        location = str(arguments.get("location", "")).strip()
        title = f"Календарь: {ev_title}"
        sub_parts = [_format_iso_preview(start_iso)] if start_iso else []
        if location:
            sub_parts.append(location)
        subtitle = " • ".join(sub_parts) or "Создать событие в календаре"
        params = {
            "title": ev_title,
            "start_iso": start_iso,
            "end_iso": end_iso,
            "description": description,
            "location": location,
        }

    elif name == "open_maps":
        query = str(arguments.get("query", "")).strip()
        if not query:
            raise ValueError("Не указан адрес или место для карты.")
        title = "Открыть на карте"
        subtitle = query
        params = {"query": query}

    elif name == "draft_email":
        to = str(arguments.get("to", "")).strip()
        subject = str(arguments.get("subject", "")).strip()
        body = str(arguments.get("body", "")).strip()
        title = f"Письмо{f' → {to}' if to else ''}"
        subtitle = subject or (body[:70] + ("..." if len(body) > 70 else ""))
        params = {"to": to, "subject": subject, "body": body}

    elif name == "draft_sms":
        phone = str(arguments.get("phone", "")).strip()
        body = str(arguments.get("body", "")).strip()
        title = f"SMS{f' → {phone}' if phone else ''}"
        subtitle = body[:70] + ("..." if len(body) > 70 else "")
        params = {"phone": phone, "body": body}

    elif name == "open_url":
        url = str(arguments.get("url", "")).strip()
        if not url.startswith(("http://", "https://")):
            url = f"https://{url}"
        title = "Открыть ссылку"
        subtitle = url
        params = {"url": url}

    elif name == "toggle_flashlight":
        enabled = bool(arguments.get("enabled", True))
        title = "Включить фонарик" if enabled else "Выключить фонарик"
        subtitle = "Управление фонариком устройства"
        params = {"enabled": enabled}

    else:
        raise ValueError(f"Неизвестное клиентское действие: {name}")

    event = {
        "type": "client_action",
        "id": action_id,
        "action": name,
        "title": title,
        "subtitle": subtitle,
        "params": params,
        "requiresConfirmation": True,
    }
    result = {
        "status": "action_card_sent",
        "action": name,
        "title": title,
        "params": params,
        "note": (
            "Действие передано на устройство пользователя (запустится автоматически при включённом "
            "автовыполнении или по кнопке в карточке). Одним коротким предложением сообщи, что действие "
            "подготовлено/запускается. НЕ проси подтверждать текстом и НЕ проси отправлять вывод вручную."
        ),
    }
    return result, title, event


CLIENT_ACTION_TOOLS = {
    "manage_files",
    "process_image",
    "manage_archive",
    "run_command",
    "get_device_status",
    "check_network",
    "set_alarm",
    "set_timer",
    "create_calendar_event",
    "open_maps",
    "draft_email",
    "draft_sms",
    "open_url",
    "toggle_flashlight",
}


async def execute_tool(
    *,
    name: str,
    arguments: dict[str, Any],
    user_id: str,
    db: ChatDatabase,
    public_base_url: str,
) -> tuple[dict[str, Any], str, bool, list[dict[str, Any]]]:
    extra_events: list[dict[str, Any]] = []
    try:
        if name in CLIENT_ACTION_TOOLS:
            result, summary, action_event = _build_client_action(name, arguments)
            return result, summary, True, [action_event]

        if name == "save_memory":
            content = str(arguments.get("content", "")).strip()
            if not content:
                return {"error": "Пустой текст для запоминания."}, "Нечего сохранять", False, []
            category = str(arguments.get("category", "general"))
            mem_id = db.add_memory(user_id, content, category)
            return (
                {"status": "saved", "id": mem_id, "content": content},
                f"Запомнила: {content[:60]}",
                True,
                [],
            )

        if name == "list_memories":
            query = arguments.get("query")
            memories = db.get_memories(user_id, query=str(query) if query else None)
            return (
                {"memories": memories, "count": len(memories)},
                f"Найдено записей: {len(memories)}",
                True,
                [],
            )

        if name == "delete_memory":
            mem_id = int(arguments["memory_id"])
            deleted = db.delete_memory(user_id, mem_id)
            return (
                {"deleted": deleted, "id": mem_id},
                f"Удалена запись #{mem_id}" if deleted else f"Запись #{mem_id} не найдена",
                deleted,
                [],
            )

        if name == "search_chats":
            query = arguments.get("query")
            limit = int(arguments.get("limit", 8))
            chats = db.search_chats(
                user_id,
                query=str(query) if query is not None else None,
                limit=limit,
            )
            label_q = f"«{query}» — " if query and str(query).strip() else ""
            return (
                {"chats": chats, "count": len(chats)},
                f"{label_q}найдено чатов: {len(chats)}",
                True,
                [],
            )

        if name == "read_chat_messages":
            chat_id_arg = str(arguments.get("chat_id", "")).strip()
            limit = int(arguments.get("limit", 12))
            resolved_id, msgs = db.read_chat_messages(user_id, chat_id_arg, limit=limit)
            if not resolved_id:
                return (
                    {"error": f"Чат '{chat_id_arg}' не найден."},
                    f"Чат {chat_id_arg[:8]} не найден",
                    False,
                    [],
                )
            return (
                {
                    "chat_id": resolved_id,
                    "short_id": resolved_id[:8],
                    "messages": msgs,
                    "count": len(msgs),
                },
                f"Чат {resolved_id[:8]} — сообщений: {len(msgs)}",
                True,
                [],
            )

        if name == "get_current_time":
            now_local = datetime.now().astimezone()
            now_utc = datetime.now(timezone.utc)
            weekdays = [
                "понедельник", "вторник", "среда", "четверг",
                "пятница", "суббота", "воскресенье",
            ]
            result = {
                "local_datetime": now_local.strftime("%Y-%m-%d %H:%M:%S %Z"),
                "utc_datetime": now_utc.strftime("%Y-%m-%d %H:%M:%S UTC"),
                "weekday": weekdays[now_local.weekday()],
            }
            return result, now_local.strftime("%d.%m.%Y %H:%M"), True, []

        if name == "calculate":
            expr = str(arguments.get("expression", "")).strip()
            value = _safe_eval_math(expr)
            return (
                {"expression": expr, "result": value},
                f"{expr} = {value}",
                True,
                [],
            )

        if name == "web_search":
            query = str(arguments.get("query", "")).strip()
            max_results = int(arguments.get("max_results", 5))
            results = await asyncio.to_thread(_search_web_sync, query, max_results)
            return (
                {"query": query, "results": results},
                f"«{query}» — результатов: {len(results)}",
                True,
                [],
            )

        if name == "fetch_url":
            url = str(arguments.get("url", "")).strip()
            page = await _fetch_url_text(url)
            title = page.get("title") or url
            return page, f"Прочитала: {title[:60]}", True, []

        if name == "create_file":
            filename = str(arguments.get("filename", "document.txt"))
            content = str(arguments.get("content", ""))
            result, file_event = _create_generated_file(
                filename, content, public_base_url
            )
            extra_events.append(file_event)
            return result, f"Файл: {result['fileName']}", True, extra_events

        return {"error": f"Неизвестный инструмент: {name}"}, f"Неизвестный инструмент: {name}", False, []

    except ImportError as exc:
        msg = f"Не установлена зависимость: {exc.name}"
        return {"error": msg}, msg, False, []
    except Exception as exc:
        msg = str(exc) or exc.__class__.__name__
        return {"error": msg}, f"Ошибка: {msg[:80]}", False, []