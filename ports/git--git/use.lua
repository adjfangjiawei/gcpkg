-- Active `use.lua` for `ports/git--git`: exposes git binary and relocatable git-core exec path when built from source.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir

        local fs = (ctx and ctx.fs) or nil
        local function resolve_tool(name)
            if type(m.bin_map) == "table" and m.bin_map[name] then
                return m.bin_map[name]
            end
            local cands = (sep == ";")
                and { name .. ".exe", name .. ".cmd", name }
                or { name }
            if fs and type(fs.isfile) == "function" then
                for _, c in ipairs(cands) do
                    local p = util.join(binDir, c)
                    if fs.isfile(p) then return p end
                end
            end
            local fallbackExt = (sep == ";") and ((m.mode == "source") and ".exe" or ".cmd") or ""
            return util.join(binDir, name .. fallbackExt)
        end

        if ctx and type(ctx.tools) == "table" then
            ctx.tools.git = resolve_tool("git")
            if type(m.bin_map) == "table" and m.bin_map["git-lfs"] then
                ctx.tools["git-lfs"] = m.bin_map["git-lfs"]
            end
        end
        -- Source-built relocatable Git ships its own git-core helpers & templates inside prefix.
        local execDir = util.join(m.prefix, "libexec", "git-core")
        local tmplDir = util.join(m.prefix, "share", "git-core", "templates")
        if m.mode == "source" or (fs and type(fs.isdir) == "function" and fs.isdir(execDir)) then
            env.GIT_EXEC_PATH = execDir
            env.GIT_TEMPLATE_DIR = tmplDir
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
