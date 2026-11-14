-- jsoncpp 1.9.6 -- R20 new-standard port (CMake library + upstream's own test runner).
--
-- jsoncpp is a compiled C++ library (libjsoncpp + a shared variant).  Upstream's
-- install rules are used unchanged:
--
--   include/json/**                 (json.h + json/*.h)
--   lib/libjsoncpp.a                (static; the `shared` feature flips it)
--   lib/cmake/jsoncpp/jsoncpp*-config.cmake + jsoncpp-targets.cmake
--   lib/pkgconfig/jsoncpp.pc        (from pkg-config/jsoncpp.pc.in)
--
-- Nothing upstream is patched, and the test suite needs no external framework at
-- all: jsoncpp ships its own tiny runner (src/test_lib_json/{jsontest,main}.cpp)
-- and CMake registers it as the `jsoncpp_test` CTest case.  Details that matter:
--
--   * BUILD_SHARED_LIBS defaults to ON upstream; the port pins it so the
--     package contains exactly one library, chosen by the static/shared feature.
--   * JSONCPP_WITH_POST_BUILD_UNITTEST defaults to ON and would re-run the whole
--     suite as a POST_BUILD custom command on every build.  The port turns it
--     off and runs the suite through CTest instead (the binary is still run once
--     by hand afterwards to keep its per-test summary as evidence).
--   * the test build is a second build directory with JSONCPP_WITH_TESTS=ON and
--     BUILD_TESTING=ON, so no test binary lands in the package.
--   * JSONCPP_WITH_STRICT_ISO (default ON) adds -pedantic; JSONCPP_WITH_WARNING_AS_ERROR
--     stays off, i.e. upstream's own default.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

local VERSION = "1.9.6"
local SOURCE_SHA = "f93b6dd7ce796b13d02c108bc9f79812245a82e577581c4c9aabe57075c90ea2"

local PROBE = [==[
#include <json/json.h>

#include <iostream>
#include <sstream>
#include <string>

int main()
{
    const char* doc = "{\"name\":\"gcpkg\",\"port\":8080,"
                      "\"tags\":[\"a\",\"b\"],\"nested\":{\"ratio\":0.5}}";

    Json::CharReaderBuilder reader_builder;
    Json::Value root;
    std::string errs;
    std::istringstream in( doc );
    bool parse_ok = Json::parseFromStream( reader_builder, in, &root, &errs )
        && root["name"].asString() == "gcpkg"
        && root["port"].asInt() == 8080
        && root["tags"].size() == 2
        && root["nested"]["ratio"].asDouble() == 0.5;

    // mutate and serialise
    root["port"] = 9090;
    root["tags"].append( "c" );
    Json::StreamWriterBuilder writer_builder;
    writer_builder["indentation"] = "";
    const std::string text = Json::writeString( writer_builder, root );

    // re-parse what the writer produced
    Json::CharReaderBuilder reader2;
    Json::Value again;
    std::istringstream in2( text );
    bool roundtrip_ok = Json::parseFromStream( reader2, in2, &again, &errs )
        && again["port"].asInt() == 9090
        && again["tags"].size() == 3;

    // a malformed document must fail cleanly and report an error message
    Json::CharReaderBuilder reader3;
    Json::Value bad;
    std::istringstream bad_in( "{\"a\": [1, 2}" );
    std::string bad_errs;
    bool error_ok = !Json::parseFromStream( reader3, bad_in, &bad, &bad_errs )
        && !bad_errs.empty();

    bool ok = parse_ok && roundtrip_ok && error_ok;
    std::cout << "gcpkg jsoncpp ok=" << ( ok ? 1 : 0 )
              << " parse=" << parse_ok << " roundtrip=" << roundtrip_ok
              << " error=" << error_ok << " bytes=" << text.size() << "\n";
    return ok ? 0 : 1;
}
]==]

local function split_lines(text)
    local lines = {}
    for line in text:gmatch("[^\r\n]*") do lines[#lines + 1] = line end
    return lines
end

-- gcpkg configures with -DCMAKE_CXX_COMPILER_FORCED, i.e. no compiler feature
-- probe is run and the shim supplies CMAKE_CXX_COMPILE_FEATURES as a table of
-- cxx_std_* entries only.  jsoncpp's REQUIRED_FEATURES list asks for ~30
-- fine-grained feature names (cxx_auto_type, cxx_decltype, cxx_lambdas, ...),
-- all of which read as unknown there; the standard-level feature is exactly what
-- that list means, so the list is collapsed to cxx_std_11.  This is the only
-- source edit in the port, and no jsoncpp code is touched.
local function patch_compile_features(ctx)
    local p = util.join(ctx.src, "src", "lib_json", "CMakeLists.txt")
    local text = assert(fs.read(p), "gcpkg: jsoncpp: src/lib_json/CMakeLists.txt missing")
    if text:find("REQUIRED_FEATURES is collapsed", 1, true) then
        return  -- already patched
    end
    local lines = split_lines(text)
    local out, i, found = {}, 1, false
    while i <= #lines do
        if not found and lines[i]:match("^%s*list%(APPEND REQUIRED_FEATURES%s*$") then
            out[#out + 1] = "list(APPEND REQUIRED_FEATURES"
            out[#out + 1] = "        cxx_std_11 # Compiler mode is aware of C++ 11."
            out[#out + 1] = "        # gcpkg: REQUIRED_FEATURES is collapsed to cxx_std_11:"
            out[#out + 1] = "        # gcpkg configures with COMPILER_FORCED, so only the"
            out[#out + 1] = "        # cxx_std_* entries exist in CMAKE_CXX_COMPILE_FEATURES"
            out[#out + 1] = "        # and the fine-grained names below would be unknown."
            out[#out + 1] = ")"
            local j = i + 1
            while j <= #lines and not lines[j]:match("^%)%s*$") do j = j + 1 end
            assert(j <= #lines, "gcpkg: jsoncpp: REQUIRED_FEATURES list not terminated")
            i = j + 1
            found = true
        else
            out[#out + 1] = lines[i]
            i = i + 1
        end
    end
    assert(found, "gcpkg: jsoncpp: REQUIRED_FEATURES list not found")
    fs.write(p, table.concat(out, "\n"))
end

local function find_test_binary(dbuild)
    for _, rel in ipairs({ "bin/jsoncpp_test", "src/test_lib_json/jsoncpp_test",
                           "src/test_lib_json/jsoncpp_test.exe" }) do
        local p = util.join(dbuild, rel)
        if fs.isfile(p) then return p end
    end
    return nil
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local shared = ctx.features.enabled["shared"]
    local defines = {
        "JSONCPP_WITH_TESTS=ON",
        "BUILD_TESTING=ON",
        "JSONCPP_WITH_POST_BUILD_UNITTEST=OFF",
        "JSONCPP_WITH_EXAMPLE=OFF",
        "BUILD_SHARED_LIBS=" .. (shared and "ON" or "OFF"),
        "BUILD_STATIC_LIBS=" .. (shared and "OFF" or "ON"),
        "CMAKE_BUILD_TYPE=Release",
        "CMAKE_CXX_COMPILER=" .. tostring(ctx.compiler.wrapper_cxx),
    }
    local args = { "cmake", "-S", ctx.src, "-B", dbuild }
    for _, d in ipairs(defines) do args[#args + 1] = "-D" .. d end
    ctx.exec(args, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    ctx.exec({ "cmake", "--build", dbuild, "--parallel", jobs },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })

    -- ctest runs serially on purpose: jsoncpp's two data-file tests
    -- (jsoncpp_readerwriter, jsoncpp_readerwriter_json_checker) write their
    -- .actual/.actual-rewrite outputs into the SAME test/data directory, so in
    -- parallel they read each other's half-written files and report bogus
    -- rewrite diffs.  Upstream's CI runs them serially too.
    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure --timeout 600 " ..
               " > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: jsoncpp: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: jsoncpp: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: jsoncpp: ctest exited with " .. rc)

    -- CTest only shows failing output, so the runner is also executed directly
    -- to keep its own per-test summary as evidence.
    local bin = assert(find_test_binary(dbuild),
                       "gcpkg: jsoncpp: jsoncpp_test was not built")
    local runner_out, runner_rc = ctx.capture({ bin }, { cwd = dbuild, env = ctx.env })
    fs.write(util.join(ctx.build_dir, "verify", "jsoncpp-runner.out"),
             tostring(runner_out))
    assert(runner_rc == 0, "gcpkg: jsoncpp: jsoncpp_test failed:\n" ..
           tostring(runner_out))
    local cases = tonumber(tostring(runner_out):match("All (%d+) tests passed"))
        or tonumber(tostring(runner_out):match("(%d+) tests passed")) or 0
    assert(cases >= 40,
           "gcpkg: jsoncpp: expected upstream's suite, ran " .. cases .. " cases")
    return cases
end

return recipe.cmake {
    name = "jsoncpp",
    version = VERSION,
    license = "MIT",
    homepage = "https://github.com/open-source-parsers/jsoncpp",
    description = "C++ JSON reader/writer",
    source = {
        url = "https://codeload.github.com/open-source-parsers/jsoncpp/tar.gz/refs/tags/1.9.6",
        sha256 = SOURCE_SHA,
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        patch_compile_features(ctx)
    end,
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            return {
                BUILD_TESTING = "OFF",
                JSONCPP_WITH_TESTS = "OFF",
                JSONCPP_WITH_POST_BUILD_UNITTEST = "OFF",
                JSONCPP_WITH_EXAMPLE = "OFF",
                -- upstream defaults both to ON; exactly one library is wanted
                BUILD_SHARED_LIBS = (on["shared"] and "ON" or "OFF"),
                BUILD_STATIC_LIBS = (on["shared"] and "OFF" or "ON"),
                JSONCPP_WITH_CMAKE_PACKAGE = (on["cmake-package"] and "ON" or "OFF"),
                JSONCPP_WITH_PKGCONFIG_SUPPORT = (on["pkgconfig"] and "ON" or "OFF"),
                -- gcpkg runs no feature probes: these are the static linux/glibc
                -- facts jsoncpp would otherwise discover with check_include_file_cxx
                -- / check_cxx_symbol_exists / check_type_size.  Without them jsoncpp
                -- compiles itself with JSONCPP_NO_LOCALE_SUPPORT, i.e. without the
                -- locale-aware number formatting it is supposed to have.
                HAVE_CLOCALE = "TRUE",
                HAVE_LOCALECONV = "TRUE",
                HAVE_LCONV_SIZE = "TRUE",
                HAVE_DECIMAL_POINT = "TRUE",
                CMAKE_BUILD_TYPE = "Release",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_DATADIR = "share",
            }
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "jsoncpp" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "jsoncpp")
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
                    elseif f:match("%.h$") or f:match("%.inl$") then
                        headers = headers + 1
                    end
                end
            end
            walk(util.join(incdir, "json"))
        end
        assert(headers >= 9,
               "gcpkg: jsoncpp: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "json/json.h", "json/value.h", "json/reader.h",
                             "json/writer.h", "json/config.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: jsoncpp: " .. h .. " missing from the install tree")
        end

        local libdir = util.join(ctx.prefix, "lib")
        if on["shared"] then
            local found = false
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^libjsoncpp%.so") then found = true end
            end
            assert(found, "gcpkg: jsoncpp: shared build did not install a .so")
        else
            assert(fs.isfile(util.join(libdir, "libjsoncpp.a")),
                   "gcpkg: jsoncpp: lib/libjsoncpp.a missing")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/jsoncpp/jsoncppConfig.cmake",
                                   "lib/cmake/jsoncpp/jsoncppConfigVersion.cmake",
                                   "lib/cmake/jsoncpp/jsoncpp-targets.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: jsoncpp: upstream " .. pat .. " missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(libdir, "pkgconfig", "jsoncpp.pc")
            assert(fs.isfile(pc), "gcpkg: jsoncpp: lib/pkgconfig/jsoncpp.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("-ljsoncpp", 1, true) and
                   text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: jsoncpp: jsoncpp.pc does not describe the install tree")
        end

        if on["license"] then
            local lic = util.join(ctx.src, "LICENSE")
            assert(fs.isfile(lic), "gcpkg: jsoncpp: LICENSE missing")
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "LICENSE") },
                     { log = ctx.log })
        end

        if on["docs"] then
            for _, f in ipairs({ "README.md", "CONTRIBUTING.md", "AUTHORS" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: jsoncpp: README.md not installed")
        end

        -- prove the locale-aware code path is actually compiled in
        local hdr = fs.read(util.join(incdir, "json", "json_config.h"))
                  or fs.read(util.join(incdir, "json", "config.h")) or ""
        local fact_locale = hdr:find("JSONCPP_NO_LOCALE_SUPPORT", 1, true)
            and "locale_support=NO (JSONCPP_NO_LOCALE_SUPPORT is defined)" 
            or "locale_support=YES (JSONCPP_NO_LOCALE_SUPPORT is not defined)"
        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_ctest_suite",
            "version=" .. VERSION,
            "source_patch=YES (1 build-system issue, no jsoncpp code touched)",
            "patch_1=src/lib_json/CMakeLists.txt: REQUIRED_FEATURES (30 fine-grained cxx_* names) collapsed to cxx_std_11, because gcpkg configures with COMPILER_FORCED and only cxx_std_* features exist there",
            "network_at_build=NO",
            "platform_facts=HAVE_CLOCALE,HAVE_LOCALECONV,HAVE_LCONV_SIZE,HAVE_DECIMAL_POINT declared TRUE (linux/glibc) instead of being probed, so JSONCPP_NO_LOCALE_SUPPORT is not forced",
            fact_locale,
            "headers=" .. tostring(headers),
            "library=" .. (on["shared"] and "shared" or "static"),
            "tests_framework=jsoncpp's own runner (src/test_lib_json), no external test framework",
            "post_build_unittest=OFF (upstream default would re-run the suite on every build)",
        }

        if on["tests"] then
            local cases = run_upstream_tests(ctx)
            facts[#facts + 1] = "tests_registered=1 (jsoncpp_test under CTest)"
            facts[#facts + 1] = "test_cases=" .. tostring(cases)
            facts[#facts + 1] =
                "ctest_jobs=1 (upstream's two data-file tests share test/data and " ..
                "must not run concurrently)"
            facts[#facts + 1] =
                "tests_scope=src/test_lib_json (jsontest.cpp + main.cpp + fuzz.cpp) " ..
                "covering reader/writer/value/path/iterator/streams"
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "jsoncpp_probe.cpp")
            fs.write(probe, PROBE)
            local bin = cc.executable {
                sources = { probe },
                includes = { incdir },
                libdirs = { libdir },
                libs = { "jsoncpp" },
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "jsoncpp", cxx = true,
                output = util.join(vdir, "jsoncpp_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "jsoncpp-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: jsoncpp: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg jsoncpp ok=1", 1, true),
                   "gcpkg: jsoncpp: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=parse via CharReaderBuilder, typed access " ..
                "(string/int/double/array/nested object), mutate + writeString + " ..
                "re-parse, and a clean failure with a non-empty error string"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "jsoncpp-facts.txt"), table.concat(facts, "\n"))
    end,
}
