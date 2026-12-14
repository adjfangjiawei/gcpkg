-- Direct gcpkg build (cc.executable) for bzip2-libbz2-01-buffer-compress-decompress
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "bzip2-libbz2-01-buffer-compress-decompress",
    dependencies = { "bzip2--sourceware/libbz2" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/bzip2_libbz2_01_buffer_compress_decompress",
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
            tag = "bzip2-libbz2-01-buffer-compress-decompress",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
