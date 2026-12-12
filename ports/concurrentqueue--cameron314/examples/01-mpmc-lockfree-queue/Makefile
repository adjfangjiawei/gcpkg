CXX ?= clang++
CPPFLAGS ?=
CXXFLAGS ?=
LDFLAGS ?=
LDLIBS ?=
OUT := .gcpkg/build/concurrentqueue_01_mpmc_lockfree_queue

all: $(OUT)

$(OUT): src/main.cpp
	@mkdir -p .gcpkg/build
	$(CXX) -std=c++17 -O2 $(CPPFLAGS) $(CXXFLAGS) src/main.cpp $(LDFLAGS) $(LDLIBS) -lpthread -o $(OUT)

clean:
	rm -f $(OUT)

.PHONY: all clean
