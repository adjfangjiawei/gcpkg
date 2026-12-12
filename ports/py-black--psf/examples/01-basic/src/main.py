#!/usr/bin/env python3
"""Real Python example for black: formatting unformatted Python source code."""
import black


def main() -> None:
    messy = "def add( a,b ):\n  return   a+b\n"
    formatted = black.format_str(messy, mode=black.Mode(line_length=88))
    assert "def add(a, b):" in formatted, formatted
    assert "return a + b" in formatted, formatted
    print("black formatted output:\n" + formatted.strip())


if __name__ == "__main__":
    main()
