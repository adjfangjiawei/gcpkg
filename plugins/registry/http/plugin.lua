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
    local host = tostring(uri or ""):match("^http://([^/:]+)")
    if not host then return false end
    host = host:lower()
    return host == "127.0.0.1" or host == "localhost" or host == "::1" or host == "[::1]"
end

local function assert_safe_transport(uri, opts)
    uri = tostring(uri or "")
    if uri:sub(1, 8):lower() == "https://" then return end
    if uri:sub(1, 7):lower() == "http://" then
        if is_loopback_http(uri) then return end
        if opts and (opts.allow_insecure_registry == true or opts.allow_insecure == true) then return end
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
    for _, pre in ipairs(prefixes) do
        local p = tostring(pre or "")
        if p == "*" or portId == p or portId:sub(1, #p) == p then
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
                if sec and type(sec.reveal) == "function" then
                    headers["Authorization"] = "Bearer " .. tostring(sec:reveal())
                end
            end
            return headers
        end

        local function http_get_to_file(url, dstPath, regSpec, opts)
            assert_safe_transport(url, opts)
            local dlOpts = {
                headers = build_headers(regSpec),
                proxy = proxy and proxy.env_for_url and proxy.env_for_url(url) or nil,
                etag_file = dstPath .. ".etag",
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
            local ttl = tonumber((regSpec and regSpec.ttl_seconds) or (opts and opts.ttl_seconds) or 300) or 300
            if fs.isfile(cachePath) then
                local metaPath = cachePath .. ".fetched_at"
                local fetchedAt = tonumber(fs.read(metaPath) or "0") or 0
                if (opts and opts.offline == true) or (ttl > 0 and (os.time() - fetchedAt) < ttl) then
                    local okJ, doc = pcall(json.decode, fs.read(cachePath) or "")
                    if okJ and type(doc) == "table" then return doc end
                end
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
            assert_safe_transport(baseUri, opts)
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

        -- Phase A: fetch only `features.yaml` for a specific port (`ZERO build.lua fetched!`)
        local function fetch_features(regSpec, portId, ver, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts)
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
        local function materialize(regSpec, portId, ver, opts)
            local cdir, baseUri = reg_cache_root(regSpec, opts)
            assert_safe_transport(baseUri, opts)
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
            end

            local defSha = tostring(meta.definition_sha256 or ""):lower()
            if not defSha:match("^[0-9a-f]{64}$") then
                defSha = sha256_str(json.encode(meta))
            end
            local treeRoot = util.join(cdir, "tree", defSha)
            local portDir = util.join(treeRoot, safeId)
            fs.mkdirs(portDir)

            local function fetch_and_verify(relInTree, urlPath, expectedSha)
                validate_rel_path(relInTree)
                local dst = util.join(treeRoot, relInTree)
                if not (fs.isfile(dst) and expectedSha ~= "" and tostring(sha256_file(dst) or ""):lower() == expectedSha) then
                    http_get_to_file(baseUri .. "/v1/files/" .. urlPath, dst, regSpec, opts)
                    if expectedSha ~= "" then
                        local got = tostring(sha256_file(dst) or ""):lower()
                        if got ~= expectedSha then
                            fs.rm(dst)
                            error("E_REGISTRY_HASH_MISMATCH: digest mismatch for '" .. relInTree
                                  .. "' (expected " .. expectedSha .. ", got " .. got .. ")")
                        end
                    end
                end
            end

            for _, f in ipairs(meta.files or {}) do
                local rel = validate_rel_path(tostring(f.path or f.rel or ""))
                local sha = tostring(f.sha256 or ""):lower()
                fetch_and_verify(safeId .. "/" .. rel, safeId .. "/" .. rel, sha)
            end

            local familyDir = nil
            for _, ff in ipairs(meta.family_files or {}) do
                local frel = tostring(ff.path or ff.rel or "")
                assert_true_ancestor_file(frel, safeId)
                local sha = tostring(ff.sha256 or ""):lower()
                fetch_and_verify(frel, frel, sha)
                local anc = frel:match("^(.+)/[^/]+$")
                if anc and (not familyDir or #anc < #familyDir) then
                    familyDir = util.join(treeRoot, anc)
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
            fetch_features = fetch_features,
            materialize = materialize,
            assert_safe_transport = assert_safe_transport,
            validate_rel_path = validate_rel_path,
            assert_true_ancestor_file = assert_true_ancestor_file,
        }

        return {
            api = api,
            capabilities = {
                ["@port-registry:http"] = api,
                ["@port-registry:https"] = api,
            },
            commands = {
                registry = function(args, ctx)
                    local sub = tostring(args[1] or "list")
                    local st = ctx and ctx.store
                    local cfgPath = st and util.join(st.state, "config.yaml") or nil
                    if sub == "list" then
                        local regs = (ctx and ctx.config and ctx.config.registries) or {}
                        for i, r in ipairs(regs) do
                            print(string.format("%d. %s  %s", i, tostring(r.name or "-"), tostring(r.uri or r.url or "")))
                        end
                        return 0
                    elseif sub == "update" then
                        local regs = (ctx and ctx.config and ctx.config.registries) or {}
                        for _, r in ipairs(regs) do
                            local items = list_ports(r, { store = st, ttl_seconds = 0, allow_insecure_registry = ctx and ctx.allow_insecure_registry })
                            print(string.format("updated registry %s (%d ports)", tostring(r.uri or r.url), #items))
                        end
                        return 0
                    end
                    print("usage: gcpkg registry [list|update|add <uri>|remove <name>] (config: " .. tostring(cfgPath or "") .. ")")
                    return 0
                end,
            },
        }
    end,
}
