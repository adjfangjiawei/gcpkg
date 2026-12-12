#!/usr/bin/env python3
"""Real Python example for Starlette: ASGI app routing & TestClient check."""
from starlette.applications import Starlette
from starlette.responses import JSONResponse
from starlette.routing import Route
from starlette.testclient import TestClient


async def health(request):
    return JSONResponse({"service": "gcpkg", "healthy": True})


app = Starlette(routes=[Route("/health", health)])


def main() -> None:
    client = TestClient(app)
    resp = client.get("/health")
    assert resp.status_code == 200 and resp.json() == {"service": "gcpkg", "healthy": True}
    print(f"starlette ASGI route /health OK: {resp.json()}")


if __name__ == "__main__":
    main()
