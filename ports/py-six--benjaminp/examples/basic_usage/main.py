import six

assert six.PY3
assert six.ensure_text(b"gcpkg") == "gcpkg"
print("py-six ok:", six.__version__)
