#!/usr/bin/env python3
"""Real Python example for Starlette: ASGI app routing invoked directly via anyio (no extra httpx dep)."""
import json
import anyio
from starlette.applications import Starlette
from starlette.responses import JSONResponse
from starlette.routing import Route


async def health(request):
    return JSONResponse({"service": "gcpkg", "path": request.url.path, "healthy": True})


app = Starlette(routes=[Route("/health", health)])


async def call_asgi(path: str) -> tuple[int, dict]:
    status = 0
    body = bytearray()

    async def receive():
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(message):
        nonlocal status
        if message["type"] == "http.response.start":
            status = message["status"]
        elif message["type"] == "http.response.body":
            body.extend(message.get("body", b""))

    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": "GET",
        "scheme": "http",
        "path": path,
        "raw_path": path.encode("ascii"),
        "query_string": b"",
        "headers": [(b"host", b"gcpkg.local")],
        "client": ("127.0.0.1", 0),
        "server": ("gcpkg.local", 80),
    }
    await app(scope, receive, send)
    return status, json.loads(body.decode("utf-8"))


def main() -> None:
    status, payload = anyio.run(call_asgi, "/health")
    assert status == 200 and payload == {"service": "gcpkg", "path": "/health", "healthy": True}, (status, payload)
    print(f"starlette ASGI route /health OK: {status} {payload}")


if __name__ == "__main__":
    main()
