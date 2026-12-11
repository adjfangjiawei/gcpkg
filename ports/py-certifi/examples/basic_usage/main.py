import os, certifi

ca = certifi.where()
assert os.path.isfile(ca)
print("py-certifi ok:", ca)
