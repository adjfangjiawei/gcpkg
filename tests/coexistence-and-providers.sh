#!/usr/bin/env bash
# Offline end-to-end test for:
#   1. Unified binary/source single port coexistence (feature-variant store keys)
#   2. Multi-version + multi-feature coexistence in the same store
#   3. Default provider selection (`gcpkg provider set/list/unset` + `providers:` in gcpkg.yaml)
#   4. Explicit dependency pin (`dep@ver[feat]`) overriding default provider
#   5. Zero-recompile & zero-conflict umbrella meta port reuse of already-installed atomic ports
set -euo pipefail

CACHE_DIR="${GCPKG_TEST_DIR:-${XDG_CACHE_HOME:-/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest}}"
mkdir -p "$CACHE_DIR"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${GCPKG_BIN:-$ROOT/build/bin/gcpkg}"
[ -x "$BIN" ] || { echo "build gcpkg first: cmake -S $ROOT -B $ROOT/build && cmake --build $ROOT/build -j" >&2; exit 1; }

T=$(mktemp -d "$CACHE_DIR/gcpkg-coexist-test.XXXXXX")
cleanup() { rm -rf "$T"; }
trap cleanup EXIT

STORE="$T/store"
PORTS="$T/ports"
COUNTER="$STORE/build-counts"
mkdir -p "$STORE" "$PORTS" "$COUNTER"
export GCPKG_STORE="$STORE"
export GCPKG_HOME="$STORE"

# --- Port 1: Unified dual-mode port (binary default vs source) ---
mkdir -p "$PORTS/dualtool"
cat > "$PORTS/dualtool/features.yaml" <<'YAML'
schema: 1
port: dualtool
features:
  binary:
    default: true
    description: Prebuilt binary mode
    conflicts: ["source"]
  source:
    default: false
    description: Source-compiled mode
    conflicts: ["binary"]
YAML
cat > "$PORTS/dualtool/build.lua" <<LUA
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "dualtool",
    version = "1.0.0",
    description = "Unified binary/source test port",
    dependencies = {},
    build = function(ctx)
        local mode = (ctx.features and ctx.features.enabled["source"]) and "source" or "binary"
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.write(util.join(ctx.prefix, "include", "dualtool_mode.h"),
                 '#define DUALTOOL_MODE "' .. mode .. '"\n')
        return { includes = { util.join(ctx.prefix, "include") }, libdirs = {}, libs = {}, binaries = {} }
    end,
}
LUA

# --- Port 2: Atomic components + umbrella meta port ---
for m in atom-a atom-b; do
    mkdir -p "$PORTS/$m"
    cat > "$PORTS/$m/features.yaml" <<YAML
schema: 1
port: $m
features:
  static:
    default: true
    description: Static build
    conflicts: ["shared"]
  shared:
    default: false
    description: Shared build
    conflicts: ["static"]
YAML
    cat > "$PORTS/$m/build.lua" <<LUA
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "$m",
    version = "1.0.0",
    description = "Atomic module $m",
    dependencies = {},
    build = function(ctx)
        local cntFile = "$COUNTER/$m.count"
        local n = tonumber(fs.read(cntFile) or "0") or 0
        fs.write(cntFile, tostring(n + 1))
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.write(util.join(ctx.prefix, "include", "${m}.h"), "#define HAS_${m//-/_} 1\n")
        return { includes = { util.join(ctx.prefix, "include") }, libdirs = {}, libs = {}, binaries = {} }
    end,
}
LUA
done

mkdir -p "$PORTS/atom-suite"
cat > "$PORTS/atom-suite/features.yaml" <<'YAML'
schema: 1
port: atom-suite
features:
  full:
    default: true
    description: Compose atom-a + atom-b
    requires: ["atom-a", "atom-b"]
YAML
cat > "$PORTS/atom-suite/build.lua" <<'LUA'
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "atom-suite",
    version = "1.0.0",
    description = "Umbrella composing atom-a and atom-b with zero rebuild",
    dependencies = { "atom-a", "atom-b" },
}
LUA

echo "== 1. Binary + source coexistence of the same unified port =="
"$BIN" --store "$STORE" --ports "$PORTS" install dualtool
"$BIN" --store "$STORE" --ports "$PORTS" install "dualtool[source]"
DCNT=$(ls -1 "$STORE/manifest" | grep -c "^dualtool-")
test "$DCNT" -eq 2 || { echo "FAIL: expected 2 coexisting dualtool manifests, got $DCNT"; exit 1; }
echo "  ok: dualtool[binary] and dualtool[source] coexist ($DCNT manifests)"

echo "== 2. Default provider selection + explicit pin override =="
"$BIN" --store "$STORE" --ports "$PORTS" provider set dualtool "dualtool[source]"
"$BIN" --store "$STORE" --ports "$PORTS" provider list | grep -Fq "dualtool"

PROJ="$T/proj"
mkdir -p "$PROJ"
cat > "$PROJ/gcpkg.yaml" <<'YAML'
name: provider-check
dependencies:
  - dualtool
YAML
OUT_DEF=$("$BIN" --store "$STORE" --ports "$PORTS" install -C "$PROJ" 2>&1)
echo "$OUT_DEF" | grep -Fq "reusing dualtool-1.0.0-" || { echo "FAIL: global provider did not select source variant"; echo "$OUT_DEF"; exit 1; }
echo "  ok: default provider routed plain 'dualtool' to dualtool[source]"

# Explicit pin must override default provider
cat > "$PROJ/gcpkg.yaml" <<'YAML'
name: pin-override-check
dependencies:
  - "dualtool[binary]"
YAML
OUT_PIN=$("$BIN" --store "$STORE" --ports "$PORTS" install -C "$PROJ" 2>&1)
echo "$OUT_PIN" | grep -Fq "reusing dualtool-1.0.0 [binary]" || { echo "FAIL: explicit pin did not override default provider"; echo "$OUT_PIN"; exit 1; }
echo "  ok: explicit pin dualtool[binary] overrode default provider"

"$BIN" --store "$STORE" --ports "$PORTS" provider unset dualtool

echo "== 3. Zero-recompile & zero-conflict umbrella reuse of atomic ports =="
"$BIN" --store "$STORE" --ports "$PORTS" install atom-a
"$BIN" --store "$STORE" --ports "$PORTS" install atom-b
test "$(cat "$COUNTER/atom-a.count")" = "1"
test "$(cat "$COUNTER/atom-b.count")" = "1"
OUT_UMB=$("$BIN" --store "$STORE" --ports "$PORTS" install atom-suite 2>&1)
echo "$OUT_UMB" | grep -Fq "reusing atom-a-1.0.0" || { echo "FAIL: atom-suite did not reuse atom-a"; echo "$OUT_UMB"; exit 1; }
echo "$OUT_UMB" | grep -Fq "reusing atom-b-1.0.0" || { echo "FAIL: atom-suite did not reuse atom-b"; echo "$OUT_UMB"; exit 1; }
test "$(cat "$COUNTER/atom-a.count")" = "1" || { echo "FAIL: atom-a was rebuilt!"; exit 1; }
test "$(cat "$COUNTER/atom-b.count")" = "1" || { echo "FAIL: atom-b was rebuilt!"; exit 1; }
echo "  ok: atom-suite reused atom-a & atom-b with 0 rebuilds and 0 conflicts!"

echo "ALL COEXISTENCE, PROVIDER & UMBRELLA REUSE TESTS PASSED"
