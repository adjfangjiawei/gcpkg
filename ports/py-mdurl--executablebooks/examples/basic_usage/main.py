import mdurl

parsed = mdurl.parse("https://example.org:8443/ports?q=1")
assert parsed.hostname == "example.org" and parsed.port == "8443"
print("py-mdurl ok:", parsed)
