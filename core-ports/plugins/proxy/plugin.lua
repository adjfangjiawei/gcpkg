-- Core proxy plugin activation (`core-ports/plugins/proxy/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    bus.register_module("gcpkg.proxy", dir .. "/proxy.lua", dir)

    local yaml = require("gcpkg.yaml")
    local fmeta = yaml.parse_file(dir .. "/features.yaml") or {}
    local pmeta = type(fmeta.plugin) == "table" and fmeta.plugin or {}

    bus.register_hook("feature_meta_keys", function()
        return pmeta.feature_meta_keys or {}
    end, 50, "proxy-meta-keys")

    bus.register_hook("cli_prepare", function(o, env)
        local proxy = require("gcpkg.proxy")
        proxy.configure({
            proxy = o.proxy,
            no_proxy = o.no_proxy,
            no_proxy_list = o.no_proxy_list or o.noproxy,
            project_dir = env and env.project_dir,
        })
    end, 80, "proxy-cli-prepare")

    bus.register_command("proxy", function(o, cfg, env)
        local proxy = require("gcpkg.proxy")
        local paths = require("gcpkg.paths")
        local log = require("gcpkg.log")
        local projDir = env and env.project_dir
        local value = o.positional[2]
        if o.local_port and not projDir then
            error("--local needs a gcpkg project (run `gcpkg new DIR` first)")
        end
        if projDir and not o.global then
            paths.allow_root(projDir)
        end
        if value == "--check" or value == "check" or o.check then
            local p = proxy.describe({
                project_dir = projDir, proxy = o.proxy,
                no_proxy = o.no_proxy, no_proxy_list = o.no_proxy_list or o.noproxy,
            })
            local ok, reason = proxy.check(p)
            if ok then
                log.step("proxy listener     : " .. reason)
                return 0
            end
            log.error("proxy listener     : " .. reason)
            return 1
        elseif value == "--unset" or o.unset then
            local path = proxy.unset({ project_dir = projDir, global = o.global })
            log.step("cleared proxy from " .. path)
        elseif value and not value:match("^%-") then
            local path = proxy.set({
                project_dir = projDir, global = o.global,
                url = value, no_proxy_list = o.no_proxy_list or o.noproxy,
            })
            log.step("set proxy " .. proxy.redact(value) .. " in " .. path)
        else
            proxy.describe({
                project_dir = projDir, proxy = o.proxy,
                no_proxy = o.no_proxy, no_proxy_list = o.no_proxy_list or o.noproxy,
            })
        end
        return 0
    end, {
        group = "Network",
        usage = "gcpkg proxy [URL|--unset|--check]",
        help = "show / set / clear / verify the proxy configuration",
        port_id = portId,
    })
end

return M
