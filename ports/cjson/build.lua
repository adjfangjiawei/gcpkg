-- cjson 1.7.18 (DaveGamble/cJSON) -- R20 new-standard port (C library, upstream
-- CMake install + upstream Unity/CTest suite).
--
-- Upstream's install rules are the package:
--
--   include/cjson/cJSON.h                  (plus cJSON_Utils.h with the utils feature)
--   lib/libcjson.a                         (static; the shared feature flips it)
--   lib/cmake/cJSON/{cJSONConfig,cJSONConfigVersion,cjson,cjson_utils}.cmake
--   lib/pkgconfig/libcjson.pc              (plus libcjson_utils.pc with utils)
--
-- Things upstream defaults that the port has to pin:
--
--  * BUILD_SHARED_LIBS=ON  -- cJSON builds a shared library by default, so the
--    static/shared feature pair pins it, together with
--    BUILD_SHARED_AND_STATIC_LIBS (upstream Off: both shapes at once would put two
--    libcjson.* in one prefix).
--  * ENABLE_CJSON_UTILS=OFF -- the JSON Pointer / JSON Patch library.  It is a
--    real upstream feature (headers, library, .pc and its own 3 Unity tests), so
--    the port enables it by default and proves it with those tests.
--  * ENABLE_CUSTOM_COMPILER_FLAGS=ON -- that block adds -Werror -Wconversion
--    -Wc++-compat -std=c89 ... but only after a CHECK_C_COMPILER_FLAG() per flag.
--    The port leaves the option at its upstream default and changes nothing:
--    gcpkg short-circuits every one of those checks through its result table, so
--    no compiler is ever invoked and no flag is added -- which also means a
--    consumer build never inherits upstream's -Werror.  Overriding the option
--    here would have been the port "solving" a probe problem that the framework
--    already answers.
--  * ENABLE_CJSON_TEST=ON -- kept off in the install build (the tests are a
--    separately configured build directory, see run_upstream_tests()).
--
-- Tests: upstream's own suite in tests/ -- 19 library programs (18 Unity programs:
-- parse_*, print_*, misc_tests, cjson_add, readme_examples, minify_tests, ... plus
-- test.c's own cJSON_test) and, with utils, 3 more (json_patch_tests,
-- old_utils_tests, misc_utils_tests): 22 CTest cases in all.  Every one is
-- registered as a CTest case that runs `./<name>`, and the `inputs/` and
-- `json-patch-tests/` fixtures are copied next to the binaries by upstream's own
-- CMake code.  Nothing here re-implements a test.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

local VERSION = "1.7.18"
local SOURCE_SHA = "3aa806844a03442c00769b83e99970be70fbef03735ff898f4811dd03b9f5ee5"

local PROBE = [==[
#include <cJSON.h>
#include <cJSON_Utils.h>

#include <cstdio>
#include <cstring>
#include <string>

int main()
{
    // parse + navigate
    const char* text = R"({"name":"gcpkg","port":8080,"tags":["a","b"],"nested":{"ratio":0.5},"ok":true})";
    cJSON* root = cJSON_Parse( text );
    if ( root == nullptr )
    {
        std::printf( "parse failed\n" );
        return 1;
    }

    const cJSON* name = cJSON_GetObjectItemCaseSensitive( root, "name" );
    const cJSON* port = cJSON_GetObjectItemCaseSensitive( root, "port" );
    const cJSON* tags = cJSON_GetObjectItemCaseSensitive( root, "tags" );
    const cJSON* nested = cJSON_GetObjectItemCaseSensitive( root, "nested" );
    const cJSON* ok_item = cJSON_GetObjectItemCaseSensitive( root, "ok" );
    bool parse_ok = cJSON_IsString( name ) && std::strcmp( name->valuestring, "gcpkg" ) == 0
        && cJSON_IsNumber( port ) && port->valueint == 8080
        && cJSON_IsArray( tags ) && cJSON_GetArraySize( tags ) == 2
        && std::strcmp( cJSON_GetArrayItem( tags, 1 )->valuestring, "b" ) == 0
        && cJSON_IsObject( nested )
        && cJSON_GetObjectItemCaseSensitive( nested, "ratio" )->valuedouble == 0.5
        && cJSON_IsTrue( ok_item );

    // mutate: replace a number, append to the array, add a member
    cJSON_ReplaceItemInObjectCaseSensitive( root, "port", cJSON_CreateNumber( 9090 ) );
    cJSON_AddItemToArray( cJSON_GetObjectItemCaseSensitive( root, "tags" ),
                          cJSON_CreateString( "c" ) );
    cJSON_AddBoolToObject( root, "extra", 1 );

    // serialise unformatted + formatted, then re-parse the unformatted form
    char* plain = cJSON_PrintUnformatted( root );
    char* formatted = cJSON_Print( root );
    const std::string plain_copy( plain );
    bool pretty_ok = formatted != nullptr && std::strchr( formatted, '\n' ) != nullptr;
    cJSON_free( plain );
    cJSON_free( formatted );

    cJSON* again = cJSON_Parse( plain_copy.c_str() );
    bool roundtrip_ok = again != nullptr
        && cJSON_GetObjectItemCaseSensitive( again, "port" )->valueint == 9090
        && cJSON_GetArraySize( cJSON_GetObjectItemCaseSensitive( again, "tags" ) ) == 3
        && cJSON_IsTrue( cJSON_GetObjectItemCaseSensitive( again, "extra" ) );

    // deep copy + compare
    cJSON* copy = cJSON_Duplicate( again, 1 );
    bool copy_ok = copy != nullptr && cJSON_Compare( copy, again, 1 );

    // cJSON_Utils: JSON Pointer read and JSON Patch apply
    cJSON* pointer = cJSONUtils_GetPointer( copy, "/nested/ratio" );
    bool pointer_ok = cJSON_IsNumber( pointer ) && pointer->valuedouble == 0.5;

    cJSON* patch = cJSON_Parse( R"([{"op":"replace","path":"/port","value":7070}])" );
    bool patch_ok = patch != nullptr && cJSONUtils_ApplyPatches( copy, patch ) == 0
        && cJSON_GetObjectItemCaseSensitive( copy, "port" )->valueint == 7070;

    // a malformed document must fail cleanly and report where it stopped
    const char* bad = "{\"a\": [1, 2}";
    const char* end = nullptr;
    cJSON* broken = cJSON_ParseWithOpts( bad, &end, 1 );
    bool error_ok = broken == nullptr && end != nullptr && end > bad
        && cJSON_GetErrorPtr() != nullptr;

    cJSON_Delete( patch );
    cJSON_Delete( copy );
    cJSON_Delete( again );
    cJSON_Delete( root );

    const bool ok = parse_ok && pretty_ok && roundtrip_ok && copy_ok
        && pointer_ok && patch_ok && error_ok;
    std::printf( "gcpkg cjson ok=%d parse=%d pretty=%d roundtrip=%d copy=%d "
                 "pointer=%d patch=%d error=%d bytes=%zu\n",
                 ok ? 1 : 0, parse_ok, pretty_ok, roundtrip_ok, copy_ok,
                 pointer_ok, patch_ok, error_ok, plain_copy.size() );
    return ok ? 0 : 1;
}
]==]

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local on = ctx.features.enabled
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local defines = {
        "ENABLE_CJSON_TEST=ON",
        "ENABLE_CJSON_UTILS=" .. (on["utils"] and "ON" or "OFF"),
        "BUILD_SHARED_LIBS=" .. (on["shared"] and "ON" or "OFF"),
        "ENABLE_TARGET_EXPORT=ON",
        "CMAKE_BUILD_TYPE=Release",
        "CMAKE_C_COMPILER=" .. tostring(ctx.compiler.wrapper_cc),
        -- upstream still declares cmake_minimum_required(VERSION 3.0), which
        -- CMake 4 refuses outright; gcpkg's own configure path passes this too,
        -- the separately configured test build has to ask for it explicitly.
        "CMAKE_POLICY_VERSION_MINIMUM=3.5",
        "CMAKE_C_COMPILER_FORCED=TRUE",
        "CMAKE_C_COMPILER_WORKS=TRUE",
    }
    -- reuse gcpkg's no-probe shim: cJSON's CHECK_C_COMPILER_FLAG() calls must not
    -- turn into compiler probes either
    local shim = util.join(ctx.build_dir, "gcpkg-no-try-compile.cmake")
    if fs.isfile(shim) then
        defines[#defines + 1] = "CMAKE_PROJECT_INCLUDE=" .. shim
    end
    local args = { "cmake", "-S", ctx.src, "-B", dbuild }
    for _, d in ipairs(defines) do args[#args + 1] = "-D" .. d end
    ctx.exec(args, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    ctx.exec({ "cmake", "--build", dbuild, "--parallel", jobs },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })

    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure --timeout 600 " ..
               "-j " .. jobs .. " > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: cjson: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    local total = tonumber(text:match("out of (%d+)") or "0") or 0
    local expected = on["utils"] and 22 or 19
    assert(rc == "0" and text:find("100% tests passed", 1, true) and total >= expected,
           "gcpkg: cjson: upstream suite did not pass (rc=" .. rc ..
           ", cases=" .. total .. ", expected >= " .. expected .. "):\n" .. text)
    return total
end

return recipe.cmake {
    name = "cjson",
    version = VERSION,
    license = "MIT",
    homepage = "https://github.com/DaveGamble/cJSON",
    description = "Ultralightweight JSON parser in ANSI C",
    source = {
        url = "https://codeload.github.com/DaveGamble/cJSON/tar.gz/refs/tags/v" .. VERSION,
        sha256 = SOURCE_SHA,
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            return {
                -- the install build is the library only; tests get their own dir
                ENABLE_CJSON_TEST = "OFF",
                BUILD_SHARED_LIBS = (on["shared"] and "ON" or "OFF"),
                -- upstream Off, pinned so one prefix never gets two libcjson.*
                BUILD_SHARED_AND_STATIC_LIBS = "OFF",
                ENABLE_CJSON_UTILS = (on["utils"] and "ON" or "OFF"),
                -- left at upstream's default: its CHECK_C_COMPILER_FLAG() calls
                -- are answered from gcpkg's result table, so nothing is probed
                ENABLE_LOCALES = (on["locale"] and "ON" or "OFF"),
                ENABLE_TARGET_EXPORT = "ON",
                ENABLE_CJSON_VERSION_SO = "ON",
                ENABLE_CJSON_UNINSTALL = "OFF",
                ENABLE_FUZZING = "OFF",
                ENABLE_SANITIZERS = "OFF",
                ENABLE_SAFE_STACK = "OFF",
                ENABLE_VALGRIND = "OFF",
                CMAKE_BUILD_TYPE = "Release",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_BINDIR = "bin",
            }
        end,
    },
    exports = {
        -- upstream puts the headers in include/cjson but advertises only
        -- include/ from its own cJSONConfig.cmake (and both from libcjson.pc)
        includes = { "@PREFIX@/include/cjson", "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cjson" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local cjsondir = util.join(incdir, "cjson")
        local libdir = util.join(ctx.prefix, "lib")
        local docdir = util.join(ctx.prefix, "share", "doc", "cjson")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(vdir)

        assert(fs.isfile(util.join(cjsondir, "cJSON.h")),
               "gcpkg: cjson: include/cjson/cJSON.h missing")
        if on["utils"] then
            assert(fs.isfile(util.join(cjsondir, "cJSON_Utils.h")),
                   "gcpkg: cjson: include/cjson/cJSON_Utils.h missing")
        end

        local function have_lib(name, shared)
            local suffix = shared and ".so" or ".a"
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f == name .. suffix or
                    (shared and f:sub(1, #name + 4) == name .. ".so") then
                    return true
                end
            end
            return false
        end
        assert(have_lib("libcjson", on["shared"]),
               "gcpkg: cjson: libcjson." .. (on["shared"] and "so" or "a") ..
               " missing from lib/")
        if on["utils"] then
            assert(have_lib("libcjson_utils", on["shared"]),
                   "gcpkg: cjson: libcjson_utils." ..
                   (on["shared"] and "so" or "a") .. " missing from lib/")
        end

        if on["cmake-package"] then
            for _, f in ipairs({ "cJSONConfig.cmake", "cJSONConfigVersion.cmake",
                                 "cjson.cmake" }) do
                assert(fs.isfile(util.join(libdir, "cmake", "cJSON", f)),
                       "gcpkg: cjson: lib/cmake/cJSON/" .. f .. " missing")
            end
            if on["utils"] then
                assert(fs.isfile(util.join(libdir, "cmake", "cJSON",
                                           "cjson_utils.cmake")),
                       "gcpkg: cjson: lib/cmake/cJSON/cjson_utils.cmake missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(libdir, "pkgconfig", "libcjson.pc")
            assert(fs.isfile(pc), "gcpkg: cjson: lib/pkgconfig/libcjson.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("-lcjson", 1, true) and
                   text:find("Version: " .. VERSION, 1, true) and
                   text:find("-I", 1, true),
                   "gcpkg: cjson: libcjson.pc does not describe the install tree")
            if on["utils"] then
                assert(fs.isfile(util.join(libdir, "pkgconfig",
                                           "libcjson_utils.pc")),
                       "gcpkg: cjson: lib/pkgconfig/libcjson_utils.pc missing")
            end
        end

        if on["license"] then
            local lic = util.join(ctx.src, "LICENSE")
            assert(fs.isfile(lic), "gcpkg: cjson: LICENSE missing")
            fs.mkdirs(docdir)
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "LICENSE") },
                     { log = ctx.log })
        end

        if on["docs"] then
            fs.mkdirs(docdir)
            for _, f in ipairs({ "README.md", "CHANGELOG.md", "CONTRIBUTORS.md",
                                 "SECURITY.md" }) do
                local p = util.join(ctx.src, f)
                assert(fs.isfile(p), "gcpkg: cjson: " .. f .. " missing")
                ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
            end
        end

        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_unity_ctest_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "custom_compiler_flags=upstream default ON, but each flag sits behind " ..
                "a CHECK_C_COMPILER_FLAG() that gcpkg short-circuits through its " ..
                "result table -- no probe runs, so no -Werror/-Wconversion is ever " ..
                "added to the build or inherited by a consumer",
            "locale=support compiled in via ENABLE_LOCALES" ..
                (on["locale"] and " (on)" or " (off)"),
            "include_layout=headers land in include/cjson while upstream's own " ..
                "cJSONConfig.cmake advertises only <prefix>/include; libcjson.pc " ..
                "lists both -I<prefix>/include and -I<prefix>/include/cjson",
            "library=" .. (on["shared"] and "shared" or "static"),
            "utils=" .. (on["utils"] and
                "libcjson_utils built, installed and covered by 3 upstream tests" or
                "OFF"),
            "tests_framework=Unity, vendored in tests/unity, driven by CTest",
        }

        if on["tests"] then
            facts[#facts + 1] = "ctest_cases=" .. tostring(run_upstream_tests(ctx))
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "cjson_probe.cpp")
            fs.write(probe, PROBE)
            local libs = { "cjson" }
            if on["utils"] then libs[#libs + 1] = "cjson_utils" end
            local bin = cc.executable {
                sources = { probe },
                includes = { cjsondir, incdir },
                libdirs = { libdir },
                libs = libs,
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "cjson", cxx = true,
                output = util.join(vdir, "cjson_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "cjson-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: cjson: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg cjson ok=1", 1, true),
                   "gcpkg: cjson: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=parse + navigate (object/array/nested/bool), " ..
                "replace/append/add + unformatted/formatted print + re-parse, " ..
                "Duplicate + Compare, cJSONUtils_GetPointer, " ..
                "cJSONUtils_ApplyPatches, and a malformed document stopping at " ..
                "the reported offset"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "cjson-facts.txt"), table.concat(facts, "\n"))
    end,
}
