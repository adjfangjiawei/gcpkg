-- spdlog 1.15.3 -- R20 new-standard port (compiled library; external fmt; Catch2 v3 suite).
--
-- spdlog is a compiled C++ logging library.  Upstream's install rules are used
-- unchanged:
--
--   include/spdlog/**            (headers; fmt/bundled is skipped when fmt is external)
--   lib/libspdlog.a              (static; the `shared` feature flips it)
--   lib/cmake/spdlog/spdlogConfig.cmake + spdlogConfigVersion.cmake + targets
--   lib/pkgconfig/spdlog.pc
--
-- Two deliberate choices:
--
--   * fmt is taken from the gcpkg `fmt` port (SPDLOG_FMT_EXTERNAL=ON) instead of
--     the copy bundled in the tarball.  That is the configuration most consumers
--     run, it exercises a real cross-port dependency, and it keeps one fmt in the
--     prefix.  The `bundled-fmt` feature flips back to upstream's default.
--   * the test suite is upstream's, built in a second build directory with
--     SPDLOG_BUILD_TESTS=ON and SPDLOG_INSTALL=OFF.  tests/CMakeLists.txt does
--     `find_package(Catch2 3 QUIET)` and falls back to fetching Catch2 from git
--     only when that fails; with the gcpkg catch2 port (3.7.1) on
--     CMAKE_PREFIX_PATH the packaged Catch2 is used and nothing is downloaded.
--     1.15.3 registers ONE CTest case per test target (add_test + RUN_SERIAL),
--     so the Catch2 case count comes from running the test binary directly.
--     Both SPDLOG_BUILD_TESTS (compiled lib) and SPDLOG_BUILD_TESTS_HO
--     (header-only lib) are built, i.e. both library flavours are exercised.
--     Nothing upstream is patched.
--
-- The systemd integration (tests/test_systemd.cpp) is only added when
-- libsystemd is found via pkg-config; gcpkg does not provide a systemd port, so
-- that one test file is not part of the build (facts record it).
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
local VERSION = (GCPKG_PORT_META and tostring(GCPKG_PORT_META.version)) or "1.15.3"
local SOURCE_SHA = "15a04e69c222eb6c01094b5c7ff8a249b36bb22788d72519646fb85feb267e67"

local PROBE = [==[
#include <spdlog/sinks/basic_file_sink.h>
#include <spdlog/sinks/ostream_sink.h>
#include <spdlog/spdlog.h>

#include <chrono>
#include <cstdio>
#include <iostream>
#include <memory>
#include <sstream>
#include <string>

int main()
{
    // a logger writing into an ostringstream through a sink
    std::ostringstream captured;
    auto sink = std::make_shared< spdlog::sinks::ostream_sink_mt >( captured );
    auto logger = std::make_shared< spdlog::logger >( "gcpkg", sink );
    logger->set_pattern( "%v" );
    logger->set_level( spdlog::level::debug );

    logger->info( "answer={} name={}", 42, "gcpkg" );
    logger->debug( "level={}", "debug" );
    spdlog::flush_every( std::chrono::seconds( 1 ) );
    logger->flush();

    const std::string text = captured.str();
    bool sink_ok = text.find( "answer=42 name=gcpkg" ) != std::string::npos
        && text.find( "level=debug" ) != std::string::npos;

    // level filtering: a trace message must not reach the sink
    logger->set_level( spdlog::level::info );
    const std::string before = captured.str();
    logger->trace( "invisible" );
    logger->flush();
    bool level_ok = captured.str() == before;

    // registry lookup, pattern formatting and a real file write
    spdlog::register_logger( logger );
    bool registry_ok = spdlog::get( "gcpkg" ) == logger;

    const std::string path = "spdlog_probe.log";
    std::remove( path.c_str() );
    {
        spdlog::flush_on( spdlog::level::info );
        auto file_logger = spdlog::basic_logger_mt( "gcpkg-file", path, true );
        file_logger->info( "{}-{}", 6, 7 );
        file_logger->flush();
        spdlog::drop( "gcpkg-file" );
    }
    std::string file_text;
    if ( FILE* f = std::fopen( path.c_str(), "rb" ) ) {
        char buf[256];
        const size_t n = std::fread( buf, 1, sizeof( buf ) - 1, f );
        buf[n] = '\0';
        file_text = buf;
        std::fclose( f );
    }
    bool file_ok = file_text.find( "6-7" ) != std::string::npos;

    const bool ok = sink_ok && level_ok && registry_ok && file_ok;
    std::cout << "gcpkg spdlog ok=" << ( ok ? 1 : 0 )
              << " sink=" << sink_ok << " level=" << level_ok
              << " registry=" << registry_ok << " file=" << file_ok
              << " bytes=" << text.size() << "\n";
    return ok ? 0 : 1;
}
]==]

local function dep_libdirs(ctx)
    local dirs = {}
    for _, p in ipairs(helpers.all_prefixes(ctx) or {}) do
        local d = util.join(p, "lib")
        if fs.isdir(d) then dirs[#dirs + 1] = d end
    end
    return dirs
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local libdirs = dep_libdirs(ctx)
    ctx.build_rule("cmake").driver {
        src = ctx.src, build_dir = dbuild, jobs = ctx.jobs,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
        defines = {
            SPDLOG_BUILD_TESTS = "ON",
            SPDLOG_BUILD_TESTS_HO = "ON",
            SPDLOG_BUILD_EXAMPLE = "OFF",
            SPDLOG_INSTALL = "OFF",
            BUILD_TESTING = "ON",
            -- spdlog itself only asks for cxx_std_11, but Catch2 3.7 (the upstream
            -- test framework) needs C++14 and the header-only test target builds
            -- at that level, so the test build pins the standard.
            CMAKE_CXX_STANDARD = "17",
            SPDLOG_FMT_EXTERNAL = (ctx.features.enabled["fmt-external"] and "ON" or "OFF"),
            SPDLOG_BUILD_SHARED = (ctx.features.enabled["shared"] and "ON" or "OFF"),
            CMAKE_BUILD_RPATH = table.concat(libdirs, ";"),
        },
    }

    local env = {}
    for k, v in pairs(ctx.env or {}) do env[k] = v end
    if #libdirs > 0 then
        env.LD_LIBRARY_PATH = table.concat(libdirs, ":") ..
            (env.LD_LIBRARY_PATH and (":" .. env.LD_LIBRARY_PATH) or "")
    end

    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure --timeout 600 " ..
               "-j " .. jobs .. " > " .. out .. " 2>&1 < /dev/null; echo $? > " ..
               out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = env })
    local text = assert(fs.read(out), "gcpkg: spdlog: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: spdlog: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: spdlog: ctest exited with " .. rc)
    -- upstream 1.15.3 registers one aggregate CTest case per test target
    -- (spdlog-utests and, with SPDLOG_BUILD_TESTS_HO, spdlog-utests-ho).
    local registered = tonumber(text:match("out of (%d+)") or "0") or 0
    assert(registered >= 2,
           "gcpkg: spdlog: expected the compiled and header-only suites, ctest " ..
           "ran " .. registered .. " case(s)")

    -- ctest hides passing output, so each test binary is also run directly to
    -- keep Catch2's own case/assertion summary as evidence.
    local cases, assertions = 0, 0
    for _, name in ipairs({ "spdlog-utests", "spdlog-utests-ho" }) do
        local bin = nil
        for _, rel in ipairs({ "tests/" .. name, "bin/" .. name }) do
            local p = util.join(dbuild, rel)
            if fs.isfile(p) then bin = p break end
        end
        assert(bin, "gcpkg: spdlog: " .. name .. " was not built")
        local run_out, run_rc = ctx.capture({ bin }, { cwd = dbuild, env = env })
        fs.write(util.join(ctx.build_dir, "verify", name .. ".out"),
                 tostring(run_out))
        assert(run_rc == 0,
               "gcpkg: spdlog: " .. name .. " failed:\n" .. tostring(run_out))
        local text_out = tostring(run_out)
        local c = tonumber(text_out:match("(%d+) test cases")) or 0
        assert(c >= 100,
               "gcpkg: spdlog: " .. name .. " ran only " .. c .. " cases")
        if c > cases then cases = c end
        local a = tonumber(text_out:match("(%d+) assertions")) or 0
        if a > assertions then assertions = a end
    end
    return registered, cases, assertions
end

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            local external = on["fmt-external"]
            local isShared = (ctx.linkage and ctx.linkage() == "shared") or on["shared"]
            return {
                SPDLOG_FMT_EXTERNAL = (external and "ON" or "OFF"),
                SPDLOG_INSTALL = (on["install"] and "ON" or "OFF"),
                SPDLOG_BUILD_SHARED = (isShared and "ON" or "OFF"),
                BUILD_SHARED_LIBS = (isShared and "ON" or "OFF"),
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_DATADIR = "share",
            }
        end,
    },
    -- exports describe the default (fmt-external, static) flavour: a consumer
    -- links spdlog and the gcpkg fmt it was built against, and must define
    -- SPDLOG_FMT_EXTERNAL before including spdlog/fmt/fmt.h -- the same two
    -- things spdlogConfig.cmake puts on the imported target.  `bundled-fmt` is
    -- an alternative flavour; consumers of that build use the bundled copy and
    -- do not link fmt (recorded in the facts file).
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "spdlog", "fmt" },
        defines = { "SPDLOG_FMT_EXTERNAL" },
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "spdlog")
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
                    elseif f:match("%.h$") or f:match("%.hpp$") or f:match("%.inl$") then
                        headers = headers + 1
                    end
                end
            end
            walk(util.join(incdir, "spdlog"))
        end
        assert(headers >= 80,
               "gcpkg: spdlog: expected upstream's header tree, found " ..
               headers .. " headers")
        for _, h in ipairs({ "spdlog/spdlog.h", "spdlog/logger.h",
                             "spdlog/sinks/basic_file_sink.h",
                             "spdlog/sinks/ostream_sink.h",
                             "spdlog/details/registry.h" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: spdlog: " .. h .. " missing from the install tree")
        end

        -- external fmt: spdlog must NOT ship its bundled copy, and it must link
        -- the fmt that the gcpkg fmt port installed
        local bundled = fs.isdir(util.join(incdir, "spdlog", "fmt", "bundled"))
        local fmt_prefix = helpers.dep_prefix(ctx, "fmt--fmtlib")
        if on["fmt-external"] then
            assert(not bundled,
                   "gcpkg: spdlog: SPDLOG_FMT_EXTERNAL=ON but spdlog/fmt/bundled " ..
                   "was installed")
            assert(fmt_prefix, "gcpkg: spdlog: fmt dependency prefix missing")
        else
            assert(bundled,
                   "gcpkg: spdlog: bundled fmt requested but spdlog/fmt/bundled " ..
                   "is missing")
        end

        local libdir = util.join(ctx.prefix, "lib")
        if on["shared"] then
            local found = false
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^libspdlog%.so") then found = true end
            end
            assert(found, "gcpkg: spdlog: shared build did not install a .so")
        else
            assert(fs.isfile(util.join(libdir, "libspdlog.a")),
                   "gcpkg: spdlog: lib/libspdlog.a missing")
        end

        if on["cmake-package"] then
            for _, pat in ipairs({ "lib/cmake/spdlog/spdlogConfig.cmake",
                                   "lib/cmake/spdlog/spdlogConfigVersion.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: spdlog: upstream " .. pat .. " missing")
            end
            -- the exported target must carry the same choice the build made,
            -- otherwise a find_package() consumer gets the wrong fmt flavour
            local cfg = fs.read(util.join(ctx.prefix,
                "lib/cmake/spdlog/spdlogConfig.cmake")) or ""
            if on["fmt-external"] then
                assert(cfg:find("SPDLOG_FMT_EXTERNAL", 1, true),
                       "gcpkg: spdlog: spdlogConfig.cmake does not request the " ..
                       "external fmt")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(libdir, "pkgconfig", "spdlog.pc")
            assert(fs.isfile(pc), "gcpkg: spdlog: lib/pkgconfig/spdlog.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: spdlog: spdlog.pc does not describe the install tree")
            if on["fmt-external"] then
                assert(text:find("fmt", 1, true),
                       "gcpkg: spdlog: spdlog.pc does not mention the external fmt")
            end
        end

        if on["license"] then
            local lic = util.join(ctx.src, "LICENSE")
            assert(fs.isfile(lic), "gcpkg: spdlog: LICENSE missing")
            ctx.exec({ "cp", "-a", lic, util.join(docdir, "LICENSE") },
                     { log = ctx.log })
        end

        if on["docs"] then
            for _, f in ipairs({ "README.md" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: spdlog: README.md not installed")
        end

        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_catch2_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "headers=" .. tostring(headers),
            "library=" .. (on["shared"] and "shared" or "static"),
            "exports_note=" .. (on["fmt-external"] and
                "libs=spdlog,fmt + define SPDLOG_FMT_EXTERNAL" or
                "libs=spdlog only (bundled fmt, no SPDLOG_FMT_EXTERNAL needed)"),
            "fmt=" .. (on["fmt-external"] and
                       "external, from the gcpkg fmt port (SPDLOG_FMT_EXTERNAL=ON)" or
                       "bundled copy from the spdlog tarball"),
            "tests_framework=Catch2 v3.7.1 from the gcpkg catch2 port " ..
                "(tests/CMakeLists.txt find_package(Catch2 3 QUIET) succeeds, so " ..
                "its fallback Catch2 download never runs); upstream registers one " ..
                "CTest case per test target with RUN_SERIAL",
            "tests_not_built=tests/test_systemd.cpp (needs libsystemd via " ..
                "pkg-config; gcpkg has no systemd port)",
        }

        if on["tests"] then
            local registered, cases, assertions = run_upstream_tests(ctx)
            facts[#facts + 1] = "ctest_cases=" .. tostring(registered)
            facts[#facts + 1] = "catch2_test_cases=" .. tostring(cases)
            facts[#facts + 1] = "catch2_assertions=" .. tostring(assertions)
            facts[#facts + 1] =
                "tests_scope=tests/{test_async,test_backtrace,test_bin_to_hex," ..
                "test_cfg,test_circular_q,test_create_dir,test_custom_callbacks," ..
                "test_daily_logger,test_dup_filter,test_errors,test_eventlog," ..
                "test_file_helper,test_file_logging,test_fmt_helper,test_macros," ..
                "test_misc,test_mpmc_q,test_pattern_formatter,test_registry," ..
                "test_stdout_api,test_stopwatch,test_time_point}.cpp"
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "spdlog_probe.cpp")
            fs.write(probe, PROBE)
            local libs = { "spdlog" }
            local libdirs = { libdir }
            local includes = { incdir }
            local flags = { "-std=c++17", "-pthread" }
            if on["fmt-external"] then
                -- the installed headers need SPDLOG_FMT_EXTERNAL, exactly what
                -- spdlogConfig.cmake puts on the imported target; a consumer
                -- that compiles by hand has to pass it too
                libs[#libs + 1] = "fmt"
                local fp = assert(helpers.dep_prefix(ctx, "fmt--fmtlib"),
                                  "gcpkg: spdlog: fmt dependency prefix missing")
                libdirs[#libdirs + 1] = util.join(fp, "lib")
                includes[#includes + 1] = util.join(fp, "include")
                flags[#flags + 1] = "-DSPDLOG_FMT_EXTERNAL"
            end
            local bin = cc.executable {
                sources = { probe },
                includes = includes,
                libdirs = libdirs,
                libs = libs,
                flags = flags,
                cwd = vdir, outdir = util.join(vdir, "obj"),
                compiler = ctx.compiler.wrapper_cxx,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "spdlog", cxx = true,
                output = util.join(vdir, "spdlog_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "spdlog-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: spdlog: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg spdlog ok=1", 1, true),
                   "gcpkg: spdlog: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=ostream sink + fmt-style formatting, level " ..
                "filtering, registry lookup, and a real file sink round trip"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "spdlog-facts.txt"), table.concat(facts, "\n"))
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
