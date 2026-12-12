#!/usr/bin/env python3
"""Real Python example for Uvicorn: building and validating an ASGI Server Config."""
import uvicorn


async def app(scope, receive, send):
    assert scope["type"] == "http"
    await send({"type": "http.response.start", "status": 200, "headers": [(b"content-type", b"text/plain")]})
    await send({"type": "http.response.body", "body": b"ok"})


def main() -> None:
    cfg = uvicorn.Config(app=app, host="127.0.0.1", port=8000, log_level="warning")
    cfg.load()
    assert cfg.loaded and cfg.host == "127.0.0.1" and cfg.port == 8000
    print(f"uvicorn {uvicorn.__version__} Config.load() OK ({cfg.host}:{cfg.port})")


if __name__ == "__main__":
    main()
