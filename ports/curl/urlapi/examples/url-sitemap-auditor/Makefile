CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_urlapi curl_noproxy pugixml libpsl boost_graph robotstxt absl_strings CLI11 nlohmann_json fmt-format tabulate
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/url-sitemap-auditor

bin/url-sitemap-auditor: src/main.cpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) $< -o $@ $(LIBS_DEPS)

test: bin/url-sitemap-auditor
	./bin/url-sitemap-auditor selftest

clean:
	rm -rf bin
