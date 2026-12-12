#!/usr/bin/env python3
"""Real Python example for Typer: typed CLI commands verified with CliRunner."""
import typer
from typer.testing import CliRunner

app = typer.Typer()


@app.command()
def greet(name: str, count: int = 1) -> None:
    for _ in range(count):
        typer.echo(f"hello {name}")


def main() -> None:
    runner = CliRunner()
    res = runner.invoke(app, ["gcpkg", "--count", "2"])
    assert res.exit_code == 0, res.output
    assert res.output.strip().splitlines() == ["hello gcpkg", "hello gcpkg"], res.output
    print("typer CLI invocation OK: " + " | ".join(res.output.strip().splitlines()))


if __name__ == "__main__":
    main()
