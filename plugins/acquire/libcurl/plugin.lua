-- Native libcurl HTTP/HTTPS Downloader Plugin (Boundaries #57, #69, #70, #75, #80).
-- Replaces C++ microkernel `BuiltinIO.cpp` libcurl coupling with an independent,
-- uninstallable, swappable native `.so` plugin (works seamlessly in `in_process` & `subprocess`).
local util = require("gcpkg.util")

local function reveal_header(h)
    if type(h) == "table" then
        if type(h.reveal) == "function" then
            return tostring(h:reveal() or "")
        end
        if h.name and h.value ~= nil then
            local val = (type(h.value) == "table" and type(h.value.reveal) == "function")
                and h.value:reveal() or h.value
            return tostring(h.name) .. ": " .. tostring(val or "")
        end
    end
    return tostring(h or "")
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local native = nil

        local function get_native()
            if not native then
                native = scope:plugin(manifest.key)
            end
            return native
        end

        local function build_opts(opts)
            opts = opts or {}
            local p = (opts.proxy or opts.no_proxy or opts.no_proxy_list)
                and proxy.resolve(opts) or proxy.active()
            local caFile = opts.ca_file
                or (type(opts.env) == "table" and (opts.env.CURL_CA_BUNDLE or opts.env.SSL_CERT_FILE))
                or nil
            local reqHeaders = {}
            for _, h in ipairs(opts.headers or {}) do
                local revealed = reveal_header(h)
                if revealed ~= "" then
                    reqHeaders[#reqHeaders + 1] = revealed
                end
            end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            local hasProxy = (p and not p.disabled and p.url and p.url ~= "")
            return {
                -- Explicitly pass empty proxy + "*" no_proxy when direct so libcurl NEVER reads host env!
                proxy = hasProxy and p.url or "",
                no_proxy = hasProxy and (p.no_proxy or "") or "*",
                ca_file = caFile,
                method = opts.method,
                headers = #reqHeaders > 0 and reqHeaders or nil,
                max_bytes = opts.max_bytes,
                timeout = opts.timeout or 300,
                connect_timeout = opts.connect_timeout or 20,
                attempts = opts.attempts,
            }
        end

        local function download(url, dest, opts)
            opts = opts or {}
            if opts.offline then
                error("E_OFFLINE_CACHE_MISS: cannot download in --offline mode: " .. proxy.redact(url))
            end
            fs.mkdirs(util.dirname(dest))
            return get_native().download(url, dest, build_opts(opts))
        end

        local function request(url, opts)
            opts = opts or {}
            if opts.offline then
                error("E_OFFLINE_CACHE_MISS: cannot perform HTTP request in --offline mode: " .. proxy.redact(url))
            end
            return get_native().request(url, build_opts(opts))
        end

        local function proxy_probe(host, port, timeout)
            local okN, n = pcall(get_native)
            if not okN or not n or type(n.proxy_probe) ~= "function" then return nil end
            return n.proxy_probe(tostring(host), math.floor(tonumber(port) or 0), math.floor(tonumber(timeout) or 2))
        end

        local api = { name = "libcurl", download = download, request = request, proxy_probe = proxy_probe }
        return {
            api = api,
            hooks = {
                proxy_probe = { fn = proxy_probe, priority = 15 },
            },
            services = {
                http = { libcurl = { name = "libcurl", impl = api, priority = 10 } },
            },
        }
    end,
}
