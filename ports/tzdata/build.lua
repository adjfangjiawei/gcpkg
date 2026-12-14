-- Relocatable IANA Timezone Database Data Port (`ports/tzdata`) (Boundary #73).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        local dstDir = util.join(ctx.prefix, "share", "zoneinfo")
        fs.mkdirs(dstDir)

        if ctx.mode == "source" then
            local acq = ctx.use("plugins/acquire/source-acquire")
            local src = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            fs.copy_tree(src, dstDir)
            return { tzdir = "share/zoneinfo", portable = true }
        end

        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        for _, cand in ipairs(facts.host_zoneinfo_dirs or {}) do
            if fs.isdir(cand) then
                fs.copy_tree(cand, dstDir)
                return { tzdir = "share/zoneinfo", portable = true }
            end
        end
        error("E_EXTERNAL_TOOL_MISSING: no host zoneinfo directory found; use --mode ports/tzdata=source")
    end,
}
