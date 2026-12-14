-- Zero-rebuild umbrella for sokol--floooh (composes atomic sokol--floooh/* + unified sokolConfig.cmake/sokol.pc).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local fs = ctx.fs
        local _spec = (function()
return recipe.meta {
    build = function(ctx)
        local incDirs, pcReqs, cmakeIncludes, targets = {}, {}, {}, {}
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.includes then for _, p in ipairs(d.includes) do incDirs[#incDirs + 1] = p end end
            if d.name and d.name:sub(1, 14) == "sokol--floooh/" and d.prefix then
                local mod = d.name:sub(15)
                local pc = "sokol-" .. mod
                local cm = "sokol_" .. mod
                pcReqs[#pcReqs + 1] = pc
                targets[#targets + 1] = "sokol::" .. mod
                local dk = util.basename(d.prefix)
                local absCfg = util.join(d.prefix, "lib", "cmake", cm):gsub("\\", "/")
                cmakeIncludes[#cmakeIncludes + 1] = string.format(
                    '  find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    cm, dk, cm, absCfg)
            end
        end

        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "sokol")
        fs.mkdirs(cmakeDir)

        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "sokol",
            description = ctx.description or "Modular sokol umbrella bundle",
            version = "1.0.0",
            requires = pcReqs,
        })

        fs.write(util.join(cmakeDir, "sokolConfig.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_SOKOL_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_SOKOL_UMBRELLA_LOADED TRUE)
%s
  if(NOT TARGET sokol::sokol)
    add_library(sokol::sokol INTERFACE IMPORTED)
    set_target_properties(sokol::sokol PROPERTIES
      INTERFACE_LINK_LIBRARIES "%s"
    )
  endif()
endif()
]], table.concat(cmakeIncludes, "\n"), table.concat(targets, ";")))

        fs.write(util.join(cmakeDir, "sokolConfigVersion.cmake"), [[
set(PACKAGE_VERSION "1.0.0")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]])

        return {
            meta = true,
            includes = util.uniq(incDirs),
            libdirs = {},
            libs = {},
            defines = ctx.defines or {},
            link_flags = ctx.link_flags or {},
            binaries = {},
            compdb_files = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
