-- Active dual-contract `use.lua` for `ports/fontconfig-data` (§9.2).
local util = require("gcpkg.util")
local function _apply(ctx, env, m)
        if not m or not m.prefix then return end
        local baseDir = (ctx and (ctx.instance_dir or ctx.build_dir)) or nil
        if baseDir and ctx and ctx.fs then
            local fcDir = util.join(baseDir, "fontconfig")
            local cacheDir = util.join(fcDir, "cache")
            local confPath = util.join(fcDir, "fonts.conf")
            ctx.fs.mkdirs(cacheDir)
            local lines = {
                '<?xml version="1.0"?>',
                '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">',
                "<fontconfig>",
            }
            for _, fd in ipairs(util.uniq((ctx and ctx.font_dirs) or {})) do
                lines[#lines + 1] = "  <dir>" .. xml_escape(fd) .. "</dir>"
            end
            lines[#lines + 1] = "  <cachedir>" .. xml_escape(cacheDir) .. "</cachedir>"
            lines[#lines + 1] = "</fontconfig>"
            lines[#lines + 1] = ""
            ctx.fs.write(confPath, table.concat(lines, "\n"))
            env.FONTCONFIG_FILE = confPath
            env.FONTCONFIG_PATH = fcDir
        else
            local dir = util.join(m.prefix, m.fontconfig_dir or util.join("share", "fontconfig"))
            env.FONTCONFIG_PATH = dir
            env.FONTCONFIG_FILE = util.join(dir, "fonts.conf")
        end
end
return {
    consume = _apply,
    activate = _apply,
}
