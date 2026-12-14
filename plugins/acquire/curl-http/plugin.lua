-- External `curl` CLI Downloader Plugin (Red Line 4, Boundaries #3, #57, #69, #74, #80).
-- Strictly uses `<prefix>/bin/curl` from declared `ports/curl/cli` (ZERO host fallback!).
-- Security invariants:
--   - EVERY request writes a unique ephemeral `0600` `.curlrc` inside `<store>/cache/.curl/`
--     (or `opts.work_dir` — NEVER writes inside immutable `manifest.prefix`!) and unlinks it
--     immediately after the request finishes.
--   - `url`, `proxy`, and revealed `scope:secret()` headers ALL live inside the `0600` `.curlrc`
--     (NEVER in process argv or build logs!).
--   - Enforces `--proto =http,https --proto-redir =http,https` (blocks `file://` redirect SSRF).
--   - Redacts all URLs and curl stderr via `proxy.redact()`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function curl_quote(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
           :gsub("\r", "\\r"):gsub("\n", "\\n")
end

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
        local curlDep = scope:dep("ports/curl/cli")
        local factsPath = (manifest and manifest.prefix)
            and util.join(manifest.prefix, "share", "gcpkg", "facts.yaml") or nil
        local facts = (factsPath and fs.isfile(factsPath))
            and (yaml.parse(fs.read(factsPath) or "") or {}) or {}
        local reqSeq = 0

        local unreachable = {}
        for k, v in pairs(facts.unreachable_exit_codes or {}) do
            local n = tonumber(k)
            if n then unreachable[n] = tostring(v) end
        end

        local function next_nonce()
            reqSeq = reqSeq + 1
            return tostring(os.time()) .. "." .. tostring(reqSeq) .. "." .. tostring(math.random(100000, 999999))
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
            error("E_HOST_TOOL_FORBIDDEN: curl executable missing from installed ports/curl/cli")
        end

        -- Always write an ephemeral per-request `0600` `.curlrc` containing proxy, URL, and revealed headers.
        -- NEVER writes into immutable `manifest.prefix` and NEVER leaves credentials persisted on disk!
        local function write_ephemeral_curlrc(p, url, workOrStoreRoot, headers)
            local dir
            if workOrStoreRoot and workOrStoreRoot ~= "" then
                dir = util.join(workOrStoreRoot, ".curl")
            else
                error("curl-http: missing writable cache/work directory for ephemeral .curlrc")
            end
            local nonce = next_nonce()
            local path = util.join(dir, ".curlrc.req." .. nonce)
            local proxyVal = (p and not p.disabled and p.url) and p.url or ""
            local noProxyVal = (p and not p.disabled and p.url) and (p.no_proxy or "") or "*"
            local lines = {
                "# Ephemeral 0600 curlrc managed by gcpkg curl-http (auto-deleted after request).",
                'proxy = "' .. curl_quote(proxyVal) .. '"',
                'noproxy = "' .. curl_quote(noProxyVal) .. '"',
            }
            if url and url ~= "" then
                lines[#lines + 1] = 'url = "' .. curl_quote(url) .. '"'
            end
            for _, h in ipairs(headers or {}) do
                local revealed = reveal_header(h)
                if revealed ~= "" then
                    lines[#lines + 1] = 'header = "' .. curl_quote(revealed) .. '"'
                end
            end
            lines[#lines + 1] = ""
            local content = table.concat(lines, "\n")

            fs.mkdirs(dir)
            pcall(fs.chmod, dir, 448) -- 0700
            fs.write(path, "")
            pcall(fs.chmod, path, 384) -- 0600
            fs.write(path, content)
            pcall(fs.chmod, path, 384)
            return path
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

        local function rc_root_for(opts, fallbackDir)
            if opts.work_dir and opts.work_dir ~= "" then return opts.work_dir end
            local storeRoot = opts.store_root or (scope.store and scope.store.root)
            if storeRoot and storeRoot ~= "" then return util.join(storeRoot, "cache") end
            if fallbackDir and fallbackDir ~= "" then return fallbackDir end
            return nil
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
                return { ok = true, reason = "proxy accepted probe" }
            elseif unreachable[code] then
                return { ok = false, reason = unreachable[code] .. " (curl exit " .. code .. ")" }
            end
            -- Exit codes like 1/52/56 on SOCKS listeners still prove TCP accept succeeded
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
            local reqHeaders = {}
            for _, h in ipairs(opts.headers or {}) do reqHeaders[#reqHeaders + 1] = h end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            local destDir = util.dirname(dest)
            fs.mkdirs(destDir)
            local curlrc = write_ephemeral_curlrc(p, url, rc_root_for(opts, destDir), reqHeaders)
            local execEnv = build_exec_env(curlrc, opts)
            local part = dest .. ".part." .. next_nonce()
            local proto = tostring(facts.allowed_protocols or "=http,https")
            local cmd = {
                bin, "-q", "-K", curlrc,
                "--proto", proto,
                "--proto-redir", proto,
            }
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
            for _, a in ipairs(reqArgs) do cmd[#cmd + 1] = a end

            local attempts = tonumber(opts.attempts or facts.retry_attempts) or 3
            local lastCode = -1
            local okRun, runErr = pcall(function()
                for attempt = 1, attempts do
                    fs.rm(part)
                    lastCode = scope:exec(cmd, { log = opts.log, check = false, clean_env = true, env = execEnv })
                    if lastCode == 0 then break end
                    fs.rm(part)
                    -- Retry transient network errors; only stop early on deterministic protocol/arg errors (1, 2, 3, 60)
                    if lastCode == 1 or lastCode == 2 or lastCode == 3 or lastCode == 60 then break end
                    if lastCode == 22 and attempt >= 2 then break end
                end
            end)
            pcall(fs.rm, curlrc)
            if not okRun then
                pcall(fs.rm, part)
                error(proxy.redact(tostring(runErr)), 0)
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
            local reqHeaders = {}
            for _, h in ipairs(opts.headers or {}) do reqHeaders[#reqHeaders + 1] = h end
            if opts.if_none_match and tostring(opts.if_none_match) ~= "" then
                reqHeaders[#reqHeaders + 1] = "If-None-Match: " .. tostring(opts.if_none_match)
            end
            local curlrc = write_ephemeral_curlrc(p, url, rc_root_for(opts, nil), reqHeaders)
            local execEnv = build_exec_env(curlrc, opts)
            local proto = tostring(facts.allowed_protocols or "=http,https")
            local cmd = {
                bin, "-q", "-K", curlrc,
                "--proto", proto,
                "--proto-redir", proto,
            }
            local caFile = opts.ca_file
                or (type(opts.env) == "table" and (opts.env.CURL_CA_BUNDLE or opts.env.SSL_CERT_FILE))
                or nil
            if caFile and caFile ~= "" then
                cmd[#cmd + 1] = "--cacert"
                cmd[#cmd + 1] = caFile
            end
            local method = opts.method and tostring(opts.method):upper() or nil
            local reqArgs = {
                "-sSL", "-i",
                "--connect-timeout", tostring(opts.connect_timeout or facts.connect_timeout or 20),
                "--max-time", tostring(opts.timeout or 60),
            }
            if method == "HEAD" then
                reqArgs[#reqArgs + 1] = "-I"
            elseif method and method ~= "" then
                reqArgs[#reqArgs + 1] = "-X"
                reqArgs[#reqArgs + 1] = method
            end
            if opts.max_bytes and tonumber(opts.max_bytes) and tonumber(opts.max_bytes) > 0 then
                reqArgs[#reqArgs + 1] = "--max-filesize"
                reqArgs[#reqArgs + 1] = tostring(math.floor(tonumber(opts.max_bytes)))
            end
            for _, a in ipairs(reqArgs) do cmd[#cmd + 1] = a end

            local out, code, errOut = scope:capture(cmd, { clean_env = true, env = execEnv })
            pcall(fs.rm, curlrc)
            if code ~= 0 then
                local safeErr = (errOut and errOut ~= "") and (" — " .. proxy.redact(errOut)) or ""
                error("curl-http request failed (exit " .. tostring(code) .. "): " .. proxy.redact(url) .. safeErr)
            end
            -- Split final HTTP response headers & body (skips 1xx, proxy CONNECT 200 tunnels, and 3xx redirects).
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
