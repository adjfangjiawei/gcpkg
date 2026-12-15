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

        if type(ctx.spawn_channel) ~= "function" then
            if type(ctx.ready) == "function" then
                ctx.ready({ host = host, port = tonumber(port), url = url, protocol = "gcpkg-registry-v1" })
            end
            return ctx.exec({ bin, "--host", host, "--port", port, "--root", rootDir }, {
                cwd = ctx.instance_dir or ".",
                env = ctx.env,
            })
        end

        local h = ctx.spawn_channel({ bin, "--host", host, "--port", port, "--root", rootDir }, {
            cwd = ctx.instance_dir or ".",
            env = ctx.env,
            pipe_stdout = true,
            pipe_stderr = true,
        })
        local readyEmitted = false
        local outBuf = ""
        local errTail = ""

        local function drain()
            while true do
                local chunk, eof = ctx.channel_read(h, 1, 16384)
                if chunk and #chunk > 0 then
                    outBuf = outBuf .. chunk
                    if not readyEmitted and outBuf:find("listening on http://", 1, true) then
                        readyEmitted = true
                        if type(ctx.ready) == "function" then
                            ctx.ready({ host = host, port = tonumber(port), url = url, protocol = "gcpkg-registry-v1" })
                        end
                    end
                    while true do
                        local nl = outBuf:find("\n", 1, true)
                        if not nl then break end
                        print(outBuf:sub(1, nl - 1):gsub("\r$", ""))
                        outBuf = outBuf:sub(nl + 1)
                    end
                elseif eof then
                    if #outBuf > 0 then print(outBuf:gsub("\r$", "")); outBuf = "" end
                    break
                else
                    break
                end
            end
            while true do
                local chunk = ctx.channel_read(h, 2, 16384)
                if chunk and #chunk > 0 then
                    errTail = (errTail .. chunk):sub(-2048)
                else
                    break
                end
            end
        end

        while not (ctx.should_stop and ctx.should_stop()) do
            drain()
            local running, code = ctx.poll_pid(h)
            if not running then
                drain()
                if not readyEmitted then
                    error("gcpkg-registry-server exited before listening (exit " .. tostring(code) .. "): " .. errTail)
                end
                return tonumber(code) or 0
            end
            ctx.poll_channels({ h }, 40, false)
        end

        ctx.stop_pid(h, 1000)
        drain()
        return 0
    end,
}
