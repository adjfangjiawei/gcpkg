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
--   * the `tests` feature is upstream's JSONCPP_WITH_TESTS/BUILD_TESTING, so the
--     suite is built in the same build directory as the library (no second
--     configure) and the port writes no cmake command of its own.
--   * upstream's four locale checks (clocale / localeconv / lconv /
--     lconv.decimal_point) are answered from the one gcpkg platform probe; the
--     port declares none of them.
--   * JSONCPP_WITH_STRICT_ISO (default ON) adds -pedantic; JSONCPP_WITH_WARNING_AS_ERROR
--     stays off, i.e. upstream's own default.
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

local function find_test_binary(dbuild)
    for _, rel in ipairs({ "bin/jsoncpp_test", "src/test_lib_json/jsoncpp_test",
                           "src/test_lib_json/jsoncpp_test.exe" }) do
        local p = util.join(dbuild, rel)
        if fs.isfile(p) then return p end
    end
    return nil
end

local function run_upstream_tests(ctx)
    -- Built in the same build directory as the library: the `tests` feature is
    -- upstream's JSONCPP_WITH_TESTS/BUILD_TESTING, so there is no second
    -- configure and the port writes no cmake command of its own.
    local out = util.join(ctx.build_dir, "ctest.out")
    -- ctest runs serially on purpose: jsoncpp's two data-file tests
    -- (jsoncpp_readerwriter, jsoncpp_readerwriter_json_checker) write their
    -- .actual/.actual-rewrite outputs into the SAME test/data directory, so in
    -- parallel they read each other's half-written files and report bogus
    -- rewrite diffs.  Upstream's CI runs them serially too.
    ctx.exec({ "sh", "-c",
               "cd " .. ctx.build_dir .. " && ctest --output-on-failure " ..
               "--timeout 600 > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: jsoncpp: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: jsoncpp: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: jsoncpp: ctest exited with " .. rc)

    -- CTest only shows failing output, so the runner is also executed directly
    -- to keep its own per-test summary as evidence.
    local bin = assert(find_test_binary(ctx.build_dir),
                       "gcpkg: jsoncpp: jsoncpp_test was not built")
    local runner_out, runner_rc = ctx.capture({ bin },
                                              { cwd = ctx.build_dir, env = ctx.env })
    fs.mkdirs(util.join(ctx.build_dir, "verify"))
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
    -- No source patch: upstream's fine-grained cxx_* features are all in the
    -- shim's feature table now, and cxx_std_* is translated to CXX_STANDARD, so
    -- jsoncpp's REQUIRED_FEATURES list works as written.
    cmake = {
        -- Every entry is either driven by a feature of the same meaning or is a
        -- path/build-type decision.  jsoncpp's platform facts (clocale,
        -- localeconv, lconv, decimal_point) are NOT declared here: gcpkg's probe
        -- answers check_include_file_cxx / check_cxx_symbol_exists /
        -- check_type_size / check_struct_has_member from its fact table.
        defines = function(ctx)
            local on = ctx.features.enabled
            return {
                BUILD_TESTING = (on["tests"] and "ON" or "OFF"),
                JSONCPP_WITH_TESTS = (on["tests"] and "ON" or "OFF"),
                -- upstream defaults both to ON; exactly one library is wanted
                BUILD_SHARED_LIBS = (on["shared"] and "ON" or "OFF"),
                BUILD_STATIC_LIBS = (on["shared"] and "OFF" or "ON"),
                JSONCPP_WITH_CMAKE_PACKAGE = (on["cmake-package"] and "ON" or "OFF"),
                JSONCPP_WITH_PKGCONFIG_SUPPORT = (on["pkgconfig"] and "ON" or "OFF"),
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

        -- Prove the locale-aware code path is really compiled in.  Upstream
        -- defines JSONCPP_NO_LOCALE_SUPPORT for the library target only when one
        -- of its four checks fails; gcpkg answers those four from the platform
        -- probe, so the define must be absent from the library's flags.
        local libcm = util.join(ctx.build_dir, "src", "lib_json", "CMakeFiles")
        local flag_files, no_locale = 0, false
        for _, d in ipairs(fs.listdir(libcm) or {}) do
            local fm = util.join(libcm, d, "flags.make")
            if fs.isfile(fm) then
                flag_files = flag_files + 1
                if (fs.read(fm) or ""):find("JSONCPP_NO_LOCALE_SUPPORT", 1, true) then
                    no_locale = true
                end
            end
        end
        if flag_files == 0 then
            local ccjson = util.join(ctx.build_dir, "compile_commands.json")
            local text = fs.read(ccjson) or ""
            if text:find("json_reader.cpp", 1, true) then
                flag_files = 1
                if text:find("JSONCPP_NO_LOCALE_SUPPORT", 1, true) then
                    no_locale = true
                end
            end
        end
        assert(flag_files > 0, "gcpkg: jsoncpp: no library compile flags to inspect")
        assert(not no_locale,
               "gcpkg: jsoncpp: upstream compiled JSONCPP_NO_LOCALE_SUPPORT even though " ..
               "the platform probe reports clocale/localeconv/lconv/lconv.decimal_point")
        local fact_locale = "locale_support=YES (no JSONCPP_NO_LOCALE_SUPPORT in " ..
            flag_files .. " library flag files)"
        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_ctest_suite",
            "version=" .. VERSION,
            "source_patch=NO (upstream src/lib_json/CMakeLists.txt builds as written: the shim's CMAKE_CXX_COMPILE_FEATURES table contains the fine-grained cxx_* names its REQUIRED_FEATURES list asks for)",
            "network_at_build=NO",
            "platform_facts=HAVE_CLOCALE,HAVE_LOCALECONV,HAVE_LCONV_SIZE,HAVE_DECIMAL_POINT answered from the one gcpkg platform probe (clocale, localeconv, struct lconv, lconv.decimal_point); the port declares none of them",
            fact_locale,
            "headers=" .. tostring(headers),
            "library=" .. (on["shared"] and "shared" or "static"),
            "tests_framework=jsoncpp's own runner (src/test_lib_json), no external test framework",
            "post_build_unittest=ON (upstream default, left alone: jsoncpp runs its suite once as the library's POST_BUILD step and the port runs it again under CTest)",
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
