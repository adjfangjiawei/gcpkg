#!/usr/bin/env python3
"""Real Python example for Flask: routing, JSON response, and test_client verification."""
from flask import Flask, jsonify

app = Flask(__name__)


@app.get("/api/pkg/<name>")
def pkg_info(name: str):
    return jsonify({"pkg": name, "manager": "gcpkg", "atomic": True})


def main() -> None:
    with app.test_client() as client:
        resp = client.get("/api/pkg/zlib")
        assert resp.status_code == 200
        data = resp.get_json()
        assert data == {"pkg": "zlib", "manager": "gcpkg", "atomic": True}, data
        print(f"flask test_client GET /api/pkg/zlib -> {resp.status_code} {data}")


if __name__ == "__main__":
    main()
