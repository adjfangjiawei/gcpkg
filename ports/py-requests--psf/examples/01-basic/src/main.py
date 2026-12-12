#!/usr/bin/env python3
"""Real Python example for requests: PreparedRequest, Session headers & offline mock adapter."""
import requests
from requests.adapters import BaseAdapter


class OfflineAdapter(BaseAdapter):
    def send(self, request, **kwargs):
        resp = requests.Response()
        resp.status_code = 200
        resp.url = request.url
        resp._content = b'{"package":"requests","ok":true}'
        resp.headers["Content-Type"] = "application/json"
        return resp

    def close(self):
        pass


def main() -> None:
    sess = requests.Session()
    sess.mount("https://", OfflineAdapter())
    r = sess.get("https://gcpkg.local/api", params={"q": "requests"})
    assert r.status_code == 200 and r.url.endswith("?q=requests")
    assert r.json()["ok"] is True
    print(f"requests Session + custom Adapter OK: {r.url} -> {r.json()}")


if __name__ == "__main__":
    main()
