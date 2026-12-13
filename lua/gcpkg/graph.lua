-- gcpkg.graph -- 4-Tuple Pure Dependency DAG Engine, 6-Level `@cap{traits}`
-- Resolution, Nix-Style `provider_stack` Bootstrap Cycle Breaking, and
-- Single-Link-Closure Diamond Convergence.
--
-- Microkernel purity invariants:
--   - Node identity is the exact 4-tuple:
--       `port_id .. "@" .. resolved_version .. "#" .. mode_and_feature_hash .. "/" .. target_profile_id`
--   - Planning reads ONLY `features.yaml` (ZERO `build.lua` execution!).
--   - ZERO business domain concepts: NEVER inspects `source`, `url`, `tar`, `zip`,
--     `git`, `patch`, `flash`, `os`/`arch` names, or `RING`.
--   - Enforces Red Line 5 (`E_PORT_MISSING_BEHAVIOR_LUA`), Boundary #11 (`provider_stack`),
--     Boundary #35/#38 (`E_DIAMOND_VERSION_CONFLICT` / `E_DIAMOND_FEATURE_CONFLICT`),
--     Boundary #43 (`E_CHANNEL_TRIPLET_MISMATCH`), Boundary #78 (project overrides).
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

-- Lazily load `features.yaml` for a remote registry entry (Phase A planning: ZERO build.lua fetched!).
function M.ensure_entry_doc(entry, opts)
    if not entry then return nil end
    if entry.doc then return entry.doc end
    if entry.remote and entry.registry and entry.registry.provider then
        local prov = entry.registry.provider
        if type(prov.fetch_features) ~= "function" then
            error("E_REGISTRY_PROTOCOL_NOT_INSTALLED: registry provider for '"
                  .. tostring(entry.registry.scheme) .. "://' does not implement fetch_features()")
        end
        local featPathOrYaml = prov.fetch_features(entry.registry.spec, entry.id, entry.remote_version, opts or {})
        if type(featPathOrYaml) == "string" then
            if fs.isfile(featPathOrYaml) then
                entry.doc = features.load(util.dirname(featPathOrYaml))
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
            and { util.join(opts.store.cache, "registry") }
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

        local scanned = gcpkg.sys.scan_ports({ rootDir }) or {}
        for _, item in ipairs(scanned) do
            local dir = item.dir
            local doc = features.load(dir)
            local relId = item.id
            -- Canonical ID prefixes with root folder name (`plugins/...`, `sys-ports/...`, `ports/...`)
            -- unless `doc.port` already carries it or root is a custom test root.
            local canonId = (doc and doc.port and doc.port ~= "") and tostring(doc.port)
                            or ((rootName == "plugins" or rootName == "sys-ports" or rootName == "ports")
                                and (rootName .. "/" .. relId) or relId)

            if not byId[canonId] then
                local entry = {
                    id = canonId,
                    rel_id = relId,
                    dir = dir,
                    root = rootDir,
                    root_name = rootName,
                    doc = doc,
                    has_build = item.has_build == true,
                    has_features = item.has_features == true,
                    has_plugin = item.has_plugin == true,
                    has_use = item.has_use == true,
                    has_run = item.has_run == true,
                }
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
                        }
                    end
                end
            end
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
    }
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
            local doc = e.doc
            local rmeta = e.registry and e.registry.meta or nil
            local desc = (doc and doc.description) and tostring(doc.description)
                         or (rmeta and rmeta.description and tostring(rmeta.description) or "")
            local ver = (doc and doc.version) and tostring(doc.version)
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
-- Resolution priority (highest -> lowest):
--   1. Current node's own `provider_overrides` (`features.yaml`)
--   2. Active DFS `provider_stack` bootstrap frame (breaks transitive self-hosting cycles!)
--   3. CLI `--provider @cap=<port>`
--   4. Project `gcpkg.yaml` `providers:`
--   5. Store `config.yaml` `providers:`
--   6. Default matching candidate whose `when:` / `host_when:` and `traits` satisfy request
local function resolve_capability(index, depSpec, ctx)
    local cap = depSpec.id
    local req = { cap = cap, traits = depSpec.traits or {} }
    local targetFacts = ctx.target_facts or {}
    local hostFacts = ctx.host_facts or {}

    local function check_candidate(portId)
        if not portId or portId == "" then return nil end
        local parsed = features.parse_dep_spec(portId)
        local resolved = M.resolve_id(index, parsed.id)
        if not resolved then
            error("E_CAPABILITY_UNRESOLVED: provider '" .. tostring(portId) .. "' for capability '"
                  .. cap .. "' does not exist in configured --ports roots")
        end
        local entry = index.by_id[resolved]
        local doc = entry.doc
        if doc then
            if not features.eval_when(doc.when, targetFacts) or not features.eval_when(doc.host_when, hostFacts) then
                return nil
            end
            for _, prov in ipairs(doc.provides or {}) do
                if features.capability_satisfies(prov, req) then
                    return resolved, parsed
                end
            end
            -- Explicit override may point directly to a port whose mode/traits match; allow if cap matched or explicit.
            return resolved, parsed
        end
        return resolved, parsed
    end

    -- Priority 1: Node's own `provider_overrides`
    if ctx.node_overrides and ctx.node_overrides[cap] then
        local r, p = check_candidate(ctx.node_overrides[cap])
        if r then return r, p end
    end
    -- Priority 2: Active DFS `provider_stack` frames (topmost frame wins)
    for i = #(ctx.provider_stack or {}), 1, -1 do
        local frame = ctx.provider_stack[i]
        if frame[cap] then
            local r, p = check_candidate(frame[cap])
            if r then return r, p end
        end
    end
    -- Priority 3: CLI `--provider`
    if ctx.cli_providers and ctx.cli_providers[cap] then
        local r, p = check_candidate(ctx.cli_providers[cap])
        if r then return r, p end
    end
    -- Priority 4: Project `gcpkg.yaml` `providers:`
    if ctx.project_providers and ctx.project_providers[cap] then
        local r, p = check_candidate(ctx.project_providers[cap])
        if r then return r, p end
    end
    -- Priority 5: Store `config.yaml` `providers:`
    if ctx.store_providers and ctx.store_providers[cap] then
        local r, p = check_candidate(ctx.store_providers[cap])
        if r then return r, p end
    end
    -- Priority 6: Unique/deterministic default provider matching `when`/`host_when` & `traits`
    local matches = {}
    for _, cand in ipairs(index.by_cap[cap] or {}) do
        local doc = cand.doc
        if features.capability_satisfies(cand.provides_entry, req)
           and features.eval_when(doc and doc.when, targetFacts)
           and features.eval_when(doc and doc.host_when, hostFacts) then
            matches[#matches + 1] = cand.port_id
        end
    end
    if #matches == 1 then
        return matches[1], nil
    elseif #matches > 1 then
        -- Prefer candidate marked `default_provider: true` if exactly one exists.
        local defs = {}
        for _, pid in ipairs(matches) do
            local d = index.by_id[pid].doc
            if d and d.raw and d.raw.default_provider == true then
                defs[#defs + 1] = pid
            end
        end
        if #defs == 1 then return defs[1], nil end
        error("E_CAPABILITY_UNRESOLVED: capability '" .. depSpec.raw
              .. "' has multiple matching providers (" .. table.concat(matches, ", ")
              .. "); select one via --provider " .. cap .. "=<port>")
    end
    error("E_CAPABILITY_UNRESOLVED: no provider found in --ports for capability '" .. depSpec.raw .. "'")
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

    local nodes = {}         -- nodeId -> node record
    local visiting = {}      -- nodeId -> true (active DFS stack for exact cycle detection)
    local visited = {}       -- nodeId -> true
    local order = {}         -- post-order topological list of node records
    local providerStack = {} -- Nix-style DFS stack frames for transitive bootstrap breaking
    local rootOverrides = opts._root_overrides or {}
    local currentRootIdx = 0

    -- Pre-load installed store manifests once when `opts.store` is provided
    -- (for installed-fresh `build_deps` pruning and multi-version range fallback).
    local storeManifests = nil
    local busMod = nil
    local currentHostId = nil
    if opts.store then
        local storeMod = require("gcpkg.store")
        busMod = require("gcpkg.bus")
        storeManifests = storeMod.all_manifests(opts.store)
        currentHostId = storeMod.host_id()
    end

    local function family_root_dir(entry)
        if not entry or not entry.dir then return nil end
        local d = entry.dir
        local rel = tostring(entry.rel_id or "")
        local depth = 0
        for _ in rel:gmatch("/") do depth = depth + 1 end
        for _ = 1, depth do d = util.dirname(d) end
        return d
    end

    local function quick_port_hash(entry)
        if not entry or not entry.dir or entry.remote then return nil end
        local dir = entry.dir
        local familyDir = family_root_dir(entry)
        local files = fs.walk_files(dir) or {}
        table.sort(files)
        local parts = {}
        for _, rel in ipairs(files) do
            if not rel:match("^examples/") and not rel:match("^test/") then
                parts[#parts + 1] = rel .. ":" .. (fs.sha256_file(util.join(dir, rel)) or "")
            end
        end
        if familyDir and familyDir ~= dir then
            for _, shared in ipairs({ "_common.lua", "platform_macros.yaml", "facts.yaml" }) do
                local sp = util.join(familyDir, shared)
                if fs.isfile(sp) then
                    parts[#parts + 1] = "__family/" .. shared .. ":" .. (fs.sha256_file(sp) or "")
                end
            end
        end
        return util.short_hash(table.concat(parts, "\n"), 16)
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

    local function find_fresh_installed_manifest(entry, resolvedId, effVer, verReq, solved, effArgs, effDefines, ovSig, currentProfileId, runtimeDepNodes)
        if not storeManifests or opts.force or not entry or entry.remote then return nil end
        local pHash = quick_port_hash(entry)
        if not pHash then return nil end
        for _, k in ipairs(util.keys(storeManifests)) do
            local m = storeManifests[k]
            if m and m.name == resolvedId
               and tostring(m.version or "") == tostring(effVer)
               and tostring(m.mode or "") == tostring(solved.mode)
               and tostring(m.profile_id or "") == tostring(currentProfileId)
               and tostring(m.content_hash or "") == pHash
               and same_string_list(m.features or {}, solved.active_list or {})
               and same_string_list(m.args or {}, effArgs or {})
               and same_string_list(m.defines or {}, effDefines or {})
               and tostring(m.override_sig or "") == tostring(ovSig or "")
               and busMod.verify_runtime_closure(storeManifests, k) then
                -- Verify machine identity, liveness, and actual_version constraint for host-bound system manifests.
                local alive = true
                if m.scope == "system" then
                    if currentHostId and m.host_id and m.host_id ~= "" and m.host_id ~= currentHostId then
                        alive = false
                    end
                    if alive and verReq and verReq ~= "" and verReq ~= "*" then
                        local actual = m.actual_version or m.version
                        if actual and not version.satisfies(actual, verReq) then
                            alive = false
                        end
                    end
                    if alive then
                        for _, lp in ipairs(m.liveness_paths or {}) do
                            if not fs.exists(lp) then alive = false; break end
                        end
                    end
                end
                -- Verify every planned runtime_dep matches this manifest's recorded runtime_deps!
                if alive then
                    local mRtKeys = {}
                    for _, rk in ipairs(m.runtime_deps or {}) do mRtKeys[rk] = true end
                    local rtOk = true
                    for _, rNode in ipairs(runtimeDepNodes or {}) do
                        if rNode.reuse_manifest then
                            if not mRtKeys[rNode.reuse_manifest.key] then rtOk = false; break end
                        else
                            -- Runtime dep itself is not reused (will be freshly built), so do NOT reuse parent!
                            rtOk = false; break
                        end
                    end
                    if rtOk then
                        -- Also invalidate reuse if any still-installed `cache_impact=build` build_dep
                        -- had its port definition modified on disk (preserves Mechanism 5 cache invalidation
                        -- while still allowing pruned reuse after uninstalling Stage-0 transport tools!).
                        local bOk = true
                        for _, bk in ipairs(m.build_deps or {}) do
                            local bm = storeManifests[bk]
                            if bm and (bm.cache_impact or "build") ~= "transport" and bm.name then
                                local bEntry = index.by_id[bm.name]
                                if bEntry and not bEntry.remote then
                                    local curBh = quick_port_hash(bEntry)
                                    if curBh and tostring(bm.content_hash or "") ~= curBh then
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

    local function apply_version_source_override(doc, solved, effVer)
        if not doc or not solved or not solved.mode_def then return end
        -- Deep-copy `mode_def` so multi-version nodes of the same port NEVER alias/clobber each other's `source`!
        solved.mode_def = util.deepcopy(solved.mode_def)
        local md = solved.mode_def
        local vEntry = type(doc.versions) == "table" and doc.versions[effVer] or nil
        if type(vEntry) == "table" then
            if type(vEntry.source) == "table" then
                md.source = util.merge(md.source or {}, util.deepcopy(vEntry.source))
                if type(md.raw) == "table" then
                    md.raw.source = util.deepcopy(md.source)
                end
            end
        elseif effVer ~= doc.version then
            local tpl = (type(md.raw) == "table" and type(md.raw.url_template) == "string" and md.raw.url_template ~= "" and md.raw.url_template)
                        or (type(doc.raw) == "table" and type(doc.raw.url_template) == "string" and doc.raw.url_template ~= "" and doc.raw.url_template)
                        or nil
            if tpl and type(md.source) == "table" then
                local maj, min = effVer:match("^(%d+)%.(%d+)")
                local expandedUrl = tpl
                    :gsub("{version_underscore}", effVer:gsub("%.", "_"))
                    :gsub("{version}", effVer)
                    :gsub("{major}", maj or "")
                    :gsub("{minor}", min or "")
                md.source = util.deepcopy(md.source)
                md.source.url = expandedUrl
                md.source.sha256 = nil
                if type(md.raw) == "table" then
                    md.raw.source = util.deepcopy(md.source)
                end
            end
        end
    end

    local function has_buildable_version_source(doc, modeDef, ver)
        if not doc or not ver then return false end
        if tostring(doc.version or "") == tostring(ver) then return true end
        if type(doc.versions) == "table" and doc.versions[ver] ~= nil then return true end
        local tpl = (modeDef and type(modeDef.raw) == "table" and type(modeDef.raw.url_template) == "string" and modeDef.raw.url_template ~= "")
                    or (type(doc.raw) == "table" and type(doc.raw.url_template) == "string" and doc.raw.url_template ~= "")
        if tpl then
            return (doc.version_range == nil or doc.version_range == "")
                   or version.satisfies(ver, doc.version_range)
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
            if cand.port_id ~= (entry and entry.id) and cand.doc and cand.doc.raw and cand.doc.raw.stage0 == true then
                return cand.port_id
            end
        end
        return nil
    end

    local function visit_spec(depSpec, currentProfileId, currentFacts, capOrigin)
        local parsed = type(depSpec) == "table" and depSpec.id and depSpec or features.parse_dep_spec(depSpec)
        local resolvedId = nil
        local capExtra = nil
        if parsed.is_capability then
            resolvedId, capExtra = resolve_capability(index, parsed, {
                target_facts = currentFacts,
                host_facts = hostFacts,
                node_overrides = opts._current_node_overrides,
                provider_stack = providerStack,
                cli_providers = opts.cli_providers,
                project_providers = opts.project_providers,
                store_providers = opts.store_providers,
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

        -- Merge Store options + project/CLI overrides + active `provider_stack` bootstrap dep_overrides
        -- + per-root link-closure convergence overrides (isolated per root!).
        local storeOptMap = opts.store_options or {}
        local stOv = storeOptMap[resolvedId] or storeOptMap[entry.rel_id] or {}
        local baseOv = overrides[resolvedId] or overrides[entry.rel_id] or {}
        local rOvMap = rootOverrides[currentRootIdx] or {}
        local rOv = rOvMap[resolvedId .. "/" .. currentProfileId] or rOvMap[resolvedId] or {}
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

        -- Tier 0 Exact Installed Artifact Pin (`--pin <port>=<manifest_key>` > project `pins:` > Store `pins:`):
        -- Binds directly to the EXACT already-installed Store slot (whether compiled with custom flags
        -- or one of multiple coexisting `external` installations on this host!) after full safety validation.
        local activePinKey = nil
        if next(pStackDepOv) == nil and not opts.force then
            for _, pmap in ipairs({ opts.cli_pins, opts.project_pins, opts.store_pins }) do
                if type(pmap) == "table" then
                    local pk = pmap[resolvedId] or pmap[entry.rel_id]
                    if type(pk) == "string" and pk ~= "" then activePinKey = pk; break end
                end
            end
        end
        if activePinKey then
            local pm = storeManifests and storeManifests[activePinKey] or nil
            if not pm then
                error("E_PIN_NOT_FOUND: pinned manifest key '" .. activePinKey .. "' for '" .. resolvedId
                      .. "' is not installed in store")
            end
            if pm.name ~= resolvedId then
                error("E_PIN_MISMATCH: pinned manifest '" .. activePinKey .. "' belongs to '"
                      .. tostring(pm.name) .. "', expected '" .. resolvedId .. "'")
            end
            local okCl, errCl = busMod.verify_runtime_closure(storeManifests, activePinKey)
            if not okCl then
                error("E_BROKEN_PLUGIN_DEPENDENCY: pinned manifest '" .. activePinKey .. "' has broken closure: " .. tostring(errCl))
            end
            if pm.profile_id and pm.profile_id ~= "" and pm.profile_id ~= "host" and pm.profile_id ~= currentProfileId then
                error("E_CHANNEL_TRIPLET_MISMATCH: pinned manifest '" .. activePinKey .. "' has profile '"
                      .. tostring(pm.profile_id) .. "', required '" .. tostring(currentProfileId) .. "'")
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
               and not version.satisfies(pinVer, parsed.version_req)
               and not version.satisfies(pm.version or "0", parsed.version_req) then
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
            local pinNid = M.node_id(resolvedId, pm.version or "0", "pin-" .. util.short_hash(activePinKey, 8), currentProfileId)
            if visited[pinNid] then return nodes[pinNid] end
            local function materialize_pinned_subtree(mKey)
                local mObj = storeManifests and storeManifests[mKey]
                if not mObj then return nil end
                local mNid = M.node_id(mObj.name or mKey, mObj.version or "0", "pin-" .. util.short_hash(mKey, 8), mObj.profile_id or currentProfileId)
                if nodes[mNid] then return mNid end
                local childIds = {}
                for _, rk in ipairs(mObj.runtime_deps or {}) do
                    local cNid = materialize_pinned_subtree(rk)
                    if cNid and not util.contains(childIds, cNid) then childIds[#childIds + 1] = cNid end
                end
                local mEntry = index.by_id[mObj.name]
                local mDoc = mEntry and mEntry.doc or nil
                local pNode = {
                    node_id = mNid,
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
                    mode_feature_hash = "pin-" .. util.short_hash(mKey, 8),
                    mode_feature_sig = "pin=" .. mKey,
                    profile_id = mObj.profile_id or currentProfileId,
                    exports_link_artifacts = (mObj.exports_link_artifacts ~= nil) and (mObj.exports_link_artifacts == true) or features.exports_link_artifacts(mDoc),
                    cache_impact = mObj.cache_impact or (mDoc and mDoc.cache_impact) or "build",
                    build_deps = {},
                    runtime_deps = childIds,
                    runtime_edge_reqs = {},
                    reuse_manifest = mObj,
                    args = util.deepcopy(mObj.args or {}),
                    defines = util.deepcopy(mObj.defines or {}),
                    ext_opts = util.deepcopy(mObj.ext_opts or {}),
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

        -- Resolve mode & features FIRST so we know whether `scope == "system"` vs `"store"`
        -- when validating buildable versions (prevents silently building `doc.version` under a fake version tag!).
        local solved = features.resolve(doc, {
            mode = effMode,
            features = effFeats,
            target_facts = currentFacts,
            host_facts = hostFacts,
        })

        -- Deterministic multi-version selection (Boundary #62 & #83):
        --   1. Explicit override / per-root diamond convergence pin (checked against `version_req`)
        --   2. Exact `version_req` (e.g. `port@1.2.13`):
        --      - For `scope == "store"`: MUST exist in `doc.version`, `doc.versions`, or `url_template`+`version_range`!
        --      - For `scope == "system"`: validated against `doc.version_range` (and probed `actual_version` at bind time!).
        --   3. Range `version_req` (e.g. `>=1.2.0,<1.3.0`): selected from catalog (default preferred, else highest).
        --   4. Unconstrained -> canonical `doc.version` (Store history NEVER hijacks unconstrained ports!).
        local effVer
        local verReq = parsed.version_req
        local exactReq = version.is_exact(verReq)
        if solved.mode_def.scope == "system" then
            -- A single machine can host MULTIPLE coexisting `external` installations (e.g.
            -- `/usr/lib/llvm-17`, `/usr/lib/llvm-20`, `/usr/lib/llvm-23`, or `/usr/bin/7z` vs
            -- `/opt/7z-26/7zz`). Keep exact requested version `exactReq` distinct when given
            -- (and distinct `ext_root`/`ext_bin`/`ext_id` via `variantHash`), while verifying
            -- probed `actual_version` against `doc.version_range` and ALL incoming `version_reqs`!
            if exactReq and doc.version_range and doc.version_range ~= ""
               and not version.satisfies(exactReq, doc.version_range) then
                error("E_VERSION_UNSAT: requested version '" .. exactReq .. "' of '" .. resolvedId
                      .. "' is outside supported version_range '" .. tostring(doc.version_range) .. "'")
            end
            if ov.version and ov.version ~= "" then
                if verReq and verReq ~= "" and not version.satisfies(tostring(ov.version), verReq) then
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
            if verReq and verReq ~= "" and not version.satisfies(effVer, verReq) then
                error("E_DIAMOND_VERSION_CONFLICT: port '" .. resolvedId .. "' pinned version '"
                      .. effVer .. "' does not satisfy constraint '" .. verReq .. "'")
            end
        elseif exactReq then
            if not has_buildable_version_source(doc, solved.mode_def, exactReq) then
                error("E_VERSION_UNSAT: requested version '" .. exactReq .. "' of '" .. resolvedId
                      .. "' in mode='" .. solved.mode .. "' is not defined in `versions:` and port has no `url_template` "
                      .. "(refusing to silently build default version '" .. tostring(doc.version) .. "' as '" .. exactReq .. "')")
            end
            effVer = exactReq
        elseif verReq and verReq ~= "" and verReq ~= "*" then
            local catVers, storeVers = catalog_versions(doc, resolvedId, currentProfileId)
            effVer = version.select(catVers, { verReq }, doc.version)
            if not effVer then
                effVer = version.select(storeVers, { verReq }, nil)
            end
            if not effVer then
                error("E_VERSION_UNSAT: no available version of '" .. resolvedId
                      .. "' satisfies constraint '" .. verReq .. "' (catalog: "
                      .. table.concat(catVers, ", ") .. ")")
            end
        else
            effVer = doc.version or "0"
        end
        if solved.mode_def.scope ~= "system" and not has_buildable_version_source(doc, solved.mode_def, effVer) then
            error("E_VERSION_UNSAT: resolved version '" .. effVer .. "' of '" .. resolvedId
                  .. "' in mode='" .. solved.mode .. "' has no source entry in `versions:` and no `url_template`")
        end
        apply_version_source_override(doc, solved, effVer)

        -- Boundary #43: `scope: system` modes (apt/dnf/brew/external) cannot be cross-built
        -- for a different target profile than the host profile.
        if solved.mode_def.scope == "system" and currentProfileId ~= hostProfileId then
            error("E_CHANNEL_TRIPLET_MISMATCH: port '" .. resolvedId .. "' mode='" .. solved.mode
                  .. "' has scope=system and cannot satisfy target profile '" .. tostring(currentProfileId)
                  .. "' on host profile '" .. tostring(hostProfileId) .. "'")
        end

        local effArgs = util.concat(solved.args, ov.args or {})
        local effDefines = util.concat(solved.defines, ov.defines or {})

        -- Distinguish nodes cleanly across:
        --   1. `mode_feature_hash` (mode + active features)
        --   2. Custom `args` / `defines` overrides (prevents detail-setting collisions!)
        --   3. Per-root diamond convergence overrides (prevents Root 1's `libcurl(zlib@1.2.13)`
        --      from leaking into Root 2's `libcurl(zlib@1.3.1)` via `visited[nid]`!)
        --   4. Active `provider_stack` frames for `@cap` deps (Boundary #11).
        local variantParts = { solved.mode_feature_hash }
        if #effArgs > 0 then
            variantParts[#variantParts + 1] = "args=" .. table.concat(util.sorted_list(effArgs), ",")
        end
        if #effDefines > 0 then
            variantParts[#variantParts + 1] = "defs=" .. table.concat(util.sorted_list(effDefines), ",")
        end
        if ovSig ~= "" then
            variantParts[#variantParts + 1] = "ov=" .. ovSig
        end
        if next(pStackDepOv) ~= nil then
            local bParts = {}
            for _, bk in ipairs(util.keys(pStackDepOv)) do bParts[#bParts + 1] = bk .. "=" .. tostring(pStackDepOv[bk]) end
            variantParts[#variantParts + 1] = "bov=" .. table.concat(bParts, ";")
        end
        if next(rOvMap) ~= nil then
            local rParts = {}
            for _, rk in ipairs(util.keys(rOvMap)) do
                local rv = rOvMap[rk]
                rParts[#rParts + 1] = rk .. ":" .. tostring(rv.version or "") .. ":" .. tostring(rv.mode or "")
                                      .. ":" .. table.concat(util.sorted_list(rv.features or {}), "+")
            end
            variantParts[#variantParts + 1] = "rov=" .. table.concat(rParts, ";")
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
                            flat[k] = tostring(v)
                        end
                    end
                end
                local hasCapDep = false
                for _, d in ipairs(solved.build_deps) do if d.is_capability then hasCapDep = true; break end end
                if not hasCapDep then
                    for _, d in ipairs(solved.runtime_deps) do if d.is_capability then hasCapDep = true; break end end
                end
                local hasDepOv = false
                for _, d in ipairs(solved.runtime_deps) do
                    if flat["dep:" .. d.id] then hasDepOv = true; break end
                end
                if hasCapDep or hasDepOv then
                    local parts = {}
                    for _, k in ipairs(util.keys(flat)) do parts[#parts + 1] = k .. "=" .. tostring(flat[k]) end
                    variantParts[#variantParts + 1] = "pstack=" .. table.concat(parts, ";")
                end
            end
        local variantHash = (#variantParts == 1) and variantParts[1]
                            or util.short_hash(table.concat(variantParts, "|"), 8)

        local nid = M.node_id(resolvedId, effVer, variantHash, currentProfileId)
        if visited[nid] then
            local prevNode = nodes[nid]
            if verReq and verReq ~= "" and verReq ~= "*" and prevNode then
                prevNode.version_reqs = prevNode.version_reqs or {}
                if not util.contains(prevNode.version_reqs, verReq) then
                    prevNode.version_reqs[#prevNode.version_reqs + 1] = verReq
                end
                -- Static contradiction check for `scope == "system"` nodes receiving two incompatible exact pins:
                if prevNode.mode_def and prevNode.mode_def.scope == "system" then
                    local exactSeen = nil
                    for _, rq in ipairs(prevNode.version_reqs) do
                        local ex = version.is_exact(rq)
                        if ex then
                            if exactSeen and version.compare(exactSeen, ex) ~= 0 then
                                error("E_DIAMOND_VERSION_CONFLICT: system port '" .. resolvedId
                                      .. "' received incompatible exact version constraints: " .. exactSeen .. " vs " .. ex)
                            end
                            exactSeen = ex
                        end
                    end
                    if exactSeen then
                        for _, rq in ipairs(prevNode.version_reqs) do
                            if not version.satisfies(exactSeen, rq) then
                                error("E_DIAMOND_VERSION_CONFLICT: system port '" .. resolvedId
                                      .. "' version '" .. exactSeen .. "' violates sibling constraint '" .. rq .. "'")
                            end
                        end
                    end
                    -- If `prevNode` was marked reusable, verify its installed `actual_version` satisfies the new `verReq`!
                    if prevNode.reuse_manifest then
                        local actual = prevNode.reuse_manifest.actual_version or prevNode.reuse_manifest.version
                        if actual and not version.satisfies(actual, verReq) then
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
            error("E_DEPENDENCY_CYCLE: cyclic dependency detected at node '" .. nid .. "'")
        end
        visiting[nid] = true

        -- Push Nix-style `provider_stack` frame for ALL capabilities provided by this node
        -- (BOTH when entered via `@cap` AND when entered directly!) so self-hosting installs
        -- with `--provider @cap=<self>[mode=source]` NEVER self-cycle!
        local pushedFrame = false
        if capOrigin or (type(doc.provides) == "table" and #doc.provides > 0) then
            local frame = {}
            if capOrigin then
                local fbMain = find_stage0_fallback(capOrigin, entry, solved)
                if fbMain then frame[capOrigin] = fbMain end
            end
            for _, item in ipairs(doc.provides or {}) do
                local c = type(item) == "string" and item or (type(item) == "table" and item.cap)
                if type(c) == "string" and c ~= "" and not frame[c] then
                    local fb = find_stage0_fallback(c, entry, solved)
                    if fb then frame[c] = fb end
                end
            end
            local depOv = (solved.mode_def and solved.mode_def.stage0_dep_overrides) or doc.stage0_dep_overrides
            if type(depOv) == "table" and next(depOv) ~= nil then
                frame._dep_overrides = util.deepcopy(depOv)
                -- When an adapter plugin itself is the Stage-0 fallback (via `stage0_dep_overrides`
                -- switching its backing port to `mode=external`), map its own caps back to `entry.id`
                -- inside the frame so its `runtime_deps` (building from source) resolve `@cap` to the
                -- distinct Stage-0 bootstrap variant of this same plugin!
                for _, item in ipairs(doc.provides or {}) do
                    local c = type(item) == "string" and item or (type(item) == "table" and item.cap)
                    if type(c) == "string" and c ~= "" and not frame[c] then
                        frame[c] = entry.id
                    end
                end
            end
            if next(frame) ~= nil then
                providerStack[#providerStack + 1] = frame
                pushedFrame = true
            end
        end

        local prevOverrides = opts._current_node_overrides
        opts._current_node_overrides = solved.provider_overrides

        local buildDepIds = {}
        local runtimeDepIds = {}
        local runtimeDepNodes = {}
        local runtimeEdgeReqs = {} -- childNodeId -> list of version_req strings

        local removeSet = {}
        for _, r in ipairs(ov.remove_dependencies or {}) do removeSet[tostring(r)] = true end

        local function is_removed(spec)
            return removeSet[spec.id] or removeSet[spec.raw]
        end

        local function record_rt(child, spec)
            if not util.contains(runtimeDepIds, child.node_id) then
                runtimeDepIds[#runtimeDepIds + 1] = child.node_id
                runtimeDepNodes[#runtimeDepNodes + 1] = child
            end
            if spec and spec.version_req and spec.version_req ~= "" then
                local list = runtimeEdgeReqs[child.node_id]
                if not list then list = {}; runtimeEdgeReqs[child.node_id] = list end
                list[#list + 1] = spec.version_req
            end
        end

        -- 1. Visit `runtime_dependencies` FIRST (binds to `currentProfileId` + `currentFacts`).
        for _, rSpec in ipairs(solved.runtime_deps) do
            if not is_removed(rSpec) then
                local child = visit_spec(rSpec, currentProfileId, currentFacts, nil)
                record_rt(child, rSpec)
            end
        end

        -- Classify shorthand `dependencies` so runtime link deps are visited before reuse check.
        local compatBuildSpecs = {}
        for _, cSpec in ipairs(solved.compat_deps) do
            if not is_removed(cSpec) then
                local targetIsLink = true
                if not cSpec.is_capability then
                    local cid = M.resolve_id(index, cSpec.id)
                    if cid and index.by_id[cid] then
                        targetIsLink = features.exports_link_artifacts(index.by_id[cid].doc)
                    end
                else
                    targetIsLink = false
                end
                if targetIsLink then
                    local child = visit_spec(cSpec, currentProfileId, currentFacts, nil)
                    record_rt(child, cSpec)
                else
                    compatBuildSpecs[#compatBuildSpecs + 1] = cSpec
                end
            end
        end

        -- Project-level `add_dependencies` override (Boundary #78).
        for _, extraRaw in ipairs(ov.add_dependencies or {}) do
            local eSpec = features.parse_dep_spec(extraRaw)
            local child = visit_spec(eSpec, currentProfileId, currentFacts, nil)
            record_rt(child, eSpec)
        end

        -- 2. Installed-fresh `build_deps` pruning: if this exact node & all its runtime_deps
        -- are ALREADY installed & up-to-date in `opts.store`, skip expanding `build_deps` so
        -- Stage-0 `external` bootstrap tools are NEVER re-pulled once Stage-2 source providers
        -- have replaced them!
        local reuseManifest = find_fresh_installed_manifest(entry, resolvedId, effVer, verReq, solved, effArgs, effDefines, ovSig, currentProfileId, runtimeDepNodes)
        if not reuseManifest then
            -- Crossing a `build_deps` boundary enters an independent host build subtree:
            -- NEVER let the target root's `runtime_deps` diamond convergence `rootOverrides`
            -- leak into build plugins/tools!
            local savedRootIdx = currentRootIdx
            currentRootIdx = 0
            local okB, bErr = pcall(function()
                for _, bSpec in ipairs(solved.build_deps) do
                    if not is_removed(bSpec) then
                        local child = visit_spec(bSpec, hostProfileId, hostFacts, nil)
                        if not util.contains(buildDepIds, child.node_id) then
                            buildDepIds[#buildDepIds + 1] = child.node_id
                        end
                    end
                end
                for _, cSpec in ipairs(compatBuildSpecs) do
                    local child = visit_spec(cSpec, hostProfileId, hostFacts, nil)
                    if not util.contains(buildDepIds, child.node_id) then
                        buildDepIds[#buildDepIds + 1] = child.node_id
                    end
                end
            end)
            currentRootIdx = savedRootIdx
            if not okB then
                opts._current_node_overrides = prevOverrides
                if pushedFrame then providerStack[#providerStack] = nil end
                visiting[nid] = nil
                error(bErr, 0)
            end
        end

        opts._current_node_overrides = prevOverrides
        if pushedFrame then
            providerStack[#providerStack] = nil
        end

        local node = {
            node_id = nid,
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
            profile_id = currentProfileId,
            exports_link_artifacts = features.exports_link_artifacts(doc),
            cache_impact = doc.cache_impact or "build",
            build_deps = buildDepIds,
            runtime_deps = runtimeDepIds,
            runtime_edge_reqs = runtimeEdgeReqs,
            reuse_manifest = reuseManifest,
            args = effArgs,
            defines = effDefines,
            ext_opts = extOpts,
            override_sig = ovSig,
            override = ov,
        }
        nodes[nid] = node
        visiting[nid] = nil
        visited[nid] = true
        order[#order + 1] = node
        return node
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

    -- Per-root single-link-closure diamond convergence validation (Boundaries #14, #35, #38, #62, #83):
    --   1. Scoped STRICTLY per root `idx` (never mutates sibling roots or `build_deps`!).
    --   2. Same `(port_id, profile_id)` with different versions -> intersect ALL incoming
    --      `version_req` constraints in this link closure against catalog candidates; if a
    --      common version satisfies all edges, converge ONLY this root; else E_DIAMOND_VERSION_CONFLICT!
    --   3. Same `(port_id, version, mode, profile_id)` with different compatible additive features ->
    --      converge ONLY this root upward to feature union; incompatible -> E_DIAMOND_FEATURE_CONFLICT!
    local nextRootOverrides = util.deepcopy(rootOverrides)
    local needsReplan = false

    for rIdx, rid in ipairs(rootIds) do
        local bySlot = {} -- slot -> { nodes = {}, reqs = {} }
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
            for _, depId in ipairs(n.runtime_deps) do
                local reqs = n.runtime_edge_reqs and n.runtime_edge_reqs[depId] or nil
                if reqs and #reqs > 0 then
                    for _, rq in ipairs(reqs) do collect_link_closure(depId, rq) end
                else
                    collect_link_closure(depId, nil)
                end
            end
        end
        collect_link_closure(rid, rootReqVer[rIdx])

        for slot, bucket in pairs(bySlot) do
            if #bucket.nodes > 1 then
                local first = bucket.nodes[1]
                local diffVer, diffMode = false, false
                local vers = { first.version }
                for i = 2, #bucket.nodes do
                    local cur = bucket.nodes[i]
                    if cur.version ~= first.version then diffVer = true; vers[#vers + 1] = cur.version end
                    if cur.mode ~= first.mode then diffMode = true end
                end
                if diffVer then
                    local catVers, storeVers = catalog_versions(first.doc, first.port_id, first.profile_id)
                    local allCands = util.concat(catVers, vers, storeVers)
                    local commonVer = version.select(allCands, bucket.reqs, first.doc and first.doc.version)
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
                    local okUnion = pcall(features.resolve, first.doc, {
                        mode = first.mode,
                        features = unionFeats,
                        target_facts = targetFacts,
                        host_facts = hostFacts,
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

return M
