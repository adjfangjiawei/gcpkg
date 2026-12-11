import iniconfig

cfg = iniconfig.IniConfig("sample.ini", "[gcpkg]\nmode = atomic\n")
assert cfg["gcpkg"]["mode"] == "atomic"
print("py-iniconfig ok:", dict(cfg["gcpkg"]))
