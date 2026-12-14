-- Atomic `ports/expat--libexpat/xmlwf`: out-of-tree CLI build linking `ports/expat--libexpat/libexpat`.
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
        local cfgDep = assert(ctx.dep("ports/expat--libexpat/config"), "missing ports/expat--libexpat/config")
        local libDep = assert(ctx.dep("ports/expat--libexpat/libexpat"), "missing ports/expat--libexpat/libexpat")
        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
        local libPath = assert(atomic.find_dep_lib(libDep, { "expat" }), "missing libexpat")

        local fmap = (prof.os == "windows") and "xmlwf/win32filemap.c" or "xmlwf/unixfilemap.c"
        local sources = {
            util.join(src, "xmlwf", "xmlwf.c"),
            util.join(src, "xmlwf", "xmlfile.c"),
            util.join(src, "xmlwf", "codepage.c"),
            util.join(src, "xmlwf", "xmlmime.c"),
            util.join(src, fmap),
        }
        local defines = { "HAVE_EXPAT_CONFIG_H" }
        if libDep.linkage ~= "shared" then defines[#defines + 1] = "XML_STATIC" end

        return atomic.build_atomic_exe(ctx, {
            exe_name = "xmlwf",
            languages = "C",
            sources = sources,
            include_dirs = { cfgInc, util.join(src, "lib"), util.join(src, "xmlwf") },
            defines = defines,
            link_libs = { libPath },
            dep_keys = { libDep.key },
        })
    end,
}
