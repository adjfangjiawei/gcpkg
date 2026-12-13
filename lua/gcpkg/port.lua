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
local plugins = require("gcpkg.plugins")
local version = require("gcpkg.version")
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
        if fs.isdir(abs) and not seen[abs] then
            seen[abs] = true
            roots[#roots + 1] = abs
        end
    end

    -- Scope 1: Project-local `<project>/gcpkg-ports/`
    local projectDir = opts.project_dir or fs.cwd()
    if projectDir and projectDir ~= "" then
        push(util.join(projectDir, "gcpkg-ports"))
    end

    -- Scope 2: User-global `$GCPKG_HOME/ports/` (unless explicitly disabled)
    if opts.inherit_global ~= false then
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
        for _, reg in ipairs(config.read_registries() or {}) do
            push(reg)
        end
    end

    return roots
end

-------------------------------------------------------------------------------
-- 2. Static Content Hash & Fingerprint (with `cache_impact`, Mechanism 5)
-------------------------------------------------------------------------------
local function hash_port_dir(dir, familyDir)
    -- `fs.walk_files(dir)` returns sorted paths RELATIVE to `dir` (Engine.cpp:583).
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

-- Check if a port's structural metadata declares content-locked inputs (domain-agnostic:
-- microkernel NEVER inspects business fields like `source`, `url`, or `rev`; Red Line 1 / #75).
local function has_locked_content_digest(node)
    local md = node.mode_def or {}
    if md.raw and (md.raw.content_locked == true or (type(md.raw.content_digest) == "string" and #md.raw.content_digest >= 32)) then
        return true
    end
    return false
end

local function compute_fingerprint(node, portHash, depManifests)
    local parts = {
        "port=" .. node.port_id,
        "ver=" .. node.version,
        "sig=" .. node.mode_feature_sig,
        "prof=" .. node.profile_id,
        "src=" .. portHash,
    }
    if type(node.args) == "table" and #node.args > 0 then
        parts[#parts + 1] = "args=" .. table.concat(util.sorted_list(node.args), ",")
    end
    if type(node.defines) == "table" and #node.defines > 0 then
        parts[#parts + 1] = "defs=" .. table.concat(util.sorted_list(node.defines), ",")
    end
    if type(node.override_sig) == "string" and node.override_sig ~= "" then
        parts[#parts + 1] = "ov=" .. node.override_sig
    end
    local locked = has_locked_content_digest(node)
    local depKeys = util.keys(depManifests)
    for _, dk in ipairs(depKeys) do
        local dm = depManifests[dk]
        local impact = dm.cache_impact or "build"
        if impact ~= "transport" or not locked then
            parts[#parts + 1] = "dep:" .. dk .. "=" .. tostring(dm.content_hash or dm.fingerprint or "")
        end
    end
    return store.fingerprint(parts), util.short_hash(store.fingerprint(parts), 12)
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
-- 5. Single-Node Installation Engine (OS-locked, Staged, Scoped, Sealed `_ENV`)
-------------------------------------------------------------------------------
local function install_single_node(st, node, depManifestMap, opts)
    opts = opts or {}
    if node.reuse_manifest and not opts.force then
        local m = node.reuse_manifest
        log.info("up-to-date:", node.port_id, node.version, "[" .. node.mode .. "]", "(" .. tostring(m.key) .. ")")
        return m
    end
    -- Boundary #80 Phase B: Materialize remote registry port into canonical content-addressed
    -- tree under `<store>/cache/registries/...` right before hashing & building, then enforce Red Line 5!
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

    -- Compute direct dependency keys for this node's isolated Scope.
    local buildDepKeys = {}
    local runtimeDepKeys = {}
    local allDepManifests = {}
    for _, nid in ipairs(node.build_deps) do
        local dm = depManifestMap[nid]
        if dm then
            buildDepKeys[#buildDepKeys + 1] = dm.key
            allDepManifests[dm.key] = dm
        end
    end
    for _, nid in ipairs(node.runtime_deps) do
        local dm = depManifestMap[nid]
        if dm then
            runtimeDepKeys[#runtimeDepKeys + 1] = dm.key
            allDepManifests[dm.key] = dm
        end
    end

    local fp, fpShort = compute_fingerprint(node, portHash, allDepManifests)

    -- Build isolated Scope(N) separating `runtime_dep_keys` from `build_dep_keys`
    -- so a build plugin's private C libraries NEVER collide with or leak into this port's runtime deps!
    local seedKeys = util.uniq(util.concat(buildDepKeys, runtimeDepKeys))
    local scope = bus.create_scope(st, seedKeys, {
        build_dep_keys = buildDepKeys,
        runtime_dep_keys = runtimeDepKeys,
        read_roots = { node.dir, familyDir },
        permissions = node.doc.permissions or {},
    })

    local nodeFacts = (node.profile_id == (opts.host_profile_id or "host") and opts.host_facts)
                      or opts.target_facts
                      or { profile = node.profile_id }
    local _, abiShort = abi.slot_key_part(scope, nodeFacts)
    local variantHash = util.short_hash(node.mode_feature_hash .. "|" .. node.profile_id .. "|" .. abiShort .. "|" .. fpShort, 12)
    local key = store.key(node.port_id, node.version, variantHash)

    return store.with_key_lock(st, key, function()
        local existing = store.read_manifest(st, key)
        if existing and not opts.force and store.is_fresh(existing, fp) then
            local alive = true
            -- Boundary #44: lightweight liveness + machine-identity verification for host-bound `scope == "system"` manifests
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
                        if actual and not version.satisfies(actual, rq) then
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
                log.info("up-to-date:", node.port_id, node.version, "[" .. node.mode .. "]", "(" .. key .. ")")
                return existing
            end
        end

        log.step("installing", node.port_id, node.version, "mode=" .. node.mode, "profile=" .. node.profile_id)
        local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
        local stagePrefix = util.join(st.pkg, ".stage-" .. key .. "-" .. nonce)
        local buildDir = util.join(st.build, key)
        -- Boundary #40: strict per-slot `src/<key>/` isolation (zero concurrent variant collisions!)
        local srcDir = util.join(st.src, key)
        local logPath = store.log_path(st, key)

        if fs.isdir(stagePrefix) then fs.rm(stagePrefix) end
        if fs.isdir(buildDir) then fs.rm(buildDir) end
        fs.mkdirs(stagePrefix)
        fs.mkdirs(buildDir)
        fs.mkdirs(srcDir)

        -- Re-create scope with write permissions strictly limited to stagePrefix, buildDir, srcDir, cache.
        local writeRoots = { stagePrefix, buildDir, srcDir, st.cache, st.compdb, st.logs }
        local buildScope = bus.create_scope(st, seedKeys, {
            build_dep_keys = buildDepKeys,
            runtime_dep_keys = runtimeDepKeys,
            read_roots = { node.dir, familyDir, st.root },
            write_roots = writeRoots,
            permissions = node.doc.permissions or {},
        })
        local fsProxy = buildScope:fs()
        local secretFn = sandbox.make_secret_fn(node.doc.permissions)

        local nativePluginRecord = nil
        local extraManifestFields = {}
        local buildEnv = { PATH = buildScope:path_env() }
        local buildTools = {}

        local ctx = {
            name = node.port_id,
            port_id = node.port_id,
            rel_id = node.rel_id,
            key = key,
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
            prefix = stagePrefix,
            final_prefix = util.join(st.pkg, key),
            build_dir = buildDir,
            src_dir = srcDir,
            port_dir = node.dir,
            cache_dir = st.cache,
            store = { root = st.root, cache = st.cache, compdb = st.compdb, logs = st.logs },
            log = logPath,
            env = buildEnv,
            tools = buildTools,
            doc = util.deepcopy(node.doc),
            meta = util.deepcopy(node.doc.raw or {}),
            permissions = util.deepcopy(node.doc.permissions or {}),
            allow_host_install = (opts.allow_host_install == true),
            allow_network_build = (opts.allow_network_build == true),
            offline = (opts.offline == true),
            prev_host_provenance = (existing and type(existing.host_provenance) == "table")
                                   and util.deepcopy(existing.host_provenance) or nil,
            fs = fsProxy,
            secret = secretFn,

            -- Dependency-scoped queries & plugins (Red Line 3)
            dep = function(idOrCap) return buildScope:dep(idOrCap) end,
            deps = function() return buildScope:deps() end,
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

            -- Zero-dependency pure Lua plugin / port file installer primitive (Section 9.2)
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

            -- Native `.so` plugin compile helper (compile-only, safe for cross-compilation!)
            compile_native_plugin = function(spec)
                local meta, outPath = plugins.compile(buildScope, util.merge({
                    prefix = stagePrefix,
                    build_dir = buildDir,
                    port_dir = node.dir,
                    permissions = node.doc.permissions,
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

        -- Activate `use.lua` strictly for:
        --   1. All transitive `runtime_deps` (headers/libs/data ports for this target), AND
        --   2. Non-link `build_deps` (`exports_link_artifacts == false`: compilers/build tools/CLIs)
        --      NEVER leaking a build plugin's private C library runtime_deps (e.g. libcurl's openssl)
        --      into this port's CPATH/LIBRARY_PATH/PKG_CONFIG_PATH/CMAKE_PREFIX_PATH!
        local activatedUseKeys = {}
        local function run_use_lua(dm)
            if not dm or not dm.key or activatedUseKeys[dm.key] then return end
            activatedUseKeys[dm.key] = true
            local useRel = dm.use_entry or "share/gcpkg/use.lua"
            local usePath = dm.prefix and (util.isabs(useRel) and useRel or util.join(dm.prefix, useRel)) or nil
            if usePath and fs.isfile(usePath) then
                local useMod = sandbox.load_file(usePath, {
                    port_dir = util.dirname(usePath),
                    extra_code_roots = { dm.prefix },
                    scope = buildScope,
                    permissions = dm.permissions or {},
                })
                if type(useMod) == "table" and type(useMod.activate) == "function" then
                    useMod.activate(ctx, buildEnv, util.deepcopy(dm))
                elseif type(useMod) == "function" then
                    useMod(ctx, buildEnv, util.deepcopy(dm))
                end
            end
        end
        for _, dm in ipairs(buildScope:all_deps() or {}) do
            if dm.exports_link_artifacts == false then run_use_lua(dm) end
        end
        for _, dm in ipairs(buildScope:deps() or {}) do
            run_use_lua(dm)
        end

        -- Load & run `<portDir>/build.lua` inside a fresh sealed `_ENV`!
        local buildScript = util.join(node.dir, "build.lua")
        if not fs.isfile(buildScript) then
            fs.rm(stagePrefix)
            error("E_PORT_MISSING_BEHAVIOR_LUA: missing build.lua in " .. node.dir)
        end

        local okRun, runErr = pcall(function()
            local spec = sandbox.load_file(buildScript, {
                port_dir = node.dir,
                family_dir = familyDir,
                port_meta = node.doc.raw,
                scope = buildScope,
                permissions = node.doc.permissions or {},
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
        if not okRun then
            fs.rm(stagePrefix)
            error("build failed for " .. node.port_id .. ": " .. tostring(runErr), 0)
        end

        -- Validate probed `actual_version` for host-bound `scope == "system"` builds against
        -- BOTH `doc.version_range` AND every incoming dependency `version_req` constraint!
        local effScope = extraManifestFields.scope or node.mode_def.scope or "store"
        if effScope == "system" then
            local actual = extraManifestFields.actual_version
            if actual and tostring(actual) ~= "" then
                if node.doc and node.doc.version_range and node.doc.version_range ~= ""
                   and not version.satisfies(actual, node.doc.version_range) then
                    fs.rm(stagePrefix)
                    error("E_CHANNEL_VERSION_MISMATCH: system '" .. tostring(node.port_id)
                          .. "' probed host version '" .. tostring(actual)
                          .. "' outside supported version_range '" .. tostring(node.doc.version_range) .. "'")
                end
                for _, rq in ipairs(node.version_reqs or {}) do
                    if not version.satisfies(actual, rq) then
                        fs.rm(stagePrefix)
                        error("E_CHANNEL_VERSION_MISMATCH: system '" .. tostring(node.port_id)
                              .. "' probed host version '" .. tostring(actual)
                              .. "' does not satisfy required constraint '" .. tostring(rq)
                              .. "' (use `[mode=source]` to build the required version)")
                    end
                end
            end
        end

        -- Package immutable active behavior scripts (`use.lua`, `plugin.lua`, `run.lua`, `features.yaml`).
        local packaged = package_behavior_files(node.dir, stagePrefix, node.doc)

        -- Inspect ABI dynamically via axes registered in `buildScope`.
        local artAbi = (#buildScope:abi_axes() > 0) and abi.inspect_artifact(buildScope, stagePrefix) or {}

        local manifest = util.merge(extraManifestFields, {
            schema = 2,
            key = key,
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
            host_id = (effScope == "system") and store.host_id() or nil,
            cache_impact = node.cache_impact,
            exports_link_artifacts = node.exports_link_artifacts,
            provides = node.doc.raw and node.doc.raw.provides or {},
            permissions = node.doc.permissions or {},
            executable = node.doc.executable == true,
            run_mode = node.doc.run_mode or "task",
            stdin_mode = node.doc.stdin_mode,
            plugin_entry = packaged.plugin_entry,
            use_entry = packaged["use.lua"],
            run_entry = packaged["run.lua"],
            native_plugin = nativePluginRecord or extraManifestFields.native_plugin,
            build_deps = buildDepKeys,
            runtime_deps = runtimeDepKeys,
            content_hash = portHash,
            fingerprint = fp,
            abi = artAbi,
            installed_at = os.time(),
        })

        -- Allow plugins in `buildScope` (e.g. relocators, metadata scanners) to run `post_build` hooks.
        buildScope:collect("post_build", ctx, manifest)

        -- Atomic two-phase commit into `<store>/pkg/<key>` + `<store>/manifest/<key>.json`.
        store.commit_staged(st, key, stagePrefix, manifest)
        if type(manifest.native_plugin) == "table" then
            store.sync_plugin_index(st)
        end
        log.info("installed:", node.port_id, node.version, "->", key)
        return manifest
    end)
end

-------------------------------------------------------------------------------
-- 6. Public Lifecycle Operations: `install`, `check`, `uninstall`, `gc`, `verify`
-------------------------------------------------------------------------------
-- Boundary #17: detect whether a DAG node depends on any non-`thread_safe` build-time
-- native `.so` plugin (if so, MUST execute serially on the main coordinator VM).
local function requires_main_vm(node, installedMap)
    for _, depId in ipairs(util.concat(node.build_deps or {}, node.runtime_deps or {})) do
        local dm = installedMap[depId]
        if dm and type(dm.native_plugin) == "table" and dm.native_plugin.thread_safe ~= true then
            return true
        end
    end
    return false
end

-- Worker VM entry point invoked by C++ Scheduler `parallel_dag` / `parallel_map`.
function M._worker_install_node(payload)
    local st = store.new(payload.store_root)
    return install_single_node(st, payload.node, payload.dep_manifests, payload.opts)
end

function M.install(st, requests, opts)
    opts = opts or {}
    local roots = M.resolve_roots(opts)
    local index = graph.build_index(roots, {
        store = st,
        offline = opts.offline == true,
        allow_insecure_registry = opts.allow_insecure_registry == true,
    })

    -- Merge Store `config.yaml` providers, mode policies, exact pins, and per-port options scoped strictly to `st`!
    local planOpts = util.merge(opts, {
        store = st,
        store_providers = config.read_providers(st),
        store_modes = config.read_modes(st),
        store_pins = config.read_pins(st),
        store_options = config.read_options(st),
    })
    local plan = graph.plan(index, requests, planOpts)

    local installed = {} -- node_id -> manifest
    local jobs = tonumber(opts.jobs) or 1

    if jobs <= 1 or #plan.order <= 1 then
        for _, node in ipairs(plan.order) do
            if gcpkg.sys.interrupted() then
                error("installation interrupted by signal")
            end
            installed[node.node_id] = install_single_node(st, node, installed, planOpts)
        end
    else
        -- Level-by-level DAG scheduling: worker-safe nodes run in parallel worker VMs,
        -- while nodes using non-`thread_safe` native plugins serialize on the main VM (Boundary #17).
        local pending = {}
        for _, node in ipairs(plan.order) do pending[node.node_id] = node end
        local remaining = #plan.order
        while remaining > 0 do
            if gcpkg.sys.interrupted() then error("installation interrupted by signal") end
            local readyParallel, readyMain = {}, {}
            for _, node in ipairs(plan.order) do
                if pending[node.node_id] then
                    local depsReady = true
                    for _, d in ipairs(util.concat(node.build_deps, node.runtime_deps)) do
                        if not installed[d] then depsReady = false; break end
                    end
                    if depsReady then
                        if requires_main_vm(node, installed) then
                            readyMain[#readyMain + 1] = node
                        else
                            readyParallel[#readyParallel + 1] = node
                        end
                    end
                end
            end
            for _, node in ipairs(readyMain) do
                installed[node.node_id] = install_single_node(st, node, installed, planOpts)
                pending[node.node_id] = nil
                remaining = remaining - 1
            end
            if #readyParallel == 1 then
                local node = readyParallel[1]
                installed[node.node_id] = install_single_node(st, node, installed, planOpts)
                pending[node.node_id] = nil
                remaining = remaining - 1
            elseif #readyParallel > 1 then
                local items = {}
                for _, node in ipairs(readyParallel) do
                    local depSlice = {}
                    for _, d in ipairs(util.concat(node.build_deps, node.runtime_deps)) do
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
                    shared = { store_root = st.root },
                    jobs = jobs,
                })
                for idx, node in ipairs(readyParallel) do
                    local r = results[idx]
                    if not r or not r.ok then
                        error("parallel install failed for " .. node.port_id .. ": " .. tostring(r and r.err or "unknown"))
                    end
                    installed[node.node_id] = r.value
                    pending[node.node_id] = nil
                    remaining = remaining - 1
                end
            end
        end
    end

    local rootManifests = {}
    for _, rid in ipairs(plan.roots) do
        rootManifests[#rootManifests + 1] = installed[rid]
    end
    return rootManifests, plan
end

-- Static check across all ports in `roots` (enforces Red Line 5 & atomic gates).
function M.check(roots, opts)
    opts = opts or {}
    local index = graph.build_index(roots, {
        store = opts.store,
        offline = opts.offline == true,
        allow_insecure_registry = opts.allow_insecure_registry == true,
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
        -- 3. Atomic anti-regression gates (Boundaries #48 & #49)
        if entry.has_build then
            local src = fs.read(util.join(entry.dir, "build.lua")) or ""
            local code = src:gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\r\n]*", "")
            if code:find("post_install", 1, true) and code:find("fs%.rm") then
                errors[#errors + 1] = "E_ATOMIC_PRUNE_FORBIDDEN: port '" .. id
                                      .. "' prunes sibling build artifacts in post_install; use lightweight atomic config instead"
            end
            if entry.rel_id:find("/", 1, true) and (entry.root_name == "ports" or entry.root_name == "sys-ports") then
                local isMonolith = (code:find("configure", 1, true) and code:find("%-%-disable%-all"))
                if not isMonolith and not code:find("targets%s*=") then
                    local sub = code:match('subdir%s*=%s*"([%w_%-]+)"')
                    if sub then
                        for _, mono in ipairs({ "llvm", "clang", "lld", "mlir", "flang", "bolt", "lldb" }) do
                            if sub == mono then isMonolith = true; break end
                        end
                    end
                end
                if isMonolith then
                    errors[#errors + 1] = "E_ATOMIC_MONOLITH_CONFIGURE: atomic subport '" .. id
                                          .. "' invokes upstream monolith root configure/CMake instead of lightweight per-component config"
                end
            end
        end
        -- 4. Verify dependency references exist (skip `@capabilities` which may depend on host/target `when:`)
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
            check_dep_list(entry.doc.runtime_dependencies)
            check_dep_list(entry.doc.dependencies)
            for _, mDef in pairs(entry.doc.modes or {}) do
                check_dep_list(mDef.build_dependencies)
                check_dep_list(mDef.runtime_dependencies)
                check_dep_list(mDef.dependencies)
            end
            for _, fDef in pairs(entry.doc.features or {}) do
                check_dep_list(fDef.build_requires)
                check_dep_list(fDef.runtime_requires)
                check_dep_list(fDef.requires)
            end
        end
    end

    return {
        checked = count,
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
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

    -- Active lease protection (`E_PORT_IN_USE`) unless `--force`.
    local leased = store.active_leased_keys(st)
    if not opts.force then
        local activeConflicts = {}
        for _, k in ipairs(util.keys(removeSet)) do
            if leased[k] then
                local m = all[k]
                activeConflicts[#activeConflicts + 1] = tostring(m and m.name or k) .. " (" .. k .. ")"
            end
        end
        if #activeConflicts > 0 then
            error("E_PORT_IN_USE: refusing to uninstall port(s) held by an active `gcpkg run` lease (stop running services or pass --force):\n  - "
                  .. table.concat(activeConflicts, "\n  - "))
        end
    end

    -- Optional `--autoremove`: iteratively collect orphaned dependencies of removed ports.
    if opts.autoremove then
        local activeSlots = store.read_active_slots(st)
        local storePins = config.read_pins(st)
        local pinnedSet = {}
        for _, pk in pairs(activeSlots) do pinnedSet[pk] = true end
        for _, pk in pairs(storePins) do pinnedSet[pk] = true end

        local changed = true
        while changed do
            changed = false
            local candidates = {}
            for k in pairs(removeSet) do
                local m = all[k]
                if m then
                    for _, dk in ipairs(util.concat(m.runtime_deps or {}, m.build_deps or {})) do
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
                if type(hp) ~= "table" or m.mode == "external" or hp.ownership == "referenced" then
                    local ch = type(hp) == "table" and tostring(hp.channel or m.mode or "external") or tostring(m.mode or "system")
                    local pkgs = (type(hp) == "table" and type(hp.referenced_packages) == "table" and #hp.referenced_packages > 0)
                                 and hp.referenced_packages
                                 or ((type(hp) == "table" and hp.requested_packages) or { m.name or key })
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
            local storeScope = bus.load_installed(st)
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
                for _, item in ipairs(candByChannel[chId]) do
                    pkgNames[#pkgNames + 1] = item.package
                    keyByPkg[item.package] = item.manifest_key
                end
                local res = chApi.uninstall_host_pkgs({
                    store = st,
                    store_root = st.root,
                    home = config.home(),
                    scope = storeScope,
                }, pkgNames, {
                    dry_run = (opts.dry_run == true),
                    strict_purge_host = (opts.strict_purge_host == true),
                    removed_keys = orderedKeys,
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
                store.with_key_lock(st, key, do_purge)
                -- Clean up the now-idle lock file (best-effort; skipped if another process holds it).
                local lp = store.lock_path(st, key)
                if fs.isfile(lp) then
                    local probe = gcpkg.sys.lock_file(lp, true, false)
                    if probe then
                        gcpkg.sys.unlock_file(probe)
                        pcall(fs.rm, lp)
                    end
                end
            end
        end
    end

    if not opts.dry_run then
        local remainingAll = store.all_manifests(st)
        for _, dp in ipairs(config.prune_dangling_pins(st, remainingAll, false)) do
            allUnpinned[#allUnpinned + 1] = "config.pin:" .. dp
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

-- Lease-respecting spotless mark-and-sweep GC across ALL store directories (Boundary #59).
function M.gc(st, opts)
    opts = opts or {}
    local all = store.all_manifests(st)
    local leased = store.active_leased_keys(st)
    local activeSlots = store.read_active_slots(st)
    local storePins = config.read_pins(st)
    local keep = {}

    local function mark(k)
        if keep[k] or not all[k] then return end
        keep[k] = true
        for _, dk in ipairs(all[k].runtime_deps or {}) do mark(dk) end
    end

    for k in pairs(leased) do mark(k) end
    for _, k in pairs(activeSlots) do mark(k) end
    for _, k in pairs(storePins) do mark(k) end
    for _, k in ipairs(opts.keep_keys or {}) do mark(k) end

    local removed = {}
    local prunedManifests = {}

    local function sweep(p)
        if not fs.exists(p) and not fs.is_symlink(p) then return end
        if not opts.dry_run then fs.rm(p) end
        removed[#removed + 1] = p
    end

    -- 0. Prune stale lease files whose owner PID has exited (Boundary #59).
    for _, staleP in ipairs(store.prune_stale_leases(st, opts.dry_run)) do
        removed[#removed + 1] = staleP
    end

    -- 1. Prune unpinned manifests first (if `--prune`), purging ALL their slot artifacts cleanly.
    if opts.prune_unpinned then
        for _, k in ipairs(util.keys(all)) do
            if not keep[k] then
                local m = all[k]
                local cleaned = store.clean_slot_artifacts(st, k, m, opts)
                for _, cp in ipairs(cleaned) do removed[#removed + 1] = cp end
                prunedManifests[#prunedManifests + 1] = k
                all[k] = nil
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

    -- 9. Clean orphaned `.gcpkg/locks/<key>.lock` files not held by any running process.
    if fs.isdir(st.locks) then
        for _, entry in ipairs(fs.listdir(st.locks) or {}) do
            local key = entry:match("^(.+)%.lock$")
            if key and not all[key] then
                local lp = util.join(st.locks, entry)
                if opts.dry_run then
                    removed[#removed + 1] = lp
                else
                    local probe = gcpkg.sys.lock_file(lp, true, false)
                    if probe then
                        gcpkg.sys.unlock_file(probe)
                        sweep(lp)
                    end
                end
            end
        end
    end

    -- 10. Optional `--cache` or `--registry-cache`: clean `<store>/cache/*` or `<store>/cache/registries`.
    if opts.clean_cache and fs.isdir(st.cache) then
        for _, entry in ipairs(fs.listdir(st.cache) or {}) do
            sweep(util.join(st.cache, entry))
        end
    elseif opts.clean_registry_cache then
        local regCache = util.join(st.cache, "registries")
        if fs.isdir(regCache) then
            for _, entry in ipairs(fs.listdir(regCache) or {}) do
                sweep(util.join(regCache, entry))
            end
        end
    end

    -- 11. Prune dangling `store-active.yaml` & `config.pins` & refresh local `installed-plugins.json`.
    local prunedPins = store.prune_dangling_pins(st, all, opts.dry_run)
    for _, dp in ipairs(config.prune_dangling_pins(st, all, opts.dry_run)) do
        prunedPins[#prunedPins + 1] = "config.pin:" .. dp
    end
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
            local portHash = (node.dir and fs.isdir(node.dir)) and hash_port_dir(node.dir, familyDir) or ""
            local buildDepKeys, runtimeDepKeys, allDepManifests = {}, {}, {}
            local anyDepNew = false
            for _, nid in ipairs(node.build_deps or {}) do
                local s = simulated[nid]
                if s and s.manifest then
                    buildDepKeys[#buildDepKeys + 1] = s.manifest.key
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
            local fp, fpShort = compute_fingerprint(node, portHash, allDepManifests)
            local abiShort = "0"
            if st then
                local existingDepKeys = {}
                for _, dk in ipairs(util.uniq(util.concat(buildDepKeys, runtimeDepKeys))) do
                    if allInstalled[dk] then existingDepKeys[#existingDepKeys + 1] = dk end
                end
                local okSc, sc = pcall(bus.create_scope, st, existingDepKeys, {
                    build_dep_keys = buildDepKeys,
                    runtime_dep_keys = runtimeDepKeys,
                    read_roots = node.dir and { node.dir, familyDir } or {},
                    permissions = (node.doc and node.doc.permissions) or {},
                })
                if okSc and sc then
                    local nodeFacts = (node.profile_id == (opts.host_profile_id or "host") and opts.host_facts)
                                      or opts.target_facts or { profile = node.profile_id }
                    local okA, _, aShort = pcall(abi.slot_key_part, sc, nodeFacts)
                    if okA and aShort then abiShort = aShort end
                end
            end
            local variantHash = util.short_hash(
                tostring(node.mode_feature_hash or "") .. "|" .. tostring(node.profile_id or "") .. "|" .. abiShort .. "|" .. fpShort,
                12
            )
            local key = store.key(node.port_id, node.version, variantHash)
            local existing = allInstalled[key]
            local status = "BUILD_NEW"
            local mismatchNotes = {}
            if existing and not opts.force and store.is_fresh(existing, fp) then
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
                    mismatchNotes[#mismatchNotes + 1] = "fingerprint/content_hash changed"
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
                name = node.port_id,
                version = node.version,
                mode = node.mode,
                scope = md.scope or "store",
                cache_impact = (node.doc and node.doc.cache_impact) or "build",
                content_hash = fp,
                fingerprint = fp,
            }
            local keyState = (status == "REUSE") and "EXACT" or (anyDepNew and "PROVISIONAL" or "EXACT")
            if keyState == "PROVISIONAL" then
                mismatchNotes[#mismatchNotes + 1] = "predicted_key is PROVISIONAL until uninstalled dependencies / ABI axes are materialized"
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
                features = node.features,
                override_sig = node.override_sig,
                predicted_key = key,
                key_state = keyState,
                status = status,
                selected_by = node.selected_by or (node.override_sig and node.override_sig ~= "" and "override" or "policy/default"),
                build_deps = node.build_deps,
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

-- Verify store integrity: manifest JSON validity, prefix presence, host_id/liveness for system
-- slots, native plugin SHA-256, runtime closure, and dangling active-slot/config pins.
function M.verify(st)
    local errs = {}
    local warnings = {}
    local all = {}
    local count = 0
    local curHost = store.host_id()

    -- 1. Check raw manifest files so corrupt JSON is NEVER silently skipped!
    if fs.isdir(st.manifest) then
        for _, fname in ipairs(util.sorted_list(fs.listdir(st.manifest) or {})) do
            local key = fname:match("^(.+)%.json$")
            if key then
                local m = store.read_manifest(st, key)
                if not m then
                    errs[#errs + 1] = key .. ": corrupt or unreadable manifest JSON (" .. util.join(st.manifest, fname) .. ")"
                else
                    m.key = m.key or key
                    all[key] = m
                end
            end
        end
    end

    -- 2. Validate every manifest
    for _, k in ipairs(util.keys(all)) do
        count = count + 1
        local m = all[k]
        if not m.prefix or not fs.isdir(m.prefix) then
            errs[#errs + 1] = k .. ": missing installed prefix " .. tostring(m.prefix)
        end
        if m.scope == "system" then
            if m.host_id and m.host_id ~= "" and m.host_id ~= curHost then
                errs[#errs + 1] = k .. ": E_SYSTEM_PACKAGE_DRIFT: foreign host_id '" .. tostring(m.host_id) .. "' (current host: '" .. curHost .. "')"
            end
            for _, lp in ipairs(m.liveness_paths or {}) do
                if not fs.exists(lp) then
                    errs[#errs + 1] = k .. ": E_SYSTEM_PACKAGE_DRIFT: missing host liveness path " .. tostring(lp)
                end
            end
        end
        local okC, cErr = bus.verify_runtime_closure(all, k)
        if not okC then
            errs[#errs + 1] = k .. ": E_BROKEN_PLUGIN_DEPENDENCY: " .. tostring(cErr)
        end
        for _, bk in ipairs(m.build_deps or {}) do
            if not all[bk] then
                warnings[#warnings + 1] = k .. ": build_dep '" .. tostring(bk) .. "' is no longer present in store (runtime unaffected)"
            end
        end
        if type(m.native_plugin) == "table" and m.native_plugin.sha256 then
            local p = plugins.resolve_binary_path(m)
            if not p or not fs.isfile(p) then
                errs[#errs + 1] = k .. ": missing native plugin binary " .. tostring(p)
            elseif fs.sha256_file(p) ~= m.native_plugin.sha256 then
                errs[#errs + 1] = k .. ": native plugin SHA-256 mismatch at " .. tostring(p)
            end
        end
    end

    -- 3. Detect dangling `store-active.yaml` slots & `config.pins`
    for slot, key in pairs(store.read_active_slots(st)) do
        if not all[key] then
            errs[#errs + 1] = "store-active.yaml: slot '" .. tostring(slot) .. "' points to missing artifact '" .. tostring(key) .. "'"
        end
    end
    for portId, key in pairs(config.read_pins(st)) do
        if not all[key] then
            errs[#errs + 1] = "config.yaml pins: port '" .. tostring(portId) .. "' points to missing artifact '" .. tostring(key) .. "'"
        end
    end

    return { verified = count, ok = (#errs == 0), errors = errs, warnings = warnings }
end

return M
