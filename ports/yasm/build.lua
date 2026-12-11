-- yasm 1.3.0 -- modular x86/x86_64 assembler.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "yasm",
    version = "1.3.0",
    license = "BSD-2-Clause",
    homepage = "https://yasm.tortall.net",
    description = "Complete rewrite of the NASM assembler supporting x86 and AMD64",
    source = {
        url = "https://www.tortall.net/projects/yasm/releases/yasm-1.3.0.tar.gz",
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        -- Yasm 1.3.0 CMake scripts read deprecated target LOCATION property (CMP0026).
        local macros = ctx.src .. "/cmake/modules/YasmMacros.cmake"
        local mtxt = gcpkg.fs.read(macros)
        mtxt = mtxt
            :gsub("get_target_property%(_tmp_GENPERF_EXE genperf LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENPERF_EXE}", "COMMAND $<TARGET_FILE:genperf>")
            :gsub("DEPENDS %${_tmp_GENPERF_EXE}", "DEPENDS genperf")
            :gsub("get_target_property%(_tmp_RE2C_EXE re2c LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_RE2C_EXE}", "COMMAND $<TARGET_FILE:re2c>")
            :gsub("DEPENDS %${_tmp_RE2C_EXE}", "DEPENDS re2c")
            :gsub("get_target_property%(_tmp_GENMACRO_EXE genmacro LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENMACRO_EXE}", "COMMAND $<TARGET_FILE:genmacro>")
            :gsub("DEPENDS %${_tmp_GENMACRO_EXE}", "DEPENDS genmacro")
        gcpkg.fs.write(macros, mtxt)

        local nasm_cm = ctx.src .. "/modules/preprocs/nasm/CMakeLists.txt"
        local ntxt = gcpkg.fs.read(nasm_cm)
        ntxt = ntxt
            :gsub("get_target_property%(_tmp_GENVERSION_EXE genversion LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENVERSION_EXE}", "COMMAND $<TARGET_FILE:genversion>")
            :gsub("DEPENDS %${_tmp_GENVERSION_EXE}", "DEPENDS genversion")
        gcpkg.fs.write(nasm_cm, ntxt)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yasm" },
        binaries = { "@PREFIX@/bin" },
    },
}
