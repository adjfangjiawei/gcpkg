-- Atomic `ports/expat--libexpat/xmlwf`: links installed `ports/expat--libexpat/libexpat` (ZERO rebuild!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local lib = assert(ctx.dep("ports/expat--libexpat/libexpat"), "missing ports/expat--libexpat/libexpat")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { lib.key }), ";")
        local fmap = (targetOs == "windows") and "xmlwf/win32filemap.c" or "xmlwf/unixfilemap.c"

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(xmlwf LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(xmlwf
  xmlwf/xmlwf.c xmlwf/xmlfile.c xmlwf/codepage.c xmlwf/xmlmime.c %s
)
target_include_directories(xmlwf PRIVATE
  "%s/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/lib"
  "${CMAKE_CURRENT_SOURCE_DIR}/xmlwf"
)
target_compile_definitions(xmlwf PRIVATE HAVE_EXPAT_CONFIG_H)
target_link_directories(xmlwf PRIVATE "%s/lib")
target_link_libraries(xmlwf PRIVATE expat)
install(TARGETS xmlwf RUNTIME DESTINATION bin)
]], rpaths, fmap, lib.prefix, lib.prefix))
            end,
            cmake = { generator = "Ninja" },
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
