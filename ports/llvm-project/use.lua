-- Active `use.lua` for `ports/llvm-project`: exports LLVM_HOME, bin PATH, and clang/lld/llvm-* tool handles.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.LLVM_HOME = m.prefix
        if m.binaries and #m.binaries > 0 then
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        end
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "clang", "clang++", "llvm-ar", "llvm-ranlib", "llvm-nm", "llvm-strip", "ld.lld", "lld" }) do
                if not m.bin_map or m.bin_map[t] then
                    ctx.tools[t] = util.join(binDir, t .. ext)
                end
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
