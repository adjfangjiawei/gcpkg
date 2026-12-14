-- ports/simdjson -- Atomic direct-C++ build via plugins/systems/cc (singleheader/simdjson.cpp;
-- ZERO official CMake configure, ZERO host `/usr/lib/llvm-23/bin` or `os.getenv("PATH")` leaks).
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
        local singleHdr = util.join(srcDir, "singleheader", "simdjson.h")
        local singleCpp = util.join(srcDir, "singleheader", "simdjson.cpp")
        if fs.isfile(singleHdr) then
            fs.copy(singleHdr, util.join(incDst, "simdjson.h"))
        elseif fs.isdir(util.join(srcDir, "include")) then
            fs.copy_tree(util.join(srcDir, "include"), incDst)
        end

        local srcFile = fs.isfile(singleCpp) and singleCpp or util.join(srcDir, "src", "simdjson.cpp")
        local isShared = (ctx.features and ctx.features.shared == true)
        local defs = { "SIMDJSON_THREADS_ENABLED=1" }
        if isShared then defs[#defs + 1] = "SIMDJSON_BUILDING_WINDOWS_DYNAMIC_LIBRARY=1" end

        cc.build_library(ctx, {
            name = "simdjson",
            cxx = true,
            std = "c++17",
            sources = { srcFile },
            includes = { incDst, util.join(srcDir, "include"), util.join(srcDir, "src") },
            defines = defs,
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "simdjson",
                version = ctx.version,
                description = "Parsing gigabytes of JSON per second",
                libs = { "simdjson" },
                cflags = "-I${includedir}",
            })
        end

        local cmakeDir = util.join(libDir, "cmake", "simdjson")
        fs.mkdirs(cmakeDir)
        local libExt = isShared and ((ctx.os == "macos") and ".dylib" or ((ctx.os == "windows") and ".dll" or ".so")) or ".a"
        fs.write(util.join(cmakeDir, "simdjson-config.cmake"), string.format([[
get_filename_component(_simdjson_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
if(NOT TARGET simdjson::simdjson)
  add_library(simdjson::simdjson %s IMPORTED)
  set_target_properties(simdjson::simdjson PROPERTIES
    IMPORTED_LOCATION "${_simdjson_prefix}/lib/libsimdjson%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_simdjson_prefix}/include"
  )
endif()
]], isShared and "SHARED" or "STATIC", libExt))

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = { incDst },
            libdirs = { libDir },
            libs = { "simdjson" },
            binaries = {},
        }
    end,
}
