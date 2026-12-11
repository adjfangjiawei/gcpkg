import Cython

print("py-cython ok:", Cython.__version__)
assert Cython.__version__.startswith("3.")
