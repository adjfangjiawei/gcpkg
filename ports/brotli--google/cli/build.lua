-- Atomic `ports/brotli--google/cli`: links installed `common`/`dec`/`enc` with `$ORIGIN` RPATH.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local c = assert(ctx.dep("ports/brotli--google/common"), "missing ports/brotli--google/common")
        local d = assert(ctx.dep("ports/brotli--google/dec"), "missing ports/brotli--google/dec")
        local e = assert(ctx.dep("ports/brotli--google/enc"), "missing ports/brotli--google/enc")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { e.key, d.key, c.key }), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(cx)
                cx.fs.write(util.join(cx.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(brotli_cli LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(brotli_bin c/tools/brotli.c)
set_target_properties(brotli_bin PROPERTIES OUTPUT_NAME brotli)
target_include_directories(brotli_bin PRIVATE
  "%s/include" "%s/include" "%s/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/c/include"
)
target_link_directories(brotli_bin PRIVATE "%s/lib" "%s/lib" "%s/lib")
target_link_libraries(brotli_bin PRIVATE brotlienc brotlidec brotlicommon)
if(NOT WIN32)
  target_link_libraries(brotli_bin PRIVATE m)
endif()
install(TARGETS brotli_bin RUNTIME DESTINATION bin)
]], rpaths, c.prefix, d.prefix, e.prefix, e.prefix, d.prefix, c.prefix))
            end,
            cmake = { generator = "Ninja" },
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
