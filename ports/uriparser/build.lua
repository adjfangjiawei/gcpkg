-- uriparser 634b678 -- gcpkg port.
-- Upstream CMake build with every library capability ON by default.  Its
-- check_* / compiler probes are short-circuited by gcpkg's shared triplet
-- facts; GTest comes from the source-built googletest port via a local
-- CONFIG package, not from the host.  Doxygen docs stay OFF (a documentation
-- TOOL, not a library capability; its tool port is a separate audit item).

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
        local _spec = (function()
local function patch_plain(path, old, new)
    local s = assert(fs.read(path), "gcpkg: cannot read " .. path)
    local a, b = s:find(old, 1, true)
    assert(a, "gcpkg: expected literal match in " .. path .. ": " .. old)
    fs.write(path, s:sub(1, a - 1) .. new .. s:sub(b + 1))
end

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local d = {
                CMAKE_FIND_PACKAGE_PREFER_CONFIG = "ON",
                CMAKE_INSTALL_INCLUDEDIR = "include",
                CMAKE_INSTALL_LIBDIR = "lib",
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
