#!/usr/bin/env python3
"""Real Python example for httpcore: constructing HTTP Request/Response/URL objects."""
import httpcore


def main() -> None:
    url = httpcore.URL("https://registry.gcpkg.dev:443/v1/ports?limit=10")
    assert url.scheme == b"https" and url.host == b"registry.gcpkg.dev" and url.port == 443
    req = httpcore.Request(method="GET", url=url, headers=[("accept", "application/json")])
    assert req.method == b"GET"
    resp = httpcore.Response(status=200, headers=[("content-type", "application/json")], content=b'{"ok":true}')
    assert resp.status == 200 and resp.read() == b'{"ok":true}'
    print(f"httpcore Request/Response OK: {req.method.decode()} {url.target.decode()} -> {resp.status}")


if __name__ == "__main__":
    main()
