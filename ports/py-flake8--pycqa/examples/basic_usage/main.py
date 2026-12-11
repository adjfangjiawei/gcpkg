import flake8

print("py-flake8 ok:", flake8.__version__)
assert flake8.__version__.startswith("7.")
