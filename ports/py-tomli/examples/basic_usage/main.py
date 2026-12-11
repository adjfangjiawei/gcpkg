import tomli

cfg = tomli.loads('[project]\nname = "gcpkg"\natomic = true\n')
assert cfg["project"]["name"] == "gcpkg"
print("py-tomli ok:", cfg)
