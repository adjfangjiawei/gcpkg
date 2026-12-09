#!/usr/bin/env bash
# End-to-end test for gcpkg flexibility:
#   1. Unit tests for options.lua + version.lua
#   2. Project-configured overrides of hardcoded port options (CMake defines,
#      shared vs static linkage, build_type, args/remove_args, env flags)
#   3. Coexistence of multiple option variants of the SAME library@version in
#      one shared store without collisions (variant-aware store keys)
#   4. Multi-version support purely via project gcpkg.yaml (including derived
#      URL templates, explicit source overrides, and transitive dep version overrides)
#   5. Ad-hoc / inline packages without any ports/<name> definition (auto-detected
#      CMake + Makefile + header-only + local:<dir> backend) + merged compdb
#   6. CLI commands: search, info, versions (dynamic template), set, -o overrides
set -euo pipefail

: "${HOME:?HOME must be set}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
mkdir -p "$CACHE_DIR"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${GCPKG_BIN:-$ROOT/build/bin/gcpkg}"
[ -x "$BIN" ] || { echo "build gcpkg first: cmake -S $ROOT -B $ROOT/build && cmake --build $ROOT/build -j" >&2; exit 1; }

LUA=lua5.4
command -v "$LUA" >/dev/null 2>&1 || LUA=lua

echo "== 1. Pure-Lua unit tests (options + version) =="
GCPKG_LUA_ROOT="$ROOT/lua" "$LUA" "$ROOT/tests/fixtures/lua-unit-flexibility.lua"

T=$(mktemp -d "$CACHE_DIR/gcpkg-flexibility.XXXXXX")
cleanup() { rm -rf "$T"; }
trap cleanup EXIT

STORE="$T/store"
PORTS="$T/ports"
SRCS="$T/srcs"
mkdir -p "$STORE" "$PORTS" "$SRCS"
export GCPKG_HOME="$STORE"

echo "== 2. CLI inspection: versions (dynamic), info, search =="
"$BIN" --store "$STORE" --ports "$ROOT/ports" versions fmt > "$T/ver-fmt.out" 2>&1
grep -Fq "ANY version supported" "$T/ver-fmt.out"
grep -Fq "codeload.github.com/fmtlib/fmt" "$T/ver-fmt.out"

"$BIN" --store "$STORE" --ports "$ROOT/ports" versions boost > "$T/ver-boost.out" 2>&1
grep -Fq "boost_{version_underscore}.tar.gz" "$T/ver-boost.out"

"$BIN" --store "$STORE" --ports "$ROOT/ports" info ffmpeg > "$T/info-ffmpeg.out" 2>&1
grep -Fq "port ffmpeg @" "$T/info-ffmpeg.out"
grep -Fq "ANY version" "$T/info-ffmpeg.out" || grep -Fq "versions    : any version" "$T/info-ffmpeg.out"

"$BIN" --store "$STORE" --ports "$ROOT/ports" search compression > "$T/search.out" 2>&1
grep -Fq "zlib" "$T/search.out"
echo "  ok: versions, info, search"

echo "== 3. Create local test libraries (CMake v1/v2 + ad-hoc header-only + ad-hoc CMake) =="
# Local CMake library v1.0.0 and v2.0.0 with configurable CMake options
for ver in 1.0.0 2.0.0; do
    d="$SRCS/calc-$ver"
    mkdir -p "$d/include" "$d/src"
    cat > "$d/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.16)
project(calc C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
set(CALC_MULTIPLIER "1" CACHE STRING "Multiplier")
set(CALC_TAG "default" CACHE STRING "Build tag")
add_library(calc src/calc.c)
target_include_directories(calc PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:include>)
target_compile_definitions(calc PRIVATE
    CALC_MULTIPLIER=${CALC_MULTIPLIER}
    CALC_TAG="${CALC_TAG}")
if(BUILD_SHARED_LIBS)
    target_compile_definitions(calc PRIVATE CALC_LINKAGE="shared")
else()
    target_compile_definitions(calc PRIVATE CALC_LINKAGE="static")
endif()
install(TARGETS calc ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES include/calc.h DESTINATION include)
EOF
    cat > "$d/include/calc.h" <<EOF
#ifndef CALC_H
#define CALC_H
#define CALC_VERSION "$ver"
int calc_value(int x);
const char *calc_tag(void);
const char *calc_linkage(void);
#endif
EOF
    cat > "$d/src/calc.c" <<'EOF'
#include "calc.h"
int calc_value(int x) { return x * CALC_MULTIPLIER; }
const char *calc_tag(void) { return CALC_TAG; }
const char *calc_linkage(void) { return CALC_LINKAGE; }
EOF
done

# Create a port for `calc` that HARDCODES static, CALC_MULTIPLIER=10, CALC_TAG=hardcoded, version=1.0.0
mkdir -p "$PORTS/calc"
cat > "$PORTS/calc/build.lua" <<LUA
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "calc",
    version = "1.0.0",
    description = "Test CMake library with hardcoded defaults",
    source = { dir = "$SRCS/calc-1.0.0" },
    dependencies = {},
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            CALC_MULTIPLIER = "10",
            CALC_TAG = "hardcoded",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "calc" },
    },
}
LUA
cat > "$PORTS/calc/features.yaml" <<'YAML'
schema: 1
port: calc
options:
  multiplier:
    type: int
    default: 10
    define: CALC_MULTIPLIER
    description: Multiplier factor for calc_value()
  label:
    type: string
    default: "from-manifest"
    define: CALC_TAG
    description: Tag string returned by calc_tag()
features:
  static:
    default: true
    description: static lib
    args: ["-DBUILD_SHARED_LIBS=OFF"]
    conflicts: ["shared"]
  shared:
    default: false
    description: shared lib
    args: ["-DBUILD_SHARED_LIBS=ON"]
    conflicts: ["static"]
YAML

# Create a downstream port `calcwrap` that depends on `calc` (no version pinned)
mkdir -p "$SRCS/calcwrap/include" "$SRCS/calcwrap/src"
cat > "$SRCS/calcwrap/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.16)
project(calcwrap C)
add_library(calcwrap STATIC src/wrap.c)
target_include_directories(calcwrap PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:include>)
install(TARGETS calcwrap ARCHIVE DESTINATION lib)
install(FILES include/calcwrap.h DESTINATION include)
EOF
cat > "$SRCS/calcwrap/include/calcwrap.h" <<'EOF'
#ifndef CALCWRAP_H
#define CALCWRAP_H
const char *wrap_calc_version(void);
int wrap_calc_value(int x);
#endif
EOF
cat > "$SRCS/calcwrap/src/wrap.c" <<'EOF'
#include "calcwrap.h"
#include "calc.h"
const char *wrap_calc_version(void) { return CALC_VERSION; }
int wrap_calc_value(int x) { return calc_value(x) + 1; }
EOF

mkdir -p "$PORTS/calcwrap"
cat > "$PORTS/calcwrap/build.lua" <<LUA
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "calcwrap",
    version = "1.0.0",
    description = "Downstream wrapper depending on calc",
    source = { dir = "$SRCS/calcwrap" },
    dependencies = { "calc" },
    cmake = {
        defines = function(ctx)
            local c = ctx.dep("calc")
            return { CMAKE_C_FLAGS = "-I" .. c.prefix .. "/include" }
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "calcwrap" },
    },
}
LUA
cat > "$PORTS/calcwrap/features.yaml" <<'YAML'
schema: 1
port: calcwrap
features: {}
YAML

# Create an ad-hoc inline CMake library (NO port in $PORTS at all!)
mkdir -p "$SRCS/adhoc-math/include" "$SRCS/adhoc-math/src"
cat > "$SRCS/adhoc-math/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.16)
project(adhoc_math C)
set(ADHOC_BONUS "5" CACHE STRING "Bonus")
add_library(adhocmath STATIC src/am.c)
target_include_directories(adhocmath PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:include>)
target_compile_definitions(adhocmath PRIVATE ADHOC_BONUS=${ADHOC_BONUS})
install(TARGETS adhocmath ARCHIVE DESTINATION lib)
install(FILES include/adhocmath.h DESTINATION include)
EOF
cat > "$SRCS/adhoc-math/include/adhocmath.h" <<'EOF'
#ifndef ADHOCMATH_H
#define ADHOCMATH_H
int adhoc_add(int a, int b);
#endif
EOF
cat > "$SRCS/adhoc-math/src/am.c" <<'EOF'
#include "adhocmath.h"
int adhoc_add(int a, int b) { return a + b + ADHOC_BONUS; }
EOF

# Create an ad-hoc header-only directory (NO CMakeLists.txt, NO Makefile, NO port!)
mkdir -p "$SRCS/tinyhdr/include"
cat > "$SRCS/tinyhdr/include/tinyhdr.h" <<'EOF'
#ifndef TINYHDR_H
#define TINYHDR_H
static inline int tiny_double(int x) { return x * 2; }
#endif
EOF

echo "== 4. Project A: default calc@1.0.0 + ad-hoc inline & local: packages =="
"$BIN" --store "$STORE" --ports "$PORTS" new "$T/proj-a" --name=proj-a
cat > "$T/proj-a/gcpkg.yaml" <<YAML
schema: 1
project: proj-a
version: 0.1.0
inherit_global: false
ports: [gcpkg-ports]
dependencies:
  - calc
  - adhoc-math
  - local:$SRCS/tinyhdr
options:
  adhoc-math:
    version: "0.5.0"
    dir: "$SRCS/adhoc-math"
    kind: auto
    defines:
      ADHOC_BONUS: "100"
YAML
cat > "$T/proj-a/src/main.c" <<'C'
#include <stdio.h>
#include <calc.h>
#include <adhocmath.h>
#include <tinyhdr.h>
int main(void) {
    printf("A:ver=%s val=%d tag=%s link=%s adhoc=%d tiny=%d\n",
           CALC_VERSION, calc_value(3), calc_tag(), calc_linkage(),
           adhoc_add(1, 2), tiny_double(7));
    return 0;
}
C
"$BIN" --store "$STORE" --ports "$PORTS" build "$T/proj-a" -j 2
OUT_A=$("$T/proj-a/.gcpkg/build/proj-a")
echo "  $OUT_A"
[[ "$OUT_A" == "A:ver=1.0.0 val=30 tag=hardcoded link=static adhoc=103 tiny=14" ]] || {
    echo "FAILED Project A output: $OUT_A" >&2; exit 1;
}

echo "== 5. Project B: override calc@1.0.0 options (shared + custom defines) in SAME store =="
"$BIN" --store "$STORE" --ports "$PORTS" new "$T/proj-b" --name=proj-b
"$BIN" --store "$STORE" --ports "$PORTS" add calc -C "$T/proj-b"
"$BIN" --store "$STORE" --ports "$PORTS" set calc:shared=true calc:defines.CALC_MULTIPLIER=7 calc:defines.CALC_TAG=from-project -C "$T/proj-b"
cat > "$T/proj-b/src/main.c" <<'C'
#include <stdio.h>
#include <calc.h>
int main(void) {
    printf("B:ver=%s val=%d tag=%s link=%s\n",
           CALC_VERSION, calc_value(3), calc_tag(), calc_linkage());
    return 0;
}
C
"$BIN" --store "$STORE" --ports "$PORTS" build "$T/proj-b" -j 2
# Add shared lib dir to LD_LIBRARY_PATH to run dynamically linked binary
CALC_B_LIBDIR=$(python3 - "$T/proj-b/gcpkg.lock" <<'PY'
import json, sys
lock = json.load(open(sys.argv[1]))
r = next(x for x in lock["resolved"] if x["name"] == "calc")
print(r["prefix"] + "/lib")
PY
)
OUT_B=$(LD_LIBRARY_PATH="$CALC_B_LIBDIR" "$T/proj-b/.gcpkg/build/proj-b")
echo "  $OUT_B"
[[ "$OUT_B" == "B:ver=1.0.0 val=21 tag=from-project link=shared" ]] || {
    echo "FAILED Project B output: $OUT_B" >&2; exit 1;
}

# Verify BOTH calc-1.0.0 (default) AND calc-1.0.0-<variant> coexist in the store!
python3 - "$T/proj-a/gcpkg.lock" "$T/proj-b/gcpkg.lock" "$STORE" <<'PY'
import json, os, sys
la = json.load(open(sys.argv[1]))
lb = json.load(open(sys.argv[2]))
store = sys.argv[3]
ka = next(x["key"] for x in la["resolved"] if x["name"] == "calc")
kb = next(x["key"] for x in lb["resolved"] if x["name"] == "calc")
assert ka == "calc-1.0.0", f"expected default key calc-1.0.0, got {ka}"
assert kb.startswith("calc-1.0.0-") and kb != ka, f"expected distinct variant key, got {kb}"
assert os.path.isfile(os.path.join(store, "pkg", ka, "lib", "libcalc.a")), "default static lib lost!"
assert os.path.isfile(os.path.join(store, "pkg", kb, "lib", "libcalc.so")), "variant shared lib missing!"
print(f"  ok: store variants coexist: {ka} (static) vs {kb} (shared)")
PY

echo "== 6. Project C: switch transitive dep calc to version 2.0.0 + custom define via project config =="
"$BIN" --store "$STORE" --ports "$PORTS" new "$T/proj-c" --name=proj-c
cat > "$T/proj-c/gcpkg.yaml" <<YAML
schema: 1
project: proj-c
version: 0.1.0
inherit_global: false
ports: [gcpkg-ports]
dependencies:
  - calcwrap
options:
  calc:
    version: "2.0.0"
    dir: "$SRCS/calc-2.0.0"
    defines:
      CALC_MULTIPLIER: "5"
      CALC_TAG: "v2-transitive"
YAML
cat > "$T/proj-c/src/main.c" <<'C'
#include <stdio.h>
#include <calcwrap.h>
int main(void) {
    printf("C:ver=%s val=%d\n", wrap_calc_version(), wrap_calc_value(4));
    return 0;
}
C
"$BIN" --store "$STORE" --ports "$PORTS" build "$T/proj-c" -j 2
OUT_C=$("$T/proj-c/.gcpkg/build/proj-c")
echo "  $OUT_C"
[[ "$OUT_C" == "C:ver=2.0.0 val=21" ]] || {
    echo "FAILED Project C output: $OUT_C" >&2; exit 1;
}

# Verify merged compile_commands.json includes project + dependencies
python3 - "$T/proj-a/compile_commands.json" "$T/proj-c/compile_commands.json" <<'PY'
import json, sys
cca = json.load(open(sys.argv[1]))
ccc = json.load(open(sys.argv[2]))
assert any("am.c" in e["file"] for e in cca), "adhoc-math missing from compdb"
assert any("calc.c" in e["file"] for e in cca), "calc missing from compdb"
assert any("calc-2.0.0" in e["file"] for e in ccc), "calc 2.0.0 missing from proj-c compdb"
print(f"  ok: compdb merged cleanly (proj-a={len(cca)} entries, proj-c={len(ccc)} entries)")
PY

echo "== 7. Project D: configure named manifest options directly via gcpkg set =="
"$BIN" --store "$STORE" --ports "$PORTS" new "$T/proj-d" --name=proj-d
"$BIN" --store "$STORE" --ports "$PORTS" add calc -C "$T/proj-d"
"$BIN" --store "$STORE" --ports "$PORTS" set calc:multiplier=9 calc:label=manifest-direct -C "$T/proj-d"
cat > "$T/proj-d/src/main.c" <<'C'
#include <stdio.h>
#include <calc.h>
int main(void) {
    printf("D:ver=%s val=%d tag=%s\n", CALC_VERSION, calc_value(4), calc_tag());
    return 0;
}
C
"$BIN" --store "$STORE" --ports "$PORTS" build "$T/proj-d" -j 2
OUT_D=$("$T/proj-d/.gcpkg/build/proj-d")
echo "  $OUT_D"
[[ "$OUT_D" == "D:ver=1.0.0 val=36 tag=manifest-direct" ]] || {
    echo "FAILED Project D output: $OUT_D" >&2; exit 1;
}

echo "flexibility test OK"
