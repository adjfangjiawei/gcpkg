-- z3 4.14.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "z3--z3prover",
    version = "4.14.1",
    license = "MIT",
    homepage = "https://github.com/Z3Prover/z3",
    description = "Microsoft Z3 Theorem Prover and SMT Solver",
    source = {
        url = "https://codeload.github.com/Z3Prover/z3/tar.gz/refs/tags/z3-4.14.1",
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        -- target_arch_detect.cmake relies on try_run compile-error output, which is
        -- bypassed under no-try-compile; fall back to CMAKE_SYSTEM_PROCESSOR.
        local arch_cmake = ctx.src .. "/cmake/target_arch_detect.cmake"
        local txt = gcpkg.fs.read(arch_cmake)
        if not txt:find("GCPKG_ARCH_FALLBACK", 1, true) then
            txt = txt:gsub(
                'set%(%${OUTPUT_VAR} "%${arch}" PARENT_SCOPE%)',
                'if(NOT arch)\n    set(arch "${CMAKE_SYSTEM_PROCESSOR}") # GCPKG_ARCH_FALLBACK\n  endif()\n  set(${OUTPUT_VAR} "${arch}" PARENT_SCOPE)'
            )
            gcpkg.fs.write(arch_cmake, txt)
        end
    end,
    cmake = {
        defines = {
            BUILTIN_ATOMIC = "1",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "z3" },
        link_flags = { "-lpthread", "-lm" },
        binaries = { "@PREFIX@/bin" },
    },
}
