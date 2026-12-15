CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra

all: tls-cipher-auditor

tls-cipher-auditor: src/main.cpp
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f tls-cipher-auditor
