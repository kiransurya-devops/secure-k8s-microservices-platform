"""Publishes tasks to RabbitMQ. The queue is declared by the broker, not by the app."""
import json
import threading

import pika

from platform_common.config import env, secret


def connection_parameters() -> pika.ConnectionParameters:
    return pika.ConnectionParameters(
        host=env("MQ_HOST"), port=int(env("MQ_PORT", "5672")),
        credentials=pika.PlainCredentials(env("MQ_USER"), secret("MQ_PASSWORD")),
        heartbeat=30, blocked_connection_timeout=5, socket_timeout=3)


class Publisher:
    """pika connections are not thread safe, so one short-lived connection per publish.

    Simple and correct at this scale; a production service would keep a pool.
    """

    def __init__(self) -> None:
        self._lock = threading.Lock()

    def publish(self, message: dict) -> None:
        with self._lock, pika.BlockingConnection(connection_parameters()) as conn:
            channel = conn.channel()
            channel.confirm_delivery()
            channel.basic_publish(
                exchange="", routing_key=env("MQ_QUEUE", "tasks"), body=json.dumps(message).encode(),
                properties=pika.BasicProperties(delivery_mode=2, content_type="application/json"),
                mandatory=True)

    def ping(self) -> bool:
        try:
            with pika.BlockingConnection(connection_parameters()):
                return True
        except Exception:
            return False
