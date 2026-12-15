#!/usr/bin/env python3
"""
AC-003 Live Compiled C++20 & Native `.so` Plugin ABI Verification Suite
(`tests/test_ac003_native_plugins.py`).

Compiles REAL native C shared libraries (`.so`) via `gcc -shared -fPIC` and loads them
into the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`) to prove
every single contract of AC-003 (Red Line 1 / #34 / #70 / #75②):
  1. Static checks: 0 `RTLD_GLOBAL` occurrences across Source/, lua/, plugins/;
     `RTLD_NOW | RTLD_LOCAL` + `LoadLibraryW` present; PluginABI.h v1.2 append-only.
  2. Old-minor v1.0 `.so` backward compatibility on v1.2 host + zero `liblua` linkage
     + `gcpkg_vtable` exemption from `lua_version_num`.
  3. Full v1.2 `gcpkg_vtable` `.so`: `abi_major == 1`, `abi_minor == 2`, `struct_size`,
     `host_ctx` field present, `is_interrupted()`, automatic `<sym>_health` & `<sym>_shutdown`.
  4. `gcpkg_rpc_v1` language-agnostic binary-frame `.so` (zero Lua headers, zero `liblua`):
     256-byte full-spectrum binary payload (`0x00..0xFF`) round-trip BOTH `in_process` AND
     isolated `subprocess` (`gcpkg _plugin-host` over dedicated `pipe_ctrl` despite noisy
     C `stdout`), plus `health()` and `shutdown()` lifecycle hooks.
  5. `RTLD_NOW | RTLD_LOCAL` symbol isolation: two `.so` binaries exporting the same global
     C symbol name resolve their own definitions (111 vs 222) with zero cross-pollution.
  6. Subprocess crash fault isolation: deliberate `SIGSEGV` in child `_plugin-host` raises
     `E_PLUGIN_SUBPROCESS_CRASHED` without killing main coordinator, and next call auto-restarts.
  7. Negative ABI, path containment (`E_SANDBOX_VIOLATION` on `../`, abs, and symlink escape),
     SHA-256 tamper (`E_ARTIFACT_CONTENT_CONFLICT`), and real worker-VM `E_PLUGIN_NOT_THREAD_SAFE`.
"""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run_sh(script: str) -> subprocess.CompletedProcess:
    is_win = (os.name == "nt")
    payload = script.replace("\r\n", "\n").encode("utf-8")
    cmd = ["wsl", "bash", "-s"] if is_win else ["bash", "-s"]
    p = subprocess.run(cmd, input=payload, capture_output=True, timeout=120)
    return subprocess.CompletedProcess(
        p.args, p.returncode,
        p.stdout.decode("utf-8", errors="replace"),
        p.stderr.decode("utf-8", errors="replace"),
    )


def static_checks() -> None:
    rtld_global_hits = []
    for sub in ("Source", "lua", "plugins"):
        base = ROOT / sub
        if not base.exists():
            continue
        for p in base.rglob("*"):
            if p.is_file() and p.suffix in {".h", ".hpp", ".c", ".cpp", ".lua"}:
                txt = p.read_text(encoding="utf-8", errors="replace")
                if "RTLD_GLOBAL" in txt:
                    rtld_global_hits.append(p.relative_to(ROOT).as_posix())
    if rtld_global_hits:
        print(f"FAIL: RTLD_GLOBAL found in: {rtld_global_hits}")
        sys.exit(1)
    print("[OK] Static check 1: 0 `RTLD_GLOBAL` occurrences across Source/, lua/, plugins/")

    eng = (ROOT / "Source/Core/Engine.cpp").read_text(encoding="utf-8", errors="replace")
    assert "RTLD_NOW | RTLD_LOCAL" in eng, "Engine.cpp missing RTLD_NOW | RTLD_LOCAL"
    assert "LoadLibraryW" in eng, "Engine.cpp missing LoadLibraryW"
    print("[OK] Static check 2: Engine.cpp enforces `dlopen(RTLD_NOW | RTLD_LOCAL)` and `LoadLibraryW`")

    abi_h = (ROOT / "Source/Core/PluginABI.h").read_text(encoding="utf-8", errors="replace")
    for token in (
        "GCPKG_PLUGIN_ABI_MAJOR 1u",
        "GCPKG_PLUGIN_ABI_MINOR 2u",
        "void* host_ctx;",
        "int (*is_interrupted)(void);",
        "gcpkg_plugin_shutdown_fn",
        "gcpkg_plugin_health_fn",
        "gcpkg_rpc_host_t",
        "gcpkg_rpc_invoke_fn",
    ):
        assert token in abi_h, f"PluginABI.h missing required token: {token}"
    print("[OK] Static check 3: PluginABI.h v1.2 append-only layout verified")


def main() -> None:
    static_checks()

    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)

    chk = run_sh(f"test -x {bin_path} && command -v gcc >/dev/null 2>&1 && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled gcpkg binary or gcc not available in this environment")
        return

    shell_script = r"""
set -euo pipefail
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac003-test"
rm -rf "$WORK"
mkdir -p "$WORK/share/lua" "$WORK/share/include" \
         "$WORK/slot_v10/lib" "$WORK/slot_v12/lib" "$WORK/slot_rpc/lib" \
         "$WORK/slot_iso/lib" "$WORK/slot_crash/lib" "$WORK/outside"

cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"
cp "__REPO_WSL__/Source/Core/PluginABI.h" "$WORK/share/include/PluginABI.h"

# --- 1. Compile frozen v1.0 old-minor plugin (NO PluginABI.h v1.2, NO liblua!) ---
cat > "$WORK/old_v10.c" <<'EOF'
#include <stddef.h>
#include <stdint.h>

typedef struct lua_State gcpkg_lua_state;
typedef int (*gcpkg_lua_cfunction)(gcpkg_lua_state* L);

/* Frozen v1.0 layout ONLY (smaller struct_size than v1.2 host!) */
typedef struct gcpkg_plugin_api_v10 {
    uint32_t abi_version;
    uint32_t struct_size;
    int32_t lua_version_num;
    uint32_t abi_minor;
    int (*gettop)(gcpkg_lua_state* L);
    void (*settop)(gcpkg_lua_state* L, int idx);
    int (*type)(gcpkg_lua_state* L, int idx);
    void (*pushnil)(gcpkg_lua_state* L);
    void (*pushboolean)(gcpkg_lua_state* L, int b);
    void (*pushinteger)(gcpkg_lua_state* L, int64_t n);
    void (*pushnumber)(gcpkg_lua_state* L, double n);
    void (*pushlstring)(gcpkg_lua_state* L, const char* s, size_t len);
    void (*pushstring)(gcpkg_lua_state* L, const char* s);
    void (*pushcclosure)(gcpkg_lua_state* L, gcpkg_lua_cfunction fn, int n);
    void (*createtable)(gcpkg_lua_state* L, int narr, int nrec);
    void (*setfield)(gcpkg_lua_state* L, int idx, const char* k);
    void (*getfield)(gcpkg_lua_state* L, int idx, const char* k);
    void (*rawseti)(gcpkg_lua_state* L, int idx, int64_t n);
    void (*rawgeti)(gcpkg_lua_state* L, int idx, int64_t n);
    int (*toboolean)(gcpkg_lua_state* L, int idx);
    int64_t (*tointeger)(gcpkg_lua_state* L, int idx);
    double (*tonumber)(gcpkg_lua_state* L, int idx);
    const char* (*tolstring)(gcpkg_lua_state* L, int idx, size_t* len);
    const char* (*checklstring)(gcpkg_lua_state* L, int arg, size_t* len);
    int64_t (*checkinteger)(gcpkg_lua_state* L, int arg);
    double (*checknumber)(gcpkg_lua_state* L, int arg);
    int (*raise_error)(gcpkg_lua_state* L, const char* msg);
} gcpkg_plugin_api_v10_t;

static const gcpkg_plugin_api_v10_t* g_v10 = NULL;

static int fn_add(gcpkg_lua_state* L) {
    int64_t a = g_v10->checkinteger(L, 1);
    int64_t b = g_v10->checkinteger(L, 2);
    g_v10->pushinteger(L, a + b);
    return 1;
}

static int fn_meta(gcpkg_lua_state* L) {
    g_v10->createtable(L, 0, 4);
    g_v10->pushinteger(L, (int64_t)g_v10->abi_version);
    g_v10->setfield(L, -2, "host_major");
    g_v10->pushinteger(L, (int64_t)g_v10->abi_minor);
    g_v10->setfield(L, -2, "host_minor");
    g_v10->pushinteger(L, (int64_t)g_v10->struct_size);
    g_v10->setfield(L, -2, "host_struct_size");
    g_v10->pushinteger(L, (int64_t)sizeof(gcpkg_plugin_api_v10_t));
    g_v10->setfield(L, -2, "v10_struct_size");
    return 1;
}

__attribute__((visibility("default")))
int gcpkg_old_v10_open(const gcpkg_plugin_api_v10_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != 1u || api->struct_size < sizeof(gcpkg_plugin_api_v10_t)) {
        return 0;
    }
    g_v10 = api;
    api->createtable(L, 0, 2);
    api->pushcclosure(L, fn_add, 0);
    api->setfield(L, -2, "add");
    api->pushcclosure(L, fn_meta, 0);
    api->setfield(L, -2, "meta");
    return 1;
}
EOF
gcc -shared -fPIC -O2 -Wall -Werror "$WORK/old_v10.c" -o "$WORK/slot_v10/lib/libold_v10.so"

# --- 2. Compile full v1.2 gcpkg_vtable plugin using real Source/Core/PluginABI.h ---
cat > "$WORK/v12_vtable.c" <<'EOF'
#include "PluginABI.h"
#include <stddef.h>
#include <stdio.h>

static const gcpkg_plugin_api_t* g_api = NULL;
static int g_healthy = 77;

static int fn_info(gcpkg_lua_state* L) {
    g_api->createtable(L, 0, 6);
    g_api->pushinteger(L, (int64_t)g_api->abi_version);
    g_api->setfield(L, -2, "abi_major");
    g_api->pushinteger(L, (int64_t)g_api->abi_minor);
    g_api->setfield(L, -2, "abi_minor");
    g_api->pushinteger(L, (int64_t)g_api->struct_size);
    g_api->setfield(L, -2, "struct_size");
    g_api->pushinteger(L, (int64_t)(g_api->is_interrupted ? g_api->is_interrupted() : -1));
    g_api->setfield(L, -2, "interrupted");
    int has_host_ctx = (g_api->struct_size >= offsetof(gcpkg_plugin_api_t, host_ctx) + sizeof(g_api->host_ctx)) ? 1 : 0;
    g_api->pushboolean(L, has_host_ctx);
    g_api->setfield(L, -2, "has_host_ctx");
    g_api->pushboolean(L, g_api->host_ctx == NULL ? 1 : 0);
    g_api->setfield(L, -2, "host_ctx_is_null");
    return 1;
}

__attribute__((visibility("default")))
int gcpkg_v12_open_health(void) {
    return g_healthy;
}

__attribute__((visibility("default")))
void gcpkg_v12_open_shutdown(void) {
    g_healthy = 0;
}

__attribute__((visibility("default")))
int gcpkg_v12_open(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR || api->abi_minor < 2u) {
        return 0;
    }
    g_api = api;
    api->createtable(L, 0, 1);
    api->pushcclosure(L, fn_info, 0);
    api->setfield(L, -2, "info");
    return 1;
}
EOF
gcc -shared -fPIC -O2 -Wall -Werror -I"__REPO_WSL__/Source/Core" "$WORK/v12_vtable.c" -o "$WORK/slot_v12/lib/libv12_vtable.so"

# --- 3. Compile gcpkg_rpc_v1 language-agnostic binary-frame plugin (ZERO Lua headers!) ---
cat > "$WORK/rpc_v1.c" <<'EOF'
#include "PluginABI.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int g_rpc_healthy = 1;
static char g_marker_path[512] = "";

__attribute__((visibility("default")))
int gcpkg_rpc_entry_health(void) {
    return g_rpc_healthy;
}

__attribute__((visibility("default")))
void gcpkg_rpc_entry_shutdown(void) {
    g_rpc_healthy = 0;
    if (g_marker_path[0] != '\0') {
        FILE* f = fopen(g_marker_path, "wb");
        if (f) {
            fputs("shutdown-ok", f);
            fclose(f);
        }
    }
}

__attribute__((visibility("default")))
int gcpkg_rpc_entry(
    const gcpkg_rpc_host_t* host,
    const char* method,
    gcpkg_rpc_buf_t meta_json,
    gcpkg_rpc_buf_t payload,
    gcpkg_rpc_response_t* out_resp)
{
    /* Deliberately write noise to stdout to prove pipe_ctrl isolates RPC framing! */
    fputs("NOISY_NATIVE_C_STDOUT_LINE_1\nNOISY_NATIVE_C_STDOUT_LINE_2\n", stdout);
    fflush(stdout);

    if (!host || host->rpc_version != 1u || !host->alloc) {
        return -1;
    }
    if (strcmp(method, "set_marker") == 0) {
        size_t n = payload.len < sizeof(g_marker_path) - 1 ? payload.len : sizeof(g_marker_path) - 1;
        memcpy(g_marker_path, payload.data, n);
        g_marker_path[n] = '\0';
        const char* m = "{\"marker\":\"set\"}";
        out_resp->meta_len = strlen(m);
        out_resp->meta_json = (char*)host->alloc(out_resp->meta_len);
        memcpy(out_resp->meta_json, m, out_resp->meta_len);
        out_resp->status = 0;
        return 0;
    }
    if (strcmp(method, "xor_bytes") == 0) {
        char* buf = (char*)host->alloc(payload.len > 0 ? payload.len : 1);
        for (size_t i = 0; i < payload.len; ++i) {
            buf[i] = (char)(((unsigned char)payload.data[i]) ^ 0x5Au);
        }
        out_resp->payload = buf;
        out_resp->payload_len = payload.len;
        char metaBuf[256];
        int mn = snprintf(metaBuf, sizeof(metaBuf),
            "{\"method\":\"xor_bytes\",\"in_len\":%zu,\"rpc_ver\":%u,\"has_host_ctx\":%d,\"interrupted\":%d}",
            payload.len,
            host->rpc_version,
            (host->struct_size >= offsetof(gcpkg_rpc_host_t, host_ctx) + sizeof(host->host_ctx)) ? 1 : 0,
            host->is_interrupted ? host->is_interrupted() : -1);
        out_resp->meta_len = (size_t)mn;
        out_resp->meta_json = (char*)host->alloc(out_resp->meta_len);
        memcpy(out_resp->meta_json, metaBuf, out_resp->meta_len);
        out_resp->status = 0;
        return 0;
    }
    (void)meta_json;
    out_resp->status = -2;
    return -2;
}
EOF
gcc -shared -fPIC -O2 -Wall -Werror -I"__REPO_WSL__/Source/Core" "$WORK/rpc_v1.c" -o "$WORK/slot_rpc/lib/librpc_v1.so"

# --- 4. Compile two plugins exporting the SAME global C symbol to verify RTLD_LOCAL isolation ---
cat > "$WORK/iso_a.c" <<'EOF'
#include "PluginABI.h"
static const gcpkg_plugin_api_t* g_api = NULL;
__attribute__((visibility("default"))) int gcpkg_shared_symbol_probe(void) { return 111; }
static int fn_probe(gcpkg_lua_state* L) {
    g_api->pushinteger(L, gcpkg_shared_symbol_probe());
    return 1;
}
__attribute__((visibility("default")))
int gcpkg_iso_a_open(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    g_api = api;
    api->createtable(L, 0, 1);
    api->pushcclosure(L, fn_probe, 0);
    api->setfield(L, -2, "probe");
    return 1;
}
EOF
cat > "$WORK/iso_b.c" <<'EOF'
#include "PluginABI.h"
static const gcpkg_plugin_api_t* g_api = NULL;
__attribute__((visibility("default"))) int gcpkg_shared_symbol_probe(void) { return 222; }
static int fn_probe(gcpkg_lua_state* L) {
    g_api->pushinteger(L, gcpkg_shared_symbol_probe());
    return 1;
}
__attribute__((visibility("default")))
int gcpkg_iso_b_open(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    g_api = api;
    api->createtable(L, 0, 1);
    api->pushcclosure(L, fn_probe, 0);
    api->setfield(L, -2, "probe");
    return 1;
}
EOF
gcc -shared -fPIC -O2 -Wall -Werror -I"__REPO_WSL__/Source/Core" "$WORK/iso_a.c" -o "$WORK/slot_iso/lib/libiso_a.so"
gcc -shared -fPIC -O2 -Wall -Werror -I"__REPO_WSL__/Source/Core" "$WORK/iso_b.c" -o "$WORK/slot_iso/lib/libiso_b.so"

# --- 5. Compile crashing RPC plugin (triggers real SIGSEGV on method == "segfault") ---
cat > "$WORK/crash_rpc.c" <<'EOF'
#include "PluginABI.h"
#include <string.h>

__attribute__((visibility("default")))
int gcpkg_crash_entry(
    const gcpkg_rpc_host_t* host,
    const char* method,
    gcpkg_rpc_buf_t meta_json,
    gcpkg_rpc_buf_t payload,
    gcpkg_rpc_response_t* out_resp)
{
    (void)meta_json;
    (void)payload;
    if (strcmp(method, "segfault") == 0) {
        volatile int* p = (volatile int*)0;
        *p = 42;
    }
    const char* pong = "pong";
    out_resp->payload = (char*)host->alloc(4);
    memcpy(out_resp->payload, pong, 4);
    out_resp->payload_len = 4;
    out_resp->status = 0;
    return 0;
}
EOF
gcc -shared -fPIC -O2 -Wall -Werror -I"__REPO_WSL__/Source/Core" "$WORK/crash_rpc.c" -o "$WORK/slot_crash/lib/libcrash_rpc.so"

# Verify NONE of the vtable/rpc `.so` binaries link against liblua!
for so in "$WORK/slot_v10/lib/libold_v10.so" "$WORK/slot_v12/lib/libv12_vtable.so" "$WORK/slot_rpc/lib/librpc_v1.so"; do
    if ldd "$so" | grep -qi "liblua"; then
        echo "FAIL: $so illegally links against liblua!"
        ldd "$so"
        exit 1
    fi
done
echo "[OK] ldd check: 0 native vtable/rpc_v1 .so plugins link against liblua"

# Create symlink escaping slot_v12 for path-containment test
cp "$WORK/slot_v12/lib/libv12_vtable.so" "$WORK/outside/escaped.so"
ln -s "$WORK/outside/escaped.so" "$WORK/slot_v12/lib/symlink_escape.so"

# --- 6. Worker module for real C++20 parallel_map worker VM thread_safe test ---
cat > "$WORK/share/lua/ac003_worker.lua" <<'WORKEOF'
local M = {}
function M.try_unsafe_load(item)
    local plugins = require("gcpkg.plugins")
    local ok, err = pcall(plugins.load_from_manifest, nil, {
        key = "test-worker-unsafe-0008",
        name = "unsafe-inproc",
        prefix = item.prefix,
        permissions = { isolation = "in_process" },
        native_plugin = {
            rel_path = "lib/libv12_vtable.so",
            symbol = "gcpkg_v12_open",
            abi_mode = "gcpkg_vtable",
            abi_major = 1,
            abi_minor = 2,
            isolation = "in_process",
            thread_safe = false,
            sha256 = item.sha256,
        },
    })
    return {
        is_worker = (_G.GCPKG_WORKER_VM == true),
        ok = ok,
        err = tostring(err),
    }
end
return M
WORKEOF

# --- 7. Main Lua test driver (delegates `_plugin-host` to real cli.main!) ---
cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}

function M.run(argv)
    if argv and argv[1] == "_plugin-host" then
        local plugins = require("gcpkg.plugins")
        return plugins.run_subprocess_host(argv[2], argv[3], argv[4])
    end

    local plugins = require("gcpkg.plugins")
    local fs = require("gcpkg.fs")
    local json = require("gcpkg.json")
    local sys = gcpkg.sys
    local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac003-test"

    local pass, fail = 0, 0
    local function check(name, cond, detail)
        if cond then
            pass = pass + 1
            print("  [PASS] " .. name)
        else
            fail = fail + 1
            print("  [FAIL] " .. name .. (detail and (" :: " .. tostring(detail)) or ""))
        end
    end

    -- A. Runtime PluginABI metadata check
    local rt = plugins.runtime()
    check("runtime ABI reports v1.2 + struct_size + rpc_struct_size + plugin_include_dir",
        rt.abi_major == 1 and rt.abi_minor == 2
        and type(rt.struct_size) == "number" and rt.struct_size > 0
        and type(rt.rpc_struct_size) == "number" and rt.rpc_struct_size > 0
        and type(rt.plugin_include_dir) == "string" and #rt.plugin_include_dir > 0,
        json.encode(rt))

    -- B. Test 1: Old-minor v1.0 .so backward compatibility + lua_version_num exemption
    local v10So = WORK .. "/slot_v10/lib/libold_v10.so"
    local v10Manifest = {
        key = "test-v10-plugin-0001",
        name = "old-v10",
        prefix = WORK .. "/slot_v10",
        permissions = { isolation = "in_process" },
        native_plugin = {
            rel_path = "lib/libold_v10.so",
            symbol = "gcpkg_old_v10_open",
            abi_mode = "gcpkg_vtable",
            abi_major = 1,
            abi_minor = 0,
            lua_version_num = 501, -- deliberately mismatched: gcpkg_vtable MUST be exempt!
            isolation = "in_process",
            thread_safe = true,
            sha256 = fs.sha256_file(v10So),
        },
    }
    local v10Mod = plugins.load_from_manifest(nil, v10Manifest)
    local sum = v10Mod.add(20, 22)
    local v10Meta = v10Mod.meta()
    check("old-minor v1.0 .so loads on v1.2 host (exempt from lua_version_num=501) and computes 20+22=42",
        sum == 42 and v10Meta.host_major == 1 and v10Meta.host_minor == 2
        and v10Meta.host_struct_size > v10Meta.v10_struct_size,
        "sum=" .. tostring(sum) .. " meta=" .. json.encode(v10Meta))

    -- C. Test 2: Full v1.2 gcpkg_vtable .so (host_ctx, is_interrupted, _health, _shutdown)
    local v12So = WORK .. "/slot_v12/lib/libv12_vtable.so"
    local v12Sha = fs.sha256_file(v12So)
    local v12Manifest = {
        key = "test-v12-plugin-0002",
        name = "v12-vtable",
        prefix = WORK .. "/slot_v12",
        permissions = { isolation = "in_process" },
        native_plugin = {
            rel_path = "lib/libv12_vtable.so",
            symbol = "gcpkg_v12_open",
            abi_mode = "gcpkg_vtable",
            abi_major = 1,
            abi_minor = 2,
            struct_size = rt.struct_size,
            isolation = "in_process",
            thread_safe = true,
            sha256 = v12Sha,
        },
    }
    local v12Mod = plugins.load_from_manifest(nil, v12Manifest)
    local info = v12Mod.info()
    check("v1.2 gcpkg_vtable sees abi 1.2, exact struct_size, host_ctx field, is_interrupted==0",
        info.abi_major == 1 and info.abi_minor == 2 and info.struct_size == rt.struct_size
        and info.interrupted == 0 and info.has_host_ctx == true and info.host_ctx_is_null == true,
        json.encode(info))
    local h1 = v12Mod.health()
    v12Mod.shutdown()
    local h2 = v12Mod.health()
    check("v1.2 gcpkg_vtable auto-discovered <sym>_health & <sym>_shutdown lifecycle hooks",
        h1 == 77 and h2 == 0, "h1=" .. tostring(h1) .. " h2=" .. tostring(h2))

    -- Build full 256-byte binary test frame (every byte 0x00..0xFF including NUL, LF, CR, quotes, high bytes)
    local allBytesTbl, expectXorTbl = {}, {}
    for b = 0, 255 do
        allBytesTbl[#allBytesTbl + 1] = string.char(b)
        expectXorTbl[#expectXorTbl + 1] = string.char(b ~ 0x5A)
    end
    local binFrame = table.concat(allBytesTbl)
    local expectXor = table.concat(expectXorTbl)

    -- D. Test 3A: gcpkg_rpc_v1 in-process binary round-trip + health + shutdown
    local rpcSo = WORK .. "/slot_rpc/lib/librpc_v1.so"
    local rpcSha = fs.sha256_file(rpcSo)
    local rpcInProcManifest = {
        key = "test-rpc-inproc-0003a",
        name = "rpc-inproc",
        prefix = WORK .. "/slot_rpc",
        permissions = { isolation = "in_process" },
        native_plugin = {
            rel_path = "lib/librpc_v1.so",
            symbol = "gcpkg_rpc_entry",
            abi_mode = "gcpkg_rpc_v1",
            abi_major = 1,
            abi_minor = 2,
            rpc_struct_size = rt.rpc_struct_size,
            isolation = "in_process",
            thread_safe = true,
            sha256 = rpcSha,
        },
    }
    local rpcIn = plugins.load_from_manifest(nil, rpcInProcManifest)
    local stIn, metaIn, outIn = rpcIn.invoke("xor_bytes", '{"req":1}', binFrame)
    local metaInTbl = json.decode(metaIn)
    check("gcpkg_rpc_v1 in_process: 256-byte binary frame (0x00..0xFF) exact round-trip + host_ctx",
        stIn == 0 and #outIn == 256 and outIn == expectXor
        and metaInTbl.in_len == 256 and metaInTbl.rpc_ver == 1 and metaInTbl.has_host_ctx == 1
        and rpcIn.health() == 1,
        "st=" .. tostring(stIn) .. " outLen=" .. tostring(#outIn) .. " meta=" .. tostring(metaIn))

    -- E. Test 3B: gcpkg_rpc_v1 isolated SUBPROCESS via real `gcpkg _plugin-host` & `pipe_ctrl`
    local markerFile = WORK .. "/rpc_subproc_shutdown.marker"
    local rpcSubManifest = {
        key = "test-rpc-subproc-0003b",
        name = "rpc-subproc",
        prefix = WORK .. "/slot_rpc",
        permissions = { isolation = "subprocess" },
        native_plugin = {
            rel_path = "lib/librpc_v1.so",
            symbol = "gcpkg_rpc_entry",
            abi_mode = "gcpkg_rpc_v1",
            abi_major = 1,
            abi_minor = 2,
            rpc_struct_size = rt.rpc_struct_size,
            isolation = "subprocess",
            thread_safe = false,
            sha256 = rpcSha,
        },
    }
    local rpcSub = plugins.load_from_manifest(nil, rpcSubManifest)
    local stM = rpcSub.invoke("set_marker", {}, markerFile)
    local stSub, metaSub, outSub = rpcSub.invoke("xor_bytes", { req = 2 }, binFrame)
    local metaSubTbl = json.decode(metaSub)
    local subHealth = rpcSub.health()
    rpcSub.shutdown()
    local markerContent = fs.read(markerFile)
    check("gcpkg_rpc_v1 subprocess (_plugin-host + pipe_ctrl): 256-byte binary frame survives noisy stdout + health/shutdown",
        stM == 0 and stSub == 0 and #outSub == 256 and outSub == expectXor
        and metaSubTbl.in_len == 256 and metaSubTbl.has_host_ctx == 1
        and subHealth == 1 and markerContent == "shutdown-ok",
        "stSub=" .. tostring(stSub) .. " outLen=" .. tostring(#outSub) .. " health=" .. tostring(subHealth) .. " marker=" .. tostring(markerContent))

    -- F. Test 4: RTLD_NOW | RTLD_LOCAL symbol isolation (two .so exporting same symbol name)
    local isoA = sys.load_plugin(WORK .. "/slot_iso/lib/libiso_a.so", "gcpkg_iso_a_open", "gcpkg_vtable")
    local isoB = sys.load_plugin(WORK .. "/slot_iso/lib/libiso_b.so", "gcpkg_iso_b_open", "gcpkg_vtable")
    local valA, valB = isoA.probe(), isoB.probe()
    check("RTLD_NOW | RTLD_LOCAL symbol isolation: libiso_a returns 111 & libiso_b returns 222",
        valA == 111 and valB == 222, "valA=" .. tostring(valA) .. " valB=" .. tostring(valB))

    -- G. Test 5: Subprocess crash fault isolation (SIGSEGV -> E_PLUGIN_SUBPROCESS_CRASHED + auto-restart)
    local crashSo = WORK .. "/slot_crash/lib/libcrash_rpc.so"
    local crashManifest = {
        key = "test-crash-subproc-0005",
        name = "crash-rpc",
        prefix = WORK .. "/slot_crash",
        permissions = { isolation = "subprocess" },
        native_plugin = {
            rel_path = "lib/libcrash_rpc.so",
            symbol = "gcpkg_crash_entry",
            abi_mode = "gcpkg_rpc_v1",
            abi_major = 1,
            abi_minor = 2,
            isolation = "subprocess",
            sha256 = fs.sha256_file(crashSo),
        },
    }
    local crashProxy = plugins.load_from_manifest(nil, crashManifest)
    local stP1, _, outP1 = crashProxy.invoke("ping", {}, "")
    local okSeg, errSeg = pcall(crashProxy.invoke, "segfault", {}, "")
    local stP2, _, outP2 = crashProxy.invoke("ping", {}, "")
    crashProxy.stop()
    check("subprocess SIGSEGV raises E_PLUGIN_SUBPROCESS_CRASHED without killing host & auto-restarts",
        stP1 == 0 and outP1 == "pong"
        and (not okSeg) and tostring(errSeg):find("E_PLUGIN_SUBPROCESS_CRASHED", 1, true) ~= nil
        and stP2 == 0 and outP2 == "pong",
        "p1=" .. tostring(outP1) .. " errSeg=" .. tostring(errSeg) .. " p2=" .. tostring(outP2))

    -- H. Test 6: Negative ABI gates
    check("check_plugin_abi rejects major mismatch (v2.0)",
        not plugins.check_plugin_abi({ abi_mode = "gcpkg_vtable", abi_major = 2, abi_minor = 0 }).compatible)
    check("check_plugin_abi rejects newer minor (v1.99)",
        not plugins.check_plugin_abi({ abi_mode = "gcpkg_vtable", abi_major = 1, abi_minor = 99 }).compatible)
    check("check_plugin_abi rejects negative minor (v1.-1)",
        not plugins.check_plugin_abi({ abi_mode = "gcpkg_vtable", abi_major = 1, abi_minor = -1 }).compatible)
    check("check_plugin_abi rejects oversized struct_size",
        not plugins.check_plugin_abi({ abi_mode = "gcpkg_vtable", abi_major = 1, abi_minor = 2, struct_size = rt.struct_size + 8 }).compatible)
    check("check_plugin_abi rejects oversized rpc_struct_size",
        not plugins.check_plugin_abi({ abi_mode = "gcpkg_rpc_v1", abi_major = 1, abi_minor = 2, rpc_struct_size = rt.rpc_struct_size + 8 }).compatible)
    check("check_plugin_abi rejects lua_capi with mismatched lua_version_num",
        not plugins.check_plugin_abi({ abi_mode = "lua_capi", abi_major = 1, abi_minor = 0, lua_version_num = 501 }).compatible)
    check("check_plugin_abi accepts gcpkg_rpc_v1 with mismatched lua_version_num (exempt!)",
        plugins.check_plugin_abi({ abi_mode = "gcpkg_rpc_v1", abi_major = 1, abi_minor = 0, lua_version_num = 501 }).compatible)

    -- I. Test 7: Path containment (E_SANDBOX_VIOLATION) + SHA-256 tamper + real worker VM thread_safe guard
    local okEsc1, errEsc1 = pcall(plugins.resolve_binary_path, {
        prefix = WORK .. "/slot_v12",
        native_plugin = { rel_path = "../outside/escaped.so" },
    })
    local okEsc2, errEsc2 = pcall(plugins.resolve_binary_path, {
        prefix = WORK .. "/slot_v12",
        native_plugin = { rel_path = WORK .. "/outside/escaped.so" },
    })
    local okEsc3, errEsc3 = pcall(plugins.resolve_binary_path, {
        prefix = WORK .. "/slot_v12",
        native_plugin = { rel_path = "lib/symlink_escape.so" },
    })
    check("resolve_binary_path blocks ../, absolute external path, and symlink escape with E_SANDBOX_VIOLATION",
        (not okEsc1) and tostring(errEsc1):find("E_SANDBOX_VIOLATION", 1, true) ~= nil
        and (not okEsc2) and tostring(errEsc2):find("E_SANDBOX_VIOLATION", 1, true) ~= nil
        and (not okEsc3) and tostring(errEsc3):find("E_SANDBOX_VIOLATION", 1, true) ~= nil,
        tostring(errEsc1) .. " | " .. tostring(errEsc2) .. " | " .. tostring(errEsc3))

    local okTamper, errTamper = pcall(plugins.load_from_manifest, nil, {
        key = "test-tamper-0007",
        name = "tamper",
        prefix = WORK .. "/slot_v12",
        permissions = { isolation = "in_process" },
        native_plugin = {
            rel_path = "lib/libv12_vtable.so",
            symbol = "gcpkg_v12_open",
            abi_mode = "gcpkg_vtable",
            abi_major = 1,
            abi_minor = 2,
            isolation = "in_process",
            sha256 = "0000000000000000000000000000000000000000000000000000000000000000",
        },
    })
    check("load_from_manifest rejects SHA-256 tamper with E_ARTIFACT_CONTENT_CONFLICT",
        (not okTamper) and tostring(errTamper):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil,
        tostring(errTamper))

    local wRes = sys.parallel_map({{
        prefix = WORK .. "/slot_v12",
        sha256 = v12Sha,
    }}, "ac003_worker", "try_unsafe_load", {
        threads = 1,
    })
    local w0 = wRes and wRes[1] and wRes[1].value or {}
    check("real C++20 worker VM rejects non-thread_safe in_process plugin with E_PLUGIN_NOT_THREAD_SAFE",
        wRes[1] and wRes[1].ok == true and w0.is_worker == true and w0.ok == false
        and tostring(w0.err):find("E_PLUGIN_NOT_THREAD_SAFE", 1, true) ~= nil,
        json.encode(wRes))

    print(string.format("\n=== AC-003 LIVE NATIVE .SO SUITE: %d passed, %d failed ===", pass, fail))
    if fail > 0 then error("AC-003 suite failed", 0) end
    return 0
end

return M
LUAEOF

GCPKG_SHARE="$WORK/share" "__BIN_PATH__"
RC=$?
rm -rf "$WORK"
exit $RC
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)
    res = run_sh(shell_script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
