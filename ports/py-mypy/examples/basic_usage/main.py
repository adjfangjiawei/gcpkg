import mypy.version

print("py-mypy ok:", mypy.version.__version__)
assert mypy.version.__version__.startswith("1.")
