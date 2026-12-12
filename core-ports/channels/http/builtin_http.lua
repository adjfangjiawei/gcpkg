-- Builtin C++ HTTP downloader provider wrapping `gcpkg.sys.builtin_download`.
-- Registered as an ordinary interchangeable provider (priority 80).
local fs = require("gcpkg.fs")
local exec = require("gcpkg.exec")

local M = { name = "builtin-http", priority = 80 }

local function first_nonempty(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" and v ~= "" then return v end
    end
    return ""
end

function M.available()
    local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
    return caps.http == true and type(gcpkg.sys.builtin_download) == "function"
end

function M.proxy_probe()
    if M.available() then
        return true, "builtin HTTP transport active (skipped external pre-probe)"
    end
    return nil
end

function M.download(url, dest, expected, opts, env)
    local safeUrl = exec.redact(url)
    if opts.log then
        fs.append(opts.log, string.format(
            "[gcpkg:tool] download source=builtin:http path=%s url=%s dest=%s\n",
            gcpkg.exe or "gcpkg", safeUrl, dest))
    end
    local proxyUrl = first_nonempty(env.HTTPS_PROXY, env.https_proxy, env.HTTP_PROXY, env.http_proxy, env.ALL_PROXY, env.all_proxy)
    local noProxy = first_nonempty(env.NO_PROXY, env.no_proxy)
    local ok, detail = gcpkg.sys.builtin_download(url, dest, {
        proxy = proxyUrl,
        noproxy = noProxy,
        connect_timeout = 20,
        retries = 8,
        sha256 = expected,
    })
    if not ok then
        error("builtin download failed (" .. tostring(detail) .. "): " .. safeUrl)
    end
    return dest
end

return M
