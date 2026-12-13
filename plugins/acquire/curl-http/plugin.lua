-- External `curl` CLI Downloader Plugin (Red Line 4, Boundaries #3, #57, #69, #80).
-- Strictly uses `<prefix>/bin/curl` from declared `ports/curl` (ZERO host fallback!),
-- writes proxy & secret headers into a private `0600` `.curlrc` (never in argv/logs),
-- sets `CURL_HOME` & CA bundle env, and locks `--proto =http,https --proto-redir =http,https`!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function curl_quote(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
           :gsub("\r", "\\r"):gsub("\n", "\\n")
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local curlDep = scope:dep("ports/curl/cli") or scope:dep("ports/curl")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local unreachable = {}
        for k, v in pairs(facts.unreachable_exit_codes or {}) do
            local n = tonumber(k)
            if n then unreachable[n] = tostring(v) end
        end

        local function curl_bin()
            if curlDep and type(curlDep.bin_map) == "table" and curlDep.bin_map.curl then
                return curlDep.bin_map.curl
            end
            if curlDep and curlDep.prefix then
                for _, name in ipairs({ "curl", "curl.exe", "curl.cmd" }) do
                    local cand = util.join(curlDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: curl executable missing from installed ports/curl")
        end

        local function write_curlrc(p, storeRoot, headers)
            local dir
            if storeRoot and storeRoot ~= "" then
                dir = util.join(storeRoot, "cache", ".curl")
            elseif manifest and manifest.prefix and manifest.prefix ~= "" then
                dir = util.join(manifest.prefix, ".curl")
            else
                return nil, nil
            end
            local hasHeaders = type(headers) == "table" and #headers > 0
            local nonce = tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
            local path = hasHeaders and util.join(dir, ".curlrc.req." .. nonce) or util.join(dir, ".curlrc")
            local proxyVal = (p and not p.disabled and p.url) and p.url or ""
            local noProxyVal = (p and not p.disabled and p.url) and (p.no_proxy or "") or "*"
            local lines = {
                "# Managed by gcpkg curl-http plugin. Credentials stay out of argv/logs.",
                'proxy = "' .. curl_quote(proxyVal) .. '"',
                'noproxy = "' .. curl_quote(noProxyVal) .. '"',
            }
            if hasHeaders then
                for _, h in ipairs(headers) do
                    lines[#lines + 1] = 'header = "' .. curl_quote(h) .. '"'
                end
            end
            lines[#lines + 1] = ""
            local content = table.concat(lines, "\n")

            fs.mkdirs(dir)
            pcall(fs.chmod, dir, 448) -- 0700
            local tmp = path .. ".tmp." .. nonce
            fs.write(tmp, "")
            pcall(fs.chmod, tmp, 384) -- 0600
            fs.write(tmp, content)
            pcall(fs.chmod, tmp, 384)
            if not fs.rename(tmp, path) then
                fs.write(path, content)
                pcall(fs.chmod, path, 384)
                fs.rm(tmp)
            end
            return path, hasHeaders
        end

        local function build_exec_env(curlrc, opts)
            local e = {}
            if curlrc then e.CURL_HOME = util.dirname(curlrc) end
            if type(opts.env) == "table" then
                if opts.env.CURL_CA_BUNDLE then e.CURL_CA_BUNDLE = opts.env.CURL_CA_BUNDLE end
                if opts.env.SSL_CERT_FILE then e.SSL_CERT_FILE = opts.env.SSL_CERT_FILE end
            end
            return e
        end

        local function proxy_probe(host, port, timeout)
            local targetHost = host
            if host:sub(1, 1) ~= "[" and host:find(":", 1, true) then
                targetHost = "[" .. host .. "]"
            end
            local okBin, bin = pcall(curl_bin)
            if not okBin then return nil end
            local nullDev = (util.path_sep() == ";") and "NUL" or "/dev/null"
            local _, code = scope:capture({
                bin, "-q", "--noproxy", "*",
                "--connect-timeout", tostring(timeout or 2),
                "--max-time", tostring((timeout or 2) + 1),
                "-sS", "-o", nullDev,
                "http://" .. targetHost .. ":" .. tostring(port) .. "/",
            }, { clean_env = true, env = {} })
            code = tonumber(code) or -1
            if code == 0 then
                return { ok = true, reason = "proxy accepted HTTP probe" }
            elseif unreachable[code] then
                return { ok = false, reason = unreachable[code] .. " (curl exit " .. code .. ")" }
            end
            return { ok = true, reason = "TCP listener reachable (curl exit " .. code .. ")" }
        end

        local function resolve_proxy(opts)
            if opts.proxy or opts.no_proxy or opts.no_proxy_list then
                return proxy.resolve(opts)
            end
            return proxy.active()
        end

        local function download(url, dest, opts)
            opts = opts or {}
            if opts.offline then
                error("E_OFFLINE_CACHE_MISS: cannot download in --offline mode: " .. proxy.redact(url))
            end
            local bin = curl_bin()
            local p = resolve_proxy(opts)
            local storeRoot = opts.store_root or (scope.store and scope.store.root)
            local reqHeaders = {}
            for _, h in ipairs(opts.headers or {}) do reqHeaders[#reqHeaders + 1] = h end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            local curlrc, ephemeralRc = write_curlrc(p, storeRoot, reqHeaders)
            local execEnv = build_exec_env(curlrc, opts)
            local part = dest .. ".part." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
            local proto = tostring(facts.allowed_protocols or "=http,https")
            local cmd = { bin }
            if curlrc then
                cmd[#cmd + 1] = "-q"
                cmd[#cmd + 1] = "-K"
                cmd[#cmd + 1] = curlrc
            end
            cmd[#cmd + 1] = "--proto"
            cmd[#cmd + 1] = proto
            cmd[#cmd + 1] = "--proto-redir"
            cmd[#cmd + 1] = proto
            local caFile = opts.ca_file
                or (type(opts.env) == "table" and (opts.env.CURL_CA_BUNDLE or opts.env.SSL_CERT_FILE))
                or nil
            if caFile and caFile ~= "" then
                cmd[#cmd + 1] = "--cacert"
                cmd[#cmd + 1] = caFile
            end
            local curlRetries = tonumber(opts.retries or facts.curl_retries or 2) or 2
            local reqArgs = {
                "-fL",
                "--retry", tostring(curlRetries),
                "--connect-timeout", tostring(opts.connect_timeout or facts.connect_timeout or 20),
            }
            if opts.timeout then
                reqArgs[#reqArgs + 1] = "--max-time"
                reqArgs[#reqArgs + 1] = tostring(opts.timeout)
            end
            if opts.max_bytes and tonumber(opts.max_bytes) and tonumber(opts.max_bytes) > 0 then
                reqArgs[#reqArgs + 1] = "--max-filesize"
                reqArgs[#reqArgs + 1] = tostring(math.floor(tonumber(opts.max_bytes)))
            end
            reqArgs[#reqArgs + 1] = "-o"
            reqArgs[#reqArgs + 1] = part
            reqArgs[#reqArgs + 1] = url
            for _, a in ipairs(reqArgs) do
                cmd[#cmd + 1] = a
            end

            local attempts = tonumber(opts.attempts or facts.retry_attempts) or 3
            local lastCode = -1
            local okRun, runErr = pcall(function()
                fs.mkdirs(util.dirname(dest))
                for _ = 1, attempts do
                    fs.rm(part)
                    lastCode = scope:exec(cmd, { log = opts.log, check = false, clean_env = true, env = execEnv })
                    if lastCode == 0 then break end
                    fs.rm(part)
                    -- Fast-fail on HTTP 4xx/5xx (`--fail` = exit 22)
                    if lastCode == 22 then break end
                end
            end)
            if ephemeralRc and curlrc then pcall(fs.rm, curlrc) end
            if not okRun then
                pcall(fs.rm, part)
                error(runErr, 0)
            end
            if lastCode ~= 0 then
                error("curl-http download failed (exit " .. tostring(lastCode) .. "): " .. proxy.redact(url))
            end
            if not fs.rename(part, dest) then
                fs.copy(part, dest)
                fs.rm(part)
            end
            return dest
        end

        local function request(url, opts)
            opts = opts or {}
            if opts.offline then
                error("E_OFFLINE_CACHE_MISS: cannot perform HTTP request in --offline mode: " .. proxy.redact(url))
            end
            local bin = curl_bin()
            local p = resolve_proxy(opts)
            local storeRoot = opts.store_root or (scope.store and scope.store.root)
            local reqHeaders = {}
            for _, h in ipairs(opts.headers or {}) do reqHeaders[#reqHeaders + 1] = h end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            local curlrc, ephemeralRc = write_curlrc(p, storeRoot, reqHeaders)
            local execEnv = build_exec_env(curlrc, opts)
            local proto = tostring(facts.allowed_protocols or "=http,https")
            local cmd = { bin }
            if curlrc then
                cmd[#cmd + 1] = "-q"
                cmd[#cmd + 1] = "-K"
                cmd[#cmd + 1] = curlrc
            end
            cmd[#cmd + 1] = "--proto"
            cmd[#cmd + 1] = proto
            cmd[#cmd + 1] = "--proto-redir"
            cmd[#cmd + 1] = proto
            local caFile = opts.ca_file
                or (type(opts.env) == "table" and (opts.env.CURL_CA_BUNDLE or opts.env.SSL_CERT_FILE))
                or nil
            if caFile and caFile ~= "" then
                cmd[#cmd + 1] = "--cacert"
                cmd[#cmd + 1] = caFile
            end
            local reqArgs = {
                "-sSL", "-i",
                "--connect-timeout", tostring(opts.connect_timeout or facts.connect_timeout or 20),
                "--max-time", tostring(opts.timeout or 60),
            }
            if opts.method and tostring(opts.method) ~= "" then
                reqArgs[#reqArgs + 1] = "-X"
                reqArgs[#reqArgs + 1] = tostring(opts.method)
            end
            if opts.max_bytes and tonumber(opts.max_bytes) and tonumber(opts.max_bytes) > 0 then
                reqArgs[#reqArgs + 1] = "--max-filesize"
                reqArgs[#reqArgs + 1] = tostring(math.floor(tonumber(opts.max_bytes)))
            end
            reqArgs[#reqArgs + 1] = url
            for _, a in ipairs(reqArgs) do
                cmd[#cmd + 1] = a
            end
            local out, code, errOut = scope:capture(cmd, { clean_env = true, env = execEnv })
            if ephemeralRc and curlrc then pcall(fs.rm, curlrc) end
            if code ~= 0 then
                error("curl-http request failed (exit " .. tostring(code) .. "): "
                      .. proxy.redact(url) .. (errOut and errOut ~= "" and (" — " .. errOut) or ""))
            end
            -- Split final HTTP response headers & body (skips 1xx informational responses,
            -- HTTP proxy CONNECT `200 Connection established` tunnels, and 3xx redirects).
            local raw = tostring(out or "")
            local rawHeaders, body = "", raw
            while true do
                local sepStart, sepEnd = body:find("\r?\n\r?\n")
                if not sepStart then break end
                local block = body:sub(1, sepStart - 1)
                if not block:match("^HTTP/%d") then break end
                rawHeaders = block
                body = body:sub(sepEnd + 1)
                local st = tonumber(block:match("^HTTP/[%d%.]+%s+(%d+)")) or 0
                local isProxyTunnel = (st == 200)
                    and (block:match("^HTTP/[%d%.]+%s+200%s+[Cc]onnection%s+[Ee]stablished") ~= nil)
                local isContinue = (st >= 100 and st < 200)
                local isRedirect = (st >= 300 and st < 400)
                if not (isContinue or isRedirect or isProxyTunnel) then break end
            end
            local status = tonumber(rawHeaders:match("^HTTP/[%d%.]+%s+(%d+)")) or 0
            return { status = status, body = body, raw_headers = rawHeaders }
        end

        local api = { name = "curl-http", download = download, request = request, proxy_probe = proxy_probe }
        return {
            api = api,
            hooks = {
                proxy_probe = { fn = proxy_probe, priority = 20 },
            },
            services = {
                http = { ["curl-http"] = { name = "curl-http", impl = api, priority = 20 } },
            },
        }
    end,
}
