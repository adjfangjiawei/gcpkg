import charset_normalizer

best = charset_normalizer.from_bytes("gcpkg utf-8 text".encode("utf-8")).best()
assert best is not None and "gcpkg" in str(best)
print("py-charset-normalizer ok:", best.encoding)
