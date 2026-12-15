CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra

all: artifact-merkle-verifier

artifact-merkle-verifier: src/main.cpp
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f artifact-merkle-verifier
