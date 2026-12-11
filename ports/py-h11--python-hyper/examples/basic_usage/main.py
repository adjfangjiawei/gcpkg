import h11

conn = h11.Connection(h11.CLIENT)
raw = conn.send(h11.Request(method="GET", target="/", headers=[("Host", "example.com")]))
assert b"GET / HTTP/1.1" in raw
print("py-h11 ok:", len(raw), "bytes")
