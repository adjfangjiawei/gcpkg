-- Executable service runner for `plugins/registry/http-server` (Boundary #80).
local util = require("gcpkg.util")

return {
    run = function(ctx)
        local opts = ctx.options or {}
        local host = tostring(opts.host or "127.0.0.1")
        local port = tostring(opts.port or "18080")
        local rootDir = tostring(opts.root or opts.ports_dir or ".")
        local sep = util.path_sep()
        local exeName = (sep == ";") and "gcpkg-registry-server.exe" or "gcpkg-registry-server"
        local bin = util.join(ctx.prefix, "bin", exeName)
        local url = "http://" .. host .. ":" .. port
        if type(ctx.ready) == "function" then
            ctx.ready({ host = host, port = tonumber(port), url = url, protocol = "gcpkg-registry-v1" })
        end
        return ctx.exec({ bin, "--host", host, "--port", port, "--root", rootDir }, {
            cwd = ctx.instance_dir or ".",
            env = ctx.env,
        })
    end,
}
