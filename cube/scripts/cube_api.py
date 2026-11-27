"""Query the local Cube dev server's REST API, shared by the check scripts.

Signs a short-lived JWT with CUBEJS_API_SECRET from cube/.env (the environment
wins) and POSTs to /load, polling while Cube answers 'Continue wait'.
"""

import base64
import hashlib
import hmac
import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path

from dotenv import dotenv_values

ROOT = Path(__file__).resolve().parents[2]

_config = {**dotenv_values(ROOT / "cube" / ".env"), **os.environ}
API_URL = _config.get("CUBE_API_URL", "http://localhost:4000/cubejs-api/v1").rstrip("/")
API_SECRET = _config.get("CUBEJS_API_SECRET")


class CubeError(Exception):
    """Cube refused a query or isn't reachable."""


def _token() -> str:
    def b64(raw: bytes) -> bytes:
        return base64.urlsafe_b64encode(raw).rstrip(b"=")

    if not API_SECRET:
        raise CubeError("CUBEJS_API_SECRET is not set (expected in cube/.env).")
    now = int(time.time())
    signing_input = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps({"iat": now, "exp": now + 300}).encode())
    signature = hmac.new(API_SECRET.encode(), signing_input, hashlib.sha256).digest()
    return (signing_input + b"." + b64(signature)).decode()


def load(query: dict, timeout: int = 120) -> list[dict]:
    """Rows of a /load query, as dicts keyed by member name."""
    body = json.dumps({"query": query}).encode()
    while True:
        request = urllib.request.Request(f"{API_URL}/load", data=body, method="POST", headers={
            "Authorization": _token(), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                result = json.load(response)
        except urllib.error.HTTPError as exc:
            raise CubeError(f"Cube returned {exc.code}: {exc.read().decode()[:500]}") from exc
        except urllib.error.URLError as exc:
            raise CubeError(f"Cube is not reachable at {API_URL} ({exc.reason}) -- is `task cube:dev` running?") from exc
        if result.get("error") == "Continue wait":
            continue
        return result["data"]
