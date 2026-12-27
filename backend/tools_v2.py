"""
Pixelka Core v2 — Tool schemas, FunctionGemma router schema, free server tools
(Open-Meteo weather, CBR currency rates, unified PG lists/expenses/reminders/memory,
SSRF-safe web fetch, DuckDuckGo search, signed generated files), and client actions.
"""

import ast
import asyncio
import ipaddress
import math
import operator
import os
import re
import socket
import time
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Optional
from urllib.parse import urljoin, urlparse

import httpx

try:
    from backend.auth import rate_limiter, sign_file_token
    from backend.quota import IMAGE_REQUEST_COST, should_enforce_quota
    from backend.rag import embed_one
    from backend.time_parser import parse_reminder_when
except ImportError:
    from auth import rate_limiter, sign_file_token
    from quota import IMAGE_REQUEST_COST, should_enforce_quota
    from rag import embed_one
    from time_parser import parse_reminder_when

GENERATED_DIR = Path(
    os.getenv("GENERATED_FILES_DIR", str(Path(__file__).parent / "data" / "generated"))
)
GENERATED_DIR.mkdir(parents=True, exist_ok=True)
GENERATED_TTL_SECONDS = int(os.getenv("GENERATED_FILES_TTL_SECONDS", str(7 * 86400)))
PROXY_URL = os.getenv("PROXY_URL", "").strip() or None
DEFAULT_TZ_OFFSET = int(os.getenv("DEFAULT_TZ_OFFSET_HOURS", "3"))

# -------------------- Exact 14-class schema for FunctionGemma 270M v3 --------------------
ROUTER_TOOLS_SCHEMA: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "set_alarm",
            "description": "Set an alarm clock on the user's Android phone at a specific hour (0-23) and minute (0-59).",
            "parameters": {
                "type": "object",
                "properties": {
                    "hour": {"type": "integer", "description": "Hour in 24h format (0-23)"},
                    "minute": {"type": "integer", "description": "Minute (0-59)"},
                    "label": {"type": "string", "description": "Optional short alarm label"},
                },
                "required": ["hour", "minute"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_timer",
            "description": "Start a countdown timer on the phone. Put duration directly into hours, minutes, and/or seconds without converting.",
            "parameters": {
                "type": "object",
                "properties": {
                    "hours": {"type": "integer", "description": "Number of hours (optional)"},
                    "minutes": {"type": "integer", "description": "Number of minutes (optional)"},
                    "seconds": {"type": "integer", "description": "Number of seconds (optional)"},
                    "label": {"type": "string", "description": "Optional short timer label"},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_reminder",
            "description": "Create a NEW personal one-time or recurring reminder (e.g. buy groceries, call someone, cancel a subscription, take vitamins).",
            "parameters": {
                "type": "object",
                "properties": {
                    "text": {"type": "string", "description": "What to remind about"},
                    "when": {"type": "string", "description": "When to remind (date/time expression in Russian)"},
                    "recurrence": {"type": "string", "description": "Optional recurrence rule (e.g. 'каждый день', 'каждое 23 число', 'по вторникам')"},
                },
                "required": ["text", "when"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_calendar_event",
            "description": "Add a scheduled meeting, appointment, or explicit calendar event to the system calendar.",
            "parameters": {
                "type": "object",
                "properties": {
                    "title": {"type": "string", "description": "Event title"},
                    "start_when": {"type": "string", "description": "Start date and time in Russian"},
                    "location": {"type": "string", "description": "Optional location or address"},
                },
                "required": ["title", "start_when"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_weather",
            "description": "Get current weather or forecast. Omit city if the user didn't specify one.",
            "parameters": {
                "type": "object",
                "properties": {
                    "city": {"type": "string", "description": "City name in nominative Russian case (optional)"},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "open_maps",
            "description": "Open a place, address, or navigation route on the map.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Address, place name, or destination"},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "generate_image",
            "description": "Generate a new image, picture, caricature, portrait, postcard, meme, logo, wallpaper, sketch, or artwork from a description.",
            "parameters": {
                "type": "object",
                "properties": {
                    "prompt": {"type": "string", "description": "What to draw or generate in Russian"},
                },
                "required": ["prompt"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_reminders",
            "description": "Route to cloud assistant to list, delete, cancel, reschedule, move, or edit existing reminders (NOT creating a brand new reminder).",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_lists_expenses",
            "description": "Route to cloud assistant for shopping/todo lists (manage_list) or personal expense/receipt tracking (manage_expenses).",
            "parameters": {
                "type": "object",
                "properties": {
                    "sub_intent": {
                        "type": "string",
                        "enum": ["list", "expense"],
                        "description": "'list' for shopping/todo lists, 'expense' for expenses/budget",
                    }
                },
                "required": ["sub_intent"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_search",
            "description": "Route to cloud assistant with web search, URL fetching, or CBR currency rates for live up-to-date information.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_memory",
            "description": "Route to cloud assistant to save/recall personal facts, search/read past chats (including by chat ID prefix), or search uploaded documents.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_device_files",
            "description": "Route to cloud assistant for creating documents (docx/csv/txt), finding/processing existing local files or images, or checking device/network status.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_multi",
            "description": "Route to cloud assistant with full tools when the user asks for TWO OR MORE distinct actions in one message.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "route_chat",
            "description": "Route to cloud chat without tools for conversation, advice, recipes, explanations, writing messages/ads/letters, translations, jokes, or math questions.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
]

TOOL_LABELS: dict[str, str] = {
    "get_weather": "Проверяю погоду",
    "get_currency_rate": "Проверяю курс валют ЦБ РФ",
    "manage_list": "Обновляю список",
    "manage_expenses": "Учёт расходов",
    "create_reminder": "Создаю напоминание",
    "list_reminders": "Смотрю напоминания",
    "delete_reminder": "Удаляю напоминание",
    "update_reminder": "Обновляю напоминание",
    "save_memory": "Сохраняю в память",
    "list_memories": "Проверяю память",
    "delete_memory": "Удаляю из памяти",
    "search_chats": "Ищу среди прошлых чатов",
    "read_chat_messages": "Читаю историю чата",
    "search_documents": "Ищу по загруженным документам",
    "get_current_time": "Проверяю дату и время",
    "calculate": "Вычисляю",
    "web_search": "Ищу в интернете",
    "fetch_url": "Читаю страницу",
    "create_file": "Создаю файл",
    "generate_image": "Рисую картинку",
    "manage_files": "Работаю с файлами",
    "process_image": "Обрабатываю фото",
    "set_alarm": "Ставлю будильник",
    "set_timer": "Запускаю таймер",
    "create_calendar_event": "Добавляю в календарь",
    "open_maps": "Открываю карту",
    "run_command": "Выполняю команду терминала",
    "get_device_status": "Проверяю устройство",
    "check_network": "Проверяю сеть",
}

ALL_PLATFORMS = {"android", "ios", "linux", "macos", "windows", "web", "telegram"}
DESKTOP_PLATFORMS = {"linux", "macos", "windows"}
MOBILE_PLATFORMS = {"android", "ios"}
NATIVE_IO_PLATFORMS = {"android", "ios", "linux", "macos", "windows"}
CLIENT_UI_PLATFORMS = {"android", "ios", "linux", "macos", "windows", "web"}

TOOL_PLATFORMS: dict[str, set[str]] = {
    "get_weather": ALL_PLATFORMS,
    "get_currency_rate": ALL_PLATFORMS,
    "manage_list": ALL_PLATFORMS,
    "manage_expenses": ALL_PLATFORMS,
    "create_reminder": ALL_PLATFORMS,
    "list_reminders": ALL_PLATFORMS,
    "delete_reminder": ALL_PLATFORMS,
    "update_reminder": ALL_PLATFORMS,
    "save_memory": ALL_PLATFORMS,
    "list_memories": ALL_PLATFORMS,
    "delete_memory": ALL_PLATFORMS,
    "search_chats": ALL_PLATFORMS,
    "read_chat_messages": ALL_PLATFORMS,
    "search_documents": ALL_PLATFORMS,
    "get_current_time": ALL_PLATFORMS,
    "calculate": ALL_PLATFORMS,
    "web_search": ALL_PLATFORMS,
    "fetch_url": ALL_PLATFORMS,
    "create_file": ALL_PLATFORMS,
    "generate_image": ALL_PLATFORMS,
    "open_maps": CLIENT_UI_PLATFORMS,
    "manage_files": NATIVE_IO_PLATFORMS,
    "process_image": NATIVE_IO_PLATFORMS,
    "get_device_status": NATIVE_IO_PLATFORMS,
    "check_network": NATIVE_IO_PLATFORMS,
    "run_command": DESKTOP_PLATFORMS,
    "set_alarm": MOBILE_PLATFORMS,
    "set_timer": MOBILE_PLATFORMS,
    "create_calendar_event": MOBILE_PLATFORMS,
}

# Client-side fire-and-forget actions
CLIENT_FIRE_TOOLS = {"set_alarm", "set_timer", "create_calendar_event", "open_maps"}
# Client-side diagnostic/IO tools that can return data via /api/v1/chat/tool_result
CLIENT_RESULT_TOOLS = {"manage_files", "process_image", "get_device_status", "check_network", "run_command"}
CLIENT_ACTION_TOOLS = CLIENT_FIRE_TOOLS | CLIENT_RESULT_TOOLS

CLOUD_TOOL_SCHEMAS: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "get_weather",
            "description": "Показывает текущую погоду и прогноз на сегодня/завтра для указанного города (или города пользователя из памяти).",
            "parameters": {
                "type": "object",
                "properties": {
                    "city": {"type": "string", "description": "Название города (в именительном падеже), например 'Москва' или 'Челябинск'."}
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_currency_rate",
            "description": "Возвращает актуальный официальный курс валют ЦБ РФ к рублю (USD, EUR, CNY, KZT, TRY, GBP и др.).",
            "parameters": {
                "type": "object",
                "properties": {
                    "currency": {
                        "type": "string",
                        "description": "Трёхбуквенный код валюты (USD, EUR, CNY, KZT, TRY, GBP). Оставь пустым для USD, EUR и CNY.",
                    }
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "manage_list",
            "description": "Управляет списками пользователя (покупки, дела, поездка и др.): добавляет, отмечает выполненным, удаляет, показывает или очищает.",
            "parameters": {
                "type": "object",
                "properties": {
                    "action": {
                        "type": "string",
                        "enum": ["add", "show", "check", "remove", "clear"],
                        "description": "Действие со списком.",
                    },
                    "list_name": {
                        "type": "string",
                        "description": "Название списка (по умолчанию 'покупки', можно 'дела', 'поездка' и т.п.).",
                    },
                    "items": {
                        "type": "array",
                        "items": {"type": "string"},
                        "description": "Элементы списка для add/check/remove.",
                    },
                },
                "required": ["action"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "manage_expenses",
            "description": "Ведёт личный учёт расходов пользователя: записывает трату, обновляет последнюю запись (описание, категорию, сумму), показывает сводку по категориям за период, список последних трат или удаляет последнюю запись.",
            "parameters": {
                "type": "object",
                "properties": {
                    "action": {
                        "type": "string",
                        "enum": ["add", "update_last", "summary", "list", "delete_last"],
                        "description": "Действие: add (записать расход), update_last (изменить описание/категорию/сумму последней траты), summary (итог за период), list (последние записи), delete_last.",
                    },
                    "amount": {"type": "number", "description": "Сумма расхода в рублях (для add или update_last)."},
                    "category": {"type": "string", "description": "Категория: продукты, транспорт, дом, кафе, здоровье, одежда, связь, разное."},
                    "note": {"type": "string", "description": "Короткий комментарий или описание траты (для add или update_last)."},
                    "period_days": {"type": "integer", "description": "За сколько дней показать статистику (по умолчанию 30; 7 для недели, 1 для сегодня)."},
                },
                "required": ["action"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_reminder",
            "description": "Создаёт напоминание (разовое или повторяющееся) и сохраняет его в единой базе (работает и на телефоне, и в Telegram).",
            "parameters": {
                "type": "object",
                "properties": {
                    "text": {"type": "string", "description": "О чём напомнить."},
                    "when": {"type": "string", "description": "Когда напомнить по-русски (например: 'завтра в 9:00', 'через 2 часа', '23 числа в 10:00')."},
                    "recurrence": {"type": "string", "description": "Правило повторения (если регулярное, например 'каждый день')."},
                },
                "required": ["text", "when"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "list_reminders",
            "description": "Показывает активные напоминания пользователя с их ID, текстом и временем.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "delete_reminder",
            "description": "Удаляет или отменяет напоминание пользователя (по ID, по ключевому слову из текста, последнее созданное или все сразу).",
            "parameters": {
                "type": "object",
                "properties": {
                    "reminder_id": {"type": "integer", "description": "ID напоминания (если известен из list_reminders)."},
                    "query": {"type": "string", "description": "Ключевое слово из текста напоминания для поиска (например: 'сервис', 'стоматолог')."},
                    "delete_last": {"type": "boolean", "description": "True — удалить последнее созданное напоминание."},
                    "delete_all": {"type": "boolean", "description": "True — удалить все напоминания пользователя."},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "update_reminder",
            "description": "Переносит время или меняет текст существующего напоминания (по ID, по ключевому слову или последнее созданное) без создания дубля.",
            "parameters": {
                "type": "object",
                "properties": {
                    "reminder_id": {"type": "integer", "description": "ID напоминания (необязательно)."},
                    "query": {"type": "string", "description": "Ключевое слово для поиска напоминания (если не последнее)."},
                    "new_when": {"type": "string", "description": "Новое время по-русски (например: 'завтра в 10:00', 'через 2 часа', 'сегодня в 18:30')."},
                    "new_text": {"type": "string", "description": "Новый текст напоминания (если нужно изменить текст)."},
                    "new_recurrence": {"type": "string", "description": "Новое правило повтора (или пустая строка для отмены повтора)."},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "save_memory",
            "description": "Сохраняет важный факт о пользователе в долгосрочную память (имя, город, интересы, предпочтения, даты, контакты, заметки).",
            "parameters": {
                "type": "object",
                "properties": {
                    "content": {"type": "string", "description": "Краткая формулировка факта."},
                    "category": {"type": "string", "description": "Категория: personal, preference, work, health, note, general."},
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
                    "query": {"type": "string", "description": "Ключевое слово для поиска (необязательно)."},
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
                    "memory_id": {"type": "integer", "description": "ID записи в памяти."},
                },
                "required": ["memory_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_chats",
            "description": "Ищет прошлые переписки пользователя по ключевым словам или возвращает список последних чатов.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Ключевые слова для поиска."},
                    "limit": {"type": "integer", "description": "Количество чатов (1–15)."},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_chat_messages",
            "description": "Читает последние сообщения из указанного прошлого чата по chat_id или префиксу.",
            "parameters": {
                "type": "object",
                "properties": {
                    "chat_id": {"type": "string", "description": "ID чата или его первые 8 символов."},
                    "limit": {"type": "integer", "description": "Сколько сообщений прочитать (1–25)."},
                },
                "required": ["chat_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_documents",
            "description": "Семантический и полнотекстовый поиск по ранее загруженным пользователем документам (PDF, DOCX, TXT, договорам, квитанциям, инструкциям).",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Поисковый вопрос или ключевая фраза."},
                    "filename": {"type": "string", "description": "Необязательное имя файла для сужения поиска."},
                    "limit": {"type": "integer", "description": "Сколько фрагментов вернуть (1–8, по умолчанию 5)."},
                },
                "required": ["query"],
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
            "description": "Точно вычисляет математическое выражение.",
            "parameters": {
                "type": "object",
                "properties": {
                    "expression": {"type": "string", "description": "Математическое выражение, например '(1250 * 0.85) + sqrt(144)'."},
                },
                "required": ["expression"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "web_search",
            "description": "Ищет актуальную информацию в интернете (новости, цены, расписания, справки, факты).",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "Поисковый запрос."},
                    "max_results": {"type": "integer", "description": "Количество результатов (1–8, по умолчанию 5)."},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "fetch_url",
            "description": "Открывает веб-страницу по URL и извлекает её основной текст.",
            "parameters": {
                "type": "object",
                "properties": {
                    "url": {"type": "string", "description": "Полный URL (http:// или https://)."},
                },
                "required": ["url"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "create_file",
            "description": "Создаёт готовый файл (txt, md, csv или docx) и прикрепляет его карточкой к сообщению.",
            "parameters": {
                "type": "object",
                "properties": {
                    "filename": {"type": "string", "description": "Имя файла с расширением, например 'zayavlenie.docx' или 'spisok.csv'."},
                    "content": {"type": "string", "description": "Полное содержимое файла."},
                },
                "required": ["filename", "content"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "manage_files",
            "description": "Работает с локальными папками на устройстве: list (последние файлы), find_large (самые большие), search (поиск по имени).",
            "parameters": {
                "type": "object",
                "properties": {
                    "mode": {"type": "string", "enum": ["list", "find_large", "search"]},
                    "folder": {"type": "string", "description": "downloads, documents, pictures, desktop или путь."},
                    "query": {"type": "string", "description": "Часть имени файла для search."},
                    "limit": {"type": "integer", "description": "Сколько файлов показать (1–30)."},
                },
                "required": ["mode"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "process_image",
            "description": "Обрабатывает изображение на устройстве: сжатие, ресайз, поворот, ч/б, конвертация JPG/PNG.",
            "parameters": {
                "type": "object",
                "properties": {
                    "source_path": {"type": "string", "description": "Путь к файлу или 'last_image'."},
                    "max_width": {"type": "integer"},
                    "quality": {"type": "integer"},
                    "format": {"type": "string", "enum": ["jpg", "png"]},
                    "grayscale": {"type": "boolean"},
                    "rotate": {"type": "integer"},
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_device_status",
            "description": "Показывает заряд батареи, свободную память и локальный IP устройства.",
            "parameters": {"type": "object", "properties": {}},
        },
    },
    {
        "type": "function",
        "function": {
            "name": "check_network",
            "description": "Проверяет доступность сайта или сервера с устройства пользователя (DNS + TCP + задержка).",
            "parameters": {
                "type": "object",
                "properties": {
                    "host": {"type": "string", "description": "Домен или IP."},
                    "port": {"type": "integer", "description": "TCP-порт (по умолчанию 443)."},
                },
                "required": ["host"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "run_command",
            "description": "Выполняет диагностическую shell-команду на компьютере пользователя (только desktop).",
            "parameters": {
                "type": "object",
                "properties": {
                    "command": {"type": "string"},
                    "reason": {"type": "string"},
                },
                "required": ["command"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_alarm",
            "description": "Ставит будильник на телефоне пользователя.",
            "parameters": {
                "type": "object",
                "properties": {
                    "hour": {"type": "integer", "description": "Час (0–23)."},
                    "minute": {"type": "integer", "description": "Минуты (0–59)."},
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
                    "seconds": {"type": "integer", "description": "Длительность в секундах."},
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
            "description": "Создаёт событие/встречу в системном календаре телефона.",
            "parameters": {
                "type": "object",
                "properties": {
                    "title": {"type": "string"},
                    "start_iso": {"type": "string", "description": "Начало в ISO 8601."},
                    "end_iso": {"type": "string"},
                    "description": {"type": "string"},
                    "location": {"type": "string"},
                },
                "required": ["title", "start_iso"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "generate_image",
            "description": "Генерирует изображение/картинку/открытку/арт по описанию пользователя.",
            "parameters": {
                "type": "object",
                "properties": {
                    "prompt": {"type": "string", "description": "Подробное описание того, что нужно нарисовать."},
                },
                "required": ["prompt"],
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
                    "query": {"type": "string", "description": "Адрес или название места."},
                },
                "required": ["query"],
            },
        },
    },
]

_SCHEMA_BY_NAME = {s["function"]["name"]: s for s in CLOUD_TOOL_SCHEMAS}

_ROUTE_TOOL_SETS: dict[str, list[str]] = {
    "route_lists_expenses": ["manage_list", "manage_expenses", "calculate"],
    "route_reminders": ["list_reminders", "delete_reminder", "update_reminder", "create_reminder"],
    "route_search": ["web_search", "fetch_url", "get_currency_rate", "get_weather", "get_current_time", "calculate", "search_documents"],
    "route_memory": ["save_memory", "list_memories", "delete_memory", "search_chats", "read_chat_messages", "search_documents", "list_reminders", "delete_reminder", "update_reminder"],
    "route_device_files": ["create_file", "search_documents", "manage_files", "process_image", "get_device_status", "check_network", "run_command"],
    "route_chat": [],
    "cloud_chat": [],
}


def normalize_platform(platform: Optional[str]) -> str:
    p = (platform or "android").strip().lower()
    return p if p in ALL_PLATFORMS else "android"


FALLBACK_UNAVAILABLE_TOOLS: frozenset[str] = frozenset(
    {
        "manage_list",
        "manage_expenses",
        "create_reminder",
        "list_reminders",
        "delete_reminder",
        "update_reminder",
        "save_memory",
        "list_memories",
        "delete_memory",
        "search_chats",
        "search_documents",
        "read_chat_messages",
    }
)


def get_tool_label(name: str) -> str:
    return TOOL_LABELS.get(name, f"Инструмент: {name}")


def get_tools_for_route(
    route: str,
    platform: Optional[str] = "android",
    sub_intent: Optional[str] = None,
    fallback_mode: bool = False,
) -> list[dict[str, Any]]:
    norm = normalize_platform(platform)
    if route in ("route_chat", "cloud_chat"):
        return []
    if route == "route_lists_expenses":
        if sub_intent == "list":
            names = ["manage_list"]
        elif sub_intent == "expense":
            names = ["manage_expenses", "calculate"]
        else:
            names = _ROUTE_TOOL_SETS["route_lists_expenses"]
    elif route in _ROUTE_TOOL_SETS:
        names = _ROUTE_TOOL_SETS[route]
    else:
        # route_multi or fallback escalation -> all platform tools
        names = list(_SCHEMA_BY_NAME.keys())

    return [
        _SCHEMA_BY_NAME[n]
        for n in names
        if n in _SCHEMA_BY_NAME
        and norm in TOOL_PLATFORMS.get(n, ALL_PLATFORMS)
        and (not fallback_mode or n not in FALLBACK_UNAVAILABLE_TOOLS)
    ]


def get_platform_prompt_hint(platform: Optional[str], auto_execute: bool = False) -> str:
    norm = normalize_platform(platform)
    exec_hint = (
        " Режим автовыполнения включён — вызывай нужный инструмент сразу, не спрашивая разрешения в тексте."
        if auto_execute
        else " Вызывай нужный инструмент сразу, без вопросов в тексте («хочешь, я сделаю...»)."
    )
    if norm in MOBILE_PLATFORMS:
        return f"\nУстройство пользователя: смартфон ({norm}).{exec_hint}"
    if norm in DESKTOP_PLATFORMS:
        return f"\nУстройство пользователя: компьютер ({norm}). Для диагностики доступны `get_device_status`, `check_network`, `run_command`.{exec_hint}"
    if norm == "telegram":
        return "\nИнтерфейс: Telegram-бот. Используй только серверные инструменты."
    return f"\nИнтерфейс: веб ({norm}).{exec_hint}"


# -------------------- Free Weather (Open-Meteo) --------------------

_WMO_RU: dict[int, str] = {
    0: "ясно",
    1: "преимущественно ясно",
    2: "переменная облачность",
    3: "пасмурно",
    45: "туман",
    48: "изморозь",
    51: "слабая морось",
    53: "морось",
    55: "сильная морось",
    61: "небольшой дождь",
    63: "дождь",
    65: "сильный дождь",
    66: "ледяной дождь",
    67: "сильный ледяной дождь",
    71: "небольшой снег",
    73: "снег",
    75: "сильный снег",
    77: "снежная крупа",
    80: "кратковременный дождь",
    81: "ливень",
    82: "сильный ливень",
    85: "снегопад",
    86: "сильный снегопад",
    95: "гроза",
    96: "гроза с градом",
    99: "сильная гроза с градом",
}


_RU_CITY_ALIASES: dict[str, str] = {
    "спб": "Санкт-Петербург",
    "питер": "Санкт-Петербург",
    "питере": "Санкт-Петербург",
    "петербурге": "Санкт-Петербург",
    "санкт-петербурге": "Санкт-Петербург",
    "мск": "Москва",
    "москве": "Москва",
    "екб": "Екатеринбург",
    "екатеринбурге": "Екатеринбург",
    "нск": "Новосибирск",
    "новосиб": "Новосибирск",
    "новосибирске": "Новосибирск",
    "казани": "Казань",
    "нн": "Нижний Новгород",
    "нижнем новгороде": "Нижний Новгород",
    "крд": "Краснодар",
    "краснодаре": "Краснодар",
    "рнд": "Ростов-на-Дону",
    "ростове": "Ростов-на-Дону",
    "челяба": "Челябинск",
    "челябинске": "Челябинск",
    "самаре": "Самара",
    "уфе": "Уфа",
    "перми": "Пермь",
    "воронеже": "Воронеж",
    "красноярске": "Красноярск",
    "омске": "Омск",
    "тюмени": "Тюмень",
    "иркутске": "Иркутск",
    "калининграде": "Калининград",
    "симферополе": "Симферополь",
    "севастополе": "Севастополь",
    "владивостоке": "Владивосток",
    "хабаровске": "Хабаровск",
    "мурманске": "Мурманск",
    "архангельске": "Архангельск",
    "смоленске": "Смоленск",
    "волгограде": "Волгоград",
    "саратове": "Саратов",
    "минске": "Минск",
    "алматы": "Алматы",
    "астане": "Астана",
}


def _normalize_city_name(raw_city: str) -> str:
    clean = raw_city.strip(" .,!?\"'«»")
    low = clean.lower()
    if low in _RU_CITY_ALIASES:
        return _RU_CITY_ALIASES[low]
    return clean


def _guess_city_from_memories(db: Any, account_id: str) -> Optional[str]:
    try:
        mems = db.get_memories(account_id, limit=30)
    except Exception:
        return None
    for m in mems:
        txt = str(m.get("content", ""))
        match = re.search(
            r"(?:город|живу\s+в|жив[её]т\s+в|из\s+города|из\s+г\.)\s*[:\-—]?\s*([А-ЯЁа-яё][а-яё\-]+(?:\s+[А-ЯЁ][а-яё\-]+)?)",
            txt,
            re.IGNORECASE,
        )
        if match:
            return _normalize_city_name(match.group(1))
    return None


async def fetch_weather_open_meteo(city: Optional[str], db: Any = None, account_id: Optional[str] = None) -> dict[str, Any]:
    target_city = _normalize_city_name(city) if (city and city.strip()) else ""
    if not target_city and db and account_id:
        target_city = _guess_city_from_memories(db, account_id) or ""

    if not target_city:
        return {
            "ok": False,
            "escalate": False,
            "need_city": True,
            "error": "Не указан город. Спроси, для какого города посмотреть погоду.",
        }

    # Open-Meteo works directly from RF; fallback to proxy if direct fails
    async def _query(proxy: Optional[str]) -> dict[str, Any]:
        async with httpx.AsyncClient(timeout=10.0, proxy=proxy) as client:
            geo = await client.get(
                "https://geocoding-api.open-meteo.com/v1/search",
                params={"name": target_city, "count": 1, "language": "ru", "format": "json"},
            )
            geo.raise_for_status()
            results = geo.json().get("results") or []
            if not results:
                return {"ok": False, "escalate": True, "error": f"Город «{target_city}» не найден."}
            loc = results[0]
            lat, lon = loc["latitude"], loc["longitude"]
            resolved_name = loc.get("name", target_city)
            country = loc.get("country", "")
            fc = await client.get(
                "https://api.open-meteo.com/v1/forecast",
                params={
                    "latitude": lat,
                    "longitude": lon,
                    "current": "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code",
                    "daily": "temperature_2m_max,temperature_2m_min,weather_code",
                    "timezone": "auto",
                    "forecast_days": 2,
                },
            )
            fc.raise_for_status()
            data = fc.json()
            cur = data.get("current") or {}
            daily = data.get("daily") or {}
            code = int(cur.get("weather_code", 0))
            tomorrow_max = (daily.get("temperature_2m_max") or [None, None])[1]
            tomorrow_min = (daily.get("temperature_2m_min") or [None, None])[1]
            tomorrow_code = (daily.get("weather_code") or [0, 0])[1]
            return {
                "ok": True,
                "city": resolved_name,
                "country": country,
                "temp_c": cur.get("temperature_2m"),
                "feels_like_c": cur.get("apparent_temperature"),
                "humidity": cur.get("relative_humidity_2m"),
                "wind_kmh": cur.get("wind_speed_10m"),
                "condition": _WMO_RU.get(code, "переменная погода"),
                "tomorrow_min_c": tomorrow_min,
                "tomorrow_max_c": tomorrow_max,
                "tomorrow_condition": _WMO_RU.get(int(tomorrow_code or 0), ""),
            }

    try:
        return await _query(None)
    except Exception:
        if PROXY_URL:
            try:
                return await _query(PROXY_URL)
            except Exception:
                return {"ok": False, "escalate": True, "error": "Сервис погоды временно недоступен."}
        return {"ok": False, "escalate": True, "error": "Не удалось получить погоду."}


def format_weather_reply(w: dict[str, Any]) -> str:
    if not w.get("ok"):
        if w.get("need_city"):
            return "Подскажи, пожалуйста, в каком ты городе — и я сразу посмотрю погоду!"
        return w.get("error", "Не удалось узнать погоду.")
    temp = w["temp_c"]
    feels = w["feels_like_c"]
    cond = w["condition"]
    wind = round((w.get("wind_kmh") or 0) / 3.6, 1)
    hum = w.get("humidity")
    lines = [
        f"Погода в городе {w['city']}: {temp:+.0f}°C (ощущается как {feels:+.0f}°C), {cond}.",
        f"Ветер {wind} м/с, влажность {hum}%.",
    ]
    if w.get("tomorrow_min_c") is not None and w.get("tomorrow_max_c") is not None:
        t_cond = f", {w['tomorrow_condition']}" if w.get("tomorrow_condition") else ""
        lines.append(f"Завтра: от {w['tomorrow_min_c']:+.0f}°C до {w['tomorrow_max_c']:+.0f}°C{t_cond}.")
    return "\n".join(lines)


# -------------------- Free CBR Currency Rates (1h cache) --------------------

_CBR_CACHE: dict[str, Any] = {"ts": 0.0, "data": None}


async def fetch_cbr_rates(currency: Optional[str] = None) -> dict[str, Any]:
    now = time.monotonic()
    if _CBR_CACHE["data"] is None or now - _CBR_CACHE["ts"] > 3600:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.get("https://www.cbr-xml-daily.ru/daily_json.js")
            resp.raise_for_status()
            _CBR_CACHE["data"] = resp.json()
            _CBR_CACHE["ts"] = now

    raw = _CBR_CACHE["data"]
    valute = raw.get("Valute") or {}
    date_str = str(raw.get("Date", ""))[:10]

    aliases = {
        "доллар": "USD", "бакс": "USD", "$": "USD", "usd": "USD",
        "евро": "EUR", "€": "EUR", "eur": "EUR",
        "юань": "CNY", "юаня": "CNY", "cny": "CNY",
        "тенге": "KZT", "kzt": "KZT",
        "лира": "TRY", "лиры": "TRY", "try": "TRY",
        "фунт": "GBP", "gbp": "GBP",
        "белрубль": "BYN", "byn": "BYN",
    }

    def _fmt(code: str) -> Optional[dict[str, Any]]:
        v = valute.get(code)
        if not v:
            return None
        nominal = int(v.get("Nominal", 1) or 1)
        val = float(v["Value"])
        prev = float(v["Previous"])
        return {
            "code": code,
            "name": v.get("Name", code),
            "nominal": nominal,
            "rub": round(val, 2),
            "per_one_rub": round(val / nominal, 4),
            "diff": round(val - prev, 2),
        }

    if currency and currency.strip():
        key = aliases.get(currency.strip().lower(), currency.strip().upper())
        item = _fmt(key)
        if not item:
            return {"ok": False, "error": f"Валюта '{currency}' не найдена в списке ЦБ РФ."}
        return {"ok": True, "source": "ЦБ РФ", "date": date_str, "rates": [item]}

    top = [x for x in (_fmt("USD"), _fmt("EUR"), _fmt("CNY")) if x]
    return {"ok": True, "source": "ЦБ РФ", "date": date_str, "rates": top}


# -------------------- Safe Math, Web Search, SSRF-Safe Fetch, Signed Files --------------------

_ALLOWED_BINOPS = {
    ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
    ast.Div: operator.truediv, ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod, ast.Pow: operator.pow,
}
_ALLOWED_UNARYOPS = {ast.UAdd: operator.pos, ast.USub: operator.neg}
_ALLOWED_FUNCS = {
    "abs": abs, "round": round, "min": min, "max": max,
    "sqrt": math.sqrt, "sin": math.sin, "cos": math.cos, "tan": math.tan,
    "log": math.log, "log10": math.log10, "ceil": math.ceil, "floor": math.floor,
}
_ALLOWED_CONSTS = {"pi": math.pi, "e": math.e}


def _safe_eval_math(expression: str) -> float | int:
    expr = expression.strip().replace("^", "**").replace(",", ".")

    def _eval(node: ast.AST):
        if isinstance(node, ast.Expression):
            return _eval(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            return node.value
        if isinstance(node, ast.Name) and node.id in _ALLOWED_CONSTS:
            return _ALLOWED_CONSTS[node.id]
        if isinstance(node, ast.UnaryOp) and type(node.op) in _ALLOWED_UNARYOPS:
            return _ALLOWED_UNARYOPS[type(node.op)](_eval(node.operand))
        if isinstance(node, ast.BinOp) and type(node.op) in _ALLOWED_BINOPS:
            left, right = _eval(node.left), _eval(node.right)
            if isinstance(node.op, ast.Pow) and abs(right) > 1000:
                raise ValueError("Слишком большая степень.")
            return _ALLOWED_BINOPS[type(node.op)](left, right)
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
            fn = _ALLOWED_FUNCS.get(node.func.id)
            if fn is None:
                raise ValueError(f"Функция '{node.func.id}' не разрешена.")
            return fn(*[_eval(a) for a in node.args])
        raise ValueError("Неподдерживаемая операция.")

    return _eval(ast.parse(expr, mode="eval"))


def _search_web_sync(query: str, max_results: int = 5) -> list[dict[str, str]]:
    from ddgs import DDGS

    has_cyr = bool(re.search(r"[А-Яа-яЁё]", query))
    region = "ru-ru" if has_cyr else "wt-wt"
    count = max(1, min(int(max_results or 5), 8))

    last_exc: Optional[Exception] = None
    for proxy_opt in ([PROXY_URL, None] if PROXY_URL else [None]):
        try:
            ddgs = DDGS(proxy=proxy_opt, timeout=12) if proxy_opt else DDGS(timeout=12)
            raw_results = ddgs.text(query, region=region, max_results=count)
            return [
                {
                    "title": str(item.get("title", "")).strip(),
                    "url": str(item.get("href", "") or item.get("link", "")).strip(),
                    "snippet": str(item.get("body", "") or item.get("snippet", "")).strip(),
                }
                for item in (raw_results or [])
            ]
        except Exception as exc:
            last_exc = exc
    if last_exc:
        raise last_exc
    return []


def _validate_public_url(url: str) -> None:
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        raise ValueError("URL должен начинаться с http:// или https://")
    hostname = parsed.hostname.strip().lower().rstrip(".")
    if (
        hostname in {"localhost", "localhost.localdomain", "metadata.google.internal", "metadata"}
        or hostname.endswith((".local", ".internal", ".localhost"))
    ):
        raise ValueError("Доступ к локальным адресам запрещён.")
    infos = socket.getaddrinfo(hostname, parsed.port or (443 if parsed.scheme == "https" else 80))
    for info in infos:
        ip_obj = ipaddress.ip_address(info[4][0])
        # Unwrap IPv4-mapped IPv6 addresses (e.g. ::ffff:127.0.0.1) so they cannot bypass checks
        if isinstance(ip_obj, ipaddress.IPv6Address) and ip_obj.ipv4_mapped is not None:
            ip_obj = ip_obj.ipv4_mapped
        if (
            not ip_obj.is_global
            or ip_obj.is_private or ip_obj.is_loopback or ip_obj.is_link_local
            or ip_obj.is_reserved or ip_obj.is_multicast or ip_obj.is_unspecified
        ):
            raise ValueError("Доступ к внутреннему адресу запрещён.")


MAX_FETCH_URL_BYTES = 2 * 1024 * 1024  # 2 MB cap to prevent memory exhaustion


async def _fetch_url_text(url: str) -> dict[str, Any]:
    from bs4 import BeautifulSoup

    await asyncio.to_thread(_validate_public_url, url)
    headers = {"User-Agent": "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/130.0.0.0 Mobile Safari/537.36"}
    current_url = url
    body_chunks: list[bytes] = []
    final_url = url
    ct = ""
    async with httpx.AsyncClient(timeout=15.0, follow_redirects=False, headers=headers) as client:
        for _ in range(5):
            async with client.stream("GET", current_url) as resp:
                if resp.status_code in {301, 302, 303, 307, 308} and resp.headers.get("location"):
                    next_url = urljoin(current_url, resp.headers["location"])
                    await asyncio.to_thread(_validate_public_url, next_url)
                    current_url = next_url
                    continue
                resp.raise_for_status()
                final_url = str(resp.url)
                ct = (resp.headers.get("content-type") or "").lower()
                total = 0
                async for chunk in resp.aiter_bytes(chunk_size=16384):
                    total += len(chunk)
                    body_chunks.append(chunk)
                    if total >= MAX_FETCH_URL_BYTES:
                        break
                break

    raw_text = b"".join(body_chunks).decode("utf-8", errors="replace")
    if "text/html" in ct or "<html" in raw_text[:500].lower():
        soup = BeautifulSoup(raw_text, "html.parser")
        for tag in soup(["script", "style", "noscript", "svg", "nav", "footer"]):
            tag.decompose()
        title = (soup.title.string or "").strip() if soup.title else ""
        lines = [ln.strip() for ln in soup.get_text(separator="\n").splitlines() if ln.strip()]
        clean_text = "\n".join(lines)
    else:
        title = ""
        clean_text = raw_text.strip()

    return {"url": final_url, "title": title, "text": clean_text[:8000], "truncated": len(clean_text) > 8000}


def cleanup_old_generated_files() -> int:
    removed = 0
    now = time.time()
    cutoff_files = now - GENERATED_TTL_SECONDS
    cutoff_images = now - (30 * 86400)
    for p in GENERATED_DIR.glob("*"):
        if p.is_file():
            try:
                cutoff = cutoff_images if p.name.startswith("img_") else cutoff_files
                if p.stat().st_mtime < cutoff:
                    p.unlink()
                    removed += 1
            except OSError:
                pass
    return removed


WATERMARK_CROP_PX = 64


def _crop_bottom_watermark(raw_bytes: bytes, mime: str, target_height: int) -> bytes:
    """Crops the bottom strip where free image providers place their corner watermark."""
    import io
    try:
        from PIL import Image
    except ImportError:
        return raw_bytes

    try:
        with Image.open(io.BytesIO(raw_bytes)) as img:
            img_w, img_h = img.size
            if img_h >= target_height + WATERMARK_CROP_PX:
                crop_px = WATERMARK_CROP_PX
            else:
                crop_px = max(48, int(round(img_h * 0.06)))
            if img_h <= crop_px + 64:
                return raw_bytes
            cropped = img.crop((0, 0, img_w, img_h - crop_px))
            out = io.BytesIO()
            if "png" in mime:
                cropped.save(out, format="PNG")
            else:
                if cropped.mode not in ("RGB", "L"):
                    cropped = cropped.convert("RGB")
                cropped.save(out, format="JPEG", quality=94, optimize=True)
            return out.getvalue()
    except Exception:
        return raw_bytes


async def generate_and_store_image(
    *,
    prompt: str,
    gateway_base_url: str,
    gateway_headers: dict[str, str],
    public_base_url: str,
    account_id: str,
    width: int = 1024,
    height: int = 1024,
    db: Any = None,
    platform: Optional[str] = None,
) -> dict[str, Any]:
    import base64
    from fastapi import HTTPException

    extra_image_cost = max(0, IMAGE_REQUEST_COST - 1)
    charge_extra_quota = (
        db is not None
        and extra_image_cost > 0
        and should_enforce_quota(platform)
        and hasattr(db, "get_daily_quota")
        and hasattr(db, "consume_daily_quota")
    )
    if charge_extra_quota:
        q = db.get_daily_quota(account_id)
        if int(q.get("remaining", 0)) < extra_image_cost:
            return {
                "ok": False,
                "error": (
                    f"Для генерации изображения нужно {IMAGE_REQUEST_COST} запроса, "
                    "а дневного лимита недостаточно. Пополните лимит в Профиле за просмотр рекламы."
                ),
            }

    try:
        rate_limiter.check(f"img_m:{account_id}", limit=4, window_sec=60)
        rate_limiter.check(f"img_d:{account_id}", limit=20, window_sec=86400)
    except HTTPException:
        return {
            "ok": False,
            "error": "Слишком частая генерация картинок (лимит: 4 в минуту / 20 в день). Попробуй чуть позже!",
        }

    cleanup_old_generated_files()
    request_height = int(height) + WATERMARK_CROP_PX
    async with httpx.AsyncClient(timeout=75.0) as client:
        resp = await client.post(
            f"{gateway_base_url.rstrip('/')}/v1/images/generations",
            headers=gateway_headers,
            json={
                "prompt": prompt.strip(),
                "width": width,
                "height": request_height,
                "enhance_prompt": True,
            },
        )
        if resp.status_code != 200:
            detail = resp.text[:220]
            try:
                detail = resp.json().get("detail", detail)
            except Exception:
                pass
            return {"ok": False, "error": f"Ошибка генерации изображения: {detail}"}
        data = resp.json()

    items = data.get("data") or []
    if not items or not items[0].get("b64_json"):
        return {"ok": False, "error": "Сервер вернул пустое изображение."}

    raw_bytes = base64.b64decode(items[0]["b64_json"])
    mime = str(items[0].get("mime_type") or "image/jpeg").lower()
    raw_bytes = _crop_bottom_watermark(raw_bytes, mime, int(height))
    ext = ".png" if "png" in mime else ".jpg"
    stored_name = f"img_{uuid.uuid4().hex[:12]}{ext}"
    target_path = GENERATED_DIR / stored_name
    target_path.write_bytes(raw_bytes)

    if charge_extra_quota:
        db.consume_daily_quota(account_id, cost=extra_image_cost)

    token = sign_file_token(stored_name, account_id, ttl_seconds=30 * 86400)
    image_url = f"{public_base_url.rstrip('/')}/api/v1/files/{stored_name}?token={token}"
    model_used = str(data.get("model") or "flux")
    short_model = model_used.split("/")[-1]
    return {
        "ok": True,
        "image_url": image_url,
        "stored_name": stored_name,
        "size_bytes": len(raw_bytes),
        "model": model_used,
        "short_model": short_model,
        "revised_prompt": str(data.get("revised_prompt") or prompt),
    }


def _create_generated_file(
    filename: str, content: str, public_base_url: str, account_id: str
) -> tuple[dict[str, Any], dict[str, Any]]:
    cleanup_old_generated_files()
    raw_name = Path(filename or "document.txt").name
    safe_stem = re.sub(r"[^A-Za-zА-Яа-яЁё0-9._-]", "_", Path(raw_name).stem).strip("._") or "document"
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

    token = sign_file_token(stored_name, account_id)
    file_url = f"{public_base_url.rstrip('/')}/api/v1/files/{stored_name}?token={token}"
    result = {
        "status": "ok",
        "fileName": display_name,
        "sizeBytes": target_path.stat().st_size,
        "attachedToChat": True,
        "note": "Файл уже прикреплён карточкой к сообщению, ссылку в текст добавлять не нужно.",
    }
    event = {"type": "file", "fileName": display_name, "fileUrl": file_url}
    return result, event


def format_timer_seconds(total_seconds: int) -> str:
    hours, rem = divmod(max(1, total_seconds), 3600)
    minutes, seconds = divmod(rem, 60)
    parts: list[str] = []
    if hours:
        parts.append(f"{hours} ч")
    if minutes:
        parts.append(f"{minutes} мин")
    if seconds or not parts:
        parts.append(f"{seconds} сек")
    return " ".join(parts)


def build_client_action(
    name: str,
    arguments: dict[str, Any],
    *,
    run_id: Optional[str] = None,
    call_id: Optional[str] = None,
) -> tuple[dict[str, Any], str, dict[str, Any]]:
    action_id = f"act_{uuid.uuid4().hex[:10]}"
    awaits_result = name in CLIENT_RESULT_TOOLS

    if name == "set_alarm":
        hour = max(0, min(23, int(arguments.get("hour", 8))))
        minute = max(0, min(59, int(arguments.get("minute", 0))))
        label = str(arguments.get("label", "")).strip()
        title = f"Будильник на {hour:02d}:{minute:02d}"
        subtitle = label or "Поставить будильник на телефоне"
        params = {"hour": hour, "minute": minute, "label": label}

    elif name == "set_timer":
        seconds = max(1, int(arguments.get("seconds", 60)))
        label = str(arguments.get("label", "")).strip()
        title = f"Таймер на {format_timer_seconds(seconds)}"
        subtitle = label or "Запустить таймер на телефоне"
        params = {"seconds": seconds, "label": label}

    elif name == "create_calendar_event":
        ev_title = str(arguments.get("title", "Событие")).strip() or "Событие"
        start_iso = str(arguments.get("start_iso") or arguments.get("start_when") or "").strip()
        end_iso = str(arguments.get("end_iso", "")).strip()
        location = str(arguments.get("location", "")).strip()
        description = str(arguments.get("description", "")).strip()
        title = f"Календарь: {ev_title}"
        sub_parts = [p for p in (start_iso, location) if p]
        subtitle = " • ".join(sub_parts) or "Создать событие в календаре"
        params = {
            "title": ev_title,
            "start_iso": start_iso,
            "start_when": str(arguments.get("start_when") or start_iso),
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

    elif name == "create_reminder":
        text = str(arguments.get("text", "")).strip()
        when_iso = str(arguments.get("when_iso", "")).strip()
        recurrence = str(arguments.get("recurrence", "")).strip()
        title = f"Напоминание: {text[:45]}"
        subtitle = f"{arguments.get('when', '')}" + (f" ({recurrence})" if recurrence else "")
        params = {
            "id": arguments.get("id"),
            "text": text,
            "when": str(arguments.get("when", "")),
            "when_iso": when_iso,
            "recurrence": recurrence,
        }

    elif name == "manage_files":
        mode = str(arguments.get("mode", "list")).strip().lower()
        folder = str(arguments.get("folder", "downloads")).strip() or "downloads"
        query = str(arguments.get("query", "")).strip()
        limit = max(1, min(30, int(arguments.get("limit", 10))))
        title = f"Файлы ({mode}): {folder}"
        subtitle = f"Поиск «{query}»" if mode == "search" and query else f"До {limit} шт."
        params = {"mode": mode, "folder": folder, "query": query, "limit": limit}

    elif name == "process_image":
        source_path = str(arguments.get("source_path", "last_image")).strip() or "last_image"
        raw_mw = arguments.get("max_width")
        max_width = int(raw_mw) if raw_mw is not None else None
        quality = max(10, min(95, int(arguments.get("quality", 80))))
        fmt = str(arguments.get("format", "jpg")).strip().lower()
        fmt = "png" if fmt == "png" else "jpg"
        grayscale = bool(arguments.get("grayscale", False))
        rotate = int(arguments.get("rotate", 0))
        title = "Обработка изображения"
        subtitle = f"{fmt.upper()} {quality}%"
        params = {
            "source_path": source_path, "max_width": max_width,
            "quality": quality, "format": fmt, "grayscale": grayscale, "rotate": rotate,
        }

    elif name == "get_device_status":
        title = "Статус устройства"
        subtitle = "Батарея, память и локальный IP"
        params = {}

    elif name == "check_network":
        host = str(arguments.get("host", "")).strip()
        if not host:
            raise ValueError("Не указан хост для проверки.")
        port = max(1, min(65535, int(arguments.get("port", 443))))
        title = f"Проверка сети: {host}"
        subtitle = f"DNS и TCP-порт {port}"
        params = {"host": host, "port": port}

    elif name == "run_command":
        command = str(arguments.get("command", "")).strip()
        if not command:
            raise ValueError("Пустая команда для терминала.")
        reason = str(arguments.get("reason", "")).strip()
        title = reason or "Команда терминала"
        subtitle = command
        params = {"command": command, "reason": reason}

    else:
        raise ValueError(f"Неизвестное клиентское действие: {name}")

    event: dict[str, Any] = {
        "type": "client_action",
        "id": action_id,
        "action": name,
        "title": title,
        "subtitle": subtitle,
        "params": params,
        "requiresConfirmation": name in {"run_command", "process_image"},
        "awaitsResult": awaits_result,
    }
    if run_id:
        event["run_id"] = run_id
    if call_id:
        event["call_id"] = call_id

    result = {
        "status": "action_card_sent",
        "action": name,
        "title": title,
        "params": params,
        "note": "Действие отправлено на устройство пользователя. Одним коротким предложением подтверди это.",
    }
    return result, title, event


async def execute_tool(
    *,
    name: str,
    arguments: dict[str, Any],
    account_id: str,
    db: Any,
    public_base_url: str,
    run_id: Optional[str] = None,
    call_id: Optional[str] = None,
    gateway_base_url: Optional[str] = None,
    gateway_headers: Optional[dict[str, str]] = None,
    tz_offset_minutes: Optional[int] = None,
) -> tuple[dict[str, Any], str, bool, list[dict[str, Any]]]:
    try:
        if getattr(db, "is_fallback", False) and name in FALLBACK_UNAVAILABLE_TOOLS:
            return (
                {
                    "ok": False,
                    "fallback_mode": True,
                    "error": (
                        "Основной сервер с базой данных временно на обслуживании, поэтому "
                        "память, списки, расходы, напоминания и поиск по прошлым чатам сейчас недоступны. "
                        "Честно и коротко предупреди об этом пользователя."
                    ),
                },
                "Недоступно в резервном режиме",
                False,
                [],
            )

        if name in CLIENT_ACTION_TOOLS:
            result, summary, evt = build_client_action(name, arguments, run_id=run_id, call_id=call_id)
            return result, summary, True, [evt]

        if name == "get_weather":
            w = await fetch_weather_open_meteo(arguments.get("city"), db=db, account_id=account_id)
            if w.get("ok"):
                return w, f"{w['city']}: {w['temp_c']:+.0f}°C, {w['condition']}", True, []
            return w, w.get("error", "Ошибка погоды"), False, []

        if name == "get_currency_rate":
            res = await fetch_cbr_rates(arguments.get("currency"))
            if res.get("ok"):
                summary = ", ".join(f"{r['code']} {r['rub']}₽" for r in res["rates"][:3])
                return res, summary, True, []
            return res, res.get("error", "Курс не найден"), False, []

        if name == "manage_list":
            action = str(arguments.get("action", "show")).strip().lower()
            list_name = str(arguments.get("list_name", "покупки")).strip() or "покупки"
            items = arguments.get("items")
            if isinstance(items, str):
                items = [x.strip() for x in re.split(r"[,;\n]+", items) if x.strip()]
            res = db.manage_list(account_id, action, list_name=list_name, items=items)
            return res, f"Список «{res['list_name']}»: {len(res.get('items', []))} поз.", True, []

        if name == "manage_expenses":
            action = str(arguments.get("action", "summary")).strip().lower()
            amount = arguments.get("amount")
            res = db.manage_expenses(
                account_id,
                action,
                amount=float(amount) if amount is not None else None,
                category=arguments.get("category"),
                note=arguments.get("note"),
                period_days=int(arguments.get("period_days") or 30),
            )
            if not res.get("ok"):
                return res, res.get("error", "Ошибка учёта расходов"), False, []
            if action == "add":
                exp = res["expense"]
                return res, f"Записано: {exp['amount']:.0f} ₽ ({exp['category']})", True, []
            if action == "update_last":
                exp = res["expense"]
                note_part = f" — {exp['note']}" if exp.get("note") else ""
                return res, f"Обновлено: {exp['amount']:.0f} ₽ ({exp['category']}{note_part})", True, []
            if action == "summary":
                return res, f"Итого за {res['period_days']} дн.: {res['total_rub']:.0f} ₽", True, []
            return res, "Расходы обновлены", True, []

        if name == "create_reminder":
            text = str(arguments.get("text", "")).strip()
            when = str(arguments.get("when", "")).strip()
            recurrence = str(arguments.get("recurrence", "")).strip() or None
            if not text:
                return {"ok": False, "error": "Не указан текст напоминания."}, "Пустое напоминание", False, []
            eff_tz = tz_offset_minutes if tz_offset_minutes is not None else DEFAULT_TZ_OFFSET * 60
            when_utc = parse_reminder_when(when or "через 1 час", tz_offset_minutes=eff_tz)
            rid = db.create_reminder(
                account_id,
                text,
                when_utc,
                channel="both",
                is_recurring=bool(recurrence),
                recurrence_rule=recurrence,
            )
            when_local = (when_utc + timedelta(minutes=eff_tz)).strftime("%d.%m.%Y %H:%M")
            _, _, rem_evt = build_client_action(
                "create_reminder",
                {"id": rid, "text": text, "when": when or when_local, "when_iso": when_utc.isoformat() + "Z", "recurrence": recurrence or ""},
            )
            return (
                {"ok": True, "id": rid, "text": text, "when_local": when_local, "recurrence": recurrence},
                f"Напоминание на {when_local}",
                True,
                [rem_evt],
            )

        if name == "list_reminders":
            rems = db.list_reminders(account_id)
            return {"reminders": rems, "count": len(rems)}, f"Напоминаний: {len(rems)}", True, []

        if name == "delete_reminder":
            raw_id = arguments.get("reminder_id")
            rid = int(raw_id) if raw_id is not None else None
            res = db.delete_reminder_smart(
                account_id,
                reminder_id=rid,
                query=arguments.get("query"),
                delete_last=bool(arguments.get("delete_last", False)),
                delete_all=bool(arguments.get("delete_all", False)),
            )
            if not res.get("ok"):
                return res, res.get("error", "Напоминание не найдено"), False, []
            cnt = int(res.get("deleted_count", 0))
            if cnt == 1 and res.get("deleted"):
                return res, f"Удалено: {res['deleted'][0]['text'][:45]}", True, []
            return res, f"Удалено напоминаний: {cnt}", True, []

        if name == "update_reminder":
            raw_id = arguments.get("reminder_id")
            rid = int(raw_id) if raw_id is not None else None
            new_when_str = str(arguments.get("new_when") or "").strip()
            eff_tz = tz_offset_minutes if tz_offset_minutes is not None else DEFAULT_TZ_OFFSET * 60
            new_when_utc = (
                parse_reminder_when(new_when_str, tz_offset_minutes=eff_tz)
                if new_when_str
                else None
            )
            new_rec = arguments.get("new_recurrence")
            res = db.update_reminder_smart(
                account_id,
                reminder_id=rid,
                query=arguments.get("query"),
                new_text=arguments.get("new_text"),
                new_when_utc=new_when_utc,
                new_recurrence=str(new_rec) if new_rec is not None else None,
            )
            if not res.get("ok"):
                return res, res.get("error", "Напоминание не найдено"), False, []
            rem = res["reminder"]
            # Emit client_action with same reminder ID so Android overwrites the scheduled local notification!
            extra: list[dict[str, Any]] = []
            if rem.get("next_occurrence"):
                when_iso = rem["next_occurrence"]
                try:
                    dt_utc = datetime.fromisoformat(when_iso.replace("Z", "+00:00"))
                    when_local = (dt_utc + timedelta(minutes=eff_tz)).strftime("%d.%m.%Y %H:%M")
                except ValueError:
                    when_local = new_when_str or when_iso
                _, _, rem_evt = build_client_action(
                    "create_reminder",
                    {
                        "id": rem["id"],
                        "text": rem["text"],
                        "when": new_when_str or when_local,
                        "when_iso": when_iso,
                        "recurrence": rem.get("recurrence_rule") or "",
                    },
                )
                extra.append(rem_evt)
                rem["when_local"] = when_local
                summary = f"Перенесено на {when_local}"
            else:
                summary = f"Обновлено: {rem['text'][:45]}"
            return res, summary, True, extra

        if name == "save_memory":
            content = str(arguments.get("content", "")).strip()
            if not content:
                return {"error": "Пустой текст для запоминания."}, "Нечего сохранять", False, []
            category = str(arguments.get("category", "general"))
            emb = (
                await embed_one(gateway_base_url, gateway_headers or {}, content, task_type="document")
                if gateway_base_url
                else None
            )
            mem_id = db.add_memory(account_id, content, category, emb_768=emb)
            return {"status": "saved", "id": mem_id, "content": content}, f"Запомнила: {content[:55]}", True, []

        if name == "list_memories":
            q = arguments.get("query")
            q_str = str(q).strip() if q else None
            q_emb = (
                await embed_one(gateway_base_url, gateway_headers or {}, q_str, task_type="query")
                if (q_str and gateway_base_url)
                else None
            )
            mems = db.get_memories(account_id, query=q_str, query_emb_768=q_emb)
            return {"memories": mems, "count": len(mems)}, f"Найдено записей: {len(mems)}", True, []

        if name == "delete_memory":
            mid = int(arguments["memory_id"])
            ok = db.delete_memory(account_id, mid)
            return {"deleted": ok, "id": mid}, f"Удалено #{mid}" if ok else f"Не найдено #{mid}", ok, []

        if name == "search_chats":
            q = arguments.get("query")
            q_str = str(q).strip() if q else None
            limit = int(arguments.get("limit", 8))
            q_emb = (
                await embed_one(gateway_base_url, gateway_headers or {}, q_str, task_type="query")
                if (q_str and gateway_base_url)
                else None
            )
            chats = db.search_chats(account_id, query=q_str, limit=limit, query_emb_768=q_emb)
            return {"chats": chats, "count": len(chats)}, f"Найдено чатов: {len(chats)}", True, []

        if name == "search_documents":
            q_str = str(arguments.get("query", "")).strip()
            if not q_str:
                return {"error": "Укажи поисковый запрос."}, "Пустой запрос", False, []
            fname = arguments.get("filename")
            limit = int(arguments.get("limit", 5))
            q_emb = (
                await embed_one(gateway_base_url, gateway_headers or {}, q_str, task_type="query")
                if gateway_base_url
                else None
            )
            chunks = db.search_document_chunks(
                account_id,
                q_str,
                query_emb_768=q_emb,
                filename=str(fname) if fname else None,
                limit=limit,
            )
            return (
                {"query": q_str, "chunks": chunks, "count": len(chunks)},
                f"Найдено фрагментов: {len(chunks)}",
                True,
                [],
            )

        if name == "read_chat_messages":
            cid = str(arguments.get("chat_id", "")).strip()
            limit = int(arguments.get("limit", 12))
            ctx = db.read_chat_context(account_id, cid, limit=limit)
            if not ctx:
                return {"error": f"Чат '{cid}' не найден."}, "Чат не найден", False, []
            badge = (
                f"Сводка + {ctx['count']} свежих сообщ."
                if ctx.get("summary")
                else f"Прочитано: {ctx['count']} сообщ."
            )
            return ctx, badge, True, []

        if name == "get_current_time":
            tz = timezone(timedelta(hours=DEFAULT_TZ_OFFSET))
            now_local = datetime.now(tz)
            weekdays = ["понедельник", "вторник", "среда", "четверг", "пятница", "суббота", "воскресенье"]
            return (
                {
                    "local_datetime": now_local.strftime("%Y-%m-%d %H:%M:%S"),
                    "tz_offset_hours": DEFAULT_TZ_OFFSET,
                    "weekday": weekdays[now_local.weekday()],
                },
                now_local.strftime("%d.%m.%Y %H:%M"),
                True,
                [],
            )

        if name == "calculate":
            expr = str(arguments.get("expression", "")).strip()
            val = _safe_eval_math(expr)
            return {"expression": expr, "result": val}, f"{expr} = {val}", True, []

        if name == "web_search":
            q = str(arguments.get("query", "")).strip()
            res = await asyncio.to_thread(_search_web_sync, q, int(arguments.get("max_results", 5)))
            return {"query": q, "results": res}, f"«{q[:40]}» — {len(res)} рез.", True, []

        if name == "fetch_url":
            url = str(arguments.get("url", "")).strip()
            page = await _fetch_url_text(url)
            return page, f"Прочитала: {(page.get('title') or url)[:50]}", True, []

        if name == "create_file":
            res, evt = _create_generated_file(
                str(arguments.get("filename", "document.txt")),
                str(arguments.get("content", "")),
                public_base_url,
                account_id,
            )
            return res, f"Файл: {res['fileName']}", True, [evt]

        if name == "generate_image":
            prompt = str(arguments.get("prompt", "")).strip()
            if not prompt:
                return {"ok": False, "error": "Укажи, что нужно нарисовать."}, "Пустой запрос", False, []
            if not gateway_base_url:
                return {"ok": False, "error": "Шлюз генерации не настроен."}, "Ошибка шлюза", False, []
            res = await generate_and_store_image(
                prompt=prompt,
                gateway_base_url=gateway_base_url,
                gateway_headers=gateway_headers or {},
                public_base_url=public_base_url,
                account_id=account_id,
                db=db,
                platform=platform,
            )
            if not res.get("ok"):
                return res, res.get("error", "Ошибка генерации"), False, []
            return (
                {
                    "ok": True,
                    "image_url": res["image_url"],
                    "note": f"Ответь пользователю СТРОГО одной строкой без лишнего текста: IMAGE_URL::{res['image_url']}",
                },
                f"Готово ({res['short_model']})",
                True,
                [],
            )

        return {"error": f"Неизвестный инструмент: {name}"}, f"Неизвестный: {name}", False, []
    except Exception as exc:
        msg = str(exc) or exc.__class__.__name__
        return {"error": msg}, f"Ошибка: {msg[:80]}", False, []
