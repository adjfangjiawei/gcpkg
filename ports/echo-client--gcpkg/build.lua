-- Executable TCP Echo Client plugin port (`ports/echo-client--gcpkg/build.lua`).
-- Compiles `src/tcp_echo_client.c` into a host-ABI native `.so` plugin via
-- `gcpkg.plugins.build_and_load` (portable `gcpkg_vtable` C ABI) and verifies
-- a live TCP echo roundtrip against `echo-server--gcpkg` when invoked via `gcpkg run`.
local util = require("gcpkg.util")
local plugins = require("gcpkg.plugins")

local PLUGIN_SPEC = {
    name = "echo_client_tcp",
    entrypoint = "gcpkg_open_echo_client",
    abi_mode = "gcpkg_vtable",
    exports = { "echo_once" },
}

local function plugin_path(prefix)
    local rt = plugins.runtime_abi()
    return util.join(prefix, "lib", "tcp_echo_client" .. (rt.ext or ""))
end

return {
    name = "echo-client--gcpkg",
    version = "1.0.0",

    build = function(ctx)
        local outSo = plugin_path(ctx.prefix)
        plugins.build_and_load({
            name = PLUGIN_SPEC.name,
            entrypoint = PLUGIN_SPEC.entrypoint,
            abi_mode = PLUGIN_SPEC.abi_mode,
            exports = PLUGIN_SPEC.exports,
            lang = "c",
            sources = { util.join(ctx.port_dir, "src", "tcp_echo_client.c") },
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
        local host = tostring(ctx.option("host", ""))
        local port = tonumber(ctx.option("port", 0)) or 0
        local message = tostring(ctx.option("message", "hello-from-gcpkg-tcp-echo"))

        -- Auto-discover live endpoint from running `echo-server--gcpkg` service if not pinned.
        if (host == "" or port == 0) and type(ctx.services) == "table" then
            for _, svc in ipairs(ctx.services) do
                if type(svc) == "table" and svc.host and svc.port then
                    if host == "" then host = tostring(svc.host) end
                    if port == 0 then port = tonumber(svc.port) or 0 end
                    break
                end
            end
        end
        if host == "" then host = "127.0.0.1" end
        assert(port > 0, "[echo-client] no target port provided and no live echo-server service found")

        local mod = ctx.load_plugin({
            name = PLUGIN_SPEC.name,
            path = plugin_path(ctx.prefix),
            entrypoint = PLUGIN_SPEC.entrypoint,
            abi_mode = PLUGIN_SPEC.abi_mode,
            exports = PLUGIN_SPEC.exports,
            register = false,
        })

        ctx.log.step(string.format("[echo-client] connecting to %s:%d (store=%s)", host, port, ctx.store.root))
        local reply = mod.echo_once(host, port, message)
        assert(reply == message,
            string.format("[echo-client] echo mismatch! sent=%q got=%q", message, tostring(reply)))
        ctx.log.step(string.format("[echo-client] TCP echo verified OK: %q -> %q", message, reply))
        return 0
    end,
}
