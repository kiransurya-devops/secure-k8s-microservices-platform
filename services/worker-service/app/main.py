"""worker-service: consumes queued tasks and writes the result to PostgreSQL."""
import hashlib
import json
import logging
import threading
import time
from uuid import UUID

import pika
import psycopg
from prometheus_client import Counter, Gauge, Histogram, start_http_server
from psycopg.conninfo import make_conninfo

from platform_common.config import env, secret
from platform_common.logs import request_id, setup_logging
from platform_common.web import create_app

SERVICE = "worker-service"
PROCESSED = Counter("tasks_processed_total", "Tasks processed", ["result"])
DURATION = Histogram("task_processing_seconds", "Task processing time")
CONNECTED = Gauge("worker_broker_connected", "1 while consuming from RabbitMQ")

log = logging.getLogger(SERVICE)


def process(payload: str) -> str:
    """Stand-in for real work: a checksum of the payload."""
    return hashlib.sha256(payload.encode()).hexdigest()


class Consumer(threading.Thread):
    def __init__(self) -> None:
        super().__init__(daemon=True)
        self.connected = threading.Event()
        self.conninfo = make_conninfo(
            host=env("DB_HOST"), port=env("DB_PORT", "5432"), dbname=env("DB_NAME", "platform"),
            user=env("DB_USER"), password=secret("DB_PASSWORD"), connect_timeout="3")
        self.parameters = pika.ConnectionParameters(
            host=env("MQ_HOST"), port=int(env("MQ_PORT", "5672")),
            credentials=pika.PlainCredentials(env("MQ_USER"), secret("MQ_PASSWORD")),
            heartbeat=30)

    def run(self) -> None:
        while True:
            try:
                with pika.BlockingConnection(self.parameters) as conn:
                    channel = conn.channel()
                    channel.basic_qos(prefetch_count=1)
                    channel.basic_consume(env("MQ_QUEUE", "tasks"), self.handle)
                    self.connected.set()
                    CONNECTED.set(1)
                    log.info("consuming")
                    channel.start_consuming()
            except Exception:
                log.exception("broker connection lost, retrying")
            self.connected.clear()
            CONNECTED.set(0)
            time.sleep(5)

    def handle(self, channel, method, _properties, body: bytes) -> None:
        try:
            message = json.loads(body)
            task_id = UUID(message["task_id"])
        except (ValueError, KeyError, TypeError):
            PROCESSED.labels("invalid").inc()
            log.error("invalid message, sent to dead-letter queue")
            channel.basic_nack(method.delivery_tag, requeue=False)
            return
        token = request_id.set(str(message.get("request_id", "-"))[:64])
        try:
            with DURATION.time(), psycopg.connect(self.conninfo) as conn:
                row = conn.execute("SELECT payload FROM tasks WHERE id = %s", (task_id,)).fetchone()
                if row is None:
                    PROCESSED.labels("missing").inc()
                    log.warning("task not found", extra={"task_id": str(task_id)})
                else:
                    conn.execute(
                        "UPDATE tasks SET status = 'done', result = %s, updated_at = now() "
                        "WHERE id = %s", (process(row[0]), task_id))
                    PROCESSED.labels("success").inc()
                    log.info("task processed", extra={"task_id": str(task_id)})
            channel.basic_ack(method.delivery_tag)
        except psycopg.OperationalError:
            # Database outage: keep the message and try again later.
            PROCESSED.labels("retry").inc()
            log.exception("database unavailable, requeueing", extra={"task_id": str(task_id)})
            time.sleep(2)
            channel.basic_nack(method.delivery_tag, requeue=True)
        except Exception:
            PROCESSED.labels("failed").inc()
            log.exception("task failed", extra={"task_id": str(task_id)})
            channel.basic_nack(method.delivery_tag, requeue=False)
        finally:
            request_id.reset(token)


def main() -> None:
    import uvicorn

    setup_logging(SERVICE)
    start_http_server(int(env("METRICS_PORT", "9100")))
    consumer = Consumer()
    consumer.start()
    app = create_app(SERVICE, ready=consumer.connected.is_set)
    uvicorn.run(app, host="0.0.0.0", port=int(env("PORT", "8080")),  # noqa: S104  # nosec B104
                log_config=None, access_log=False, server_header=False)


if __name__ == "__main__":
    main()
