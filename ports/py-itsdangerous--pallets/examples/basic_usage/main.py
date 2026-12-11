from itsdangerous import URLSafeSerializer

s = URLSafeSerializer("secret-key")
tok = s.dumps({"pkg": "gcpkg"})
assert s.loads(tok) == {"pkg": "gcpkg"}
print("py-itsdangerous ok:", tok)
