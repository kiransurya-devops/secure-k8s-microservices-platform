"""auth-service: checks credentials and issues short-lived RS256 tokens.

Only this service holds the private key. Other services verify tokens with the
public key, so compromising them does not allow tokens to be forged.
"""
import json
import logging
import threading
import time
from collections import defaultdict, deque
from datetime import UTC, datetime, timedelta

import jwt
from fastapi import HTTPException
from prometheus_client import Counter, start_http_server
from pydantic import BaseModel, Field

from app.passwords import verify
from platform_common.config import env, secret
from platform_common.logs import setup_logging
from platform_common.web import create_app

SERVICE = "auth-service"
LOGINS = Counter("auth_login_attempts_total", "Login attempts", ["result"])
# Compared against when the user does not exist, so response time does not reveal valid names.
_DUMMY_HASH = "600000$" + "00" * 16 + "$" + "00" * 32

log = logging.getLogger(SERVICE)


class Credentials(BaseModel):
    username: str = Field(min_length=1, max_length=64, pattern=r"^[a-z0-9_-]+$")
    password: str = Field(min_length=1, max_length=128)


class FailureLimiter:
    """Blocks a username after repeated failures. In memory, so it is per replica."""

    def __init__(self, limit: int = 5, window_seconds: int = 60) -> None:
        self.limit, self.window = limit, window_seconds
        self._failures: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def blocked(self, key: str) -> bool:
        with self._lock:
            entries = self._failures.get(key)
            if not entries:
                return False
            cutoff = time.monotonic() - self.window
            while entries and entries[0] < cutoff:
                entries.popleft()
            return len(entries) >= self.limit

    def record(self, key: str) -> None:
        with self._lock:
            if len(self._failures) > 10_000:
                self._failures.clear()
            self._failures[key].append(time.monotonic())


def build_app():
    users = json.loads(secret("USERS"))  # {"name": {"hash": "...", "role": "..."}}
    private_key = secret("JWT_PRIVATE_KEY")
    ttl = timedelta(minutes=int(env("SESSION_TTL_MINUTES", "15")))
    limiter = FailureLimiter()
    app = create_app(SERVICE, ready=lambda: bool(users))

    @app.post("/auth/token")
    def token(body: Credentials):
        if limiter.blocked(body.username):
            LOGINS.labels("blocked").inc()
            raise HTTPException(429, "too many failed attempts, try again later")
        user = users.get(body.username)
        valid = verify(body.password, user["hash"] if user else _DUMMY_HASH)
        if not user or not valid:
            limiter.record(body.username)
            LOGINS.labels("failure").inc()
            log.warning("login failed", extra={"user": body.username})
            raise HTTPException(401, "invalid credentials")
        now = datetime.now(UTC)
        claims = {"sub": body.username, "role": user["role"], "iss": SERVICE,
                  "aud": "platform", "iat": now, "exp": now + ttl}
        LOGINS.labels("success").inc()
        log.info("token issued", extra={"user": body.username})
        return {"access_token": jwt.encode(claims, private_key, algorithm="RS256"),
                "token_type": "bearer",  # nosec B105
                "expires_in": int(ttl.total_seconds())}

    return app


def main() -> None:
    import uvicorn

    setup_logging(SERVICE)
    start_http_server(int(env("METRICS_PORT", "9100")))
    uvicorn.run(build_app(), host="0.0.0.0", port=int(env("PORT", "8080")),  # noqa: S104  # nosec B104
                log_config=None, access_log=False, server_header=False)


if __name__ == "__main__":
    main()
