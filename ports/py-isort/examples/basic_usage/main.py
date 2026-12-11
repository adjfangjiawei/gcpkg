import isort

out = isort.code("import sys\nimport os\n")
assert out.index("import os") < out.index("import sys")
print("py-isort ok")
