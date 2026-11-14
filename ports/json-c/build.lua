-- json-c 0.18 (20240915) -- R20 new-standard port (C library, upstream install + upstream shell-driven suite).
--
-- Upstream's install rules are the package:
--
--   include/json-c/*.h              (public headers + generated json.h/json_config.h)
--   lib/libjson-c.a                 (static; the shared feature flips it)
--   lib/cmake/json-c/{json-c-config.cmake,json-c-targets.cmake}
--   lib/pkgconfig/json-c.pc
--
-- Upstream defaults BUILD_SHARED_LIBS **and** BUILD_STATIC_LIBS to ON, so both a
-- .a and a .so would land in the package; the port pins them so exactly one
-- library is installed, chosen by the static/shared feature pair.
--
-- DISABLE_WERROR defaults to OFF, i.e. upstream builds with -Werror.  0.18 is
-- warning-clean here, but the port turns -Werror off anyway: a dependency of
-- gcpkg must not fail because a future compiler adds a warning in code the port
-- does not own (facts record the flag).
--
-- Tests: upstream's own suite in tests/ -- 25 C programs, each driven by a
-- `/bin/sh` script (tests/<name>.test) that runs the binary and diffs its output
-- against tests/<name>.expected*.  CMake registers each script as one CTest case,
-- so nothing is re-implemented here; the suite also exercises the pretty/spaced
-- formatters (test1Formatted, test2Formatted) and the `.test` scripts pick
-- valgrind up only when it is actually installed.
--
-- json-c discovers its platform with ~40 `check_include_file()` /
-- `check_symbol_exists()` / `check_type_size()` calls whose results land in
-- config.h.  gcpkg runs no probes, so *every* one of them reads false and the
-- library then fails to compile at all (`STDC_HEADERS` off means arraylist.c has
-- no <stdlib.h>).  The port therefore declares the linux/glibc facts explicitly
-- -- booleans as TRUE, sizes as numbers -- which gcpkg's no-probe layer treats as
-- the supplied result.  They are static facts about the target, not probe
-- shortcuts: nothing is discovered at build time either way.
--
-- The `apps` feature builds upstream's json_parse tool.  Upstream deliberately
-- does not install it ("no install instructions here yet"), so the port runs it
-- against a document instead of shipping it.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

local VERSION = "0.18"
local SOURCE_SHA = "3112c1f25d39eca661fe3fc663431e130cc6e2f900c081738317fba49d29e298"

-- linux/glibc facts json-c would otherwise discover with check_*()
local PLATFORM_TRUE = {
    "STDC_HEADERS", "HAVE_STDLIB_H", "HAVE_STDARG_H", "HAVE_STRING_H",
    "HAVE_STRINGS_H", "HAVE_UNISTD_H", "HAVE_SYS_TYPES_H", "HAVE_SYS_STAT_H",
    "HAVE_SYS_PARAM_H", "HAVE_SYS_CDEFS_H", "HAVE_SYS_RESOURCE_H",
    "HAVE_LIMITS_H", "HAVE_LOCALE_H", "HAVE_STDINT_H", "HAVE_INTTYPES_H",
    "HAVE_FCNTL_H", "HAVE_DLFCN_H", "HAVE_ENDIAN_H", "HAVE_MEMORY_H",
    "HAVE_SNPRINTF", "HAVE_VASPRINTF", "HAVE_VSNPRINTF", "HAVE_VPRINTF",
    "HAVE_REALLOC", "HAVE_SETLOCALE", "HAVE_USELOCALE", "HAVE_STRCASECMP",
    "HAVE_STRNCASECMP", "HAVE_STRDUP", "HAVE_STRERROR", "HAVE_OPEN",
    "HAVE_DECL_INFINITY", "HAVE_DECL_ISINF", "HAVE_DECL_ISNAN", "HAVE_DECL_NAN",
}
-- LP64: int 4, long/long long/size_t/ssize_t/int64_t 8
local PLATFORM_SIZES = {
    SIZEOF_INT = "4", SIZEOF_LONG = "8", SIZEOF_LONG_LONG = "8",
    SIZEOF_SIZE_T = "8", SIZEOF_INT64_T = "8", SIZEOF_SSIZE_T = "8",
}

local function size_count()
    local n = 0
    for _ in pairs(PLATFORM_SIZES) do n = n + 1 end
    return n
end

local function platform_facts()
    local d = {}
    for _, k in ipairs(PLATFORM_TRUE) do d[k] = "TRUE" end
    for k, v in pairs(PLATFORM_SIZES) do d[k] = v end
    return d
end

local PROBE = [==[
#include <json-c/json.h>

#include <cstdio>
#include <cstring>
#include <string>

int main()
{
    // parse and navigate
    const char* text = R"({"name":"gcpkg","port":8080,"tags":["a","b"],"nested":{"ratio":0.5}})";
    struct json_object* root = json_tokener_parse( text );
    if ( root == nullptr )
    {
        std::printf( "parse failed\n" );
        return 1;
    }

    struct json_object* name = nullptr;
    struct json_object* port = nullptr;
    struct json_object* tags = nullptr;
    struct json_object* nested = nullptr;
    bool parse_ok = json_object_object_get_ex( root, "name", &name )
        && std::strcmp( json_object_get_string( name ), "gcpkg" ) == 0
        && json_object_object_get_ex( root, "port", &port )
        && json_object_get_int( port ) == 8080
        && json_object_object_get_ex( root, "tags", &tags )
        && json_object_array_length( tags ) == 2
        && json_object_object_get_ex( root, "nested", &nested )
        && json_object_get_double( json_object_object_get( nested, "ratio" ) ) == 0.5;

    // mutate: set an int, append to the array, add a new member
    json_object_object_del( root, "port" );
    json_object_object_add( root, "port", json_object_new_int( 9090 ) );
    json_object_array_add( tags, json_object_new_string( "c" ) );
    json_object_object_add( root, "extra", json_object_new_boolean( 1 ) );

    // serialise with the two upstream styles and re-parse the compact form
    const char* compact = json_object_to_json_string_ext( root, JSON_C_TO_STRING_PLAIN );
    const std::string compact_copy( compact );
    const char* pretty = json_object_to_json_string_ext( root, JSON_C_TO_STRING_PRETTY );
    bool pretty_ok = std::strchr( pretty, '\n' ) != nullptr;

    struct json_object* again = json_tokener_parse( compact_copy.c_str() );
    bool roundtrip_ok = again != nullptr
        && json_object_get_int( json_object_object_get( again, "port" ) ) == 9090
        && json_object_array_length( json_object_object_get( again, "tags" ) ) == 3
        && json_object_get_boolean( json_object_object_get( again, "extra" ) ) == 1;

    // a malformed document must fail cleanly and report an error
    struct json_tokener* tok = json_tokener_new();
    struct json_object* bad = json_tokener_parse_ex( tok, "{\"a\": [1, 2}", 12 );
    bool error_ok = bad == nullptr
        && json_tokener_get_error( tok ) != json_tokener_success
        && std::strlen( json_tokener_error_desc( json_tokener_get_error( tok ) ) ) > 0;
    json_tokener_free( tok );

    json_object_put( again );
    json_object_put( root );

    const bool ok = parse_ok && pretty_ok && roundtrip_ok && error_ok;
    std::printf( "gcpkg json-c ok=%d parse=%d pretty=%d roundtrip=%d error=%d bytes=%zu\n",
                 ok ? 1 : 0, parse_ok, pretty_ok, roundtrip_ok, error_ok,
                 compact_copy.size() );
    return ok ? 0 : 1;
}
]==]

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local shared = ctx.features.enabled["shared"]
    local defines = {
        "BUILD_TESTING=ON",
        "BUILD_SHARED_LIBS=" .. (shared and "ON" or "OFF"),
        "BUILD_STATIC_LIBS=" .. (shared and "OFF" or "ON"),
        "BUILD_APPS=" .. (ctx.features.enabled["apps"] and "ON" or "OFF"),
        "DISABLE_WERROR=ON",
        "CMAKE_BUILD_TYPE=Release",
        "CMAKE_C_COMPILER=" .. tostring(ctx.compiler.wrapper_cc),
        -- apps/CMakeLists.txt still declares cmake_minimum_required(2.8.12),
        -- which CMake 4 refuses outright; gcpkg's own configure path passes this
        -- too, the separate test build has to ask for it explicitly.
        "CMAKE_POLICY_VERSION_MINIMUM=3.5",
        "CMAKE_C_COMPILER_FORCED=TRUE",
        "CMAKE_C_COMPILER_WORKS=TRUE",
    }
    -- reuse gcpkg's no-probe shim so the test build answers upstream's check_*()
    -- from the same supplied facts as the library build
    local shim = util.join(ctx.build_dir, "gcpkg-no-try-compile.cmake")
    if fs.isfile(shim) then
        defines[#defines + 1] = "CMAKE_PROJECT_INCLUDE=" .. shim
    end
    for k, v in pairs(platform_facts()) do
        defines[#defines + 1] = k .. "=" .. v
    end
    local args = { "cmake", "-S", ctx.src, "-B", dbuild }
    for _, d in ipairs(defines) do args[#args + 1] = "-D" .. d end
    ctx.exec(args, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    ctx.exec({ "cmake", "--build", dbuild, "--parallel", jobs },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })

    local out = util.join(ctx.build_dir, "ctest.out")
    -- tests/test-defs.sh runs every output test under valgrind when it finds one
    -- on PATH.  The sandbox has valgrind, but its vgdb FIFOs cannot be created on
    -- this store (`mknod ... vgdb FIFO: cannot be created`), so every single test
    -- dies in valgrind itself with an empty .out.  USE_VALGRIND=0 is upstream's
    -- own switch for exactly this; the diff against tests/*.expected is unaffected.
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && USE_VALGRIND=0 ctest --output-on-failure --timeout 600 " ..
               "-j " .. jobs .. " > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: json-c: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: json-c: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: json-c: ctest exited with " .. rc)
    local total = tonumber(text:match("out of (%d+)") or "0") or 0
    assert(total >= 20,
           "gcpkg: json-c: expected upstream's test programs, ctest ran " .. total)
    return total
end

return recipe.cmake {
    name = "json-c",
    version = VERSION,
    license = "MIT",
    homepage = "https://github.com/json-c/json-c",
    description = "JSON implementation in C",
    source = {
        url = "https://github.com/json-c/json-c/archive/refs/tags/json-c-0.18-20240915.tar.gz",
        sha256 = SOURCE_SHA,
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            local d = {
                BUILD_TESTING = "OFF",
                -- upstream defaults BOTH to ON; exactly one library is wanted
                BUILD_SHARED_LIBS = (on["shared"] and "ON" or "OFF"),
                BUILD_STATIC_LIBS = (on["shared"] and "OFF" or "ON"),
                BUILD_APPS = (on["apps"] and "ON" or "OFF"),
                DISABLE_WERROR = "ON",
                DISABLE_BSYMBOLIC = "OFF",
                CMAKE_BUILD_TYPE = "Release",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_BINDIR = "bin",
            }
            for k, v in pairs(platform_facts()) do d[k] = v end
            return d
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "json-c" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        local docdir = util.join(ctx.prefix, "share", "doc", "json-c")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(vdir)

        local headers = 0
        for _, f in ipairs(fs.listdir(util.join(incdir, "json-c")) or {}) do
            if f:match("%.h$") then headers = headers + 1 end
        end
        -- upstream 0.18 installs 15 public headers plus the generated
        -- json_config.h and json.h wrappers
        assert(headers >= 15,
               "gcpkg: json-c: expected upstream's public header set, found " ..
               headers .. " headers")
        for _, h in ipairs({ "json-c/json.h", "json-c/json_object.h",
                             "json-c/json_tokener.h", "json-c/linkhash.h",
                             "json-c/json_config.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: json-c: " .. h .. " missing from the install tree")
        end

        if on["shared"] then
            local found = false
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^libjson%-c%.so") then found = true end
            end
            assert(found, "gcpkg: json-c: shared build did not install a .so")
        else
            assert(fs.isfile(util.join(libdir, "libjson-c.a")),
                   "gcpkg: json-c: lib/libjson-c.a missing")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/json-c/json-c-config.cmake",
                                   "lib/cmake/json-c/json-c-targets.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: json-c: upstream " .. pat .. " missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(libdir, "pkgconfig", "json-c.pc")
            assert(fs.isfile(pc), "gcpkg: json-c: lib/pkgconfig/json-c.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("-ljson-c", 1, true) and
                   text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: json-c: json-c.pc does not describe the install tree")
        end

        if on["license"] then
            local lic = util.join(ctx.src, "COPYING")
            assert(fs.isfile(lic), "gcpkg: json-c: COPYING missing")
            fs.mkdirs(docdir)
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "COPYING") },
                     { log = ctx.log })
        end

        if on["docs"] then
            fs.mkdirs(docdir)
            for _, f in ipairs({ "README.md", "README", "ChangeLog", "NEWS",
                                 "AUTHORS", "STYLE.txt" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: json-c: README.md not installed")
        end

        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_ctest_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "valgrind=not used (available on this host but its vgdb FIFOs cannot " ..
                "be created on the store, so tests/test-defs.sh is run with " ..
                "USE_VALGRIND=0; output is still diffed against tests/*.expected)",
            "platform_facts=" .. tostring(#PLATFORM_TRUE) ..
                " header/symbol facts declared TRUE plus " ..
                tostring(size_count()) .. " type sizes (LP64) instead of being " ..
                "probed; without them json-c's config.h has STDC_HEADERS off and " ..
                "arraylist.c does not even see <stdlib.h>",
            "headers=" .. tostring(headers),
            "library=" .. (on["shared"] and "shared" or "static"),
            "werror=OFF (upstream defaults DISABLE_WERROR=OFF, i.e. -Werror on: " ..
                "a gcpkg dependency must not break when a newer compiler adds a " ..
                "warning in code the port does not own)",
            "tests_framework=none -- upstream's own test programs, each driven by a " ..
                "/bin/sh script that diffs its output against tests/<name>.expected*",
            "apps=" .. (on["apps"] and
                "json_parse built (upstream ships no install rule for it)" or "OFF"),
            "locale_note=tests/test_locale.c is part of the suite and pins the " ..
                "C-locale number formatting behaviour",
        }

        if on["tests"] then
            facts[#facts + 1] = "ctest_cases=" .. tostring(run_upstream_tests(ctx))
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["apps"] then
            local app = nil
            for _, rel in ipairs({ "json_parse", "apps/json_parse" }) do
                local p = util.join(ctx.build_dir, rel)
                if fs.isfile(p) then app = p break end
            end
            assert(app, "gcpkg: json-c: json_parse was not built")
            -- json_parse takes a file name (it opens argv[optind]), so feed it one
            local doc = util.join(vdir, "json_parse-in.json")
            fs.write(doc, '{"gcpkg":true,"n":[1,2,3]}')
            local out_app = util.join(vdir, "json_parse.out")
            ctx.exec({ "sh", "-c",
                       app .. " " .. doc .. " > " .. out_app ..
                       " 2>&1 < /dev/null; echo $? > " .. out_app .. ".rc" },
                     { cwd = ctx.build_dir, log = ctx.log })
            local text = fs.read(out_app) or ""
            local arc = (fs.read(out_app .. ".rc") or "?"):gsub("%s", "")
            assert(arc == "0",
                   "gcpkg: json-c: json_parse exited with " .. arc .. ":\n" .. text)
            assert(text:find("gcpkg", 1, true),
                   "gcpkg: json-c: json_parse did not echo the document:\n" .. text)
            facts[#facts + 1] = "apps_rc=" .. arc
        end

        if on["sanity"] then
            local probe = util.join(vdir, "json_c_probe.cpp")
            fs.write(probe, PROBE)
            local bin = cc.executable {
                sources = { probe },
                includes = { incdir },
                libdirs = { libdir },
                libs = { "json-c" },
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "json-c", cxx = true,
                output = util.join(vdir, "json_c_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "json-c-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: json-c: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg json-c ok=1", 1, true),
                   "gcpkg: json-c: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=parse + navigate (object/array/nested), mutate + " ..
                "compact/pretty serialise + re-parse, and a malformed document " ..
                "reporting json_tokener_error_desc"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "json-c-facts.txt"), table.concat(facts, "\n"))
    end,
}
