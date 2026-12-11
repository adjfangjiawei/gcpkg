from blinker import signal

received = []
sig = signal("build-done")
sig.connect(lambda sender, **kw: received.append((sender, kw["code"])))
sig.send("gcpkg", code=0)
assert received == [("gcpkg", 0)]
print("py-blinker ok:", received)
