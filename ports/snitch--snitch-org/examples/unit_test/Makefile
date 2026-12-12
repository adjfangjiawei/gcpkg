CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/snitch_unit_test

all: $(OUT)

$(OUT): main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++20 -O2 $(CPPFLAGS) $(CXXFLAGS) main.cpp $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
