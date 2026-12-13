-- Atomic `ports/xz--tukaani-project/cli`: links installed `ports/xz--tukaani-project/liblzma` (ZERO rebuild!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local lib = assert(ctx.dep("ports/xz--tukaani-project/liblzma"), "missing ports/xz--tukaani-project/liblzma")
        local ver = tostring(ctx.version or "5.8.1")
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, { lib.key }), ";")

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                local macros = {
                    PACKAGE_NAME = '"XZ Utils"',
                    PACKAGE_BUGREPORT = '"xz@tukaani.org"',
                    PACKAGE_URL = '"https://tukaani.org/xz/"',
                    PACKAGE_VERSION = '"' .. ver .. '"',
                    HAVE_STDINT_H = true,
                    HAVE_STDBOOL_H = true,
                    HAVE_INTTYPES_H = true,
                    HAVE_LIMITS_H = true,
                    HAVE_STRING_H = true,
                    HAVE_STRINGS_H = true,
                    HAVE_STDLIB_H = true,
                    HAVE_MEMORY_H = true,
                    HAVE_FCNTL_H = true,
                    HAVE_SYS_STAT_H = true,
                    HAVE_SYS_TYPES_H = true,
                    HAVE_UNISTD_H = (targetOs ~= "windows"),
                    HAVE_SYS_TIME_H = (targetOs ~= "windows"),
                    HAVE_SYS_PARAM_H = (targetOs ~= "windows"),
                    HAVE_GETOPT_H = (targetOs ~= "windows"),
                    HAVE_GETOPT_LONG = (targetOs ~= "windows"),
                    HAVE_UTIME = (targetOs ~= "windows"),
                    HAVE_FUTIMENS = (targetOs == "linux" or targetOs == "freebsd"),
                    HAVE_POSIX_FADVISE = (targetOs == "linux" or targetOs == "freebsd"),
                    HAVE_CLOCK_GETTIME = (targetOs ~= "windows"),
                    HAVE_PTHREAD_CONDATTR_SETCLOCK = (targetOs == "linux" or targetOs == "freebsd"),
                    HAVE_MBRTOWC = true,
                    HAVE_WCWIDTH = (targetOs ~= "windows"),
                    HAVE_DCGETTEXT = false,
                    MYTHREAD_POSIX = (targetOs ~= "windows"),
                    MYTHREAD_WIN95 = (targetOs == "windows"),
                    TUKLIB_CPUCORES_SYSCONF = (targetOs ~= "windows"),
                    TUKLIB_PHYSMEM_SYSCONF = (targetOs ~= "windows"),
                    ASSUME_RAM = 128,
                    HAVE_ENCODERS = true,
                    HAVE_DECODERS = true,
                }
                atomic.render_config_h({
                    output = util.join(c.src, "config.h"),
                    guard = "XZ_CLI_CONFIG_H",
                    macros = macros,
                })
                local staticDef = (lib.linkage == "shared") and "" or "LZMA_API_STATIC"
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(xz_cli LANGUAGES C)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_executable(xz_bin
  src/xz/args.c src/xz/coder.c src/xz/file_io.c src/xz/hardware.c
  src/xz/list.c src/xz/main.c src/xz/message.c src/xz/mytime.c
  src/xz/options.c src/xz/sandbox.c src/xz/signals.c src/xz/suffix.c src/xz/util.c
  src/common/tuklib_progname.c src/common/tuklib_exit.c src/common/tuklib_cpucores.c
  src/common/tuklib_physmem.c src/common/tuklib_open_stdxxx.c
  src/common/tuklib_mbstr_fw.c src/common/tuklib_mbstr_width.c
  src/common/tuklib_mbstr_wrap.c src/common/tuklib_mbstr_nonprint.c
)
set_target_properties(xz_bin PROPERTIES OUTPUT_NAME xz)
target_include_directories(xz_bin PRIVATE
  "%s/include"
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/common"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/xz"
)
target_compile_definitions(xz_bin PRIVATE HAVE_CONFIG_H %s)
target_link_directories(xz_bin PRIVATE "%s/lib")
target_link_libraries(xz_bin PRIVATE lzma)
if(UNIX AND NOT APPLE)
  target_link_libraries(xz_bin PRIVATE pthread)
endif()
install(TARGETS xz_bin RUNTIME DESTINATION bin)
]], rpaths, lib.prefix, staticDef, lib.prefix))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                if util.path_sep() == ":" then
                    local bin = util.join(c.prefix, "bin")
                    pcall(c.fs.symlink, "xz", util.join(bin, "unxz"))
                    pcall(c.fs.symlink, "xz", util.join(bin, "xzcat"))
                end
            end,
            exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
