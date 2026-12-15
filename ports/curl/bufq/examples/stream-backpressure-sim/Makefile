CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_bufq zlib-crc32 folly CLI11 nlohmann_json fmt-format tabulate
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/stream-backpressure-sim

bin/stream-backpressure-sim: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/stream-backpressure-sim
	./bin/stream-backpressure-sim selftest

clean:
	rm -rf bin
