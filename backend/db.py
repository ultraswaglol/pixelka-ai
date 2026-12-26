import os
import sqlite3
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

DB_PATH = os.getenv("DB_PATH", str(Path(__file__).parent / "data" / "pixelka.db"))


class ChatDatabase:
    def __init__(self, db_path: str = DB_PATH) -> None:
        self.db_path = db_path
        Path(self.db_path).parent.mkdir(parents=True, exist_ok=True)
        self._init_db()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, timeout=30.0)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA synchronous=NORMAL;")
        return conn

    def _init_db(self) -> None:
        with closing(self._connect()) as conn:
            conn.execute("PRAGMA journal_mode=WAL;")
            with conn:
                conn.execute(
                    """
                    CREATE TABLE IF NOT EXISTS messages (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        user_id TEXT NOT NULL,
                        chat_id TEXT NOT NULL,
                        role TEXT NOT NULL,
                        content TEXT NOT NULL,
                        created_at TEXT NOT NULL
                    )
                    """
                )
                conn.execute(
                    """
                    CREATE INDEX IF NOT EXISTS idx_messages_user_chat
                    ON messages (user_id, chat_id, id)
                    """
                )
                conn.execute(
                    """
                    CREATE TABLE IF NOT EXISTS usage_stats (
                        user_id TEXT PRIMARY KEY,
                        requests_used INTEGER NOT NULL DEFAULT 0,
                        updated_at TEXT NOT NULL
                    )
                    """
                )
                conn.execute(
                    """
                    CREATE TABLE IF NOT EXISTS user_memories (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        user_id TEXT NOT NULL,
                        category TEXT NOT NULL DEFAULT 'general',
                        content TEXT NOT NULL,
                        created_at TEXT NOT NULL
                    )
                    """
                )
                conn.execute(
                    """
                    CREATE INDEX IF NOT EXISTS idx_memories_user
                    ON user_memories (user_id, id)
                    """
                )

    def get_history(
        self, user_id: str, chat_id: str, limit: int = 20
    ) -> list[dict[str, str]]:
        with closing(self._connect()) as conn:
            rows = conn.execute(
                """
                SELECT role, content FROM (
                    SELECT id, role, content
                    FROM messages
                    WHERE user_id = ? AND chat_id = ?
                    ORDER BY id DESC
                    LIMIT ?
                )
                ORDER BY id ASC
                """,
                (user_id, chat_id, limit),
            ).fetchall()
        return [{"role": row["role"], "content": row["content"]} for row in rows]

    def save_turn(
        self, user_id: str, chat_id: str, user_text: str, assistant_text: str
    ) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with closing(self._connect()) as conn:
            with conn:
                conn.executemany(
                    """
                    INSERT INTO messages (user_id, chat_id, role, content, created_at)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                    [
                        (user_id, chat_id, "user", user_text, now),
                        (user_id, chat_id, "assistant", assistant_text, now),
                    ],
                )
                conn.execute(
                    """
                    INSERT INTO usage_stats (user_id, requests_used, updated_at)
                    VALUES (?, 1, ?)
                    ON CONFLICT(user_id) DO UPDATE SET
                        requests_used = requests_used + 1,
                        updated_at = excluded.updated_at
                    """,
                    (user_id, now),
                )

    def pop_last_turn(
        self, user_id: str, chat_id: str, count: int = 1
    ) -> int:
        """Удаляет до `count` последних пар (user + assistant) из истории чата."""
        turns = max(1, min(int(count or 1), 20))
        limit_rows = turns * 2
        with closing(self._connect()) as conn:
            rows = conn.execute(
                """
                SELECT id, role FROM messages
                WHERE user_id = ? AND chat_id = ?
                ORDER BY id DESC
                LIMIT ?
                """,
                (user_id, chat_id, limit_rows),
            ).fetchall()
            if not rows:
                return 0

            ids_to_delete: list[int] = []
            i = 0
            deleted_turns = 0
            while i < len(rows) and deleted_turns < turns:
                if rows[i]["role"] == "assistant":
                    ids_to_delete.append(int(rows[i]["id"]))
                    if i + 1 < len(rows) and rows[i + 1]["role"] == "user":
                        ids_to_delete.append(int(rows[i + 1]["id"]))
                        i += 2
                    else:
                        i += 1
                    deleted_turns += 1
                else:
                    break

            if not ids_to_delete:
                return 0

            with conn:
                conn.executemany(
                    "DELETE FROM messages WHERE id = ?",
                    [(msg_id,) for msg_id in ids_to_delete],
                )
            return deleted_turns

    def get_usage(self, user_id: str) -> int:
        with closing(self._connect()) as conn:
            row = conn.execute(
                "SELECT requests_used FROM usage_stats WHERE user_id = ?",
                (user_id,),
            ).fetchone()
        return int(row["requests_used"]) if row else 0

    def search_chats(
        self, user_id: str, query: Optional[str] = None, limit: int = 8
    ) -> list[dict]:
        """Ищет прошлые чаты строго в рамках user_id (регистронезависимо для кириллицы)."""
        max_chats = max(1, min(int(limit or 8), 15))
        clean_query = (query or "").strip()

        with closing(self._connect()) as conn:
            if not clean_query:
                summary_rows = conn.execute(
                    """
                    SELECT
                        chat_id,
                        COUNT(*) AS message_count,
                        MAX(created_at) AS last_message_at,
                        MIN(id) AS first_id
                    FROM messages
                    WHERE user_id = ?
                    GROUP BY chat_id
                    ORDER BY MAX(id) DESC
                    LIMIT ?
                    """,
                    (user_id, max_chats),
                ).fetchall()

                results: list[dict] = []
                for row in summary_rows:
                    first_msg = conn.execute(
                        "SELECT content FROM messages WHERE id = ?",
                        (row["first_id"],),
                    ).fetchone()
                    preview = (first_msg["content"] if first_msg else "").strip()
                    cid = row["chat_id"]
                    results.append(
                        {
                            "chat_id": cid,
                            "short_id": cid[:8],
                            "message_count": int(row["message_count"]),
                            "last_message_at": row["last_message_at"],
                            "preview": preview[:160],
                        }
                    )
                return results

            terms = [t.casefold() for t in clean_query.split() if len(t) >= 2]
            if not terms:
                terms = [clean_query.casefold()]

            rows = conn.execute(
                """
                SELECT id, chat_id, role, content, created_at
                FROM messages
                WHERE user_id = ?
                ORDER BY id DESC
                LIMIT 1500
                """,
                (user_id,),
            ).fetchall()

        matched: dict[str, dict] = {}
        for row in rows:
            cid = row["chat_id"]
            haystack = f"{cid} {row['content']}".casefold()
            hits = sum(1 for term in terms if term in haystack)
            if hits == 0:
                continue

            entry = matched.get(cid)
            snippet = row["content"].strip().replace("\n", " ")[:180]
            if entry is None:
                matched[cid] = {
                    "chat_id": cid,
                    "short_id": cid[:8],
                    "last_message_at": row["created_at"],
                    "matched_snippet": snippet,
                    "score": hits,
                }
            else:
                entry["score"] += hits

        ordered = sorted(
            matched.values(),
            key=lambda x: (x["score"], x["last_message_at"]),
            reverse=True,
        )[:max_chats]

        for item in ordered:
            item.pop("score", None)
        return ordered

    def read_chat_messages(
        self, user_id: str, chat_id_or_prefix: str, limit: int = 12
    ) -> tuple[Optional[str], list[dict[str, str]]]:
        """Читает последние сообщения чата по полному ID или префиксу (строго для user_id)."""
        clean_id = (chat_id_or_prefix or "").strip().strip("`'\"<>")
        if not clean_id:
            return None, []

        max_msgs = max(1, min(int(limit or 12), 25))

        with closing(self._connect()) as conn:
            exact = conn.execute(
                """
                SELECT chat_id FROM messages
                WHERE user_id = ? AND chat_id = ?
                LIMIT 1
                """,
                (user_id, clean_id),
            ).fetchone()

            if exact:
                resolved_id = exact["chat_id"]
            else:
                prefix = conn.execute(
                    """
                    SELECT chat_id FROM messages
                    WHERE user_id = ? AND lower(chat_id) LIKE ?
                    GROUP BY chat_id
                    ORDER BY MAX(id) DESC
                    LIMIT 1
                    """,
                    (user_id, f"{clean_id.lower()}%"),
                ).fetchone()
                if not prefix:
                    return None, []
                resolved_id = prefix["chat_id"]

            rows = conn.execute(
                """
                SELECT role, content, created_at FROM (
                    SELECT id, role, content, created_at
                    FROM messages
                    WHERE user_id = ? AND chat_id = ?
                    ORDER BY id DESC
                    LIMIT ?
                )
                ORDER BY id ASC
                """,
                (user_id, resolved_id, max_msgs),
            ).fetchall()

        messages = [
            {
                "role": row["role"],
                "content": row["content"][:2000],
                "created_at": row["created_at"],
            }
            for row in rows
        ]
        return resolved_id, messages

    def add_memory(
        self, user_id: str, content: str, category: str = "general"
    ) -> int:
        now = datetime.now(timezone.utc).isoformat()
        clean = content.strip()
        cat = (category or "general").strip()[:40]
        with closing(self._connect()) as conn:
            with conn:
                existing = conn.execute(
                    """
                    SELECT id FROM user_memories
                    WHERE user_id = ? AND lower(content) = lower(?)
                    LIMIT 1
                    """,
                    (user_id, clean),
                ).fetchone()
                if existing:
                    return int(existing["id"])
                cur = conn.execute(
                    """
                    INSERT INTO user_memories (user_id, category, content, created_at)
                    VALUES (?, ?, ?, ?)
                    """,
                    (user_id, cat, clean, now),
                )
                return int(cur.lastrowid)

    def update_memory(
        self,
        user_id: str,
        memory_id: int,
        content: str,
        category: str = "general",
    ) -> bool:
        clean = content.strip()
        if not clean:
            return False
        cat = (category or "general").strip()[:40]
        with closing(self._connect()) as conn:
            with conn:
                cur = conn.execute(
                    """
                    UPDATE user_memories
                    SET content = ?, category = ?
                    WHERE user_id = ? AND id = ?
                    """,
                    (clean, cat, user_id, memory_id),
                )
                return cur.rowcount > 0

    def get_memories(
        self, user_id: str, query: Optional[str] = None, limit: int = 30
    ) -> list[dict]:
        with closing(self._connect()) as conn:
            rows = conn.execute(
                """
                SELECT id, category, content, created_at
                FROM user_memories
                WHERE user_id = ?
                ORDER BY id DESC
                LIMIT ?
                """,
                (user_id, max(limit, 100) if query else limit),
            ).fetchall()

        items = [
            {
                "id": int(row["id"]),
                "category": row["category"],
                "content": row["content"],
                "created_at": row["created_at"],
            }
            for row in reversed(rows)
        ]

        if query and query.strip():
            q = query.strip().casefold()
            items = [
                m
                for m in items
                if q in m["content"].casefold() or q in m["category"].casefold()
            ][:limit]
        return items

    def delete_memory(self, user_id: str, memory_id: int) -> bool:
        with closing(self._connect()) as conn:
            with conn:
                cur = conn.execute(
                    "DELETE FROM user_memories WHERE user_id = ? AND id = ?",
                    (user_id, memory_id),
                )
                return cur.rowcount > 0