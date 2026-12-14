"""Each service has its own `app` package, so load them under distinct names."""
import importlib
import json
import sys
from pathlib import Path

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "common"))


_loaded: dict[tuple[str, str], object] = {}


def load(service: str, module: str):
    """Import <service>/app/<module> once. All services call their package `app`.

    Cached because Prometheus metrics may only be registered once per process.
    """
    if (service, module) not in _loaded:
        for name in [n for n in sys.modules if n == "app" or n.startswith("app.")]:
            del sys.modules[name]
        sys.path.insert(0, str(ROOT / service))
        try:
            _loaded[(service, module)] = importlib.import_module(f"app.{module}")
        finally:
            sys.path.pop(0)
    return _loaded[(service, module)]


@pytest.fixture(scope="session")
def keys():
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    private = key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                serialization.NoEncryption()).decode()
    public = key.public_key().public_bytes(
        serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo).decode()
    return private, public


@pytest.fixture
def secrets_dir(tmp_path, monkeypatch, keys):
    import hashlib

    salt = bytes(16)
    stored = f"1000${salt.hex()}${hashlib.pbkdf2_hmac('sha256', b'correct', salt, 1000).hex()}"
    files = {"USERS": json.dumps({"admin": {"hash": stored, "role": "admin"},
                                  "viewer": {"hash": stored, "role": "viewer"}}),
             "JWT_PRIVATE_KEY": keys[0], "JWT_PUBLIC_KEY": keys[1]}
    for name, content in files.items():
        (tmp_path / name).write_text(content)
        monkeypatch.setenv(f"{name}_FILE", str(tmp_path / name))
    return tmp_path
