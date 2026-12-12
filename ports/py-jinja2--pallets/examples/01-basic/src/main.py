#!/usr/bin/env python3
"""Real Python example for Jinja2: template rendering with filters and loops."""
from jinja2 import Environment


def main() -> None:
    env = Environment(autoescape=False)
    tmpl = env.from_string("Project {{ name|upper }} deps: {% for d in deps %}{{ d }}{% if not loop.last %}, {% endif %}{% endfor %}")
    rendered = tmpl.render(name="gcpkg", deps=["zlib", "abseil", "protobuf"])
    assert rendered == "Project GCPKG deps: zlib, abseil, protobuf", rendered
    print(f"jinja2 rendered: {rendered}")


if __name__ == "__main__":
    main()
