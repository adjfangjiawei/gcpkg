from packaging.version import Version
from packaging.specifiers import SpecifierSet

assert Version("2.1.0") in SpecifierSet(">=2.0,<3.0")
print("py-packaging ok")
