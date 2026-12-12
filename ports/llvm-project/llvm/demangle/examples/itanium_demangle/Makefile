CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/llvm_project_llvm_demangle_itanium_demangle

all: $(OUT)

$(OUT): main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++17 -O2 $(CPPFLAGS) $(CXXFLAGS) main.cpp $(LDFLAGS) $(LDLIBS) -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
