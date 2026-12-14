-- Direct gcpkg build (cc.executable) for llvm-project-compiler-rt-sanitizer-common-01-basic
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "llvm-project-compiler-rt-sanitizer-common-01-basic",
    dependencies = { "toolchains/llvm-project/compiler-rt/sanitizer-common" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/llvm_project_compiler_rt_sanitizer_common_01_basic",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cc or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "llvm-project-compiler-rt-sanitizer-common-01-basic",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
