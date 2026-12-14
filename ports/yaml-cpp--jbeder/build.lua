-- yaml-cpp 0.8.0 -- R20 new-standard port (CMake library + upstream GoogleTest suite).
--
-- yaml-cpp is a compiled C++ library (31 source files), so unlike the
-- header-only ports this one exports a libdir/lib.  Upstream's install rules are
-- used unchanged:
--
--   include/yaml-cpp/**            (37 headers, contrib included)
--   lib/libyaml-cpp.a              (static; the `shared` feature flips it)
--   lib/cmake/yaml-cpp/yaml-cpp-{config,config-version,targets}.cmake
--   lib/pkgconfig/yaml-cpp.pc      (from yaml-cpp.pc.in)
--
-- Three things need care:
--
--   1. `cmake_minimum_required(VERSION 3.4)` -- CMake 4.x refuses policies older
--      than 3.5, so the port passes -DCMAKE_POLICY_VERSION_MINIMUM=3.5 instead
--      of editing upstream.
--   2. test/CMakeLists.txt does add_subdirectory("test/gtest-1.11.0"), i.e. it
--      compiles the GoogleTest copy vendored inside the tarball.  That block is
--      replaced by `find_package(GTest CONFIG REQUIRED)` and the link line uses
--      GTest::gmock, so the suite runs against the gcpkg googletest port
--      (1.15.2) like every other port here.  Idempotent.
--   3. GTest 1.15 needs C++14 while yaml-cpp only pins CXX_STANDARD 11 when
--      CMAKE_CXX_STANDARD is unset, so the test build passes
--      -DCMAKE_CXX_STANDARD=17.
--
-- The install build (`recipe.cmake` defines) and the test build are two
-- different build directories: the package must not contain the test binary, and
-- the library itself is built once per configuration anyway.
--
-- Upstream compiles the library with -Wall -Wextra -Wshadow -Weffc++ -pedantic
-- -pedantic-errors (because it is the top-level project here).  Those stay on:
-- they are upstream's own flags, and yaml-cpp 0.8.0 is clean under clang 23.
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
        local helpers = ctx.use("plugins/recipe").helpers
        local _spec = (function()
local VERSION = (GCPKG_PORT_META and tostring(GCPKG_PORT_META.version)) or "0.8.0"
local SOURCE_SHA = "fbe74bbdcee21d656715688706da3c8becfd946d92cd44705cc6098bb23b3a16"

local PROBE = [==[
#include <yaml-cpp/yaml.h>

#include <iostream>
#include <string>

int main()
{
    const char* doc = "name: gcpkg\n"
                      "port: 8080\n"
                      "tags:\n"
                      "  - a\n"
                      "  - b\n"
                      "nested:\n"
                      "  ratio: 0.5\n";

    YAML::Node root = YAML::Load( doc );
    bool load_ok = root.IsMap()
        && root["name"].as< std::string >() == "gcpkg"
        && root["port"].as< int >() == 8080
        && root["tags"].size() == 2
        && root["tags"][1].as< std::string >() == "b"
        && root["nested"]["ratio"].as< double >() == 0.5;

    // mutate the tree, then round-trip through the emitter
    root["port"] = 9090;
    root["tags"].push_back( "c" );
    YAML::Emitter out;
    out << root;
    bool emit_ok = out.good();
    std::string text = out.c_str();
    YAML::Node again = YAML::Load( text );
    bool roundtrip_ok = again["port"].as< int >() == 9090
        && again["tags"].size() == 3
        && again["name"].as< std::string >() == "gcpkg";

    // a malformed document must raise ParserException (and not abort)
    bool error_ok = false;
    try {
        YAML::Load( "a: [1, 2\nb: 3\n" );
    } catch ( const YAML::ParserException& e ) {
        error_ok = std::string( e.what() ).size() > 0;
    }

    bool ok = load_ok && emit_ok && roundtrip_ok && error_ok;
    std::cout << "gcpkg yaml-cpp ok=" << ( ok ? 1 : 0 )
              << " load=" << load_ok << " emit=" << emit_ok
              << " roundtrip=" << roundtrip_ok << " error=" << error_ok
              << " tags=" << again["tags"].size() << "\n";
    return ok ? 0 : 1;
}
]==]

local function split_lines(text)
    local lines = {}
    for line in text:gmatch("[^\r\n]*") do lines[#lines + 1] = line end
    return lines
end

-- Replace upstream's add_subdirectory(test/gtest-1.11.0) with the gcpkg
-- googletest port.  Idempotent.
local function patch_tests(ctx)
    local p = util.join(ctx.src, "test", "CMakeLists.txt")
    local text = assert(fs.read(p), "gcpkg: yaml-cpp: test/CMakeLists.txt missing")
    if text:find("find_package(GTest CONFIG REQUIRED)", 1, true) and
       text:find("GTest::gmock)", 1, true) then
        return
    end
    local lines = split_lines(text)
    local out, i, patched = {}, 1, false
    while i <= #lines do
        if not patched and lines[i]:match("^%s*add_subdirectory%s*%(%s*$") and
           (lines[i + 1] or ""):find("gtest-", 1, true) then
            -- skip the add_subdirectory(...) call up to its closing paren
            local j = i
            while j <= #lines and not lines[j]:match("%)%s*$") do j = j + 1 end
            out[#out + 1] = "# gcpkg: upstream vendors GoogleTest 1.11.0 in test/ and"
            out[#out + 1] = "# add_subdirectory()s it; use the gcpkg googletest port instead."
            out[#out + 1] = "find_package(GTest CONFIG REQUIRED)"
            i = j + 1
            patched = true
        elseif lines[i]:match("^%s*include_directories%(SYSTEM.*gtest%-") then
            -- the vendored include dir has to go: the imported target provides it
            i = i + 1
        elseif lines[i]:match("^%s*gmock%)%s*$") then
            out[#out + 1] = (lines[i]:gsub("gmock%)", "GTest::gmock)"))
            i = i + 1
        else
            out[#out + 1] = lines[i]
            i = i + 1
        end
    end
    -- the first lines of the file are the gtest_force_shared_crt/BUILD_MOCK knobs
    local text2 = table.concat(out, "\n")
    text2 = text2:gsub('set%(gtest_force_shared_crt ON CACHE BOOL "" FORCE%)\n', "")
    text2 = text2:gsub('set%(BUILD_MOCK ON CACHE BOOL "" FORCE%)\n', "")
    assert(patched, "gcpkg: yaml-cpp: test/CMakeLists.txt layout changed (gtest)")
    fs.write(p, text2)
end

-- the gcpkg googletest port installs shared libraries, so both the test binary
-- (rpath) and ctest (LD_LIBRARY_PATH) need the dependency lib directories.
local function dep_libdirs(ctx)
    local dirs = {}
    for _, p in ipairs(helpers.all_prefixes(ctx) or {}) do
        local d = util.join(p, "lib")
        if fs.isdir(d) then dirs[#dirs + 1] = d end
    end
    return dirs
end

local function with_ld_path(ctx, dirs)
    local env = {}
    for k, v in pairs(ctx.env or {}) do env[k] = v end
    if #dirs > 0 then
        local prefix = table.concat(dirs, ":")
        env.LD_LIBRARY_PATH = prefix ..
            (env.LD_LIBRARY_PATH and (":" .. env.LD_LIBRARY_PATH) or "")
    end
    return env
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local libdirs = dep_libdirs(ctx)
    ctx.build_rule("cmake").driver {
        src = ctx.src, build_dir = dbuild, jobs = ctx.jobs,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
        defines = {
            YAML_CPP_BUILD_TESTS = "ON",
            BUILD_TESTING = "ON",
            YAML_CPP_BUILD_TOOLS = "OFF",
            YAML_CPP_INSTALL = "OFF",
            YAML_BUILD_SHARED_LIBS = "OFF",
            CMAKE_CXX_STANDARD = "17",
            CMAKE_BUILD_RPATH = table.concat(libdirs, ";"),
            CMAKE_BUILD_WITH_INSTALL_RPATH = "OFF",
        },
    }

    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure " ..
               "--timeout 900 -j " .. jobs .. " > " .. out ..
               " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = with_ld_path(ctx, libdirs) })
    local text = assert(fs.read(out), "gcpkg: yaml-cpp: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: yaml-cpp: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: yaml-cpp: ctest exited with " .. rc)

    -- ctest only prints the details of failing tests, so the suite binary is also
    -- run once by hand to keep GoogleTest's own summary as evidence.
    local bin = util.join(dbuild, "test", "yaml-cpp-tests")
    assert(fs.isfile(bin), "gcpkg: yaml-cpp: yaml-cpp-tests was not built")
    local gtest_out, gtest_rc = ctx.capture({ bin },
        { cwd = dbuild, env = with_ld_path(ctx, libdirs) })
    fs.write(util.join(ctx.build_dir, "verify", "yaml-cpp-gtest.out"),
             tostring(gtest_out))
    assert(gtest_rc == 0, "gcpkg: yaml-cpp: yaml-cpp-tests failed:\n" ..
           tostring(gtest_out))
    local ran = tonumber(tostring(gtest_out):match("%[==========%]%s+(%d+) tests? from"))
        or 0
    assert(ran >= 200,
           "gcpkg: yaml-cpp: expected upstream's suite, ran " .. ran .. " tests")
    local failed = tonumber(tostring(gtest_out):match("%[%s+FAILED%s+%]%s+(%d+) tests?"))
        or 0
    assert(failed == 0, "gcpkg: yaml-cpp: " .. failed .. " GoogleTest cases failed")
    return ran
end

return recipe.cmake {
    pre_build = function(ctx)
        patch_tests(ctx)
    end,
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            local isShared = (ctx.linkage and ctx.linkage() == "shared") or on["shared"]
            return {
                -- CMake 4.x rejects policy versions below 3.5
                CMAKE_POLICY_VERSION_MINIMUM = "3.5",
                YAML_BUILD_SHARED_LIBS = (isShared and "ON" or "OFF"),
                BUILD_SHARED_LIBS = (isShared and "ON" or "OFF"),
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_DATADIR = "share",
            }
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yaml-cpp" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "yaml-cpp")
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
                    elseif f:match("%.h$") then
                        headers = headers + 1
                    end
                end
            end
            walk(util.join(incdir, "yaml-cpp"))
        end
        assert(headers >= 35,
               "gcpkg: yaml-cpp: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "yaml-cpp/yaml.h", "yaml-cpp/node/node.h",
                             "yaml-cpp/node/parse.h", "yaml-cpp/node/emit.h",
                             "yaml-cpp/parser.h", "yaml-cpp/emitter.h",
                             "yaml-cpp/exceptions.h", "yaml-cpp/dll.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: yaml-cpp: " .. h .. " missing from the install tree")
        end

        local shared = on["shared"]
        if shared then
            local found = false
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^libyaml%-cpp%.so") then found = true end
            end
            assert(found, "gcpkg: yaml-cpp: shared build did not install a .so")
        else
            assert(fs.isfile(util.join(ctx.prefix, "lib", "libyaml-cpp.a")),
                   "gcpkg: yaml-cpp: lib/libyaml-cpp.a missing")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/yaml-cpp/yaml-cpp-config.cmake",
                                   "lib/cmake/yaml-cpp/yaml-cpp-config-version.cmake",
                                   "lib/cmake/yaml-cpp/yaml-cpp-targets.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: yaml-cpp: upstream " .. pat .. " missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(ctx.prefix, "lib", "pkgconfig", "yaml-cpp.pc")
            assert(fs.isfile(pc),
                   "gcpkg: yaml-cpp: lib/pkgconfig/yaml-cpp.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("-lyaml%-cpp") and text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: yaml-cpp: yaml-cpp.pc does not describe the install tree")
        end

        if on["license"] then
            local lic = util.join(ctx.src, "LICENSE")
            assert(fs.isfile(lic), "gcpkg: yaml-cpp: LICENSE missing")
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "LICENSE") },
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
                   "gcpkg: yaml-cpp: README.md not installed")
        end

        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_gtest_suite",
            "version=" .. VERSION,
            "source_patch=YES (1 build-system issue, no yaml-cpp source touched)",
            "patch_1=test/CMakeLists.txt: add_subdirectory(vendored gtest-1.11.0) -> find_package(GTest CONFIG REQUIRED) + GTest::gmock (gcpkg googletest 1.15.2)",
            "network_at_build=NO",
            "cmake_minimum=3.4 upstream -> CMAKE_POLICY_VERSION_MINIMUM=3.5 for CMake 4.x",
            "headers=" .. tostring(headers),
            "library=" .. (shared and "shared" or "static"),
            "contrib=ON (upstream default)",
        }

        if on["tests"] then
            local ran = run_upstream_tests(ctx)
            facts[#facts + 1] = "tests_registered=1 (one Catch2-free GoogleTest binary)"
            facts[#facts + 1] = "gtest_cases=" .. tostring(ran)
            facts[#facts + 1] =
                "gtest_libs=shared, from the gcpkg googletest port " ..
                "(CMAKE_BUILD_RPATH + LD_LIBRARY_PATH for ctest)"
            facts[#facts + 1] =
                "tests_scope=test/{*.cpp,integration/*.cpp,node/*.cpp,new-api/*.cpp} " ..
                "as one yaml-cpp-tests binary (GoogleTest + gmock)"
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "yaml-cpp_probe.cpp")
            fs.write(probe, PROBE)
            local bin = cc.executable {
                sources = { probe },
                includes = { incdir },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "yaml-cpp" },
                flags = { "-std=c++17" },
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "yaml-cpp", cxx = true,
                output = util.join(vdir, "yaml-cpp_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "yaml-cpp-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: yaml-cpp: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg yaml-cpp ok=1", 1, true),
                   "gcpkg: yaml-cpp: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=load/typed access/nested map/sequence, emitter " ..
                "round-trip after mutation, ParserException on a malformed document"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "yaml-cpp-facts.txt"), table.concat(facts, "\n"))
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
