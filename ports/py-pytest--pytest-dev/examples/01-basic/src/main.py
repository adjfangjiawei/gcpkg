#!/usr/bin/env python3
"""Real Python example for pytest: running a test module programmatically via pytest.main."""
import os
import tempfile
import pytest


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        test_file = os.path.join(tmp, "test_sample.py")
        with open(test_file, "w", encoding="utf-8") as f:
            f.write(
                "import pytest\n"
                "@pytest.mark.parametrize('a,b,expected', [(2, 3, 5), (10, -4, 6)])\n"
                "def test_add(a, b, expected):\n"
                "    assert a + b == expected\n"
            )
        rc = pytest.main(["-q", test_file])
        assert rc == 0, f"pytest failed with exit code {rc}"
        print("pytest programmatic parametrized run OK")


if __name__ == "__main__":
    main()
