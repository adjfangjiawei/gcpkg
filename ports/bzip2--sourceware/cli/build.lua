-- Atomic `ports/bzip2--sourceware/cli`: out-of-tree build of `bzip2` & `bzip2recover` linking `libbz2`.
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
        local hdrDep = assert(ctx.dep("ports/bzip2--sourceware/headers"), "missing ports/bzip2--sourceware/headers")
        local libDep = assert(ctx.dep("ports/bzip2--sourceware/libbz2"), "missing ports/bzip2--sourceware/libbz2")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        local libPath = assert(atomic.find_dep_lib(libDep, { "bz2" }), "missing libbz2")

        atomic.build_atomic_exe(ctx, {
            exe_name = "bzip2",
            languages = "C",
            sources = { util.join(src, "bzip2.c") },
            include_dirs = { hdrInc },
            link_libs = { libPath },
            dep_keys = { libDep.key },
            work_subdir = "cm_bzip2",
        })
        atomic.build_atomic_exe(ctx, {
            exe_name = "bzip2recover",
            languages = "C",
            sources = { util.join(src, "bzip2recover.c") },
            include_dirs = { hdrInc },
            work_subdir = "cm_bzip2recover",
        })
        if prof.os ~= "windows" then
            local binDir = util.join(ctx.prefix, "bin")
            for _, alias in ipairs({ "bunzip2", "bzcat" }) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, "bzip2", dst)
                end
            end
        end
        return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
    end,
}
