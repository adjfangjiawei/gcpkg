-- Executable TCP Echo Server plugin port (`ports/echo-server--gcpkg/build.lua`).
-- Compiles `src/tcp_echo_server.c` into a host-ABI native `.so` plugin via
-- `gcpkg.plugins.build_and_load` (portable `gcpkg_vtable` C ABI) and serves
-- live TCP echo traffic when invoked via `gcpkg run`.
local util = require("gcpkg.util")
local plugins = require("gcpkg.plugins")

local PLUGIN_SPEC = {
    name = "echo_server_tcp",
    entrypoint = "gcpkg_open_echo_server",
    abi_mode = "gcpkg_vtable",
    exports = { "listen_bind", "serve_loop", "close_fd" },
}

local function plugin_path(prefix)
    local rt = plugins.runtime_abi()
    return util.join(prefix, "lib", "tcp_echo_server" .. (rt.ext or ""))
end

return {
    name = "echo-server--gcpkg",
    version = "1.0.0",

    build = function(ctx)
        local outSo = plugin_path(ctx.prefix)
        plugins.build_and_load({
            name = PLUGIN_SPEC.name,
            entrypoint = PLUGIN_SPEC.entrypoint,
            abi_mode = PLUGIN_SPEC.abi_mode,
            exports = PLUGIN_SPEC.exports,
            lang = "c",
            sources = { util.join(ctx.port_dir, "src", "tcp_echo_server.c") },
            output = outSo,
            log = ctx.log,
            quiet = false,
            register = false,
        })
        return {
            libdirs = { util.join(ctx.prefix, "lib") },
        }
    end,

    run = function(ctx)
        local host = tostring(ctx.option("host", "127.0.0.1"))
        local port = tonumber(ctx.option("port", 0)) or 0
        local maxClients = tonumber(ctx.option("max_clients", 0)) or 0

        local mod = ctx.load_plugin({
            name = PLUGIN_SPEC.name,
            path = plugin_path(ctx.prefix),
            entrypoint = PLUGIN_SPEC.entrypoint,
            abi_mode = PLUGIN_SPEC.abi_mode,
            exports = PLUGIN_SPEC.exports,
            register = false,
        })

        local fd, boundPort = mod.listen_bind(host, port)
        ctx.log.step(string.format("[echo-server] TCP listening on %s:%d (store=%s)", host, boundPort, ctx.store.root))
        ctx.ready({ host = host, port = boundPort, service = "echo-server--gcpkg" })

        local ok, servedOrErr = pcall(mod.serve_loop, fd, maxClients)
        mod.close_fd(fd)
        if not ok then error(servedOrErr, 0) end
        ctx.log.info(string.format("[echo-server] stopped cleanly after serving %d client(s)", tonumber(servedOrErr) or 0))
        return 0
    end,
}
