CXX ?= clang++
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra

all: http-cache-timeline-analyzer

http-cache-timeline-analyzer: src/main.cpp
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) $< -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f http-cache-timeline-analyzer
