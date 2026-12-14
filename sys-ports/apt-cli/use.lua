-- Active `use.lua` for `sys-ports/apt-cli`: binds `apt-get` / `dpkg-query` wrappers & non-interactive Debian frontend.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        env.DEBIAN_FRONTEND = env.DEBIAN_FRONTEND or "noninteractive"
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools["apt-get"] = m.bin_map["apt-get"]
            ctx.tools["dpkg-query"] = m.bin_map["dpkg-query"]
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
