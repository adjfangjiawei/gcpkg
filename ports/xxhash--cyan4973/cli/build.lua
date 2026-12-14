-- Atomic CLI port `ports/xxhash--cyan4973/cli` (`xxhsum` linking pre-built `libxxhash`, ZERO `xxhash.c` recompilation)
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
        local cliDir = util.join(src, "cli")
        local sources = atomic.collect_files(cliDir, { "%.c$" })
        assert(#sources > 0, "xxhash/cli: no CLI sources found in " .. cliDir)

        local hdrDep = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
        local libDep = assert(ctx.dep("ports/xxhash--cyan4973/libxxhash"), "missing ports/xxhash--cyan4973/libxxhash")
        local libPath = assert(atomic.find_dep_lib(libDep, { "xxhash" }), "missing libxxhash archive/shared library")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local res = atomic.build_atomic_exe(ctx, {
            exe_name = "xxhsum",
            languages = "C",
            sources = sources,
            include_dirs = { cliDir, hdrInc },
            link_libs = { libPath },
            dep_keys = { libDep.key },
        })
        -- Provide standard xxh32sum / xxh64sum / xxh128sum / xxh3sum command aliases on POSIX
        if prof.os ~= "windows" then
            local binDir = util.join(ctx.prefix, "bin")
            for _, alias in ipairs({ "xxh32sum", "xxh64sum", "xxh128sum", "xxh3sum" }) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, "xxhsum", dst)
                end
            end
        end
        return res
    end,
}
