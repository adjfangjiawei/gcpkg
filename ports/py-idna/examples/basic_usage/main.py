import idna

encoded = idna.encode("münchen.de")
assert encoded == b"xn--mnchen-3ya.de"
assert idna.decode(encoded) == "münchen.de"
print("py-idna ok:", encoded.decode())
