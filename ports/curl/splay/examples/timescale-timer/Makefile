CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
PKG_CONFIG ?= pkg-config
DEPS := curl_splay curl_timeval nlohmann_json fmt-format
CFLAGS_DEPS := $(shell $(PKG_CONFIG) --cflags $(DEPS))
LIBS_DEPS   := $(shell $(PKG_CONFIG) --libs   $(DEPS))

all: bin/timescale-timer

bin/timescale-timer: src/timer.cpp src/main.cpp src/timer.hpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(CFLAGS_DEPS) src/timer.cpp src/main.cpp -o $@ $(LIBS_DEPS)

clean:
	rm -rf bin
