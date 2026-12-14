-- any-lite v0.4.0 -- gcpkg port definition.
-- Header-only std::any backport, built through upstream CMake so the
-- bundled tests and examples are REAL compiled targets (not a single
-- synthetic probe TU).  No system test framework is used: lest_cpp03.hpp
-- ships inside the tarball; example 04 uses the source-built variant-lite
-- port via the examples feature gate.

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
return recipe.cmake {
    cmake = {
        -- Defaults OFF; features.yaml appends -D...=ON last and
        -- cmake.lua's dedup_defines keeps the last -DNAME=VALUE.
        defines = { CMAKE_INSTALL_INCLUDEDIR = "include", CMAKE_INSTALL_LIBDIR = "lib" },
    },
    pre_build = function(ctx)
        -- Clang 23 in -std=c++98 mode does not declare std::swap via
        -- <utility> alone; the nonstd::any implementation calls it.  Add
        -- <algorithm> in the nonstd branch instead of dropping the C++98
        -- test variant.  This is a source fix inside the store, not a probe.
        local hp = ctx.src .. "/include/nonstd/any.hpp"
        local src = fs.read(hp) or ""
        if not src:find("#include <algorithm>", 1, true) then
            local anchor = "#else // any_USES_STD_ANY\n\n#include <utility>\n"
            local a, b = src:find(anchor, 1, true)
            if a then
                src = src:sub(1, b) ..
                      "#include <algorithm>  // std::swap for C++98\n" ..
                      src:sub(b + 1)
                fs.write(hp, src)
            end
        end
        -- Upstream ships example/*.cpp but NO example/CMakeLists.txt.
        -- Provide one inside the source tree rather than turning the
        -- examples feature off.  The variant-lite include dir comes from
        -- its installed gcpkg manifest, not a hardcoded system path.
        local dep = ctx.dep("variant-lite")
        local inc = dep and (dep.includes or {})[1] or ""
        fs.write(ctx.src .. "/example/gcpkg-deps.cmake",
                 'set(GCPKG_VARIANT_LITE_INCLUDE "' .. inc .. '")\n')
        fs.write(ctx.src .. "/example/CMakeLists.txt", [[
include("${CMAKE_CURRENT_SOURCE_DIR}/gcpkg-deps.cmake")
include_directories("${GCPKG_VARIANT_LITE_INCLUDE}")
foreach(example_src
        01-basic.cpp
        02-property.cpp
        03-example.cpp
        04-any-variant.cpp
        05-no-exceptions.cpp)
  get_filename_component(example_name "${example_src}" NAME_WE)
  add_executable(any-lite-${example_name} "${example_src}")
  target_link_libraries(any-lite-${example_name} PRIVATE any-lite)
  set_target_properties(any-lite-${example_name} PROPERTIES CXX_STANDARD 17)
endforeach()
]])
    end,
    post_install = function(ctx)
        local vdir = ctx.build_dir .. "/verify"
        fs.mkdirs(vdir)
        -- Upstream's install rules ship the headers only, so the licence text is
        -- installed from the untouched tarball -- behind its own feature so it can
        -- be opted out of separately from the build.
        if ctx.features.enabled["license"] then
            local text = assert(fs.read(ctx.src .. "/LICENSE.txt"),
                                "gcpkg: any-lite: LICENSE.txt missing from the tarball")
            local docdir = ctx.prefix .. "/share/doc/any-lite"
            fs.mkdirs(docdir)
            fs.write(docdir .. "/LICENSE.txt", text)
        end
        -- The tests are a default-ON feature: actually run them, not just
        -- compile them.  ctest is a build tool, not a library probe.  The output
        -- is kept in the build directory as evidence.
        if ctx.features.enabled["tests"] then
            local out = vdir .. "/any-lite-ctest.out"
            ctx.exec({ "sh", "-c",
                       "cd " .. ctx.build_dir .. " && ctest --output-on-failure " ..
                       "--timeout 600 --parallel " .. tostring(ctx.jobs) ..
                       " > " .. out .. " 2>&1 < /dev/null; echo $? > " .. out .. ".rc" },
                     { cwd = ctx.build_dir, log = ctx.log })
            local text = assert(fs.read(out),
                                "gcpkg: any-lite: missing ctest output")
            local rc = (fs.read(out .. ".rc") or "?"):gsub("%s", "")
            assert(text:find("100% tests passed", 1, true),
                   "gcpkg: any-lite: upstream ctest did not pass:\n" .. text)
            assert(rc == "0", "gcpkg: any-lite: ctest exited with " .. rc)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
