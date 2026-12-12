#!/usr/bin/env python3
"""Real Python API example for py-markdown-it-py."""
from markdown_it import MarkdownIt


def main() -> None:
    md = MarkdownIt("commonmark")
    doc = "# gcpkg\n\n- **fast** builds\n- `markdown-it-py` parsing\n"
    html = md.render(doc)
    assert "<h1>gcpkg</h1>" in html, html
    assert "<strong>fast</strong>" in html, html
    assert "<code>markdown-it-py</code>" in html, html

    tokens = md.parse(doc)
    headings = [t for t in tokens if t.type == "heading_open"]
    assert len(headings) == 1 and headings[0].tag == "h1"
    print(html.strip())


if __name__ == "__main__":
    main()
