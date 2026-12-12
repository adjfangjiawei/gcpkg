CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/ctre_01_compile_time_regex

all: $(OUT)

$(OUT): src/main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++20 -O2 $(CPPFLAGS) $(CXXFLAGS) src/main.cpp $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
