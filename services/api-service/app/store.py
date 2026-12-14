"""PostgreSQL access. All queries are parameterised."""
from uuid import UUID

from psycopg.conninfo import make_conninfo
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from platform_common.config import env, secret


class TaskStore:
    def __init__(self) -> None:
        conninfo = make_conninfo(
            host=env("DB_HOST"), port=env("DB_PORT", "5432"), dbname=env("DB_NAME", "platform"),
            user=env("DB_USER"), password=secret("DB_PASSWORD"), connect_timeout="3")
        self.pool = ConnectionPool(conninfo, min_size=1, max_size=5, open=True, timeout=5,
                                   kwargs={"row_factory": dict_row})

    def ping(self) -> bool:
        try:
            with self.pool.connection(timeout=2) as conn:
                conn.execute("SELECT 1")
            return True
        except Exception:
            return False

    def create(self, task_id: UUID, payload: str, owner: str) -> None:
        with self.pool.connection() as conn:
            conn.execute("INSERT INTO tasks (id, payload, owner) VALUES (%s, %s, %s)",
                         (task_id, payload, owner))

    def mark_failed(self, task_id: UUID) -> None:
        with self.pool.connection() as conn:
            conn.execute("UPDATE tasks SET status = 'failed', updated_at = now() WHERE id = %s",
                         (task_id,))

    def get(self, task_id: UUID) -> dict | None:
        with self.pool.connection() as conn:
            return conn.execute(
                "SELECT id, payload, owner, status, result, created_at, updated_at "
                "FROM tasks WHERE id = %s", (task_id,)).fetchone()
