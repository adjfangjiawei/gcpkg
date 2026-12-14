-- Active `use.lua` for `ports/llvm-project/clang/tools/clang-tblgen` (CLI / build tool):
-- Prepends `<prefix>/bin` to PATH and registers `clang-tblgen` (plus any projected bin_map entries) on `ctx.tools`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            local ext = (sep == ";") and ".exe" or ""
            if type(m.bin_map) == "table" and next(m.bin_map) ~= nil then
                for name in pairs(m.bin_map) do
                    ctx.tools[name] = util.join(binDir, name .. (sep == ";" and ".cmd" or ""))
                end
            else
                ctx.tools["clang-tblgen"] = util.join(binDir, "clang-tblgen" .. ext)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
