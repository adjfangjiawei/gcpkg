-- gcpkg.graph -- 3-Layer Identity Dependency DAG Engine (`PlanNodeId` ->
-- `DerivationKey` -> `OutputKey`), 6-Level `@cap{traits}` Resolution,
-- 4-State Conditional Planning, Nix-Style `provider_stack` Bootstrap Breaking,
-- Single-Link-Closure Diamond Convergence, and Generic `graph.project()` Primitive.
--
-- Microkernel purity invariants:
--   - Planning reads ONLY `features.yaml` (ZERO `build.lua` execution!).
--   - ZERO business domain concepts: NEVER inspects `source`, `url`, `tar`, `zip`,
--     `git`, `patch`, `flash`, `os`/`arch` names, or `RING`.
--   - Enforces Red Line 5 (`E_PORT_MISSING_BEHAVIOR_LUA`), §8.11 Contracts 1-10,
--     and §8.12 Global Foundation Models 1-5.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local features = require("gcpkg.features")
local version = require("gcpkg.version")
local M = {}

-------------------------------------------------------------------------------
-- 1. Port Index builder (pure `features.yaml` + behavior Lua presence scan)
-------------------------------------------------------------------------------
function M.check_behavior_lua(entry)
    -- Remote unmaterialized registry entries defer disk behavior check until Phase B
    -- materialization in `port.lua` (which ALWAYS enforces `E_PORT_MISSING_BEHAVIOR_LUA`).
    if entry.remote and (not entry.dir or entry.dir == "") then
        return true
    end
    local hasBuild = entry.has_build == true or fs.isfile(util.join(entry.dir, "build.lua"))
    local hasUse = entry.has_use == true or fs.isfile(util.join(entry.dir, "use.lua"))
    local hasPlugin = entry.has_plugin == true or fs.isfile(util.join(entry.dir, "plugin.lua"))
    local hasRun = entry.has_run == true or fs.isfile(util.join(entry.dir, "run.lua"))
    if not hasBuild then
        return false, "E_PORT_MISSING_BEHAVIOR_LUA: port '" .. tostring(entry.id)
                      .. "' has features.yaml but is missing required build.lua"
    end
    if not (hasUse or hasPlugin or hasRun) then
        return false, "E_PORT_MISSING_BEHAVIOR_LUA: port '" .. tostring(entry.id)
                      .. "' is a passive YAML-only port — must provide at least one active behavior script (use.lua, plugin.lua, or run.lua)"
    end
    return true
end

local LazyEntryMT = {
    __index = function(self, k)
        if k == "doc" then
            return M.ensure_entry_doc(self)
        end
        return nil
    end,
}

-- Lazily load `features.yaml` for a local or remote registry entry (Phase A planning: ZERO build.lua fetched!).
function M.ensure_entry_doc(entry, opts)
    if not entry then return nil end
    local existing = rawget(entry, "doc")
    if existing then return existing end
    if not entry.remote then
        if type(entry.features_text) == "string" and entry.features_text ~= "" then
            local okY, raw = pcall(require("gcpkg.yaml").parse, entry.features_text)
            entry.features_text = nil
            if okY and type(raw) == "table" then
                if not raw.port or raw.port == "" then raw.port = entry.id end
                rawset(entry, "doc", features.parse_doc(raw, util.join(entry.dir or "", "features.yaml")))
                return rawget(entry, "doc")
            end
        end
        if entry.dir and entry.dir ~= "" then
            rawset(entry, "doc", features.load(entry.dir))
        end
        return rawget(entry, "doc")
    end
    if entry.remote and entry.registry and entry.registry.provider then
        local prov = entry.registry.provider
        if type(prov.fetch_features) ~= "function" then
            error("E_REGISTRY_PROTOCOL_NOT_INSTALLED: registry provider for '"
                  .. tostring(entry.registry.scheme) .. "://' does not implement fetch_features()")
        end
        local featPathOrYaml = prov.fetch_features(entry.registry.spec, entry.id, entry.remote_version, opts or {})
        if type(featPathOrYaml) == "string" then
            if fs.isfile(featPathOrYaml) then
                local raw = require("gcpkg.yaml").parse_file(featPathOrYaml)
                if type(raw) == "table" then
                    if not raw.port or raw.port == "" then raw.port = entry.id end
                    if not raw.version and entry.remote_version then raw.version = entry.remote_version end
                    entry.doc = features.parse_doc(raw, featPathOrYaml)
                end
            else
                local raw = require("gcpkg.yaml").parse(featPathOrYaml)
                if type(raw) == "table" then
                    if not raw.port or raw.port == "" then raw.port = entry.id end
                    if not raw.version and entry.remote_version then raw.version = entry.remote_version end
                    entry.doc = features.parse_doc(raw, entry.id .. "/features.yaml")
                end
            end
        elseif type(featPathOrYaml) == "table" then
            entry.doc = featPathOrYaml.modes and featPathOrYaml.features
                        and featPathOrYaml or features.parse_doc(featPathOrYaml, entry.id .. "/features.yaml")
        end
    end
    return entry.doc
end

-- Check whether a remote port ID is allowed by a registry's `scope_prefixes` (Boundary #80).
local function matches_scope_prefixes(portId, prefixes)
    if type(prefixes) ~= "table" or #prefixes == 0 then return true end
    for _, pat in ipairs(prefixes) do
        local p = tostring(pat)
        if p == "*" or p == portId then return true end
        if p:find("*", 1, true) then
            local luaPat = "^" .. p:gsub("([%^%$%(%)%%%.%[%]%+%-%?])", "%%%1"):gsub("%*", ".*") .. "$"
            if portId:match(luaPat) then return true end
        elseif util.startswith(portId, p) then
            return true
        end
    end
    return false
end

-- Build a pure metadata index over ordered local port root directories AND pluggable
-- `@port-registry:<scheme>` remote registries (higher priority first, Boundary #80).
function M.build_index(portRoots, opts)
    opts = opts or {}
    local byId = {}          -- portId -> { id, dir, root, doc, remote, registry, ... }
    local byCap = {}         -- "@cap" -> list of { port_id, provides_entry, doc }
    local aliases = {}       -- shortName -> canonicalId (from aliases.yaml if present)
    local registries = {}

    local function scan_remote_registry(regEntry)
        local regSpec = type(regEntry) == "table" and util.deepcopy(regEntry) or { uri = tostring(regEntry) }
        local uri = regSpec.uri or regSpec.url or ""
        local scheme = util.uri_scheme(uri)
        if not scheme then return end
        local cap = "@port-registry:" .. scheme
        local bus = require("gcpkg.bus")
        local regWriteRoots = (opts.store and opts.store.cache)
            and { util.join(opts.store.cache, "registries"), util.join(opts.store.cache, ".curl") }
            or nil
        local prov = opts.store and bus.store_capability(opts.store, cap, { write_roots = regWriteRoots }) or nil
        if not prov then
            error("E_REGISTRY_PROTOCOL_NOT_INSTALLED: remote port registry '" .. uri
                  .. "' requires an installed provider for '" .. cap
                  .. "' (install e.g. `gcpkg install plugins/registry/http`)")
        end
        registries[#registries + 1] = { scheme = scheme, spec = regSpec, provider = prov }
        local catalog = prov.list_ports(regSpec, opts) or {}
        for _, item in ipairs(catalog) do
            local canonId = tostring(item.id or "")
            if canonId ~= "" then
                if not matches_scope_prefixes(canonId, regSpec.scope_prefixes) then
                    error("E_REGISTRY_SCOPE_VIOLATION: registry '" .. tostring(regSpec.name or uri)
                          .. "' attempted to publish out-of-scope port '" .. canonId .. "'")
                end
                if not byId[canonId] then
                    local relId = canonId:gsub("^[^/]+/", "")
                    local rootName = item.root_name or canonId:match("^([^/]+)/") or "remote"
                    local normProvides = features.normalize_provides(item.provides)
                    local entry = {
                        id = canonId,
                        rel_id = relId,
                        dir = nil,
                        root = uri,
                        root_name = rootName,
                        doc = nil,
                        remote = true,
                        remote_version = item.version and tostring(item.version) or nil,
                        remote_provides = normProvides,
                        registry = {
                            scheme = scheme,
                            provider = prov,
                            spec = regSpec,
                            meta = item,
                        },
                    }
                    byId[canonId] = entry
                    if canonId ~= relId and not aliases[relId] then
                        aliases[relId] = canonId
                    end
                    for _, provEntry in ipairs(normProvides) do
                        local list = byCap[provEntry.cap]
                        if not list then list = {}; byCap[provEntry.cap] = list end
                        list[#list + 1] = {
                            port_id = canonId,
                            provides_entry = provEntry,
                            doc = nil,
                            entry = entry,
                        }
                    end
                end
            end
        end
    end

    local deferredFullRoots = {} -- local roots scanned shallowly (`max_depth = 1`) for §7.0.5 O(1) lazy discovery

    local function register_scanned_items(rootDir, rootName, scanned, eagerDocs)
        local yamlMod = require("gcpkg.yaml")
        for _, item in ipairs(scanned or {}) do
            local dir = item.dir
            local relId = item.id
            local doc = nil
            local hasProvides = (item.has_provides == true)
            local lazyFeatText = nil
            local wantEagerDoc = (hasProvides or eagerDocs == true or item.has_provides == nil)
            if type(item.features_text) == "string" and item.features_text ~= "" then
                if wantEagerDoc then
                    local okY, raw = pcall(yamlMod.parse, item.features_text)
                    if okY and type(raw) == "table" then
                        doc = features.parse_doc(raw, util.join(dir, "features.yaml"))
                    end
                else
                    lazyFeatText = item.features_text
                end
            end
            if not doc and wantEagerDoc then
                doc = features.load(dir)
            end
            local declaredPort = (doc and doc.port and doc.port ~= "") and tostring(doc.port)
                                 or ((type(item.port_field) == "string" and item.port_field ~= "") and item.port_field or nil)
            local canonId = declaredPort
                            or ((rootName == "plugins" or rootName == "sys-ports" or rootName == "ports")
                                and (rootName .. "/" .. relId) or relId)

            if not byId[canonId] then
                local entry = setmetatable({
                    id = canonId,
                    rel_id = relId,
                    dir = dir,
                    root = rootDir,
                    root_name = rootName,
                    doc = doc,
                    features_text = lazyFeatText,
                    quick_version = (doc and doc.version) or item.version_field,
                    quick_description = (doc and doc.description) or item.description_field,
                    has_build = item.has_build == true,
                    has_features = item.has_features == true,
                    has_plugin = item.has_plugin == true,
                    has_use = item.has_use == true,
                    has_run = item.has_run == true,
                }, LazyEntryMT)
                byId[canonId] = entry
                if canonId ~= relId and not aliases[relId] then
                    aliases[relId] = canonId
                end
                if doc and type(doc.provides) == "table" then
                    for _, prov in ipairs(doc.provides) do
                        local list = byCap[prov.cap]
                        if not list then list = {}; byCap[prov.cap] = list end
                        list[#list + 1] = {
                            port_id = canonId,
                            provides_entry = prov,
                            doc = doc,
                            entry = entry,
                        }
                    end
                end
            end
        end
    end

    local function scan_root(rootItem)
        if not rootItem then return end
        if type(rootItem) == "table" or util.is_uri(rootItem) then
            scan_remote_registry(rootItem)
            return
        end
        local rootDir = tostring(rootItem)
        if rootDir == "" or not fs.isdir(rootDir) then return end
        local rootName = util.basename(rootDir)
        -- Load optional root-level aliases.yaml
        local aliasFile = util.join(rootDir, "aliases.yaml")
        if fs.isfile(aliasFile) then
            local ok, doc = pcall(require("gcpkg.yaml").parse_file, aliasFile)
            if ok and type(doc) == "table" then
                local map = (type(doc.aliases) == "table") and doc.aliases or doc
                for k, v in pairs(map) do
                    if type(v) == "string" and not aliases[tostring(k)] then
                        aliases[tostring(k)] = v
                    end
                end
            end
        end

        -- §7.0.5 Scalability: `plugins/` is always scanned fully (all `@cap` providers live here);
        -- `ports/` & `sys-ports/` scan shallowly (`max_depth = 1`) on startup and resolve nested
        -- sub-atoms on demand in O(1) via `M.resolve_id`, unless `opts.full_scan == true`!
        local shallow = (opts.full_scan ~= true) and (opts.eager_docs ~= true)
                        and (rootName == "ports" or rootName == "sys-ports")
        local scanned = gcpkg.sys.scan_ports({ rootDir }, shallow and { max_depth = 1 } or nil) or {}
        register_scanned_items(rootDir, rootName, scanned, opts.eager_docs == true)
        if shallow then
            deferredFullRoots[#deferredFullRoots + 1] = { dir = rootDir, name = rootName }
        end
    end

    for _, root in ipairs(portRoots or {}) do
        scan_root(root)
    end

    for _, list in pairs(byCap) do
        table.sort(list, function(a, b) return a.port_id < b.port_id end)
    end

    return {
        roots = util.deepcopy(portRoots or {}),
        by_id = byId,
        by_cap = byCap,
        aliases = aliases,
        registries = registries,
        _deferred_full_roots = deferredFullRoots,
        _scanned_families = {},
        _register_scanned = register_scanned_items,
    }
end

-- Materialize any shallowly-scanned local roots (used by catalog-wide `search`/`check`/`ports`).
function M.ensure_full_index(index, includeFeaturesText)
    if not index or not index._deferred_full_roots or #index._deferred_full_roots == 0 then
        return index
    end
    local pending = index._deferred_full_roots
    index._deferred_full_roots = {}
    local scanOpts = includeFeaturesText and { include_features_text = true } or nil
    for _, item in ipairs(pending) do
        local scanned = gcpkg.sys.scan_ports({ item.dir }, scanOpts) or {}
        index._register_scanned(item.dir, item.name, scanned, false)
    end
    for _, list in pairs(index.by_cap) do
        table.sort(list, function(a, b) return a.port_id < b.port_id end)
    end
    return index
end

-- O(1) direct filesystem lookup for a nested sub-atom under shallowly-scanned roots (§7.0.5).
local function probe_direct_local_port(index, rawId)
    if not index or not index._deferred_full_roots or #index._deferred_full_roots == 0 then
        return nil
    end
    local id = tostring(rawId or ""):gsub("^/+", ""):gsub("/+$", "")
    if id == "" or id:find("..", 1, true) then return nil end
    local reqRoot, relPath = id:match("^([^/]+)/(.+)$")
    for _, rItem in ipairs(index._deferred_full_roots) do
        local candRel = nil
        if reqRoot == rItem.name and relPath then
            candRel = relPath
        elseif not reqRoot or (reqRoot ~= "ports" and reqRoot ~= "sys-ports" and reqRoot ~= "plugins") then
            candRel = id
        end
        if candRel and candRel ~= "" then
            -- Batch-scan the entire parent family ONCE using 24-thread C++ `scan_ports` with
            -- `include_features_text = true` (turns 90 sequential 9p round-trips into ONE parallel burst!).
            local familySeg = candRel:match("^([^/]+)/")
            local sys = gcpkg and gcpkg.sys
            if familySeg and index._register_scanned and sys and type(sys.scan_ports) == "function" then
                local familyDir = util.join(rItem.dir, familySeg)
                index._scanned_families = index._scanned_families or {}
                if not index._scanned_families[familyDir] and fs.isdir(familyDir) then
                    index._scanned_families[familyDir] = true
                    local scanned = sys.scan_ports({ familyDir }, { include_features_text = true }) or {}
                    for _, item in ipairs(scanned) do
                        item.id = familySeg .. "/" .. tostring(item.id or "")
                    end
                    index._register_scanned(rItem.dir, rItem.name, scanned, false)
                end
                local prefixed = (rItem.name == "plugins" or rItem.name == "sys-ports" or rItem.name == "ports")
                                 and (rItem.name .. "/" .. candRel) or candRel
                if index.by_id[prefixed] then return prefixed end
                if index.by_id[candRel] then return candRel end
                if index.aliases[candRel] and index.by_id[index.aliases[candRel]] then
                    return index.aliases[candRel]
                end
            end
            local candDir = util.join(rItem.dir, candRel)
            if fs.isdir(candDir) then
                local files = {}
                for _, fn in ipairs(fs.listdir(candDir) or {}) do files[fn] = true end
                local hasFeat = (files["features.yaml"] == true)
                local hasBuild = (files["build.lua"] == true)
                if hasFeat or hasBuild then
                    local doc = hasFeat and features.load(candDir) or nil
                    local canonId = (doc and doc.port and doc.port ~= "") and tostring(doc.port)
                                    or ((rItem.name == "plugins" or rItem.name == "sys-ports" or rItem.name == "ports")
                                        and (rItem.name .. "/" .. candRel) or candRel)
                    if not index.by_id[canonId] then
                        local entry = setmetatable({
                            id = canonId,
                            rel_id = candRel,
                            dir = candDir,
                            root = rItem.dir,
                            root_name = rItem.name,
                            doc = doc,
                            quick_version = doc and doc.version or nil,
                            quick_description = doc and doc.description or nil,
                            has_build = hasBuild,
                            has_features = hasFeat,
                            has_plugin = (files["plugin.lua"] == true),
                            has_use = (files["use.lua"] == true),
                            has_run = (files["run.lua"] == true),
                        }, LazyEntryMT)
                        index.by_id[canonId] = entry
                        if canonId ~= candRel and not index.aliases[candRel] then
                            index.aliases[candRel] = canonId
                        end
                        if doc and type(doc.provides) == "table" then
                            for _, prov in ipairs(doc.provides) do
                                local list = index.by_cap[prov.cap]
                                if not list then list = {}; index.by_cap[prov.cap] = list end
                                list[#list + 1] = { port_id = canonId, provides_entry = prov, doc = doc, entry = entry }
                            end
                        end
                    end
                    return canonId
                end
            end
        end
    end
    return nil
end

function M.resolve_id(index, rawId)
    local id = tostring(rawId or "")
    if index.by_id[id] then return id end
    if index.aliases[id] and index.by_id[index.aliases[id]] then
        return index.aliases[id]
    end
    -- Try prefixing standard 3 roots if caller passed unprefixed ID.
    for _, pfx in ipairs({ "ports/", "sys-ports/", "plugins/" }) do
        if index.by_id[pfx .. id] then return pfx .. id end
    end
    -- §7.0.5 O(1) direct sub-atom probe before any full-tree scan!
    local direct = probe_direct_local_port(index, id)
    if direct then return direct end
    if index.aliases[id] then
        local directAlias = probe_direct_local_port(index, index.aliases[id])
        if directAlias then return directAlias end
    end
    return nil
end

-------------------------------------------------------------------------------
-- 1b. Pure Microkernel Fuzzy Search & Typo-Tolerant Suggestion Engine
-------------------------------------------------------------------------------
local function split_segments(s)
    local segs = {}
    for seg in tostring(s or ""):lower():gmatch("[%w]+") do
        segs[#segs + 1] = seg
    end
    return segs
end

-- Bounded Levenshtein edit distance (returns maxDist + 1 early when exceeded).
local function edit_distance_bounded(a, b, maxDist)
    local la, lb = #a, #b
    if math.abs(la - lb) > maxDist then return maxDist + 1 end
    if a == b then return 0 end
    if la == 0 then return lb end
    if lb == 0 then return la end
    local prev = {}
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        local curr = { [0] = i }
        local rowMin = i
        local ca = a:byte(i)
        for j = 1, lb do
            local cost = (ca == b:byte(j)) and 0 or 1
            local del = prev[j] + 1
            local ins = curr[j - 1] + 1
            local sub = prev[j - 1] + cost
            local v = del < ins and del or ins
            if sub < v then v = sub end
            curr[j] = v
            if v < rowMin then rowMin = v end
        end
        if rowMin > maxDist then return maxDist + 1 end
        prev = curr
    end
    return prev[lb]
end

-- Ordered subsequence fuzzy score (e.g. `ffavc` -> `ffmpeg/avcodec`, `ltbl` -> `llvm-tblgen`).
local function subseq_score(tok, text)
    local lt, lx = #tok, #text
    if lt == 0 or lt > lx then return 0 end
    local ti = 1
    local consec = 0
    local bonus = 0
    local firstPos = nil
    local lastPos = nil
    for xi = 1, lx do
        if text:byte(xi) == tok:byte(ti) then
            if not firstPos then firstPos = xi end
            if lastPos and xi == lastPos + 1 then
                consec = consec + 1
                bonus = bonus + 12 * consec
            else
                consec = 0
            end
            if xi == 1 then
                bonus = bonus + 25
            else
                local prevC = text:byte(xi - 1)
                -- Word boundary after `/`, `-`, `_`, `.`, `:`
                if prevC == 47 or prevC == 45 or prevC == 95 or prevC == 46 or prevC == 58 then
                    bonus = bonus + 22
                end
            end
            lastPos = xi
            ti = ti + 1
            if ti > lt then break end
        end
    end
    if ti <= lt then return 0 end
    local span = (lastPos - firstPos + 1)
    local density = math.floor((lt * 100) / math.max(span, 1))
    local score = 180 + math.min(140, bonus) + math.floor(density * 0.8) - math.min(60, math.floor((lx - lt) * 0.5))
    return score > 80 and score or 80
end

-- Score a single lowercase query token against a candidate string.
function M.fuzzy_score_token(tok, candidate, allowSubseq, allowEdit)
    if not tok or tok == "" or not candidate or candidate == "" then return 0 end
    local t = tok:lower()
    local c = candidate:lower()
    if c == t then return 1000 end

    local best = 0
    -- Prefix match on full string
    if c:sub(1, #t) == t then
        best = math.max(best, 760 - math.min(80, #c - #t))
    end
    -- Segment exact / prefix / typo match
    local segs = split_segments(c)
    for idx, seg in ipairs(segs) do
        local leafBonus = (idx == #segs) and 25 or 0
        if seg == t then
            best = math.max(best, 860 + leafBonus)
        elseif seg:sub(1, #t) == t then
            best = math.max(best, 710 + leafBonus - math.min(60, #seg - #t))
        elseif allowEdit and #t >= 3 and #seg >= 3 then
            local maxD = (#t >= 6) and 2 or 1
            local d = edit_distance_bounded(t, seg, maxD)
            if d <= maxD then
                local edScore = (d == 1 and 340 or 210) + leafBonus - math.min(30, math.abs(#seg - #t) * 5)
                best = math.max(best, edScore)
            end
        end
    end
    -- Contiguous substring match
    local pos = c:find(t, 1, true)
    if pos then
        local boundaryBonus = (pos == 1 or c:sub(pos - 1, pos - 1):match("[/%-_.:]")) and 45 or 0
        local subScore = 520 + boundaryBonus - math.min(80, pos * 2) - math.min(60, math.floor((#c - #t) * 0.4))
        best = math.max(best, subScore)
    end
    -- Ordered subsequence fuzzy match (only when token has >= 2 chars)
    if allowSubseq and #t >= 2 then
        local sq = subseq_score(t, c)
        if sq > best then best = sq end
    end
    return best
end

-- Multi-token fuzzy search over `index`.
-- Options: `{ root = "ports"|"sys-ports"|"plugins", limit = 30, min_score = 100 }`
function M.search(index, query, opts)
    M.ensure_full_index(index)
    opts = opts or {}
    local rawQ = util.trim(tostring(query or ""))
    local tokens = {}
    for tok in rawQ:lower():gmatch("%S+") do
        tokens[#tokens + 1] = tok
    end

    -- Build reverse alias map: canonicalId -> list of aliases
    local revAliases = {}
    for alias, cid in pairs(index.aliases or {}) do
        local list = revAliases[cid]
        if not list then list = {}; revAliases[cid] = list end
        list[#list + 1] = alias
    end
    for _, list in pairs(revAliases) do table.sort(list) end

    local rootFilter = opts.root and util.trim(tostring(opts.root)) or nil
    local minScore = tonumber(opts.min_score) or 100
    local results = {}

    for _, id in ipairs(util.keys(index.by_id)) do
        local e = index.by_id[id]
        if not rootFilter or rootFilter == "" or e.root_name == rootFilter then
            local doc = rawget(e, "doc")
            local rmeta = e.registry and e.registry.meta or nil
            local desc = (doc and doc.description) and tostring(doc.description)
                         or (e.quick_description and tostring(e.quick_description))
                         or (rmeta and rmeta.description and tostring(rmeta.description) or "")
            local ver = (doc and doc.version) and tostring(doc.version)
                        or (e.quick_version and tostring(e.quick_version))
                        or (e.remote_version or (rmeta and rmeta.version and tostring(rmeta.version)) or "?")
            local provides = {}
            local provSrc = (doc and type(doc.provides) == "table") and doc.provides or e.remote_provides
            if type(provSrc) == "table" then
                for _, p in ipairs(provSrc) do
                    if p.cap then provides[#provides + 1] = p.cap end
                end
            end
            local entryAliases = revAliases[id] or {}

            if #tokens == 0 then
                results[#results + 1] = {
                    id = id,
                    rel_id = e.rel_id,
                    root_name = e.root_name,
                    version = ver,
                    description = desc,
                    aliases = entryAliases,
                    provides = provides,
                    score = 1,
                }
            else
                local totalScore = 0
                local allMatched = true
                local leaf = util.basename(e.rel_id or id)
                for _, tok in ipairs(tokens) do
                    local bestTok = 0
                    -- 1. Canonical ID & rel_id & leaf
                    bestTok = math.max(bestTok, M.fuzzy_score_token(tok, id, true, true))
                    if e.rel_id and e.rel_id ~= id then
                        bestTok = math.max(bestTok, M.fuzzy_score_token(tok, e.rel_id, true, true))
                    end
                    if leaf and leaf ~= "" then
                        bestTok = math.max(bestTok, M.fuzzy_score_token(tok, leaf, true, true))
                    end
                    -- 2. Short aliases
                    for _, al in ipairs(entryAliases) do
                        local s = math.floor(M.fuzzy_score_token(tok, al, true, true) * 0.96)
                        if s > bestTok then bestTok = s end
                    end
                    -- 3. Provides capabilities (`@http`, `@store:ssh`, ...)
                    for _, cap in ipairs(provides) do
                        local s = math.floor(M.fuzzy_score_token(tok, cap, true, false) * 0.92)
                        if s > bestTok then bestTok = s end
                    end
                    -- 4. Description (substring/prefix/exact only — no noisy subsequence)
                    if desc ~= "" then
                        local s = math.floor(M.fuzzy_score_token(tok, desc, false, false) * 0.55)
                        if s > bestTok then bestTok = s end
                    end
                    if bestTok < minScore then
                        allMatched = false
                        break
                    end
                    totalScore = totalScore + bestTok
                end

                if allMatched then
                    -- Bonus if full query matches id/rel_id directly
                    local fullBonus = (#tokens > 1) and math.floor(M.fuzzy_score_token(rawQ, id, false, false) * 0.25) or 0
                    results[#results + 1] = {
                        id = id,
                        rel_id = e.rel_id,
                        root_name = e.root_name,
                        version = ver,
                        description = desc,
                        aliases = entryAliases,
                        provides = provides,
                        score = math.floor(totalScore / #tokens) + fullBonus,
                    }
                end
            end
        end
    end

    table.sort(results, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if #a.id ~= #b.id then return #a.id < #b.id end
        return a.id < b.id
    end)

    local limit = tonumber(opts.limit)
    if limit and limit > 0 and #results > limit then
        local trimmed = {}
        for i = 1, limit do trimmed[i] = results[i] end
        return trimmed
    end
    return results
end

-- Pure microkernel functional index search across ports' `features.yaml` `examples:` metadata.
-- Options: `{ root = "...", port = "prefix", tag = "t1,t2", missing = bool, limit = N, min_score = 100 }`
function M.search_examples(index, query, opts)
    M.ensure_full_index(index, true)
    opts = opts or {}
    local rawQ = util.trim(tostring(query or ""))
    local tokens = {}
    for tok in rawQ:lower():gmatch("%S+") do
        tokens[#tokens + 1] = tok
    end
    local rootFilter = opts.root and util.trim(tostring(opts.root)) or nil
    local portFilter = opts.port and util.trim(tostring(opts.port)):lower() or nil
    local tagFilters = {}
    if type(opts.tag) == "string" and util.trim(opts.tag) ~= "" then
        for t in opts.tag:lower():gmatch("[^,%s]+") do
            tagFilters[#tagFilters + 1] = t
        end
    elseif type(opts.tags) == "table" then
        for _, rawT in ipairs(opts.tags) do
            for t in tostring(rawT or ""):lower():gmatch("[^,%s]+") do
                tagFilters[#tagFilters + 1] = t
            end
        end
    end
    local minScore = tonumber(opts.min_score) or 100

    local function port_matches(id, e)
        if rootFilter and rootFilter ~= "" and e.root_name ~= rootFilter then
            return false
        end
        if portFilter and portFilter ~= "" then
            local lid = id:lower()
            local lrel = tostring(e.rel_id or ""):lower()
            if not (lid == portFilter or util.startswith(lid, portFilter .. "/") or util.startswith(lid, portFilter)
                    or lrel == portFilter or util.startswith(lrel, portFilter .. "/") or util.startswith(lrel, portFilter)) then
                return false
            end
        end
        return true
    end

    if opts.missing == true then
        local missingRows = {}
        for _, id in ipairs(util.keys(index.by_id)) do
            local e = index.by_id[id]
            if port_matches(id, e) then
                local doc = M.ensure_entry_doc(e, opts)
                local exList = (doc and type(doc.examples) == "table") and doc.examples or {}
                local noReason = (doc and type(doc.no_example_reason) == "string" and doc.no_example_reason ~= "")
                                 and doc.no_example_reason or nil
                if #exList == 0 and not noReason then
                    missingRows[#missingRows + 1] = {
                        port_id = id,
                        root_name = e.root_name,
                        port_dir = e.dir,
                        description = (doc and doc.description) or e.quick_description or "",
                    }
                end
            end
        end
        local limit = tonumber(opts.limit)
        if limit and limit > 0 and #missingRows > limit then
            local trimmed = {}
            for i = 1, limit do trimmed[i] = missingRows[i] end
            missingRows = trimmed
        end
        return missingRows
    end

    local results = {}
    for _, id in ipairs(util.keys(index.by_id)) do
        local e = index.by_id[id]
        if port_matches(id, e) then
            local doc = M.ensure_entry_doc(e, opts)
            local exList = (doc and type(doc.examples) == "table") and doc.examples or {}
            for _, ex in ipairs(exList) do
                local tagOk = true
                if #tagFilters > 0 then
                    local exTagsLow = {}
                    for _, t in ipairs(ex.tags or {}) do exTagsLow[#exTagsLow + 1] = t:lower() end
                    for _, want in ipairs(tagFilters) do
                        local found = false
                        for _, have in ipairs(exTagsLow) do
                            if have == want or util.startswith(have, want) or have:find(want, 1, true) then
                                found = true; break
                            end
                        end
                        if not found then tagOk = false; break end
                    end
                end
                if tagOk then
                    local fullPath = (e.dir and ex.path ~= "") and util.join(e.dir, ex.path) or ex.path
                    if #tokens == 0 then
                        results[#results + 1] = {
                            port_id = id,
                            root_name = e.root_name,
                            port_dir = e.dir,
                            id = ex.id,
                            path = ex.path,
                            full_path = fullPath,
                            title = ex.title,
                            description = ex.description,
                            use_cases = ex.use_cases or {},
                            implementation = ex.implementation or "",
                            tags = ex.tags or {},
                            uses = ex.uses or {},
                            min_loc = ex.min_loc,
                            score = 1,
                        }
                    else
                        local totalScore = 0
                        local allMatched = true
                        for _, tok in ipairs(tokens) do
                            local bestTok = 0
                            if ex.title ~= "" then
                                bestTok = math.max(bestTok, M.fuzzy_score_token(tok, ex.title, false, true))
                            end
                            if ex.id ~= "" then
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, ex.id, true, true) * 0.95))
                            end
                            for _, t in ipairs(ex.tags or {}) do
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, t, false, true) * 0.98))
                            end
                            if ex.description ~= "" then
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, ex.description, false, false) * 0.90))
                            end
                            for _, uc in ipairs(ex.use_cases or {}) do
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, uc, false, false) * 0.88))
                            end
                            if ex.implementation and ex.implementation ~= "" then
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, ex.implementation, false, false) * 0.82))
                            end
                            bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, id, false, false) * 0.75))
                            for _, u in ipairs(ex.uses or {}) do
                                bestTok = math.max(bestTok, math.floor(M.fuzzy_score_token(tok, u, false, false) * 0.72))
                            end
                            if bestTok < minScore then
                                allMatched = false
                                break
                            end
                            totalScore = totalScore + bestTok
                        end
                        if allMatched then
                            results[#results + 1] = {
                                port_id = id,
                                root_name = e.root_name,
                                port_dir = e.dir,
                                id = ex.id,
                                path = ex.path,
                                full_path = fullPath,
                                title = ex.title,
                                description = ex.description,
                                use_cases = ex.use_cases or {},
                                implementation = ex.implementation or "",
                                tags = ex.tags or {},
                                uses = ex.uses or {},
                                min_loc = ex.min_loc,
                                score = math.floor(totalScore / #tokens),
                            }
                        end
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.port_id ~= b.port_id then return a.port_id < b.port_id end
        return a.id < b.id
    end)

    local limit = tonumber(opts.limit)
    if limit and limit > 0 and #results > limit then
        local trimmed = {}
        for i = 1, limit do trimmed[i] = results[i] end
        return trimmed
    end
    return results
end

-- Return up to `limit` fuzzy port ID suggestions for "Did you mean?" diagnostics.
function M.suggest(index, rawQuery, limit)
    local hits = M.search(index, rawQuery, { limit = limit or 5, min_score = 140 })
    local out = {}
    for _, h in ipairs(hits) do out[#out + 1] = h.id end
    return out
end

-------------------------------------------------------------------------------
-- 2. 6-Level `@capability{traits}` Resolution + `provider_stack` (Mechanism 4)
-------------------------------------------------------------------------------
-- Priority order (highest -> lowest):
--   1. Current node's own `provider_overrides` (`self` / `build_context` / `bootstrap_subtree`)
--   2. Active DFS `provider_stack` bootstrap frame (breaks transitive self-hosting cycles!)
--   3. CLI `--provider @cap=<port>`
--   4. Project `gcpkg.yaml` `providers:`
--   5. Store `config.yaml` `providers:`
--   6. Default matching candidate whose `install_when`/`when`/`host_when` & `provides[].when` & `traits` match
local function eval_when_state(whenTbl, facts, allowPending)
    if allowPending then
        return features.eval_when_3val(whenTbl, facts)
    end
    return features.eval_when(whenTbl, facts) and "true" or "false"
end

local function combine_3val(a, b)
    if a == "false" or b == "false" then return "false" end
    if a == "unknown" or b == "unknown" then return "unknown" end
    return "true"
end

local function lookup_scoped_override(ctx, cap)
    if ctx.node_overrides and ctx.node_overrides[cap] then
        local e = ctx.node_overrides[cap]
        return type(e) == "table" and e.provider or e
    end
    for i = #(ctx.build_context_overrides or {}), 1, -1 do
        local frame = ctx.build_context_overrides[i]
        if frame[cap] then
            local e = frame[cap]
            return type(e) == "table" and e.provider or e
        end
    end
    for i = #(ctx.bootstrap_subtree_overrides or {}), 1, -1 do
        local frame = ctx.bootstrap_subtree_overrides[i]
        if frame[cap] then
            local e = frame[cap]
            return type(e) == "table" and e.provider or e
        end
    end
    return nil
end

local function resolve_capability(index, depSpec, ctx)
    local cap = depSpec.id
    local req = { cap = cap, traits = depSpec.traits or {} }
    local targetFacts = ctx.target_facts or {}
    local hostFacts = ctx.host_facts or {}
    local allowPending = (ctx.allow_pending_facts == true)
    local excluded = ctx.excluded_candidates or {}

    local function check_candidate(portId)
        if not portId or portId == "" then return nil end
        local parsed = features.parse_dep_spec(portId)
        local resolved = M.resolve_id(index, parsed.id)
        if not resolved then
            error("E_CAPABILITY_UNRESOLVED: provider '" .. tostring(portId) .. "' for capability '"
                  .. cap .. "' does not exist in configured --ports roots")
        end
        if excluded[resolved .. "@" .. tostring(parsed.mode or "")] then
            return nil
        end
        local entry = index.by_id[resolved]
        local doc = M.ensure_entry_doc(entry)
        if doc then
            local sInst = eval_when_state(doc.install_when, targetFacts, allowPending)
            local sWhen = eval_when_state(doc.when, targetFacts, allowPending)
            local sHost = eval_when_state(doc.host_when, hostFacts, allowPending)
            local sAll = combine_3val(combine_3val(sInst, sWhen), sHost)
            if sAll == "false" then
                return nil
            end
            for _, prov in ipairs(doc.provides or {}) do
                if features.capability_satisfies(prov, req) then
                    local sProv = eval_when_state(prov.when, targetFacts, allowPending)
                    if sProv ~= "false" then
                        if prov.output and not parsed.output then
                            parsed.output = prov.output
                        end
                        return resolved, parsed, combine_3val(sAll, sProv)
                    end
                end
            end
            -- Explicit override may point directly to a port whose mode/traits match.
            return resolved, parsed, sAll
        end
        return resolved, parsed, "true"
    end

    -- Priority 1: Node / build_context / bootstrap_subtree `provider_overrides`
    local scopedOv = lookup_scoped_override(ctx, cap)
    if scopedOv then
        local r, p, st = check_candidate(scopedOv)
        if r then return r, p, st end
    end
    -- Priority 2: Active DFS `provider_stack` frames (topmost frame wins)
    for i = #(ctx.provider_stack or {}), 1, -1 do
        local frame = ctx.provider_stack[i]
        if frame[cap] then
            local targetSpec = frame[cap]
            local bootDepOv = nil
            if type(targetSpec) == "table" then
                bootDepOv = targetSpec.dep_overrides
                targetSpec = targetSpec.provider
            end
            local r, p, st = check_candidate(targetSpec)
            if r then
                if type(bootDepOv) == "table" and next(bootDepOv) ~= nil then
                    p = util.merge(p or {}, { _bootstrap_dep_overrides = util.deepcopy(bootDepOv) })
                end
                return r, p, st
            end
        end
    end
    -- Priority 3: CLI `--provider`
    if ctx.cli_providers and ctx.cli_providers[cap] then
        local r, p, st = check_candidate(ctx.cli_providers[cap])
        if r then return r, p, st end
    end
    -- Priority 4: Project `gcpkg.yaml` `providers:`
    if ctx.project_providers and ctx.project_providers[cap] then
        local r, p, st = check_candidate(ctx.project_providers[cap])
        if r then return r, p, st end
    end
    -- Priority 5: Store `config.yaml` `providers:`
    if ctx.store_providers and ctx.store_providers[cap] then
        local r, p, st = check_candidate(ctx.store_providers[cap])
        if r then return r, p, st end
    end
    -- Priority 6: Unique/deterministic default provider matching `install_when`/`when`/`host_when` & `provides[].when` & `traits`
    local matches = {}
    for _, cand in ipairs(index.by_cap[cap] or {}) do
        if not excluded[cand.port_id .. "@"] then
            local doc = cand.doc or (cand.entry and M.ensure_entry_doc(cand.entry)) or (index.by_id[cand.port_id] and M.ensure_entry_doc(index.by_id[cand.port_id]))
            cand.doc = doc
            if features.capability_satisfies(cand.provides_entry, req) then
                local sInst = eval_when_state(doc and doc.install_when, targetFacts, allowPending)
                local sWhen = eval_when_state(doc and doc.when, targetFacts, allowPending)
                local sHost = eval_when_state(doc and doc.host_when, hostFacts, allowPending)
                local sProv = eval_when_state(cand.provides_entry and cand.provides_entry.when, targetFacts, allowPending)
                local sAll = combine_3val(combine_3val(sInst, sWhen), combine_3val(sHost, sProv))
                if sAll ~= "false" then
                    local extra = nil
                    if cand.provides_entry and cand.provides_entry.output then
                        extra = { output = cand.provides_entry.output }
                    end
                    matches[#matches + 1] = { port_id = cand.port_id, extra = extra, state = sAll }
                end
            end
        end
    end
    if #matches == 1 then
        return matches[1].port_id, matches[1].extra, matches[1].state
    elseif #matches > 1 then
        -- Prefer candidate marked `default_provider: true` if exactly one exists.
        local defs = {}
        for _, m in ipairs(matches) do
            local d = M.ensure_entry_doc(index.by_id[m.port_id])
            if d and d.raw and d.raw.default_provider == true then
                defs[#defs + 1] = m
            end
        end
        if #defs == 1 then return defs[1].port_id, defs[1].extra, defs[1].state end
        -- When backtracking with excluded candidates, allow deterministic stage0 fallback if unique.
        if next(excluded) ~= nil then
            local s0 = {}
            for _, m in ipairs(matches) do
                local d = M.ensure_entry_doc(index.by_id[m.port_id])
                if d and d.raw and d.raw.stage0 == true then s0[#s0 + 1] = m end
            end
            if #s0 >= 1 then return s0[1].port_id, s0[1].extra, s0[1].state end
            return matches[1].port_id, matches[1].extra, matches[1].state
        end
        local names = {}
        for _, m in ipairs(matches) do names[#names + 1] = m.port_id end
        error("E_CAPABILITY_UNRESOLVED: capability '" .. depSpec.raw
              .. "' has multiple matching providers (" .. table.concat(names, ", ")
              .. "); select one via --provider " .. cap .. "=<port>")
    end
    if next(excluded) ~= nil then
        error("E_BOOTSTRAP_UNSAT: no acyclic bootstrap provider satisfies capability '" .. depSpec.raw .. "'")
    end
    error("E_CAPABILITY_UNRESOLVED: no provider found in --ports for capability '" .. depSpec.raw .. "'")
end

-- Hash ONLY files belonging to a single port directory `dir` (strictly skipping
-- child sub-port subdirectories containing `features.yaml`, plus `examples/` and `test/`),
-- plus shared family files (`_common.lua`, `platform_macros.yaml`, `facts.yaml`) cached in `sharedCache`.
local PORT_HASH_OPTS = {
    skip_top_dirs = { "examples", "test" },
    stop_subdir_marker = "features.yaml",
}
local FAMILY_SHARED_FILES = { "_common.lua", "atoms.yaml", "platform_macros.yaml", "facts.yaml" }

local function resolve_shared_dir(dir, familyDir)
    if familyDir and familyDir ~= dir then
        return familyDir
    end
    if dir and dir ~= "" then
        local parent = util.dirname(dir)
        if parent and parent ~= "" and parent ~= dir and fs.isfile(util.join(parent, "_common.lua")) then
            return parent
        end
    end
    return ""
end

function M.hash_port_dirs_batch(items)
    local sys = gcpkg and gcpkg.sys
    if sys and type(sys.hash_dir_trees) == "function" and type(items) == "table" and #items > 0 then
        local req = {}
        for i, it in ipairs(items) do
            req[i] = {
                dir = it.dir or "",
                extra_dir = resolve_shared_dir(it.dir, it.family_dir),
                extra_prefix = "__family/",
                extra_files = FAMILY_SHARED_FILES,
            }
        end
        return sys.hash_dir_trees(req, PORT_HASH_OPTS) or {}
    end
    local out = {}
    local sharedCache = {}
    for i, it in ipairs(items or {}) do
        out[i] = M.hash_port_dir(it.dir, it.family_dir, sharedCache)
    end
    return out
end

function M.hash_port_dir(dir, familyDir, sharedCache)
    local sharedDir = resolve_shared_dir(dir, familyDir)
    local sys = gcpkg and gcpkg.sys
    if sys and type(sys.hash_dir_trees) == "function" then
        local res = sys.hash_dir_trees({ {
            dir = dir or "",
            extra_dir = sharedDir,
            extra_prefix = "__family/",
            extra_files = FAMILY_SHARED_FILES,
        } }, PORT_HASH_OPTS)
        if type(res) == "table" and type(res[1]) == "string" then
            return res[1]
        end
    end
    local parts = {}
    local function walk_single(curDir, relPrefix)
        local entries = fs.listdir(curDir) or {}
        table.sort(entries)
        for _, name in ipairs(entries) do
            if not (relPrefix == "" and (name == "examples" or name == "test")) then
                local full = util.join(curDir, name)
                local rel = (relPrefix == "") and name or (relPrefix .. "/" .. name)
                if fs.isdir(full) then
                    -- Separate child sub-port (has its own `features.yaml`): NEVER recurse into it!
                    if not fs.isfile(util.join(full, "features.yaml")) then
                        walk_single(full, rel)
                    end
                else
                    parts[#parts + 1] = rel .. ":" .. (fs.sha256_file(full) or "")
                end
            end
        end
    end
    if dir and fs.isdir(dir) then
        walk_single(dir, "")
    end
    if sharedDir ~= "" then
        for _, shared in ipairs({ "_common.lua", "platform_macros.yaml", "facts.yaml" }) do
            local sp = util.join(sharedDir, shared)
            local h
            if sharedCache and sharedCache[sp] ~= nil then
                h = sharedCache[sp]
            else
                h = fs.isfile(sp) and (fs.sha256_file(sp) or "") or false
                if sharedCache then sharedCache[sp] = h end
            end
            if h then
                parts[#parts + 1] = "__family/" .. shared .. ":" .. h
            end
        end
    end
    return util.short_hash(table.concat(parts, "\n"), 16)
end

-------------------------------------------------------------------------------
-- 3. 4-Tuple DAG Planner (`graph.plan`)
-------------------------------------------------------------------------------
function M.node_id(portId, resolvedVer, modeFeatHash, profileId)
    return tostring(portId) .. "@" .. tostring(resolvedVer or "0")
           .. "#" .. tostring(modeFeatHash or "0") .. "/" .. tostring(profileId or "host")
end

-- Plan a complete 4-tuple topological installation DAG from `requests`.
-- `requests`: list of dep specs (strings or tables)
-- `opts`: {
--   host_profile_id, target_profile_id,
--   host_facts, target_facts,
--   cli_providers, project_providers, store_providers,
--   overrides (project options.<port>),
--   strict_behavior_lua (default true),
-- }
function M.plan(index, requests, opts)
    opts = opts or {}
    local hostProfileId = opts.host_profile_id or "host"
    local targetProfileId = opts.target_profile_id or hostProfileId
    local hostFacts = opts.host_facts or {}
    local targetFacts = opts.target_facts or hostFacts
    local overrides = opts.overrides or {}
    local strictLua = (opts.strict_behavior_lua ~= false)
    local allowPendingFacts = (opts.allow_pending_facts == true)
    local solverLimit = tonumber(opts.solver_limit) or 8192
    local solverSteps = 0

    local nodes = {}         -- nodeId -> node record
    local visiting = {}      -- nodeId -> true (active DFS stack for exact cycle detection)
    local visited = {}       -- nodeId -> true
    local order = {}         -- post-order topological list of node records
    local providerStack = {} -- Nix-style DFS stack frames for transitive bootstrap breaking
    local buildContextOverrides = {}    -- `provider_overrides` with `scope: build_context`
    local bootstrapSubtreeOverrides = {} -- `provider_overrides` with `scope: bootstrap_subtree`
    local rootOverrides = opts._root_overrides or {}
    local currentRootIdx = 0

    -- Pre-load installed store manifests & accepted BootstrapRoots once when `opts.store` is provided.
    local storeManifests = nil
    local storeManifestsByName = nil
    local verifiedClosureMemo = {}
    local busMod = nil
    local currentHostId = nil
    local storeBootstrapRoots = opts.store_bootstrap_roots or nil
    if opts.store then
        local storeMod = require("gcpkg.store")
        busMod = require("gcpkg.bus")
        storeManifests = opts._all_manifests or storeMod.all_manifests(opts.store)
        if storeManifests and next(storeManifests) ~= nil then
            storeManifestsByName = {}
            for _, k in ipairs(util.keys(storeManifests)) do
                local m = storeManifests[k]
                if m and m.name and m.install_state ~= "retired" then
                    local bucket = storeManifestsByName[m.name]
                    if not bucket then bucket = {}; storeManifestsByName[m.name] = bucket end
                    bucket[#bucket + 1] = k
                end
            end
        end
        currentHostId = storeMod.host_id()
        if not storeBootstrapRoots then
            local configMod = require("gcpkg.config")
            storeBootstrapRoots = configMod.read_bootstrap_roots(opts.store)
        end
    end
    storeBootstrapRoots = storeBootstrapRoots or {}

    local function family_root_dir(entry)
        if not entry or not entry.dir then return nil end
        local d = entry.dir
        local rel = tostring(entry.rel_id or "")
        local depth = 0
        for _ in rel:gmatch("/") do depth = depth + 1 end
        for _ = 1, depth do d = util.dirname(d) end
        return d
    end

    local portHashCache = {}
    local familyHashCache = {}
    -- Pre-hash all already-indexed local ports that have installed store manifests in ONE 16-thread C++ batch!
    if storeManifestsByName and not opts.force then
        local batchItems = {}
        local batchDirs = {}
        local seenDir = {}
        for pname in pairs(storeManifestsByName) do
            local e = index.by_id[pname]
            if e and e.dir and not e.remote and not seenDir[e.dir] then
                seenDir[e.dir] = true
                batchDirs[#batchDirs + 1] = e.dir
                batchItems[#batchItems + 1] = { dir = e.dir, family_dir = family_root_dir(e) }
            end
        end
        if #batchItems >= 4 then
            local hashes = M.hash_port_dirs_batch(batchItems)
            for i, d in ipairs(batchDirs) do
                if hashes[i] then portHashCache[d] = hashes[i] end
            end
        end
    end
    local function quick_port_hash(entry)
        if not entry or not entry.dir or entry.remote then return nil end
        local dir = entry.dir
        if portHashCache[dir] ~= nil then
            return portHashCache[dir]
        end
        local h = M.hash_port_dir(dir, family_root_dir(entry), familyHashCache)
        portHashCache[dir] = h
        return h
    end

    local function same_string_list(a, b)
        a = a or {}; b = b or {}
        if #a ~= #b then return false end
        local sa, sb = util.sorted_list(a), util.sorted_list(b)
        for i = 1, #sa do if sa[i] ~= sb[i] then return false end end
        return true
    end

    -- Canonical deterministic serialization of ANY arbitrary override table so EVERY
    -- distinguishable setting (`build_type`, `cflags`, `ext_root`, `ext_bin`, `vars`,
    -- `probe`, `args`, `defines`, custom options, etc.) produces a distinct coexisting slot!
    local function canonical_value(v)
        local tv = type(v)
        if tv == "table" then
            local parts = {}
            local keys = util.keys(v)
            for _, k in ipairs(keys) do
                parts[#parts + 1] = tostring(k) .. "=" .. canonical_value(v[k])
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
        return tostring(v)
    end

    local function canonical_override_sig(ov)
        if type(ov) ~= "table" or next(ov) == nil then return "" end
        local filtered = {}
        for k, v in pairs(ov) do
            -- Structural fields already captured directly in `(version, mode, features, args, defines)`
            if k ~= "version" and k ~= "mode" and k ~= "features"
               and k ~= "args" and k ~= "defines"
               and k ~= "add_dependencies" and k ~= "remove_dependencies" then
                filtered[tostring(k)] = v
            end
        end
        if next(filtered) == nil then return "" end
        return util.short_hash(canonical_value(filtered), 12)
    end

    local function find_fresh_installed_manifest(entry, resolvedId, effVer, verReq, solved, effArgs, effDefines, ovSig, currentProfileId, runtimeDepNodes, consumeDepNodes, reqOutput)
        if not storeManifestsByName or opts.force or not entry or entry.remote then return nil end
        local candKeys = storeManifestsByName[resolvedId]
        if not candKeys or #candKeys == 0 then return nil end
        local wantOut = reqOutput or "default"
        local pHash = nil
        for _, k in ipairs(candKeys) do
            local m = storeManifests[k]
            local mOut = m and (m.output_name or "default") or "default"
            if m and m.install_state ~= "retired"
               and m.name == resolvedId
               and mOut == wantOut
               and tostring(m.version or "") == tostring(effVer)
               and tostring(m.mode or "") == tostring(solved.mode)
               and tostring(m.profile_id or "") == tostring(currentProfileId)
               and same_string_list(m.features or {}, solved.active_list or {})
               and same_string_list(m.args or {}, effArgs or {})
               and same_string_list(m.defines or {}, effDefines or {})
               and tostring(m.override_sig or "") == tostring(ovSig or "") then
                if pHash == nil then pHash = quick_port_hash(entry) or false end
                if pHash and tostring(m.content_hash or "") == pHash
                   and busMod.verify_runtime_closure(storeManifests, k, verifiedClosureMemo) then
                -- Verify machine identity, liveness, and actual_version constraint for host-bound system manifests.
                local alive = true
                if m.scope == "system" then
                    if currentHostId and m.host_id and m.host_id ~= "" and m.host_id ~= currentHostId then
                        alive = false
                    end
                    if alive and verReq and verReq ~= "" and verReq ~= "*" then
                        local actual = m.actual_version or m.version
                        if actual and not version.satisfies(actual, verReq, entry.doc and entry.doc.version_scheme) then
                            alive = false
                        end
                    end
                    if alive then
                        for _, lp in ipairs(m.liveness_paths or {}) do
                            if not fs.exists(lp) then alive = false; break end
                        end
                    end
                end
                -- Verify every planned runtime_dep and consume_dep matches this manifest's recorded deps!
                if alive then
                    local mRtKeys = {}
                    for _, rk in ipairs(m.runtime_deps or {}) do mRtKeys[rk] = true end
                    local rtOk = true
                    for _, rNode in ipairs(runtimeDepNodes or {}) do
                        if rNode.reuse_manifest then
                            if not mRtKeys[rNode.reuse_manifest.key] then rtOk = false; break end
                        else
                            rtOk = false; break
                        end
                    end
                    if rtOk and consumeDepNodes and #consumeDepNodes > 0 then
                        local mConKeys = {}
                        for _, ck in ipairs(m.consume_deps or {}) do mConKeys[ck] = true end
                        for _, cNode in ipairs(consumeDepNodes) do
                            if cNode.reuse_manifest then
                                if not mConKeys[cNode.reuse_manifest.key] then rtOk = false; break end
                            else
                                rtOk = false; break
                            end
                        end
                    end
                    if rtOk then
                        -- `matches_derivation` guard (Round 3 P0-05):
                        -- Reject reuse if ANY currently installed non-transport build_dep changed on disk,
                        -- OR if current provider/mode policy selects a different port/mode for a direct
                        -- non-transport `build_dep` than what built `m`!
                        local bOk = true
                        local recordedBuildByName = {}
                        for _, bk in ipairs(m.build_deps or {}) do
                            local bm = storeManifests[bk]
                            if bm and bm.name then
                                recordedBuildByName[bm.name] = bm
                                if (bm.cache_impact or "build") ~= "transport" then
                                    local bEntry = index.by_id[bm.name]
                                    if bEntry and not bEntry.remote then
                                        local curBh = quick_port_hash(bEntry)
                                        if curBh and tostring(bm.content_hash or "") ~= curBh then
                                            bOk = false; break
                                        end
                                    end
                                end
                            end
                        end
                        if bOk and solved and solved.build_deps then
                            for _, bSpec in ipairs(solved.build_deps) do
                                local bid = nil
                                if bSpec.is_capability then
                                    local okC, cid = pcall(resolve_capability, index, bSpec, {
                                        target_facts = (bSpec.profile == "target") and targetFacts or hostFacts,
                                        host_facts = hostFacts,
                                        node_overrides = solved.provider_overrides,
                                        build_context_overrides = buildContextOverrides,
                                        bootstrap_subtree_overrides = bootstrapSubtreeOverrides,
                                        provider_stack = providerStack,
                                        cli_providers = opts.cli_providers,
                                        project_providers = opts.project_providers,
                                        store_providers = opts.store_providers,
                                        allow_pending_facts = allowPendingFacts,
                                    })
                                    if okC then bid = cid end
                                else
                                    bid = M.resolve_id(index, bSpec.id)
                                end
                                local bEntry = bid and index.by_id[bid] or nil
                                local bDoc = bEntry and M.ensure_entry_doc(bEntry, opts) or nil
                                local isTransport = (bDoc and bDoc.cache_impact == "transport")
                                if bid and not isTransport and next(recordedBuildByName) ~= nil then
                                    local rec = recordedBuildByName[bid]
                                    if not rec then
                                        -- A non-transport build dependency changed identity (e.g. switched compiler)!
                                        bOk = false; break
                                    end
                                    if bSpec.mode and bSpec.mode ~= "" and rec.mode ~= bSpec.mode then
                                        bOk = false; break
                                    end
                                end
                            end
                        end
                        if bOk then return m end
                    end
                end
                end
            end
        end
        return nil
    end

    local function catalog_versions(doc, resolvedId, profileId)
        local cat, storeVers = {}, {}
        if doc and doc.version then cat[#cat + 1] = tostring(doc.version) end
        if doc and type(doc.versions) == "table" then
            for _, v in ipairs(util.keys(doc.versions)) do cat[#cat + 1] = tostring(v) end
        end
        if storeManifests then
            for _, m in pairs(storeManifests) do
                if m.name == resolvedId and (not profileId or m.profile_id == profileId) and m.version then
                    storeVers[#storeVers + 1] = tostring(m.version)
                end
            end
        end
        return cat, storeVers
    end

    -- Microkernel-pure opaque version entry merge: NEVER names business keys
    -- (`source`, `url`, `sha256`, `git`, etc.). Any version-specific payload in
    -- `doc.versions[effVer]` is merged generically into a deep-copied `mode_def`.
    local function apply_version_entry_override(doc, solved, effVer)
        if not doc or not solved or not solved.mode_def then return end
        solved.mode_def = util.deepcopy(solved.mode_def)
        local md = solved.mode_def
        local vEntry = type(doc.versions) == "table" and doc.versions[effVer] or nil
        if type(vEntry) == "table" then
            for k, v in pairs(vEntry) do
                if type(v) == "table" and type(md[k]) == "table" then
                    md[k] = util.merge(md[k], util.deepcopy(v))
                else
                    md[k] = util.deepcopy(v)
                end
                if type(md.raw) == "table" then
                    md.raw[k] = util.deepcopy(md[k])
                end
            end
        end
    end

    local function has_opaque_version_template(tbl)
        if type(tbl) ~= "table" then return false end
        if tbl.dynamic_versions == true then return true end
        for k, v in pairs(tbl) do
            if type(k) == "string" and k:sub(-9) == "_template" and type(v) == "string" and v ~= "" then
                return true
            end
        end
        return false
    end

    local function has_buildable_version(doc, modeDef, ver)
        if not doc or not ver then return false end
        if tostring(doc.version or "") == tostring(ver) then return true end
        if type(doc.versions) == "table" and doc.versions[ver] ~= nil then return true end
        if has_opaque_version_template(modeDef and modeDef.raw) or has_opaque_version_template(doc.raw) then
            return (doc.version_range == nil or doc.version_range == "")
                   or version.satisfies(ver, doc.version_range, doc.version_scheme)
        end
        return false
    end

    local function is_same_port_mode(rawTarget, entryId, currentMode, entryDoc)
        if not rawTarget or rawTarget == "" then return false end
        local p = features.parse_dep_spec(rawTarget)
        local cid = M.resolve_id(index, p.id) or p.id
        if cid ~= entryId then return false end
        local targetMode = p.mode or (entryDoc and entryDoc.default_mode) or "default"
        return targetMode == currentMode
    end

    local function find_stage0_fallback(cap, entry, solved)
        local doc = entry and entry.doc
        local curMode = solved and solved.mode or (doc and doc.default_mode) or "default"
        -- Priority 1: mode-specific `stage0_fallback` (allows `X[mode=source]` -> `X[mode=external]`!)
        local mfb = solved and solved.mode_def and solved.mode_def.stage0_fallback or nil
        if type(mfb) == "table" and mfb[cap] then
            if not is_same_port_mode(mfb[cap], entry.id, curMode, doc) then return mfb[cap] end
        elseif type(mfb) == "string" and mfb ~= "" then
            if not is_same_port_mode(mfb, entry.id, curMode, doc) then return mfb end
        end
        -- Priority 2: port-level `stage0_fallback`
        if doc and type(doc.stage0_fallback) == "table" and doc.stage0_fallback[cap] then
            if not is_same_port_mode(doc.stage0_fallback[cap], entry.id, curMode, doc) then
                return doc.stage0_fallback[cap]
            end
        end
        if doc and type(doc.stage0_fallback) == "string" and doc.stage0_fallback ~= "" then
            if not is_same_port_mode(doc.stage0_fallback, entry.id, curMode, doc) then
                return doc.stage0_fallback
            end
        end
        -- Priority 3: if current mode is non-external and this same port defines `modes.external`,
        -- fall back to the distinct 4-tuple `<self>[mode=external]`!
        if doc and curMode ~= "external" and doc.modes and doc.modes.external then
            return entry.id .. "[mode=external]"
        end
        -- Priority 4: another provider of `cap` marked `stage0: true`.
        for _, cand in ipairs(index.by_cap[cap] or {}) do
            local cDoc = cand.doc or (cand.entry and M.ensure_entry_doc(cand.entry, opts))
            if cand.port_id ~= (entry and entry.id) and cDoc and cDoc.raw and cDoc.raw.stage0 == true then
                return cand.port_id
            end
        end
        return nil
    end

    local function resolve_edge_profile(edgeProfile, fallbackProfileId, fallbackFacts)
        if edgeProfile == "host" then
            return hostProfileId, hostFacts
        elseif edgeProfile == "none" then
            return "none", {}
        elseif edgeProfile == "target" then
            return targetProfileId, targetFacts
        end
        return fallbackProfileId, fallbackFacts
    end

    local function visit_spec(depSpec, currentProfileId, currentFacts, capOrigin)
        solverSteps = solverSteps + 1
        if solverSteps > solverLimit then
            error("E_SOLVER_LIMIT: dependency solver exceeded " .. tostring(solverLimit) .. " steps")
        end

        local parsed = type(depSpec) == "table" and depSpec.id and depSpec or features.parse_dep_spec(depSpec)
        local resolvedId = nil
        local capExtra = nil
        local capCondState = "true"
        local capExcluded = nil

        local function do_resolve_and_visit()
            if parsed.is_capability then
                resolvedId, capExtra, capCondState = resolve_capability(index, parsed, {
                    target_facts = currentFacts,
                    host_facts = hostFacts,
                    node_overrides = opts._current_node_overrides,
                    build_context_overrides = buildContextOverrides,
                    bootstrap_subtree_overrides = bootstrapSubtreeOverrides,
                    provider_stack = providerStack,
                    cli_providers = opts.cli_providers,
                    project_providers = opts.project_providers,
                    store_providers = opts.store_providers,
                    allow_pending_facts = allowPendingFacts,
                    excluded_candidates = capExcluded,
                })
                capOrigin = parsed.id
            else
                resolvedId = M.resolve_id(index, parsed.id)
                if not resolvedId then
                    local sug = M.suggest(index, parsed.id, 5)
                    local hint = (#sug > 0) and ("\nDid you mean:\n  - " .. table.concat(sug, "\n  - ")) or ""
                    error("E_PORT_NOT_FOUND: port '" .. tostring(parsed.id) .. "' not found in configured --ports roots" .. hint)
                end
            end

            local entry = index.by_id[resolvedId]
            local doc = M.ensure_entry_doc(entry, opts)
            if not doc then
                error("E_PORT_INVALID: port '" .. resolvedId .. "' is missing features.yaml")
            end
            if strictLua then
                local okLua, luaErr = M.check_behavior_lua(entry)
                if not okLua then error(luaErr) end
            end

            -- Boundary #71: generic license policy gate (zero hardcoded license names in microkernel!)
            if doc.raw and doc.raw.nonfree == true and not opts.allow_nonfree then
                error("E_LICENSE_POLICY_DENIED: port '" .. resolvedId
                      .. "' is marked nonfree (pass --allow-nonfree or configure license_policy)")
            end
            if type(opts.deny_licenses) == "table" and doc.license and doc.license ~= ""
               and util.contains(opts.deny_licenses, doc.license) then
                error("E_LICENSE_POLICY_DENIED: port '" .. resolvedId .. "' license '" .. doc.license .. "' is denied by policy")
            end

            -- Platform-independent pure-Lua/data plugins (`artifact_profile: none`) decouple their
            -- physical identity from target ABI axes (breaks ABI plugin self-reference, §8.11/P0-04).
            local effectiveProfileId = (doc.artifact_profile == "none") and "none" or currentProfileId
            local effectiveFacts = (effectiveProfileId == "none") and {} or currentFacts
            local reqOutput = parsed.output or (capExtra and capExtra.output) or "default"

            -- Merge Store options + project/CLI overrides + active `provider_stack` bootstrap dep_overrides
            -- + per-root link-closure convergence overrides (isolated per root!).
            local storeOptMap = opts.store_options or {}
            local stOv = storeOptMap[resolvedId] or storeOptMap[entry.rel_id] or {}
            local baseOv = overrides[resolvedId] or overrides[entry.rel_id] or {}
            local rOvMap = rootOverrides[currentRootIdx] or {}
            local rOv = rOvMap[resolvedId .. "/" .. effectiveProfileId] or rOvMap[resolvedId] or {}
            local pStackDepOv = {}
            for _, frame in ipairs(providerStack) do
                if type(frame._dep_overrides) == "table" then
                    local hit = frame._dep_overrides[resolvedId] or frame._dep_overrides[entry.rel_id]
                    if type(hit) == "table" then
                        pStackDepOv = util.merge(pStackDepOv, hit)
                    end
                end
            end
            local ov = util.merge(stOv, baseOv, rOv, pStackDepOv)
            local ovSig = canonical_override_sig(ov)
            local extOpts = nil
            for _, field in ipairs({ "ext_root", "ext_bin", "ext_id", "ext_pkg" }) do
                if ov[field] ~= nil and tostring(ov[field]) ~= "" then
                    extOpts = extOpts or {}
                    extOpts[field] = tostring(ov[field])
                end
            end

            -- Tier 0 Static `ArtifactNode(PendingValidation)` Pruning (§8.11 Contract 2):
            -- Exact Installed Artifact Pins (`--pin` > project `pins:` > Store `pins:`) AND
            -- explicitly accepted `BootstrapRoots` prune historical `build_deps` BEFORE expansion!
            local activePinKey = nil
            local isHardPin = false
            if next(pStackDepOv) == nil and not opts.force then
                for _, pmap in ipairs({ opts.cli_pins, opts.project_pins, opts.store_pins }) do
                    if type(pmap) == "table" then
                        local pk = pmap[resolvedId] or pmap[entry.rel_id]
                        if type(pk) == "string" and pk ~= "" then
                            activePinKey = pk
                            isHardPin = true
                            break
                        end
                    end
                end
                if not activePinKey and type(storeBootstrapRoots) == "table" then
                    local bk = storeBootstrapRoots[resolvedId] or storeBootstrapRoots[entry.rel_id]
                    if type(bk) == "string" and bk ~= "" and storeManifests and storeManifests[bk]
                       and storeManifests[bk].install_state ~= "retired" then
                        activePinKey = bk
                        isHardPin = false
                    end
                end
            end
            if activePinKey then
                local pm = storeManifests and storeManifests[activePinKey] or nil
                if not pm or pm.install_state == "retired" then
                    error("E_PIN_NOT_FOUND: pinned manifest key '" .. activePinKey .. "' for '" .. resolvedId
                          .. "' is not installed or is retired in store")
                end
                if pm.name ~= resolvedId then
                    error("E_PIN_MISMATCH: pinned manifest '" .. activePinKey .. "' belongs to '"
                          .. tostring(pm.name) .. "', expected '" .. resolvedId .. "'")
                end
                local okCl, errCl = busMod.verify_runtime_closure(storeManifests, activePinKey)
                if not okCl then
                    error("E_BROKEN_PLUGIN_DEPENDENCY: pinned manifest '" .. activePinKey .. "' has broken closure: " .. tostring(errCl))
                end
                if pm.profile_id and pm.profile_id ~= "" and pm.profile_id ~= "host" and pm.profile_id ~= "none"
                   and effectiveProfileId ~= "none" and pm.profile_id ~= effectiveProfileId then
                    error("E_CHANNEL_TRIPLET_MISMATCH: pinned manifest '" .. activePinKey .. "' has profile '"
                          .. tostring(pm.profile_id) .. "', required '" .. tostring(effectiveProfileId) .. "'")
                end
                if pm.scope == "system" then
                    if currentHostId and pm.host_id and pm.host_id ~= "" and pm.host_id ~= currentHostId then
                        error("E_SYSTEM_PACKAGE_DRIFT: pinned system manifest '" .. activePinKey
                              .. "' belongs to host '" .. tostring(pm.host_id) .. "', current host is '" .. currentHostId .. "'")
                    end
                    for _, lp in ipairs(pm.liveness_paths or {}) do
                        if not fs.exists(lp) then
                            error("E_SYSTEM_PACKAGE_DRIFT: pinned system manifest '" .. activePinKey .. "' missing host path: " .. tostring(lp))
                        end
                    end
                end
                local pinVer = pm.actual_version or pm.version or "0"
                if parsed.version_req and parsed.version_req ~= "" and parsed.version_req ~= "*"
                   and not version.satisfies(pinVer, parsed.version_req, doc.version_scheme)
                   and not version.satisfies(pm.version or "0", parsed.version_req, doc.version_scheme) then
                    error("E_DIAMOND_VERSION_CONFLICT: pinned manifest '" .. activePinKey .. "' (version=" .. tostring(pinVer)
                          .. ") does not satisfy required constraint '" .. tostring(parsed.version_req) .. "'")
                end
                if #(parsed.features or {}) > 0 then
                    local mf = {}
                    for _, f in ipairs(pm.features or {}) do mf[f] = true end
                    for _, rf in ipairs(parsed.features) do
                        if rf:sub(1, 1) == "-" then
                            if mf[rf:sub(2)] then
                                error("E_DIAMOND_FEATURE_CONFLICT: pinned manifest '" .. activePinKey .. "' has forbidden feature '" .. rf:sub(2) .. "'")
                            end
                        else
                            local cf = rf:sub(1, 1) == "+" and rf:sub(2) or rf
                            if not mf[cf] then
                                error("E_DIAMOND_FEATURE_CONFLICT: pinned manifest '" .. activePinKey .. "' is missing required feature '" .. cf .. "'")
                            end
                        end
                    end
                end
                local pinNid = M.node_id(resolvedId, pm.version or "0", "pin-" .. util.short_hash(activePinKey, 12), pm.profile_id or effectiveProfileId)
                if visited[pinNid] then return nodes[pinNid] end
                local pinInStack = {}
                local function materialize_pinned_subtree(mKey)
                    if pinInStack[mKey] then
                        error("E_DEPENDENCY_CYCLE: corrupted manifest cycle detected in pinned closure at '" .. tostring(mKey) .. "'")
                    end
                    local mObj = storeManifests and storeManifests[mKey]
                    if not mObj then return nil end
                    local mNid = M.node_id(mObj.name or mKey, mObj.version or "0", "pin-" .. util.short_hash(mKey, 12), mObj.profile_id or effectiveProfileId)
                    if nodes[mNid] then return mNid end
                    pinInStack[mKey] = true
                    local childRtIds = {}
                    for _, rk in ipairs(mObj.runtime_deps or {}) do
                        local cNid = materialize_pinned_subtree(rk)
                        if cNid and not util.contains(childRtIds, cNid) then childRtIds[#childRtIds + 1] = cNid end
                    end
                    local childConIds = {}
                    for _, ck in ipairs(mObj.consume_deps or {}) do
                        local cNid = materialize_pinned_subtree(ck)
                        if cNid and not util.contains(childConIds, cNid) then childConIds[#childConIds + 1] = cNid end
                    end
                    pinInStack[mKey] = nil
                    local mEntry = index.by_id[mObj.name]
                    local mDoc = mEntry and M.ensure_entry_doc(mEntry, opts) or nil
                    local pNode = {
                        node_id = mNid,
                        node_kind = "artifact",
                        solve_state = "resolved",
                        validation_state = "pending_validation",
                        fixed_edges = isHardPin,
                        port_id = mObj.name or mKey,
                        rel_id = mObj.rel_id or (mEntry and mEntry.rel_id) or mKey,
                        dir = mEntry and mEntry.dir or nil,
                        root = mEntry and mEntry.root or nil,
                        entry = mEntry,
                        doc = mDoc,
                        version = tostring(mObj.version or "0"),
                        version_reqs = (mKey == activePinKey and parsed.version_req and parsed.version_req ~= "") and { parsed.version_req } or {},
                        mode = tostring(mObj.mode or "default"),
                        mode_def = (mDoc and mDoc.modes and mDoc.modes[mObj.mode]) or { name = mObj.mode, scope = mObj.scope or "store", portable = mObj.portable ~= false },
                        features = util.deepcopy(mObj.features or {}),
                        active_features = {},
                        mode_feature_hash = "pin-" .. util.short_hash(mKey, 12),
                        mode_feature_sig = "pin=" .. mKey,
                        effective_input_hash = "pin-" .. util.short_hash(mKey, 12),
                        request_variant_hash = "pin-" .. util.short_hash(mKey, 12),
                        profile_id = mObj.profile_id or effectiveProfileId,
                        requested_output = mObj.output_name or reqOutput,
                        outputs = mDoc and mDoc.outputs or { mObj.output_name or "default" },
                        exports_link_artifacts = (mObj.exports_link_artifacts ~= nil) and (mObj.exports_link_artifacts == true) or features.exports_link_artifacts(mDoc),
                        cache_impact = mObj.cache_impact or (mDoc and mDoc.cache_impact) or "build",
                        hermetic = (mObj.hermetic ~= false),
                        build_deps = {},
                        consume_deps = childConIds,
                        runtime_deps = childRtIds,
                        runtime_edge_reqs = {},
                        consume_edge_reqs = {},
                        runtime_contracts = util.deepcopy(mObj.runtime_contracts or {}),
                        required_abi_axes = {},
                        dep_aliases = {},
                        dep_edges = {},
                        pinned_manifest = mObj,
                        reuse_manifest = mObj,
                        args = util.deepcopy(mObj.args or {}),
                        defines = util.deepcopy(mObj.defines or {}),
                        ext_opts = util.deepcopy(mObj.ext_opts or {}),
                        override_sig = mObj.override_sig or "",
                        override = (mKey == activePinKey) and ov or {},
                    }
                    for _, f in ipairs(pNode.features) do pNode.active_features[f] = true end
                    nodes[mNid] = pNode
                    visited[mNid] = true
                    order[#order + 1] = pNode
                    return mNid
                end
                materialize_pinned_subtree(activePinKey)
                return nodes[pinNid]
            end

            local storeModes = opts.store_modes or {}
            local storeModePref = storeModes[resolvedId] or storeModes[entry.rel_id] or storeModes["*"]
            local effMode = (pStackDepOv.mode) or parsed.mode or (capExtra and capExtra.mode) or ov.mode or storeModePref or opts.default_mode
            local effFeats = util.concat(
                parsed.features or {},
                capExtra and capExtra.features or {},
                ov.features or {}
            )

            -- Resolve mode & features FIRST (with 3-valued `when` support when `allowPendingFacts`).
            local solved = features.resolve(doc, {
                mode = effMode,
                features = effFeats,
                target_facts = effectiveFacts,
                host_facts = hostFacts,
                allow_unknown = allowPendingFacts,
            })

            -- Mode-level `artifact_profile: none` override check.
            if solved.mode_def.artifact_profile == "none" then
                effectiveProfileId = "none"
                effectiveFacts = {}
            end

            -- Validate requested output exists in `doc.outputs`.
            if reqOutput ~= "default" and type(doc.outputs) == "table" and not util.contains(doc.outputs, reqOutput) then
                error("E_PORT_INVALID: port '" .. resolvedId .. "' does not declare output '" .. tostring(reqOutput)
                      .. "' (available: " .. table.concat(doc.outputs, ", ") .. ")")
            end

            -- Deterministic multi-version selection (Boundary #62 & #83).
            local effVer
            local verReq = parsed.version_req
            local exactReq = version.is_exact(verReq)
            local vScheme = doc.version_scheme
            if solved.mode_def.scope == "system" then
                if exactReq and doc.version_range and doc.version_range ~= ""
                   and not version.satisfies(exactReq, doc.version_range, vScheme) then
                    error("E_VERSION_UNSAT: requested version '" .. exactReq .. "' of '" .. resolvedId
                          .. "' is outside supported version_range '" .. tostring(doc.version_range) .. "'")
                end
                if ov.version and ov.version ~= "" then
                    if verReq and verReq ~= "" and not version.satisfies(tostring(ov.version), verReq, vScheme) then
                        error("E_DIAMOND_VERSION_CONFLICT: port '" .. resolvedId .. "' pinned version '"
                              .. tostring(ov.version) .. "' does not satisfy constraint '" .. verReq .. "'")
                    end
                    effVer = tostring(ov.version)
                    if not verReq or verReq == "" then verReq = effVer end
                elseif exactReq then
                    effVer = exactReq
                else
                    effVer = doc.version or "system"
                end
            elseif ov.version and ov.version ~= "" then
                effVer = tostring(ov.version)
                if verReq and verReq ~= "" and not version.satisfies(effVer, verReq, vScheme) then
                    error("E_DIAMOND_VERSION_CONFLICT: port '" .. resolvedId .. "' pinned version '"
                          .. effVer .. "' does not satisfy constraint '" .. verReq .. "'")
                end
            elseif exactReq then
                if not has_buildable_version(doc, solved.mode_def, exactReq) then
                    error("E_VERSION_UNSAT: requested version '" .. exactReq .. "' of '" .. resolvedId
                          .. "' in mode='" .. solved.mode .. "' is not defined in `versions:` and port has no version template "
                          .. "(refusing to silently build default version '" .. tostring(doc.version) .. "' as '" .. exactReq .. "')")
                end
                effVer = exactReq
            elseif verReq and verReq ~= "" and verReq ~= "*" then
                local catVers, storeVers = catalog_versions(doc, resolvedId, effectiveProfileId)
                effVer = version.select(catVers, { verReq }, doc.version, vScheme)
                if not effVer then
                    effVer = version.select(storeVers, { verReq }, nil, vScheme)
                end
                if not effVer then
                    error("E_VERSION_UNSAT: no available version of '" .. resolvedId
                          .. "' satisfies constraint '" .. verReq .. "' (catalog: "
                          .. table.concat(catVers, ", ") .. ")")
                end
            else
                effVer = doc.version or "0"
            end
            if solved.mode_def.scope ~= "system" and not has_buildable_version(doc, solved.mode_def, effVer) then
                error("E_VERSION_UNSAT: resolved version '" .. effVer .. "' of '" .. resolvedId
                      .. "' in mode='" .. solved.mode .. "' has no entry in `versions:` and no version template")
            end
            apply_version_entry_override(doc, solved, effVer)

            -- Boundary #43: `scope: system` modes cannot satisfy a different target profile UNLESS
            -- the mode explicitly declares `artifact_profile: target` (e.g. host-installed cross SDK).
            if solved.mode_def.scope == "system"
               and effectiveProfileId ~= hostProfileId
               and effectiveProfileId ~= "none"
               and solved.mode_def.artifact_profile ~= "target" then
                error("E_CHANNEL_TRIPLET_MISMATCH: port '" .. resolvedId .. "' mode='" .. solved.mode
                      .. "' has scope=system and cannot satisfy target profile '" .. tostring(effectiveProfileId)
                      .. "' on host profile '" .. tostring(hostProfileId) .. "'")
            end

            local effArgs = util.concat(solved.args, ov.args or {})
            local effDefines = util.concat(solved.defines, ov.defines or {})

            -- 3-Layer Identity Separation (§8.11 Contract 1 & §8.12 Model 1):
            --   1. `effective_input_hash`: ONLY genuine Derivation build inputs (mode, features,
            --      args, defines, override_sig). NEVER contains `output` (all sibling outputs
            --      share ONE `DerivationKey`!), unrelated `rOvMap`, or `transport` bindings!
            --   2. `request_variant_hash`: planning-scoped disambiguator for `PlanNodeId` (includes
            --      `output`, root convergence scope, and active `provider_stack`).
            local effectiveInputHash = util.canonical_hash("gcpkg.effective_input.v1", {
                mode = solved.mode,
                features = util.sorted_list(solved.active_list or {}),
                args = util.sorted_list(effArgs),
                defines = util.sorted_list(effDefines),
                override_sig = ovSig,
            }):sub(1, 16)

            local planningCtx = { effective = effectiveInputHash }
            if reqOutput ~= "default" then
                planningCtx.output = reqOutput
            end
            local activeBootDepOv = (capExtra and type(capExtra._bootstrap_dep_overrides) == "table" and next(capExtra._bootstrap_dep_overrides) ~= nil)
                and capExtra._bootstrap_dep_overrides or nil
            if next(pStackDepOv) ~= nil or activeBootDepOv then
                local bMap = {}
                for _, bk in ipairs(util.keys(pStackDepOv)) do bMap[bk] = tostring(pStackDepOv[bk]) end
                if activeBootDepOv then
                    for _, dk in ipairs(util.keys(activeBootDepOv)) do
                        local dv = activeBootDepOv[dk]
                        if type(dv) == "table" then
                            bMap["boot:" .. dk] = tostring(dv.mode or "") .. "@" .. tostring(dv.version or "")
                        else
                            bMap["boot:" .. dk] = tostring(dv)
                        end
                    end
                end
                planningCtx.bov = bMap
            end
            if next(rOvMap) ~= nil then
                local rMap = {}
                for _, rk in ipairs(util.keys(rOvMap)) do
                    local rv = rOvMap[rk]
                    rMap[rk] = tostring(rv.version or "") .. ":" .. tostring(rv.mode or "")
                               .. ":" .. table.concat(util.sorted_list(rv.features or {}), "+")
                end
                planningCtx.rov = rMap
            end
            if #providerStack > 0 then
                local flat = {}
                for _, frame in ipairs(providerStack) do
                    for k, v in pairs(frame) do
                        if k == "_dep_overrides" and type(v) == "table" then
                            for dk, dv in pairs(v) do
                                if type(dv) == "table" then
                                    flat["dep:" .. dk] = tostring(dv.mode or "") .. "@" .. tostring(dv.version or "")
                                end
                            end
                        else
                            if type(v) == "table" and v.provider then
                                flat[k] = tostring(v.provider)
                            else
                                flat[k] = tostring(v)
                            end
                        end
                    end
                end
                local relevantPstack = {}
                for _, list in ipairs({ solved.build_deps, solved.consume_deps or {}, solved.runtime_deps }) do
                    for _, d in ipairs(list) do
                        if d.is_capability and flat[d.id] ~= nil then
                            relevantPstack[d.id] = flat[d.id]
                        elseif not d.is_capability and flat["dep:" .. d.id] ~= nil then
                            relevantPstack["dep:" .. d.id] = flat["dep:" .. d.id]
                        end
                    end
                end
                if next(relevantPstack) ~= nil then
                    planningCtx.pstack = relevantPstack
                end
            end

            local requestVariantHash = (planningCtx.output == nil and planningCtx.bov == nil and planningCtx.rov == nil and planningCtx.pstack == nil)
                and effectiveInputHash
                or util.canonical_hash("gcpkg.request_variant.v1", planningCtx):sub(1, 16)

            local nid = M.node_id(resolvedId, effVer, requestVariantHash, effectiveProfileId)
            if visited[nid] then
                local prevNode = nodes[nid]
                if verReq and verReq ~= "" and verReq ~= "*" and prevNode then
                    prevNode.version_reqs = prevNode.version_reqs or {}
                    if not util.contains(prevNode.version_reqs, verReq) then
                        prevNode.version_reqs[#prevNode.version_reqs + 1] = verReq
                    end
                    if prevNode.mode_def and prevNode.mode_def.scope == "system" then
                        local exactSeen = nil
                        for _, rq in ipairs(prevNode.version_reqs) do
                            local ex = version.is_exact(rq)
                            if ex then
                                if exactSeen and version.compare(exactSeen, ex, vScheme) ~= 0 then
                                    error("E_DIAMOND_VERSION_CONFLICT: system port '" .. resolvedId
                                          .. "' received incompatible exact version constraints: " .. exactSeen .. " vs " .. ex)
                                end
                                exactSeen = ex
                            end
                        end
                        if exactSeen then
                            for _, rq in ipairs(prevNode.version_reqs) do
                                if not version.satisfies(exactSeen, rq, vScheme) then
                                    error("E_DIAMOND_VERSION_CONFLICT: system port '" .. resolvedId
                                          .. "' version '" .. exactSeen .. "' violates sibling constraint '" .. rq .. "'")
                                end
                            end
                        end
                        if prevNode.reuse_manifest then
                            local actual = prevNode.reuse_manifest.actual_version or prevNode.reuse_manifest.version
                            if actual and not version.satisfies(actual, verReq, vScheme) then
                                error("E_CHANNEL_VERSION_MISMATCH: installed system '" .. resolvedId
                                      .. "' has host version " .. tostring(actual)
                                      .. " which does not satisfy required constraint '" .. verReq
                                      .. "' (use `[mode=source]` to build the required version)")
                            end
                        end
                    end
                end
                return prevNode
            end
            if visiting[nid] then
                if capCondState == "unknown" or (solved and solved.pending_facts) then
                    error("E_FACT_DEPENDENCY_CYCLE: fact provider cycle detected at pending_facts node '" .. nid .. "'")
                end
                error("E_DEPENDENCY_CYCLE: cyclic dependency detected at node '" .. nid .. "'")
            end
            visiting[nid] = true

            -- Push Nix-style `provider_stack` frame for ALL capabilities provided by this node (Boundary #84):
            --   - `stage0_dep_overrides` MUST NOT fire on initial direct/non-cyclic visit (e.g. `gcpkg install plugins/acquire/7zip-archive`
            --     must honor `ports/7zip--ip7zip`'s default_mode=source unless a cycle re-enters `@container:7z`!).
            --   - Instead, store dormant `dep_overrides` on the `provider_stack` fallback entry; ONLY when
            --     `resolve_capability` actually re-enters via `provider_stack` (`activeBootDepOv ~= nil`) does
            --     `frame._dep_overrides` activate for this re-entrant Stage-0 adapter subtree!
            local pushedFrame = false
            if activeBootDepOv or capOrigin or (type(doc.provides) == "table" and #doc.provides > 0) then
                local frame = {}
                if activeBootDepOv then
                    frame._dep_overrides = util.deepcopy(activeBootDepOv)
                end
                local depOv = (solved.mode_def and solved.mode_def.stage0_dep_overrides) or doc.stage0_dep_overrides
                local hasDepOv = (type(depOv) == "table" and next(depOv) ~= nil)
                local function bind_cap_fallback(c)
                    if type(c) ~= "string" or c == "" or frame[c] then return end
                    local fb = find_stage0_fallback(c, entry, solved)
                    if fb then
                        frame[c] = fb
                    elseif hasDepOv then
                        frame[c] = { provider = entry.id, dep_overrides = util.deepcopy(depOv) }
                    end
                end
                if capOrigin then bind_cap_fallback(capOrigin) end
                for _, item in ipairs(doc.provides or {}) do
                    local c = type(item) == "string" and item or (type(item) == "table" and item.cap)
                    bind_cap_fallback(c)
                end
                if next(frame) ~= nil then
                    providerStack[#providerStack + 1] = frame
                    pushedFrame = true
                end
            end

            -- Split `provider_overrides` by declared scope (`self` | `build_context` | `bootstrap_subtree`).
            local selfOv, buildCtxOv, bootSubOv = {}, {}, {}
            for k, v in pairs(solved.provider_overrides or {}) do
                local sc = (type(v) == "table" and v.scope) or "self"
                if sc == "build_context" then
                    buildCtxOv[k] = v
                elseif sc == "bootstrap_subtree" then
                    bootSubOv[k] = v
                else
                    selfOv[k] = v
                end
            end
            local pushedBootOv = false
            if next(bootSubOv) ~= nil then
                bootstrapSubtreeOverrides[#bootstrapSubtreeOverrides + 1] = bootSubOv
                pushedBootOv = true
            end
            local prevOverrides = opts._current_node_overrides
            opts._current_node_overrides = selfOv

            local buildDepIds = {}
            local consumeDepIds = {}
            local consumeDepNodes = {}
            local consumeEdgeReqs = {}
            local runtimeDepIds = {}
            local runtimeDepNodes = {}
            local runtimeEdgeReqs = {}
            local depAliases = {}
            local depEdges = {}

            local removeSet = {}
            for _, r in ipairs(ov.remove_dependencies or {}) do removeSet[tostring(r)] = true end

            local function is_removed(spec)
                return removeSet[spec.id] or removeSet[spec.raw]
            end

            local function record_alias(spec, child)
                if spec and spec.as and spec.as ~= "" then
                    depAliases[spec.as] = child.node_id
                end
            end

            local function record_edge(usage, spec, child, edgeProfId)
                depEdges[#depEdges + 1] = {
                    target = child.node_id,
                    usage = usage,
                    profile = spec.profile or edgeProfId,
                    output = spec.output or child.requested_output or "default",
                    visibility = spec.visibility or "private",
                    as = spec.as,
                    cap_origin = spec.is_capability and spec.id or nil,
                    version_req = spec.version_req,
                }
                record_alias(spec, child)
            end

            local function record_rt(child, spec, edgeProfId)
                if not util.contains(runtimeDepIds, child.node_id) then
                    runtimeDepIds[#runtimeDepIds + 1] = child.node_id
                    runtimeDepNodes[#runtimeDepNodes + 1] = child
                end
                if spec and spec.version_req and spec.version_req ~= "" then
                    local list = runtimeEdgeReqs[child.node_id]
                    if not list then list = {}; runtimeEdgeReqs[child.node_id] = list end
                    list[#list + 1] = spec.version_req
                end
                record_edge("runtime", spec, child, edgeProfId)
            end

            local function record_consume(child, spec, edgeProfId)
                if not util.contains(consumeDepIds, child.node_id) then
                    consumeDepIds[#consumeDepIds + 1] = child.node_id
                    consumeDepNodes[#consumeDepNodes + 1] = child
                end
                if spec and spec.version_req and spec.version_req ~= "" then
                    local list = consumeEdgeReqs[child.node_id]
                    if not list then list = {}; consumeEdgeReqs[child.node_id] = list end
                    list[#list + 1] = spec.version_req
                end
                record_edge("consume", spec, child, edgeProfId)
            end

            local function cleanup_stacks()
                opts._current_node_overrides = prevOverrides
                if pushedBootOv then bootstrapSubtreeOverrides[#bootstrapSubtreeOverrides] = nil end
                if pushedFrame then providerStack[#providerStack] = nil end
                visiting[nid] = nil
            end

            local okSub, subErr = pcall(function()
                -- 1. Visit `runtime_dependencies` FIRST.
                for _, rSpec in ipairs(solved.runtime_deps or {}) do
                    if not is_removed(rSpec) then
                        local ep, ef = resolve_edge_profile(rSpec.profile, currentProfileId, currentFacts)
                        local child = visit_spec(rSpec, ep, ef, nil)
                        record_rt(child, rSpec, ep)
                    end
                end

                -- 2. Visit `consume_dependencies` (downstream development consumption closure, §8.12 Model 2).
                for _, cSpec in ipairs(solved.consume_deps or {}) do
                    if not is_removed(cSpec) then
                        local ep, ef = resolve_edge_profile(cSpec.profile or "target", currentProfileId, currentFacts)
                        local child = visit_spec(cSpec, ep, ef, nil)
                        record_consume(child, cSpec, ep)
                    end
                end

                -- Project-level `add_dependencies` override (Boundary #78).
                for _, extraRaw in ipairs(ov.add_dependencies or {}) do
                    local eSpec = features.parse_dep_spec(extraRaw)
                    local ep, ef = resolve_edge_profile(eSpec.profile, currentProfileId, currentFacts)
                    local child = visit_spec(eSpec, ep, ef, nil)
                    record_rt(child, eSpec, ep)
                end

                -- 3. Installed-fresh `build_deps` pruning (strictly validated by `matches_derivation`).
                local reuseManifest = find_fresh_installed_manifest(
                    entry, resolvedId, effVer, verReq, solved, effArgs, effDefines, ovSig,
                    effectiveProfileId, runtimeDepNodes, consumeDepNodes, reqOutput
                )
                if not reuseManifest then
                    local pushedBuildOv = false
                    if next(buildCtxOv) ~= nil then
                        buildContextOverrides[#buildContextOverrides + 1] = buildCtxOv
                        pushedBuildOv = true
                    end
                    local savedRootIdx = currentRootIdx
                    local okB, bErr = pcall(function()
                        for _, bSpec in ipairs(solved.build_deps or {}) do
                            if not is_removed(bSpec) then
                                local edgeProf = bSpec.profile or "host"
                                local ep, ef
                                if edgeProf == "target" then
                                    ep, ef = currentProfileId, currentFacts
                                    currentRootIdx = savedRootIdx
                                elseif edgeProf == "none" then
                                    ep, ef = "none", {}
                                    currentRootIdx = 0
                                else
                                    ep, ef = hostProfileId, hostFacts
                                    currentRootIdx = 0
                                end
                                local child = visit_spec(bSpec, ep, ef, nil)
                                if not util.contains(buildDepIds, child.node_id) then
                                    buildDepIds[#buildDepIds + 1] = child.node_id
                                end
                                record_edge("build", bSpec, child, ep)
                            end
                        end
                    end)
                    currentRootIdx = savedRootIdx
                    if pushedBuildOv then buildContextOverrides[#buildContextOverrides] = nil end
                    if not okB then error(bErr, 0) end
                end
                opts._last_reuse_manifest = reuseManifest
            end)
            if not okSub then
                opts._last_reuse_manifest = nil
                cleanup_stacks()
                error(subErr, 0)
            end
            local reuseManifest = opts._last_reuse_manifest
            opts._last_reuse_manifest = nil
            cleanup_stacks()

            local solveState = "resolved"
            if capCondState == "unknown" or solved.pending_facts then
                solveState = "pending_facts"
            end

            local node = {
                node_id = nid,
                node_kind = "recipe",
                solve_state = solveState,
                fixed_edges = false,
                port_id = resolvedId,
                rel_id = entry.rel_id,
                dir = entry.dir,
                root = entry.root,
                entry = entry,
                doc = doc,
                version = effVer,
                version_reqs = (verReq and verReq ~= "" and verReq ~= "*") and { verReq } or {},
                mode = solved.mode,
                mode_def = solved.mode_def,
                features = solved.active_list,
                active_features = solved.active,
                mode_feature_hash = solved.mode_feature_hash,
                mode_feature_sig = solved.mode_feature_sig,
                effective_input_hash = effectiveInputHash,
                request_variant_hash = requestVariantHash,
                profile_id = effectiveProfileId,
                requested_output = reqOutput,
                outputs = util.deepcopy(doc.outputs or { "default" }),
                exports_link_artifacts = features.exports_link_artifacts(doc),
                cache_impact = doc.cache_impact or "build",
                hermetic = (doc.hermetic ~= false),
                build_deps = buildDepIds,
                consume_deps = consumeDepIds,
                consume_edge_reqs = consumeEdgeReqs,
                runtime_deps = runtimeDepIds,
                runtime_edge_reqs = runtimeEdgeReqs,
                runtime_contracts = util.deepcopy(solved.runtime_contracts or {}),
                required_abi_axes = util.deepcopy(solved.required_abi_axes or {}),
                dep_aliases = depAliases,
                dep_edges = depEdges,
                removed_deps = util.deepcopy(ov.remove_dependencies or {}),
                reuse_manifest = reuseManifest,
                args = effArgs,
                defines = effDefines,
                ext_opts = extOpts,
                override_sig = ovSig,
                override = ov,
            }
            nodes[nid] = node
            visited[nid] = true
            order[#order + 1] = node
            return node
        end

        -- Bounded candidate backtracking when a `@capability` candidate triggers `E_DEPENDENCY_CYCLE`
        -- (§8.11 Contract 3 & Round 2 P0-06): try alternative matching providers before reporting failure!
        if parsed.is_capability then
            capExcluded = {}
            local maxRetries = 8
            for attempt = 1, maxRetries do
                local okTry, resOrErr = pcall(do_resolve_and_visit)
                if okTry then return resOrErr end
                local errStr = tostring(resOrErr)
                if errStr:find("E_DEPENDENCY_CYCLE", 1, true) and resolvedId and attempt < maxRetries then
                    capExcluded[resolvedId .. "@" .. tostring(capExtra and capExtra.mode or "")] = true
                    capExcluded[resolvedId .. "@"] = true
                else
                    error(resOrErr, 0)
                end
            end
        end
        return do_resolve_and_visit()
    end

    local rootIds = {}
    local rootReqVer = {}
    for idx, req in ipairs(requests or {}) do
        currentRootIdx = idx
        local pReq = type(req) == "table" and req.id and req or features.parse_dep_spec(req)
        local rootNode = visit_spec(pReq, targetProfileId, targetFacts, nil)
        rootIds[#rootIds + 1] = rootNode.node_id
        if pReq.version_req and pReq.version_req ~= "" then
            rootReqVer[idx] = pReq.version_req
        end
    end

    -- Per-root single-link-closure diamond convergence validation (§8.12 Model 2 & Boundaries #14, #35, #38, #62, #83):
    -- Traverses `runtime_deps`, `consume_deps`, AND `build@target` link-exporting edges,
    -- while preserving immutable `ArtifactNode` (`fixed_edges == true`) pins!
    local nextRootOverrides = util.deepcopy(rootOverrides)
    local needsReplan = false

    for rIdx, rid in ipairs(rootIds) do
        local bySlot = {} -- slot -> { nodes = {}, nodeSet = {}, reqs = {} }
        local visitedLink = {}
        local function collect_link_closure(nid, incomingReq)
            local n = nodes[nid]
            if not n then return end
            if n.exports_link_artifacts then
                local slot = n.port_id .. "/" .. n.profile_id
                local bucket = bySlot[slot]
                if not bucket then bucket = { nodes = {}, nodeSet = {}, reqs = {} }; bySlot[slot] = bucket end
                if not bucket.nodeSet[nid] then
                    bucket.nodeSet[nid] = true
                    bucket.nodes[#bucket.nodes + 1] = n
                end
                if incomingReq and incomingReq ~= "" then
                    bucket.reqs[#bucket.reqs + 1] = incomingReq
                end
            end
            if visitedLink[nid] then return end
            visitedLink[nid] = true
            for _, depId in ipairs(n.runtime_deps or {}) do
                local reqs = n.runtime_edge_reqs and n.runtime_edge_reqs[depId] or nil
                if reqs and #reqs > 0 then
                    for _, rq in ipairs(reqs) do collect_link_closure(depId, rq) end
                else
                    collect_link_closure(depId, nil)
                end
            end
            for _, depId in ipairs(n.consume_deps or {}) do
                local reqs = n.consume_edge_reqs and n.consume_edge_reqs[depId] or nil
                if reqs and #reqs > 0 then
                    for _, rq in ipairs(reqs) do collect_link_closure(depId, rq) end
                else
                    collect_link_closure(depId, nil)
                end
            end
            -- Also include `build@target` edges that export link artifacts (e.g. target static libs).
            for _, edge in ipairs(n.dep_edges or {}) do
                if edge.usage == "build" and edge.profile == "target" then
                    collect_link_closure(edge.target, edge.version_req)
                end
            end
        end
        collect_link_closure(rid, rootReqVer[rIdx])

        for slot, bucket in pairs(bySlot) do
            if #bucket.nodes > 1 then
                local first = bucket.nodes[1]
                local fixedNode = nil
                local diffVer, diffMode, diffFeat = false, false, false
                local vers = { first.version }
                local firstFeatSig = table.concat(util.sorted_list(first.features or {}), ",")
                for i = 1, #bucket.nodes do
                    local cur = bucket.nodes[i]
                    if cur.fixed_edges then
                        if fixedNode and fixedNode.node_id ~= cur.node_id then
                            error("E_DIAMOND_VERSION_CONFLICT: link closure of '" .. rid
                                  .. "' has two distinct hard-pinned ArtifactNodes for '" .. cur.port_id .. "'")
                        end
                        fixedNode = cur
                    end
                    if i >= 2 then
                        if cur.version ~= first.version then diffVer = true; vers[#vers + 1] = cur.version end
                        if cur.mode ~= first.mode then diffMode = true end
                        if table.concat(util.sorted_list(cur.features or {}), ",") ~= firstFeatSig then diffFeat = true end
                    end
                end
                if not diffVer and not diffMode and not diffFeat then
                    -- Same (port, version, mode, features) — distinct sibling outputs (e.g. `runtime` + `development`)
                    -- of the SAME Derivation naturally coexist in one link closure without conflict!
                elseif diffVer then
                    local commonVer
                    if fixedNode then
                        -- Hard-pinned ArtifactNode cannot be rewritten; verify all reqs accept its version.
                        local okFixed = true
                        for _, rq in ipairs(bucket.reqs) do
                            if not version.satisfies(fixedNode.version, rq, fixedNode.doc and fixedNode.doc.version_scheme) then
                                okFixed = false; break
                            end
                        end
                        commonVer = okFixed and fixedNode.version or nil
                    else
                        local catVers, storeVers = catalog_versions(first.doc, first.port_id, first.profile_id)
                        local allCands = util.concat(catVers, vers, storeVers)
                        commonVer = version.select(allCands, bucket.reqs, first.doc and first.doc.version, first.doc and first.doc.version_scheme)
                    end
                    if commonVer and (opts._converge_depth or 0) < 4 then
                        nextRootOverrides[rIdx] = nextRootOverrides[rIdx] or {}
                        nextRootOverrides[rIdx][slot] = util.merge(nextRootOverrides[rIdx][slot] or {}, {
                            version = commonVer,
                        })
                        needsReplan = true
                    else
                        error("E_DIAMOND_VERSION_CONFLICT: link closure of '" .. rid
                              .. "' pulls incompatible versions of '" .. first.port_id .. "': "
                              .. table.concat(util.uniq(vers), " vs ")
                              .. (#bucket.reqs > 0 and (" (constraints: " .. table.concat(util.uniq(bucket.reqs), ", ") .. ")") or ""))
                    end
                elseif diffMode then
                    local modes = {}
                    for _, b in ipairs(bucket.nodes) do modes[#modes + 1] = b.mode end
                    error("E_DIAMOND_FEATURE_CONFLICT: link closure of '" .. rid
                          .. "' pulls conflicting modes of '" .. first.port_id .. "': "
                          .. table.concat(util.uniq(modes), " vs "))
                else
                    local unionFeats = {}
                    for _, b in ipairs(bucket.nodes) do
                        for _, f in ipairs(b.features or {}) do unionFeats[#unionFeats + 1] = f end
                    end
                    unionFeats = util.uniq(unionFeats)
                    if fixedNode then
                        local fSet = {}
                        for _, f in ipairs(fixedNode.features or {}) do fSet[f] = true end
                        for _, uf in ipairs(unionFeats) do
                            if not fSet[uf] then
                                error("E_DIAMOND_FEATURE_CONFLICT: hard-pinned ArtifactNode '" .. fixedNode.node_id
                                      .. "' lacks required feature '" .. uf .. "'")
                            end
                        end
                    end
                    local okUnion = pcall(features.resolve, first.doc, {
                        mode = first.mode,
                        features = unionFeats,
                        target_facts = targetFacts,
                        host_facts = hostFacts,
                        allow_unknown = allowPendingFacts,
                    })
                    if not okUnion or (opts._converge_depth or 0) >= 4 then
                        local sigs = {}
                        for _, b in ipairs(bucket.nodes) do sigs[#sigs + 1] = b.mode_feature_sig end
                        error("E_DIAMOND_FEATURE_CONFLICT: link closure of '" .. rid
                              .. "' pulls incompatible features of '" .. first.port_id .. "': "
                              .. table.concat(util.uniq(sigs), " vs "))
                    end
                    nextRootOverrides[rIdx] = nextRootOverrides[rIdx] or {}
                    nextRootOverrides[rIdx][slot] = util.merge(nextRootOverrides[rIdx][slot] or {}, {
                        features = unionFeats,
                    })
                    needsReplan = true
                end
            end
        end
    end

    if needsReplan then
        return M.plan(index, requests, util.merge(opts, {
            _root_overrides = nextRootOverrides,
            _converge_depth = (opts._converge_depth or 0) + 1,
        }))
    end

    return {
        order = order,
        nodes = nodes,
        roots = rootIds,
        host_profile_id = hostProfileId,
        target_profile_id = targetProfileId,
    }
end

-------------------------------------------------------------------------------
-- 4. Single Generic Graph Projection Primitive (`graph.project`, §8.12.1)
--    and Post-Convergence Acyclicity Verifier (`graph.verify_acyclic`, §8.11 #3)
-------------------------------------------------------------------------------
-- `source`: either `plan.nodes` or `store.all_manifests(st)` (any map `id -> record`).
-- `roots`: list of node/manifest keys (or `{ key = ..., intent = ... }` entries).
-- `policy`: {
--   purpose = "runtime" | "development" | "deploy" | "retain" | "build" | "inspect",
--   intent = "runtime" | "development" | "sdk",
--   host_bindings = { [contractHash] = { resolved_system_key = ..., provider_key = ... } },
--   include_build = bool,
--   include_consume = bool,
--   include_runtime = bool,
-- }
function M.project(source, roots, policy)
    source = source or {}
    policy = policy or {}
    local purpose = policy.purpose or "runtime"
    local defaultIntent = policy.intent or "runtime"
    local hostBindings = policy.host_bindings or {}

    local visited = {}
    local order = {}
    local edges = {}
    local contracts = {}
    local skippedNonPortable = {}

    local function is_non_portable(rec)
        if not rec then return false end
        if rec.portable == false then return true end
        if rec.scope == "system" then return true end
        if rec.mode_def and (rec.mode_def.portable == false or rec.mode_def.scope == "system") then
            return true
        end
        return false
    end

    -- Edge propagation matrix (§8.12.1):
    --   - `runtime`: follow `runtime_deps` (+ local `host_bindings`); never `runtime -> consume` or `build`.
    --   - `development`: follow `consume_deps` + `runtime_deps`; from `runtime` only follow `runtime_deps`.
    --   - `deploy`: follow `runtime_deps` excluding non-portable/system nodes (records contracts separately).
    --   - `retain`: per root `intent`: `runtime` -> runtime; `development` -> consume+runtime; `sdk` -> consume+runtime+direct build.
    --   - `build`: follow `build_deps` + `consume_deps` + `runtime_deps`.
    --   - `inspect`: follow explicitly requested edge flags.
    local function dfs(key, modeState, depth)
        local rec = source[key]
        if not rec then return end
        if purpose == "deploy" and is_non_portable(rec) then
            skippedNonPortable[key] = true
            return
        end
        local visitTag = key .. "|" .. modeState
        if visited[visitTag] then return end
        visited[visitTag] = true

        local followRuntime = false
        local followConsume = false
        local followBuild = false

        if purpose == "runtime" or purpose == "deploy" then
            followRuntime = true
        elseif purpose == "development" then
            followRuntime = true
            followConsume = (modeState ~= "runtime_only")
        elseif purpose == "retain" then
            followRuntime = true
            if modeState == "development" or modeState == "sdk" then
                followConsume = true
            end
            if modeState == "sdk" and depth == 0 then
                followBuild = true
            end
        elseif purpose == "build" then
            followRuntime = true
            followConsume = true
            followBuild = true
        elseif purpose == "inspect" then
            followRuntime = (policy.include_runtime ~= false)
            followConsume = (policy.include_consume == true)
            followBuild = (policy.include_build == true)
        end

        if followRuntime then
            for _, rk in ipairs(rec.runtime_deps or {}) do
                edges[#edges + 1] = { from = key, to = rk, usage = "runtime" }
                dfs(rk, (purpose == "development" or purpose == "retain") and "runtime_only" or modeState, depth + 1)
            end
        end
        if followConsume then
            for _, ck in ipairs(rec.consume_deps or {}) do
                edges[#edges + 1] = { from = key, to = ck, usage = "consume" }
                dfs(ck, modeState, depth + 1)
            end
        end
        if followBuild then
            for _, bk in ipairs(rec.build_deps or {}) do
                edges[#edges + 1] = { from = key, to = bk, usage = "build" }
                dfs(bk, (purpose == "retain") and "runtime_only" or modeState, depth + 1)
            end
        end

        -- Collect declared `runtime_contracts` and bind local `host_bindings` when present.
        for _, rc in ipairs(rec.runtime_contracts or {}) do
            contracts[#contracts + 1] = { owner = key, contract = rc }
            if purpose ~= "deploy" and type(rc) == "table" and rc.contract_hash then
                local hb = hostBindings[rc.contract_hash]
                if type(hb) == "table" then
                    if hb.resolved_system_key then
                        dfs(hb.resolved_system_key, "runtime_only", depth + 1)
                    end
                    if hb.provider_key then
                        dfs(hb.provider_key, "runtime_only", depth + 1)
                    end
                end
            end
        end

        if not visited["__emitted:" .. key] then
            visited["__emitted:" .. key] = true
            order[#order + 1] = key
        end
    end

    for _, r in ipairs(roots or {}) do
        if type(r) == "table" then
            local k = r.key or r.node_id or r.output_key
            local intent = r.intent or defaultIntent
            if k then dfs(k, intent, 0) end
        elseif type(r) == "string" and r ~= "" then
            dfs(r, defaultIntent, 0)
        end
    end

    local keySet = {}
    for _, k in ipairs(order) do keySet[k] = true end
    return {
        keys = keySet,
        order = order,
        edges = edges,
        contracts = contracts,
        skipped_non_portable = util.keys(skippedNonPortable),
    }
end

-- Verify that a projected graph is strictly acyclic (used after `PlanNodeId -> OutputKey`
-- convergence to verify `BuildActionGraph`, `IdentityGraph`, and `InstalledRuntimeGraph`).
function M.verify_acyclic(nodesById, edgeGetter)
    local color = {} -- 0/nil=unvisited, 1=visiting, 2=done
    local stack = {}
    local function dfs(id)
        color[id] = 1
        stack[#stack + 1] = id
        local rec = nodesById[id]
        local deps = rec and edgeGetter(rec, id) or {}
        for _, depId in ipairs(deps) do
            if nodesById[depId] then
                if color[depId] == 1 then
                    local cycle = {}
                    for i = #stack, 1, -1 do
                        table.insert(cycle, 1, stack[i])
                        if stack[i] == depId then break end
                    end
                    cycle[#cycle + 1] = depId
                    return false, cycle
                elseif not color[depId] then
                    local ok, cyc = dfs(depId)
                    if not ok then return false, cyc end
                end
            end
        end
        stack[#stack] = nil
        color[id] = 2
        return true
    end

    for _, id in ipairs(util.keys(nodesById)) do
        if not color[id] then
            local ok, cyc = dfs(id)
            if not ok then return false, cyc end
        end
    end
    return true
end

-- Verify EVERY concrete port reference declared on `entry` (top-level deps, ALL modes including
-- `channel.provider`, ALL features both `default: true` AND `default: false`, and concrete
-- `stage0_fallback` / `provider_overrides` targets). Purely structural; skips `@capabilities`.
function M.check_declared_references(index, entry, opts)
    local findings = {}
    if not index or not entry then return findings end
    local doc = M.ensure_entry_doc(entry, opts)
    if not doc then return findings end
    local ownerId = tostring(entry.id or doc.port or "?")

    local function check_ref(rawItem, ctxLabel)
        if rawItem == nil then return end
        local p = features.parse_dep_spec(rawItem)
        if p.id ~= "" and not p.is_capability and not M.resolve_id(index, p.id) then
            findings[#findings + 1] = {
                code = "E_DANGLING_DEPENDENCY",
                owner = ownerId,
                context = ctxLabel,
                target = p.id,
                message = "E_DANGLING_DEPENDENCY: port '" .. ownerId .. "' (" .. ctxLabel
                          .. ") references unknown port '" .. p.id .. "'",
            }
        end
    end

    local function check_list(list, ctxLabel)
        for _, item in ipairs(list or {}) do
            check_ref(item, ctxLabel)
        end
    end

    local function check_override_map(tbl, ctxLabel)
        if type(tbl) ~= "table" then return end
        for _, k in ipairs(util.keys(tbl)) do
            local v = tbl[k]
            if type(v) == "string" and v ~= "" then
                check_ref(v, ctxLabel .. "." .. tostring(k))
            elseif type(v) == "table" then
                local cand = v.provider or v.port or v.id
                if type(cand) == "string" and cand ~= "" then
                    check_ref(cand, ctxLabel .. "." .. tostring(k))
                end
            end
        end
    end

    check_list(doc.build_dependencies, "build_dependencies")
    check_list(doc.consume_dependencies, "consume_dependencies")
    check_list(doc.runtime_dependencies, "runtime_dependencies")
    check_override_map(doc.provider_overrides, "provider_overrides")
    if type(doc.raw) == "table" then
        check_override_map(doc.raw.stage0_fallback, "stage0_fallback")
        check_override_map(doc.raw.stage0_dep_overrides, "stage0_dep_overrides")
    end

    for _, mName in ipairs(util.keys(doc.modes or {})) do
        local mDef = doc.modes[mName]
        if type(mDef) == "table" then
            check_list(mDef.build_dependencies, "modes." .. mName .. ".build_dependencies")
            check_list(mDef.consume_dependencies, "modes." .. mName .. ".consume_dependencies")
            check_list(mDef.runtime_dependencies, "modes." .. mName .. ".runtime_dependencies")
            check_override_map(mDef.provider_overrides, "modes." .. mName .. ".provider_overrides")
            if type(mDef.channel) == "table" and type(mDef.channel.provider) == "string" and mDef.channel.provider ~= "" then
                check_ref(mDef.channel.provider, "modes." .. mName .. ".channel.provider")
            end
        end
    end

    for _, fName in ipairs(util.keys(doc.features or {})) do
        local fDef = doc.features[fName]
        if type(fDef) == "table" then
            local defTag = (fDef.default == true) and "default=true" or "default=false"
            local base = "features." .. fName .. "[" .. defTag .. "]"
            check_list(fDef.build_requires, base .. ".build_requires")
            check_list(fDef.consume_requires, base .. ".consume_requires")
            check_list(fDef.runtime_requires, base .. ".runtime_requires")
        end
    end

    return findings
end

return M
