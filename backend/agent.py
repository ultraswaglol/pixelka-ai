import json
import os
import traceback
from typing import Any, AsyncGenerator

import httpx

try:
    from backend.db import ChatDatabase
    from backend.tools import execute_tool, get_tool_label, get_tools_for_platform
except ImportError:
    from db import ChatDatabase
    from tools import execute_tool, get_tool_label, get_tools_for_platform

MAX_TOOL_STEPS = int(os.getenv("MAX_TOOL_STEPS", "5"))


def _sse(payload: dict[str, Any]) -> str:
    return f"data: {json.dumps(payload, ensure_ascii=False)}\n\n"


def build_memory_context(db: ChatDatabase, user_id: str) -> str:
    memories = db.get_memories(user_id, limit=25)
    if not memories:
        return ""
    lines = [
        f"- [id={m['id']}] ({m['category']}) {m['content']}"
        for m in memories
    ]
    return (
        "\n\nДолгосрочная память о пользователе (факты из прошлых бесед):\n"
        + "\n".join(lines)
    )


def _parse_arguments(raw: str) -> dict[str, Any]:
    text = (raw or "").strip()
    if not text:
        return {}
    try:
        parsed = json.loads(text)
        return parsed if isinstance(parsed, dict) else {"value": parsed}
    except json.JSONDecodeError:
        return {}


async def run_agent_stream(
    *,
    messages: list[dict[str, Any]],
    model: str,
    think: bool,
    user_id: str,
    chat_id: str,
    history_user_text: str,
    llm_base_url: str,
    llm_headers: dict[str, str],
    db: ChatDatabase,
    public_base_url: str,
    platform: str = "linux",
    enable_tools: bool = True,
) -> AsyncGenerator[str, None]:
    working_messages = list(messages)
    final_reply_parts: list[str] = []
    platform_tools = get_tools_for_platform(platform) if enable_tools else []
    tools_active = bool(platform_tools)
    emitted_any_delta = False
    had_error = False

    try:
        async with httpx.AsyncClient(timeout=180.0) as client:
            for step in range(MAX_TOOL_STEPS):
                payload: dict[str, Any] = {
                    "model": model,
                    "messages": working_messages,
                    "stream": True,
                    "reasoning_effort": "medium" if think else "none",
                }
                if tools_active:
                    payload["tools"] = platform_tools

                step_text_parts: list[str] = []
                tool_calls_acc: dict[int, dict[str, str]] = {}
                retry_without_tools = False

                async with client.stream(
                    "POST",
                    f"{llm_base_url}/chat/completions",
                    headers=llm_headers,
                    json=payload,
                ) as response:
                    if response.status_code == 400 and tools_active:
                        err_body = (await response.aread()).decode("utf-8", errors="ignore")
                        if "does not support tools" in err_body.lower():
                            tools_active = False
                            retry_without_tools = True
                        else:
                            raise RuntimeError(f"Ошибка LLM API (400): {err_body}")
                    else:
                        response.raise_for_status()
                        async for line in response.aiter_lines():
                            if not line or not line.startswith("data:"):
                                continue
                            raw = line[len("data:") :].strip()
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

                            reasoning = (
                                delta_obj.get("reasoning")
                                or delta_obj.get("reasoning_content")
                            )
                            if reasoning and think:
                                yield _sse({"type": "thinking", "thinking": reasoning})

                            delta_tool_calls = delta_obj.get("tool_calls")
                            if delta_tool_calls:
                                for fallback_idx, tc in enumerate(delta_tool_calls):
                                    idx = int(tc.get("index", fallback_idx))
                                    entry = tool_calls_acc.setdefault(
                                        idx,
                                        {"id": "", "name": "", "arguments": ""},
                                    )
                                    if tc.get("id"):
                                        entry["id"] = str(tc["id"])
                                    fn = tc.get("function") or {}
                                    if fn.get("name"):
                                        entry["name"] += str(fn["name"])
                                    if "arguments" in fn and fn["arguments"] is not None:
                                        arg_val = fn["arguments"]
                                        if isinstance(arg_val, dict):
                                            entry["arguments"] = json.dumps(
                                                arg_val, ensure_ascii=False
                                            )
                                        else:
                                            entry["arguments"] += str(arg_val)

                            delta_content = delta_obj.get("content")
                            if delta_content:
                                if (
                                    emitted_any_delta
                                    and not step_text_parts
                                    and not delta_content.startswith("\n")
                                ):
                                    step_text_parts.append("\n\n")
                                    final_reply_parts.append("\n\n")
                                    yield _sse({"type": "delta", "delta": "\n\n"})
                                step_text_parts.append(delta_content)
                                final_reply_parts.append(delta_content)
                                emitted_any_delta = True
                                yield _sse({"type": "delta", "delta": delta_content})

                if retry_without_tools:
                    continue

                if not tool_calls_acc:
                    break

                ordered_calls: list[dict[str, str]] = []
                for idx in sorted(tool_calls_acc.keys()):
                    entry = tool_calls_acc[idx]
                    call_id = entry["id"] or f"call_{step}_{idx}"
                    tool_name = entry["name"].strip()
                    if not tool_name:
                        continue
                    ordered_calls.append(
                        {
                            "id": call_id,
                            "name": tool_name,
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
                                "function": {
                                    "name": tc["name"],
                                    "arguments": tc["arguments"],
                                },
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

                    result_dict, summary, ok, extra_events = await execute_tool(
                        name=tool_name,
                        arguments=parsed_args,
                        user_id=user_id,
                        db=db,
                        public_base_url=public_base_url,
                    )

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
                            "content": json.dumps(result_dict, ensure_ascii=False),
                        }
                    )

    except httpx.ConnectError:
        had_error = True
        msg = f"Не удалось подключиться к локальной LLM по адресу {llm_base_url}."
        yield _sse({"type": "error", "error": msg})
    except Exception as exc:
        had_error = True
        traceback.print_exc()
        yield _sse({"type": "error", "error": str(exc)})
    finally:
        full_reply = "".join(final_reply_parts).strip()
        if full_reply and not had_error:
            db.save_turn(user_id, chat_id, history_user_text, full_reply)
        yield "data: [DONE]\n\n"