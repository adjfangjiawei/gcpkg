-- Atomic `ports/bzip2--sourceware/cli`: links installed `ports/bzip2--sourceware/libbz2` (ZERO rebuild, ZERO bare `ln`!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local lib = assert(ctx.dep("ports/bzip2--sourceware/libbz2"), "missing ports/bzip2--sourceware/libbz2")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { lib.key }), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(bzip2_cli LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(bzip2_bin bzip2.c)
set_target_properties(bzip2_bin PROPERTIES OUTPUT_NAME bzip2)
target_include_directories(bzip2_bin PRIVATE "%s/include")
target_link_directories(bzip2_bin PRIVATE "%s/lib")
target_link_libraries(bzip2_bin PRIVATE bz2)

add_executable(bzip2recover bzip2recover.c)
install(TARGETS bzip2_bin bzip2recover RUNTIME DESTINATION bin)
]], rpaths, lib.prefix, lib.prefix))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                if util.path_sep() == ":" then
                    local bin = util.join(c.prefix, "bin")
                    pcall(c.fs.symlink, "bzip2", util.join(bin, "bunzip2"))
                    pcall(c.fs.symlink, "bzip2", util.join(bin, "bzcat"))
                end
            end,
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
