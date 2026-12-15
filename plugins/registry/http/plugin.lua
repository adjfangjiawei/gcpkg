-- HTTP/HTTPS Remote Port Registry Client (`plugins/registry/http`, Boundary #80).
-- Implements `gcpkg-registry-v1` two-phase on-demand materialization + 5 security defenses:
--   1. HTTPS-only for non-loopback hosts (`E_REGISTRY_INSECURE_HTTP`)
--   2. Per-file SHA-256 + DefinitionDigest integrity verification (`E_REGISTRY_HASH_MISMATCH`)
--   3. Strict relative path + true-ancestor `family_files[]` validation (`E_REGISTRY_PATH_TRAVERSAL`)
--   4. `scope_prefixes` anti-dependency-confusion guard (`E_REGISTRY_SCOPE_VIOLATION`)
--   5. Secret auth tokens strictly via `scope:secret(...)` (zero plaintext leak)
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local function is_loopback_http(uri)
    local s = tostring(uri or "")
    local v6 = s:match("^http://(%[[^%]]+%])")
    if v6 then
        return v6:lower() == "[::1]"
    end
    local host = s:match("^http://([^/:]+)")
    if not host then return false end
    host = host:lower()
    return host == "127.0.0.1" or host == "localhost" or host == "::1"
end

local function assert_safe_transport(uri, opts, regSpec)
    uri = tostring(uri or "")
    if uri:sub(1, 8):lower() == "https://" then return end
    if uri:sub(1, 7):lower() == "http://" then
        if is_loopback_http(uri) then return end
        if opts and (opts.allow_insecure_registry == true or opts.allow_insecure == true) then return end
        if regSpec and (regSpec.allow_insecure_http == true or regSpec.allow_insecure == true) then return end
        error("E_REGISTRY_INSECURE_HTTP: plaintext HTTP registry '" .. uri
              .. "' is forbidden for non-loopback hosts (use https:// or pass --allow-insecure-registry)")
    end
    error("E_REGISTRY_PROTOCOL_NOT_INSTALLED: unsupported registry URI scheme: " .. uri)
end

local function validate_rel_path(rel)
    if type(rel) ~= "string" or rel == "" then
        error("E_REGISTRY_PATH_TRAVERSAL: empty relative path in registry payload")
    end
    if rel:sub(1, 1) == "/" or rel:sub(1, 1) == "\\" or rel:match("^[A-Za-z]:") then
        error("E_REGISTRY_PATH_TRAVERSAL: absolute path forbidden in registry payload: " .. rel)
    end
    if rel:find("\\", 1, true) or rel:find("\0", 1, true) then
        error("E_REGISTRY_PATH_TRAVERSAL: illegal character in registry path: " .. rel)
    end
    for seg in rel:gmatch("[^/]+") do
        if seg == ".." or seg == "." then
            error("E_REGISTRY_PATH_TRAVERSAL: path traversal segment in registry payload: " .. rel)
        end
    end
    return rel
end

local function assert_true_ancestor_file(fileRel, portId)
    validate_rel_path(fileRel)
    local fdir = fileRel:match("^(.+)/[^/]+$") or ""
    if fdir == "" then
        error("E_REGISTRY_PATH_TRAVERSAL: family file '" .. fileRel .. "' must live inside a port family directory")
    end
    local pid = tostring(portId or ""):gsub("^/+", ""):gsub("/+$", "")
    if pid == fdir or pid:sub(1, #fdir + 1) == (fdir .. "/") then
        return true
    end
    error("E_REGISTRY_PATH_TRAVERSAL: family file '" .. fileRel
          .. "' is not a true ancestor of port '" .. pid .. "'")
end

local function matches_scope_prefixes(portId, prefixes)
    if type(prefixes) ~= "table" or #prefixes == 0 then return true end
    local pid = tostring(portId or "")
    for _, pre in ipairs(prefixes) do
        local p = tostring(pre or "")
        if p == "*" or pid == p then
            return true
        end
        if p:find("*", 1, true) then
            local luaPat = "^" .. p:gsub("([%^%$%(%)%%%.%[%]%+%-%?])", "%%%1"):gsub("%*", ".*") .. "$"
            if pid:match(luaPat) then return true end
        elseif pid:sub(1, #p) == p then
            return true
        end
    end
    return false
end

local function strip_trailing_slash(s)
    return (tostring(s or ""):gsub("/+$", ""))
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local http = scope:use("@http")
        local hash = scope:use("@hash")
        local proxy = scope:has("plugins/acquire/proxy") and scope:use("plugins/acquire/proxy") or nil

        local function sha256_str(s)
            if hash and type(hash.sha256_string) == "function" then return hash.sha256_string(s) end
            return util.sha256(s)
        end

        local function sha256_file(p)
            if hash and type(hash.sha256_file) == "function" then return hash.sha256_file(p) end
            return fs.sha256_file(p)
        end

        local function reg_cache_root(regSpec, opts)
            local base = (opts and opts.cache_dir)
                or (opts and opts.store and util.join(opts.store.cache, "registries"))
                or util.join(fs.cwd(), ".gcpkg-registry-cache")
            local uri = strip_trailing_slash(regSpec.uri or regSpec.url or "")
            local regHash = sha256_str(uri):sub(1, 16)
            local dir = util.join(base, regHash)
            fs.mkdirs(dir)
            return dir, uri
        end

        local function build_headers(regSpec)
            local headers = {}
            if regSpec and regSpec.auth_secret and scope.secret then
                local sec = scope:secret(tostring(regSpec.auth_secret))
                if sec then
                    -- Pass SecretHandle wrapper so `@http` reveals straight into 0600 `.curlrc` (zero plaintext in opts!)
                    headers[#headers + 1] = {
                        name = "Authorization",
                        value = {
                            reveal = function()
                                local v = (type(sec) == "table" and type(sec.reveal) == "function") and sec:reveal() or sec
                                return "Bearer " .. tostring(v or "")
                            end,
                        },
                    }
                end
            end
            return headers
        end

        local function http_get_to_file(url, dstPath, regSpec, opts)
            assert_safe_transport(url, opts, regSpec)
            local dlOpts = {
                headers = build_headers(regSpec),
                proxy = proxy and proxy.env_for_url and proxy.env_for_url(url) or nil,
                etag_file = dstPath .. ".etag",
                store_root = opts and opts.store and opts.store.root or nil,
                work_dir = opts and opts.cache_dir or nil,
            }
            if opts and opts.offline == true then
                if fs.isfile(dstPath) then return dstPath end
                error("E_REGISTRY_OFFLINE_MISS: offline mode enabled and cached artifact missing for " .. url)
            end
            fs.mkdirs(util.dirname(dstPath))
            if type(http.download) == "function" then
                http.download(url, dstPath, dlOpts)
            elseif type(http.get) == "function" then
                local body = http.get(url, dlOpts)
                fs.write(dstPath, body or "")
            else
                error("E_CAPABILITY_UNRESOLVED: @http provider lacks download()/get()")
            end
            return dstPath
        end

        local function http_get_json(url, cachePath, regSpec, opts)
            assert_safe_transport(url, opts, regSpec)
            local ttl = tonumber((regSpec and regSpec.ttl_seconds) or (opts and opts.ttl_seconds) or 300) or 300
            if fs.isfile(cachePath) then
                local metaPath = cachePath .. ".fetched_at"
                local fetchedAt = tonumber(fs.read(metaPath) or "0") or 0
                if (opts and opts.offline == true) or (ttl > 0 and (os.time() - fetchedAt) < ttl) then
                    local okJ, doc = pcall(json.decode, fs.read(cachePath) or "")
                    if okJ and type(doc) == "table" then return doc end
                end
            end
            if opts and opts.offline == true then
                error("E_REGISTRY_OFFLINE_MISS: offline mode enabled and cached metadata missing for " .. url)
            end
            fs.mkdirs(util.dirname(cachePath))
            if type(http.request) == "function" then
                local etagPath = cachePath .. ".etag"
                local prevEtag = fs.isfile(etagPath) and util.trim(fs.read(etagPath) or "") or nil
                local resp = http.request(url, {
                    headers = build_headers(regSpec),
                    if_none_match = (prevEtag and prevEtag ~= "") and prevEtag or nil,
                    store_root = opts and opts.store and opts.store.root or nil,
                    work_dir = opts and opts.cache_dir or nil,
                })
                local status = tonumber(resp and resp.status) or 0
                if status == 304 and fs.isfile(cachePath) then
                    fs.write(cachePath .. ".fetched_at", tostring(os.time()))
                    local okJ, doc = pcall(json.decode, fs.read(cachePath) or "")
                    if okJ and type(doc) == "table" then return doc end
                end
                local raw = tostring((resp and resp.body) or "")
                local okJ, doc = pcall(json.decode, raw)
                if status == 403 then
                    error("E_REGISTRY_PATH_TRAVERSAL: registry rejected request (HTTP 403) for " .. url)
                end
                if status == 404 then
                    if okJ and type(doc) == "table" then return doc end
                    error("E_PORT_NOT_FOUND: registry returned HTTP 404 for " .. url)
                end
                if status < 200 or status >= 300 then
                    error("E_REGISTRY_PROTOCOL_ERROR: HTTP " .. tostring(status) .. " from " .. url)
                end
                if not okJ or type(doc) ~= "table" then
                    error("E_REGISTRY_PROTOCOL_ERROR: invalid JSON from registry endpoint " .. url)
                end
                fs.write(cachePath, raw)
                fs.write(cachePath .. ".fetched_at", tostring(os.time()))
                local et = tostring((resp and resp.raw_headers) or ""):match("[Ee][Tt][Aa][Gg]:%s*\"?([^\"\r\n]+)\"?")
                if et and et ~= "" then fs.write(etagPath, et) end
                return doc
            end
            http_get_to_file(url, cachePath, regSpec, opts)
            fs.write(cachePath .. ".fetched_at", tostring(os.time()))
            local raw = fs.read(cachePath) or ""
            local okJ, doc = pcall(json.decode, raw)
            if not okJ or type(doc) ~= "table" then
                error("E_REGISTRY_PROTOCOL_ERROR: invalid JSON from registry endpoint " .. url)
            end
            return doc
        end

        -- Phase A: list catalog ports from `/v1/ports`
        local function list_ports(regSpec, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts, regSpec)
            local doc = http_get_json(baseUri .. "/v1/ports", util.join(cdir, "ports.json"), regSpec, opts)
            local items = type(doc.ports) == "table" and doc.ports or (type(doc) == "table" and doc or {})
            for _, item in ipairs(items) do
                local pid = tostring(item.id or "")
                if pid ~= "" and not matches_scope_prefixes(pid, regSpec.scope_prefixes) then
                    error("E_REGISTRY_SCOPE_VIOLATION: registry '" .. baseUri
                          .. "' published out-of-scope port '" .. pid .. "'")
                end
            end
            return items
        end

        -- Phase A: search catalog ports via `/v1/search?q=<query>`
        local function search(regSpec, query, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts, regSpec)
            local q = tostring(query or "")
            local safeQ = q:gsub("([^%w_%-%.])", function(c) return string.format("%%%02X", string.byte(c)) end)
            local cacheFile = util.join(cdir, "search_" .. sha256_str(q):sub(1, 12) .. ".json")
            local doc = http_get_json(baseUri .. "/v1/search?q=" .. safeQ, cacheFile, regSpec, opts)
            local items = type(doc.ports) == "table" and doc.ports or {}
            local filtered = {}
            for _, item in ipairs(items) do
                local pid = tostring(item.id or "")
                if pid ~= "" and matches_scope_prefixes(pid, regSpec.scope_prefixes) then
                    filtered[#filtered + 1] = item
                end
            end
            return filtered
        end

        -- Phase A: fetch only `features.yaml` for a specific port (`ZERO build.lua fetched!`)
        local function fetch_features(regSpec, portId, ver, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts, regSpec)
            if not matches_scope_prefixes(portId, regSpec.scope_prefixes) then
                error("E_REGISTRY_SCOPE_VIOLATION: port '" .. tostring(portId) .. "' violates registry scope_prefixes")
            end
            local safeId = validate_rel_path(tostring(portId))
            local q = (ver and ver ~= "") and ("?version=" .. tostring(ver)) or ""
            local metaUrl = baseUri .. "/v1/ports/" .. safeId .. q
            local metaPath = util.join(cdir, "meta", safeId:gsub("/", "__") .. (ver and ("@" .. tostring(ver)) or "") .. ".json")
            local meta = http_get_json(metaUrl, metaPath, regSpec, opts)
            if meta.error == "version_not_found" then
                error("E_REGISTRY_VERSION_NOT_FOUND: port '" .. safeId .. "' version '" .. tostring(ver) .. "' not found")
            elseif meta.error == "port_not_found" then
                error("E_PORT_NOT_FOUND: port '" .. safeId .. "' not found in registry " .. baseUri)
            end
            local featEntry = nil
            for _, f in ipairs(meta.files or {}) do
                if tostring(f.path or "") == "features.yaml" or tostring(f.rel or "") == "features.yaml" then
                    featEntry = f; break
                end
            end
            if not featEntry then
                error("E_REGISTRY_PROTOCOL_ERROR: port '" .. safeId .. "' metadata missing features.yaml entry")
            end
            local fileUrl = baseUri .. "/v1/files/" .. safeId .. "/features.yaml"
            local dst = util.join(cdir, "features", safeId:gsub("/", "__") .. ".yaml")
            http_get_to_file(fileUrl, dst, regSpec, opts)
            local expectedSha = tostring(featEntry.sha256 or ""):lower()
            if expectedSha ~= "" then
                local got = tostring(sha256_file(dst) or ""):lower()
                if got ~= expectedSha then
                    fs.rm(dst)
                    error("E_REGISTRY_HASH_MISMATCH: features.yaml digest mismatch for '" .. safeId
                          .. "' (expected " .. expectedSha .. ", got " .. got .. ")")
                end
            end
            return dst
        end

        -- Phase B: materialize full port tree + verified ancestor `family_files[]` into immutable tree
        -- and verify frozen §9.4 `DefinitionDigest`!
        local function materialize(regSpec, portId, ver, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts, regSpec)
            if not matches_scope_prefixes(portId, regSpec.scope_prefixes) then
                error("E_REGISTRY_SCOPE_VIOLATION: port '" .. tostring(portId) .. "' violates registry scope_prefixes")
            end
            local safeId = validate_rel_path(tostring(portId))
            local q = (ver and ver ~= "") and ("?version=" .. tostring(ver)) or ""
            local metaUrl = baseUri .. "/v1/ports/" .. safeId .. q
            local metaPath = util.join(cdir, "meta", safeId:gsub("/", "__") .. (ver and ("@" .. tostring(ver)) or "") .. ".json")
            local meta = http_get_json(metaUrl, metaPath, regSpec, opts)
            if meta.error == "version_not_found" then
                error("E_REGISTRY_VERSION_NOT_FOUND: port '" .. safeId .. "' version '" .. tostring(ver) .. "' not found")
            elseif meta.error == "port_not_found" then
                error("E_PORT_NOT_FOUND: port '" .. safeId .. "' not found in registry " .. baseUri)
            end

            local advertisedDefSha = tostring(meta.definition_sha256 or ""):lower()
            local defSha = advertisedDefSha
            if not defSha:match("^[0-9a-f]{64}$") then
                defSha = sha256_str(json.encode(meta))
            end
            local treeRoot = util.join(cdir, "tree", defSha)
            local portDir = util.join(treeRoot, safeId)
            fs.mkdirs(portDir)

            local verifiedFileTuples = {}
            local function fetch_and_verify(relInTree, urlPath, expectedSha, isExec)
                validate_rel_path(relInTree)
                local dst = util.join(treeRoot, relInTree)
                local actualSha = nil
                if fs.isfile(dst) and expectedSha ~= "" then
                    local cur = tostring(sha256_file(dst) or ""):lower()
                    if cur == expectedSha then actualSha = cur end
                end
                if not actualSha then
                    http_get_to_file(baseUri .. "/v1/files/" .. urlPath, dst, regSpec, opts)
                    actualSha = tostring(sha256_file(dst) or ""):lower()
                    if expectedSha ~= "" and actualSha ~= expectedSha then
                        fs.rm(dst)
                        error("E_REGISTRY_HASH_MISMATCH: digest mismatch for '" .. relInTree
                              .. "' (expected " .. expectedSha .. ", got " .. actualSha .. ")")
                    end
                end
                verifiedFileTuples[#verifiedFileTuples + 1] = { relInTree, "file", isExec == true, actualSha }
            end

            for _, f in ipairs(meta.files or {}) do
                local rel = validate_rel_path(tostring(f.path or f.rel or ""))
                local sha = tostring(f.sha256 or ""):lower()
                fetch_and_verify(safeId .. "/" .. rel, safeId .. "/" .. rel, sha, f.executable == true)
            end

            local familyDir = nil
            for _, ff in ipairs(meta.family_files or {}) do
                local frel = tostring(ff.path or ff.rel or "")
                assert_true_ancestor_file(frel, safeId)
                local sha = tostring(ff.sha256 or ""):lower()
                fetch_and_verify(frel, frel, sha, ff.executable == true)
                local anc = frel:match("^(.+)/[^/]+$")
                if anc and (not familyDir or #anc < #familyDir) then
                    familyDir = util.join(treeRoot, anc)
                end
            end

            -- Recompute frozen §9.4 `DefinitionDigest` when `meta.version` and `meta.definition_sha256` are present
            if advertisedDefSha:match("^[0-9a-f]{64}$") and meta.version ~= nil and type(util.canonical_hash) == "function" then
                table.sort(verifiedFileTuples, function(a, b) return a[1] < b[1] end)
                local computedDefSha = util.canonical_hash("gcpkg.definition.v1", {
                    schema = 2,
                    id = safeId,
                    ver = tostring(meta.version),
                    files = util.as_array(verifiedFileTuples),
                })
                if computedDefSha ~= advertisedDefSha then
                    error("E_REGISTRY_HASH_MISMATCH: DefinitionDigest mismatch for '" .. safeId
                          .. "' (advertised " .. advertisedDefSha .. ", recomputed " .. computedDefSha .. ")")
                end
            end

            return {
                dir = portDir,
                family_dir = familyDir or util.dirname(portDir),
                definition_sha256 = defSha,
            }
        end

        local api = {
            name = "http-registry",
            list_ports = list_ports,
            search = search,
            fetch_features = fetch_features,
            materialize = materialize,
            assert_safe_transport = assert_safe_transport,
            validate_rel_path = validate_rel_path,
            assert_true_ancestor_file = assert_true_ancestor_file,
            matches_scope_prefixes = matches_scope_prefixes,
        }

        return {
            api = api,
            capabilities = {
                ["@port-registry:http"] = api,
                ["@port-registry:https"] = api,
            },
            commands = {
                registry = {
                    summary = "Manage HTTP/HTTPS remote port registries (list|add|remove|update)",
                    handler = function(args, ctx)
                        local rawArgs = (ctx and type(ctx.raw_args) == "table" and #ctx.raw_args > 0) and ctx.raw_args or (args or {})
                        -- Filter out global `--store` / `--allow-insecure-registry` flags from raw_args
                        local clean = {}
                        local i = 1
                        while i <= #rawArgs do
                            local a = rawArgs[i]
                            if a == "--store" or a == "--control-store" or a == "--ports" then
                                i = i + 2
                            elseif util.startswith(a, "--store=") or util.startswith(a, "--control-store=") or util.startswith(a, "--ports=")
                                   or a == "--allow-insecure-registry" or a == "--offline" or a == "--json" or a == "--verbose" then
                                i = i + 1
                            else
                                clean[#clean + 1] = a
                                i = i + 1
                            end
                        end
                        local sub = tostring(clean[1] or "list")
                        local st = ctx and ctx.store
                        local cfgPath = st and util.join(st.state, "config.yaml") or nil
                        local regs = (ctx and type(ctx.registries) == "table" and ctx.registries)
                            or (ctx and ctx.config and ctx.config.registries) or {}

                        if sub == "list" then
                            if #regs == 0 then
                                print("(no registries configured)")
                            end
                            for idx, r in ipairs(regs) do
                                local rName = type(r) == "table" and tostring(r.name or "-") or "-"
                                local rUri = type(r) == "table" and tostring(r.uri or r.url or "") or tostring(r)
                                local sc = (type(r) == "table" and type(r.scope_prefixes) == "table" and #r.scope_prefixes > 0)
                                    and (" scope=[" .. table.concat(r.scope_prefixes, ",") .. "]") or ""
                                print(string.format("%d. %s  %s%s", idx, rName, rUri, sc))
                            end
                            return 0
                        elseif sub == "add" then
                            local uri = nil
                            local name = nil
                            local scopes = {}
                            local allowInsecure = (ctx and ctx.allow_insecure_registry == true)
                            local j = 2
                            while j <= #clean do
                                local a = clean[j]
                                if a == "--name" then j = j + 1; name = clean[j]
                                elseif util.startswith(a, "--name=") then name = a:sub(8)
                                elseif a == "--scope" then j = j + 1; if clean[j] then scopes[#scopes + 1] = clean[j] end
                                elseif util.startswith(a, "--scope=") then scopes[#scopes + 1] = a:sub(9)
                                elseif a == "--allow-insecure" then allowInsecure = true
                                elseif not util.startswith(a, "-") and not uri then uri = a
                                end
                                j = j + 1
                            end
                            if not uri or uri == "" then
                                error("usage: gcpkg registry add <uri> [--name NAME] [--scope PREFIX]")
                            end
                            assert_safe_transport(uri, { allow_insecure_registry = allowInsecure })
                            local entry = {
                                name = name or uri:gsub("^https?://", ""):gsub("[^%w_%-%.]", "_"),
                                uri = strip_trailing_slash(uri),
                            }
                            if #scopes > 0 then entry.scope_prefixes = scopes end
                            if allowInsecure then entry.allow_insecure_http = true end
                            assert(ctx and type(ctx.add_registry) == "function", "gcpkg registry add requires writable store config")
                            ctx.add_registry(entry)
                            print("added registry " .. entry.name .. " -> " .. entry.uri)
                            return 0
                        elseif sub == "remove" or sub == "rm" then
                            local target = clean[2]
                            if not target or target == "" then
                                error("usage: gcpkg registry remove <name|uri>")
                            end
                            assert(ctx and type(ctx.remove_registry) == "function", "gcpkg registry remove requires writable store config")
                            local n = ctx.remove_registry(target)
                            print("removed " .. tostring(n) .. " registry entry(ies) matching '" .. target .. "'")
                            return 0
                        elseif sub == "update" then
                            for _, r in ipairs(regs) do
                                local rSpec = type(r) == "table" and r or { uri = tostring(r) }
                                local items = list_ports(rSpec, {
                                    store = st,
                                    ttl_seconds = 0,
                                    allow_insecure_registry = ctx and ctx.allow_insecure_registry,
                                })
                                print(string.format("updated registry %s (%d ports)", tostring(rSpec.uri or rSpec.url), #items))
                            end
                            return 0
                        end
                        print("usage: gcpkg registry [list|add <uri> [--name N] [--scope P]|remove <name|uri>|update] (config: " .. tostring(cfgPath or "") .. ")")
                        return 0
                    end,
                },
            },
        }
    end,
}
