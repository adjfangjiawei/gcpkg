-- Relocatable Font Data Port (`ports/noto-fonts`) (Boundary #73).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    resolve_inputs = function(ctx)
        return { kind = "host_data", mode = ctx.mode or "external" }
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "external" then
            error("E_MODE_UNSUPPORTED: ports/noto-fonts only supports mode=external (got " .. tostring(ctx.mode) .. ")")
        end
        if ctx.has and ctx.has("plugins/recipe") then
            ctx.use("plugins/recipe").atomic.check_version_range("ports/noto-fonts", ctx.version, "2020.0.0", "2099.99.99")
        end
        local fs = ctx.fs
        local dstDir = util.join(ctx.prefix, "share", "fonts", "noto")
        fs.mkdirs(dstDir)
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        local copied = 0
        for _, cand in ipairs(facts.host_font_dirs or {}) do
            if fs.isdir(cand) then
                for _, rel in ipairs(fs.walk_files(cand) or {}) do
                    if rel:match("%.ttf$") or rel:match("%.otf$") or rel:match("%.ttc$") then
                        local src = util.join(cand, rel)
                        local dst = util.join(dstDir, util.basename(rel))
                        if not fs.exists(dst) then
                            fs.copy(src, dst)
                            copied = copied + 1
                            if copied >= 64 then break end
                        end
                    end
                end
                if copied > 0 then break end
            end
        end
        return { font_dir = "share/fonts/noto", font_count = copied, portable = true }
    end,
}
