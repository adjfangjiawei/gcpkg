CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_base64 curl_crypto_hmac curl_crypto_sha256 libsodium absl_strings absl_time re2 CLI11 nlohmann_json fmt-format tabulate
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/jwt-pem-envelope-inspector

bin/jwt-pem-envelope-inspector: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/jwt-pem-envelope-inspector
	./bin/jwt-pem-envelope-inspector selftest

clean:
	rm -rf bin
