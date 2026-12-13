-- Atomic `ports/pcre2--pcre2project/pcre2grep`: links installed `pcre2-8` (ZERO rebuild!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local p8 = assert(ctx.dep("ports/pcre2--pcre2project/pcre2-8"), "missing ports/pcre2--pcre2project/pcre2-8")
        local zDep = ctx.dep("ports/zlib--madler")
        local bzDep = ctx.dep("ports/bzip2--sourceware/libbz2")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local depKeys = { p8.key }
        if zDep then depKeys[#depKeys + 1] = zDep.key end
        if bzDep then depKeys[#depKeys + 1] = bzDep.key end
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, depKeys), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                local macros = {
                    HAVE_STDINT_H = true,
                    HAVE_INTTYPES_H = true,
                    HAVE_STDLIB_H = true,
                    HAVE_STRING_H = true,
                    HAVE_SYS_STAT_H = true,
                    HAVE_SYS_TYPES_H = true,
                    HAVE_UNISTD_H = (targetOs ~= "windows"),
                    HAVE_DIRENT_H = (targetOs ~= "windows"),
                    HAVE_STRERROR = true,
                    HAVE_MEMMOVE = true,
                    SUPPORT_PCRE2_8 = true,
                    SUPPORT_LIBZ = (zDep ~= nil),
                    SUPPORT_LIBBZ2 = (bzDep ~= nil),
                    PCRE2GREP_BUFSIZE = 20480,
                    PCRE2GREP_MAX_BUFSIZE = 1048576,
                }
                atomic.render_config_h({
                    output = util.join(c.src, "config.h"),
                    guard = "PCRE2GREP_CONFIG_H",
                    macros = macros,
                })
                local incs = { '"' .. p8.prefix .. '/include"', '"${CMAKE_CURRENT_SOURCE_DIR}"', '"${CMAKE_CURRENT_SOURCE_DIR}/src"' }
                local lds = { '"' .. p8.prefix .. '/lib"' }
                local libs = { "pcre2-8" }
                if zDep then
                    incs[#incs + 1] = '"' .. zDep.prefix .. '/include"'
                    lds[#lds + 1] = '"' .. zDep.prefix .. '/lib"'
                    libs[#libs + 1] = "z"
                end
                if bzDep then
                    incs[#incs + 1] = '"' .. bzDep.prefix .. '/include"'
                    lds[#lds + 1] = '"' .. bzDep.prefix .. '/lib"'
                    libs[#libs + 1] = "bz2"
                end
                local staticDef = (p8.linkage == "shared") and "" or "PCRE2_STATIC"
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(pcre2grep LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(pcre2grep src/pcre2grep.c)
target_include_directories(pcre2grep PRIVATE %s)
target_compile_definitions(pcre2grep PRIVATE HAVE_CONFIG_H %s)
target_link_directories(pcre2grep PRIVATE %s)
target_link_libraries(pcre2grep PRIVATE %s)
install(TARGETS pcre2grep RUNTIME DESTINATION bin)
]], rpaths, table.concat(incs, " "), staticDef, table.concat(lds, " "), table.concat(libs, " ")))
            end,
            cmake = { generator = "Ninja" },
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
