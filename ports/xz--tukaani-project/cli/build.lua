-- Atomic `ports/xz--tukaani-project/cli`: compiles ONLY `src/xz/*.c`, links pre-built `common` + `liblzma`
-- (ZERO duplicate `tuklib_*.c` compilation, ZERO upstream CMakeLists.txt!).
local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    resolve_inputs = common.resolve_inputs,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)

        local src = recipe.acquire_source(ctx)
        local xzDir = util.join(src, "src", "xz")
        local sources = atomic.collect_files(xzDir, { "%.c$" })
        assert(#sources > 0, "xz/cli: no C sources found in " .. xzDir)

        local cfgDep = assert(ctx.dep("ports/xz--tukaani-project/config"), "missing ports/xz--tukaani-project/config")
        local comDep = assert(ctx.dep("ports/xz--tukaani-project/common"), "missing ports/xz--tukaani-project/common")
        local libDep = assert(ctx.dep("ports/xz--tukaani-project/liblzma"), "missing ports/xz--tukaani-project/liblzma")
        local incDirs = common.xz_include_dirs(src, cfgDep)
        incDirs[#incDirs + 1] = xzDir

        local linkLibs = {
            assert(atomic.find_dep_lib(libDep, { "lzma" }), "missing liblzma"),
            assert(atomic.find_dep_lib(comDep, { "lzma_common" }), "missing liblzma_common"),
        }
        if prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
        end
        local defines = {
            "HAVE_CONFIG_H",
            "HAVE_ENCODERS", "HAVE_DECODERS", "HAVE_LZIP_DECODER",
            "HAVE_CHECK_CRC32", "HAVE_CHECK_CRC64", "HAVE_CHECK_SHA256",
            "HAVE_ENCODER_LZMA1", "HAVE_DECODER_LZMA1",
            "HAVE_ENCODER_LZMA2", "HAVE_DECODER_LZMA2",
            "HAVE_ENCODER_DELTA", "HAVE_DECODER_DELTA",
            "HAVE_ENCODER_X86", "HAVE_DECODER_X86",
            "HAVE_ENCODER_ARM", "HAVE_DECODER_ARM",
            "HAVE_ENCODER_ARM64", "HAVE_DECODER_ARM64",
            "HAVE_ENCODER_ARMTHUMB", "HAVE_DECODER_ARMTHUMB",
            "HAVE_ENCODER_POWERPC", "HAVE_DECODER_POWERPC",
            "HAVE_ENCODER_RISCV", "HAVE_DECODER_RISCV",
            "HAVE_ENCODER_IA64", "HAVE_DECODER_IA64",
            "HAVE_ENCODER_SPARC", "HAVE_DECODER_SPARC",
        }
        if libDep.linkage ~= "shared" then defines[#defines + 1] = "LZMA_API_STATIC" end

        local res = atomic.build_atomic_exe(ctx, {
            exe_name = "xz",
            languages = "C",
            sources = sources,
            include_dirs = incDirs,
            defines = defines,
            link_libs = linkLibs,
            dep_keys = { libDep.key, comDep.key },
        })
        if prof.os ~= "windows" then
            local binDir = util.join(ctx.prefix, "bin")
            for _, alias in ipairs({ "unxz", "xzcat", "lzma", "unlzma", "lzcat" }) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, "xz", dst)
                end
            end
        end
        return res
    end,
}
