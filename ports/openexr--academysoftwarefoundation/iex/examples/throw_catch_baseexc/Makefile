CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/openexr_iex_throw_catch_baseexc

all: $(OUT)

$(OUT): main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++17 -O2 $(CPPFLAGS) $(CXXFLAGS) main.cpp $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
