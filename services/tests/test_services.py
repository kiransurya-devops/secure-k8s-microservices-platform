import json
from datetime import UTC, datetime, timedelta

import jwt
import pytest
from conftest import load
from fastapi.testclient import TestClient


class FakeStore:
    def __init__(self):
        self.tasks, self.failed = {}, []

    def ping(self):
        return True

    def create(self, task_id, payload, owner):
        self.tasks[task_id] = {"id": str(task_id), "payload": payload, "owner": owner}

    def mark_failed(self, task_id):
        self.failed.append(task_id)

    def get(self, task_id):
        return self.tasks.get(task_id)


class FakePublisher:
    def __init__(self, fail=False):
        self.fail, self.messages = fail, []

    def ping(self):
        return not self.fail

    def publish(self, message):
        if self.fail:
            raise ConnectionError("broker down")
        self.messages.append(message)


def bearer(private_key, role="admin", **overrides):
    now = datetime.now(UTC)
    claims = {"sub": role, "role": role, "iss": "auth-service", "aud": "platform",
              "iat": now, "exp": now + timedelta(minutes=5), **overrides}
    return {"Authorization": f"Bearer {jwt.encode(claims, private_key, algorithm='RS256')}"}


@pytest.fixture
def auth_client(secrets_dir):
    return TestClient(load("auth-service", "main").build_app())


@pytest.fixture
def api(secrets_dir):
    store, publisher = FakeStore(), FakePublisher()
    module = load("api-service", "main")
    return TestClient(module.build_app(store, publisher)), store, publisher, module


def login(client, user="admin", password="correct"):  # noqa: S107
    return client.post("/auth/token", json={"username": user, "password": password})


def test_login_returns_token_with_role(auth_client, keys):
    response = login(auth_client)
    assert response.status_code == 200
    claims = jwt.decode(response.json()["access_token"], keys[1], algorithms=["RS256"],
                        audience="platform")
    assert claims["role"] == "admin"


@pytest.mark.parametrize(("user", "password"), [("admin", "wrong"), ("nobody", "correct")])
def test_login_rejects_bad_credentials(auth_client, user, password):
    assert login(auth_client, user, password).status_code == 401


def test_login_is_rate_limited_after_failures(auth_client):
    for _ in range(5):
        login(auth_client, password="wrong")
    assert login(auth_client).status_code == 429


def test_api_requires_a_token(api):
    client = api[0]
    assert client.post("/api/tasks", json={"payload": "x"}).status_code == 401


def test_expired_and_forged_tokens_are_rejected(api, keys):
    client = api[0]
    expired = bearer(keys[0], exp=datetime.now(UTC) - timedelta(minutes=1))
    forged = {"Authorization": "Bearer " + jwt.encode({"role": "admin"}, "x" * 32, "HS256")}
    for headers in (expired, forged, bearer(keys[0], aud="other")):
        assert client.post("/api/tasks", json={"payload": "x"}, headers=headers).status_code == 401


def test_viewer_cannot_create_tasks(api, keys):
    client = api[0]
    response = client.post("/api/tasks", json={"payload": "x"}, headers=bearer(keys[0], "viewer"))
    assert response.status_code == 403


def test_create_task_stores_and_queues(api, keys):
    client, store, publisher, _ = api
    response = client.post("/api/tasks", json={"payload": "x"},
                           headers={**bearer(keys[0]), "X-Request-ID": "trace-12345678"})
    assert response.status_code == 202
    assert publisher.messages == [{"task_id": response.json()["id"],
                                   "request_id": "trace-12345678"}]
    assert len(store.tasks) == 1


def test_broker_outage_returns_503(secrets_dir, keys):
    store = FakeStore()
    client = TestClient(load("api-service", "main").build_app(store, FakePublisher(fail=True)))
    response = client.post("/api/tasks", json={"payload": "x"}, headers=bearer(keys[0]))
    assert response.status_code == 503
    assert len(store.failed) == 1
    assert client.get("/readyz").status_code == 503
    assert client.get("/healthz").status_code == 200


@pytest.mark.parametrize("path", ["/docs", "/redoc", "/openapi.json", "/metrics"])
def test_sensitive_endpoints_are_not_served(api, path):
    assert api[0].get(path).status_code == 404


def test_log_lines_are_json(secrets_dir):
    import logging

    from platform_common.logs import JsonFormatter

    record = logging.LogRecord("x", logging.INFO, __file__, 1, "hello", None, None)
    assert json.loads(JsonFormatter("svc").format(record))["message"] == "hello"
