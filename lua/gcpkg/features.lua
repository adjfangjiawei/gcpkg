-- gcpkg.features -- Pure structural port metadata, trait-predicate evaluator,
-- parameterized `@capability{traits}` parser, first-class `modes:` resolver,
-- and deterministic feature constraint solver (`groups`, `implies`, `conflicts`, `when`).
--
-- Microkernel purity invariant (Red Line 1 & Boundary #71/#75/#76):
--   ZERO business domain keys (no `system_libs`, `abi_surface`, `compat_ring`,
--   `build_system`, `toolchain_driver`, `channels`, `extract_paths`, `source`).
--   All opaque port-specific fields pass through untouched in `doc.raw` for the
--   port's own `build.lua`/`use.lua`/`plugin.lua`/`run.lua` to interpret.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")
local M = {}

-- Pure graph/constraint structural keys recognized by the microkernel.
local STRUCTURAL_KEYS = {
    schema = true,
    port = true,
    version = true,
    versions = true,
    version_range = true,
    description = true,
    homepage = true,
    license = true,
    provides = true,
    when = true,
    host_when = true,
    permissions = true,
    plugin = true,
    executable = true,
    run_mode = true,
    stdin_mode = true,
    exports_link_artifacts = true,
    cache_impact = true,
    default_mode = true,
    modes = true,
    features = true,
    groups = true,
    options = true,
    build_dependencies = true,
    runtime_dependencies = true,
    dependencies = true,
    provider_overrides = true,
    stage0_fallback = true,
    stage0_dep_overrides = true,
}

-------------------------------------------------------------------------------
-- 1. Pure data trait predicate evaluator (`when:` / `host_when:`, Boundary #67)
-------------------------------------------------------------------------------
-- Evaluates arbitrary nested predicates against a fact map `facts` with ZERO
-- hardcoded field names:
--   { posix = true, kernel = "linux", libc = { not = "bionic" },
--     api_level = { gte = 24 }, arch = { ["in"] = { "x86_64", "aarch64" } },
--     all = { ... }, any = { ... } }
function M.eval_when(pred, facts)
    if pred == nil then return true end
    if type(pred) == "boolean" then return pred end
    if type(pred) ~= "table" then return true end
    facts = type(facts) == "table" and facts or {}

    -- Empty table matches everything.
    if next(pred) == nil then return true end

    for k, cond in pairs(pred) do
        if k == "all" then
            if type(cond) == "table" then
                for _, sub in ipairs(cond) do
                    if not M.eval_when(sub, facts) then return false end
                end
            end
        elseif k == "any" then
            if type(cond) == "table" and #cond > 0 then
                local matched = false
                for _, sub in ipairs(cond) do
                    if M.eval_when(sub, facts) then matched = true; break end
                end
                if not matched then return false end
            end
        elseif k == "not" then
            if M.eval_when(cond, facts) then return false end
        else
            local actual = facts[k]
            if type(cond) == "table" then
                -- Operator object or plain array (array = shorthand `in`)
                if #cond > 0 and cond["in"] == nil and cond["not"] == nil
                   and cond.gte == nil and cond.lte == nil and cond.gt == nil and cond.lt == nil
                   and cond.eq == nil and cond.neq == nil then
                    if not util.contains(cond, actual) then return false end
                else
                    if cond.eq ~= nil and actual ~= cond.eq then return false end
                    if cond.neq ~= nil and actual == cond.neq then return false end
                    if cond["not"] ~= nil then
                        if type(cond["not"]) == "table" then
                            if util.contains(cond["not"], actual) then return false end
                        elseif actual == cond["not"] then
                            return false
                        end
                    end
                    if cond["in"] ~= nil then
                        if not util.contains(cond["in"], actual) then return false end
                    end
                    if cond.exists ~= nil then
                        local has = (actual ~= nil and actual ~= "")
                        if has ~= (cond.exists == true) then return false end
                    end
                    if cond.gte ~= nil then
                        if actual == nil or version.compare(actual, cond.gte) < 0 then return false end
                    end
                    if cond.lte ~= nil then
                        if actual == nil or version.compare(actual, cond.lte) > 0 then return false end
                    end
                    if cond.gt ~= nil then
                        if actual == nil or version.compare(actual, cond.gt) <= 0 then return false end
                    end
                    if cond.lt ~= nil then
                        if actual == nil or version.compare(actual, cond.lt) >= 0 then return false end
                    end
                end
            else
                if actual ~= cond then return false end
            end
        end
    end
    return true
end

-------------------------------------------------------------------------------
-- 2. Parameterized `@capability{trait1,trait2}` parser & matcher (Boundary #71)
-------------------------------------------------------------------------------
-- Parses `"@pdf{render_png, text_bbox}"` -> `{ cap = "@pdf", traits = { "render_png", "text_bbox" } }`.
function M.parse_capability(spec)
    if type(spec) == "table" then
        return {
            cap = tostring(spec.cap or spec[1] or ""),
            traits = util.uniq(spec.traits or {}),
            meta = spec,
        }
    end
    local s = util.trim(tostring(spec or ""))
    local base, inner = s:match("^(@[^%{%s]+)%s*%{(.*)%}$")
    if base then
        local traits = {}
        for item in inner:gmatch("[^,]+") do
            local t = util.trim(item)
            if t ~= "" then traits[#traits + 1] = t end
        end
        table.sort(traits)
        return { cap = base, traits = util.uniq(traits) }
    end
    return { cap = s, traits = {} }
end

function M.is_capability(id)
    return type(id) == "string" and id:sub(1, 1) == "@"
end

-- Normalize a port's `provides:` list into canonical entries `{ cap, traits, meta }`.
function M.normalize_provides(rawList)
    local out = {}
    if type(rawList) ~= "table" then return out end
    for _, item in ipairs(rawList) do
        local p = M.parse_capability(item)
        if p.cap ~= "" then out[#out + 1] = p end
    end
    return out
end

-- Does provider entry `prov` satisfy requested capability `req`?
function M.capability_satisfies(prov, req)
    if prov.cap ~= req.cap then return false end
    for _, t in ipairs(req.traits or {}) do
        if not util.contains(prov.traits or {}, t) then
            return false
        end
    end
    return true
end

-------------------------------------------------------------------------------
-- 3. Dependency spec parser (mode, version constraint, feature request)
-------------------------------------------------------------------------------
-- Supports:
--   "ports/zlib--madler"
--   "ports/zlib--madler@1.3.1"
--   "ports/zlib--madler@>=1.2.0"
--   "ports/llvm-project[mode=binary]"
--   "ports/curl[mode=source,shared,http2,-static]"
--   "@pdf{render_png,text_bbox}"
--   { port = "...", version = "...", mode = "...", features = {...}, when = {...}, host_when = {...} }
function M.parse_dep_spec(raw)
    if type(raw) == "table" then
        local id = tostring(raw.port or raw.id or raw.cap or raw[1] or "")
        local parsed = M.parse_dep_spec(id)
        if raw.version ~= nil then parsed.version_req = tostring(raw.version) end
        if raw.mode ~= nil then parsed.mode = tostring(raw.mode) end
        if type(raw.features) == "table" then
            for _, f in ipairs(raw.features) do
                parsed.features[#parsed.features + 1] = tostring(f)
            end
        end
        if raw.when ~= nil then parsed.when = raw.when end
        if raw.host_when ~= nil then parsed.host_when = raw.host_when end
        if raw.optional ~= nil then parsed.optional = (raw.optional == true) end
        if raw.profile ~= nil then parsed.profile = tostring(raw.profile) end
        return parsed
    end

    local s = util.trim(tostring(raw or ""))
    local bracket = nil
    local base = s
    -- Extract trailing `[...]` feature/mode bracket (not touching `{...}` traits).
    local pre, br = s:match("^(.-)%[([^%]]+)%]$")
    if pre then
        base = util.trim(pre)
        bracket = br
    end

    -- Extract `@version` ONLY when `base` is NOT a `@capability` itself.
    local id, verReq = base, nil
    if base:sub(1, 1) ~= "@" then
        local p, v = base:match("^([^@]+)@(.+)$")
        if p then
            id = util.trim(p)
            verReq = util.trim(v)
        end
    end

    local mode = nil
    local feats = {}
    if bracket then
        for tok in bracket:gmatch("[^,]+") do
            tok = util.trim(tok)
            if tok ~= "" then
                local m = tok:match("^mode%s*=%s*(.+)$")
                if m then
                    mode = util.trim(m)
                else
                    feats[#feats + 1] = tok
                end
            end
        end
    end

    local capInfo = M.is_capability(id) and M.parse_capability(id) or nil
    return {
        raw = s,
        id = capInfo and capInfo.cap or id,
        is_capability = capInfo ~= nil,
        traits = capInfo and capInfo.traits or {},
        version_req = verReq,
        mode = mode,
        features = feats,
    }
end

-------------------------------------------------------------------------------
-- 4. Load & normalize `features.yaml` (strict `schema: 2`)
-------------------------------------------------------------------------------
local function normalize_feature_def(name, def)
    if type(def) ~= "table" then def = {} end
    return {
        name = name,
        default = def.default == true,
        description = def.description or "",
        conflicts = type(def.conflicts) == "table" and util.deepcopy(def.conflicts) or {},
        implies = type(def.implies) == "table" and util.deepcopy(def.implies) or {},
        when = def.when,
        host_when = def.host_when,
        args = type(def.args) == "table" and util.deepcopy(def.args) or {},
        defines = type(def.defines) == "table" and util.deepcopy(def.defines) or {},
        build_requires = type(def.build_requires) == "table" and util.deepcopy(def.build_requires)
                         or (type(def.build_dependencies) == "table" and util.deepcopy(def.build_dependencies) or {}),
        runtime_requires = type(def.runtime_requires) == "table" and util.deepcopy(def.runtime_requires)
                           or (type(def.runtime_dependencies) == "table" and util.deepcopy(def.runtime_dependencies) or {}),
        requires = type(def.requires) == "table" and util.deepcopy(def.requires) or {},
        provider_overrides = type(def.provider_overrides) == "table" and util.deepcopy(def.provider_overrides) or {},
        raw = def,
    }
end

local function normalize_mode_def(name, def)
    if type(def) ~= "table" then def = {} end
    -- Preserve ALL opaque domain keys (e.g. `source`, `probe`, `channel`, ...) verbatim
    -- without the microkernel ever knowing or hardcoding any business key names (Boundary #75).
    local out = util.deepcopy(def)
    out.name = name
    out.when = def.when
    out.host_when = def.host_when
    out.scope = def.scope or "store"           -- "store" | "system"
    out.portable = (def.portable ~= false)
    out.mutates_host = (def.mutates_host == true)
    out.build_dependencies = type(def.build_dependencies) == "table" and util.deepcopy(def.build_dependencies) or {}
    out.runtime_dependencies = type(def.runtime_dependencies) == "table" and util.deepcopy(def.runtime_dependencies) or {}
    out.dependencies = type(def.dependencies) == "table" and util.deepcopy(def.dependencies) or {}
    out.provider_overrides = type(def.provider_overrides) == "table" and util.deepcopy(def.provider_overrides) or {}
    out.stage0_fallback = def.stage0_fallback
    out.stage0_dep_overrides = type(def.stage0_dep_overrides) == "table" and util.deepcopy(def.stage0_dep_overrides) or nil
    out.supports_features = def.supports_features -- "*" or list of feature names
    out.provides_features = type(def.provides_features) == "table" and util.deepcopy(def.provides_features)
                            or (type(def.channel) == "table" and type(def.channel.provides_features) == "table"
                                and util.deepcopy(def.channel.provides_features) or nil)
    out.raw = def
    return out
end

function M.parse_doc(raw, path)
    if type(raw) ~= "table" then
        error("gcpkg.features: invalid YAML in " .. tostring(path or "<memory>"))
    end
    local doc = {
        path = path,
        schema = tonumber(raw.schema) or 2,
        port = raw.port,
        version = raw.version and tostring(raw.version) or nil,
        versions = type(raw.versions) == "table" and util.deepcopy(raw.versions) or {},
        version_range = raw.version_range and tostring(raw.version_range) or nil,
        description = raw.description or "",
        homepage = raw.homepage or "",
        license = raw.license or "",
        provides = M.normalize_provides(raw.provides),
        when = raw.when,
        host_when = raw.host_when,
        permissions = type(raw.permissions) == "table" and util.deepcopy(raw.permissions) or {},
        plugin = type(raw.plugin) == "table" and util.deepcopy(raw.plugin) or nil,
        executable = (raw.executable == true),
        run_mode = raw.run_mode or "task",
        stdin_mode = raw.stdin_mode and tostring(raw.stdin_mode) or nil,
        exports_link_artifacts = raw.exports_link_artifacts, -- nil = inferred from plugin/executable
        cache_impact = raw.cache_impact or "build",
        default_mode = raw.default_mode,
        modes = {},
        features = {},
        groups = type(raw.groups) == "table" and util.deepcopy(raw.groups) or {},
        options = type(raw.options) == "table" and util.deepcopy(raw.options) or {},
        build_dependencies = type(raw.build_dependencies) == "table" and util.deepcopy(raw.build_dependencies) or {},
        runtime_dependencies = type(raw.runtime_dependencies) == "table" and util.deepcopy(raw.runtime_dependencies) or {},
        dependencies = type(raw.dependencies) == "table" and util.deepcopy(raw.dependencies) or {},
        provider_overrides = type(raw.provider_overrides) == "table" and util.deepcopy(raw.provider_overrides) or {},
        stage0_fallback = raw.stage0_fallback,
        stage0_dep_overrides = type(raw.stage0_dep_overrides) == "table" and util.deepcopy(raw.stage0_dep_overrides) or nil,
        raw = raw,
    }
    if type(raw.modes) == "table" then
        for mName, mDef in pairs(raw.modes) do
            doc.modes[tostring(mName)] = normalize_mode_def(tostring(mName), mDef)
        end
    end
    if type(raw.features) == "table" then
        for fName, fDef in pairs(raw.features) do
            doc.features[tostring(fName)] = normalize_feature_def(tostring(fName), fDef)
        end
    end
    return doc
end

function M.load(portDir)
    local path = util.join(portDir, "features.yaml")
    if not fs.isfile(path) then return nil end
    local raw = yaml.parse_file(path)
    return M.parse_doc(raw, path)
end

function M.exports_link_artifacts(doc)
    if not doc then return true end
    if doc.exports_link_artifacts ~= nil then
        return doc.exports_link_artifacts == true
    end
    -- Plugins and pure executables do not export link artifacts by default.
    if doc.plugin ~= nil or doc.executable == true then
        return false
    end
    return true
end

-------------------------------------------------------------------------------
-- 5. Mode & feature constraint solver (Boundary #41 & #71)
-------------------------------------------------------------------------------
-- Resolve `(mode, activeFeatures, modeDef)` given requested mode, feature tokens
-- (`{ "shared", "-static", "http2" }`), `targetFacts`, and `hostFacts`.
function M.resolve(doc, opts)
    opts = opts or {}
    local targetFacts = opts.target_facts or {}
    local hostFacts = opts.host_facts or {}

    -- Step A: Select installation mode (first-class `modes:`)
    local modeName = opts.mode
    local modeDef = nil
    if doc and next(doc.modes) ~= nil then
        if not modeName or modeName == "" then
            modeName = doc.default_mode
        end
        if not modeName or not doc.modes[modeName] then
            -- Pick first mode whose `when`/`host_when` matches deterministically.
            for _, m in ipairs(util.keys(doc.modes)) do
                local md = doc.modes[m]
                if M.eval_when(md.when, targetFacts) and M.eval_when(md.host_when, hostFacts) then
                    modeName = m
                    break
                end
            end
        end
        modeDef = modeName and doc.modes[modeName] or nil
        if not modeDef then
            error("E_FEATURE_UNSAT: port '" .. tostring(doc.port)
                  .. "' has no mode '" .. tostring(modeName) .. "' compatible with target/host profile")
        end
        if not M.eval_when(modeDef.when, targetFacts) or not M.eval_when(modeDef.host_when, hostFacts) then
            error("E_FEATURE_UNSAT: mode '" .. modeName .. "' of port '" .. tostring(doc.port)
                  .. "' is not available on current target/host profile")
        end
    else
        modeName = modeName or "default"
        modeDef = normalize_mode_def(modeName, {})
    end

    -- Step B: Resolve features (`default`, user +/- toggles, `groups`, `implies`, `conflicts`, `when`)
    local active = {}
    local explicitOn = {}
    local explicitOff = {}

    if doc then
        for fName, fDef in pairs(doc.features) do
            if fDef.default
               and M.eval_when(fDef.when, targetFacts)
               and M.eval_when(fDef.host_when, hostFacts) then
                active[fName] = true
            end
        end
    end

    local requested = opts.features or {}
    for _, tok in ipairs(requested) do
        tok = util.trim(tostring(tok or ""))
        if tok ~= "" then
            if tok:sub(1, 1) == "-" or tok:sub(1, 1) == "!" then
                local name = tok:sub(2)
                active[name] = nil
                explicitOff[name] = true
            else
                local name = tok:sub(1, 1) == "+" and tok:sub(2) or tok
                if doc and not doc.features[name] then
                    error("E_FEATURE_UNSAT: unknown feature '" .. name .. "' on port '" .. tostring(doc.port) .. "'")
                end
                active[name] = true
                explicitOn[name] = true
                -- If this feature belongs to a mutex `groups:` entry or has `conflicts`,
                -- turn off non-explicit defaults that conflict with it.
                if doc and doc.features[name] then
                    for _, c in ipairs(doc.features[name].conflicts or {}) do
                        if active[c] and not explicitOn[c] then
                            active[c] = nil
                        end
                    end
                    for _, gSpec in pairs(doc.groups or {}) do
                        local members = type(gSpec) == "table" and (gSpec.members or gSpec) or {}
                        if type(members) == "table" and util.contains(members, name) then
                            for _, m in ipairs(members) do
                                if m ~= name and active[m] and not explicitOn[m] then
                                    active[m] = nil
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Fixed-point closure of `implies:`.
    if doc then
        local changed = true
        local guard = 0
        while changed and guard < 64 do
            changed = false
            guard = guard + 1
            for fName in pairs(active) do
                local fDef = doc.features[fName]
                if fDef then
                    for _, imp in ipairs(fDef.implies or {}) do
                        if explicitOff[imp] then
                            error("E_FEATURE_UNSAT: feature '" .. fName .. "' implies '" .. imp
                                  .. "' which was explicitly disabled on port '" .. tostring(doc.port) .. "'")
                        end
                        if not active[imp] then
                            if not doc.features[imp] then
                                error("E_FEATURE_UNSAT: feature '" .. fName .. "' implies unknown feature '" .. imp .. "'")
                            end
                            active[imp] = true
                            changed = true
                        end
                    end
                end
            end
        end

        -- Validate `when:` / `host_when:` for every active feature.
        for fName in pairs(active) do
            local fDef = doc.features[fName]
            if fDef then
                if not M.eval_when(fDef.when, targetFacts) or not M.eval_when(fDef.host_when, hostFacts) then
                    error("E_FEATURE_UNSAT: feature '" .. fName .. "' of port '" .. tostring(doc.port)
                          .. "' is disallowed by when/host_when on this profile")
                end
            end
        end

        -- Validate `conflicts:`.
        for fName in pairs(active) do
            local fDef = doc.features[fName]
            if fDef then
                for _, c in ipairs(fDef.conflicts or {}) do
                    if active[c] then
                        error("E_FEATURE_UNSAT: conflicting features '" .. fName .. "' and '" .. c
                              .. "' enabled simultaneously on port '" .. tostring(doc.port) .. "'")
                    end
                end
            end
        end

        -- Validate 1-of-N `groups:` (at most 1 active per group; if group has `required = true`, exactly 1).
        for gName, gSpec in pairs(doc.groups or {}) do
            local members = type(gSpec) == "table" and (gSpec.members or gSpec) or {}
            local required = type(gSpec) == "table" and (gSpec.required == true)
            local chosen = {}
            for _, m in ipairs(members) do
                if active[m] then chosen[#chosen + 1] = m end
            end
            if #chosen > 1 then
                error("E_FEATURE_UNSAT: mutex feature group '" .. tostring(gName) .. "' on port '"
                      .. tostring(doc.port) .. "' has multiple active members: " .. table.concat(chosen, ", "))
            end
            if required and #chosen == 0 then
                error("E_FEATURE_UNSAT: required feature group '" .. tostring(gName) .. "' on port '"
                      .. tostring(doc.port) .. "' has no active member")
            end
        end

        -- Validate non-source mode feature coverage (`E_MODE_MISSING_FEATURE`, Boundary #41).
        if modeDef.supports_features ~= "*" then
            local allowedSet = nil
            if type(modeDef.supports_features) == "table" then
                allowedSet = {}
                for _, f in ipairs(modeDef.supports_features) do allowedSet[f] = true end
            elseif type(modeDef.provides_features) == "table" then
                allowedSet = {}
                for _, f in ipairs(modeDef.provides_features) do allowedSet[f] = true end
            end
            if allowedSet then
                for fName in pairs(explicitOn) do
                    if not allowedSet[fName] then
                        error("E_MODE_MISSING_FEATURE: mode '" .. modeName .. "' of port '"
                              .. tostring(doc.port) .. "' does not provide requested feature '" .. fName .. "'")
                    end
                end
            end
        end
    end

    local activeList = util.keys(active)
    local activeSet = {}
    for _, f in ipairs(activeList) do activeSet[f] = true end

    -- Collect effective build_deps / runtime_deps / provider_overrides / args / defines
    -- for `(modeDef, activeList)`.
    local buildDeps = {}
    local runtimeDeps = {}
    local compatDeps = {}
    local provOverrides = util.deepcopy(doc and doc.provider_overrides or {})
    local args = {}
    local defines = {}

    local function push_deps(dst, list)
        for _, item in ipairs(list or {}) do
            local p = M.parse_dep_spec(item)
            if p.id ~= ""
               and M.eval_when(p.when, targetFacts)
               and M.eval_when(p.host_when, hostFacts) then
                dst[#dst + 1] = p
            end
        end
    end

    if doc then
        push_deps(buildDeps, doc.build_dependencies)
        push_deps(runtimeDeps, doc.runtime_dependencies)
        push_deps(compatDeps, doc.dependencies)
    end
    push_deps(buildDeps, modeDef.build_dependencies)
    push_deps(runtimeDeps, modeDef.runtime_dependencies)
    push_deps(compatDeps, modeDef.dependencies)
    for k, v in pairs(modeDef.provider_overrides or {}) do provOverrides[k] = v end

    -- Feature-level deps/args/defines only apply when mode supports features (`"*"` or in allowed set).
    local applyFeatureDeps = (modeDef.supports_features == "*" or modeDef.supports_features == nil)
                             and (modeDef.scope ~= "system" or modeDef.supports_features == "*")
    if doc and applyFeatureDeps then
        for _, fName in ipairs(activeList) do
            local fDef = doc.features[fName]
            if fDef then
                push_deps(buildDeps, fDef.build_requires)
                push_deps(runtimeDeps, fDef.runtime_requires)
                push_deps(compatDeps, fDef.requires)
                for k, v in pairs(fDef.provider_overrides or {}) do provOverrides[k] = v end
                for _, a in ipairs(fDef.args or {}) do args[#args + 1] = a end
                for _, d in ipairs(fDef.defines or {}) do defines[#defines + 1] = d end
            end
        end
    end

    local modeFeatSig = "mode=" .. modeName .. "|features=" .. table.concat(activeList, ",")
    return {
        mode = modeName,
        mode_def = modeDef,
        active = activeSet,
        active_list = activeList,
        build_deps = buildDeps,
        runtime_deps = runtimeDeps,
        compat_deps = compatDeps,
        provider_overrides = provOverrides,
        args = args,
        defines = defines,
        mode_feature_hash = util.short_hash(modeFeatSig, 8),
        mode_feature_sig = modeFeatSig,
    }
end

-- Check structural validity of a port's `features.yaml` (used by `gcpkg check`).
function M.validate(doc)
    local errs = {}
    if not doc then return { "missing features.yaml" } end
    if doc.schema ~= 2 then
        errs[#errs + 1] = "features.yaml must declare `schema: 2` (got " .. tostring(doc.schema) .. ")"
    end
    if not doc.port or tostring(doc.port) == "" then
        errs[#errs + 1] = "missing required `port:` field"
    end
    if doc.cache_impact ~= "build" and doc.cache_impact ~= "transport" then
        errs[#errs + 1] = "invalid `cache_impact` (expected build|transport): " .. tostring(doc.cache_impact)
    end
    return errs
end

M.STRUCTURAL_KEYS = STRUCTURAL_KEYS

return M
