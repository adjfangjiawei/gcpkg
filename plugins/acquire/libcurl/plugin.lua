-- Native libcurl HTTP/HTTPS Downloader Plugin (Boundaries #57, #69, #70, #75, #80).
-- Replaces C++ microkernel `BuiltinIO.cpp` libcurl coupling with an independent,
-- uninstallable, swappable native `.so` plugin (works seamlessly in `in_process` & `subprocess`).
local util = require("gcpkg.util")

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
            for _, h in ipairs(opts.headers or {}) do reqHeaders[#reqHeaders + 1] = h end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            return {
                proxy = (p and not p.disabled) and p.url or nil,
                no_proxy = (p and not p.disabled) and p.no_proxy or "*",
                ca_file = caFile,
                method = opts.method,
                headers = #reqHeaders > 0 and reqHeaders or nil,
                max_bytes = opts.max_bytes,
                timeout = opts.timeout or 300,
                connect_timeout = opts.connect_timeout or 20,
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

        local api = { name = "libcurl", download = download, request = request }
        return {
            api = api,
            services = {
                http = { libcurl = { name = "libcurl", impl = api, priority = 10 } },
            },
        }
    end,
}
