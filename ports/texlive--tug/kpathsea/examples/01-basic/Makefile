CC ?= clang
all: kpathsea_example
kpathsea_example: src/main.c
	$(CC) $(CFLAGS) $(GCPKG_CPPFLAGS) src/main.c -o $@ $(GCPKG_LDFLAGS) $(GCPKG_LDLIBS) -lkpathsea
clean:
	rm -f kpathsea_example
