-- Atomic `ports/zstd--facebook/cli`: compiles ONLY `programs/*.c`, patches `benchzstd.c` to use external `<xxhash.h>`,
-- and links pre-built `ports/zstd--facebook/libzstd` + `ports/xxhash--cyan4973/xxh64` (ZERO duplicate lib compilation!).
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
        local progDir = util.join(src, "programs")
        local patchCommon = common.prepare_patched_common_inc(ctx, atomic, src)
        local patchProg = util.join(ctx.build_dir, "patched_programs")
        ctx.fs.mkdirs(patchProg)

        local sources = {}
        for _, f in ipairs(atomic.collect_files(progDir, { "%.c$" })) do
            local base = f:match("([^/\\]+)$")
            if base == "benchzstd.c" then
                local dst = util.join(patchProg, base)
                atomic.patch_file_anchors(f, dst, {
                    {
                        desc = "replace vendored ../lib/common/xxhash.h include with owning port <xxhash.h>",
                        find = '#include "../lib/common/xxhash.h"',
                        replace = "#include <xxhash.h>",
                    },
                }, { port = ctx.name })
                sources[#sources + 1] = dst
            else
                sources[#sources + 1] = f
            end
        end
        assert(#sources > 0, "zstd/cli: no C sources found in " .. progDir)

        local zHdr = assert(ctx.dep("ports/zstd--facebook/headers"), "missing ports/zstd--facebook/headers")
        local xxhHdr = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
        local libDep = assert(ctx.dep("ports/zstd--facebook/libzstd"), "missing ports/zstd--facebook/libzstd")
        local xxhDep = assert(ctx.dep("ports/xxhash--cyan4973/xxh64"), "missing ports/xxhash--cyan4973/xxh64")

        local linkLibs = {
            assert(atomic.find_dep_lib(libDep, { "zstd" }), "missing libzstd"),
            assert(atomic.find_dep_lib(xxhDep, { "xxh64" }), "missing libxxh64"),
        }
        if prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
        end

        local res = atomic.build_atomic_exe(ctx, {
            exe_name = "zstd",
            languages = "C",
            sources = sources,
            include_dirs = {
                patchCommon,
                (xxhHdr.includes and xxhHdr.includes[1]) or util.join(xxhHdr.prefix, "include"),
                (zHdr.includes and zHdr.includes[1]) or util.join(zHdr.prefix, "include"),
                progDir,
                util.join(src, "lib"),
                util.join(src, "lib", "common"),
                util.join(src, "lib", "compress"),
                util.join(src, "lib", "dictBuilder"),
            },
            defines = { "ZSTD_MULTITHREAD", "ZSTD_LEGACY_SUPPORT=5" },
            link_libs = linkLibs,
            dep_keys = { libDep.key, xxhDep.key },
        })
        if prof.os ~= "windows" then
            local binDir = util.join(ctx.prefix, "bin")
            for _, alias in ipairs({ "unzstd", "zstdcat", "zstdmt" }) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, "zstd", dst)
                end
            end
        end
        return res
    end,
}
