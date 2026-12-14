-- Direct gcpkg build (cc.executable) for llvm-project-clang-tools-extra-clang-tidy-cppcoreguidelines-01-basic
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "llvm-project-clang-tools-extra-clang-tidy-cppcoreguidelines-01-basic",
    dependencies = { "toolchains/llvm-project/clang-tools-extra/clang-tidy/cppcoreguidelines" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/llvm_project_clang_tools_extra_clang_tidy_cppcoreguidelines_01_basic",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cxx or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "llvm-project-clang-tools-extra-clang-tidy-cppcoreguidelines-01-basic",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
