-- Active dual-contract `use.lua` for `ports/llvm-project/clang-tools-extra/clang-apply-replacements` (CLI / executable tool).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function expose_tools(ctx, env, m)
    local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
    prepend(env, "PATH", binDir)
    if ctx and type(ctx.tools) == "table" then
        local ext = (util.path_sep() == ";") and ".exe" or ""
        ctx.tools["clang-apply-replacements"] = util.join(binDir, "clang-apply-replacements" .. ext)
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        expose_tools(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        expose_tools(ctx, env, m)
    end,
}
