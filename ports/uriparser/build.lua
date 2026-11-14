-- uriparser 634b678 -- gcpkg port.
-- Upstream CMake build with every library capability ON by default.  Its
-- check_* / compiler probes are short-circuited by gcpkg's shared triplet
-- facts; GTest comes from the source-built googletest port via a local
-- CONFIG package, not from the host.  Doxygen docs stay OFF (a documentation
-- TOOL, not a library capability; its tool port is a separate audit item).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function patch_plain(path, old, new)
    local s = assert(fs.read(path), "gcpkg: cannot read " .. path)
    local a, b = s:find(old, 1, true)
    assert(a, "gcpkg: expected literal match in " .. path .. ": " .. old)
    fs.write(path, s:sub(1, a - 1) .. new .. s:sub(b + 1))
end

return recipe.cmake {
    name = "uriparser",
    version = "634b678",
    license = "BSD-3-Clause",
    homepage = "https://github.com/uriparser/uriparser",
    description = "Strictly RFC 3986 compliant URI parsing library",
    source = {
        url = "https://codeload.github.com/uriparser/uriparser/tar.gz/634b678fa858abf1d1ebc0634e96e9e29596e92a",
        sha256 = "91356109d1ec6ae4a4380653905acebde44d40f60fba94095596195bc58799b0",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = function(ctx)
            local d = {
                BUILD_SHARED_LIBS = "OFF",
                URIPARSER_BUILD_CHAR = "ON",
                URIPARSER_BUILD_WCHAR_T = "ON",
                URIPARSER_BUILD_TOOLS = "ON",
                URIPARSER_BUILD_TESTS = "OFF", -- feature gate appends =ON
                URIPARSER_BUILD_DOCS = "OFF",  -- Doxygen tool port pending
                URIPARSER_ENABLE_INSTALL = "ON",
                URIPARSER_WARNINGS_AS_ERRORS = "OFF",
                CMAKE_FIND_PACKAGE_PREFER_CONFIG = "ON",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_BUILD_TYPE = "Release",
            }
            local gtest = ctx.dep("googletest")
            if gtest then
                local libdir = (gtest.libdirs or {})[1]
                if libdir then d.GTest_DIR = libdir .. "/cmake/GTest" end
            end
            return d
        end,
    },
    pre_build = function(ctx)
        -- GTestConfig.cmake exports imported targets, not the old
        -- FindGTest module's GTEST_BOTH_LIBRARIES variable.  Inject the
        -- source-built imported targets locally instead of searching the host.
        -- Idempotent: the prepared source tree survives between runs, so only
        -- patch while upstream's spelling is still there.
        local cm = ctx.src .. "/CMakeLists.txt"
        local text = assert(fs.read(cm), "gcpkg: uriparser: cannot read " .. cm)
        if text:find("${GTEST_BOTH_LIBRARIES}", 1, true) then
            patch_plain(cm, "${GTEST_BOTH_LIBRARIES}",
                        "GTest::gtest GTest::gtest_main")
        end
    end,
    post_install = function(ctx)
        local on = ctx.features.enabled
        local vdir = ctx.build_dir .. "/verify"
        fs.mkdirs(vdir)
        -- Upstream's install rules ship the libraries, headers, CLI and pkg-config
        -- file only; the licence text is installed from the untouched tarball,
        -- behind its own feature so it can be opted out of separately.
        if on["license"] then
            local text = assert(fs.read(ctx.src .. "/COPYING"),
                                "gcpkg: uriparser: COPYING missing from the tarball")
            local docdir = ctx.prefix .. "/share/doc/uriparser"
            fs.mkdirs(docdir)
            fs.write(docdir .. "/COPYING", text)
        end
        -- Doxygen is a documentation TOOL, not a library capability: it is not
        -- part of the build, and there is no docs feature to promise otherwise.
        if on["tests"] then
            local out = vdir .. "/uriparser-ctest.out"
            ctx.exec({ "sh", "-c",
                       "cd " .. ctx.build_dir .. " && ctest --output-on-failure " ..
                       "--timeout 600 --parallel " .. tostring(ctx.jobs) ..
                       " > " .. out .. " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
                     { cwd = ctx.build_dir, log = ctx.log })
            local text = assert(fs.read(out), "gcpkg: uriparser: missing ctest output")
            local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
            assert(text:find("100% tests passed", 1, true),
                   "gcpkg: uriparser: upstream ctest did not pass:\n" .. text)
            assert(rc == "0", "gcpkg: uriparser: ctest exited with " .. rc)
        end
        local facts = {
            "policy=upstream_cmake_library_install_plus_upstream_ctest_suite",
            "version=634b678 (the commit ada 2.9.2 benchmarks use)",
            "source_patch=YES (one line of build system, no uriparser source touched)",
            "patch_1=CMakeLists.txt: ${GTEST_BOTH_LIBRARIES} replaced by " ..
                "GTest::gtest GTest::gtest_main, because GTestConfig.cmake exports " ..
                "imported targets instead of the old FindGTest variables",
            "network_at_build=NO",
            "library=" .. (on["shared"] and "shared" or "static") ..
                " (char + wchar_t APIs)",
            "tests_framework=GoogleTest from the gcpkg googletest port",
            "docs=NOT BUILT (URIPARSER_BUILD_DOCS=OFF: Doxygen is a documentation " ..
                "tool port that gcpkg does not provide; it is not a library " ..
                "capability, so no docs feature is declared)",
        }
        if on["tests"] then
            local text = fs.read(vdir .. "/uriparser-ctest.out") or ""
            local total = tonumber(text:match("out of (%d+)") or "0") or 0
            facts[#facts + 1] = "ctest_cases=" .. tostring(total)
        else
            facts[#facts + 1] = "tests_run=0 (feature tests OFF)"
        end
        facts[#facts + 1] = ""
        fs.write(vdir .. "/uriparser-facts.txt", table.concat(facts, "\n"))
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "uriparser" },
        binaries = { "@PREFIX@/bin" },
    },
}
