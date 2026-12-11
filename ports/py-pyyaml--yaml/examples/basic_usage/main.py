import yaml

data = yaml.safe_load("name: gcpkg\natomic: true\n")
assert data["name"] == "gcpkg" and data["atomic"] is True
print("py-pyyaml ok:", data)
