-- Relocatable TLS CA Bundle Data Port (`ports/ca-certificates`) (Boundary #73).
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
        local dstDir = util.join(ctx.prefix, "share", "ca-certificates")
        local dstPem = util.join(dstDir, "cacert.pem")
        fs.mkdirs(dstDir)

        if ctx.mode == "binary" then
            local acq = ctx.use("plugins/acquire/source-acquire")
            local fetched = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            local srcPem = fs.isfile(fetched) and fetched or util.join(fetched, "cacert.pem")
            fs.copy(srcPem, dstPem)
            return { ca_bundle = "share/ca-certificates/cacert.pem", portable = true }
        end

        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        for _, cand in ipairs(facts.host_ca_bundles or {}) do
            if fs.isfile(cand) then
                fs.copy(fs.realpath(cand) or cand, dstPem)
                return { ca_bundle = "share/ca-certificates/cacert.pem", portable = true }
            end
        end
        error("E_EXTERNAL_TOOL_MISSING: no host CA certificate bundle found; use --mode ports/ca-certificates=binary")
    end,
}
