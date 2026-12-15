CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_fnmatch libxxh64 CLI11 nlohmann_json fmt-format tabulate
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/glob-artifact-classifier

bin/glob-artifact-classifier: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/glob-artifact-classifier
	./bin/glob-artifact-classifier selftest

clean:
	rm -rf bin
