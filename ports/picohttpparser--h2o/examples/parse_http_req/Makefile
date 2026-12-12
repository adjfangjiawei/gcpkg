CC ?= clang
CPPFLAGS ?=
CFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/picohttpparser_parse_http_req

all: $(OUT)

$(OUT): main.c
	@mkdir -p .gcpkg/build
	$(CC) -std=c11 -O2 $(CPPFLAGS) $(CFLAGS) main.c $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
