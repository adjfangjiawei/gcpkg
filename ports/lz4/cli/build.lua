-- Atomic `ports/lz4/cli`: links installed `ports/lz4/liblz4` with `$ORIGIN` RPATH (ZERO liblz4 rebuild!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local lib = assert(ctx.dep("ports/lz4/liblz4"), "missing ports/lz4/liblz4")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { lib.key }), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(lz4_cli LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(lz4_bin
  programs/bench.c programs/lorem.c programs/lz4cli.c programs/lz4io.c
  programs/threadpool.c programs/timefn.c programs/util.c
)
set_target_properties(lz4_bin PROPERTIES OUTPUT_NAME lz4)
target_include_directories(lz4_bin PRIVATE
  "%s/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/lib"
  "${CMAKE_CURRENT_SOURCE_DIR}/programs"
)
target_link_directories(lz4_bin PRIVATE "%s/lib")
target_link_libraries(lz4_bin PRIVATE lz4)
if(UNIX AND NOT APPLE)
  target_link_libraries(lz4_bin PRIVATE pthread)
endif()
install(TARGETS lz4_bin RUNTIME DESTINATION bin)
]], rpaths, lib.prefix, lib.prefix))
            end,
            cmake = { generator = "Ninja" },
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
