from urllib3.util import parse_url

u = parse_url("https://cnb.cool/gagaga.nxz/gcpkg")
assert u.host == "cnb.cool" and u.path == "/gagaga.nxz/gcpkg"
print("py-urllib3 ok:", u.host)
