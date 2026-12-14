"""FastAPI application factory with health, metrics and safe defaults."""
import logging
import re
import time
import uuid
from collections.abc import Callable

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from prometheus_client import Counter, Histogram

from platform_common.logs import request_id

REQUESTS = Counter("http_requests_total", "HTTP requests", ["service", "method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "HTTP request latency", ["service", "path"])

_SAFE_ID = re.compile(r"^[A-Za-z0-9-]{8,64}$")
_QUIET_PATHS = {"/healthz", "/readyz"}


def create_app(service: str, ready: Callable[[], bool], lifespan=None) -> FastAPI:
    # Interactive docs are disabled so the API schema is not exposed through ingress.
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None, lifespan=lifespan)
    log = logging.getLogger(service)

    @app.middleware("http")
    async def observe(request: Request, call_next):
        incoming = request.headers.get("x-request-id", "")
        rid = incoming if _SAFE_ID.match(incoming) else uuid.uuid4().hex
        token = request_id.set(rid)
        started = time.perf_counter()
        status = 500
        try:
            response = await call_next(request)
            status = response.status_code
        except Exception:
            log.exception("unhandled error")
            response = JSONResponse({"detail": "internal error"}, status_code=500)
        finally:
            elapsed = time.perf_counter() - started
            # Use the route template, never the raw URL, to keep metric cardinality bounded.
            route = request.scope.get("route")
            path = getattr(route, "path", "unmatched")
            REQUESTS.labels(service, request.method, path, str(status)).inc()
            LATENCY.labels(service, path).observe(elapsed)
            if request.url.path not in _QUIET_PATHS:
                log.info("request", extra={"method": request.method, "path": path,
                                           "status": status,
                                           "duration_ms": round(elapsed * 1000, 1)})
            request_id.reset(token)
        response.headers["X-Request-ID"] = rid
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["Cache-Control"] = "no-store"
        return response

    @app.get("/healthz")
    def healthz():
        """Liveness: the process is running. Deliberately ignores dependencies."""
        return {"status": "ok"}

    @app.get("/readyz")
    def readyz():
        """Readiness: dependencies are reachable, so traffic can be sent here."""
        if ready():
            return {"status": "ready"}
        return JSONResponse({"status": "not ready"}, status_code=503)

    return app
