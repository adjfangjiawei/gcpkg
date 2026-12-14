-- ports/fmt--fmtlib -- Atomic direct-C++ build via plugins/systems/cc (ONLY src/format.cc + src/os.cc;
-- ZERO official CMake configure, ZERO host `/usr/bin/make` or `/usr/bin/pkg-config` leaks).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode ~= "source" then
            local ch = ctx.use("plugins/channels/" .. ctx.mode)
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local cc = ctx.use("plugins/systems/cc")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local incDst = util.join(ctx.prefix, "include")
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incDst)
        fs.mkdirs(libDir)
        fs.copy_tree(util.join(srcDir, "include"), incDst)

        local isShared = (ctx.features and ctx.features.shared == true)
        local defs = isShared and { "FMT_LIB_EXPORT", "FMT_SHARED" } or {}
        cc.build_library(ctx, {
            name = "fmt",
            cxx = true,
            std = "c++17",
            sources = {
                util.join(srcDir, "src", "format.cc"),
                util.join(srcDir, "src", "os.cc"),
            },
            includes = { util.join(srcDir, "include") },
            defines = defs,
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "fmt",
                version = ctx.version,
                description = "A modern formatting library",
                libs = { "fmt" },
                cflags = isShared and "-I${includedir} -DFMT_SHARED" or "-I${includedir}",
            })
        end

        local cmakeDir = util.join(libDir, "cmake", "fmt")
        fs.mkdirs(cmakeDir)
        local libExt = isShared and ((ctx.os == "macos") and ".dylib" or ((ctx.os == "windows") and ".dll" or ".so")) or ".a"
        fs.write(util.join(cmakeDir, "fmt-config.cmake"), string.format([[
get_filename_component(_fmt_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
if(NOT TARGET fmt::fmt)
  add_library(fmt::fmt %s IMPORTED)
  set_target_properties(fmt::fmt PROPERTIES
    IMPORTED_LOCATION "${_fmt_prefix}/lib/libfmt%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_fmt_prefix}/include"
  )
endif()
if(NOT TARGET fmt::fmt-header-only)
  add_library(fmt::fmt-header-only INTERFACE IMPORTED)
  set_target_properties(fmt::fmt-header-only PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${_fmt_prefix}/include"
    INTERFACE_COMPILE_DEFINITIONS "FMT_HEADER_ONLY=1"
  )
endif()
]], isShared and "SHARED" or "STATIC", libExt))

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = { incDst },
            libdirs = { libDir },
            libs = { "fmt" },
            binaries = {},
        }
    end,
}
