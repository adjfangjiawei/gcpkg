-- Relocatable Font Data Port (`ports/noto-fonts`) (Boundary #73).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    build = function(ctx)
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
