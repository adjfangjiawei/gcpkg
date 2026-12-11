from markupsafe import escape

escaped = str(escape("<script>alert(1)</script>"))
assert "&lt;script&gt;" in escaped
print("py-markupsafe ok:", escaped)
