#!/usr/bin/env python3
"""Real Python example for httpx: Client with offline MockTransport."""
import httpx


def main() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.path == "/ports/abseil"
        return httpx.Response(200, json={"port": "abseil", "status": "ok"})

    transport = httpx.MockTransport(handler)
    with httpx.Client(transport=transport, base_url="https://gcpkg.local") as client:
        r = client.get("/ports/abseil")
        assert r.status_code == 200 and r.json()["port"] == "abseil"
        print(f"httpx Client + MockTransport OK: {r.status_code} {r.json()}")


if __name__ == "__main__":
    main()
