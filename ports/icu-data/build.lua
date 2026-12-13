-- Relocatable ICU Unicode Data Port (`ports/icu-data`) (Boundary #73).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    build = function(ctx)
        local fs = ctx.fs
        local dstDir = util.join(ctx.prefix, "share", "icu")
        fs.mkdirs(dstDir)
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        local copied = 0
        for _, cand in ipairs(facts.host_icu_dirs or {}) do
            if fs.isdir(cand) then
                for _, rel in ipairs(fs.walk_files(cand) or {}) do
                    if rel:match("%.dat$") then
                        local src = util.join(cand, rel)
                        local dst = util.join(dstDir, util.basename(rel))
                        if not fs.exists(dst) then
                            fs.copy(src, dst)
                            copied = copied + 1
                        end
                    end
                end
                if copied > 0 then break end
            end
        end
        return { icu_data_dir = "share/icu", data_files = copied, portable = true }
    end,
}
