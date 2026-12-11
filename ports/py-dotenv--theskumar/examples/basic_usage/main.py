from io import StringIO
from dotenv import dotenv_values

cfg = dotenv_values(stream=StringIO("GCPKG_MODE=atomic\nJOBS=8\n"))
assert cfg["GCPKG_MODE"] == "atomic" and cfg["JOBS"] == "8"
print("py-dotenv ok:", cfg)
