-- abseil 20240722.0 -- zero-rebuild umbrella composing all 23 atomic Abseil ports
-- and emitting a unified `lib/cmake/absl/abslConfig.cmake` so downstream CMake
-- consumers (`find_package(absl CONFIG REQUIRED)`) work seamlessly against the
-- atomic store packages with zero duplicated binaries.
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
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
        local _spec = (function()
local function cmake_escape(p)
    return tostring(p or ""):gsub("\\", "/")
end

return recipe.define {
    build = function(ctx)
        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "absl")
        fs.mkdirs(cmakeDir)

        local lines = {
            "# Unified gcpkg abslConfig.cmake composing installed atomic abseil/* packages.",
            "get_property(_gcpkg_absl_umbrella_loaded GLOBAL PROPERTY _GCPKG_ABSL_UMBRELLA_LOADED)",
            "if(NOT _gcpkg_absl_umbrella_loaded)",
            "  set_property(GLOBAL PROPERTY _GCPKG_ABSL_UMBRELLA_LOADED TRUE)",
            "  include(CMakeFindDependencyMacro)",
            "  if(NOT TARGET Threads::Threads)",
            "    find_dependency(Threads)",
            "  endif()",
            "",
        }
        local seen = {}
        for _, dep in ipairs(ctx.all_dependencies or {}) do
            if type(dep) == "table" and type(dep.name) == "string" and dep.name:sub(1, 7) == "abseil/" then
                local mod = dep.name:sub(8)
                if mod ~= "" and not seen[mod] and dep.prefix then
                    local pkg = "absl_" .. mod
                    local cfgDir = util.join(dep.prefix, "lib", "cmake", pkg)
                    local depKey = dep.key or util.basename(dep.prefix)
                    if fs.isdir(cfgDir) then
                        seen[mod] = true
                        lines[#lines + 1] = string.format(
                            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_ABSL_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                            mod, pkg, depKey, pkg, cmake_escape(cfgDir)
                        )
                    end
                end
            end
        end
        lines[#lines + 1] = "endif()"
        fs.write(util.join(cmakeDir, "abslConfig.cmake"), table.concat(lines, "\n") .. "\n")

        local verNum = tostring(ctx.version or "20240722.0"):match("^(%d+)") or "20240722"
        fs.write(util.join(cmakeDir, "abslConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], verNum))

        return {
            meta = true,
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
    exports = {
        includes = {},
        libdirs = {},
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
