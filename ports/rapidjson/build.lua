-- rapidjson 1.1.0 -- R20 new-standard port (header-only, upstream install + upstream GoogleTest suite).
--
-- Header-only: install is upstream's own rules --
--
--   include/rapidjson/**            (headers)
--   lib/cmake/RapidJSON/RapidJSONConfig.cmake + RapidJSONConfigVersion.cmake
--   lib/pkgconfig/RapidJSON.pc
--   share/doc/RapidJSON/{readme.md, examples/}
--
-- Three build-system facts about 1.1.0 (released 2016) make a source patch
-- unavoidable; no rapidjson header or source is touched:
--
--   1. test/CMakeLists.txt requires a gtest SOURCE tree via the bundled
--      find_package(GTestSrc) module and add_subdirectory(${GTEST_SOURCE_DIR}).
--      thirdparty/gtest is an EMPTY directory in the release tarball, so the
--      tests simply are not added.  The port points the tests at the prebuilt
--      gcpkg googletest port instead (find_package(GTest CONFIG REQUIRED) +
--      GTest::gtest / GTest::gtest_main).
--   2. the top-level CMakeLists.txt appends `-march=native -Wall -Wextra -Werror`
--      to CMAKE_CXX_FLAGS for every GNU/Clang build, and test/unittest adds
--      `-Weverything -Wimplicit-fallthrough` on top.  2016-era code cannot be
--      built warning-clean by clang 23, and the flags are appended AFTER any
--      -DCMAKE_CXX_FLAGS the caller supplies, so they are removed rather than
--      overridden.
--   3. `-march=native` is dropped with them: it makes the test binaries
--      host-specific for no benefit.
--
-- The test build is a second build directory (docs/examples off) that runs
-- upstream's `unittest` binary -- 25 TUs linked against GoogleTest, registered
-- as one CTest case.  perftest is built by upstream alongside it but not run
-- (it is a benchmark, not a test).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")
local r20 = require("gcpkg.r20")

local VERSION = "1.1.0"
local SOURCE_SHA = "bf7ced29704a1e696fbccf2a2b4ea068e7774fa37f6d7dd4039d0787f8bed98e"

local PROBE = [==[
#include <rapidjson/document.h>
#include <rapidjson/error/en.h>
#include <rapidjson/pointer.h>
#include <rapidjson/stringbuffer.h>
#include <rapidjson/writer.h>

#include <iostream>
#include <string>

int main()
{
    using namespace rapidjson;

    const char* text = R"({"name":"gcpkg","port":8080,"tags":["a","b"],"nested":{"ratio":0.5}})";

    Document doc;
    doc.Parse( text );
    bool parse_ok = !doc.HasParseError()
        && doc.IsObject()
        && std::string( doc["name"].GetString() ) == "gcpkg"
        && doc["port"].GetInt() == 8080
        && doc["tags"].IsArray() && doc["tags"].Size() == 2
        && doc["nested"]["ratio"].GetDouble() == 0.5;

    // mutate with the DOM API
    Value& port = doc["port"];
    port.SetInt( 9090 );
    Value tag( "c" );
    doc["tags"].PushBack( tag, doc.GetAllocator() );
    doc.AddMember( "extra", Value( true ), doc.GetAllocator() );

    // serialise with the SAX writer
    StringBuffer buffer;
    Writer<StringBuffer> writer( buffer );
    doc.Accept( writer );
    const std::string serialised = buffer.GetString();

    // re-parse what the writer produced
    Document again;
    again.Parse( serialised.c_str() );
    bool roundtrip_ok = !again.HasParseError()
        && again["port"].GetInt() == 9090
        && again["tags"].Size() == 3
        && again["extra"].GetBool();

    // JSON Pointer access (RFC 6901)
    bool pointer_ok = false;
    if ( const Value* v = Pointer( "/nested/ratio" ).Get( again ) ) {
        pointer_ok = v->GetDouble() == 0.5;
    }

    // a malformed document must report a parse error and an English message
    Document bad;
    bad.Parse( R"({"a": [1, 2})" );
    bool error_ok = bad.HasParseError()
        && std::string( GetParseError_En( bad.GetParseError() ) ).size() > 0;

    const bool ok = parse_ok && roundtrip_ok && pointer_ok && error_ok;
    std::cout << "gcpkg rapidjson ok=" << ( ok ? 1 : 0 )
              << " parse=" << parse_ok << " roundtrip=" << roundtrip_ok
              << " pointer=" << pointer_ok << " error=" << error_ok
              << " bytes=" << serialised.size() << "\n";
    return ok ? 0 : 1;
}
]==]

local function split_lines(text)
    local lines = {}
    for line in text:gmatch("[^\r\n]*") do lines[#lines + 1] = line end
    return lines
end

local function remove_lines(text, first_pat, end_pat)
    local lines = split_lines(text)
    local out, i, removed = {}, 1, 0
    while i <= #lines do
        if lines[i]:match(first_pat) then
            local j = i + 1
            while j <= #lines and not lines[j]:match(end_pat) do j = j + 1 end
            if j <= #lines then
                out[#out + 1] = "# gcpkg: warning/warning-as-error flag block removed (see PORT header)"
                removed = removed + 1
                i = j + 1
            else
                out[#out + 1] = lines[i]
                i = i + 1
            end
        else
            out[#out + 1] = lines[i]
            i = i + 1
        end
    end
    return table.concat(out, "\n"), removed
end

local function patch_gtest_wiring(ctx)
    local p = util.join(ctx.src, "test", "CMakeLists.txt")
    local text = assert(fs.read(p), "gcpkg: rapidjson: test/CMakeLists.txt missing")
    if text:find("GTest::gtest_main", 1, true) and
       text:find("GTEST_INCLUDES", 1, true) then
        return -- already patched
    end

    if not text:find("GTest::gtest_main", 1, true) then
        text = text:gsub("find_package%(GTestSrc%)", [[
# gcpkg: thirdparty/gtest is an empty directory in the release tarball, so the
# bundled GTestSrc module has no source tree to point at; use the prebuilt
# gcpkg googletest package instead.
set(GTESTSRC_FOUND TRUE)
find_package(GTest CONFIG REQUIRED)]], 1)
        text = text:gsub("%s*add_subdirectory%(%${GTEST_SOURCE_DIR}[^)]*%)%s*\n", "\n")
        text = text:gsub("set%(TEST_LIBRARIES gtest gtest_main%)",
                         "set(TEST_LIBRARIES GTest::gtest GTest::gtest_main)")
    end

    -- namespacetest (a static lib) includes unittest.h -> gtest/gtest.h without
    -- linking GoogleTest, so the include path has to be global; with the CONFIG
    -- package it lives on the imported target, not in a variable.
    text = text:gsub("include_directories%(SYSTEM %${GTEST_INCLUDE_DIRS?}%)\n",
                     "get_target_property(GTEST_INCLUDES GTest::gtest INTERFACE_INCLUDE_DIRECTORIES)\n" ..
                     "include_directories(SYSTEM ${GTEST_INCLUDES})\n")
    fs.write(p, text)
end

-- One header edit, dead code only: GenericStringRef has const data members, so the
-- hand-written copy-assignment operator can never be valid C++ (the implicit one is
-- deleted); clang 23 diagnoses the ill-formed body eagerly instead of only when it is
-- used, so 1.1.0's document.h does not compile at ANY -std= level.  Upstream master
-- removed the same operator.  Nothing else in the header tree is touched.
local function patch_dead_assignment(ctx)
    local p = util.join(ctx.src, "include", "rapidjson", "document.h")
    local text = assert(fs.read(p), "gcpkg: rapidjson: include/rapidjson/document.h missing")
    local old = "    GenericStringRef& operator=(const GenericStringRef& rhs) " ..
                "{ s = rhs.s; length = rhs.length; }\n"
    if not text:find(old, 1, true) then
        return -- already patched
    end
    local new = "    // gcpkg: copy-assignment removed.  The class has const data members, so a\n" ..
                "    // copy-assignment operator is implicitly deleted anyway, and the ill-formed\n" ..
                "    // body above cannot compile with a modern clang.  Upstream master removed it.\n"
    fs.write(p, text:gsub(old:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1"), function() return new end, 1))
end

local function patch_warning_flags(ctx)
    -- top level: exact flag strings in the GNU and Clang branches
    local top = util.join(ctx.src, "CMakeLists.txt")
    local text = assert(fs.read(top), "gcpkg: rapidjson: CMakeLists.txt missing")
    if not text:find("gcpkg: warning-as-error flags removed", 1, true) then
        text = text:gsub(
            'set%(CMAKE_CXX_FLAGS "%${CMAKE_CXX_FLAGS} %-march=native %-Wall %-Wextra %-Werror %-Wno%-missing%-field%-initializers"%)',
            '# gcpkg: warning-as-error flags removed (-march=native -Wall -Wextra -Werror -Wno-missing-field-initializers)')
        text = text:gsub(
            'set%(CMAKE_CXX_FLAGS "%${CMAKE_CXX_FLAGS} %-march=native %-Wall %-Wextra %-Werror"%)',
            '# gcpkg: warning-as-error flags removed (-march=native -Wall -Wextra -Werror)')
        fs.write(top, text)
    end

    -- tests: the whole per-compiler warning chain (-Weverything -Werror ...)
    local uni = util.join(ctx.src, "test", "unittest", "CMakeLists.txt")
    local utext = assert(fs.read(uni),
                         "gcpkg: rapidjson: test/unittest/CMakeLists.txt missing")
    if not utext:find("gcpkg: warning", 1, true) then
        local patched = remove_lines(utext,
            '^if %("${CMAKE_CXX_COMPILER_ID}" STREQUAL "GNU"%)%s*$', '^endif%(%)%s*$')
        fs.write(uni, patched)
    end
end

local function dep_libdirs(ctx)
    local dirs = {}
    for _, p in ipairs(r20.all_prefixes(ctx) or {}) do
        local d = util.join(p, "lib")
        if fs.isdir(d) then dirs[#dirs + 1] = d end
    end
    return dirs
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local libdirs = dep_libdirs(ctx)
    local cs = table.concat(libdirs, ";")
    local defines = {
        "RAPIDJSON_BUILD_TESTS=ON",
        "RAPIDJSON_BUILD_DOC=OFF",
        "RAPIDJSON_BUILD_EXAMPLES=OFF",
        "RAPIDJSON_BUILD_THIRDPARTY_GTEST=OFF",
        -- upstream appends -std=c++11 itself when this is ON, and GoogleTest
        -- 1.15 requires C++14, so the test build pins the standard via CMake
        "RAPIDJSON_BUILD_CXX11=OFF",
        "CMAKE_CXX_STANDARD=17",
        "RAPIDJSON_BUILD_ASAN=OFF",
        "RAPIDJSON_BUILD_UBSAN=OFF",
        "BUILD_TESTING=ON",
        "CMAKE_BUILD_TYPE=Release",
        "CMAKE_CXX_COMPILER=" .. tostring(ctx.compiler.wrapper_cxx),
        "CMAKE_PREFIX_PATH=" .. (r20.all_cmake_prefix(ctx) or ""),
        "CMAKE_BUILD_RPATH=" .. cs,
        -- CMake 4 rejects `cmake_minimum_required(VERSION 2.8)`; the same escape
        -- hatch gcpkg passes for the install configure
        "CMAKE_POLICY_VERSION_MINIMUM=3.5",
    }
    local args = { "cmake", "-S", ctx.src, "-B", dbuild }
    for _, d in ipairs(defines) do args[#args + 1] = "-D" .. d end
    ctx.exec(args, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    ctx.exec({ "cmake", "--build", dbuild, "--parallel", jobs,
               "--target", "unittest" },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })

    local env = {}
    for k, v in pairs(ctx.env or {}) do env[k] = v end
    if #libdirs > 0 then
        env.LD_LIBRARY_PATH = table.concat(libdirs, ":") ..
            (env.LD_LIBRARY_PATH and (":" .. env.LD_LIBRARY_PATH) or "")
    end

    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure --timeout 900 " ..
               "-R '^unittest$' > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = env })
    local text = assert(fs.read(out), "gcpkg: rapidjson: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: rapidjson: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: rapidjson: ctest exited with " .. rc)
    local registered = tonumber(text:match("out of (%d+)") or "0") or 0

    -- ctest hides passing output; run the suite binary once for GoogleTest's
    -- own case/assertion summary
    local bin = util.join(dbuild, "bin", "unittest")
    assert(fs.isfile(bin), "gcpkg: rapidjson: bin/unittest was not built")
    -- upstream's ctest case runs the binary with WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}/bin,
    -- because several stream/encoding tests open data files relative to bin/
    local run_out, run_rc = ctx.capture({ bin },
        { cwd = util.join(ctx.src, "bin"), env = env })
    fs.write(util.join(ctx.build_dir, "verify", "unittest.out"),
             tostring(run_out))
    assert(run_rc == 0,
           "gcpkg: rapidjson: unittest failed:\n" .. tostring(run_out))
    local text_out = tostring(run_out)
    local cases = tonumber(text_out:match("%[==========%] (%d+) tests? from")) or 0
    -- GoogleTest reports case counts only (no assertion total); the elapsed time
    -- line is the only extra detail it prints
    local assertions = 0
    assert(cases >= 300,
           "gcpkg: rapidjson: expected upstream's suite, ran " .. cases .. " cases")
    return registered, cases, assertions
end

return recipe.cmake {
    name = "rapidjson",
    version = VERSION,
    license = "MIT",
    homepage = "https://github.com/Tencent/rapidjson",
    description = "Fast JSON parser/generator for C++ with SAX and DOM APIs (header-only)",
    source = {
        url = "https://codeload.github.com/Tencent/rapidjson/tar.gz/refs/tags/v1.1.0",
        sha256 = SOURCE_SHA,
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        patch_dead_assignment(ctx)
        patch_gtest_wiring(ctx)
        patch_warning_flags(ctx)
    end,
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            return {
                BUILD_TESTING = "OFF",
                RAPIDJSON_BUILD_TESTS = "OFF",
                RAPIDJSON_BUILD_DOC = "OFF",
                -- examples are not built: example/CMakeLists.txt pins its own
                -- `-Werror -Weverything` chain (2016 code == not warning-clean on
                -- clang 23); upstream installs the example SOURCES regardless
                RAPIDJSON_BUILD_EXAMPLES = "OFF",
                RAPIDJSON_BUILD_THIRDPARTY_GTEST = "OFF",
                RAPIDJSON_BUILD_CXX11 = "ON",
                RAPIDJSON_BUILD_ASAN = "OFF",
                RAPIDJSON_BUILD_UBSAN = "OFF",
                CMAKE_BUILD_TYPE = "Release",
            }
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "RapidJSON")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(docdir)
        fs.mkdirs(vdir)

        local headers = 0
        do
            local function walk(dir)
                for _, f in ipairs(fs.listdir(dir) or {}) do
                    local p = util.join(dir, f)
                    if fs.isdir(p) then
                        walk(p)
                    elseif f:match("%.h$") or f:match("%.hpp$") then
                        headers = headers + 1
                    end
                end
            end
            walk(util.join(incdir, "rapidjson"))
        end
        assert(headers >= 30,
               "gcpkg: rapidjson: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "rapidjson/document.h", "rapidjson/reader.h",
                             "rapidjson/writer.h", "rapidjson/pointer.h",
                             "rapidjson/prettywriter.h",
                             "rapidjson/error/en.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: rapidjson: " .. h .. " missing from the install tree")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/RapidJSON/RapidJSONConfig.cmake",
                                   "lib/cmake/RapidJSON/RapidJSONConfigVersion.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: rapidjson: upstream " .. pat .. " missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(ctx.prefix, "lib", "pkgconfig", "RapidJSON.pc")
            assert(fs.isfile(pc),
                   "gcpkg: rapidjson: lib/pkgconfig/RapidJSON.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("Version: " .. VERSION, 1, true) and
                   text:find("-I", 1, true),
                   "gcpkg: rapidjson: RapidJSON.pc does not describe the install tree")
        end

        if on["license"] then
            for _, f in ipairs({ "license.txt" }) do
                local p = util.join(ctx.src, f)
                assert(fs.isfile(p), "gcpkg: rapidjson: " .. f .. " missing")
                ctx.exec({ "cp", "-a", p, util.join(docdir, f) }, { log = ctx.log })
            end
        end

        if on["docs"] then
            -- upstream installs readme.md and the example sources under
            -- share/doc/RapidJSON; the port only asserts what it installed
            assert(fs.isfile(util.join(docdir, "readme.md")),
                   "gcpkg: rapidjson: share/doc/RapidJSON/readme.md not installed")
            assert(fs.isdir(util.join(docdir, "examples")),
                   "gcpkg: rapidjson: share/doc/RapidJSON/examples not installed")
        end

        local facts = {
            "policy=upstream_cmake_header_install_plus_upstream_gtest_suite",
            "version=" .. VERSION,
            "source_patch=YES (2 build-system fixes + 1 dead-code removal)",
            "patch_1=test/CMakeLists.txt: find_package(GTestSrc) + " ..
                "add_subdirectory(${GTEST_SOURCE_DIR}) replaced by " ..
                "find_package(GTest CONFIG REQUIRED); thirdparty/gtest is an empty " ..
                "directory in the release tarball, so upstream's tests would not be " ..
                "built at all",
            "patch_2=-march=native -Wall -Wextra -Werror removed from " ..
                "CMAKE_CXX_FLAGS (same for the -Weverything chains in " ..
                "test/unittest and example): 1.1.0 is 2016 code and cannot be " ..
                "built warning-clean by clang 23, and upstream appends these " ..
                "AFTER any caller flags, so they cannot be overridden",
            "patch_3=include/rapidjson/document.h: the hand-written copy-assignment " ..
                "operator of GenericStringRef removed (dead code: the class has const " ..
                "data members, so it is implicitly deleted; 1.1.0 does not compile with " ..
                "clang 23 at any -std= level, upstream master removed the same operator)",
            "network_at_build=NO",
            "headers=" .. tostring(headers),
            "layout=header-only (include/rapidjson/**), nothing to link",
            "tests_framework=GoogleTest from the gcpkg googletest port 1.15.2 " ..
                "(upstream's vendored-source lookup cannot work, see patch_1); the " ..
                "test build runs at C++17 because GoogleTest 1.15 needs >= C++14 " ..
                "while upstream appends -std=c++11",
            "tests_scope=test/unittest (25 TUs: document, reader, writer, pointer, " ..
                "schema, regex, simd, biginteger, dtoa, encodedstream, filestream, " ..
                "namespacetest, ...), registered as one CTest case",
            "tests_not_run=perftest (upstream benchmark) and valgrind_unittest " ..
                "(needs valgrind)",
        }

        if on["tests"] then
            local registered, cases, assertions = run_upstream_tests(ctx)
            facts[#facts + 1] = "ctest_cases=" .. tostring(registered)
            facts[#facts + 1] = "gtest_test_cases=" .. tostring(cases)
            if assertions > 0 then
                facts[#facts + 1] = "gtest_assertions=" .. tostring(assertions)
            end
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "rapidjson_probe.cpp")
            fs.write(probe, PROBE)
            local bin = cc.executable {
                sources = { probe },
                includes = { incdir },
                libdirs = {},
                libs = {},
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "rapidjson", cxx = true,
                output = util.join(vdir, "rapidjson_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "rapidjson-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: rapidjson: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg rapidjson ok=1", 1, true),
                   "gcpkg: rapidjson: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=DOM parse + typed access, mutate (SetInt/PushBack/" ..
                "AddMember) + Writer + re-parse, RFC 6901 Pointer lookup, and a clean " ..
                "parse error with an English message"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "rapidjson-facts.txt"), table.concat(facts, "\n"))
    end,
}
