-- Atomic `ports/pcre2--pcre2project/pcre2grep`: out-of-tree CLI build linking `pcre2-8` (+ optional `zlib`/`bzip2`).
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

        local src = recipe.acquire_source(ctx)
        local cfgDep = assert(ctx.dep("ports/pcre2--pcre2project/config"), "missing ports/pcre2--pcre2project/config")
        local p8 = assert(ctx.dep("ports/pcre2--pcre2project/pcre2-8"), "missing ports/pcre2--pcre2project/pcre2-8")
        local zDep = ctx.dep("ports/zlib--madler/libz")
        local bzDep = ctx.dep("ports/bzip2--sourceware/libbz2")

        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
        local privInc = util.join(cfgDep.prefix, "include", "gcpkg_pcre2_config")
        local incDirs = { privInc, cfgInc, util.join(src, "src") }
        local linkLibs = { assert(atomic.find_dep_lib(p8, { "pcre2-8" }), "missing libpcre2-8") }
        local depKeys = { p8.key }
        local defines = { "HAVE_CONFIG_H", "SUPPORT_PCRE2_8=1", "PCRE2_CODE_UNIT_WIDTH=8" }
        if p8.linkage ~= "shared" then defines[#defines + 1] = "PCRE2_STATIC" end
        if zDep then
            for _, d in ipairs(zDep.includes or {}) do incDirs[#incDirs + 1] = d end
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(zDep, { "z" }), "missing libz")
            depKeys[#depKeys + 1] = zDep.key
            defines[#defines + 1] = "SUPPORT_LIBZ=1"
        end
        if bzDep then
            for _, d in ipairs(bzDep.includes or {}) do incDirs[#incDirs + 1] = d end
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(bzDep, { "bz2" }), "missing libbz2")
            depKeys[#depKeys + 1] = bzDep.key
            defines[#defines + 1] = "SUPPORT_LIBBZ2=1"
        end

        return atomic.build_atomic_exe(ctx, {
            exe_name = "pcre2grep",
            languages = "C",
            sources = { util.join(src, "src", "pcre2grep.c") },
            include_dirs = incDirs,
            defines = defines,
            link_libs = linkLibs,
            dep_keys = depKeys,
        })
    end,
}
