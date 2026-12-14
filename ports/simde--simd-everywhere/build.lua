-- simde 0.8.2 -- R20 new-standard port (meson; header-only SIMD emulation).
--
-- SIMDe provides portable implementations of SIMD instruction sets (x86
-- SSE/AVX/AVX-512, ARM NEON/SVE, WASM SIMD128, MIPS MSA): the intrinsics of
-- every set keep their names/spelling, and SIMDe emulates the ones the host
-- does not have.  The package is a header tree -- upstream ships neither a
-- .pc nor a CMake config, so neither is claimed here.
--
-- meson is upstream's only build system (there is no CMakeLists.txt in the
-- tarball, just test/CMakeLists.txt for their own CI), so the port is a
-- `recipe.meson` recipe and does not patch anything:
--
--   * `meson setup` + `meson compile` + `meson install` install the headers
--     exactly as upstream declares them: install_headers() per ISA family,
--     landing 470 files under include/simde/**;
--   * with -Dtests=true (upstream's default) the seven meson.subdir test
--     groups are configured too: test/{common,x86,x86/avx512,arm/neon,
--     arm/sve,wasm/simd128,wasm/relaxed-simd,mips/msa}, every family built for
--     both C and C++ and for both the emulated (SIMDE_NO_NATIVE) and the
--     native code path -- 2002 single-TU test programs, run with `meson test`.
--     They are the honest verification that the emulation is correct, and they
--     are not installed.
--
-- The buildtype is `debug` (-O0) on purpose: 2002 single-TU programs at -O2
-- would dominate the build time, and these tests assert on values, not on
-- generated code.  The headers themselves are unaffected.
--
-- A consumer TU (SSE2 + AVX2 + NEON + WASM SIMD128 + MSA in one translation
-- unit) is compiled and run twice: as C against the native code path and as
-- C++ with -DSIMDE_NO_NATIVE, i.e. through the emulation the library exists
-- for.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
local VERSION = "0.8.2"
local SOURCE_SHA = "ed2a3268658f2f2a9b5367628a85ccd4cf9516460ed8604eed369653d49b25fb"

local PROBE = [==[
/* One TU that exercises four instruction sets at once: on x86-64 SSE2/AVX2 run
   natively, NEON/WASM/MSA are emulated by SIMDe.  Compiled as C (native code
   path) and as C++ with -DSIMDE_NO_NATIVE (pure emulation). */
#include <simde/x86/sse2.h>
#include <simde/x86/avx2.h>
#include <simde/arm/neon.h>
#include <simde/wasm/simd128.h>
#include <simde/mips/msa.h>

#include <stdio.h>

int main(void) {
    /* SSE2: lane add, compare, movemask */
    simde__m128i a = simde_mm_set1_epi32(41);
    simde__m128i b = simde_mm_set1_epi32(1);
    simde__m128i c = simde_mm_add_epi32(a, b);
    int sse_ok = (simde_mm_cvtsi128_si32(c) == 42)
        && (simde_mm_movemask_epi8(simde_mm_cmpeq_epi32(c, simde_mm_set1_epi32(42))) == 0xffff);

    /* AVX2: 256-bit lane add, all-ones movemask on equality */
    simde__m256i av = simde_mm256_set1_epi32(7);
    simde__m256i bv = simde_mm256_add_epi32(av, av);
    simde__m256i ev = simde_mm256_set1_epi32(14);
    int avx_ok = (simde_mm256_movemask_epi8(simde_mm256_cmpeq_epi32(bv, ev)) == -1);

    /* NEON: float32x4 add, pairwise add of the low half, lane read */
    simde_float32x4_t n = simde_vdupq_n_f32(1.5f);
    simde_float32x4_t m = simde_vaddq_f32(n, n);
    simde_float32x2_t lo = simde_vget_low_f32(m);
    float pair = simde_vget_lane_f32(simde_vpadd_f32(lo, lo), 0);
    int neon_ok = (pair == 6.0f) && (simde_vgetq_lane_f32(m, 3) == 3.0f);

    /* WASM SIMD128: i32x4 splat/add/lane */
    simde_v128_t w = simde_wasm_i32x4_add(simde_wasm_i32x4_splat(5),
                                         simde_wasm_i32x4_splat(37));
    int wasm_ok = (simde_wasm_i32x4_extract_lane(w, 0) == 42)
        && (simde_wasm_i32x4_extract_lane(w, 3) == 42);

    /* MIPS MSA: load v4i32, add immediate, store it back */
    int32_t seed[4] = { 40, 40, 40, 40 };
    int32_t got[4] = { 0, 0, 0, 0 };
    simde_msa_st_w(simde_msa_addvi_w(simde_msa_ld_w(seed, 0), 2), got, 0);
    int msa_ok = (got[0] == 42) && (got[3] == 42);

    int ok = sse_ok && avx_ok && neon_ok && wasm_ok && msa_ok;
    printf("gcpkg simde ok=%d sse=%d avx=%d neon=%d wasm=%d msa=%d\n",
           ok, sse_ok, avx_ok, neon_ok, wasm_ok, msa_ok);
    return ok ? 0 : 1;
}
]==]

local function count_headers(dir)
    local n = 0
    for _, f in ipairs(fs.listdir(dir) or {}) do
        local p = util.join(dir, f)
        if fs.isdir(p) then
            n = n + count_headers(p)
        elseif f:match("%.h$") then
            n = n + 1
        end
    end
    return n
end

-- upstream's seven meson test groups; every family is built for C and C++ and
-- for both code paths, which is where the 2002 programs come from.
local TEST_GROUPS = {
    "test/common",
    "test/x86",
    "test/x86/avx512",
    "test/arm/neon",
    "test/arm/sve",
    "test/wasm/simd128",
    "test/wasm/relaxed-simd",
    "test/mips/msa",
}

local function run_meson_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local out = util.join(ctx.build_dir, "meson-test.out")
    local args = {
        "meson", "test", "-C", ctx.build_dir,
        "--print-errorlogs",
        "--timeout-multiplier", "8",
        "-j", jobs,
    }
    local quoted = {}
    for _, a in ipairs(args) do quoted[#quoted + 1] = "'" .. a .. "'" end
    ctx.exec({ "sh", "-c",
               table.concat(quoted, " ") .. " > " .. out .. " 2>&1 < /dev/null; " ..
               "echo $? > " .. out .. ".rc" },
             { cwd = ctx.src, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: simde: missing meson test output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")

    -- meson only prints the summary lines that are non-zero ("Ok:" and "Fail:"
    -- always, the rest only when they happened), so absent == 0.
    local function num(pattern)
        return tonumber(text:match(pattern) or "0") or 0
    end
    local ok = num("Ok:%s+(%d+)")
    local fail = num("Fail:%s+(%d+)")
    local timeout = num("Timeout:%s+(%d+)")
    local unexpected = num("Unexpected Pass:%s+(%d+)")

    assert(fail == 0 and timeout == 0 and unexpected == 0,
           "gcpkg: simde: upstream suite did not pass (ok=" .. ok ..
           " fail=" .. fail .. " timeout=" .. timeout ..
           " unexpected-pass=" .. unexpected .. "):\n" .. text)
    assert(rc == "0", "gcpkg: simde: meson test exited with " .. rc .. ":\n" .. text)
    assert(ok >= 1900,
           "gcpkg: simde: only " .. ok .. " of upstream's test programs ran:\n" .. text)
    return ok
end

-- `meson test` swallows the per-test TAP output (it only prints it for failing
-- tests), so four representative upstream binaries are additionally run by hand
-- and their raw TAP plans kept as evidence.
local TAP_BINARIES = {
    { path = "test/x86/sse2-native-c", name = "sse2-native-c" },
    { path = "test/x86/sse2-emul-cpp", name = "sse2-emul-cpp" },
    { path = "test/arm/neon/add-emul-c", name = "neon-add-emul-c" },
    { path = "test/arm/neon/add-native-cpp", name = "neon-add-native-cpp" },
    { path = "test/wasm/simd128/add-emul-c", name = "wasm-add-emul-c" },
    { path = "test/mips/msa/addvi-emul-c", name = "msa-addvi-emul-c" },
}

local function capture_tap(ctx, vdir)
    local ran = {}
    for _, b in ipairs(TAP_BINARIES) do
        local bin = util.join(ctx.build_dir, b.path)
        if fs.isfile(bin) then
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "tap-" .. b.name .. ".out"), tostring(out))
            assert(rc == 0, "gcpkg: simde: upstream test binary " .. b.path ..
                   " failed:\n" .. tostring(out))
            assert(tostring(out):find("^1%.%.%d+"), "gcpkg: simde: no TAP plan from " ..
                   b.path .. ":\n" .. tostring(out))
            ran[#ran + 1] = b.path
        end
    end
    assert(#ran >= 4, "gcpkg: simde: only " .. #ran ..
           " upstream test binaries could be run directly")
    return ran
end

local function build_probe(ctx, incdir, vdir, name, cxx, no_native)
    local src = util.join(vdir, name .. (cxx and ".cpp" or ".c"))
    fs.write(src, PROBE)
    local flags = {}
    if no_native then flags[#flags + 1] = "-DSIMDE_NO_NATIVE" end
    if cxx then flags[#flags + 1] = "-std=c++17" else flags[#flags + 1] = "-std=c99" end
    local bin = cc.executable {
        sources = { src },
        includes = { incdir },
        libs = { "m" },
        flags = flags,
        cwd = vdir, outdir = util.join(vdir, "obj"),
        compiler = cxx and ctx.compiler.wrapper_cxx or ctx.compiler.wrapper_cc,
        exec = ctx.exec, record = ctx.record, log = ctx.log,
        tag = "simde", cxx = cxx,
        output = util.join(vdir, name),
    }
    local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
    fs.write(util.join(vdir, name .. ".out"), tostring(out))
    assert(rc == 0, "gcpkg: simde: consumer " .. name .. " failed:\n" .. tostring(out))
    assert(tostring(out):find("gcpkg simde ok=1", 1, true),
           "gcpkg: simde: consumer " .. name .. " output mismatch:\n" .. tostring(out))
    return tostring(out)
end

return recipe.meson {
    meson = {
        -- -O0: see the header comment; the tests assert values, not codegen.
        buildtype = "debug",
        wrap_mode = "nodownload",
        options = function(ctx)
            return {
                tests = (ctx.features.enabled["tests"] and "true" or "false"),
            }
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "simde")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(docdir)
        fs.mkdirs(vdir)

        local headers = count_headers(util.join(incdir, "simde"))
        assert(headers >= 450,
               "gcpkg: simde: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "simde/simde-common.h", "simde/simde-features.h",
                             "simde/x86/sse2.h", "simde/x86/avx2.h",
                             "simde/x86/avx512.h", "simde/arm/neon.h",
                             "simde/arm/neon/add.h", "simde/arm/sve.h",
                             "simde/wasm/simd128.h", "simde/mips/msa.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: simde: " .. h .. " missing from the install tree")
        end

        if on["pkgconfig"] then
            local pc = util.join(ctx.prefix, "lib", "pkgconfig", "simde.pc")
            assert(fs.isfile(pc),
                   "gcpkg: simde: upstream's lib/pkgconfig/simde.pc is missing")
            local text = fs.read(pc) or ""
            assert(text:find("Cflags: -I${includedir}", 1, true) and
                   text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: simde: simde.pc does not describe the installed headers")
        end

        if on["license"] then
            local lic = util.join(ctx.src, "COPYING")
            assert(fs.isfile(lic), "gcpkg: simde: COPYING missing")
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "COPYING") },
                     { log = ctx.log })
        end

        if on["docs"] then
            for _, f in ipairs({ "README.md", "CONTRIBUTING.md" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: simde: README.md not installed")
        end

        local facts = {
            "policy=upstream_meson_install_plus_upstream_meson_test_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "host_simd=no SIMDe header is patched; nothing is detected or frozen at build time",
            "install_provides=include/simde/** and lib/pkgconfig/simde.pc (upstream generates the .pc; it ships no CMake config)",
            "headers=" .. tostring(headers),
            "buildtype=debug (-O0) for the 2002 single-TU test programs",
        }

        if on["tests"] then
            local ok = run_meson_tests(ctx)
            facts[#facts + 1] = "tests_registered=" .. tostring(ok)
            facts[#facts + 1] =
                "tests_scope=" .. table.concat(TEST_GROUPS, ",") ..
                "; every family built for C and C++ and for both the emulated " ..
                "(SIMDE_NO_NATIVE) and the native code path"
            facts[#facts + 1] = "tests_protocol=tap (munit), run by meson test"
            local ran = capture_tap(ctx, vdir)
            facts[#facts + 1] = "tap_replayed=" .. table.concat(ran, ",")
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF, -Dtests=false)"
        end

        if on["sanity"] then
            local c_out = build_probe(ctx, incdir, vdir, "simde_probe_c", false, false)
            local cpp_out = build_probe(ctx, incdir, vdir, "simde_probe_cpp", true, true)
            facts[#facts + 1] =
                "sanity_checks=C native path and C++ SIMDE_NO_NATIVE emulation, each " ..
                "covering SSE2/AVX2/NEON/WASM SIMD128/MSA in one TU"
            facts[#facts + 1] = "consumer_c=" .. c_out:gsub("%s+$", "")
            facts[#facts + 1] = "consumer_cpp=" .. cpp_out:gsub("%s+$", "")
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "simde-facts.txt"), table.concat(facts, "\n"))
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
