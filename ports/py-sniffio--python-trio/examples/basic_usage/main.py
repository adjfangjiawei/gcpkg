import sniffio

assert hasattr(sniffio, "current_async_library")
print("py-sniffio ok:", sniffio.__version__)
