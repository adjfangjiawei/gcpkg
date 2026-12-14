-- Thin Assembly Port for `ports/expat--libexpat/libexpat`
-- Merges pre-built xmltok + xmlrole + xmlparse atoms with ZERO C recompilation!
local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
        end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local cfgDep = assert(ctx.dep("ports/expat--libexpat/config"), "missing ports/expat--libexpat/config")
        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/expat--libexpat/xmltok",   lib = "expat_xmltok" },
            { id = "ports/expat--libexpat/xmlrole",  lib = "expat_xmlrole" },
            { id = "ports/expat--libexpat/xmlparse", lib = "expat_xmlparse" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 2 }
        atomic.assemble_library(ctx, {
            lib_name = "expat",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "1",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "expat",
            cmake_package = "expat",
            cmake_target = "expat::expat",
            pc_name = "expat",
            pc_file = "expat",
            pc_description = "expat XML parser library (thin-assembled)",
            pc_requires = { "expat-config" },
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = cfgInc,
            find_deps = {
                { package = "expatConfig", key = cfgDep.key, target = "expat::config" },
            },
            link_libraries = { "expat::config" },
        })
    end,
}
