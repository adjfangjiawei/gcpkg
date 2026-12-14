-- Atomic `ports/lz4/cli`: links installed `ports/lz4/liblz4` + `xxhash/{xxh32,xxh64}` with `$ORIGIN` RPATH (ZERO vendored xxhash, ZERO liblz4 rebuild!).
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
        local patchDir = util.join(ctx.build_dir, "patched_programs")
        ctx.fs.mkdirs(patchDir)

        local sources = {}
        local rawFiles = atomic.collect_files(progDir, { "%.c$" })
        assert(#rawFiles > 0, "lz4/cli: no C sources found in " .. progDir)
        for _, f in ipairs(rawFiles) do
            local base = f:match("([^/\\]+)$")
            if base == "bench.c" or base == "lz4io.c" then
                local dst = util.join(patchDir, base)
                atomic.patch_file_anchors(f, dst, {
                    {
                        desc = "replace vendored local xxhash.h include with owning port <xxhash.h>",
                        find = '#include "xxhash.h"',
                        replace = "#include <xxhash.h>",
                    },
                }, { port = ctx.name })
                sources[#sources + 1] = dst
            else
                sources[#sources + 1] = f
            end
        end

        local lz4Hdr = assert(ctx.dep("ports/lz4/headers"), "missing ports/lz4/headers")
        local xxhHdr = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
        local lz4LibDep = assert(ctx.dep("ports/lz4/liblz4"), "missing ports/lz4/liblz4")
        local xxh32Dep = assert(ctx.dep("ports/xxhash--cyan4973/xxh32"), "missing ports/xxhash--cyan4973/xxh32")
        local xxh64Dep = assert(ctx.dep("ports/xxhash--cyan4973/xxh64"), "missing ports/xxhash--cyan4973/xxh64")

        local linkLibs = {
            assert(atomic.find_dep_lib(lz4LibDep, { "lz4" }), "missing liblz4"),
            assert(atomic.find_dep_lib(xxh32Dep, { "xxh32" }), "missing libxxh32"),
            assert(atomic.find_dep_lib(xxh64Dep, { "xxh64" }), "missing libxxh64"),
        }
        if prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
        end

        local res = atomic.build_atomic_exe(ctx, {
            exe_name = "lz4",
            languages = "C",
            sources = sources,
            include_dirs = {
                progDir,
                (lz4Hdr.includes and lz4Hdr.includes[1]) or util.join(lz4Hdr.prefix, "include"),
                (xxhHdr.includes and xxhHdr.includes[1]) or util.join(xxhHdr.prefix, "include"),
            },
            link_libs = linkLibs,
            dep_keys = { lz4LibDep.key, xxh32Dep.key, xxh64Dep.key },
        })
        if prof.os ~= "windows" then
            local binDir = util.join(ctx.prefix, "bin")
            for _, alias in ipairs({ "unlz4", "lz4cat", "lz4c" }) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, "lz4", dst)
                end
            end
        end
        return res
    end,
}
