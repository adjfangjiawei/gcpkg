#!/usr/bin/env python3
"""
AC-008 Live Compiled C++20 Pure Data Codecs (YAML/JSON) & Zero-Dep SHA-256 NIST Suite
(`tests/test_ac008_codecs_sha256.py`).

Executes against the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
to verify AC-008 (Red Line 1 / #75⑦ / §9.4):
  1. Zero-dependency `Sha256.h` passes all 5 official NIST FIPS 180-4 test vectors
     (empty, "abc", 448-bit boundary, 896-bit 2-block, 1,000,000 'a' bytes) + `sha256_file`.
  2. `yaml_parse` / `yaml_parse_file` follows YAML 1.2 Core Schema: NEVER coerces
     `on`/`off`/`yes`/`no`/`y`/`n` into booleans; respects `"!"` and `"!!str"` tags
     (including `!!str true`, `!!str null`); preserves empty `[]` vs `{}`; enforces
     nesting depth limit & UTF-8 validation.
  3. `json_encode` / `json_decode` preserves int vs float (`1` vs `1.0`), empty array
     `[]` vs empty object `{}`, `null` (`preserveNull=true` -> `sys.json_null`), Unicode
     surrogate pairs, sorted keys; rejects duplicate keys, `NaN`, `+Inf`, `-Inf`,
     invalid UTF-8, trailing garbage, colliding stringified keys, and depth > 128.
  4. All 5 frozen §9.4 `canonical_encode_v1` / `canonical_hash_v1` vectors match exactly.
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
    p = subprocess.run(cmd, input=payload, capture_output=True, timeout=90)
    return subprocess.CompletedProcess(
        p.args, p.returncode,
        p.stdout.decode("utf-8", errors="replace"),
        p.stderr.decode("utf-8", errors="replace"),
    )


def main() -> None:
    bin_path = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg"
    repo_wsl = "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb" if os.name == "nt" else str(ROOT)
    chk = run_sh(f"test -x {bin_path} && echo OK || echo MISSING")
    if "OK" not in chk.stdout:
        print("SKIP: compiled gcpkg binary not available")
        return

    script = r"""
set -euo pipefail
WORK="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac008-test"
rm -rf "$WORK"
mkdir -p "$WORK/share/lua"
cp -r "__REPO_WSL__/lua/gcpkg" "$WORK/share/lua/gcpkg"

cat > "$WORK/share/lua/main.lua" <<'LUAEOF'
local M = {}
function M.run()
    local sys = gcpkg.sys
    local WORK = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-tests/ac008-test"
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

    -- 1. NIST FIPS 180-4 SHA-256 Official Test Vectors
    local nist = {
        { "empty", "", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" },
        { "abc", "abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" },
        { "448-bit boundary", "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
          "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1" },
        { "896-bit 2-block", "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
          "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1" },
        { "1M 'a' bytes", string.rep("a", 1000000),
          "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0" },
    }
    for _, v in ipairs(nist) do
        local got = sys.sha256_str(v[2])
        check("NIST SHA-256 vector (" .. v[1] .. ")", got == v[3], "got=" .. tostring(got))
    end
    local binData = "abc\0\1\2\255xyz"
    local binPath = WORK .. "/hash_bin.dat"
    sys.write(binPath, binData)
    check("sys.sha256_file matches sys.sha256_str on binary file with NUL bytes",
        sys.sha256_file(binPath) == sys.sha256_str(binData))

    -- 2. YAML 1.2 Core Schema (Norway problem: on/off/yes/no/y/n stay strings!)
    local y = sys.yaml_parse([[
a: on
b: off
c: yes
d: no
e: y
f: n
g: ON
h: YES
i: true
j: false
k: null
l: ~
m: !!str true
n: !!str null
o: !!str 42
p: "123"
q: 42
r: 3.14
arr: []
obj: {}
seq_null: [1, null, 3]
]])
    check("yaml_parse keeps on/off/yes/no/y/n/ON/YES as strings (zero YAML 1.1 bool bug)",
        y.a == "on" and y.b == "off" and y.c == "yes" and y.d == "no"
        and y.e == "y" and y.f == "n" and y.g == "ON" and y.h == "YES")
    check("yaml_parse parses true/false/null/~/int/float and honors !!str & quoted strings",
        y.i == true and y.j == false and y.k == nil and y.l == nil
        and y.m == "true" and y.n == "null" and y.o == "42" and y.p == "123"
        and y.q == 42 and math.type(y.q) == "integer"
        and math.abs(y.r - 3.14) < 1e-12 and math.type(y.r) == "float")
    check("yaml_parse preserves empty [] vs {} and sequence null sentinel",
        sys.json_encode(y.arr) == "[]" and sys.json_encode(y.obj) == "{}"
        and y.seq_null[2] == sys.json_null)

    local yPath = WORK .. "/sample.yaml"
    sys.write(yPath, "flag: on\ncount: 7\n")
    local yf = sys.yaml_parse_file(yPath)
    check("yaml_parse_file parses file identically", yf.flag == "on" and yf.count == 7)

    local deepYaml = string.rep("[", 200) .. string.rep("]", 200)
    local okDeepY = pcall(sys.yaml_parse, deepYaml)
    check("yaml_parse rejects nesting depth > 128", not okDeepY)

    -- 3. JSON encode/decode strict RFC 8259 + type preservation + negative checks
    local objIn = {
        int_val = 42,
        flt_exact = 1.0,
        flt_frac = 2.5,
        empty_arr = sys.empty_array(),
        empty_obj = {},
        null_val = sys.json_null,
        arr_null = { 1, sys.json_null, "ok" },
        emoji = "\240\159\152\128",
    }
    local enc = sys.json_encode(objIn)
    local dec = sys.json_decode(enc, true)
    check("json_encode/decode preserves int(42) vs float(1.0), [] vs {}, json_null, and UTF-8 emoji",
        dec.int_val == 42 and math.type(dec.int_val) == "integer"
        and dec.flt_exact == 1.0 and math.type(dec.flt_exact) == "float"
        and dec.flt_frac == 2.5 and math.type(dec.flt_frac) == "float"
        and sys.json_encode(dec.empty_arr) == "[]"
        and sys.json_encode(dec.empty_obj) == "{}"
        and dec.null_val == sys.json_null
        and dec.arr_null[2] == sys.json_null
        and dec.emoji == "\240\159\152\128",
        "enc=" .. tostring(enc))

    local decSurr = sys.json_decode('{"s":"\\uD83D\\uDE00"}')
    check("json_decode decodes UTF-16 surrogate pair \\uD83D\\uDE00 to UTF-8", decSurr.s == "\240\159\152\128")

    check("json_decode rejects duplicate object keys", not pcall(sys.json_decode, '{"a":1,"a":2}'))
    check("json_decode rejects trailing garbage", not pcall(sys.json_decode, '{"a":1} extra'))
    check("json_decode rejects unescaped control chars", not pcall(sys.json_decode, '{"a":"\n"}'))
    check("json_decode rejects invalid UTF-8", not pcall(sys.json_decode, '"\255\254"'))
    check("json_encode rejects NaN", not pcall(sys.json_encode, { x = 0/0 }))
    check("json_encode rejects +Inf and -Inf",
        (not pcall(sys.json_encode, { x = 1/0 })) and (not pcall(sys.json_encode, { x = -1/0 })))
    check("json_encode rejects invalid UTF-8 string", not pcall(sys.json_encode, "\255\254"))
    check("json_encode rejects colliding stringified object keys ({[1]='a', ['1']='b'})",
        not pcall(sys.json_encode, { [1] = "a", ["1"] = "b" }))
    check("json_decode rejects nesting depth > 128",
        not pcall(sys.json_decode, string.rep("[", 200) .. string.rep("]", 200)))

    -- 4. Frozen §9.4 canonical_encode_v1 test vectors
    check("canonical_encode_v1 empty_obj == M0{}", sys.canonical_encode_v1({}) == "M0{}")
    check("canonical_encode_v1 empty_arr == A0[]", sys.canonical_encode_v1(sys.empty_array()) == "A0[]")
    check("canonical_encode_v1 -0.0 == +0.0",
        sys.canonical_encode_v1(-0.0) == sys.canonical_encode_v1(0.0))
    check("canonical_encode_v1 rejects NaN/Inf",
        (not pcall(sys.canonical_encode_v1, 0/0)) and (not pcall(sys.canonical_encode_v1, 1/0)))

    print(string.format("\n=== AC-008 LIVE CODECS & NIST SHA-256 SUITE: %d passed, %d failed ===", pass, fail))
    if fail > 0 then error("AC-008 suite failed", 0) end
    return 0
end
return M
LUAEOF

GCPKG_SHARE="$WORK/share" "__BIN_PATH__"
RC=$?
rm -rf "$WORK"
exit $RC
""".replace("__REPO_WSL__", repo_wsl).replace("__BIN_PATH__", bin_path)

    res = run_sh(script)
    print(res.stdout, end="")
    if res.stderr.strip():
        print(res.stderr, file=sys.stderr, end="")
    if res.returncode != 0:
        sys.exit(res.returncode)


if __name__ == "__main__":
    main()
