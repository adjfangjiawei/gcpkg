import attrs

@attrs.define
class Point:
    x: int
    y: int

p = Point(3, 4)
assert p.x + p.y == 7
print("py-attrs ok:", p)
