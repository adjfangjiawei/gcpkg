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
-- Tests: upstream's own suite in tests/, built in the same build directory as
-- the library (the `tests` feature is exactly upstream's BUILD_TESTING), so the
-- port never configures a second tree.  Concretely: 25 C programs, each driven by a
-- `/bin/sh` script (tests/<name>.test) that runs the binary and diffs its output
-- against tests/<name>.expected*.  CMake registers each script as one CTest case,
-- so nothing is re-implemented here; the suite also exercises the pretty/spaced
-- formatters (test1Formatted, test2Formatted) and the `.test` scripts pick
-- valgrind up only when it is actually installed.
--
-- json-c discovers its platform with ~40 `check_include_file()` /
-- `check_symbol_exists()` / `check_type_size()` calls whose results land in
-- config.h.  The library must not run those probes, so gcpkg SHORT-CIRCUITS every
-- one of them with the result table built from its single platform probe: the
-- shim maps check_include_file/check_symbol_exists/check_type_size onto
-- GCPKG_FACT_HEADER_*/SYMBOL_*/TYPE_* by semantics, not by variable name.  This
-- port therefore declares **nothing** about the platform -- no HAVE_*, no
-- SIZEOF_*, no ac_cv_* -- and json-c's config.h is filled in entirely from facts
-- gcpkg already measured once.  (See the batch16 note in STATUS.md: the earlier
-- "declare 35 HAVE_* as TRUE in the port" version was the opposite of the rule.)
--
-- The `apps` feature builds upstream's json_parse tool.  Upstream deliberately
-- does not install it ("no install instructions here yet"), so the port runs it
-- against a document instead of shipping it.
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
local VERSION = "0.18"
local SOURCE_SHA = "3112c1f25d39eca661fe3fc663431e130cc6e2f900c081738317fba49d29e298"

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
    -- Upstream's suite is built in the *same* build directory as the library
    -- (BUILD_TESTING is driven by the `tests` feature), so there is no second
    -- configure: no extra cmake invocation, nothing for the port to wire up.
    local out = util.join(ctx.build_dir, "ctest.out")
    -- tests/test-defs.sh runs every output test under valgrind when it finds one
    -- on PATH.  The sandbox has valgrind, but its vgdb FIFOs cannot be created on
    -- this store (`mknod ... vgdb FIFO: cannot be created`), so every single test
    -- dies in valgrind itself with an empty .out.  USE_VALGRIND=0 is upstream's
    -- own switch for exactly this; the diff against tests/*.expected is unaffected.
    ctx.exec({ "sh", "-c",
               "cd " .. ctx.build_dir .. " && USE_VALGRIND=0 ctest "
               .. "--output-on-failure --timeout 600 -j " .. jobs .. " > " .. out
               .. " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
             { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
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
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            -- Every entry is either a real upstream option driven by a feature
            -- of the same meaning, or a path/type decision.  Nothing is pinned
            -- to an upstream default "just in case": an option the port does not
            -- care about is left to upstream.
            return {
                BUILD_TESTING = (on["tests"] and "ON" or "OFF"),
                -- upstream defaults BOTH to ON; exactly one library is wanted
                BUILD_SHARED_LIBS = (on["shared"] and "ON" or "OFF"),
                BUILD_STATIC_LIBS = (on["shared"] and "OFF" or "ON"),
                BUILD_APPS = (on["apps"] and "ON" or "OFF"),
                -- upstream defaults DISABLE_WERROR=OFF, i.e. builds with -Werror
                DISABLE_WERROR = (on["disable-werror"] and "ON" or "OFF"),
                CMAKE_BUILD_TYPE = "Release",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_BINDIR = "bin",
            }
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

        -- Configure is a table lookup, so it has to be fast.  gcpkg time-boxes it
        -- at 30s and writes the measured value; the port re-asserts it here so a
        -- slow configure can never be shipped as "just how this project is".
        local secs_file = util.join(ctx.build_dir, "gcpkg-configure.secs")
        local configure_secs = tonumber((fs.read(secs_file) or ""):match("[%d%.]+") or "")
        assert(configure_secs, "gcpkg: json-c: configure duration was not recorded")
        assert(configure_secs <= 30,
               string.format("gcpkg: json-c: configure took %.1fs -- that is the " ..
                             "signature of a surviving probe; the platform facts must come " ..
                             "from the gcpkg probe, not from configure", configure_secs))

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

        -- "Every platform fact the library reads must have a counterpart in the
        -- one gcpkg probe": json-c's config.h is the whole surface of that, so
        -- count it and assert the two facts that decide whether the library even
        -- compiles are defined (both come from GCPKG_FACT_*, not from this port).
        local configh = fs.read(util.join(ctx.build_dir, "config.h")) or ""
        local defined = 0
        for _ in configh:gmatch("#define [A-Za-z_][A-Za-z0-9_]*") do
            defined = defined + 1
        end
        for _, need in ipairs({ "STDC_HEADERS", "HAVE_STDLIB_H", "HAVE_STRING_H",
                                "HAVE_LOCALE_H", "HAVE_SETLOCALE" }) do
            assert(configh:find("#define " .. need, 1, true),
                   "gcpkg: json-c: config.h has no " .. need .. " -- the gcpkg " ..
                   "probe's fact table did not answer that check")
        end
        local sizeof_size_t = configh:match("#define SIZEOF_SIZE_T (%d+)")

        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_ctest_suite",
            "version=" .. VERSION,
            "source_patch=NO",
            "network_at_build=NO",
            "valgrind=not used (available on this host but its vgdb FIFOs cannot " ..
                "be created on the store, so tests/test-defs.sh is run with " ..
                "USE_VALGRIND=0; output is still diffed against tests/*.expected)",
            "platform_facts=none declared by the port; json-c's ~40 config.h " ..
                "checks are short-circuited by gcpkg's result table " ..
                "(GCPKG_FACT_HEADER_*/SYMBOL_*/TYPE_* from the single platform " ..
                "probe), including the check_include_files() list form that " ..
                "STDC_HEADERS comes from",
            "config_h=" .. tostring(defined) .. " facts defined, all supplied by " ..
                "the gcpkg probe (STDC_HEADERS, HAVE_STDLIB_H, HAVE_STRING_H, " ..
                "HAVE_LOCALE_H, HAVE_SETLOCALE asserted; SIZEOF_SIZE_T=" ..
                tostring(sizeof_size_t or "?") .. ")",
            "configure_secs=" .. string.format("%.1f", configure_secs) ..
                " (budget 30s: configure is a fact-table lookup, nothing probes)",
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
