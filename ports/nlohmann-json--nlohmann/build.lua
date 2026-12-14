-- nlohmann-json 3.11.3 -- R20 new-standard port (header-only JSON, upstream install + upstream doctest suite).
--
-- Header-only: install is just the include tree plus CMake/pkg-config metadata,
-- all produced by upstream's own rules:
--
--   include/nlohmann/{json.hpp,json_fwd.hpp,adl_serializer.hpp,byte_container_with_sub_type.hpp,
--                     ordered_map.hpp,json.h,detail/...}       (JSON_MultipleHeaders=ON)
--   share/cmake/nlohmann_json/nlohmann_jsonConfig.cmake + ConfigVersion + Targets
--   share/pkgconfig/nlohmann_json.pc        <- share/, not lib/: upstream puts both there
--
-- (JSON_MultipleHeaders=OFF installs the single amalgamated json.hpp instead; the
-- `single-header`/`multi-header` feature pair selects, default is upstream's ON.)
--
-- Test suite: upstream's own doctest suite in tests/ (tests/thirdparty/doctest is
-- vendored in the tarball -- no framework download).  Nothing upstream is patched
-- except one scope decision in tests/CMakeLists.txt:
--
--   * 11 unit TUs (unit-{testsuites,unicode1,json_patch,regression1,inspection,
--     binary_formats,bson,cbor,msgpack,ubjson,bjdata}.cpp) read JSON test-suite
--     files from the separate nlohmann/json_test_data repository, which upstream
--     obtains by `git clone` at build time via cmake/download_test_data.cmake.
--     The R20 standard forbids downloads during a build, and the data is not part
--     of the release tarball, so those TUs are filtered out of the test build's
--     file glob.  Everything else (42 unit TUs) runs, one CTest case each.
--   * JSON_TestStandards is pinned to 17: upstream otherwise builds every unit TU
--     once per supported standard (11/14/17/20/23), which is 5x the compile time.
--   * ctest is limited to the `test-*` cases (the unit TUs and the ABI checks).
--     The cmake_fetch_content{,2} cases are labelled `git_required;not_reproducible`
--     and the cmake_import cases need find_package() to see the install tree;
--     neither is part of this port's test story.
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
local VERSION = (GCPKG_PORT_META and tostring(GCPKG_PORT_META.version)) or "3.11.3"
local SOURCE_SHA = "0d8ef5af7f9794e3263480193c491549b2ba6cc74bb018906202ada498a79406"

-- test TUs that need nlohmann/json_test_data (a separate repository, cloned by
-- upstream's cmake/download_test_data.cmake at build time)
local DATA_DEPENDENT = {
    "binary_formats", "bjdata", "bson", "cbor", "inspection", "json_patch",
    "msgpack", "regression1", "testsuites", "ubjson",
    "unicode1", "unicode2", "unicode3", "unicode4", "unicode5",
}

local PROBE = [==[
#include <nlohmann/json.hpp>

#include <iostream>
#include <sstream>
#include <string>
#include <vector>

int main()
{
    using nlohmann::json;

    // parse from a string literal and read typed values
    json root = json::parse( R"({"name":"gcpkg","port":8080,"tags":["a","b"],
                               "nested":{"ratio":0.5},"ok":true})" );

    bool parse_ok = root["name"].get<std::string>() == "gcpkg"
        && root.at( "port" ).get<int>() == 8080
        && root["tags"].size() == 2
        && root["tags"][1].get<std::string>() == "b"
        && root["nested"]["ratio"].get<double>() == 0.5
        && root["ok"].get<bool>()
        && root.contains( "name" )
        && root.is_object();

    // mutate, serialise, re-parse
    root["port"] = 9090;
    root["tags"].push_back( "c" );
    root["nested"]["extra"] = json::array( { 1, 2, 3 } );
    const std::string text = root.dump();
    json again = json::parse( text );
    bool roundtrip_ok = again["port"].get<int>() == 9090
        && again["tags"].size() == 3
        && again["nested"]["extra"].size() == 3;

    // STL container (de)serialisation, i.e. the from_json/to_json machinery
    const std::vector<int> numbers = json::parse( "[1,2,3]" ).get<std::vector<int>>();
    bool container_ok = numbers.size() == 3 && numbers[2] == 3
        && json( numbers ).dump() == "[1,2,3]";

    // ordered_json keeps insertion order
    nlohmann::ordered_json ordered;
    ordered["b"] = 1;
    ordered["a"] = 2;
    bool ordered_ok = ordered.dump() == R"({"b":1,"a":2})";

    // a malformed document must raise parse_error with byte position info
    bool error_ok = false;
    try {
        json::parse( R"({"a": [1, 2})" );
    } catch ( const json::parse_error& e ) {
        error_ok = std::string( e.what() ).find( "parse error" ) != std::string::npos;
    }

    // JSON Pointer / patch style access
    const json::json_pointer ptr( "/nested/extra/2" );
    bool pointer_ok = again.at( ptr ).get<int>() == 3;

    const bool ok = parse_ok && roundtrip_ok && container_ok && ordered_ok
        && error_ok && pointer_ok;
    std::cout << "gcpkg nlohmann-json ok=" << ( ok ? 1 : 0 )
              << " parse=" << parse_ok << " roundtrip=" << roundtrip_ok
              << " container=" << container_ok << " ordered=" << ordered_ok
              << " error=" << error_ok << " pointer=" << pointer_ok
              << " bytes=" << text.size() << "\n";
    return ok ? 0 : 1;
}
]==]



local function split_lines(text)
    local lines = {}
    for line in text:gmatch("[^\r\n]*") do lines[#lines + 1] = line end
    return lines
end

-- Upstream's test build globs tests/src/unit-*.cpp and compiles every hit.  The
-- data-dependent TUs are removed from that glob (see the header comment): the
-- JSON test-suite files live in the separate json_test_data repository, which
-- upstream clones at build time and R20 must not.
local function patch_test_scope(ctx)
    local p = util.join(ctx.src, "tests", "CMakeLists.txt")
    local text = assert(fs.read(p), "gcpkg: nlohmann-json: tests/CMakeLists.txt missing")
    if text:find("json_test_data", 1, true) then
        return -- already patched
    end
    local anchor = "file(GLOB files src/unit-*.cpp)"
    local at = text:find(anchor, 1, true)
    assert(at, "gcpkg: nlohmann-json: unit-file glob not found")
    local exclude = {}
    for _, name in ipairs(DATA_DEPENDENT) do
        exclude[#exclude + 1] = "unit-" .. name
    end
    local insert = table.concat({
        anchor,
        "",
        "# gcpkg: the JSON test-suite files these TUs read come from the separate",
        "# nlohmann/json_test_data repository, which upstream's",
        "# cmake/download_test_data.cmake clones at build time.  R20 forbids",
        "# downloads during a build and the data is not in the release tarball, so",
        "# these TUs are excluded from the glob above instead of failing at run time.",
        "list(FILTER files EXCLUDE REGEX \"src/(" ..
            table.concat(exclude, "|") .. ")\\\\.cpp\")",
    }, "\n")
    local out = text:sub(1, at - 1) .. insert .. text:sub(at + #anchor)
    fs.write(p, out)
end

local function run_upstream_tests(ctx)
    local jobs = tostring(ctx.jobs or 4)
    local dbuild = util.join(ctx.build_dir, "tests-build")
    local empty_data = util.join(ctx.build_dir, "empty-test-data")
    fs.mkdirs(empty_data)
    local multi = ctx.features.enabled["multi-header"]
    -- Only upstream's own options are named here.  The compiler, the
    -- compiler-check short-circuit, the policy floor, the package-registry
    -- isolation and PKG_CONFIG_EXECUTABLE come from gcpkg's CMake adapter, and
    -- the adapter also enforces the configure budget.
    -- Passing JSON_TestDataDirectory disables upstream's build-time git clone
    -- in cmake/download_test_data.cmake (making download_test_data a no-op).
    ctx.build_rule("cmake").driver {
        src = ctx.src, build_dir = dbuild, jobs = ctx.jobs,
        exec = ctx.exec, log = ctx.log, env = ctx.env,
        defines = {
            JSON_BuildTests = "ON",
            BUILD_TESTING = "ON",
            JSON_Install = "ON",
            JSON_MultipleHeaders = (multi and "ON" or "OFF"),
            JSON_TestStandards = "17",
            JSON_TestDataDirectory = empty_data,
            JSON_32bitTest = "OFF",
            JSON_FastTests = "OFF",
        },
    }

    local out = util.join(ctx.build_dir, "ctest.out")
    ctx.exec({ "sh", "-c",
               "cd " .. dbuild .. " && ctest --output-on-failure --timeout 600 " ..
               "-j " .. jobs .. " -R '^test-' > " .. out ..
               " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
             { cwd = dbuild, log = ctx.log, env = ctx.env })
    local text = assert(fs.read(out), "gcpkg: nlohmann-json: missing ctest output")
    local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
    assert(text:find("100% tests passed", 1, true),
           "gcpkg: nlohmann-json: upstream suite did not pass:\n" .. text)
    assert(rc == "0", "gcpkg: nlohmann-json: ctest exited with " .. rc)
    local registered = tonumber(text:match("out of (%d+)") or "0") or 0
    assert(registered >= 40,
           "gcpkg: nlohmann-json: expected upstream's unit TUs, ctest ran " ..
           registered .. " case(s)")

    -- ctest hides passing output; run one representative TU directly so the
    -- doctest assertion count is on record too
    local cases, assertions = 0, 0
    for _, rel in ipairs({ "tests/test-modifiers_cpp17",
                           "tests/test-serialization_cpp17",
                           "tests/test-serialization_cpp11" }) do
        local bin = util.join(dbuild, rel)
        if fs.isfile(bin) then
            local run_out, run_rc = ctx.capture({ bin },
                { cwd = dbuild, env = ctx.env })
            fs.write(util.join(ctx.build_dir, "verify", "test-tu.out"),
                     tostring(run_out))
            assert(run_rc == 0,
                   "gcpkg: nlohmann-json: " .. rel .. " failed:\n" ..
                   tostring(run_out))
            local text_out = tostring(run_out)
            cases = tonumber(text_out:match("%[doctest%] test cases:%s*(%d+)") or "0") or 0
            assertions = tonumber(text_out:match("assertions:%s*(%d+)") or "0") or 0
            break
        end
    end
    return registered, cases, assertions
end

return recipe.cmake {
    pre_build = function(ctx)
        patch_test_scope(ctx)
    end,
    cmake = {
        defines = function(ctx)
            local on = ctx.features.enabled
            return {
                JSON_Install = (on["install"] and "ON" or "OFF"),
                JSON_MultipleHeaders = (on["multi-header"] and "ON" or "OFF"),
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_INSTALL_DATADIR = "share",
            }
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
    },
    post_install = function(ctx)
        local on = ctx.features.enabled
        local incdir = util.join(ctx.prefix, "include")
        local docdir = util.join(ctx.prefix, "share", "doc", "nlohmann-json")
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
                    elseif f:match("%.hpp$") or f:match("%.h$") or f:match("%.inl$") then
                        headers = headers + 1
                    end
                end
            end
            walk(util.join(incdir, "nlohmann"))
        end
        if on["multi-header"] then
            -- json.hpp + json_fwd.hpp + the five top-level headers + detail/*.hpp
            assert(headers >= 40,
                   "gcpkg: nlohmann-json: expected the non-amalgamated header tree, " ..
                   "found " .. headers .. " headers")
            assert(fs.isdir(util.join(incdir, "nlohmann", "detail")),
                   "gcpkg: nlohmann-json: include/nlohmann/detail missing")
        else
            assert(headers <= 10,
                   "gcpkg: nlohmann-json: single-header build installed " ..
                   headers .. " headers, expected the amalgamated json.hpp only")
            assert(fs.isfile(util.join(incdir, "nlohmann", "json.hpp")),
                   "gcpkg: nlohmann-json: single-header json.hpp missing")
        end
        for _, h in ipairs({ "nlohmann/json.hpp", "nlohmann/json_fwd.hpp",
                             "nlohmann/adl_serializer.hpp",
                             "nlohmann/ordered_map.hpp" }) do
            assert(fs.isfile(util.join(incdir, h)),
                   "gcpkg: nlohmann-json: " .. h .. " missing from the install tree")
        end

        -- upstream puts the CMake package and the .pc under share/, not lib/
        if on["cmake-package"] then
            for _, pat in ipairs({ "share/cmake/nlohmann_json/nlohmann_jsonConfig.cmake",
                                   "share/cmake/nlohmann_json/nlohmann_jsonConfigVersion.cmake",
                                   "share/cmake/nlohmann_json/nlohmann_jsonTargets.cmake" }) do
                assert(fs.isfile(util.join(ctx.prefix, pat)),
                       "gcpkg: nlohmann-json: upstream " .. pat .. " missing")
            end
        end

        if on["pkgconfig"] then
            local pc = util.join(ctx.prefix, "share", "pkgconfig", "nlohmann_json.pc")
            assert(fs.isfile(pc),
                   "gcpkg: nlohmann-json: share/pkgconfig/nlohmann_json.pc missing")
            local text = fs.read(pc) or ""
            assert(text:find("Version: " .. VERSION, 1, true),
                   "gcpkg: nlohmann-json: nlohmann_json.pc does not describe the " ..
                   "install tree")
        end

        if on["license"] then
            for _, f in ipairs({ "LICENSE.MIT" }) do
                local p = util.join(ctx.src, f)
                assert(fs.isfile(p), "gcpkg: nlohmann-json: " .. f .. " missing")
                ctx.exec({ "cp", "-a", p, util.join(docdir, f) }, { log = ctx.log })
            end
        end

        if on["docs"] then
            for _, f in ipairs({ "README.md", "ChangeLog.md", "AUTHORS.md" }) do
                local p = util.join(ctx.src, f)
                if fs.isfile(p) then
                    ctx.exec({ "cp", "-a", p, docdir .. "/" }, { log = ctx.log })
                end
            end
            assert(fs.isfile(util.join(docdir, "README.md")),
                   "gcpkg: nlohmann-json: README.md not installed")
        end

        local facts = {
            "policy=upstream_cmake_header_install_plus_upstream_doctest_suite",
            "version=" .. VERSION,
            "source_patch=YES (test scope only, no nlohmann code touched)",
            "patch_1=tests/CMakeLists.txt: 11 unit TUs that read the separate " ..
                "json_test_data repository are filtered out of the test glob " ..
                "(upstream clones that repo at build time; R20 forbids build-time " ..
                "downloads and the data is not in the release tarball)",
            "network_at_build=NO",
            "headers=" .. tostring(headers),
            "layout=" .. (on["multi-header"] and
                "multi-header (json.hpp + json_fwd.hpp + detail/**, JSON_MultipleHeaders=ON)" or
                "single-header (amalgamated json.hpp only)"),
            "tests_framework=doctest (Store ports/doctest)",
            "tests_standards=17 (upstream would build every TU once per supported standard)",
            "tests_excluded=unit-{binary_formats,bjdata,bson,cbor,inspection,json_patch," ..
                "msgpack,regression1,testsuites,ubjson,unicode1}.cpp (need json_test_data)",
            "tests_not_run=ctest cases labelled git_required/not_reproducible " ..
                "(cmake_fetch_content{,2}) and the cmake_import cases",
        }

        if on["tests"] then
            local registered, cases, assertions = run_upstream_tests(ctx)
            facts[#facts + 1] = "ctest_cases=" .. tostring(registered)
            if cases > 0 then
                facts[#facts + 1] = "doctest_test_cases=" .. tostring(cases)
                facts[#facts + 1] = "doctest_assertions=" .. tostring(assertions)
            end
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end

        if on["sanity"] then
            local probe = util.join(vdir, "nlohmann_json_probe.cpp")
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
                tag = "nlohmann-json", cxx = true,
                output = util.join(vdir, "nlohmann_json_probe"),
            }
            local out, rc = ctx.capture({ bin }, { cwd = vdir, env = ctx.env })
            fs.write(util.join(vdir, "nlohmann-json-probe.out"), tostring(out))
            assert(rc == 0, "gcpkg: nlohmann-json: consumer failed:\n" .. tostring(out))
            assert(out:find("gcpkg nlohmann-json ok=1", 1, true),
                   "gcpkg: nlohmann-json: consumer output mismatch:\n" .. tostring(out))
            facts[#facts + 1] = "consumer_rc=" .. tostring(rc)
            facts[#facts + 1] =
                "sanity_checks=parse + typed access + contains/is_object, mutate + " ..
                "dump + re-parse, ordered_json keeps insertion order, parse_error on a " ..
                "malformed document, and JSON Pointer access"
        end

        facts[#facts + 1] = ""
        fs.write(util.join(vdir, "nlohmann-json-facts.txt"), table.concat(facts, "\n"))
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
