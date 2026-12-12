CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/lodepng_util_01_chunk_inspect

all: $(OUT)

$(OUT): src/main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++17 -O2 $(CPPFLAGS) $(CXXFLAGS) src/main.cpp $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
