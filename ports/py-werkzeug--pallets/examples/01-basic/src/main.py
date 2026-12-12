#!/usr/bin/env python3
"""Real Python example for Werkzeug: URL Map routing + WSGI Client test."""
from werkzeug.routing import Map, Rule
from werkzeug.test import Client
from werkzeug.wrappers import Request, Response

url_map = Map([Rule("/ports/<name>", endpoint="port")])


@Request.application
def wsgi_app(request: Request) -> Response:
    adapter = url_map.bind_to_environ(request.environ)
    endpoint, values = adapter.match()
    return Response(f"{endpoint}:{values['name']}", mimetype="text/plain")


def main() -> None:
    client = Client(wsgi_app)
    resp = client.get("/ports/abseil")
    assert resp.status_code == 200 and resp.get_data(as_text=True) == "port:abseil"
    print(f"werkzeug URL Map + WSGI Client OK: {resp.get_data(as_text=True)}")


if __name__ == "__main__":
    main()
