-- Atomic `ports/zstd--facebook/cli`: links installed `ports/zstd--facebook/libzstd` (ZERO rebuild!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local lib = assert(ctx.dep("ports/zstd--facebook/libzstd"), "missing ports/zstd--facebook/libzstd")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { lib.key }), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(zstd_cli LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(zstd_bin
  programs/benchfn.c programs/benchzstd.c programs/datagen.c programs/dibio.c
  programs/fileio.c programs/fileio_asyncio.c programs/lorem.c programs/timefn.c
  programs/util.c programs/zstdcli.c programs/zstdcli_trace.c
)
set_target_properties(zstd_bin PROPERTIES OUTPUT_NAME zstd)
target_include_directories(zstd_bin PRIVATE
  "%s/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/lib"
  "${CMAKE_CURRENT_SOURCE_DIR}/lib/common"
  "${CMAKE_CURRENT_SOURCE_DIR}/programs"
)
target_compile_definitions(zstd_bin PRIVATE ZSTD_MULTITHREAD ZSTD_LEGACY_SUPPORT=5 ZSTD_NOBENCH=0)
target_link_directories(zstd_bin PRIVATE "%s/lib")
target_link_libraries(zstd_bin PRIVATE zstd)
if(UNIX AND NOT APPLE)
  target_link_libraries(zstd_bin PRIVATE pthread)
endif()
install(TARGETS zstd_bin RUNTIME DESTINATION bin)
]], rpaths, lib.prefix, lib.prefix))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                if util.path_sep() == ":" then
                    local bin = util.join(c.prefix, "bin")
                    pcall(c.fs.symlink, "zstd", util.join(bin, "unzstd"))
                    pcall(c.fs.symlink, "zstd", util.join(bin, "zstdcat"))
                end
            end,
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
