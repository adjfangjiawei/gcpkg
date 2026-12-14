-- Hermetic Fontconfig Data Port (`ports/fontconfig-data`) (Boundary #73 & #76).
-- Installs a static fallback `fonts.conf` template into `<ctx.prefix>/share/fontconfig/`;
-- at activation time, `use.lua` dynamically synthesizes a per-instance `fonts.conf` inside
-- `ctx.instance_dir` aggregating ALL activated `ctx.font_dirs` + isolated font cache!
local util = require("gcpkg.util")
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local dir = util.join(ctx.prefix, "share", "fontconfig")
        ctx.fs.mkdirs(dir)
        local defaultConf = [[<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <!-- Synthesized dynamically per instance by ports/fontconfig-data/use.lua -->
</fontconfig>
]]
        ctx.fs.write(util.join(dir, "fonts.conf"), defaultConf)
        return { fontconfig_dir = "share/fontconfig", portable = true }
    end,
}
