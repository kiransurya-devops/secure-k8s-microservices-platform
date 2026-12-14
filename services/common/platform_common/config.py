"""Configuration helpers. Secrets are read from mounted files, never from code."""
import os
from pathlib import Path


def env(name: str, default: str | None = None) -> str:
    value = os.getenv(name, default)
    if value is None:
        raise RuntimeError(f"required environment variable {name} is not set")
    return value


def secret(name: str) -> str:
    """Read a secret from the file named by <NAME>_FILE.

    File mounts are preferred over environment variables because environment
    values show up in `kubectl describe`, crash dumps and child processes.
    """
    return Path(env(f"{name}_FILE")).read_text(encoding="utf-8").strip()
