-- Active `use.lua` for `ports/llvm-project/clang-tools-extra/clang-apply-replacements` (executable tool).
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if type(ctx) == "table" and type(ctx.tools) == "table" then
            local ext = (sep == ";") and ".exe" or ""
            ctx.tools["clang-apply-replacements"] = util.join(binDir, "clang-apply-replacements" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
