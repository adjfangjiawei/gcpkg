import coverage

cov = coverage.Coverage()
assert hasattr(cov, "start") and hasattr(cov, "stop")
print("py-coverage ok:", coverage.__version__)
