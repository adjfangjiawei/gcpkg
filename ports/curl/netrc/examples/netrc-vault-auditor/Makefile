CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_netrc curl_crypto_sha256 CLI11 nlohmann_json fmt-format
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/netrc-vault-auditor

bin/netrc-vault-auditor: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/netrc-vault-auditor
	./bin/netrc-vault-auditor selftest

clean:
	rm -rf bin
