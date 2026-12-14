-- Active `use.lua` for `ports/golang`: exposes go/gofmt, GOROOT (in binary mode), and isolated GOPATH/GOCACHE.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if m.mode == "binary" then env.GOROOT = m.prefix end
        if ctx and ctx.build_dir then
            env.GOCACHE = util.join(ctx.build_dir, ".go-cache")
            env.GOPATH = util.join(ctx.build_dir, ".gopath")
        end
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.go = util.join(binDir, "go" .. ext)
            ctx.tools.gofmt = util.join(binDir, "gofmt" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
