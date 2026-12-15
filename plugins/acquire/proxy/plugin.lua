-- Proxy Policy, Redaction, Bypass & `gcpkg proxy` CLI Plugin (Boundaries #3, #4, #69, #76).
-- Pure offline Tier-1 plugin (depends only on `@os`): can be installed into an empty Store
-- inside a firewalled network before any download plugin runs!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local log = require("gcpkg.log")

local function safe_getenv(k)
    local ok, v = pcall(os.getenv, k)
    if ok and type(v) == "string" and v ~= "" then return v end
    return nil
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local BLOCK_START = facts.block_start or "# --- gcpkg managed proxy (use `gcpkg proxy`) ---"
        local BLOCK_END = facts.block_end or "# --- end gcpkg managed proxy ---"
        local EXPLICIT_SOURCES = {}
        for _, s in ipairs(facts.explicit_sources or {}) do EXPLICIT_SOURCES[tostring(s)] = true end
        local DEFAULT_PORT = {}
        for k, v in pairs(facts.default_ports or {}) do DEFAULT_PORT[tostring(k)] = tonumber(v) end

        local state = { current = nil, reach_cache = {}, check_cache = {} }

        local function redact(s)
            if type(s) ~= "string" then return s end
            -- Only redact userinfo inside the authority segment (strictly before first '/', '?', or '#'),
            -- so URLs like `https://host/pkg@1.0` are NEVER corrupted!
            return (s:gsub("([%w][%w+%.%-]*://)[^/%s%?#]+@", "%1***@"))
        end

        local function split_url(url)
            local scheme, rest = tostring(url or ""):match("^([%w+%.%-]+)://(.*)$")
            if not scheme or not rest or rest == "" then return nil end
            local slash = rest:find("/", 1, true)
            local authorityRaw = slash and rest:sub(1, slash - 1) or rest
            local pathTail = slash and rest:sub(slash) or ""
            if authorityRaw == "" then return nil end
            local lastAt = authorityRaw:match("^.*()@")
            local auth, authority = "", authorityRaw
            if lastAt then
                auth = authorityRaw:sub(1, lastAt)
                authority = authorityRaw:sub(lastAt + 1)
            end
            local host, portPart
            if authority:sub(1, 1) == "[" then
                host, portPart = authority:match("^(%[[^%]]+%])(.*)$")
            else
                host, portPart = authority:match("^([^:/]+)(.*)$")
            end
            if not host or host == "" then return nil end
            portPart = portPart or ""
            local port = DEFAULT_PORT[scheme:lower()]
            if portPart ~= "" then
                local p = portPart:match("^:(%d+)$")
                if not p then return nil end
                port = tonumber(p)
                if not port or port < 1 or port > 65535 then return nil end
            end
            return scheme, auth, host, port, portPart .. pathTail
        end

        local function valid(url)
            if type(url) ~= "string" or url == "" then return false end
            local scheme, _, host = split_url(url)
            return scheme ~= nil and host ~= nil
        end

        local function store_config_path()
            if scope.store and scope.store.root then
                return util.join(scope.store.root, ".gcpkg", "config.yaml")
            end
            return nil
        end

        local function store_yaml_path()
            if scope.store and scope.store.root then
                return util.join(scope.store.root, "gcpkg.yaml")
            end
            return nil
        end

        local function config_val(path, key, fsApi)
            local f = fsApi or fs
            if not path then return nil end
            local okIs, isF = pcall(f.isfile, path)
            if not okIs or not isF then return nil end
            local okRd, rawText = pcall(f.read, path)
            if not okRd or type(rawText) ~= "string" then return nil end
            local ok, doc = pcall(yaml.parse, rawText)
            if not ok or type(doc) ~= "table" then return nil end
            if key == "proxy" then
                local v = doc.proxy
                if type(v) == "table" then v = v.url end
                if type(v) == "string" and v ~= "" then return v end
                return nil
            elseif key == "no_proxy" then
                if type(doc.no_proxy) == "string" and doc.no_proxy ~= "" then return doc.no_proxy end
                if type(doc.proxy) == "table" and type(doc.proxy.no_proxy) == "string" and doc.proxy.no_proxy ~= "" then
                    return doc.proxy.no_proxy
                end
                return nil
            end
            local v = doc[key]
            if type(v) == "table" then v = v.url end
            if type(v) == "string" and v ~= "" then return v end
            return nil
        end

        local function first_nonempty(list)
            for _, v in ipairs(list or {}) do
                if type(v) == "string" and v ~= "" then return v end
            end
            return nil
        end

        local function sources(o)
            o = o or {}
            local f = o.fs or fs
            local proj = o.project_dir and util.join(o.project_dir, "gcpkg.yaml") or nil
            local sc = store_config_path()
            local sy = store_yaml_path()
            local out = {
                { name = "--no-proxy", value = o.no_proxy and "__disabled__" or nil },
                { name = "--proxy", value = o.proxy },
                { name = "GCPKG_PROXY", value = safe_getenv("GCPKG_PROXY") },
                { name = "project gcpkg.yaml", value = proj and config_val(proj, "proxy", f) or nil },
                { name = "store gcpkg.yaml", value = sy and config_val(sy, "proxy", f) or nil },
                { name = "store config.yaml", value = sc and config_val(sc, "proxy", f) or nil },
            }
            for _, ev in ipairs(facts.env_proxy_vars or {}) do
                out[#out + 1] = { name = "env:" .. ev, value = safe_getenv(ev) }
            end
            return out
        end

        local function no_proxy_list(o, projectDir, inheritEnv)
            local f = (o and o.fs) or fs
            local proj = projectDir and util.join(projectDir, "gcpkg.yaml") or nil
            local sc = store_config_path()
            local sy = store_yaml_path()
            local cands = {
                o.no_proxy_list or "",
                safe_getenv("GCPKG_NO_PROXY") or "",
                proj and config_val(proj, "no_proxy", f) or "",
                sy and config_val(sy, "no_proxy", f) or "",
                sc and config_val(sc, "no_proxy", f) or "",
            }
            if inheritEnv then
                for _, ev in ipairs(facts.env_no_proxy_vars or {}) do
                    cands[#cands + 1] = safe_getenv(ev) or ""
                end
            end
            return first_nonempty(cands) or ""
        end

        local function resolve(o)
            o = o or {}
            for _, s in ipairs(sources(o)) do
                if s.value == "__disabled__" then
                    return {
                        disabled = true,
                        source = "--no-proxy",
                        no_proxy = no_proxy_list(o, o.project_dir, false),
                    }
                end
                if s.value and s.value ~= "" then
                    if not valid(s.value) then
                        error("invalid proxy URL from " .. s.name
                              .. " (expected scheme://host:port, got '" .. redact(s.value) .. "')")
                    end
                    return {
                        url = s.value,
                        origin = s.value,
                        source = s.name,
                        no_proxy = no_proxy_list(o, o.project_dir, not EXPLICIT_SOURCES[s.name]),
                    }
                end
            end
            return { no_proxy = no_proxy_list(o, o.project_dir, true) }
        end

        local function configure(o)
            state.current = resolve(o or {})
            return state.current
        end

        local function active()
            return state.current or resolve({})
        end

        local function bypass(url, list)
            if not list or list == "" then return false end
            local _, _, host, urlPort = split_url(url)
            if not host then return false end
            host = host:gsub("^%[", ""):gsub("%]$", ""):lower()
            for _, raw in ipairs(util.split(list, ",")) do
                local item = util.trim(raw):lower()
                if item == "*" then
                    return true
                elseif item ~= "" then
                    local itemHost, itemPort = item, nil
                    if item:sub(1, 1) == "[" then
                        local h, p = item:match("^%[([^%]]+)%]:?(%d*)$")
                        if h then itemHost = h; itemPort = (p ~= "" and tonumber(p) or nil) end
                    else
                        local h, p = item:match("^([^:]+):(%d+)$")
                        if h and p then itemHost = h; itemPort = tonumber(p) end
                    end
                    local portMatch = (itemPort == nil) or (urlPort == itemPort)
                    if portMatch then
                        if host == itemHost or util.endswith(host, "." .. itemHost) then return true end
                        if itemHost:sub(1, 1) == "." and util.endswith(host, itemHost) then return true end
                    end
                end
            end
            return false
        end

        local function summary(p)
            p = p or active()
            if p.disabled then return "disabled (--no-proxy / direct)" end
            if not p.url then return "none (direct)" end
            return redact(p.url) .. " [" .. tostring(p.source) .. "]"
                   .. (p.no_proxy and p.no_proxy ~= "" and (" no_proxy=" .. p.no_proxy) or "")
        end

        local function env(o, callerScope)
            local p = o and resolve(o) or active()
            local out = {}
            if p.disabled or not p.url then
                out.HTTP_PROXY = ""
                out.HTTPS_PROXY = ""
                out.ALL_PROXY = ""
                out.http_proxy = ""
                out.https_proxy = ""
                out.all_proxy = ""
                out.NO_PROXY = p.no_proxy or "*"
                out.no_proxy = p.no_proxy or "*"
            else
                out.HTTP_PROXY = p.url
                out.HTTPS_PROXY = p.url
                out.ALL_PROXY = p.url
                out.http_proxy = p.url
                out.https_proxy = p.url
                out.all_proxy = p.url
                out.NO_PROXY = p.no_proxy or ""
                out.no_proxy = p.no_proxy or ""
            end
            local targetScope = callerScope or scope
            if targetScope and type(targetScope.collect) == "function" then
                for _, extra in ipairs(targetScope:collect("proxy_env", p) or {}) do
                    if type(extra) == "table" then
                        for k, v in pairs(extra) do out[k] = v end
                    end
                end
            end
            return out
        end

        local function check(p, callerScope)
            p = p or active()
            if safe_getenv("GCPKG_PROXY_CHECK") == "0" then
                return true, "proxy check disabled (GCPKG_PROXY_CHECK=0)"
            end
            if p.disabled or not p.url then
                return true, "direct (no proxy configured)"
            end
            if p.no_proxy and bypass("https://gcpkg.invalid", p.no_proxy) then
                return true, "all destinations bypass the proxy (no_proxy=*)"
            end
            local scheme, _, host, port = split_url(p.url)
            if not scheme or not host or not port then
                return false, "invalid proxy URL"
            end
            local targetScope = callerScope or scope
            if targetScope and type(targetScope.collect) == "function" then
                for _, res in ipairs(targetScope:collect("proxy_probe", host, port, 2) or {}) do
                    if type(res) == "table" and res.ok ~= nil then
                        return res.ok == true, tostring(res.reason or "")
                    end
                end
            end
            return true, "proxy URL valid (no active probe hook in scope)"
        end

        local function set_block(path, url, noProxy, fsApi)
            local f = fsApi or fs
            local function q(s)
                return '"' .. tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
                       :gsub("\r", "\\r"):gsub("\n", "\\n") .. '"'
            end
            local blk = {
                BLOCK_START,
                "proxy: " .. q(url or ""),
                "no_proxy: " .. q(noProxy or ""),
                BLOCK_END,
            }
            local text = f.isfile(path) and f.read(path) or nil
            if text then text = text:gsub("\r\n", "\n"):gsub("\r", "\n") end
            local lines = text and util.split(text, "\n") or { "schema: 2", "# gcpkg configuration" }
            local s, e
            for i, line in ipairs(lines) do
                if util.trim(line) == BLOCK_START then s = i
                elseif util.trim(line) == BLOCK_END then e = i end
            end
            local out = {}
            if s and e and e > s then
                for i = 1, s - 1 do out[#out + 1] = lines[i] end
                for _, l in ipairs(blk) do out[#out + 1] = l end
                for i = e + 1, #lines do out[#out + 1] = lines[i] end
            else
                for _, line in ipairs(lines) do
                    if not line:match("^proxy%s*:") and not line:match("^no_proxy%s*:") then
                        out[#out + 1] = line
                    end
                end
                for _, l in ipairs(blk) do out[#out + 1] = l end
            end
            while #out > 0 and out[#out] == "" do table.remove(out) end
            f.mkdirs(util.dirname(path))
            f.write(path, table.concat(out, "\n") .. "\n")
            return path
        end

        local function describe(o)
            local p = o and resolve(o) or active()
            log.step("proxy configuration (highest priority wins):")
            for _, s in ipairs(sources(o or {})) do
                local v = s.value
                if v == "__disabled__" then v = "disabled"
                elseif v then v = redact(v)
                else v = "(unset)" end
                log.info(string.format("  %-24s %s", s.name, v))
            end
            log.step("effective: " .. summary(p))
            return p
        end

        local api = {
            redact = redact,
            split_url = split_url,
            valid = valid,
            sources = sources,
            resolve = resolve,
            configure = configure,
            active = active,
            bypass = bypass,
            summary = summary,
            env = env,
            env_for = function(_, opts, callerScope) return env(opts, callerScope) end,
            check = check,
            set_block = set_block,
            describe = describe,
        }

        local function cmd_proxy(args, cliCtx)
            local projDir = nil
            local isCheck = false
            local isUnset = false
            local noProxyArg = nil
            local pos = {}
            local i = 1
            while i <= #(args or {}) do
                local a = args[i]
                if a == "--check" or a == "check" then
                    isCheck = true
                elseif a == "--unset" or a == "unset" then
                    isUnset = true
                elseif a == "-g" or a == "--global" then
                    projDir = nil
                elseif a == "-C" then
                    i = i + 1; projDir = args[i]
                elseif util.startswith(a, "-C=") then
                    projDir = a:sub(4)
                elseif a == "--noproxy" or a == "--no-proxy" then
                    i = i + 1; noProxyArg = args[i]
                elseif util.startswith(a, "--noproxy=") then
                    noProxyArg = a:sub(11)
                elseif util.startswith(a, "--no-proxy=") then
                    noProxyArg = a:sub(12)
                elseif not a:match("^%-") then
                    pos[#pos + 1] = a
                end
                i = i + 1
            end

            local targetPath
            if projDir and projDir ~= "" then
                local absProj = util.abs(projDir)
                if cliCtx and type(cliCtx.allow_write_root) == "function" then
                    cliCtx.allow_write_root(absProj)
                end
                targetPath = util.join(absProj, "gcpkg.yaml")
            else
                targetPath = (cliCtx and cliCtx.store and util.join(cliCtx.store.root, "gcpkg.yaml"))
                             or store_yaml_path()
            end

            local cmdFs = (cliCtx and cliCtx.scope and cliCtx.scope:fs()) or fs
            if isCheck then
                local p = describe({ project_dir = projDir, fs = cmdFs })
                local ok, reason = check(p, cliCtx and cliCtx.scope)
                if ok then log.step("proxy check: " .. reason); return 0 end
                log.error("proxy check: " .. reason); return 1
            elseif isUnset then
                if not targetPath then error("no store/project path available for proxy unset") end
                set_block(targetPath, "", "", cmdFs)
                -- Also clear any proxy entry in `<store>/.gcpkg/config.yaml` when clearing global store proxy.
                if not projDir then
                    local sc = (cliCtx and cliCtx.store and util.join(cliCtx.store.root, ".gcpkg", "config.yaml"))
                               or store_config_path()
                    if sc and cmdFs.isfile(sc) then
                        local rawCfg = (cmdFs.read(sc) or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
                        local outLines = {}
                        local inBlock, skipProxyBlock = false, false
                        local changed = false
                        for _, line in ipairs(util.split(rawCfg, "\n")) do
                            local tr = util.trim(line)
                            if tr == BLOCK_START then
                                inBlock = true; changed = true
                            elseif inBlock then
                                if tr == BLOCK_END then inBlock = false end
                            elseif skipProxyBlock then
                                if line:match("^%s+") or tr == "" then
                                    changed = true
                                else
                                    skipProxyBlock = false
                                    if line:match("^no_proxy%s*:") then
                                        changed = true
                                    else
                                        outLines[#outLines + 1] = line
                                    end
                                end
                            elseif line:match("^proxy%s*:%s*$") then
                                skipProxyBlock = true; changed = true
                            elseif line:match("^proxy%s*:") or line:match("^no_proxy%s*:") then
                                changed = true
                            else
                                outLines[#outLines + 1] = line
                            end
                        end
                        if changed then
                            while #outLines > 0 and outLines[#outLines] == "" do table.remove(outLines) end
                            cmdFs.write(sc, (#outLines > 0 and (table.concat(outLines, "\n") .. "\n") or ""))
                        end
                    end
                end
                log.step("cleared proxy in " .. targetPath)
                return 0
            elseif pos[1] then
                if not valid(pos[1]) then
                    error("invalid proxy URL (expected scheme://host:port): " .. redact(pos[1]))
                end
                if not targetPath then error("no store/project path available for proxy set") end
                set_block(targetPath, pos[1], noProxyArg or pos[2] or "", cmdFs)
                log.step("set proxy " .. redact(pos[1]) .. " in " .. targetPath)
                return 0
            end
            describe({ project_dir = projDir, fs = cmdFs })
            return 0
        end

        return {
            api = api,
            services = { proxy = { default = { name = "proxy", impl = api, priority = 10 } } },
            commands = {
                proxy = {
                    handler = cmd_proxy,
                    summary = "Show, set, clear, or check proxy configuration",
                    usage = "gcpkg proxy [URL [no_proxy] | --unset | --check]",
                },
            },
        }
    end,
}
