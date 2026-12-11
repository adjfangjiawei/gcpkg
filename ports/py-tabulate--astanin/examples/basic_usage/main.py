from tabulate import tabulate

table = tabulate([["gcpkg", 100], ["atomic", 200]], headers=["pkg", "score"])
assert "gcpkg" in table and "200" in table
print("py-tabulate ok:\n" + table)
