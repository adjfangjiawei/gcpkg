-- ffmpeg -- zero-rebuild umbrella composing installed atomic ffmpeg/* ports
-- and emitting a relocatable `lib/cmake/ffmpeg/ffmpegConfig.cmake` so downstream
-- CMake consumers (`find_package(ffmpeg CONFIG REQUIRED)`) work seamlessly against
-- the atomic store packages with zero duplicated binaries.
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
return recipe.define {
    build = function(ctx)
        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "ffmpeg")
        fs.mkdirs(cmakeDir)

        local lines = {
            "# Unified relocatable gcpkg ffmpegConfig.cmake composing installed atomic ffmpeg/* packages.",
            "get_property(_gcpkg_ffmpeg_umbrella_loaded GLOBAL PROPERTY _GCPKG_FFMPEG_UMBRELLA_LOADED)",
            "if(NOT _gcpkg_ffmpeg_umbrella_loaded)",
            "  set_property(GLOBAL PROPERTY _GCPKG_FFMPEG_UMBRELLA_LOADED TRUE)",
            "  include(CMakeFindDependencyMacro)",
            "  if(NOT TARGET Threads::Threads)",
            "    find_dependency(Threads)",
            "  endif()",
            "",
        }
        local seen = {}
        for _, dep in ipairs(ctx.all_dependencies or {}) do
            if type(dep) == "table" and type(dep.name) == "string" and dep.name:sub(1, 7) == "ffmpeg/" then
                local comp = dep.name:sub(8)
                if comp ~= "" and not seen[comp] and dep.prefix then
                    local pkg = "ffmpeg_" .. comp
                    local cfgDir = util.join(dep.prefix, "lib", "cmake", pkg)
                    local depKey = dep.key or util.basename(dep.prefix)
                    if fs.isdir(cfgDir) then
                        seen[comp] = true
                        lines[#lines + 1] = string.format(
                            '  get_property(_dep_loaded GLOBAL PROPERTY _GCPKG_FFMPEG_%s_LOADED)\n  if(NOT _dep_loaded)\n    find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()',
                            comp, pkg, depKey, pkg
                        )
                    end
                end
            end
        end
        lines[#lines + 1] = "endif()"
        fs.write(util.join(cmakeDir, "ffmpegConfig.cmake"), table.concat(lines, "\n") .. "\n")

        local verNum = tostring(ctx.version or "7.1.1")
        fs.write(util.join(cmakeDir, "ffmpegConfigVersion.cmake"), string.format([[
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
