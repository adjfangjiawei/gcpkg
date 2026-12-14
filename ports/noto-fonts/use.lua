-- Active dual-contract `use.lua` for `ports/noto-fonts` (§9.2).
local util = require("gcpkg.util")
local function _apply(ctx, env, m)
        if not m or not m.prefix then return end
        local fontDir = util.join(m.prefix, m.font_dir or util.join("share", "fonts", "noto"))
        if type(ctx) == "table" then
            ctx.font_dirs = ctx.font_dirs or {}
            ctx.font_dirs[#ctx.font_dirs + 1] = fontDir
        end
        local sep = util.path_sep()
        env.GCPKG_FONT_DIRS = (env.GCPKG_FONT_DIRS and env.GCPKG_FONT_DIRS ~= "")
            and (env.GCPKG_FONT_DIRS .. sep .. fontDir) or fontDir
end
return {
    consume = _apply,
    activate = _apply,
}
