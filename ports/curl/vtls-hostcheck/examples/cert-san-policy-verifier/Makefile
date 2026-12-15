CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_vtls_hostcheck CLI11 nlohmann_json fmt-format yaml-cpp tabulate
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/cert-san-policy-verifier

bin/cert-san-policy-verifier: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/cert-san-policy-verifier
	./bin/cert-san-policy-verifier selftest

clean:
	rm -rf bin
