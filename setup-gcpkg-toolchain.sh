#!/usr/bin/env bash
# Install ONLY the minimal Debian/Ubuntu packages required to compile the
# C++20 gcpkg microkernel (`Source/Core/`).
#
# Per Architecture Red Line 1 / AC-001:
#   - The microkernel links ONLY against `liblua5.4` + `libyaml-cpp` (ZERO libcurl,
#     ZERO libarchive, ZERO OpenSSL).
#   - All compilers, build systems, HTTP/archive libraries, and host libraries for
#     ports are managed strictly as gcpkg Ports/Plugins inside the Store.
set -euo pipefail

sudo apt-get update -qq

sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    cmake \
    ninja-build \
    g++ \
    liblua5.4-dev \
    lua5.4 \
    libyaml-cpp-dev \
    pkg-config

cmake --version | head -1
g++ --version | head -1
lua5.4 -v
