CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra

all: http-header-security-linter

http-header-security-linter: src/main.cpp
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f http-header-security-linter
