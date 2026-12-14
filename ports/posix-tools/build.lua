-- Explicit Minimal POSIX Command Set (`ports/posix-tools`) (Boundary #12).
-- In `mode=external`, projects ONLY the exact POSIX utility allowlist in `facts.yaml` as
-- individual thin wrappers into `<ctx.prefix>/bin/` — NEVER leaks `/usr/bin` (gcc/git/curl/tar/python)!
-- In `mode=source`, aggregates the source-built GNU bash + coreutils binaries into `<ctx.prefix>/bin/`.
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
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, {
                binaries = facts.required_binaries or {},
                optional_binaries_list = facts.optional_binaries or {},
            })
        end
        -- Source aggregator mode: symlink binaries from `ports/bash--gnu` + `ports/coreutils--gnu`
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local binMap = {}
        for _, depId in ipairs({ "ports/bash--gnu", "ports/coreutils--gnu" }) do
            local dm = ctx.dep(depId)
            if dm and dm.prefix then
                local srcBin = util.join(dm.prefix, "bin")
                if fs.isdir(srcBin) then
                    for _, name in ipairs(fs.listdir(srcBin) or {}) do
                        local src = util.join(srcBin, name)
                        local dst = util.join(binDir, name)
                        if fs.isfile(src) and not fs.exists(dst) then
                            fs.symlink(src, dst)
                            binMap[name] = src
                        end
                    end
                end
            end
        end
        -- Ensure POSIX `sh` maps to installed `bash`
        local shDst = util.join(binDir, "sh")
        if not fs.exists(shDst) and binMap.bash then
            fs.symlink(binMap.bash, shDst)
            binMap.sh = binMap.bash
        end
        return {
            binaries = { binDir },
            bin_map = binMap,
        }
    end,
}
