-- Active dual-contract `use.lua` for `ports/llvm-project/clang/tools/clang-tblgen` (CLI / executable tool).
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
        if type(m.bin_map) == "table" and next(m.bin_map) ~= nil then
            for name in pairs(m.bin_map) do
                ctx.tools[name] = util.join(binDir, name .. (util.path_sep() == ";" and ".cmd" or ""))
            end
        else
            ctx.tools["clang-tblgen"] = util.join(binDir, "clang-tblgen" .. ext)
        end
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
