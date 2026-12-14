-- tomlplusplus 3.4.0 -- R20 new-standard port (header-only; CMake install + meson test suite).
--
-- toml++ is a header-only C++17 TOML parser/serializer.  The two halves of
-- upstream are used as they are:
--
--   * install: CMake.  cmake/install-rules.cmake installs the include/ tree
--     (51 headers) and a real CMake package
--     (lib/cmake/tomlplusplus/tomlplusplus{Config,ConfigVersion,Targets}.cmake),
--     plus toml++.natvis/cpp.hint in share/tomlplusplus.  Upstream ships no
--     .pc file, so this port does not claim one.
--   * tests: meson.  3.4.0 has no CMake test rules at all -- tests/meson.build
--     is the only test build.  It compiles 30 test TUs (parsing/*, manipulating/*,
--     conformance_*, at_path, path, visit, for_each, formatters, impl_toml,
--     user_feedback, using_iterators, windows_compat, odr_test_*) into one
--     tomlplusplus_tests binary and registers nine `meson test` invocations, one
--     per locale (C, en_US.utf8, ja_JP.utf8, it_IT.utf8, tr_TR.utf8, fi_FI.utf8,
--     fr_FR.utf8, zh_CN.utf8, de_DE.utf8).
--
-- So the test step runs `meson setup/compile/test` in a second directory
-- (tests-meson) while CMake owns the package.  Nothing upstream is patched.
--
-- Two environment notes:
--
--   * -Duse_vendored_libs=true (upstream's default) makes the tests use the
--     Catch2 v2.13.10 single header vendored in vendor/catch.hpp.  That is
--     deliberate: toml++ 3.4.0's tests are written against the Catch2 **v2**
--     API, while the gcpkg catch2 port is v3.x.  The vendored header ships
--     inside the tarball, so nothing is downloaded.
--   * the eight non-C locale invocations need locale data that a minimal
--     container does not have (this host has only C/C.utf8/POSIX, and the
--     binary aborts in std::locale before running an assertion).  The port
--     therefore generates those locales into the build directory with
--     localedef (the host's /usr/share/i18n/locales is read-only input) and
--     points the test run at them through LOCPATH.  No system state is touched
--     and all nine upstream invocations still execute.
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
local VERSION = "3.4.0"
local SOURCE_SHA = "8517f65938a4faae9ccf8ebb36631a38c1cadfb5efa85d9a72e15b9e97d25155"

-- the locales upstream's tests/meson.build registers (C is always available)
local EXTRA_LOCALES = {
    "en_US.utf8", "ja_JP.utf8", "it_IT.utf8", "tr_TR.utf8",
    "fi_FI.utf8", "fr_FR.utf8", "zh_CN.utf8", "de_DE.utf8",
}

local PROBE = [==[
#include <toml++/toml.hpp>

#include <iostream>
#include <sstream>
#include <string>
#include <string_view>

using namespace std::string_view_literals;

int main()
{
    constexpr auto doc = R"(
title = "gcpkg"
answer = 42
pi = 3.5
enabled = true
tags = ["a", "b", "c"]

[server]
host = "localhost"
port = 8080

[[server.endpoints]]
path = "/health"

[[server.endpoints]]
path = "/metrics"
)"sv;

    toml::table tbl = toml::parse( doc );

    bool parse_ok = tbl["title"].value_or( std::string_view{} ) == "gcpkg"
        && tbl["answer"].value_or( 0 ) == 42
        && tbl["pi"].value_or( 0.0 ) == 3.5
        && tbl["enabled"].value_or( false )
        && tbl["tags"].as_array() != nullptr
        && tbl["tags"].as_array()->size() == 3;

    const toml::table* server = tbl["server"].as_table();
    bool nested_ok = server != nullptr
        && ( *server )["host"].value_or( std::string_view{} ) == "localhost"
        && ( *server )["port"].value_or( 0 ) == 8080
        && ( *server )["endpoints"].as_array() != nullptr
        && ( *server )["endpoints"].as_array()->size() == 2;

    // mutate, serialize, re-parse
    tbl.insert_or_assign( "answer", 43 );
    std::ostringstream ss;
    ss << tbl;
    const std::string text = ss.str();
    toml::table again = toml::parse( text );
    bool roundtrip_ok = again["answer"].value_or( 0 ) == 43
        && again["server"]["port"].value_or( 0 ) == 8080
        && again["server"]["endpoints"].as_array()->size() == 2;

    // a malformed document must raise toml::parse_error
    bool error_ok = false;
    try {
        toml::parse( "a = 1\nb = \n"sv );
    } catch ( const toml::parse_error& e ) {
        error_ok = !e.description().empty();
    }

    bool ok = parse_ok && nested_ok && roundtrip_ok && error_ok;
    std::cout << "gcpkg tomlplusplus ok=" << ( ok ? 1 : 0 )
              << " parse=" << parse_ok << " nested=" << nested_ok
              << " roundtrip=" << roundtrip_ok << " error=" << error_ok
              << " bytes=" << text.size() << "\n";
    return ok ? 0 : 1;
}
]==]

local function count_headers(dir)
    local n = 0
    for _, f in ipairs(fs.listdir(dir) or {}) do
        local p = util.join(dir, f)
        if fs.isdir(p) then
            n = n + count_headers(p)
        elseif f:match("%.hpp$") or f:match("%.h$") or f:match("%.inl$") then
            n = n + 1
        end
    end
    return n
end

-- localedef writes compiled locale data into the build dir; LOCPATH then makes
-- setlocale() find them without installing anything system-wide.
local function generate_locales(ctx, localedir)
    fs.mkdirs(localedir)
    local generated, missing = {}, {}
    for _, loc in ipairs(EXTRA_LOCALES) do
        local base = loc:gsub("%.utf8$", "")
        local out, rc = ctx.capture({ "localedef", "-i", base, "-f", "UTF-8",
                                      util.join(localedir, loc) },
                                    { cwd = ctx.build_dir, env = ctx.env })
        if rc == 0 then
            generated[#generated + 1] = loc
        else
            missing[#missing + 1] = loc .. " (" .. tostring(out):gsub("%s+$", "") .. ")"
        end
    end
    assert(#missing == 0,
           "gcpkg: tomlplusplus: localedef could not generate " ..
           table.concat(missing, ", ") ..
           " -- upstream registers one test invocation per locale")
    return generated
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local mbuild = util.join(ctx.build_dir, "tests-meson")
    local localedir = util.join(ctx.build_dir, "verify", "locales")
    local generated = generate_locales(ctx, localedir)

    local env = {}
    for k, v in pairs(ctx.env or {}) do env[k] = v end
    if #generated > 0 then
        env.LOCPATH = localedir ..
            (env.LOCPATH and (":" .. env.LOCPATH) or "")
    end

    local mesonMod = ctx.use("plugins/systems/meson")
    local mesonBin = (mesonMod and mesonMod.resolve_bin and mesonMod.resolve_bin(mbuild)) or "meson"
    ctx.exec({ mesonBin, "setup", mbuild, ctx.src,
               "-Dbuild_tests=true",
               "-Duse_vendored_libs=false",
               "-Dbuildtype=release",
               "--libdir=lib",
               "--wrap-mode=nodownload" },
             { cwd = ctx.src, log = ctx.log, env = env })
    ctx.exec({ mesonBin, "compile", "-C", mbuild, "-j", jobs },
             { cwd = ctx.src, log = ctx.log, env = env })

    local out = util.join(ctx.build_dir, "meson-test.out")
    local argline = { mesonBin, "test", "-C", mbuild, "--print-errorlogs",
                      "--timeout-multiplier", "4", "-j", jobs }
    local quoted = {}
    for _, a in ipairs(argline) do quoted[#quoted + 1] = "'" .. a .. "'" end
    ctx.exec({ "sh", "-c",
               "LOCPATH=" .. localedir .. " " .. table.concat(quoted, " ") ..
               " > " .. out .. " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
             { cwd = ctx.build_dir, log = ctx.log, env = env })
    local text = assert(fs.read(out), "gcpkg: tomlplusplus: missing meson test output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")

    local function num(pattern)
        return tonumber(text:match(pattern) or "0") or 0
    end
    local ok = num("Ok:%s+(%d+)")
    local fail = num("Fail:%s+(%d+)")
    local timeout = num("Timeout:%s+(%d+)")
    assert(fail == 0 and timeout == 0,
           "gcpkg: tomlplusplus: upstream suite did not pass (ok=" .. ok ..
           " fail=" .. fail .. " timeout=" .. timeout .. "):\n" .. text)
    assert(rc == "0", "gcpkg: tomlplusplus: meson test exited with " .. rc ..
           ":\n" .. text)
    assert(ok == 9,
           "gcpkg: tomlplusplus: expected all nine upstream locale invocations, " ..
           "ran " .. ok .. ":\n" .. text)

    -- meson only prints a test's output when it fails, so the suite binary is
    -- run once more by hand; its console reporter prints Catch2's own summary
    -- ("All tests passed (N assertions in M test cases)").  The Catch2 copy
    -- vendored in vendor/catch.hpp only ships compact/console/junit/xml, there
    -- is no TAP reporter.
    local bin = util.join(mbuild, "tests", "tomlplusplus_tests")
    assert(fs.isfile(bin), "gcpkg: tomlplusplus: tomlplusplus_tests was not built")
    local console_env = {}
    for k, v in pairs(env) do console_env[k] = v end
    console_env.LC_ALL = "C"
    -- the test binary links the impl library meson just built
    console_env.LD_LIBRARY_PATH = util.join(mbuild, "src") ..
        (console_env.LD_LIBRARY_PATH and (":" .. console_env.LD_LIBRARY_PATH) or "")
    local out2, rc2 = ctx.capture({ bin },
        { cwd = util.join(mbuild, "tests"), env = console_env })
    local text2 = tostring(out2)
    fs.write(util.join(ctx.build_dir, "verify", "tomlplusplus-console.out"), text2)
    assert(rc2 == 0, "gcpkg: tomlplusplus: tomlplusplus_tests failed:\n" .. text2)
    assert(text2:find("All tests passed", 1, true),
           "gcpkg: tomlplusplus: unexpected suite output:\n" .. text2)
    local assertions = tonumber(text2:match("(%d+) assertions")) or 0
    local cases = tonumber(text2:match("assertions in (%d+) test cases")) or 0
    assert(assertions >= 1000,
           "gcpkg: tomlplusplus: only " .. assertions ..
           " Catch2 assertions were reported")
    return ok, assertions, cases, generated
end

return recipe.cmake {
    cmake = {
        defines = { CMAKE_BUILD_TYPE = "Release", CMAKE_INSTALL_INCLUDEDIR = "include", CMAKE_INSTALL_LIBDIR = "lib", CMAKE_INSTALL_DATADIR = "share", CMAKE_INSTALL_DATAROOTDIR = "share" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "tomlplusplus")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(docdir)
        fs.mkdirs(vdir)

        local headers = count_headers(util.join(incdir, "toml++"))
        assert(headers >= 45,
               "gcpkg: tomlplusplus: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "toml++/toml.hpp", "toml++/toml.h",
                             "toml++/impl/parser.hpp", "toml++/impl/parser.inl",
                             "toml++/impl/formatter.hpp", "toml++/impl/table.hpp",
                             "toml++/impl/node.hpp", "toml++/impl/parse_error.hpp",
                             "toml++/impl/parse_result.hpp" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: tomlplusplus: " .. h .. " missing from the install tree")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/tomlplusplus/tomlplusplusConfig.cmake",
                                   "lib/cmake/tomlplusplus/tomlplusplusConfigVersion.cmake",
                                   "lib/cmake/tomlplusplus/tomlplusplusTargets.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: tomlplusplus: upstream " .. pat .. " missing")
            end
        end

        if on["license"] then
            local lic = util.join(ctx.src, "LICENSE")
            assert(fs.isfile(lic), "gcpkg: tomlplusplus: LICENSE missing")
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "LICENSE") },
                     { log = ctx.log })
        end

        if on["docs"] then
            for _, f in ipairs({ "README.md", "CHANGELOG.md", "CONTRIBUTING.md" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: tomlplusplus: README.md not installed")
        end

        local facts = {
            "policy=upstream_cmake_install_plus_upstream_meson_test_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "install_provides=include/toml++/** and lib/cmake/tomlplusplus " ..
                "(upstream ships no .pc file)",
            "headers=" .. tostring(headers),
            "tests_framework=Store Catch2 (-Duse_vendored_libs=false)",
        }

        if on["tests"] then
            local ok, assertions, cases, locales = run_upstream_tests(ctx)
            facts[#facts + 1] = "tests_registered=" .. tostring(ok)
            facts[#facts + 1] = "catch2_test_cases=" .. tostring(cases)
            facts[#facts + 1] = "catch2_assertions=" .. tostring(assertions)
            facts[#facts + 1] =
                "tests_scope=tests/{parsing_*,manipulating_*,conformance_*," ..
                "at_path,path,visit,for_each,formatters,impl_toml,user_feedback," ..
                "using_iterators,windows_compat,tests,main}.cpp as one " ..
                "tomlplusplus_tests binary, nine locale invocations"
            facts[#facts + 1] =
                "locales=generated in the build dir with localedef + LOCPATH (" ..
                table.concat(locales, ",") .. ")"
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "tomlplusplus_probe.cpp")
            fs.write(probe, PROBE)
            local bin = cc.executable {
                sources = { probe },
                includes = { incdir },
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "tomlplusplus", cxx = true,
                output = util.join(vdir, "tomlplusplus_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "tomlplusplus-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: tomlplusplus: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg tomlplusplus ok=1", 1, true),
                   "gcpkg: tomlplusplus: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=parse scalars/arrays/nested tables/array-of-tables, " ..
                "insert_or_assign + serialize + re-parse, toml::parse_error on a " ..
                "malformed document"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "tomlplusplus-facts.txt"), table.concat(facts, "\n"))
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
