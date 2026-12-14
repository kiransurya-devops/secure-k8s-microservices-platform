"""api-service: accepts tasks, stores them and queues them for the worker."""
import logging
from uuid import UUID, uuid4

from fastapi import Depends, HTTPException
from prometheus_client import Counter, start_http_server
from pydantic import BaseModel, Field

from app.queue import Publisher
from app.security import require_role
from app.store import TaskStore
from platform_common.config import env, secret
from platform_common.logs import request_id, setup_logging
from platform_common.web import create_app

SERVICE = "api-service"
CREATED = Counter("tasks_created_total", "Tasks accepted by the API")
PUBLISH_ERRORS = Counter("tasks_publish_errors_total", "Tasks that could not be queued")

log = logging.getLogger(SERVICE)


class NewTask(BaseModel):
    payload: str = Field(min_length=1, max_length=2000)


def build_app(store=None, publisher=None):
    store = store or TaskStore()
    publisher = publisher or Publisher()
    public_key = secret("JWT_PUBLIC_KEY")
    writer = require_role(public_key, "admin")
    reader = require_role(public_key, "admin", "viewer")
    app = create_app(SERVICE, ready=lambda: store.ping() and publisher.ping())

    @app.post("/api/tasks", status_code=202)
    def create_task(body: NewTask, claims: dict = Depends(writer)):
        task_id = uuid4()
        store.create(task_id, body.payload, claims["sub"])
        try:
            publisher.publish({"task_id": str(task_id), "request_id": request_id.get()})
        except Exception:
            PUBLISH_ERRORS.inc()
            store.mark_failed(task_id)
            log.exception("publish failed", extra={"task_id": str(task_id)})
            raise HTTPException(503, "queue unavailable") from None
        CREATED.inc()
        log.info("task queued", extra={"task_id": str(task_id), "user": claims["sub"]})
        return {"id": str(task_id), "status": "queued"}

    @app.get("/api/tasks/{task_id}")
    def get_task(task_id: UUID, claims: dict = Depends(reader)):
        task = store.get(task_id)
        if task is None:
            raise HTTPException(404, "task not found")
        return task

    return app


def main() -> None:
    import uvicorn

    setup_logging(SERVICE)
    start_http_server(int(env("METRICS_PORT", "9100")))
    uvicorn.run(build_app(), host="0.0.0.0", port=int(env("PORT", "8080")),  # noqa: S104  # nosec B104
                log_config=None, access_log=False, server_header=False)


if __name__ == "__main__":
    main()
