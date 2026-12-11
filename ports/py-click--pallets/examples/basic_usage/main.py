import click
from click.testing import CliRunner

@click.command()
@click.option("--name", default="gcpkg")
def hello(name):
    click.echo(f"hello {name}")

res = CliRunner().invoke(hello, ["--name", "click"])
assert res.exit_code == 0 and "hello click" in res.output
print("py-click ok:", res.output.strip())
