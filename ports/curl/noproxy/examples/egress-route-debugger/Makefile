CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra

all: egress-route-debugger

egress-route-debugger: src/main.cpp
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f egress-route-debugger
