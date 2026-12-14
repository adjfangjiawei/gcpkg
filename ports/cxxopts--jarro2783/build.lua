-- ports/cxxopts--jarro2783 -- Pure atomic header-only build (ZERO CMake, ZERO host tool leaks).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode ~= "source" then
            local ch = ctx.use("plugins/channels/" .. ctx.mode)
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local incDst = util.join(ctx.prefix, "include")
        fs.mkdirs(incDst)
        fs.copy_tree(util.join(srcDir, "include"), incDst)

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "cxxopts",
                version = ctx.version,
                description = "Lightweight C++ option parser library (header-only)",
                libs = {},
                cflags = "-I${includedir}",
            })
        end

        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "cxxopts")
        fs.mkdirs(cmakeDir)
        fs.write(util.join(cmakeDir, "cxxopts-config.cmake"), [[
get_filename_component(_cxxopts_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
if(NOT TARGET cxxopts::cxxopts)
  add_library(cxxopts::cxxopts INTERFACE IMPORTED)
  set_target_properties(cxxopts::cxxopts PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${_cxxopts_prefix}/include"
  )
endif()
]])
        return {
            scope = "store",
            portable = true,
            exports_link_artifacts = false,
            includes = { incDst },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}
