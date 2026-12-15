-- gcpkg.port -- Universal Pure Microkernel Port Lifecycle Engine.
--
-- Microkernel Red Lines enforced:
--   - Red Line 1: ZERO domain knowledge (no C/C++/compiler/OS/URL/tar/git/compdb logic).
--   - Red Line 2: All installed behavior (`plugin.lua`, `use.lua`, `run.lua`) is packaged
--     immutably into `<store>/pkg/<key>/share/gcpkg/` at install time; Store is 100%
--     self-contained.
--   - Red Line 3: Each node `N` builds inside its own freshly instantiated `scope(N)` and
--     sealed `_ENV` (`gcpkg.sys` is NEVER visible to `build.lua`).
--   - Red Line 5: Enforces `E_PORT_MISSING_BEHAVIOR_LUA` on check & install.
--   - Boundaries #18, #37, #59, #78: 3-scope port discovery, per-key OS locks, two-phase
--     atomic staging, `cache_impact` fingerprint, `E_AMBIGUOUS_VERSION`, `E_DEPENDED_BY`,
--     `E_ATOMIC_PRUNE_FORBIDDEN`, `E_ATOMIC_MONOLITH_CONFIGURE`, lease-safe `gc`, `verify`.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
local store = require("gcpkg.store")
local config = require("gcpkg.config")
local features = require("gcpkg.features")
local graph = require("gcpkg.graph")
local bus = require("gcpkg.bus")
local abi = require("gcpkg.abi")
local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local plugins = require("gcpkg.plugins")
local version = require("gcpkg.version")
local trace = require("gcpkg.trace")
local log = require("gcpkg.log")
local M = {}

-------------------------------------------------------------------------------
-- 1. Three-Scope Port Root Discovery + Pluggable Registries (Boundaries #78 & #80)
--    Priority: <project>/gcpkg-ports/ > $GCPKG_HOME/ports/ > --ports > config registries:
-------------------------------------------------------------------------------
function M.resolve_roots(opts)
    opts = opts or {}
    local roots = {}
    local seen = {}
    local function push(p)
        if not p then return end
        if type(p) == "table" then
            local uri = tostring(p.uri or p.url or "")
            if uri ~= "" and not seen[uri] then
                seen[uri] = true
                roots[#roots + 1] = p
            end
            return
        end
        p = tostring(p)
        if p == "" then return end
        if util.is_uri(p) then
            if not seen[p] then
                seen[p] = true
                roots[#roots + 1] = p
            end
            return
        end
        local abs = util.abs(p)
        local sys = gcpkg and gcpkg.sys
        if sandbox.is_forbidden_host_dir(abs) then
            error("E_FORBIDDEN_HOST_DIR: refusing port root inside permanently banned directory: " .. abs)
        end
        if sys and type(sys.fs_gate_allow_read) == "function" then
            sys.fs_gate_allow_read(abs)
        end
        if fs.isdir(abs) and not seen[abs] then
            seen[abs] = true
            roots[#roots + 1] = abs
        end
    end

    -- Scope 1: Project-local `<project>/gcpkg-ports/`
    local projectDir = opts.project_dir or fs.cwd()
    if projectDir and projectDir ~= "" and not sandbox.is_forbidden_host_dir(projectDir) then
        push(util.join(projectDir, "gcpkg-ports"))
    end

    -- Scope 2: User-global `$GCPKG_HOME/ports/` (ONLY when explicitly configured via GCPKG_HOME,
    -- NEVER probe `/root/.gcpkg/ports` implicitly!)
    local explicitHome = gcpkg and gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv("GCPKG_HOME") or ""
    if opts.inherit_global ~= false and explicitHome ~= "" then
        push(util.join(config.home(), "ports"))
    end

    -- Scope 3: Explicit `--ports` CLI list (supports `:` on POSIX without splitting URIs, `;` on Windows)
    if type(opts.ports) == "table" then
        for _, item in ipairs(opts.ports) do
            for _, part in ipairs(util.split_path_list(item)) do push(part) end
        end
    elseif type(opts.ports) == "string" and opts.ports ~= "" then
        for _, part in ipairs(util.split_path_list(opts.ports)) do push(part) end
    end

    -- Default orthogonal 3 roots under program_root if no explicit `--ports` given.
    if not opts.ports or (type(opts.ports) == "table" and #opts.ports == 0) or opts.ports == "" then
        local pr = paths.program_root()
        if pr then
            push(util.join(pr, "plugins"))
            push(util.join(pr, "sys-ports"))
            push(util.join(pr, "ports"))
        end
    end

    -- Scope 4: Store-configured remote registries (`<store>/.gcpkg/config.yaml` `registries:`, Boundary #80)
    if opts.include_registries ~= false then
        for _, reg in ipairs(config.read_registries(opts.store) or {}) do
            push(reg)
        end
    end

    return roots
end

-------------------------------------------------------------------------------
-- 2. Static Content Hash & Fingerprint (with `cache_impact`, Mechanism 5)
-------------------------------------------------------------------------------
local _familyHashCache = {}

local function hash_port_dir(dir, familyDir)
    return graph.hash_port_dir(dir, familyDir, _familyHashCache)
end

-- Check if a port's structural metadata declares content-locked inputs (domain-agnostic:
-- microkernel NEVER inspects business fields like `source`, `url`, or `rev`; Red Line 1 / #75).
local function has_locked_content_digest(node, resolvedInputs)
    if type(resolvedInputs) == "table" and resolvedInputs.locked == true then
        return true
    end
    local md = node.mode_def or {}
    if md.raw and (md.raw.content_locked == true or (type(md.raw.content_digest) == "string" and #md.raw.content_digest >= 32)) then
        return true
    end
    return false
end

-- Compute 3-digest hybrid `DerivationDigest` (§8.11 Contract 1 & §8.12 Model 1):
-- Uses `node.effective_input_hash` (NEVER polluted by unrelated `rOvMap` or `transport` bindings!),
-- plus upstream `(derivation_key, content_digest, manifest_digest)` for all non-transport deps.
local function compute_derivation_digest(node, portHash, depManifests, declaredAbiDigest, resolvedInputs, bindingHash)
    local locked = has_locked_content_digest(node, resolvedInputs)
    local identityDepRefs = {}
    for _, dk in ipairs(util.keys(depManifests or {})) do
        local dm = depManifests[dk]
        local impact = dm.cache_impact or "build"
        if impact ~= "transport" or not locked then
            identityDepRefs[#identityDepRefs + 1] = {
                key = tostring(dk),
                derivation = tostring(dm.derivation_key or dm.fingerprint or ""),
                content = tostring(dm.tree_digest or dm.content_hash or ""),
                manifest = tostring(dm.manifest_digest or ""),
            }
        end
    end
    local resolvedInputDigests = {}
    if type(resolvedInputs) == "table" then
        if type(resolvedInputs.digests) == "table" then
            for _, d in ipairs(resolvedInputs.digests) do
                resolvedInputDigests[#resolvedInputDigests + 1] = tostring(d)
            end
        end
        if type(resolvedInputs.digest) == "string" and resolvedInputs.digest ~= "" then
            resolvedInputDigests[#resolvedInputDigests + 1] = resolvedInputs.digest
        end
        table.sort(resolvedInputDigests)
    end
    local contractsHash = util.canonical_hash("gcpkg.contracts.v1", node.runtime_contracts or {})
    local derivationPayload = {
        port_id = tostring(node.port_id),
        version = tostring(node.version),
        effective_input_hash = tostring(node.effective_input_hash or node.mode_feature_hash or ""),
        recipe_hash = tostring(portHash or ""),
        profile_id = tostring(node.profile_id or "host"),
        declared_abi = tostring(declaredAbiDigest or ""),
        resolved_inputs = resolvedInputDigests,
        identity_deps = identityDepRefs,
        runtime_contracts_hash = contractsHash,
        binding_hash = tostring(bindingHash or ""),
    }
    local derivationDigest = util.canonical_hash("gcpkg.derivation.v1", derivationPayload)
    return derivationDigest, derivationDigest:sub(1, 16)
end

-- Legacy alias kept internally for simulate_plan consistency
local function compute_fingerprint(node, portHash, depManifests, declaredAbiDigest, resolvedInputs, bindingHash)
    return compute_derivation_digest(node, portHash, depManifests, declaredAbiDigest, resolvedInputs, bindingHash)
end

-- Domain-agnostic audit of staged non-binary files for leaked `staging_prefix` paths
-- (`E_STAGING_PATH_LEAK`) and optional portable absolute-prefix leaks (`E_ABSOLUTE_PREFIX_LEAK`,
-- §8.12 Model 1). Zero hardcoded file extensions (Red Line 1 microkernel purity): binary files are
-- skipped generically by NUL-byte detection, and domain plugins may also register `audit_staged_artifact` hooks.
local function check_staging_path_leak(stageDir, portId, storeRoot, checkAbsolutePrefix, buildScope)
    if not stageDir or stageDir == "" or not fs.isdir(stageDir) then return end
    local normStage = stageDir:gsub("\\", "/")
    local altStage = stageDir:gsub("/", "\\")
    local normStore = storeRoot and tostring(storeRoot):gsub("\\", "/"):gsub("/+$", "") or ""
    local altStore = normStore:gsub("/", "\\")
    if buildScope and type(buildScope.collect) == "function" then
        buildScope:collect("audit_staged_artifact", {
            stage_dir = stageDir,
            port_id = portId,
            store_root = normStore,
            strict_relocatable = (checkAbsolutePrefix == true),
        })
    end
    local entries = fs.walk_tree(stageDir) or {}
    local stageAuditRels = {}
    local relocAuditRels = {}
    for _, e in ipairs(entries) do
        if (e.type or e.kind) == "file" then
            local sz = tonumber(e.size) or fs.size(util.join(stageDir, e.path)) or 0
            if sz > 0 and sz <= 1048576 then
                stageAuditRels[#stageAuditRels + 1] = e.path
                local normRel = tostring(e.path):gsub("\\", "/")
                if checkAbsolutePrefix and normStore ~= "" and not util.startswith(normRel, "share/gcpkg/") then
                    relocAuditRels[#relocAuditRels + 1] = e.path
                end
            end
        end
    end
    local sys = gcpkg and gcpkg.sys
    if sys and type(sys.scan_files_for_substrings) == "function" then
        if #stageAuditRels > 0 then
            local needles = (altStage ~= normStage) and { normStage, altStage } or { normStage }
            local hit = sys.scan_files_for_substrings(stageDir, stageAuditRels, needles, 1048576, true)
            if hit then
                error("E_STAGING_PATH_LEAK: artifact '" .. tostring(portId) .. "' leaked staging_prefix '"
                      .. normStage .. "' into output file '" .. tostring(hit.path) .. "'")
            end
        end
        if #relocAuditRels > 0 then
            local needles = (altStore ~= normStore) and { normStore, altStore } or { normStore }
            local hit = sys.scan_files_for_substrings(stageDir, relocAuditRels, needles, 1048576, true)
            if hit then
                error("E_ABSOLUTE_PREFIX_LEAK: portable artifact '" .. tostring(portId) .. "' leaked absolute store prefix '"
                      .. normStore .. "' into '" .. tostring(hit.path) .. "' (use relative/relocatable paths)")
            end
        end
        return
    end
    for _, rel in ipairs(stageAuditRels) do
        local fullP = util.join(stageDir, rel)
        local head = fs.read_head(fullP, 512)
        if head and not head:find("\0", 1, true) then
            local data = fs.read(fullP)
            if data and (data:find(normStage, 1, true) or (altStage ~= normStage and data:find(altStage, 1, true))) then
                error("E_STAGING_PATH_LEAK: artifact '" .. tostring(portId) .. "' leaked staging_prefix '"
                      .. normStage .. "' into output file '" .. tostring(rel) .. "'")
            end
            local normRel = tostring(rel):gsub("\\", "/")
            if checkAbsolutePrefix and normStore ~= "" and not util.startswith(normRel, "share/gcpkg/") and data
               and (data:find(normStore, 1, true) or (altStore ~= normStore and data:find(altStore, 1, true))) then
                error("E_ABSOLUTE_PREFIX_LEAK: portable artifact '" .. tostring(portId) .. "' leaked absolute store prefix '"
                      .. normStore .. "' into '" .. tostring(rel) .. "' (use relative/relocatable paths)")
            end
        end
    end
end

-- Structured `env` helper supporting §9.2 conflict policies (`exclusive|append|prepend|merge_unique|replace_if_absent`).
local function make_env_helper(envTbl)
    local sep = (gcpkg.sys.os() == "windows") and ";" or ":"
    local owners = {}
    local helper = {}
    function helper.set(k, v, policy, owner)
        k = tostring(k)
        v = tostring(v)
        policy = policy or "exclusive"
        local cur = envTbl[k]
        if policy == "replace_if_absent" then
            if cur == nil or cur == "" then
                envTbl[k] = v
                owners[k] = owner
            end
        elseif policy == "append" then
            envTbl[k] = (cur and cur ~= "") and (cur .. sep .. v) or v
        elseif policy == "prepend" then
            envTbl[k] = (cur and cur ~= "") and (v .. sep .. cur) or v
        elseif policy == "merge_unique" then
            if not cur or cur == "" then
                envTbl[k] = v
            else
                local parts = util.split_path_list(cur)
                if not util.contains(parts, v) then
                    envTbl[k] = cur .. sep .. v
                end
            end
        elseif policy == "exclusive" then
            if cur ~= nil and cur ~= "" and cur ~= v then
                error("E_ENV_CONFLICT: environment variable '" .. k .. "' conflict between '"
                      .. tostring(owners[k] or "existing") .. "' (" .. tostring(cur)
                      .. ") and '" .. tostring(owner or "provider") .. "' (" .. v .. ")")
            end
            envTbl[k] = v
            owners[k] = owner
        else
            error("E_ENV_CONFLICT: unknown env merge policy '" .. tostring(policy) .. "' for '" .. k .. "'")
        end
    end
    return helper
end

-------------------------------------------------------------------------------
-- 3. Immutable Packaging of Active Port Behavior Lua into `<prefix>/share/gcpkg/`
-------------------------------------------------------------------------------
local function copy_if_exists(src, dst)
    if fs.isfile(src) and not fs.isfile(dst) then
        fs.mkdirs(util.dirname(dst))
        fs.copy(src, dst)
        return true
    end
    return false
end

local function package_behavior_files(portDir, stagePrefix, doc)
    local gcpkgShare = util.join(stagePrefix, "share", "gcpkg")
    fs.mkdirs(gcpkgShare)

    local packaged = {}
    -- Always copy canonical behavior scripts & static facts if present in portDir.
    for _, fname in ipairs({ "features.yaml", "use.lua", "plugin.lua", "run.lua" }) do
        local src = util.join(portDir, fname)
        local dst = util.join(gcpkgShare, fname)
        if copy_if_exists(src, dst) then
            packaged[fname] = "share/gcpkg/" .. fname
        elseif fs.isfile(dst) then
            packaged[fname] = "share/gcpkg/" .. fname
        end
    end
    -- Also copy any sibling `*.yaml` static data files (e.g. `facts.yaml`, `platform_macros.yaml`).
    for _, name in ipairs(fs.listdir(portDir) or {}) do
        if name:match("%.yaml$") and name ~= "features.yaml" then
            copy_if_exists(util.join(portDir, name), util.join(gcpkgShare, name))
        end
    end
    -- If `doc.plugin.entry` names a custom file, ensure it is packaged too.
    if doc and doc.plugin and doc.plugin.entry then
        local entryRel = tostring(doc.plugin.entry)
        local src = util.join(portDir, entryRel)
        local dst = util.join(gcpkgShare, entryRel)
        if copy_if_exists(src, dst) or fs.isfile(dst) then
            packaged.plugin_entry = "share/gcpkg/" .. entryRel
        elseif fs.isfile(util.join(stagePrefix, entryRel)) then
            packaged.plugin_entry = entryRel
        end
    elseif packaged["plugin.lua"] then
        packaged.plugin_entry = packaged["plugin.lua"]
    end
    return packaged
end

-------------------------------------------------------------------------------
-- 4. Exact 4-Tuple Installed Query & Fuzzy Installed Search (`E_AMBIGUOUS_VERSION`)
-------------------------------------------------------------------------------
local function normalize_installed_query(query)
    if type(query) == "string" then
        local parsed = features.parse_dep_spec(query)
        return {
            name = parsed.id,
            version = parsed.version_req,
            mode = parsed.mode,
            features = parsed.features,
        }
    end
    return query or {}
end

local function manifest_matches_query(m, query)
    local qn = query.name and tostring(query.name) or nil
    local nameOk = (not qn) or (m.name == qn) or (m.rel_id == qn) or (m.key == qn)
                   or util.endswith(tostring(m.name or ""), "/" .. qn)
                   or (not qn:find("/", 1, true) and tostring(m.rel_id or ""):match("^" .. qn:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1") .. "%-%-") ~= nil)
    local verOk = (not query.version)
                  or version.satisfies(m.version or "0", query.version)
                  or (m.actual_version and version.satisfies(m.actual_version, query.version))
    local modeOk = (not query.mode) or (m.mode == query.mode)
    local profOk = (not query.profile_id) or (m.profile_id == query.profile_id)
    local featOk = true
    if type(query.features) == "table" and #query.features > 0 then
        local mFeats = {}
        for _, f in ipairs(m.features or {}) do mFeats[f] = true end
        for _, reqF in ipairs(query.features) do
            if reqF:sub(1, 1) == "-" then
                if mFeats[reqF:sub(2)] then featOk = false; break end
            else
                local cleanF = reqF:sub(1, 1) == "+" and reqF:sub(2) or reqF
                if not mFeats[cleanF] then featOk = false; break end
            end
        end
    end
    return nameOk and verOk and modeOk and profOk and featOk
end

function M.find_all_installed(st, query)
    query = normalize_installed_query(query)
    local all = store.all_manifests(st)
    if query.key and all[query.key] then
        return { all[query.key] }
    end
    if query.name and all[query.name] then
        return { all[query.name] }
    end
    local matches = {}
    for _, key in ipairs(util.keys(all)) do
        local m = all[key]
        if manifest_matches_query(m, query) then
            matches[#matches + 1] = m
        end
    end
    return matches
end

function M.find_installed(st, query)
    query = normalize_installed_query(query)
    local matches = M.find_all_installed(st, query)

    if #matches == 0 then
        return nil
    elseif #matches == 1 then
        return matches[1]
    end

    -- Check `store-active.yaml` pin before throwing `E_AMBIGUOUS_VERSION`.
    local activeSlots = store.read_active_slots(st)
    if query.name and activeSlots[query.name] then
        for _, m in ipairs(matches) do
            if m.key == activeSlots[query.name] then return m end
        end
    end

    local cands = {}
    for _, m in ipairs(matches) do
        local av = (m.actual_version and tostring(m.actual_version) ~= tostring(m.version))
                   and (" actual=" .. tostring(m.actual_version)) or ""
        local fs = (type(m.features) == "table" and #m.features > 0)
                   and (" features=" .. table.concat(m.features, ",")) or ""
        local eo = (m.external_origin and tostring(m.external_origin) ~= "")
                   and (" origin=" .. tostring(m.external_origin)) or ""
        cands[#cands + 1] = string.format("%s (version=%s%s mode=%s%s%s profile=%s)",
            tostring(m.key), tostring(m.version), av, tostring(m.mode), fs, eo, tostring(m.profile_id))
    end
    error("E_AMBIGUOUS_VERSION: multiple installed variants match '" .. tostring(query.name)
          .. "'; specify exact @version / [mode=...] / manifest key (or pass --all for uninstall):\n  - "
          .. table.concat(cands, "\n  - "))
end

-- Fuzzy search across installed manifests in `st`.
function M.search_installed(st, query, opts)
    opts = opts or {}
    local all = store.all_manifests(st)
    local rawQ = util.trim(tostring(query or ""))
    local tokens = {}
    for tok in rawQ:lower():gmatch("%S+") do
        tokens[#tokens + 1] = tok
    end
    local minScore = tonumber(opts.min_score) or 100
    local hits = {}
    for _, key in ipairs(util.keys(all)) do
        local m = all[key]
        if #tokens == 0 then
            hits[#hits + 1] = { manifest = m, key = key, score = 1 }
        else
            local total = 0
            local ok = true
            local leaf = util.basename(tostring(m.rel_id or m.name or key))
            for _, tok in ipairs(tokens) do
                local best = 0
                best = math.max(best, graph.fuzzy_score_token(tok, tostring(m.name or ""), true, true))
                best = math.max(best, graph.fuzzy_score_token(tok, tostring(m.rel_id or ""), true, true))
                best = math.max(best, graph.fuzzy_score_token(tok, leaf, true, true))
                best = math.max(best, math.floor(graph.fuzzy_score_token(tok, key, true, false) * 0.9))
                best = math.max(best, math.floor(graph.fuzzy_score_token(tok, tostring(m.version or ""), false, false) * 0.7))
                best = math.max(best, math.floor(graph.fuzzy_score_token(tok, tostring(m.mode or ""), false, false) * 0.7))
                for _, p in ipairs(m.provides or {}) do
                    local cap = type(p) == "table" and p.cap or tostring(p)
                    best = math.max(best, math.floor(graph.fuzzy_score_token(tok, cap, true, false) * 0.92))
                end
                if best < minScore then ok = false; break end
                total = total + best
            end
            if ok then
                hits[#hits + 1] = { manifest = m, key = key, score = math.floor(total / #tokens) }
            end
        end
    end
    table.sort(hits, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    local limit = tonumber(opts.limit)
    if limit and limit > 0 and #hits > limit then
        local trimmed = {}
        for i = 1, limit do trimmed[i] = hits[i] end
        return trimmed
    end
    return hits
end

-------------------------------------------------------------------------------
-- 5. Single-Node Installation Engine (Phase B -> C, Multi-Output, Sealed `_ENV`)
-------------------------------------------------------------------------------
-- Unified Artifact Acceptance Gate (§8.11 Contract 2):
--   accept(artifact, node, opts) = integrity_ok ∧ policy_ok ∧ request_ok ∧ compatibility_ok ∧ lock_ok
local function artifact_acceptance_gate(st, m, node, opts)
    if not m or type(m) ~= "table" then
        error("E_ARTIFACT_CONTENT_CONFLICT: missing manifest for '" .. tostring(node.port_id) .. "'")
    end
    if m.install_state == "retired" then
        error("E_ARTIFACT_CONTENT_CONFLICT: artifact '" .. tostring(m.key) .. "' is retired")
    end
    if not m.prefix or not fs.isdir(m.prefix) then
        error("E_ARTIFACT_CONTENT_CONFLICT: artifact prefix missing for '" .. tostring(m.key) .. "'")
    end
    -- Frozen lockfile check (Gate B-post: `recipe_lock`, `derivation_lock`, `output_lock`)
    if opts and opts.frozen and type(opts.lock_entries) == "table" then
        local le = opts.lock_entries[node.port_id] or opts.lock_entries[m.key]
        if le then
            if le.derivation_key and m.derivation_key and le.derivation_key ~= m.derivation_key then
                error("E_RECIPE_SOURCE_DRIFT: --frozen derivation_lock mismatch for '" .. node.port_id
                      .. "' (expected " .. tostring(le.derivation_key) .. ", got " .. tostring(m.derivation_key) .. ")")
            end
            local expContent = le.content_digest or le.tree_digest
            local gotContent = m.content_digest or m.tree_digest
            if expContent and gotContent and expContent ~= gotContent then
                error("E_ARTIFACT_CONTENT_CONFLICT: --frozen output_lock content digest mismatch for '" .. node.port_id .. "'")
            end
            if le.manifest_digest and m.manifest_digest and le.manifest_digest ~= m.manifest_digest then
                error("E_ARTIFACT_CONTENT_CONFLICT: --frozen output_lock manifest digest mismatch for '" .. node.port_id .. "'")
            end
        end
    end
    return true
end

local function install_single_node(st, node, depManifestMap, opts)
    opts = opts or {}
    local traceSlot = tostring(node.node_id or node.port_id)
    local traceName = tostring(node.port_id or node.node_id)
    trace.start(traceSlot, traceName, "check_reuse", "")
    -- Static `ArtifactNode` (explicit pin / BootstrapRoot) or fresh reused manifest:
    -- Never bypass Phase B `resolve_inputs()` on an unpinned manifest with unlocked floating inputs (AC-033)!
    local reuseIsFloating = (not node.pinned_manifest)
        and type(node.reuse_manifest) == "table"
        and type(node.reuse_manifest.resolved_inputs) == "table"
        and node.reuse_manifest.resolved_inputs.locked == false
    if (node.pinned_manifest or (node.reuse_manifest and not reuseIsFloating)) and not opts.force then
        local m = node.pinned_manifest or node.reuse_manifest
        artifact_acceptance_gate(st, m, node, opts)
        local durMs = trace.finish(traceSlot, "reused")
        trace.inc_done()
        log.info("up-to-date:", node.port_id, node.version, "[" .. node.mode .. "]", "(" .. tostring(m.key) .. ")", string.format("[%.2fs]", (durMs or 0) / 1000.0))
        return m
    end

    local okNode, resOrErr = pcall(function()
    trace.phase(traceSlot, "hash_port", "")

    -- Boundary #80 Phase B: Materialize remote registry port right before hashing & building.
    local materializedFamilyDir = nil
    if node.entry and node.entry.remote and (not node.dir or node.dir == "") then
        local reg = node.entry.registry
        local prov = reg and reg.provider or nil
        if not prov or type(prov.materialize) ~= "function" then
            error("E_REGISTRY_PROTOCOL_NOT_INSTALLED: registry provider cannot materialize '" .. tostring(node.port_id) .. "'")
        end
        local mat = prov.materialize(reg.spec, node.port_id, node.version, {
            store = st,
            cache_dir = util.join(st.cache, "registries"),
            offline = opts.offline == true,
            allow_insecure_registry = opts.allow_insecure_registry == true,
        })
        node.dir = assert(mat and mat.dir, "registry materialize() must return { dir }")
        materializedFamilyDir = mat.family_dir
        local okLua, luaErr = graph.check_behavior_lua({ id = node.port_id, dir = node.dir })
        if not okLua then error(luaErr) end
    end
    local function family_root_dir(n)
        if materializedFamilyDir and materializedFamilyDir ~= "" then
            return materializedFamilyDir
        end
        local d = n.dir
        local rel = tostring(n.rel_id or "")
        local depth = 0
        for _ in rel:gmatch("/") do depth = depth + 1 end
        for _ = 1, depth do d = util.dirname(d) end
        return d
    end
    local familyDir = family_root_dir(node)
    local portHash = hash_port_dir(node.dir, familyDir)

    -- Compute direct dependency keys & ImmutableOutputRefs for this node's isolated Scope.
    local buildDepKeys = {}
    local consumeDepKeys = {}
    local runtimeDepKeys = {}
    local runtimeDepRefs = {}
    local allDepManifests = {}
    local resolvedAliases = {}
    local materializedRuntimeKeys = {}
    local materializedContracts = util.deepcopy(node.runtime_contracts or {})

    for _, nid in ipairs(node.build_deps or {}) do
        local dm = depManifestMap[nid]
        if dm then
            buildDepKeys[#buildDepKeys + 1] = dm.key
            allDepManifests[dm.key] = dm
        end
    end
    for _, nid in ipairs(node.consume_deps or {}) do
        local dm = depManifestMap[nid]
        if dm then
            consumeDepKeys[#consumeDepKeys + 1] = dm.key
            allDepManifests[dm.key] = dm
            -- §8.12 Model 2: Materialize `consume -> runtime` & `runtime_contracts` at publish time
            -- so pure-runtime target Stores never need stripped development artifacts!
            for _, rk in ipairs(dm.runtime_deps or {}) do
                if not util.contains(materializedRuntimeKeys, rk) then
                    materializedRuntimeKeys[#materializedRuntimeKeys + 1] = rk
                end
            end
            for _, rc in ipairs(dm.runtime_contracts or {}) do
                materializedContracts[#materializedContracts + 1] = util.deepcopy(rc)
            end
        end
    end
    for _, nid in ipairs(node.runtime_deps or {}) do
        local dm = depManifestMap[nid]
        if dm then
            if not util.contains(runtimeDepKeys, dm.key) then
                runtimeDepKeys[#runtimeDepKeys + 1] = dm.key
            end
            runtimeDepRefs[dm.key] = store.immutable_output_ref(dm)
            allDepManifests[dm.key] = dm
        end
    end
    -- Include any `consume -> runtime` materialized keys into `runtimeDepKeys` & `runtimeDepRefs`.
    local allManifestsNow = opts._all_manifests or store.all_manifests(st)
    for k, dm in pairs(allDepManifests) do
        if not allManifestsNow[k] then allManifestsNow[k] = dm end
    end
    for _, rk in ipairs(materializedRuntimeKeys) do
        if not util.contains(runtimeDepKeys, rk) then
            runtimeDepKeys[#runtimeDepKeys + 1] = rk
            if not allManifestsNow[rk] then
                local rm = store.read_manifest(st, rk)
                if rm then allManifestsNow[rk] = rm end
            end
            if allManifestsNow[rk] then
                runtimeDepRefs[rk] = store.immutable_output_ref(allManifestsNow[rk])
            end
        end
    end
    for alias, targetNid in pairs(node.dep_aliases or {}) do
        local dm = depManifestMap[targetNid]
        if dm then resolvedAliases[alias] = dm.key end
    end
    -- Collect explicitly `visibility: "public"` re-export edges for `VisibilityClosure` (Red Line 3 / AC-013).
    local publicRuntimeDepKeys, publicConsumeDepKeys = {}, {}
    for _, edge in ipairs(node.dep_edges or {}) do
        if edge.visibility == "public" and edge.target then
            local dm = depManifestMap[edge.target]
            if dm and dm.key then
                if edge.usage == "runtime" and not util.contains(publicRuntimeDepKeys, dm.key) then
                    publicRuntimeDepKeys[#publicRuntimeDepKeys + 1] = dm.key
                elseif edge.usage == "consume" and not util.contains(publicConsumeDepKeys, dm.key) then
                    publicConsumeDepKeys[#publicConsumeDepKeys + 1] = dm.key
                end
            end
        end
    end

    local userGrant = {
        host_mutate = (opts.allow_host_install == true),
        net = (opts.allow_network_build == true),
    }

    local storePol = opts._store_policy or (st and config.read_policy(st) or {})
    local verifiedMemo = opts._verified_memo or {}

    -- Phase B Scope: read-only capability & ABI activation (ZERO `st.root` blanket read!).
    trace.phase(traceSlot, "scope_init", "")
    local seedKeys = util.uniq(util.concat(buildDepKeys, consumeDepKeys, runtimeDepKeys))
    local scope = bus.create_scope(st, seedKeys, {
        all_manifests = allManifestsNow,
        _store_policy = storePol,
        _verified_memo = verifiedMemo,
        lifecycle = "build",
        owner_id = node.port_id,
        build_dep_keys = buildDepKeys,
        consume_dep_keys = consumeDepKeys,
        runtime_dep_keys = runtimeDepKeys,
        dep_aliases = resolvedAliases,
        read_roots = { node.dir, familyDir },
        permissions = node.doc.permissions or {},
        user_grant = userGrant,
    })

    local nodeFacts = (node.profile_id == "none") and {}
                      or ((node.profile_id == (opts.host_profile_id or "host") and opts.host_facts)
                          or opts.target_facts
                          or { profile = node.profile_id })
    local declaredAbi = abi.declared_constraints(scope, nodeFacts, node.required_abi_axes)

    -- Load `<portDir>/build.lua` spec once in Phase B so optional `resolve_inputs` / `probe_binding`
    -- hooks can finalize `resolved_inputs` & `binding_hash` BEFORE computing `DerivationKey`/`OutputKey`!
    local buildScript = util.join(node.dir, "build.lua")
    if not fs.isfile(buildScript) then
        error("E_PORT_MISSING_BEHAVIOR_LUA: missing build.lua in " .. node.dir)
    end

    local txId = opts._tx_id or ("tx-" .. tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999)))
    local workDir = util.join(st.work, txId, store.sanitize_key(node.node_id))
    local resolvedInputs = nil
    local bindingHash = ""
    local probedBinding = nil

    -- Check for optional `resolve_inputs` / `probe_binding` in `build.lua` (P0-03 & P0-04 Round 3).
    trace.phase(traceSlot, "probe", "")
    local specPreview = sandbox.load_file(buildScript, {
        port_dir = node.dir,
        family_dir = familyDir,
        port_meta = node.doc.raw,
        scope = scope,
        permissions = scope.effective_permissions or node.doc.permissions or {},
        canon_cache = bus._shared_canon_cache,
    })
    if type(specPreview) == "table" and (type(specPreview.resolve_inputs) == "function" or type(specPreview.probe_binding) == "function") then
        fs.mkdirs(workDir)
        scope:set_build_roots({ workDir, st.cache }, nil)
        local probeScope = scope
        local probeCtx = {
            name = node.port_id,
            port_id = node.port_id,
            version = node.version,
            mode = node.mode,
            mode_def = util.deepcopy(node.mode_def),
            doc = util.deepcopy(node.doc),
            meta = util.deepcopy(node.doc.raw or {}),
            features = util.deepcopy(node.features),
            ext_opts = util.deepcopy(node.ext_opts or {}),
            work_dir = workDir,
            cache_dir = st.cache,
            port_dir = node.dir,
            offline = (opts.offline == true),
            frozen = (opts.frozen == true),
            fs = probeScope:fs(),
            dep = function(id) return probeScope:dep(id) end,
            use = function(id) return probeScope:use(id) end,
            has = function(id) return probeScope:has(id) end,
            service = function(cat, name) return probeScope:service(cat, name) end,
            hooks = function(ev, ...) return probeScope:collect(ev, ...) end,
            capture = function(cmd, eopts) return probeScope:capture(cmd, util.merge({ clean_env = true }, eopts or {})) end,
        }
        if type(specPreview.resolve_inputs) == "function" then
            resolvedInputs = specPreview.resolve_inputs(probeCtx)
            if opts.frozen and type(resolvedInputs) == "table" and resolvedInputs.locked == false then
                error("E_RECIPE_SOURCE_DRIFT: --frozen forbids unlocked floating inputs for '" .. node.port_id .. "'")
            end
        end
        if type(specPreview.probe_binding) == "function" then
            probedBinding = specPreview.probe_binding(probeCtx)
            if type(probedBinding) == "table" then
                if opts.frozen and probedBinding.installed == false and node.mode_def.mutates_host == true then
                    error("E_HOST_MUTATION_FORBIDDEN: --frozen refuses unverified host package installation for '" .. node.port_id .. "'")
                end
                if probedBinding.installed ~= false then
                    bindingHash = util.canonical_hash("gcpkg.binding.v1", {
                        host_id = tostring(probedBinding.host_id or store.host_id()),
                        env_id = tostring(probedBinding.env_id or ""),
                        profile = tostring(node.profile_id),
                        actual_version = tostring(probedBinding.actual_version or node.version),
                        origin = tostring(probedBinding.origin or ""),
                        digests = probedBinding.digests or {},
                    })
                end
            end
        end
    end

    -- Phase C: Finalize 3-digest hybrid `DerivationKey` & precompute `OutputKey` for every output!
    local derivationDigest, _ = compute_derivation_digest(
        node, portHash, allDepManifests, declaredAbi.digest, resolvedInputs, bindingHash
    )
    local outputsList = (type(node.outputs) == "table" and #node.outputs > 0) and node.outputs or { "default" }
    local outputKeys, outputDigests = {}, {}
    for _, outName in ipairs(outputsList) do
        local okKey, okDig = store.output_key(node.port_id, node.version, derivationDigest, outName)
        outputKeys[outName] = okKey
        outputDigests[outName] = okDig
    end
    local reqOutput = node.requested_output or outputsList[1] or "default"
    local key = outputKeys[reqOutput] or outputKeys[outputsList[1]]

    return store.with_key_lock(st, key, function()
        local existing = store.read_manifest(st, key)
        if existing and existing.install_state ~= "retired" then
            local expOutDig = outputDigests[reqOutput] or outputDigests[outputsList[1]]
            if (existing.output_digest and expOutDig and existing.output_digest ~= expOutDig)
               or (existing.name and node.port_id and existing.name ~= node.port_id) then
                error("E_SLOT_PREFIX_COLLISION: output key '" .. tostring(key)
                      .. "' collided with distinct existing artifact '" .. tostring(existing.name) .. "'")
            end
        end
        if existing and existing.install_state ~= "retired" and not opts.force
           and (existing.derivation_key == derivationDigest or store.is_fresh(existing, derivationDigest)) then
            local alive = true
            if existing.scope == "system" then
                local curHost = store.host_id()
                if existing.host_id and existing.host_id ~= "" and existing.host_id ~= curHost then
                    alive = false
                    if opts.strict_liveness then
                        error("E_SYSTEM_PACKAGE_DRIFT: system manifest for '" .. tostring(node.port_id)
                              .. "' belongs to host '" .. tostring(existing.host_id) .. "', current host is '" .. curHost .. "'")
                    end
                    log.warn("E_SYSTEM_PACKAGE_DRIFT: re-projecting " .. node.port_id .. " on new host (" .. curHost .. ")")
                end
                if alive then
                    local actual = existing.actual_version or existing.version
                    for _, rq in ipairs(node.version_reqs or {}) do
                        if actual and not version.satisfies(actual, rq, node.doc and node.doc.version_scheme) then
                            error("E_CHANNEL_VERSION_MISMATCH: system '" .. tostring(node.port_id)
                                  .. "' has host version " .. tostring(actual)
                                  .. " which does not satisfy required constraint '" .. tostring(rq)
                                  .. "' (use `[mode=source]` to build the required version)")
                        end
                    end
                end
                if alive then
                    for _, lp in ipairs(existing.liveness_paths or {}) do
                        if not fs.exists(lp) then
                            alive = false
                            if opts.strict_liveness then
                                error("E_SYSTEM_PACKAGE_DRIFT: host path vanished for '" .. tostring(node.port_id) .. "': " .. tostring(lp))
                            end
                            log.warn("E_SYSTEM_PACKAGE_DRIFT: re-projecting " .. node.port_id .. " (missing " .. tostring(lp) .. ")")
                            break
                        end
                    end
                end
                if alive then
                    for _, res in ipairs(scope:collect("liveness_check", existing)) do
                        if type(res) == "table" and (res.alive == false or res.ok == false) then
                            alive = false
                            if opts.strict_liveness then
                                error("E_SYSTEM_PACKAGE_DRIFT: " .. tostring(res.reason or node.port_id))
                            end
                            log.warn("E_SYSTEM_PACKAGE_DRIFT: re-projecting " .. node.port_id .. ": " .. tostring(res.reason or ""))
                            break
                        end
                    end
                end
            end
            if alive then
                artifact_acceptance_gate(st, existing, node, opts)
                log.info("up-to-date:", node.port_id, node.version, "[" .. node.mode .. "]", "(" .. key .. ")")
                return existing
            end
        end

        -- Frozen Gate B-pre: refuse unverified host mutation under `--frozen`
        if opts.frozen and node.mode_def.mutates_host == true then
            error("E_HOST_MUTATION_FORBIDDEN: --frozen refuses host mutation for '" .. tostring(node.port_id) .. "'")
        end

        log.step("installing", node.port_id, node.version, "mode=" .. node.mode, "profile=" .. node.profile_id)
        local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
        local stageByOutput = {}
        local writeRoots = { st.cache, st.compdb, st.logs }
        for _, outName in ipairs(outputsList) do
            local okKey = outputKeys[outName]
            local sp = util.join(st.pkg, ".stage-" .. okKey .. "-" .. nonce)
            if fs.isdir(sp) then fs.rm(sp) end
            fs.mkdirs(sp)
            stageByOutput[outName] = sp
            writeRoots[#writeRoots + 1] = sp
        end
        local stagePrefix = stageByOutput[reqOutput] or stageByOutput[outputsList[1]]
        local finalPrefix = util.join(st.pkg, key)
        local buildDir = util.join(st.build, key)
        local srcDir = util.join(st.src, key)
        local logPath = store.log_path(st, key)
        writeRoots[#writeRoots + 1] = buildDir
        writeRoots[#writeRoots + 1] = srcDir
        if fs.isdir(workDir) then writeRoots[#writeRoots + 1] = workDir end

        if fs.isdir(buildDir) then fs.rm(buildDir) end
        local buildTmp = util.join(buildDir, ".tmp")
        local buildHome = util.join(buildDir, ".home")
        fs.mkdirs(buildTmp)
        fs.mkdirs(buildHome)
        fs.mkdirs(srcDir)

        local function cleanup_all_stages()
            for _, sp in pairs(stageByOutput) do
                if fs.isdir(sp) then pcall(fs.rm, sp) end
            end
        end

        -- Non-system (`scope == "store"`) installs MUST NEVER write outside `--store`!
        local declaredScope = (node.mode_def and node.mode_def.scope) or "store"
        if declaredScope ~= "system" and type(node.doc.permissions) == "table" and type(node.doc.permissions.fs_write) == "table" then
            for _, wp in ipairs(node.doc.permissions.fs_write) do
                if type(wp) == "string" and wp ~= "" and not paths.is_inside(wp, st.root) then
                    cleanup_all_stages()
                    error("E_SANDBOX_VIOLATION: non-system port '" .. tostring(node.port_id)
                          .. "' cannot request fs_write outside --store (" .. tostring(wp) .. ")")
                end
            end
        end

        -- Build Scope: reuse Phase B scope by installing exact Phase C `writeRoots` & `slot_root`!
        scope:set_build_roots(writeRoots, stagePrefix)
        local buildScope = scope
        local fsProxy = buildScope:fs()
        local secretFn = sandbox.make_secret_fn(buildScope.effective_permissions or node.doc.permissions)

        local nativePluginRecord = nil
        local extraManifestFields = {}
        -- Confine all child-process temporary/home/cache writes strictly inside `--store`!
        local buildEnv = {
            PATH = buildScope:path_env(),
            TMPDIR = buildTmp,
            TEMP = buildTmp,
            TMP = buildTmp,
            HOME = buildHome,
            USERPROFILE = buildHome,
            XDG_CACHE_HOME = util.join(buildHome, ".cache"),
            XDG_CONFIG_HOME = util.join(buildHome, ".config"),
            XDG_DATA_HOME = util.join(buildHome, ".local", "share"),
        }
        local envHelper = make_env_helper(buildEnv)
        local buildTools = {}

        local ctx = {
            name = node.port_id,
            port_id = node.port_id,
            rel_id = node.rel_id,
            key = key,
            derivation_key = derivationDigest,
            output_name = reqOutput,
            outputs = util.deepcopy(outputsList),
            version = node.version,
            mode = node.mode,
            mode_def = util.deepcopy(node.mode_def),
            features = util.deepcopy(node.features),
            active_features = util.deepcopy(node.active_features),
            args = util.deepcopy(node.args),
            defines = util.deepcopy(node.defines),
            ext_opts = util.deepcopy(node.ext_opts or {}),
            override = util.deepcopy(node.override or {}),
            version_reqs = util.deepcopy(node.version_reqs or {}),
            profile_id = node.profile_id,
            host_profile_id = opts.host_profile_id or "host",
            host_facts = util.deepcopy(opts.host_facts or {}),
            target_facts = util.deepcopy(opts.target_facts or {}),
            -- Explicit BuildContext (§8.12 Model 2 & §9.2)
            build_context = {
                build_platform = util.deepcopy(opts.host_facts or {}),
                artifact_platform = util.deepcopy(nodeFacts or {}),
                codegen_targets = util.deepcopy(opts.codegen_targets or {}),
                target_inputs = {},
            },
            -- 4-Path Semantics (§8.12 Model 1 & §9.2)
            prefix = stagePrefix,
            staging_prefix = stagePrefix,
            logical_prefix = finalPrefix,
            final_prefix = finalPrefix,
            output_prefix = function(outName)
                local sp = stageByOutput[outName or reqOutput]
                if not sp then error("E_PORT_INVALID: unknown output '" .. tostring(outName) .. "' for '" .. node.port_id .. "'") end
                return sp
            end,
            output_final_prefix = function(outName)
                local ok = outputKeys[outName or reqOutput]
                if not ok then error("E_PORT_INVALID: unknown output '" .. tostring(outName) .. "' for '" .. node.port_id .. "'") end
                return util.join(st.pkg, ok)
            end,
            build_dir = buildDir,
            src_dir = srcDir,
            work_dir = workDir,
            port_dir = node.dir,
            cache_dir = st.cache,
            home = config.home(),
            store_root = st.root,
            store = { root = st.root, cache = st.cache, compdb = st.compdb, logs = st.logs },
            log = logPath,
            jobs = tonumber(opts.worker_jobs or opts.jobs) or 1,
            env = buildEnv,
            env_set = function(k, v, pol) envHelper.set(k, v, pol, node.port_id) end,
            tools = buildTools,
            doc = util.deepcopy(node.doc),
            meta = util.deepcopy(node.doc.raw or {}),
            permissions = util.deepcopy(buildScope.effective_permissions or node.doc.permissions or {}),
            allow_host_install = (opts.allow_host_install == true),
            allow_network_build = (opts.allow_network_build == true),
            offline = (opts.offline == true),
            frozen = (opts.frozen == true),
            prev_host_provenance = (existing and type(existing.host_provenance) == "table")
                                   and util.deepcopy(existing.host_provenance) or nil,
            fs = fsProxy,
            secret = secretFn,
            should_stop = function() return gcpkg.sys.interrupted() end,
            now_ms = function() return gcpkg.sys.now_ms() end,
            sleep_ms = function(ms) gcpkg.sys.sleep_ms(tonumber(ms) or 10) end,

            -- Dependency-scoped queries & plugins (Red Line 3 & §9.2)
            dep = function(idOrCap) return buildScope:dep(idOrCap) end,
            deps = function() return buildScope:deps() end,
            consume_deps = function() return buildScope:consume_deps() end,
            build_deps = function() return buildScope:build_deps() end,
            all_deps = function() return buildScope:all_deps() end,
            has = function(idOrCap) return buildScope:has(idOrCap) end,
            use = function(idOrCap) return buildScope:use(idOrCap) end,
            use_all = function(cap) return buildScope:use_all(cap) end,
            service = function(cat, name) return buildScope:service(cat, name) end,
            select_service = function(cat, sopts) return buildScope:select_service(cat, sopts) end,
            plugin = function(portId) return buildScope:plugin(portId) end,
            hooks = function(ev, ...) return buildScope:collect(ev, ...) end,
            path_env = function() return buildScope:path_env() end,
            abi_axes = function() return buildScope:abi_axes() end,

            -- Strict clean_env process execution (Red Line 4)
            exec = function(cmd, eopts)
                eopts = util.merge({ log = logPath, clean_env = true }, eopts or {})
                eopts.env = util.merge(buildEnv, eopts.env or {})
                return buildScope:exec(cmd, eopts)
            end,
            parallel_exec = function(tasks, eopts)
                eopts = util.merge({ log = logPath, clean_env = true, jobs = tonumber(opts.worker_jobs or opts.jobs) or 0 }, eopts or {})
                eopts.env = util.merge(buildEnv, eopts.env or {})
                return buildScope:parallel_exec(tasks, eopts)
            end,
            capture = function(cmd, eopts)
                eopts = util.merge({ clean_env = true }, eopts or {})
                eopts.env = util.merge(buildEnv, eopts.env or {})
                return buildScope:capture(cmd, eopts)
            end,
            spawn_channel = function(cmd, eopts)
                eopts = util.merge({ clean_env = true }, eopts or {})
                eopts.env = util.merge(buildEnv, eopts.env or {})
                return buildScope:spawn_channel(cmd, eopts)
            end,

            -- Zero-dependency pure Lua plugin / port file installer primitive (§9.2)
            install_plugin_files = function(fileList, subDir)
                local defaultBase = subDir and util.join(stagePrefix, subDir) or util.join(stagePrefix, "share", "gcpkg")
                fsProxy.mkdirs(defaultBase)
                for _, item in ipairs(fileList or {}) do
                    local srcRel = type(item) == "table" and item.src or tostring(item)
                    local dstRel = type(item) == "table" and (item.dst or item.src) or tostring(item)
                    local srcAbs = util.isabs(srcRel) and srcRel or util.join(node.dir, srcRel)
                    local dstAbs
                    if not subDir and (dstRel:match("^share/") or dstRel:match("^lib/")
                                       or dstRel:match("^bin/") or dstRel:match("^include/")) then
                        dstAbs = util.join(stagePrefix, dstRel)
                    else
                        dstAbs = util.join(defaultBase, dstRel)
                    end
                    if fsProxy.isdir(srcAbs) then
                        fsProxy.copy_tree(srcAbs, dstAbs)
                    else
                        fsProxy.mkdirs(util.dirname(dstAbs))
                        fsProxy.copy(srcAbs, dstAbs)
                    end
                end
            end,
            install_port_files = function(fileList, subDir)
                local destBase = subDir and util.join(stagePrefix, subDir) or stagePrefix
                fsProxy.mkdirs(destBase)
                for _, item in ipairs(fileList or {}) do
                    local srcRel = type(item) == "table" and item.src or tostring(item)
                    local dstRel = type(item) == "table" and (item.dst or item.src) or tostring(item)
                    local srcAbs = util.isabs(srcRel) and srcRel or util.join(node.dir, srcRel)
                    local dstAbs = util.join(destBase, dstRel)
                    if fsProxy.isdir(srcAbs) then
                        fsProxy.copy_tree(srcAbs, dstAbs)
                    else
                        fsProxy.mkdirs(util.dirname(dstAbs))
                        fsProxy.copy(srcAbs, dstAbs)
                    end
                end
            end,

            compile_native_plugin = function(spec)
                local meta, outPath = plugins.compile(buildScope, util.merge({
                    prefix = stagePrefix,
                    build_dir = buildDir,
                    port_dir = node.dir,
                    permissions = buildScope.effective_permissions or node.doc.permissions,
                    name = node.port_id,
                }, spec or {}))
                nativePluginRecord = meta
                return meta, outPath
            end,
            record_native_plugin = function(meta)
                nativePluginRecord = util.deepcopy(meta)
            end,
            set_manifest_field = function(k, v)
                extraManifestFields[tostring(k)] = v
            end,
        }

        -- Invoke `use.lua` `consume(ctx, env, dm)` (or fallback `activate` for legacy single-entry `use.lua`)
        -- inside an isolated `use_consume` sub-scope (§8.12 Model 2 & §9.2).
        trace.phase(traceSlot, "use_consume", "")
        local activatedUseKeys = {}
        local function run_use_consume(dm)
            if not dm or not dm.key or activatedUseKeys[dm.key] then return end
            activatedUseKeys[dm.key] = true
            local useRel = dm.use_entry
            if not useRel and dm.schema ~= 2 then
                useRel = "share/gcpkg/use.lua"
            end
            local usePath = (useRel and dm.prefix) and (util.isabs(useRel) and useRel or util.join(dm.prefix, useRel)) or nil
            if usePath and fs.isfile(usePath) then
                local useScope = bus.create_use_scope(st, dm, {
                    all_manifests = allManifestsNow,
                    _store_policy = storePol,
                    _verified_memo = verifiedMemo,
                })
                local useMod = sandbox.load_file(usePath, {
                    port_dir = util.dirname(usePath),
                    extra_code_roots = { dm.prefix },
                    scope = useScope,
                    permissions = dm.permissions or {},
                    canon_cache = bus._shared_canon_cache,
                })
                local useCtx = setmetatable({
                    env_set = function(k, v, pol) envHelper.set(k, v, pol, dm.name or dm.key) end,
                }, { __index = ctx })
                if type(useMod) == "table" and type(useMod.consume) == "function" then
                    useMod.consume(useCtx, buildEnv, util.deepcopy(dm))
                elseif type(useMod) == "table" and type(useMod.activate) == "function" then
                    useMod.activate(useCtx, buildEnv, util.deepcopy(dm))
                elseif type(useMod) == "function" then
                    useMod(useCtx, buildEnv, util.deepcopy(dm))
                end
            end
        end
        for _, dm in ipairs(buildScope:all_deps() or {}) do
            if dm.exports_link_artifacts == false then run_use_consume(dm) end
        end
        for _, dm in ipairs(buildScope:consume_deps() or {}) do
            run_use_consume(dm)
        end
        for _, dm in ipairs(buildScope:deps() or {}) do
            run_use_consume(dm)
        end

        -- Load & run `<portDir>/build.lua` inside a fresh sealed `_ENV` + active safety context!
        trace.phase(traceSlot, "build", node.mode)
        local buildStartedAt = os.time()
        safety.push_context({
            port = node.port_id,
            mode = node.mode,
            key = key,
            scope = node.mode_def.scope or "store",
            mutates_host = (node.mode_def.mutates_host == true),
            store_root = st.root,
            write_roots = writeRoots,
        })
        local okRun, runErr = pcall(function()
            local spec = specPreview or sandbox.load_file(buildScript, {
                port_dir = node.dir,
                family_dir = familyDir,
                port_meta = node.doc.raw,
                scope = buildScope,
                permissions = buildScope.effective_permissions or node.doc.permissions or {},
                canon_cache = bus._shared_canon_cache,
            })
            local ret = nil
            if type(spec) == "function" then
                ret = spec(ctx)
            elseif type(spec) == "table" then
                if type(spec.build) == "function" then
                    ret = spec.build(ctx)
                elseif type(spec.install) == "function" then
                    ret = spec.install(ctx)
                else
                    error("build.lua in '" .. node.port_id .. "' must return a function or { build = function(ctx) ... }")
                end
            else
                error("build.lua in '" .. node.port_id .. "' returned unexpected type: " .. type(spec))
            end
            if type(ret) == "table" then
                for k, v in pairs(ret) do
                    if extraManifestFields[tostring(k)] == nil then
                        extraManifestFields[tostring(k)] = v
                    end
                end
            end
        end)
        safety.pop_context()
        if not okRun then
            cleanup_all_stages()
            error("build failed for " .. node.port_id .. ": " .. tostring(runErr), 0)
        end

        -- Validate probed `actual_version` for host-bound `scope == "system"` builds.
        local effScope = extraManifestFields.scope or node.mode_def.scope or "store"
        if effScope == "system" then
            local actual = extraManifestFields.actual_version
            if actual and tostring(actual) ~= "" then
                if node.doc and node.doc.version_range and node.doc.version_range ~= ""
                   and not version.satisfies(actual, node.doc.version_range, node.doc.version_scheme) then
                    cleanup_all_stages()
                    error("E_CHANNEL_VERSION_MISMATCH: system '" .. tostring(node.port_id)
                          .. "' probed host version '" .. tostring(actual)
                          .. "' outside supported version_range '" .. tostring(node.doc.version_range) .. "'")
                end
                for _, rq in ipairs(node.version_reqs or {}) do
                    if not version.satisfies(actual, rq, node.doc and node.doc.version_scheme) then
                        cleanup_all_stages()
                        error("E_CHANNEL_VERSION_MISMATCH: system '" .. tostring(node.port_id)
                              .. "' probed host version '" .. tostring(actual)
                              .. "' does not satisfy required constraint '" .. tostring(rq)
                              .. "' (use `[mode=source]` to build the required version)")
                    end
                end
            end
        end

        -- Validate ALL promised outputs BEFORE publishing ANY output (§8.11 Contract 6 / P0-03),
        -- ordered topologically by sibling `consume_outputs` (e.g. `runtime` BEFORE `development`)!
        trace.phase(traceSlot, "stage_audit", "")
        local orderedOutputs = {}
        do
            local visitedOut = {}
            local function visit_out(oName)
                if visitedOut[oName] then return end
                visitedOut[oName] = true
                local oDef = node.doc and node.doc.output_defs and node.doc.output_defs[oName]
                for _, sib in ipairs((oDef and oDef.consume_outputs) or {}) do
                    if outputKeys[sib] then visit_out(sib) end
                end
                orderedOutputs[#orderedOutputs + 1] = oName
            end
            for _, oName in ipairs(outputsList) do visit_out(oName) end
        end
        local preparedOutputs = {}
        local buildSetOutputs = {}
        local okAudit, auditErr = pcall(function()
            for _, outName in ipairs(orderedOutputs) do
                local outKey = outputKeys[outName]
                local outStage = stageByOutput[outName]
                local packaged = package_behavior_files(node.dir, outStage, node.doc)

                -- Staging path & portable absolute-prefix leak audit (`E_STAGING_PATH_LEAK` / `E_ABSOLUTE_PREFIX_LEAK`, §8.12 Model 1)
                if effScope ~= "system" and not (node.doc.raw and node.doc.raw.allow_staging_path == true) then
                    local checkAbs = (node.mode_def.portable ~= false) and (node.doc.raw and node.doc.raw.strict_relocatable == true)
                    check_staging_path_leak(outStage, node.port_id, st.root, checkAbs, buildScope)
                end

                -- Inspect Observed Artifact ABI and verify `ObservedArtifactABI satisfies DeclaredABIConstraints`!
                trace.phase(traceSlot, "abi_inspect", "")
                local artAbi = (#buildScope:abi_axes() > 0) and abi.inspect_artifact(buildScope, outStage) or {}

                -- Record sibling `consume_outputs` OutputKeys in this output's `consume_deps`
                -- WITHOUT feeding back into `DerivationKey` (§8.11 Contract 6 / AC-025).
                local effConsumeDeps = util.deepcopy(consumeDepKeys)
                local oDef = node.doc and node.doc.output_defs and node.doc.output_defs[outName]
                local sibRefs = {}
                for _, sib in ipairs((oDef and oDef.consume_outputs) or {}) do
                    local sk = outputKeys[sib]
                    if sk and not util.contains(effConsumeDeps, sk) then
                        effConsumeDeps[#effConsumeDeps + 1] = sk
                        sibRefs[sib] = sk
                    end
                end

                local outManifest = util.merge(extraManifestFields, {
                    schema = 2,
                    key = outKey,
                    derivation_key = derivationDigest,
                    output_digest = outputDigests[outName],
                    output_name = outName,
                    outputs = outputsList,
                    sibling_outputs = (next(sibRefs) ~= nil) and sibRefs or nil,
                    name = node.port_id,
                    rel_id = node.rel_id,
                    version = node.version,
                    mode = node.mode,
                    features = node.features,
                    args = (#(node.args or {}) > 0) and node.args or nil,
                    defines = (#(node.defines or {}) > 0) and node.defines or nil,
                    ext_opts = (type(node.ext_opts) == "table" and next(node.ext_opts) ~= nil) and node.ext_opts or nil,
                    override = (type(node.override) == "table" and next(node.override) ~= nil) and node.override or nil,
                    override_sig = (type(node.override_sig) == "string" and node.override_sig ~= "") and node.override_sig or nil,
                    profile_id = node.profile_id,
                    scope = effScope,
                    portable = node.mode_def.portable ~= false,
                    hermetic = node.hermetic ~= false,
                    host_id = (effScope == "system") and store.host_id() or nil,
                    binding_hash = (bindingHash ~= "") and bindingHash or nil,
                    resolved_inputs = resolvedInputs,
                    cache_impact = node.cache_impact,
                    exports_link_artifacts = node.exports_link_artifacts,
                    provides = node.doc.raw and node.doc.raw.provides or {},
                    permissions = node.doc.permissions or {},
                    effective_permissions = buildScope.effective_permissions or buildScope.permissions or {},
                    executable = node.doc.executable == true,
                    run_mode = node.doc.run_mode or "task",
                    stdin_mode = node.doc.stdin_mode,
                    plugin_entry = packaged.plugin_entry,
                    use_entry = packaged["use.lua"],
                    run_entry = packaged["run.lua"],
                    native_plugin = nativePluginRecord or extraManifestFields.native_plugin,
                    build_deps = buildDepKeys,
                    consume_deps = effConsumeDeps,
                    runtime_deps = runtimeDepKeys,
                    public_runtime_deps = (#publicRuntimeDepKeys > 0) and publicRuntimeDepKeys or nil,
                    public_consume_deps = (#publicConsumeDepKeys > 0) and publicConsumeDepKeys or nil,
                    runtime_dep_refs = runtimeDepRefs,
                    runtime_contracts = materializedContracts,
                    content_hash = portHash,
                    fingerprint = derivationDigest,
                    declared_abi = declaredAbi,
                    abi = artAbi,
                    install_state = "committed",
                    installed_at = os.time(),
                })

                -- Allow `post_build` hooks in `buildScope` BEFORE digest computation!
                local hookResults = buildScope:collect("post_build", ctx, outManifest) or {}
                for _, hr in ipairs(hookResults) do
                    if type(hr) == "table" and hr.drift == true then
                        error("E_RECIPE_DEPENDENCY_DRIFT: undeclared dependency drift detected in '"
                              .. tostring(node.port_id) .. "': " .. tostring(hr.reason or "observed artifact dependencies exceed declared closure"))
                    end
                end

                -- Post-build `ObservedABI satisfies DeclaredABI` verification (§8.11 Contract 1)
                if #buildScope:abi_axes() > 0 then
                    local obsChk = abi.verify_observed_satisfies_declared(buildScope, declaredAbi, outManifest.abi, outManifest)
                    if obsChk and not obsChk.ok then
                        error(table.concat(obsChk.errors or { "E_ABI_INCOMPATIBLE: observed artifact ABI violates declared constraints" }, "; "))
                    end
                end

                trace.phase(traceSlot, "tree_digest", "")
                local treeDigest = store.compute_tree_digest(outStage)
                outManifest.tree_digest = treeDigest
                outManifest.content_digest = treeDigest
                outManifest.prefix = util.join(st.pkg, outKey)
                outManifest.prefix_rel = "pkg/" .. outKey
                outManifest.manifest_digest = store.compute_manifest_digest(outManifest)

                -- Frozen Gate B-post check before committing
                if opts.frozen and type(opts.lock_entries) == "table" then
                    local le = opts.lock_entries[node.port_id] or opts.lock_entries[outKey]
                    if le then
                        if le.derivation_key and le.derivation_key ~= derivationDigest then
                            error("E_RECIPE_SOURCE_DRIFT: --frozen derivation_lock mismatch for '" .. node.port_id .. "'")
                        end
                        local expContent = le.content_digest or le.tree_digest
                        if expContent and expContent ~= treeDigest then
                            error("E_ARTIFACT_CONTENT_CONFLICT: --frozen output_lock content_digest mismatch for '" .. node.port_id .. "'")
                        end
                        if le.manifest_digest and le.manifest_digest ~= outManifest.manifest_digest then
                            error("E_ARTIFACT_CONTENT_CONFLICT: --frozen output_lock manifest_digest mismatch for '" .. node.port_id .. "'")
                        end
                    end
                end

                preparedOutputs[#preparedOutputs + 1] = {
                    name = outName,
                    key = outKey,
                    stage = outStage,
                    manifest = outManifest,
                }
            end
        end)
        if not okAudit then
            cleanup_all_stages()
            error(auditErr, 0)
        end

        -- Commit all outputs in sibling order via `store.commit_staged` (handles idempotent reuse & conflict detection!).
        trace.phase(traceSlot, "commit", "")
        local committedByOutput = {}
        for _, item in ipairs(preparedOutputs) do
            local _, mCommitted = store.commit_staged(st, item.key, item.stage, item.manifest, {
                force = opts.force,
                verified_tree_digest = item.manifest.tree_digest,
            })
            allManifestsNow[item.key] = mCommitted
            verifiedMemo[item.key] = nil
            committedByOutput[item.name] = mCommitted
            buildSetOutputs[#buildSetOutputs + 1] = {
                output_name = item.name,
                output_key = item.key,
                content_digest = mCommitted.content_digest or mCommitted.tree_digest,
                manifest_digest = mCommitted.manifest_digest,
            }
            if type(mCommitted.native_plugin) == "table" then
                store.sync_plugin_index(st)
            end
        end

        -- Compute `BuildSetDigest` from exact committed digests for append-only provenance ONLY!
        local buildSetDigest = store.compute_buildset_digest(derivationDigest, buildSetOutputs)

        -- Record immutable derivation summary & append-only provenance Build Event (separate from Manifest!).
        store.write_derivation(st, derivationDigest, {
            derivation_key = derivationDigest,
            port_id = node.port_id,
            version = node.version,
            mode = node.mode,
            profile_id = node.profile_id,
            outputs = outputKeys,
        })
        store.append_provenance(st, derivationDigest, {
            derivation_key = derivationDigest,
            buildset_digest = buildSetDigest,
            port_id = node.port_id,
            version = node.version,
            mode = node.mode,
            profile_id = node.profile_id,
            host_id = store.host_id(),
            started_at = buildStartedAt,
            finished_at = os.time(),
            execution_build_deps = buildDepKeys,
            consume_deps = consumeDepKeys,
            runtime_deps = runtimeDepKeys,
            outputs = buildSetOutputs,
        })

        local primary = committedByOutput[reqOutput] or committedByOutput[outputsList[1]]
        return primary
    end)
    end)
    if not okNode then
        local durMs = trace.finish(traceSlot, "error")
        log.error("failed:", node.port_id, string.format("[%.2fs]", (durMs or 0) / 1000.0))
        error(resOrErr, 0)
    end
    local durMs = trace.finish(traceSlot, "ok")
    trace.inc_done()
    log.info("installed:", node.port_id, node.version, "->", resOrErr.key, string.format("[%.2fs]", (durMs or 0) / 1000.0))
    return resOrErr
end

-------------------------------------------------------------------------------
-- 6. Public Lifecycle Operations: `install`, `check`, `uninstall`, `gc`, `verify`
-------------------------------------------------------------------------------
-- Boundary #17: recursively check transitive runtime_deps for any non-`thread_safe`
-- `in_process` native `.so` plugin (if so, MUST execute serially on the main coordinator VM).
local function requires_main_vm(node, installedMap, allStoreManifests)
    local seen = {}
    local function extract_key(rk)
        if type(rk) == "table" then return rk.output_key or rk.key or rk.manifest_key end
        return rk
    end
    local function check_manifest(dm)
        if not dm or not dm.key or seen[dm.key] then return false end
        seen[dm.key] = true
        if type(dm.native_plugin) == "table" then
            local iso = dm.native_plugin.isolation or (dm.permissions and dm.permissions.isolation) or "subprocess"
            if iso == "in_process" and dm.native_plugin.thread_safe ~= true then
                return true
            end
        end
        if allStoreManifests then
            for _, rk in ipairs(dm.runtime_deps or {}) do
                local k = extract_key(rk)
                if k and check_manifest(allStoreManifests[k]) then return true end
            end
            for _, ck in ipairs(dm.consume_deps or {}) do
                local k = extract_key(ck)
                if k and check_manifest(allStoreManifests[k]) then return true end
            end
        end
        return false
    end
    for _, depId in ipairs(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {})) do
        if check_manifest(installedMap[depId]) then return true end
    end
    return false
end

M.requires_main_vm = requires_main_vm

-- Worker VM entry points invoked by C++ Scheduler `parallel_dag` / `parallel_map`.
local function worker_ensure_manifest_closure(st, cache, key)
    if not key or key == "" or cache[key] then return cache[key] end
    local m = store.read_manifest(st, key)
    if not m then return nil end
    m.key = m.key or key
    cache[key] = m
    for _, listKey in ipairs({ "runtime_deps", "consume_deps" }) do
        for _, dk in ipairs(m[listKey] or {}) do
            local k = type(dk) == "table" and (dk.output_key or dk.key) or dk
            if k and not cache[k] then worker_ensure_manifest_closure(st, cache, k) end
        end
    end
    return m
end

function M._worker_install_node(payload)
    local st = _G._GCPKG_W_STORE
    if not st or st.root ~= payload.store_root then
        st = store.new(payload.store_root)
        _G._GCPKG_W_STORE = st
        _G._GCPKG_W_MANIFESTS = store.all_manifests(st)
        _G._GCPKG_W_POLICY = config.read_policy(st)
        _G._GCPKG_W_VERIFIED = {}
    end
    local cache = _G._GCPKG_W_MANIFESTS or {}
    for _, dm in pairs(payload.dep_manifests or {}) do
        if dm and dm.key then
            cache[dm.key] = dm
            worker_ensure_manifest_closure(st, cache, dm.key)
        end
    end
    local wOpts = util.merge(payload.opts or {}, {
        _all_manifests = cache,
        _store_policy = _G._GCPKG_W_POLICY,
        _verified_memo = _G._GCPKG_W_VERIFIED,
    })
    local m = install_single_node(st, payload.node, payload.dep_manifests, wOpts)
    if m and m.key then cache[m.key] = m end
    return m
end

function M._worker_install_dag_node(task, shared)
    local st = _G._GCPKG_W_STORE
    if not st or st.root ~= shared.store_root then
        st = store.new(shared.store_root)
        _G._GCPKG_W_STORE = st
        _G._GCPKG_W_MANIFESTS = store.all_manifests(st)
        _G._GCPKG_W_POLICY = config.read_policy(st)
        _G._GCPKG_W_VERIFIED = {}
    end
    local cache = _G._GCPKG_W_MANIFESTS
    local keyDir = util.join(st.work, shared.tx_id, "node_keys")
    local payload = task.payload
    local depManifests = {}
    for _, depNid in ipairs(payload.dep_ids or {}) do
        local kf = util.join(keyDir, store.sanitize_key(depNid) .. ".key")
        local dk = util.trim(fs.read(kf) or "")
        if dk ~= "" then
            local dm = worker_ensure_manifest_closure(st, cache, dk)
            if dm then depManifests[depNid] = dm end
        end
    end
    local wOpts = util.merge(shared.opts or {}, {
        worker_jobs = task.worker_jobs or 1,
        _all_manifests = cache,
        _store_policy = _G._GCPKG_W_POLICY,
        _verified_memo = _G._GCPKG_W_VERIFIED,
    })
    local okN, mOrErr = pcall(install_single_node, st, payload.node, depManifests, wOpts)
    if not okN then
        log.error("node failed:", payload.node.port_id, tostring(mOrErr))
        error(mOrErr, 0)
    end
    local m = mOrErr
    if m and m.key then
        cache[m.key] = m
        fs.mkdirs(keyDir)
        fs.atomic_write(util.join(keyDir, store.sanitize_key(task.id) .. ".key"), m.key)
    end
    return m
end

function M.install(st, requests, opts)
    opts = opts or {}
    trace.start("install:plan", "plan", "scan_index", "")
    local roots = M.resolve_roots(util.merge({ store = st }, opts))
    local index = graph.build_index(roots, {
        store = st,
        offline = opts.offline == true,
        allow_insecure_registry = opts.allow_insecure_registry == true,
    })

    -- Begin monotonic Operation Commit transaction (§8.11 Contract 6)
    local tx = store.begin_transaction(st, {
        op = "install",
        requests = util.deepcopy(requests or {}),
        retention_intent = opts.retention_intent or "runtime",
    })
    tx.id = tx.tx_id
    if opts.trace == true and st and st.logs then
        trace.configure({
            enabled = true,
            interval_ms = opts.trace_interval_ms or 1000,
            verbose = (opts.trace_verbose == true),
            jsonl = util.join(st.logs, "trace-" .. tx.id .. ".jsonl"),
        })
    end

    trace.phase("install:plan", "solve_dag", "")
    local planOpts = util.merge(opts, {
        store = st,
        _tx_id = tx.id,
        store_providers = config.read_providers(st),
        store_modes = config.read_modes(st),
        store_pins = config.read_pins(st),
        store_options = config.read_options(st),
        store_bootstrap_roots = config.read_bootstrap_roots(st),
    })
    local plan = graph.plan(index, requests, planOpts)
    local planMs = trace.finish("install:plan", "ok")
    trace.set_progress(0, #(plan.order or {}))
    log.step(string.format("planned %d node(s) in %.2fs", #(plan.order or {}), (planMs or 0) / 1000.0))

    -- `--safe` mode: pre-flight safety audit & force single-thread interactive confirmation!
    if opts.safe == true then
        safety.configure({ safe = true, store_root = st.root })
    elseif st and st.root then
        safety.configure({ store_root = st.root })
    end
    safety.confirm_plan_if_safe(plan)

    local installed = {} -- node_id -> manifest
    local jobs = (opts.safe == true or safety.is_safe_mode()) and 1 or (tonumber(opts.jobs) or 1)
    local publishedKeys = {}
    local allManifestsCache = opts._all_manifests or store.all_manifests(st)

    -- Check if any planned node or already-installed manifest declares an `in_process` non-thread_safe native plugin.
    local anyPotentialMainVm = false
    for _, m in pairs(allManifestsCache) do
        if type(m.native_plugin) == "table" then
            local iso = m.native_plugin.isolation or (m.permissions and m.permissions.isolation) or "subprocess"
            if iso == "in_process" and m.native_plugin.thread_safe ~= true then
                anyPotentialMainVm = true
                break
            end
        end
    end
    if not anyPotentialMainVm then
        for _, node in ipairs(plan.order) do
            if node.entry and node.entry.remote then
                anyPotentialMainVm = true
                break
            end
            local raw = node.doc and node.doc.raw
            if type(raw) == "table" and type(raw.native_plugin) == "table" then
                local iso = raw.native_plugin.isolation or (node.doc.permissions and node.doc.permissions.isolation) or "subprocess"
                if iso == "in_process" and raw.native_plugin.thread_safe ~= true then
                    anyPotentialMainVm = true
                    break
                end
            end
        end
    end

    local okExec, execErr = pcall(function()
        if jobs <= 1 or #plan.order <= 1 then
            local seqOpts = util.merge(planOpts, { _all_manifests = allManifestsCache })
            for _, node in ipairs(plan.order) do
                if gcpkg.sys.interrupted() then
                    error("installation interrupted by signal")
                end
                local m = install_single_node(st, node, installed, seqOpts)
                installed[node.node_id] = m
                if m and m.key then allManifestsCache[m.key] = m end
                publishedKeys[#publishedKeys + 1] = m.key
            end
        elseif not anyPotentialMainVm and type(gcpkg.sys.parallel_dag) == "function" then
            -- Full wave-free C++ `parallel_dag` scheduling: worker VMs boot ONCE and stay warm across all atoms!
            local dagNodes = {}
            local workerPlanOpts = util.deepcopy(planOpts)
            workerPlanOpts.store = nil
            workerPlanOpts._all_manifests = nil
            for _, node in ipairs(plan.order) do
                local depIds = util.uniq(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {}))
                -- Strip non-serializable Lua functions/metatables if any (entry.registry.provider) before crossing C++ boundary.
                local cleanNode = util.deepcopy(node)
                if cleanNode.entry then
                    cleanNode.entry = {
                        id = cleanNode.entry.id,
                        rel_id = cleanNode.entry.rel_id,
                        dir = cleanNode.entry.dir,
                        root = cleanNode.entry.root,
                        root_name = cleanNode.entry.root_name,
                        remote = cleanNode.entry.remote,
                    }
                end
                dagNodes[#dagNodes + 1] = {
                    id = node.node_id,
                    deps = depIds,
                    payload = {
                        node = cleanNode,
                        dep_ids = depIds,
                    },
                }
            end
            local dagRes = gcpkg.sys.parallel_dag(dagNodes, "gcpkg.port", "_worker_install_dag_node", {
                init_module = "gcpkg.worker_init",
                init_fn = "init",
                shared = {
                    store_root = st.root,
                    tx_id = tx.id,
                    allow_roots = paths.roots,
                    manifest_keys = util.keys(allManifestsCache),
                    opts = workerPlanOpts,
                },
                jobs = jobs,
                fail_fast = true,
            })
            for _, node in ipairs(plan.order) do
                local r = dagRes.results and dagRes.results[node.node_id]
                if not r or not r.ok then
                    error("parallel install failed for " .. node.port_id .. ": " .. tostring(r and r.err or "unknown"))
                end
                installed[node.node_id] = r.value
                if r.value and r.value.key then allManifestsCache[r.value.key] = r.value end
                publishedKeys[#publishedKeys + 1] = r.value.key
            end
        else
            local pending = {}
            for _, node in ipairs(plan.order) do pending[node.node_id] = node end
            local remaining = #plan.order
            while remaining > 0 do
                if gcpkg.sys.interrupted() then error("installation interrupted by signal") end
                local allNow = allManifestsCache
                local readyParallel, readyMain = {}, {}
                for _, node in ipairs(plan.order) do
                    if pending[node.node_id] then
                        local depsReady = true
                        for _, d in ipairs(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {})) do
                            if not installed[d] then depsReady = false; break end
                        end
                        if depsReady then
                            if requires_main_vm(node, installed, allNow) then
                                readyMain[#readyMain + 1] = node
                            else
                                readyParallel[#readyParallel + 1] = node
                            end
                        end
                    end
                end
                local seqOpts = util.merge(planOpts, { _all_manifests = allManifestsCache })
                for _, node in ipairs(readyMain) do
                    local m = install_single_node(st, node, installed, seqOpts)
                    installed[node.node_id] = m
                    if m and m.key then allManifestsCache[m.key] = m end
                    publishedKeys[#publishedKeys + 1] = m.key
                    pending[node.node_id] = nil
                    remaining = remaining - 1
                end
                if #readyParallel == 1 then
                    local node = readyParallel[1]
                    local m = install_single_node(st, node, installed, seqOpts)
                    installed[node.node_id] = m
                    if m and m.key then allManifestsCache[m.key] = m end
                    publishedKeys[#publishedKeys + 1] = m.key
                    pending[node.node_id] = nil
                    remaining = remaining - 1
                elseif #readyParallel > 1 then
                    local items = {}
                    for _, node in ipairs(readyParallel) do
                        local depSlice = {}
                        for _, d in ipairs(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {})) do
                            depSlice[d] = installed[d]
                        end
                        items[#items + 1] = {
                            store_root = st.root,
                            node = node,
                            dep_manifests = depSlice,
                            opts = planOpts,
                        }
                    end
                    local results = gcpkg.sys.parallel_map(items, "gcpkg.port", "_worker_install_node", {
                        init_module = "gcpkg.worker_init",
                        init_fn = "init",
                        shared = {
                            store_root = st.root,
                            allow_roots = paths.roots,
                            manifest_keys = util.keys(allNow),
                        },
                        jobs = jobs,
                    })
                    for idx, node in ipairs(readyParallel) do
                        local r = results[idx]
                        if not r or not r.ok then
                            error("parallel install failed for " .. node.port_id .. ": " .. tostring(r and r.err or "unknown"))
                        end
                        installed[node.node_id] = r.value
                        if r.value and r.value.key then allManifestsCache[r.value.key] = r.value end
                        publishedKeys[#publishedKeys + 1] = r.value.key
                        pending[node.node_id] = nil
                        remaining = remaining - 1
                    end
                end
            end
        end
    end)

    if not okExec then
        -- Monotonic Operation Commit failure semantics (§8.11 Contract 6):
        --   1. Do NOT delete already-committed shared outputs.
        --   2. Do NOT register failed roots in `ExplicitInstallRoots`.
        tx.state = "aborted"
        tx.published = publishedKeys
        tx.error = tostring(execErr)
        store.update_transaction(st, tx)
        error(execErr, 0)
    end

    -- Post-convergence acyclicity verification on `InstalledRuntimeGraph` (§8.11 Contract 3).
    local finalAll = store.all_manifests(st)
    local okAcyc, cyc = graph.verify_acyclic(finalAll, function(rec) return rec.runtime_deps or {} end)
    if not okAcyc then
        tx.state = "aborted"
        tx.error = "E_DEPENDENCY_CYCLE"
        store.update_transaction(st, tx)
        error("E_DEPENDENCY_CYCLE: post-convergence InstalledRuntimeGraph cycle detected: " .. table.concat(cyc or {}, " -> "))
    end

    -- Operation Commit: register `ExplicitInstallRoots` ONLY after all nodes succeed!
    local rootManifests = {}
    local retentionIntent = opts.retention_intent or "runtime"
    tx.published = publishedKeys
    tx.pending_roots = {}
    for _, rid in ipairs(plan.roots) do
        local rm = installed[rid]
        rootManifests[#rootManifests + 1] = rm
        if rm and rm.key then
            tx.pending_roots[#tx.pending_roots + 1] = { key = rm.key, intent = retentionIntent, port = rm.name }
        end
    end
    store.commit_transaction(st, tx)

    return rootManifests, plan
end

-- Pure structural microkernel check across all ports in `roots` (§8.11 Contract 3 & 10):
-- Domain-specific policies (e.g. atomic checks) live strictly in installable `@check-policy:<name>` plugins!
function M.check(roots, opts)
    opts = opts or {}
    local index = graph.build_index(roots, {
        store = opts.store,
        offline = opts.offline == true,
        allow_insecure_registry = opts.allow_insecure_registry == true,
        full_scan = true,
    })
    local errors = {}
    local warnings = {}
    local count = 0

    for _, id in ipairs(util.keys(index.by_id)) do
        count = count + 1
        local entry = index.by_id[id]
        graph.ensure_entry_doc(entry, opts)
        -- 1. Validate features.yaml structural schema
        for _, e in ipairs(features.validate(entry.doc)) do
            errors[#errors + 1] = id .. ": " .. e
        end
        -- 2. Red Line 5 hard gate: EVERY port MUST have build.lua + active use/plugin/run lua!
        local okLua, luaErr = graph.check_behavior_lua(entry)
        if not okLua then
            errors[#errors + 1] = luaErr
        end
        -- 3. Verify dependency references exist (skip `@capabilities` which depend on host/target `when:`)
        if entry.doc then
            local function check_dep_list(list)
                for _, item in ipairs(list or {}) do
                    local p = features.parse_dep_spec(item)
                    if p.id ~= "" and not p.is_capability and not graph.resolve_id(index, p.id) then
                        errors[#errors + 1] = "E_DANGLING_DEPENDENCY: port '" .. id .. "' references unknown port '" .. p.id .. "'"
                    end
                end
            end
            check_dep_list(entry.doc.build_dependencies)
            check_dep_list(entry.doc.consume_dependencies)
            check_dep_list(entry.doc.runtime_dependencies)
            for _, mDef in pairs(entry.doc.modes or {}) do
                check_dep_list(mDef.build_dependencies)
                check_dep_list(mDef.consume_dependencies)
                check_dep_list(mDef.runtime_dependencies)
            end
            for _, fDef in pairs(entry.doc.features or {}) do
                check_dep_list(fDef.build_requires)
                check_dep_list(fDef.consume_requires)
                check_dep_list(fDef.runtime_requires)
            end
        end
    end

    -- Optional installed policy plugin dispatch (`gcpkg check --policy <name>`, §8.11 Contract 10)
    local appliedPolicies = {}
    if opts.policy and tostring(opts.policy) ~= "" then
        local localRootDirs = {}
        for _, r in ipairs(roots or {}) do
            if type(r) == "string" and r ~= "" and not util.is_uri(r) then
                localRootDirs[#localRootDirs + 1] = r
            end
        end
        local polNames = type(opts.policy) == "table" and opts.policy or { tostring(opts.policy) }
        for _, pname in ipairs(polNames) do
            local cap = "@check-policy:" .. pname
            local prov = opts.store and bus.store_capability(opts.store, cap, { plugin_read_roots = localRootDirs }) or nil
            if not prov or type(prov.check) ~= "function" then
                errors[#errors + 1] = "E_CAPABILITY_NOT_INSTALLED: check policy '" .. pname
                                      .. "' requires an installed provider for '" .. cap .. "'"
            else
                appliedPolicies[#appliedPolicies + 1] = pname
                local res = prov.check(index, opts) or {}
                for _, pe in ipairs(res.errors or {}) do errors[#errors + 1] = tostring(pe) end
                for _, pw in ipairs(res.warnings or {}) do warnings[#warnings + 1] = tostring(pw) end
            end
        end
    end

    return {
        checked = count,
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
        coverage = {
            schema = true,
            references = true,
            selected_graph = false,
            conditional_constraints = false,
            policy_plugins = appliedPolicies,
        },
    }
end

-- Reverse-dependency-protected, lease-safe, spotless uninstall:
--   - Purges pkg/<key>, src/<key>, build/<key>, compdb/<key>.*, logs/<key>.log,
--     manifest/<key>.json, dangling store-active.yaml pins, lock file, and refreshes
--     installed-plugins.json.
--   - Supports `--all` (all matching variants), `--cascade` (reverse-dep closure),
--     `--autoremove` (orphaned deps), `--keep-src`, `--keep-logs`, `--dry-run`, `--force`.
function M.uninstall(st, targets, opts)
    opts = opts or {}
    local all = store.all_manifests(st)
    local removeSet = {}
    local seedKeys = {}

    for _, t in ipairs(targets or {}) do
        local matched
        if opts.all then
            matched = M.find_all_installed(st, t)
        else
            local single = M.find_installed(st, t)
            matched = single and { single } or {}
        end
        if #matched == 0 then
            local sug = M.search_installed(st, t, { limit = 5, min_score = 130 })
            local hint = ""
            if #sug > 0 then
                local names = {}
                for _, s in ipairs(sug) do
                    names[#names + 1] = tostring(s.manifest.name or s.key) .. " (" .. s.key .. ")"
                end
                hint = "\nDid you mean (installed):\n  - " .. table.concat(names, "\n  - ")
            end
            error("E_PORT_NOT_INSTALLED: '" .. tostring(t) .. "' is not installed in store " .. st.root .. hint)
        end
        for _, m in ipairs(matched) do
            if not removeSet[m.key] then
                removeSet[m.key] = true
                seedKeys[#seedKeys + 1] = m.key
            end
        end
    end

    -- Build reverse runtime dependency adjacency: depKey -> list of dependent keys
    local revDeps = {}
    for k, m in pairs(all) do
        for _, depKey in ipairs(m.runtime_deps or {}) do
            local list = revDeps[depKey]
            if not list then list = {}; revDeps[depKey] = list end
            list[#list + 1] = k
        end
    end
    for _, list in pairs(revDeps) do table.sort(list) end

    -- Expand cascade dependents or enforce `E_DEPENDED_BY`.
    if opts.cascade then
        local queue = util.deepcopy(seedKeys)
        local qi = 1
        while qi <= #queue do
            local cur = queue[qi]
            qi = qi + 1
            for _, depOf in ipairs(revDeps[cur] or {}) do
                if not removeSet[depOf] then
                    removeSet[depOf] = true
                    queue[#queue + 1] = depOf
                end
            end
        end
    elseif not opts.force then
        local blockers = {}
        for _, k in ipairs(util.keys(all)) do
            if not removeSet[k] then
                local m = all[k]
                for _, depKey in ipairs(m.runtime_deps or {}) do
                    if removeSet[depKey] then
                        blockers[#blockers + 1] = tostring(m.name or k) .. " (" .. k .. ") depends on " .. depKey
                    end
                end
            end
        end
        if #blockers > 0 then
            error("E_DEPENDED_BY: refusing to uninstall port(s) still depended upon (pass --cascade to remove dependents, or --force to override):\n  - "
                  .. table.concat(blockers, "\n  - "))
        end
    end

    -- Active lease protection (`E_PORT_IN_USE`): NEVER skipped even under `--force` (§8.11 Contract 6)!
    local leased = store.active_leased_keys(st)
    do
        local activeConflicts = {}
        for _, k in ipairs(util.keys(removeSet)) do
            if leased[k] then
                local m = all[k]
                activeConflicts[#activeConflicts + 1] = tostring(m and m.name or k) .. " (" .. k .. ")"
            end
        end
        if #activeConflicts > 0 then
            error("E_PORT_IN_USE: refusing to uninstall port(s) held by an active `gcpkg run` lease (stop running services first):\n  - "
                  .. table.concat(activeConflicts, "\n  - "))
        end
    end

    -- Optional `--autoremove`: iteratively collect orphaned dependencies of removed ports.
    if opts.autoremove then
        local activeSlots = store.read_active_slots(st)
        local storePins = config.read_pins(st)
        local explicitRoots = store.read_explicit_roots(st)
        local pinnedSet = {}
        for _, pk in pairs(activeSlots) do pinnedSet[pk] = true end
        for _, pk in pairs(storePins) do pinnedSet[pk] = true end
        for rk in pairs(explicitRoots) do
            if not removeSet[rk] then pinnedSet[rk] = true end
        end

        local changed = true
        while changed do
            changed = false
            local candidates = {}
            for k in pairs(removeSet) do
                local m = all[k]
                if m then
                    for _, dk in ipairs(util.concat(m.runtime_deps or {}, m.consume_deps or {}, m.build_deps or {})) do
                        if all[dk] and not removeSet[dk] then
                            candidates[dk] = true
                        end
                    end
                end
            end
            for _, dk in ipairs(util.keys(candidates)) do
                if not pinnedSet[dk] and not leased[dk] then
                    local stillNeeded = false
                    for _, dependentKey in ipairs(revDeps[dk] or {}) do
                        if not removeSet[dependentKey] then
                            stillNeeded = true
                            break
                        end
                    end
                    if not stillNeeded then
                        removeSet[dk] = true
                        changed = true
                    end
                end
            end
        end
    end

    -- Order removals in reverse dependency order (dependents first, dependencies last).
    local orderedKeys = {}
    local visited = {}
    local function visit(k)
        if visited[k] or not removeSet[k] then return end
        visited[k] = true
        for _, depOf in ipairs(revDeps[k] or {}) do
            if removeSet[depOf] then visit(depOf) end
        end
        orderedKeys[#orderedKeys + 1] = k
    end
    for _, k in ipairs(util.keys(removeSet)) do visit(k) end

    local removedManifests = {}
    local allCleaned = {}
    local allUnpinned = {}

    -- Boundary #79: Five-Gate Safe Host / System / Hybrid Package Uninstall!
    -- Gate 1: Default uninstall ALWAYS cleans ONLY Store projections/artifacts (never touches host!).
    -- Gate 2-5 execute ONLY when `opts.purge_host == true`.
    local hostWillRemove = {}   -- { { channel, package, manifest_key } }
    local hostRemoved = {}      -- { { channel, package } }
    local hostKeptSafe = {}     -- { { channel, package, reason, manifest_key } }

    if opts.purge_host then
        -- Gate 3a: Build current-Store cross-manifest reference set across all REMAINING manifests.
        local remainingHostRefs = {} -- "channel::pkg" -> first remaining manifest key
        for k, rm in pairs(all) do
            if not removeSet[k] and type(rm.host_provenance) == "table" then
                local hp = rm.host_provenance
                local ch = tostring(hp.channel or "")
                local function mark_ref(list)
                    for _, pkg in ipairs(list or {}) do
                        local rk = ch .. "::" .. tostring(pkg)
                        if not remainingHostRefs[rk] then remainingHostRefs[rk] = k end
                    end
                end
                mark_ref(hp.installed_packages)
                mark_ref(hp.referenced_packages)
                mark_ref(hp.transitive_installed)
                mark_ref(hp.requested_packages)
            end
        end

        -- Gate 2 & 3a: Strict provenance whitelist + cross-manifest refcount filter.
        local candByChannel = {} -- channelId -> ordered list of { pkg, manifest_key }
        local seenCand = {}      -- "channel::pkg" -> true
        for _, key in ipairs(orderedKeys) do
            local m = all[key]
            if m and m.scope == "system" then
                local hp = m.host_provenance
                -- Boundary #79 Gate 2: combine immutable `manifest.host_provenance` + mutable `.gcpkg/host-state/<key>.json`
                -- and require explicit `ownership == "installed_by_gcpkg" | "partial"` (unknown => conservative KEEP!).
                local hostStatePath = st["host-state"] and util.join(st["host-state"], store.sanitize_key(key) .. ".json") or nil
                local hostStateDoc = nil
                if hostStatePath and fs.isfile(hostStatePath) then
                    local okHs, hs = pcall(require("gcpkg.json").decode, fs.read(hostStatePath) or "")
                    if okHs and type(hs) == "table" then hostStateDoc = hs end
                end
                local effOwnership = (hostStateDoc and hostStateDoc.ownership) or (type(hp) == "table" and hp.ownership) or "referenced"
                local isOwned = (effOwnership == "installed_by_gcpkg" or effOwnership == "partial")
                if type(hp) ~= "table" or m.mode == "external" or not isOwned
                   or (hostStateDoc and (hostStateDoc.rebound == true or hostStateDoc.externally_modified == true)) then
                    local ch = type(hp) == "table" and tostring(hp.channel or m.mode or "external") or tostring(m.mode or "system")
                    local pkgs = (type(hp) == "table" and type(hp.referenced_packages) == "table" and #hp.referenced_packages > 0)
                                 and hp.referenced_packages
                                 or ((type(hp) == "table" and hp.requested_packages) or { m.name or key })
                    if opts.strict_purge_host and not opts.dry_run then
                        error("E_HOST_PACKAGE_NOT_OWNED: refusing --strict-purge-host on non-gcpkg-owned host package(s): "
                              .. table.concat(pkgs, ", "))
                    end
                    for _, pkg in ipairs(pkgs) do
                        hostKeptSafe[#hostKeptSafe + 1] = {
                            channel = ch,
                            package = tostring(pkg),
                            manifest_key = key,
                            reason = "host-referenced (not installed by gcpkg)",
                        }
                    end
                else
                    local ch = tostring(hp.channel or "")
                    for _, rpkg in ipairs(hp.referenced_packages or {}) do
                        hostKeptSafe[#hostKeptSafe + 1] = {
                            channel = ch,
                            package = tostring(rpkg),
                            manifest_key = key,
                            reason = "host-referenced (pre-existing or upgraded on host)",
                        }
                    end
                    local rawCands = util.deepcopy(hp.installed_packages or {})
                    if opts.purge_host_transitive then
                        for _, tpkg in ipairs(hp.transitive_installed or {}) do
                            rawCands[#rawCands + 1] = tpkg
                        end
                    else
                        for _, tpkg in ipairs(hp.transitive_installed or {}) do
                            hostKeptSafe[#hostKeptSafe + 1] = {
                                channel = ch,
                                package = tostring(tpkg),
                                manifest_key = key,
                                reason = "transitive OS dep (pass --purge-host-transitive to consider)",
                            }
                        end
                    end
                    for _, pkg in ipairs(rawCands) do
                        local pName = tostring(pkg)
                        local rk = ch .. "::" .. pName
                        if remainingHostRefs[rk] then
                            hostKeptSafe[#hostKeptSafe + 1] = {
                                channel = ch,
                                package = pName,
                                manifest_key = key,
                                reason = "still referenced by Store manifest " .. tostring(remainingHostRefs[rk]),
                            }
                        elseif not seenCand[rk] then
                            seenCand[rk] = true
                            local bucket = candByChannel[ch]
                            if not bucket then bucket = {}; candByChannel[ch] = bucket end
                            bucket[#bucket + 1] = { package = pName, manifest_key = key }
                        end
                    end
                end
            end
        end

        -- Gate 4: Delegate surviving candidates to the corresponding installed channel plugin
        -- (which performs Gate 3b cross-Store host ledger check + OS rdepends + Essential protection).
        local chNames = util.keys(candByChannel)
        if #chNames > 0 then
            local hostHome = config.home()
            local uninstWriteRoots = { st.cache }
            local uninstReadRoots = { st.root }
            if hostHome and hostHome ~= "" and not sandbox.is_forbidden_host_dir(hostHome) then
                local envHome = gcpkg.sys.getenv and gcpkg.sys.getenv("GCPKG_HOME") or ""
                if envHome ~= "" then
                    paths.allow_root(hostHome)
                    uninstWriteRoots[#uninstWriteRoots + 1] = hostHome
                    uninstReadRoots[#uninstReadRoots + 1] = hostHome
                    -- Authorize read inspection of other Stores listed in `$GCPKG_HOME/host-pkg-refs.json`
                    -- so Boundary #79 Gate 3b cross-Store reference verification respects C++20 `fs_gate`!
                    local ledgerFile = util.join(hostHome, "host-pkg-refs.json")
                    if fs.isfile(ledgerFile) then
                        local okL, ldoc = pcall(require("gcpkg.json").decode, fs.read(ledgerFile) or "")
                        if okL and type(ldoc) == "table" then
                            local seenOther = {}
                            for _, chId in ipairs(chNames) do
                                for _, item in ipairs(candByChannel[chId]) do
                                    local rk = tostring(chId) .. "::" .. tostring(item.package)
                                    local entry = ldoc[rk]
                                    if type(entry) == "table" then
                                        for otherStore, _ in pairs(entry) do
                                            local osStr = tostring(otherStore)
                                            if osStr ~= "" and osStr ~= st.root and not seenOther[osStr]
                                               and not sandbox.is_forbidden_host_dir(osStr) then
                                                seenOther[osStr] = true
                                                if gcpkg.sys and type(gcpkg.sys.fs_gate_allow_read) == "function" then
                                                    gcpkg.sys.fs_gate_allow_read(osStr)
                                                end
                                                uninstReadRoots[#uninstReadRoots + 1] = osStr
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            local storeScope = bus.load_installed(st, { read_roots = uninstReadRoots, write_roots = uninstWriteRoots })
            for _, chId in ipairs(chNames) do
                if chId == "" or not storeScope:has(chId) then
                    error("E_PLUGIN_NOT_INSTALLED: cannot --purge-host for channel '" .. chId
                          .. "' because its channel plugin is not installed in store " .. st.root
                          .. " (host packages left untouched)")
                end
                local chApi = storeScope:use(chId)
                if type(chApi) ~= "table" or type(chApi.uninstall_host_pkgs) ~= "function" then
                    error("E_PLUGIN_NOT_INSTALLED: installed channel plugin '" .. chId
                          .. "' does not implement safe uninstall_host_pkgs()")
                end
                local pkgNames = {}
                local keyByPkg = {}
                local provByPkg = {}
                for _, item in ipairs(candByChannel[chId]) do
                    pkgNames[#pkgNames + 1] = item.package
                    keyByPkg[item.package] = item.manifest_key
                    local mm = all[item.manifest_key]
                    if mm and type(mm.host_provenance) == "table" then
                        provByPkg[item.package] = mm.host_provenance
                    end
                end
                local res = chApi.uninstall_host_pkgs({
                    store = st,
                    store_root = st.root,
                    cache_dir = st.cache,
                    home = hostHome,
                    scope = storeScope,
                }, pkgNames, {
                    dry_run = (opts.dry_run == true),
                    strict_purge_host = (opts.strict_purge_host == true),
                    removed_keys = orderedKeys,
                    provenance_by_pkg = provByPkg,
                }) or {}
                for _, p in ipairs(res.will_remove or {}) do
                    hostWillRemove[#hostWillRemove + 1] = {
                        channel = chId, package = tostring(p), manifest_key = keyByPkg[tostring(p)],
                    }
                end
                for _, p in ipairs(res.removed or {}) do
                    hostRemoved[#hostRemoved + 1] = {
                        channel = chId, package = tostring(p), manifest_key = keyByPkg[tostring(p)],
                    }
                end
                for _, item in ipairs(res.kept or {}) do
                    if type(item) == "table" then
                        if opts.strict_purge_host and not opts.dry_run then
                            error("E_HOST_PACKAGE_PROTECTED: refusing --strict-purge-host for protected host package '"
                                  .. tostring(item.package or item.name or "") .. "': " .. tostring(item.reason or "protected"))
                        end
                        hostKeptSafe[#hostKeptSafe + 1] = {
                            channel = chId,
                            package = tostring(item.package or item.name or ""),
                            manifest_key = keyByPkg[tostring(item.package or "")],
                            reason = tostring(item.reason or "protected by host OS"),
                        }
                    else
                        hostKeptSafe[#hostKeptSafe + 1] = {
                            channel = chId,
                            package = tostring(item),
                            manifest_key = keyByPkg[tostring(item)],
                            reason = "protected by host OS",
                        }
                    end
                end
            end
        end
    end

    for _, key in ipairs(orderedKeys) do
        local m = all[key]
        if m then
            local function do_purge()
                local cleaned, unpinned = store.clean_slot_artifacts(st, key, m, opts)
                for _, p in ipairs(cleaned) do allCleaned[#allCleaned + 1] = p end
                for _, u in ipairs(unpinned) do allUnpinned[#allUnpinned + 1] = u end
                removedManifests[#removedManifests + 1] = m
                if opts.dry_run then
                    log.info("[dry-run] would uninstall:", m.name, m.version, "(" .. key .. ")",
                             "[" .. tostring(#cleaned) .. " artifact(s)]")
                else
                    log.info("uninstalled:", m.name, m.version, "(" .. key .. ")",
                             "[" .. tostring(#cleaned) .. " artifact(s) cleaned]")
                end
            end
            if opts.dry_run then
                do_purge()
            else
                -- Stable `.lock` files are NEVER unlinked during uninstall (§8.11 Contract 6)!
                store.with_key_lock(st, key, do_purge)
                store.remove_explicit_root(st, key)
            end
        end
    end

    if not opts.dry_run then
        local remainingAll = store.all_manifests(st)
        if opts.prune_pins then
            for _, dp in ipairs(config.prune_dangling_pins(st, remainingAll, false)) do
                allUnpinned[#allUnpinned + 1] = "config.pin:" .. dp
            end
        end
        store.sync_plugin_index(st, remainingAll)
    end

    return {
        removed = removedManifests,
        cleaned_paths = allCleaned,
        unpinned = allUnpinned,
        host_will_remove = hostWillRemove,
        host_removed = hostRemoved,
        host_kept_safe = hostKeptSafe,
        dry_run = (opts.dry_run == true),
    }
end

-- Lease-respecting, multi-host-binding-safe, retention-intent-aware GC (§8.12 Model 4).
function M.gc(st, opts)
    opts = opts or {}
    local all = store.all_manifests(st)
    local leased = store.active_leased_keys(st)
    local activeSlots = store.read_active_slots(st)
    local storePins = config.read_pins(st)
    local explicitRoots = store.read_explicit_roots(st)
    local allHostBindingKeys = store.all_host_binding_keys(st)

    -- Assemble GC roots with per-root retention intent (`runtime` | `development` | `sdk`)
    -- and delegate closure computation to the single generic `graph.project()` primitive!
    local gcRoots = {}
    for k in pairs(leased) do gcRoots[#gcRoots + 1] = { key = k, intent = "runtime" } end
    for _, k in pairs(activeSlots) do gcRoots[#gcRoots + 1] = { key = k, intent = "development" } end
    for _, k in pairs(storePins) do gcRoots[#gcRoots + 1] = { key = k, intent = "development" } end
    for k, rec in pairs(explicitRoots) do
        local intent = (type(rec) == "table" and rec.intent) or "runtime"
        gcRoots[#gcRoots + 1] = { key = k, intent = intent }
    end
    for k in pairs(allHostBindingKeys) do
        gcRoots[#gcRoots + 1] = { key = k, intent = "runtime" }
    end
    for _, k in ipairs(opts.keep_keys or {}) do
        gcRoots[#gcRoots + 1] = { key = k, intent = opts.retention_intent or "development" }
    end

    local proj = graph.project(all, gcRoots, {
        purpose = "retain",
        host_bindings = store.read_host_bindings(st),
    })
    local keep = proj.keys

    local removed = {}
    local prunedManifests = {}

    local function sweep(p)
        if not fs.exists(p) and not fs.is_symlink(p) then return end
        if not opts.dry_run then fs.rm(p) end
        removed[#removed + 1] = p
    end

    -- 0. Prune stale lease files whose owner PID+start_time has exited (Boundary #59).
    for _, staleP in ipairs(store.prune_stale_leases(st, opts.dry_run)) do
        removed[#removed + 1] = staleP
    end

    -- 1. Prune unretained manifests (if `--prune`), holding per-key lock & re-checking active leases (§8.11 #6).
    if opts.prune_unpinned then
        for _, k in ipairs(util.keys(all)) do
            if not keep[k] then
                local m = all[k]
                local function do_gc_prune()
                    if not opts.dry_run then
                        local liveLeases = store.active_leased_keys(st)
                        if liveLeases[k] then return end
                    end
                    local cleaned = store.clean_slot_artifacts(st, k, m, opts)
                    for _, cp in ipairs(cleaned) do removed[#removed + 1] = cp end
                    prunedManifests[#prunedManifests + 1] = k
                    all[k] = nil
                end
                if opts.dry_run then
                    do_gc_prune()
                else
                    store.with_key_lock(st, k, do_gc_prune)
                end
            end
        end
    end

    -- 2. Clean stale staging / backup / orphaned dirs under `pkg/`.
    if fs.isdir(st.pkg) then
        for _, entry in ipairs(fs.listdir(st.pkg) or {}) do
            if entry:match("^%.stage%-") or entry:match("^%.old%-") or not all[entry] then
                sweep(util.join(st.pkg, entry))
            end
        end
    end

    -- 3. Clean orphaned `src/<key>/` directories.
    if fs.isdir(st.src) then
        for _, entry in ipairs(fs.listdir(st.src) or {}) do
            if not all[entry] then
                sweep(util.join(st.src, entry))
            end
        end
    end

    -- 4. Clean orphaned `build/<key>/` (or ALL `build/*` when `--clean-build` is passed).
    if fs.isdir(st.build) then
        for _, entry in ipairs(fs.listdir(st.build) or {}) do
            if opts.clean_build or not all[entry] then
                sweep(util.join(st.build, entry))
            end
        end
    end

    -- 5. Clean orphaned `compdb/<key>.json(l)` fragments.
    if fs.isdir(st.compdb) then
        for _, entry in ipairs(fs.listdir(st.compdb) or {}) do
            local key = entry:match("^(.+)%.jsonl?$")
            if key and not all[key] then
                sweep(util.join(st.compdb, entry))
            end
        end
    end

    -- 6. Clean orphaned `logs/<key>.log` files.
    if fs.isdir(st.logs) then
        for _, entry in ipairs(fs.listdir(st.logs) or {}) do
            local key = entry:match("^(.+)%.log$")
            if key and not all[key] then
                sweep(util.join(st.logs, entry))
            end
        end
    end

    -- 7. Clean aborted remote transfer dirs under `.gcpkg/incoming/`.
    if fs.isdir(st.incoming) then
        for _, entry in ipairs(fs.listdir(st.incoming) or {}) do
            sweep(util.join(st.incoming, entry))
        end
    end

    -- 8. Clean orphaned `.gcpkg/instances/<id>/` dirs that have no active lease file.
    if fs.isdir(st.instances) then
        local activeLeaseIds = {}
        if fs.isdir(st.leases) then
            for _, lname in ipairs(fs.listdir(st.leases) or {}) do
                local lid = lname:match("^(.+)%.json$")
                if lid then activeLeaseIds[lid] = true end
            end
        end
        for _, entry in ipairs(fs.listdir(st.instances) or {}) do
            if not activeLeaseIds[store.sanitize_key(entry)] and not activeLeaseIds[entry] then
                sweep(util.join(st.instances, entry))
            end
        end
    end

    -- 9. Clean completed/aborted `.gcpkg/work/<tx_id>/` dirs (NEVER delete `.gcpkg/locks/*.lock`!).
    if fs.isdir(st.work) then
        local liveTx = {}
        local curHost = store.host_id()
        if fs.isdir(st.transactions) then
            for _, tf in ipairs(fs.listdir(st.transactions) or {}) do
                local okT, doc = pcall(require("gcpkg.json").decode, fs.read(util.join(st.transactions, tf)) or "")
                local tid = okT and type(doc) == "table" and (doc.tx_id or doc.id) or nil
                local inFlight = okT and type(doc) == "table"
                    and (doc.state == "preparing" or doc.state == "publishing" or doc.state == "in_progress")
                if tid and inFlight then
                    local alive = false
                    if doc.host_id and doc.host_id ~= "" and doc.host_id ~= curHost then
                        alive = (os.time() - (tonumber(doc.updated_at or doc.started_at) or 0)) < 7200
                    elseif doc.pid and gcpkg.sys.pid_alive and gcpkg.sys.pid_alive(doc.pid) then
                        alive = true
                        local recStart = tonumber(doc.pid_start_time) or 0
                        if recStart > 0 and type(gcpkg.sys.pid_start_time) == "function" then
                            local curStart = tonumber(gcpkg.sys.pid_start_time(doc.pid)) or 0
                            if curStart > 0 and curStart ~= recStart then alive = false end
                        end
                    end
                    if alive then liveTx[tid] = true end
                end
            end
        end
        for _, entry in ipairs(fs.listdir(st.work) or {}) do
            if not liveTx[entry] then
                sweep(util.join(st.work, entry))
            end
        end
    end

    -- 10. Optional `--cache` or `--registry-cache`.
    if opts.clean_cache and fs.isdir(st.cache) then
        for _, entry in ipairs(fs.listdir(st.cache) or {}) do
            sweep(util.join(st.cache, entry))
        end
    elseif opts.clean_registry_cache then
        for _, sub in ipairs({ "registry", "registries" }) do
            local regCache = util.join(st.cache, sub)
            if fs.isdir(regCache) then
                for _, entry in ipairs(fs.listdir(regCache) or {}) do
                    sweep(util.join(regCache, entry))
                end
            end
        end
    end

    -- 11. Prune dangling `store-active.yaml` slots ONLY; NEVER silently delete user `config.yaml` `pins:`!
    --     (User pins are pruned ONLY via explicit `gcpkg store pins prune`, §8.12 Model 4!)
    local prunedPins = store.prune_dangling_pins(st, all, opts.dry_run)
    if not opts.dry_run then
        store.sync_plugin_index(st, all)
    end

    return {
        removed = removed,
        pruned_manifests = prunedManifests,
        pruned_pins = prunedPins,
        dry_run = (opts.dry_run == true),
    }
end

-- Simulate a planned 4-tuple DAG against `st` (ZERO `build.lua` execution!) to report
-- exact predicted keys, REUSE vs BUILD_NEW status, and mismatch reasons vs existing variants.
function M.simulate_plan(st, plan, opts)
    opts = opts or {}
    local allInstalled = st and store.all_manifests(st) or {}
    local byPort = {}
    for _, m in pairs(allInstalled) do
        local pname = m.name or m.key
        local b = byPort[pname]; if not b then b = {}; byPort[pname] = b end
        b[#b + 1] = m
    end
    local curHost = store.host_id()
    local simulated = {} -- node_id -> { manifest_like, status, predicted_key, reasons, ... }
    local rows = {}

    local function family_root_dir(node)
        local rel = tostring(node.rel_id or "")
        local depth = 0
        for _ in rel:gmatch("/") do depth = depth + 1 end
        local d = node.dir
        for _ = 1, depth do d = util.dirname(d) end
        return d
    end

    for _, node in ipairs(plan.order or {}) do
        if node.pinned_manifest then
            local pm = node.pinned_manifest
            local row = {
                node_id = node.node_id,
                port_id = node.port_id,
                version = node.version,
                actual_version = pm.actual_version,
                mode = node.mode,
                scope = pm.scope or "store",
                profile_id = node.profile_id,
                features = node.features,
                override_sig = node.override_sig,
                predicted_key = pm.key,
                key_state = "EXACT",
                status = "REUSE_PINNED",
                selected_by = "pin",
                build_deps = node.build_deps,
                runtime_deps = node.runtime_deps,
                existing_variants = #(byPort[node.port_id] or {}),
                mismatch_notes = {},
            }
            simulated[node.node_id] = { manifest = pm, row = row }
            rows[#rows + 1] = row
        else
            local familyDir = node.dir and family_root_dir(node) or nil
            local portHash = ""
            if node.dir and fs.isdir(node.dir) then
                local cache = opts._port_hash_cache
                if cache and cache[node.dir] ~= nil then
                    portHash = cache[node.dir]
                else
                    portHash = hash_port_dir(node.dir, familyDir)
                    if cache then cache[node.dir] = portHash end
                end
            end
            local buildDepKeys, consumeDepKeys, runtimeDepKeys, allDepManifests = {}, {}, {}, {}
            local anyDepNew = false
            for _, nid in ipairs(node.build_deps or {}) do
                local s = simulated[nid]
                if s and s.manifest then
                    buildDepKeys[#buildDepKeys + 1] = s.manifest.key
                    allDepManifests[s.manifest.key] = s.manifest
                    if s.row.status == "BUILD_NEW" then anyDepNew = true end
                end
            end
            for _, nid in ipairs(node.consume_deps or {}) do
                local s = simulated[nid]
                if s and s.manifest then
                    consumeDepKeys[#consumeDepKeys + 1] = s.manifest.key
                    allDepManifests[s.manifest.key] = s.manifest
                    if s.row.status == "BUILD_NEW" then anyDepNew = true end
                end
            end
            for _, nid in ipairs(node.runtime_deps or {}) do
                local s = simulated[nid]
                if s and s.manifest then
                    runtimeDepKeys[#runtimeDepKeys + 1] = s.manifest.key
                    allDepManifests[s.manifest.key] = s.manifest
                    if s.row.status == "BUILD_NEW" then anyDepNew = true end
                end
            end
            local abiDigest = ""
            if st then
                local existingDepKeys = {}
                for _, dk in ipairs(util.uniq(util.concat(buildDepKeys, consumeDepKeys, runtimeDepKeys))) do
                    if allInstalled[dk] then existingDepKeys[#existingDepKeys + 1] = dk end
                end
                local okSc, sc = pcall(bus.create_scope, st, existingDepKeys, {
                    lifecycle = "build",
                    owner_id = node.port_id,
                    build_dep_keys = buildDepKeys,
                    consume_dep_keys = consumeDepKeys,
                    runtime_dep_keys = runtimeDepKeys,
                    read_roots = node.dir and { node.dir, familyDir } or {},
                    permissions = (node.doc and node.doc.permissions) or {},
                })
                if okSc and sc then
                    local nodeFacts = (node.profile_id == "none") and {}
                                      or ((node.profile_id == (opts.host_profile_id or "host") and opts.host_facts)
                                          or opts.target_facts or { profile = node.profile_id })
                    local okA, dec = pcall(abi.declared_constraints, sc, nodeFacts, {})
                    if okA and type(dec) == "table" and dec.digest then abiDigest = dec.digest end
                end
            end
            local fp, _ = compute_derivation_digest(node, portHash, allDepManifests, abiDigest, nil, "")
            local reqOut = node.requested_output or "default"
            local key = store.output_key(node.port_id, node.version, fp, reqOut)
            local existing = allInstalled[key]
            local status = "BUILD_NEW"
            local mismatchNotes = {}
            if existing and existing.install_state ~= "retired" and not opts.force
               and (existing.derivation_key == fp or store.is_fresh(existing, fp)) then
                local alive = true
                if existing.scope == "system" then
                    if existing.host_id and existing.host_id ~= "" and existing.host_id ~= curHost then
                        alive = false
                        mismatchNotes[#mismatchNotes + 1] = "foreign host_id (" .. tostring(existing.host_id) .. " ~= " .. curHost .. ")"
                    end
                    if alive then
                        for _, lp in ipairs(existing.liveness_paths or {}) do
                            if not fs.exists(lp) then
                                alive = false
                                mismatchNotes[#mismatchNotes + 1] = "missing liveness path: " .. tostring(lp)
                                break
                            end
                        end
                    end
                end
                if alive then status = "REUSE" end
            else
                if opts.force and existing then
                    mismatchNotes[#mismatchNotes + 1] = "--force rebuild requested"
                elseif existing then
                    mismatchNotes[#mismatchNotes + 1] = "derivation_key/content_hash changed"
                elseif anyDepNew then
                    mismatchNotes[#mismatchNotes + 1] = "one or more dependencies will be newly built"
                end
                local variants = byPort[node.port_id] or {}
                if #variants > 0 and not existing then
                    local reasons = {}
                    for _, vm in ipairs(variants) do
                        local diffs = {}
                        if tostring(vm.version or "") ~= tostring(node.version or "") then
                            diffs[#diffs + 1] = "version=" .. tostring(vm.version) .. " vs " .. tostring(node.version)
                        end
                        if tostring(vm.mode or "") ~= tostring(node.mode or "") then
                            diffs[#diffs + 1] = "mode=" .. tostring(vm.mode) .. " vs " .. tostring(node.mode)
                        end
                        if tostring(vm.profile_id or "") ~= tostring(node.profile_id or "") then
                            diffs[#diffs + 1] = "profile=" .. tostring(vm.profile_id) .. " vs " .. tostring(node.profile_id)
                        end
                        if table.concat(util.sorted_list(vm.features or {}), ",") ~= table.concat(util.sorted_list(node.features or {}), ",") then
                            diffs[#diffs + 1] = "features differ"
                        end
                        if tostring(vm.override_sig or "") ~= tostring(node.override_sig or "") then
                            diffs[#diffs + 1] = "override_sig differs"
                        end
                        if #diffs == 0 then
                            diffs[#diffs + 1] = "dep keys or recipe content_hash differ"
                        end
                        reasons[#reasons + 1] = vm.key .. " (" .. table.concat(diffs, "; ") .. ")"
                    end
                    mismatchNotes[#mismatchNotes + 1] = "existing variant(s) not reused: " .. table.concat(reasons, " | ")
                end
            end

            local md = node.mode_def or {}
            local mutatesHost = (md.mutates_host == true)
            local synthetic = existing or {
                key = key,
                derivation_key = fp,
                name = node.port_id,
                version = node.version,
                mode = node.mode,
                scope = md.scope or "store",
                cache_impact = (node.doc and node.doc.cache_impact) or "build",
                content_hash = portHash,
                fingerprint = fp,
            }
            local keyState
            if node.solve_state == "pending_facts" then
                keyState = "UNRESOLVED"
                mismatchNotes[#mismatchNotes + 1] = "conditional facts unresolved; materialize profile/fact providers first"
            elseif status == "REUSE" then
                keyState = "EXACT"
            elseif md.scope == "system" then
                keyState = "PROBE_REQUIRED"
                mismatchNotes[#mismatchNotes + 1] = "system binding requires Phase B probe_binding() to finalize BindingHash/OutputKey"
            elseif anyDepNew then
                keyState = "PROVISIONAL"
                mismatchNotes[#mismatchNotes + 1] = "predicted_key is PROVISIONAL until uninstalled dependencies / ABI axes are materialized"
            else
                keyState = "EXACT"
            end
            local row = {
                node_id = node.node_id,
                port_id = node.port_id,
                version = node.version,
                actual_version = existing and existing.actual_version or nil,
                mode = node.mode,
                scope = md.scope or "store",
                mutates_host = mutatesHost,
                profile_id = node.profile_id,
                output_name = reqOut,
                features = node.features,
                override_sig = node.override_sig,
                predicted_key = key,
                key_state = keyState,
                status = status,
                selected_by = node.selected_by or (node.override_sig and node.override_sig ~= "" and "override" or "policy/default"),
                build_deps = node.build_deps,
                consume_deps = node.consume_deps,
                runtime_deps = node.runtime_deps,
                existing_variants = #(byPort[node.port_id] or {}),
                mismatch_notes = mismatchNotes,
            }
            simulated[node.node_id] = { manifest = synthetic, row = row }
            rows[#rows + 1] = row
        end
    end

    return {
        roots = plan.roots,
        order = rows,
        by_node_id = simulated,
    }
end

-- Structured multi-scope Store verification (§8.12 Model 4):
-- `opts`: { metadata = bool, content = bool, runtime = bool, development = bool, bindings = bool, full = bool }
function M.verify(st, opts)
    opts = opts or {}
    local full = (opts.full == true)
    local checkMeta = full or (opts.metadata ~= false)
    local checkContent = full or (opts.content == true)
    local checkRuntime = full or (opts.runtime ~= false)
    local checkDev = full or (opts.development == true)
    local checkBindings = full or (opts.bindings == true)

    local errs = {}
    local warnings = {}
    local findings = {}
    local all = {}
    local count = 0
    local curHost = store.host_id()

    local function add_finding(severity, code, key, msg)
        findings[#findings + 1] = { severity = severity, code = code, key = key, message = msg }
        if severity == "error" then
            errs[#errs + 1] = (key and (key .. ": ") or "") .. code .. ": " .. msg
        else
            warnings[#warnings + 1] = (key and (key .. ": ") or "") .. code .. ": " .. msg
        end
    end

    -- 1. Metadata scan: NEVER silently skip corrupt JSON!
    if fs.isdir(st.manifest) then
        for _, fname in ipairs(util.sorted_list(fs.listdir(st.manifest) or {})) do
            local key = fname:match("^(.+)%.json$")
            if key then
                local m = store.read_manifest(st, key)
                if not m then
                    add_finding("error", "E_CORRUPT_MANIFEST", key, "corrupt or unreadable manifest JSON (" .. util.join(st.manifest, fname) .. ")")
                else
                    m.key = m.key or key
                    all[key] = m
                end
            end
        end
    end

    -- 2. Per-artifact verification
    for _, k in ipairs(util.keys(all)) do
        count = count + 1
        local m = all[k]
        if m.install_state == "retired" then
            add_finding("warning", "W_ARTIFACT_RETIRED", k, "artifact is marked retired awaiting lease drain / GC")
        end
        if checkMeta and (not m.prefix or not fs.isdir(m.prefix)) then
            add_finding("error", "E_MISSING_PREFIX", k, "missing installed prefix " .. tostring(m.prefix))
        end
        if checkContent and m.prefix and fs.isdir(m.prefix) then
            if m.tree_digest and m.tree_digest ~= "" then
                local actualTree = store.compute_tree_digest(m.prefix)
                if actualTree ~= m.tree_digest then
                    add_finding("error", "E_ARTIFACT_CONTENT_CONFLICT", k,
                        "prefix tree digest mismatch (expected " .. tostring(m.tree_digest) .. ", got " .. tostring(actualTree) .. ")")
                end
            end
            if m.manifest_digest and m.manifest_digest ~= "" then
                local actualMd = store.compute_manifest_digest(m)
                if actualMd ~= m.manifest_digest then
                    add_finding("error", "E_ARTIFACT_CONTENT_CONFLICT", k,
                        "manifest digest mismatch (expected " .. tostring(m.manifest_digest) .. ", got " .. tostring(actualMd) .. ")")
                end
            end
        end
        if m.scope == "system" then
            if m.host_id and m.host_id ~= "" and m.host_id ~= curHost then
                add_finding("warning", "FOREIGN_HOST", k, "system binding belongs to host '" .. tostring(m.host_id) .. "' (current: '" .. curHost .. "')")
            else
                for _, lp in ipairs(m.liveness_paths or {}) do
                    if not fs.exists(lp) then
                        add_finding("error", "E_SYSTEM_PACKAGE_DRIFT", k, "missing host liveness path " .. tostring(lp))
                    end
                end
            end
        end
        if checkRuntime then
            local okC, cErr = bus.verify_runtime_closure(all, k)
            if not okC then
                add_finding("error", "E_BROKEN_PLUGIN_DEPENDENCY", k, tostring(cErr))
            end
        end
        if checkDev then
            local devSeen = {}
            local function check_dev_node(curKey)
                local cm = all[curKey]
                if not cm then return end
                for _, ck in ipairs(cm.consume_deps or {}) do
                    if not all[ck] or all[ck].install_state == "retired" then
                        add_finding("error", "E_BROKEN_DEV_CLOSURE", k, "missing or retired consume_dep '" .. tostring(ck) .. "'")
                    elseif not devSeen[ck] then
                        devSeen[ck] = true
                        check_dev_node(ck)
                    end
                end
            end
            check_dev_node(k)
        end
        for _, bk in ipairs(m.build_deps or {}) do
            if not all[bk] then
                add_finding("warning", "W_BUILD_DEP_PRUNED", k, "build_dep '" .. tostring(bk) .. "' is no longer present in store (runtime unaffected)")
            end
        end
        if type(m.native_plugin) == "table" and m.native_plugin.sha256 then
            local okP, p = pcall(plugins.resolve_binary_path, m)
            if not okP then
                add_finding("error", "E_SANDBOX_VIOLATION", k, tostring(p))
            elseif not p or not fs.isfile(p) then
                add_finding("error", "E_MISSING_NATIVE_PLUGIN", k, "missing native plugin binary " .. tostring(p))
            elseif fs.sha256_file(p) ~= m.native_plugin.sha256 then
                add_finding("error", "E_ARTIFACT_CONTENT_CONFLICT", k, "native plugin SHA-256 mismatch at " .. tostring(p))
            end
        end
    end

    -- 3. Verify local `HostBinding` records when requested
    if checkBindings then
        local bindings = store.read_host_bindings(st)
        for chash, hb in pairs(bindings) do
            if type(hb) == "table" then
                if hb.resolved_system_key and not all[hb.resolved_system_key] then
                    add_finding("error", "E_RUNTIME_CONTRACT_UNRESOLVED", hb.resolved_system_key,
                        "host binding '" .. tostring(chash) .. "' points to missing system key")
                end
                if hb.provider_key and not all[hb.provider_key] then
                    add_finding("error", "E_BINDING_PROVIDER_MISSING", hb.provider_key,
                        "host binding '" .. tostring(chash) .. "' points to missing provider key")
                end
            end
        end
    end

    -- 4. Detect dangling `store-active.yaml` slots & `config.pins`
    for slot, key in pairs(store.read_active_slots(st)) do
        if not all[key] then
            add_finding("error", "E_DANGLING_ACTIVE_SLOT", key, "store-active.yaml slot '" .. tostring(slot) .. "' points to missing artifact")
        end
    end
    for portId, key in pairs(config.read_pins(st)) do
        if not all[key] then
            add_finding("warning", "W_DANGLING_PIN", key, "config.yaml pin '" .. tostring(portId) .. "' points to missing artifact (run `gcpkg store pins prune`)")
        end
    end

    return {
        verified = count,
        ok = (#errs == 0),
        errors = errs,
        warnings = warnings,
        findings = findings,
    }
end

return M
