CC ?= clang
CPPFLAGS ?=
CFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/brotli_01_compress_decompress_buffer

all: $(OUT)

$(OUT): src/main.c
	@mkdir -p .gcpkg/build
	$(CC) -std=c11 -O2 $(CPPFLAGS) $(CFLAGS) src/main.c $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
