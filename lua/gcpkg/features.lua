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

M.MICROKERNEL_LUA_API = "1.0"

-- Pure graph/constraint structural keys recognized by the microkernel (schema: 2, §9.1).
-- ZERO business domain keys and ZERO legacy compatibility shorthands (§8.11 Contract 10).
local STRUCTURAL_KEYS = {
    schema = true,
    lua_api = true,
    port = true,
    version = true,
    version_scheme = true,
    versions = true,
    version_range = true,
    description = true,
    homepage = true,
    license = true,
    provides = true,
    install_when = true,
    when = true,
    host_when = true,
    permissions = true,
    plugin = true,
    executable = true,
    run_mode = true,
    stdin_mode = true,
    exports_link_artifacts = true,
    cache_impact = true,
    artifact_profile = true,
    hermetic = true,
    outputs = true,
    required_abi_axes = true,
    default_mode = true,
    modes = true,
    features = true,
    groups = true,
    options = true,
    build_dependencies = true,
    consume_dependencies = true,
    runtime_dependencies = true,
    runtime_contracts = true,
    provider_overrides = true,
    stage0_fallback = true,
    stage0_dep_overrides = true,
}

-------------------------------------------------------------------------------
-- 1. Pure 3-valued trait predicate evaluator (`when:` / `install_when:` / `host_when:`)
--    Returns `"true" | "false" | "unknown"` (supports Phase A 4-state solving, §8.11 #2).
-------------------------------------------------------------------------------
function M.eval_when_3val(pred, facts)
    if pred == nil then return "true" end
    if type(pred) == "boolean" then return pred and "true" or "false" end
    if type(pred) ~= "table" then return "true" end
    facts = type(facts) == "table" and facts or {}

    if next(pred) == nil then return "true" end

    local hasUnknown = false
    for k, cond in pairs(pred) do
        if k == "all" then
            if type(cond) == "table" then
                for _, sub in ipairs(cond) do
                    local r = M.eval_when_3val(sub, facts)
                    if r == "false" then return "false" end
                    if r == "unknown" then hasUnknown = true end
                end
            end
        elseif k == "any" then
            if type(cond) == "table" and #cond > 0 then
                local anyTrue = false
                local anyUnk = false
                for _, sub in ipairs(cond) do
                    local r = M.eval_when_3val(sub, facts)
                    if r == "true" then anyTrue = true; break end
                    if r == "unknown" then anyUnk = true end
                end
                if not anyTrue then
                    if anyUnk then hasUnknown = true else return "false" end
                end
            end
        elseif k == "not" then
            local r = M.eval_when_3val(cond, facts)
            if r == "true" then return "false"
            elseif r == "unknown" then hasUnknown = true end
        else
            local actual = facts[k]
            if type(cond) == "table" then
                if cond.exists ~= nil then
                    local has = (actual ~= nil and actual ~= "")
                    if has ~= (cond.exists == true) then return "false" end
                elseif actual == nil then
                    hasUnknown = true
                elseif #cond > 0 and cond["in"] == nil and cond["not"] == nil
                   and cond.gte == nil and cond.lte == nil and cond.gt == nil and cond.lt == nil
                   and cond.eq == nil and cond.neq == nil then
                    if not util.contains(cond, actual) then return "false" end
                else
                    if cond.eq ~= nil and actual ~= cond.eq then return "false" end
                    if cond.neq ~= nil and actual == cond.neq then return "false" end
                    if cond["not"] ~= nil then
                        if type(cond["not"]) == "table" then
                            if util.contains(cond["not"], actual) then return "false" end
                        elseif actual == cond["not"] then
                            return "false"
                        end
                    end
                    if cond["in"] ~= nil then
                        if not util.contains(cond["in"], actual) then return "false" end
                    end
                    local function cmp_ord(a, b)
                        if type(a) == "number" and type(b) == "number" then
                            if a == b then return 0 end
                            return a < b and -1 or 1
                        end
                        return version.compare(a, b)
                    end
                    if cond.gte ~= nil and cmp_ord(actual, cond.gte) < 0 then return "false" end
                    if cond.lte ~= nil and cmp_ord(actual, cond.lte) > 0 then return "false" end
                    if cond.gt ~= nil and cmp_ord(actual, cond.gt) <= 0 then return "false" end
                    if cond.lt ~= nil and cmp_ord(actual, cond.lt) >= 0 then return "false" end
                end
            else
                if actual == nil then
                    hasUnknown = true
                elseif actual ~= cond then
                    return "false"
                end
            end
        end
    end
    return hasUnknown and "unknown" or "true"
end

function M.eval_when(pred, facts)
    return M.eval_when_3val(pred, facts) == "true"
end

-- Phase A feasibility helper: returns true when predicate is `"true"` OR `"unknown"` (not proven false).
function M.eval_when_feasible(pred, facts)
    return M.eval_when_3val(pred, facts) ~= "false"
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
        if raw.output ~= nil then parsed.output = tostring(raw.output) end
        if raw.visibility ~= nil then parsed.visibility = tostring(raw.visibility) end
        if raw.as ~= nil then parsed.alias = tostring(raw.as) end
        if raw.pin ~= nil then parsed.pin = tostring(raw.pin) end
        if type(raw.usage) == "table" then
            parsed.usage = {}
            for _, u in ipairs(raw.usage) do parsed.usage[#parsed.usage + 1] = tostring(u) end
        end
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
    -- Extract trailing `[...]` feature/mode/output bracket (not touching `{...}` traits).
    local pre, br = s:match("^(.-)%[([^%]]+)%]$")
    if pre then
        base = util.trim(pre)
        bracket = br
    end

    -- Extract `:output` ONLY when `base` is NOT a `@capability` (e.g. `@store:ssh`)
    -- and NOT a Windows drive path (`C:\...`).
    local id, verReq, outName = base, nil, nil
    if base:sub(1, 1) ~= "@" then
        local p, v = base:match("^([^@]+)@(.+)$")
        if p then
            id = util.trim(p)
            verReq = util.trim(v)
        end
        if not id:match("^[A-Za-z]:") then
            local baseNoOut, outTok = id:match("^(.+):([%w_%-]+)$")
            if baseNoOut and outTok then
                id = util.trim(baseNoOut)
                outName = util.trim(outTok)
            end
        end
    end

    local mode = nil
    local feats = {}
    if bracket then
        for tok in bracket:gmatch("[^,]+") do
            tok = util.trim(tok)
            if tok ~= "" then
                local m = tok:match("^mode%s*=%s*(.+)$")
                local o = tok:match("^output%s*=%s*(.+)$")
                if m then
                    mode = util.trim(m)
                elseif o then
                    outName = util.trim(o)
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
        output = outName,
        visibility = nil,
        alias = nil,
        features = feats,
    }
end

-------------------------------------------------------------------------------
-- 4. Load & normalize `features.yaml` (strict `schema: 2`, §9.1)
-------------------------------------------------------------------------------
local function normalize_provider_overrides(rawOv)
    local out = {}
    if type(rawOv) ~= "table" then return out end
    for cap, spec in pairs(rawOv) do
        local c = tostring(cap)
        if type(spec) == "table" then
            out[c] = {
                provider = tostring(spec.provider or spec.port or spec[1] or ""),
                scope = tostring(spec.scope or "self"), -- "self" | "build_context" | "bootstrap_subtree"
            }
        elseif spec ~= nil then
            out[c] = {
                provider = tostring(spec),
                scope = "self",
            }
        end
    end
    return out
end

local function normalize_outputs(rawOutputs)
    local names = {}
    local defs = {}
    if type(rawOutputs) ~= "table" or next(rawOutputs) == nil then
        names = { "default" }
        defs["default"] = { name = "default", consume_outputs = {} }
        return names, defs
    end
    if #rawOutputs > 0 then
        for _, item in ipairs(rawOutputs) do
            local n = type(item) == "table" and tostring(item.name or item[1] or "") or tostring(item)
            if n ~= "" and not defs[n] then
                names[#names + 1] = n
                defs[n] = {
                    name = n,
                    consume_outputs = (type(item) == "table" and type(item.consume_outputs) == "table")
                                      and util.deepcopy(item.consume_outputs) or {},
                }
            end
        end
    else
        for _, k in ipairs(util.keys(rawOutputs)) do
            local v = rawOutputs[k]
            local n = tostring(k)
            names[#names + 1] = n
            defs[n] = {
                name = n,
                consume_outputs = (type(v) == "table" and type(v.consume_outputs) == "table")
                                  and util.deepcopy(v.consume_outputs) or {},
            }
        end
    end
    if #names == 0 then
        names = { "default" }
        defs["default"] = { name = "default", consume_outputs = {} }
    end
    return names, defs
end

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
        consume_requires = type(def.consume_requires) == "table" and util.deepcopy(def.consume_requires)
                           or (type(def.consume_dependencies) == "table" and util.deepcopy(def.consume_dependencies) or {}),
        runtime_requires = type(def.runtime_requires) == "table" and util.deepcopy(def.runtime_requires)
                           or (type(def.runtime_dependencies) == "table" and util.deepcopy(def.runtime_dependencies) or {}),
        runtime_contracts = type(def.runtime_contracts) == "table" and util.deepcopy(def.runtime_contracts) or {},
        provider_overrides = normalize_provider_overrides(def.provider_overrides),
        raw = def,
    }
end

local function normalize_mode_def(name, def)
    if type(def) ~= "table" then def = {} end
    -- Preserve ALL opaque domain keys verbatim without peeking into any business key names (Red Line 1 / #75).
    local out = util.deepcopy(def)
    out.name = name
    out.when = def.when
    out.host_when = def.host_when
    out.scope = def.scope or "store"           -- "store" | "system"
    out.artifact_profile = def.artifact_profile -- nil => inherit port-level `artifact_profile`
    out.portable = (def.portable ~= false)
    out.mutates_host = (def.mutates_host == true)
    out.build_dependencies = type(def.build_dependencies) == "table" and util.deepcopy(def.build_dependencies) or {}
    out.consume_dependencies = type(def.consume_dependencies) == "table" and util.deepcopy(def.consume_dependencies) or {}
    out.runtime_dependencies = type(def.runtime_dependencies) == "table" and util.deepcopy(def.runtime_dependencies) or {}
    out.runtime_contracts = type(def.runtime_contracts) == "table" and util.deepcopy(def.runtime_contracts) or {}
    out.provider_overrides = normalize_provider_overrides(def.provider_overrides)
    out.stage0_fallback = def.stage0_fallback
    out.stage0_dep_overrides = type(def.stage0_dep_overrides) == "table" and util.deepcopy(def.stage0_dep_overrides) or nil
    out.supports_features = def.supports_features -- "*" or list of feature names
    local pf = type(def.provides_features) == "table" and def.provides_features
        or (type(def.channel) == "table" and type(def.channel.provides_features) == "table" and def.channel.provides_features)
        or nil
    out.provides_features = pf and util.deepcopy(pf) or nil
    out.raw = def
    return out
end

local function normalize_examples(rawExamples)
    local out = {}
    if type(rawExamples) ~= "table" then return out end
    for _, item in ipairs(rawExamples) do
        if type(item) == "table" then
            local tags = {}
            if type(item.tags) == "table" then
                for _, t in ipairs(item.tags) do
                    local s = util.trim(tostring(t or ""))
                    if s ~= "" then tags[#tags + 1] = s end
                end
            end
            local uses = {}
            if type(item.uses) == "table" then
                for _, u in ipairs(item.uses) do
                    local s = util.trim(tostring(u or ""))
                    if s ~= "" then uses[#uses + 1] = s end
                end
            end
            local useCases = {}
            if type(item.use_cases) == "table" then
                for _, uc in ipairs(item.use_cases) do
                    local s = util.trim(tostring(uc or ""))
                    if s ~= "" then useCases[#useCases + 1] = s end
                end
            elseif type(item.use_cases) == "string" then
                local s = util.trim(item.use_cases)
                if s ~= "" then useCases[#useCases + 1] = s end
            end
            out[#out + 1] = {
                id = util.trim(tostring(item.id or "")),
                path = util.trim(tostring(item.path or "")),
                title = util.trim(tostring(item.title or "")),
                description = util.trim(tostring(item.description or "")),
                use_cases = useCases,
                implementation = util.trim(tostring(item.implementation or "")),
                tags = tags,
                uses = uses,
                min_loc = tonumber(item.min_loc),
            }
        end
    end
    return out
end

function M.parse_doc(raw, path)
    if type(raw) ~= "table" then
        error("gcpkg.features: invalid YAML in " .. tostring(path or "<memory>"))
    end
    local outNames, outDefs = normalize_outputs(raw.outputs)
    local artifactProfile = raw.artifact_profile
    if not artifactProfile and type(raw.artifact) == "table" and raw.artifact.profile_dependence then
        artifactProfile = tostring(raw.artifact.profile_dependence)
    end
    local doc = {
        path = path,
        _raw_schema = raw.schema,
        schema = tonumber(raw.schema) or 2,
        lua_api = raw.lua_api and tostring(raw.lua_api) or "1.0",
        port = raw.port,
        version = raw.version and tostring(raw.version) or nil,
        version_scheme = raw.version_scheme and tostring(raw.version_scheme) or "natural",
        versions = type(raw.versions) == "table" and util.deepcopy(raw.versions) or {},
        version_range = raw.version_range and tostring(raw.version_range) or nil,
        description = raw.description or "",
        homepage = raw.homepage or "",
        license = raw.license or "",
        examples = normalize_examples(raw.examples),
        no_example_reason = (type(raw.no_example_reason) == "string" and util.trim(raw.no_example_reason) ~= "")
                            and util.trim(raw.no_example_reason) or nil,
        provides = M.normalize_provides(raw.provides),
        install_when = raw.install_when,
        when = raw.when,
        host_when = raw.host_when,
        permissions = type(raw.permissions) == "table" and util.deepcopy(raw.permissions) or {},
        plugin = type(raw.plugin) == "table" and util.deepcopy(raw.plugin) or nil,
        executable = (raw.executable == true),
        run_mode = raw.run_mode or "task",
        stdin_mode = raw.stdin_mode and tostring(raw.stdin_mode) or nil,
        exports_link_artifacts = raw.exports_link_artifacts, -- nil = inferred from plugin/executable
        cache_impact = raw.cache_impact or "build",
        artifact_profile = artifactProfile or "target",
        hermetic = (raw.hermetic ~= false),
        outputs = outNames,
        output_defs = outDefs,
        required_abi_axes = type(raw.required_abi_axes) == "table" and util.deepcopy(raw.required_abi_axes) or {},
        default_mode = raw.default_mode,
        modes = {},
        features = {},
        groups = type(raw.groups) == "table" and util.deepcopy(raw.groups) or {},
        options = type(raw.options) == "table" and util.deepcopy(raw.options) or {},
        build_dependencies = type(raw.build_dependencies) == "table" and util.deepcopy(raw.build_dependencies) or {},
        consume_dependencies = type(raw.consume_dependencies) == "table" and util.deepcopy(raw.consume_dependencies) or {},
        runtime_dependencies = type(raw.runtime_dependencies) == "table" and util.deepcopy(raw.runtime_dependencies) or {},
        runtime_contracts = type(raw.runtime_contracts) == "table" and util.deepcopy(raw.runtime_contracts) or {},
        provider_overrides = normalize_provider_overrides(raw.provider_overrides),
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
-- Supports 3-valued conditional evaluation (Phase A `feasible` vs strict) and distinguishes
-- `RequestedFeatures` / `ModeDefaults` / `ResolvedFeatures` (§8.12 Model 3).
function M.resolve(doc, opts)
    opts = opts or {}
    local targetFacts = opts.target_facts or {}
    local hostFacts = opts.host_facts or {}
    local evalPred = opts.allow_unknown and M.eval_when_feasible or M.eval_when

    -- Step A: Select installation mode (first-class `modes:`)
    local explicitMode = (type(opts.mode) == "string" and opts.mode ~= "") and opts.mode or nil
    local modeName = explicitMode
    local modeDef = nil
    if doc and next(doc.modes) ~= nil then
        if not modeName then
            modeName = doc.default_mode
            if not modeName or not doc.modes[modeName] then
                for _, m in ipairs(util.keys(doc.modes)) do
                    local md = doc.modes[m]
                    if evalPred(md.when, targetFacts) and evalPred(md.host_when, hostFacts) then
                        modeName = m
                        break
                    end
                end
            end
        end
        modeDef = modeName and doc.modes[modeName] or nil
        if not modeDef then
            error("E_FEATURE_UNSAT: port '" .. tostring(doc.port)
                  .. "' has no mode '" .. tostring(modeName) .. "' compatible with target/host profile")
        end
        if not evalPred(modeDef.when, targetFacts) or not evalPred(modeDef.host_when, hostFacts) then
            error("E_FEATURE_UNSAT: mode '" .. modeName .. "' of port '" .. tostring(doc.port)
                  .. "' is not available on current target/host profile")
        end
    else
        modeName = modeName or "default"
        modeDef = normalize_mode_def(modeName, {})
    end

    -- Step B: Resolve features (`default`, user +/- toggles, `groups`, `implies`, `conflicts`, `when`)
    local active = {}
    local modeDefaults = {}
    local explicitOn = {}
    local explicitOff = {}

    local function clear_non_explicit_mutex(name)
        if not doc or not doc.features[name] then return end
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

    if doc then
        for fName, fDef in pairs(doc.features) do
            if fDef.default
               and evalPred(fDef.when, targetFacts)
               and evalPred(fDef.host_when, hostFacts) then
                active[fName] = true
                modeDefaults[#modeDefaults + 1] = fName
            end
        end
        table.sort(modeDefaults)
    end

    local requested = opts.features or {}
    local requestedClean = {}
    for _, tok in ipairs(requested) do
        tok = util.trim(tostring(tok or ""))
        if tok ~= "" then
            requestedClean[#requestedClean + 1] = tok
            if tok:sub(1, 1) == "-" or tok:sub(1, 1) == "!" then
                local name = tok:sub(2)
                if doc and next(doc.features) ~= nil and not doc.features[name] then
                    error("E_FEATURE_UNSAT: unknown feature '" .. name .. "' on port '" .. tostring(doc.port) .. "'")
                end
                active[name] = nil
                explicitOff[name] = true
            else
                local name = tok:sub(1, 1) == "+" and tok:sub(2) or tok
                if doc and not doc.features[name] then
                    error("E_FEATURE_UNSAT: unknown feature '" .. name .. "' on port '" .. tostring(doc.port) .. "'")
                end
                active[name] = true
                explicitOn[name] = true
                clear_non_explicit_mutex(name)
            end
        end
    end

    -- Fixed-point closure of `implies:` (also clears non-explicit mutex defaults!).
    if doc then
        local changed = true
        local guard = 0
        while changed and guard < 64 do
            changed = false
            guard = guard + 1
            for _, fName in ipairs(util.keys(active)) do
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
                            clear_non_explicit_mutex(imp)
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
                if not evalPred(fDef.when, targetFacts) or not evalPred(fDef.host_when, hostFacts) then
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

        -- Validate 1-of-N `groups:`.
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

    -- Collect effective build_deps / consume_deps / runtime_deps / runtime_contracts / provider_overrides / args / defines
    local buildDeps = {}
    local consumeDeps = {}
    local runtimeDeps = {}
    local runtimeContracts = util.deepcopy(doc and doc.runtime_contracts or {})
    local provOverrides = util.deepcopy(doc and doc.provider_overrides or {})
    local args = {}
    local defines = {}
    local pendingConditional = {} -- edges whose `when`/`host_when` evaluated to `"unknown"`

    local function push_deps(dst, list, kind)
        for _, item in ipairs(list or {}) do
            local p = M.parse_dep_spec(item)
            if p.id ~= "" then
                local wT = M.eval_when_3val(p.when, targetFacts)
                local wH = M.eval_when_3val(p.host_when, hostFacts)
                if wT == "true" and wH == "true" then
                    dst[#dst + 1] = p
                elseif wT ~= "false" and wH ~= "false" and opts.allow_unknown then
                    p._cond_state = "pending_facts"
                    pendingConditional[#pendingConditional + 1] = { kind = kind, spec = p }
                    dst[#dst + 1] = p
                end
            end
        end
    end

    if doc then
        push_deps(buildDeps, doc.build_dependencies, "build")
        push_deps(consumeDeps, doc.consume_dependencies, "consume")
        push_deps(runtimeDeps, doc.runtime_dependencies, "runtime")
    end
    push_deps(buildDeps, modeDef.build_dependencies, "build")
    push_deps(consumeDeps, modeDef.consume_dependencies, "consume")
    push_deps(runtimeDeps, modeDef.runtime_dependencies, "runtime")
    for _, rc in ipairs(modeDef.runtime_contracts or {}) do
        runtimeContracts[#runtimeContracts + 1] = util.deepcopy(rc)
    end
    for k, v in pairs(modeDef.provider_overrides or {}) do provOverrides[k] = util.deepcopy(v) end

    -- Feature-level deps/args/defines apply for every active feature supported by this mode
    -- (fixes bug where list-form `supports_features: [...]` silently dropped feature deps!).
    local featAllowedSet = nil
    if type(modeDef.supports_features) == "table" then
        featAllowedSet = {}
        for _, f in ipairs(modeDef.supports_features) do featAllowedSet[f] = true end
    end
    local applyAllFeatures = (modeDef.supports_features == "*" or (modeDef.supports_features == nil and modeDef.scope ~= "system"))
    if doc and (applyAllFeatures or featAllowedSet ~= nil) then
        for _, fName in ipairs(activeList) do
            if applyAllFeatures or (featAllowedSet and featAllowedSet[fName]) then
                local fDef = doc.features[fName]
                if fDef then
                    push_deps(buildDeps, fDef.build_requires, "build")
                    push_deps(consumeDeps, fDef.consume_requires, "consume")
                    push_deps(runtimeDeps, fDef.runtime_requires, "runtime")
                    for _, rc in ipairs(fDef.runtime_contracts or {}) do
                        runtimeContracts[#runtimeContracts + 1] = util.deepcopy(rc)
                    end
                    for k, v in pairs(fDef.provider_overrides or {}) do provOverrides[k] = util.deepcopy(v) end
                    for _, a in ipairs(fDef.args or {}) do args[#args + 1] = a end
                    for _, d in ipairs(fDef.defines or {}) do defines[#defines + 1] = d end
                end
            end
        end
    end

    local modeFeatSig = "mode=" .. modeName .. "|features=" .. table.concat(activeList, ",")
    local mfDigest = util.canonical_hash("gcpkg.mode_features.v1", {
        mode = modeName,
        features = util.as_array(activeList),
    })
    return {
        mode = modeName,
        mode_def = modeDef,
        active = activeSet,
        active_list = activeList,
        requested_features = requestedClean,
        mode_defaults = modeDefaults,
        resolved_features = activeList,
        build_deps = buildDeps,
        consume_deps = consumeDeps,
        runtime_deps = runtimeDeps,
        runtime_contracts = runtimeContracts,
        pending_conditional = pendingConditional,
        provider_overrides = provOverrides,
        args = args,
        defines = defines,
        mode_feature_hash = mfDigest:sub(1, 16),
        mode_feature_sig = modeFeatSig,
    }
end

-- Check structural validity of a port's `features.yaml` (pure microkernel schema gate).
function M.validate(doc)
    local errs = {}
    if not doc then return { "missing features.yaml" } end
    if doc._raw_schema == nil or tonumber(doc._raw_schema) ~= 2 then
        errs[#errs + 1] = "features.yaml must declare `schema: 2` (got " .. tostring(doc._raw_schema) .. ")"
    end
    if doc.lua_api ~= nil and tostring(doc.lua_api) ~= "" then
        local maj, min = tostring(doc.lua_api):match("^(%d+)%.(%d+)$")
        local nMaj, nMin = tonumber(maj), tonumber(min)
        if not nMaj or not nMin or nMaj ~= 1 or nMin > 0 then
            errs[#errs + 1] = "E_LUA_API_INCOMPATIBLE: port declares lua_api='" .. tostring(doc.lua_api)
                              .. "', microkernel supports '" .. M.MICROKERNEL_LUA_API .. "'"
        end
    end
    if not doc.port or tostring(doc.port) == "" then
        errs[#errs + 1] = "missing required `port:` field"
    end
    if doc.cache_impact ~= "build" and doc.cache_impact ~= "transport" then
        errs[#errs + 1] = "invalid `cache_impact` (expected build|transport): " .. tostring(doc.cache_impact)
    end
    if doc.artifact_profile ~= "target" and doc.artifact_profile ~= "host" and doc.artifact_profile ~= "none" then
        errs[#errs + 1] = "invalid `artifact_profile` (expected target|host|none): " .. tostring(doc.artifact_profile)
    end
    if doc.version_scheme ~= "natural" and doc.version_scheme ~= "semver" then
        errs[#errs + 1] = "invalid `version_scheme` (expected natural|semver): " .. tostring(doc.version_scheme)
    end
    if doc.run_mode ~= "task" and doc.run_mode ~= "service" then
        errs[#errs + 1] = "invalid `run_mode` (expected task|service): " .. tostring(doc.run_mode)
    end
    if doc.stdin_mode ~= nil and doc.stdin_mode ~= "none" and doc.stdin_mode ~= "line"
       and doc.stdin_mode ~= "interactive" and doc.stdin_mode ~= "pty" then
        errs[#errs + 1] = "invalid `stdin_mode` (expected none|line|interactive|pty): " .. tostring(doc.stdin_mode)
    end
    if type(doc.permissions) == "table" and doc.permissions.isolation ~= nil then
        local iso = tostring(doc.permissions.isolation)
        if iso ~= "in_process" and iso ~= "subprocess" and iso ~= "sandboxed" and iso ~= "sandboxed_strict" then
            errs[#errs + 1] = "invalid `permissions.isolation` (expected in_process|subprocess|sandboxed|sandboxed_strict): " .. iso
        end
    end
    for cap, ov in pairs(doc.provider_overrides or {}) do
        if ov.scope ~= "self" and ov.scope ~= "build_context" and ov.scope ~= "bootstrap_subtree" then
            errs[#errs + 1] = "provider_overrides['" .. cap .. "'] invalid scope '" .. tostring(ov.scope) .. "'"
        end
    end
    -- §8.11 Contract 10: reject legacy shorthand `dependencies:` / `requires:`
    if type(doc.raw) == "table" and (doc.raw.dependencies ~= nil or doc.raw.requires ~= nil) then
        errs[#errs + 1] = "legacy `dependencies:`/`requires:` shorthand is forbidden in schema 2 (use explicit build_dependencies / consume_dependencies / runtime_dependencies)"
    end
    for mName, mDef in pairs(doc.modes or {}) do
        if mDef.scope ~= "store" and mDef.scope ~= "system" then
            errs[#errs + 1] = "mode '" .. mName .. "' has invalid scope (expected store|system): " .. tostring(mDef.scope)
        end
        if type(mDef.raw) == "table" and (mDef.raw.dependencies ~= nil or mDef.raw.requires ~= nil) then
            errs[#errs + 1] = "mode '" .. mName .. "' uses forbidden legacy `dependencies:`/`requires:` shorthand"
        end
        for cap, ov in pairs(mDef.provider_overrides or {}) do
            if ov.scope ~= "self" and ov.scope ~= "build_context" and ov.scope ~= "bootstrap_subtree" then
                errs[#errs + 1] = "mode '" .. mName .. "' provider_overrides['" .. cap .. "'] invalid scope '" .. tostring(ov.scope) .. "'"
            end
        end
    end
    for fName, fDef in pairs(doc.features or {}) do
        if type(fDef.raw) == "table" and (fDef.raw.requires ~= nil or fDef.raw.dependencies ~= nil) then
            errs[#errs + 1] = "feature '" .. fName .. "' uses forbidden legacy `requires:`/`dependencies:` shorthand (use build_requires/consume_requires/runtime_requires)"
        end
        for cap, ov in pairs(fDef.provider_overrides or {}) do
            if ov.scope ~= "self" and ov.scope ~= "build_context" and ov.scope ~= "bootstrap_subtree" then
                errs[#errs + 1] = "feature '" .. fName .. "' provider_overrides['" .. cap .. "'] invalid scope '" .. tostring(ov.scope) .. "'"
            end
        end
    end
    -- Validate sibling output references in `outputs:` are acyclic and reference declared outputs.
    local outNames = util.keys(doc.output_defs or {})
    for _, oName in ipairs(outNames) do
        local oDef = doc.output_defs[oName]
        for _, sib in ipairs(oDef.consume_outputs or {}) do
            if not doc.output_defs[sib] then
                errs[#errs + 1] = "output '" .. oName .. "' references unknown sibling output '" .. tostring(sib) .. "'"
            elseif sib == oName then
                errs[#errs + 1] = "output '" .. oName .. "' cannot reference itself in consume_outputs"
            end
        end
    end
    -- Full 3-color DFS cycle detection across multi-node sibling `consume_outputs` chains (e.g. a -> b -> a).
    local color = {} -- 1 = visiting, 2 = done
    local stack = {}
    local function dfs_out(u)
        color[u] = 1
        stack[#stack + 1] = u
        local oDef = doc.output_defs and doc.output_defs[u]
        for _, v in ipairs((oDef and oDef.consume_outputs) or {}) do
            if doc.output_defs[v] and v ~= u then
                if color[v] == 1 then
                    local cyc = {}
                    local started = false
                    for _, s in ipairs(stack) do
                        if s == v then started = true end
                        if started then cyc[#cyc + 1] = s end
                    end
                    cyc[#cyc + 1] = v
                    errs[#errs + 1] = "E_DEPENDENCY_CYCLE: cyclic sibling consume_outputs: " .. table.concat(cyc, " -> ")
                elseif not color[v] then
                    dfs_out(v)
                end
            end
        end
        stack[#stack] = nil
        color[u] = 2
    end
    for _, oName in ipairs(outNames) do
        if not color[oName] then dfs_out(oName) end
    end
    -- Validate optional `examples:` metadata structure (pure microkernel metadata check).
    if type(doc.examples) == "table" and #doc.examples > 0 then
        local seenEx = {}
        for idx, ex in ipairs(doc.examples) do
            local label = "examples[" .. tostring(idx) .. "]"
            if ex.id == "" then
                errs[#errs + 1] = label .. " missing required `id`"
            elseif seenEx[ex.id] then
                errs[#errs + 1] = label .. " duplicate example id '" .. ex.id .. "'"
            else
                seenEx[ex.id] = true
            end
            if ex.path == "" then
                errs[#errs + 1] = label .. " missing required `path`"
            elseif ex.path:find("..", 1, true) or ex.path:sub(1, 1) == "/" or ex.path:match("^[A-Za-z]:") then
                errs[#errs + 1] = label .. " path must be relative inside the port directory: " .. ex.path
            end
            if ex.description == "" then
                errs[#errs + 1] = label .. " missing required functional `description`"
            end
        end
    end
    return errs
end

-- Match an installed manifest `m` against a parsed 4-tuple dep spec (`version_req`, `mode`, `+/-features`).
function M.match_manifest(m, parsed)
    if type(m) ~= "table" or type(parsed) ~= "table" then return false end
    local verOk = (not parsed.version_req)
        or version.satisfies(m.version or "0", parsed.version_req)
        or (m.actual_version and version.satisfies(m.actual_version, parsed.version_req))
    if not verOk then return false end
    if parsed.mode and m.mode ~= parsed.mode then return false end
    if #(parsed.features or {}) > 0 then
        local mf = {}
        for _, f in ipairs(m.features or {}) do mf[f] = true end
        for _, rf in ipairs(parsed.features) do
            if rf:sub(1, 1) == "-" then
                if mf[rf:sub(2)] then return false end
            else
                local cf = rf:sub(1, 1) == "+" and rf:sub(2) or rf
                if not mf[cf] then return false end
            end
        end
    end
    return true
end

-- Disambiguate matching manifests using optional `targetProf` and `activeSlots` pin;
-- throws `E_AMBIGUOUS_VERSION` if multiple variants remain unresolved.
function M.select_matching_manifest(matches, parsed, activeSlots, targetProf, contextLabel)
    if type(matches) ~= "table" or #matches == 0 then return nil end
    local pool = matches
    if #pool > 1 and targetProf and targetProf ~= "" then
        local profMatches = {}
        for _, m in ipairs(pool) do
            if m.profile_id == targetProf then profMatches[#profMatches + 1] = m end
        end
        if #profMatches > 0 then pool = profMatches end
    end
    if #pool == 1 then return pool[1] end
    if type(activeSlots) == "table" then
        local pinKey = activeSlots[parsed.id] or (pool[1].name and activeSlots[pool[1].name]) or nil
        if pinKey then
            for _, m in ipairs(pool) do
                if m.key == pinKey then return m end
            end
        end
    end
    local cands = {}
    for _, m in ipairs(pool) do
        cands[#cands + 1] = string.format("%s (version=%s mode=%s profile=%s)",
            tostring(m.key), tostring(m.version), tostring(m.mode), tostring(m.profile_id))
    end
    error("E_AMBIGUOUS_VERSION: multiple installed variants match '" .. tostring(parsed.raw or parsed.id)
          .. "'" .. (contextLabel and (" " .. tostring(contextLabel)) or "")
          .. "; specify exact @ver / [mode=...] / manifest key:\n  - "
          .. table.concat(cands, "\n  - "))
end

M.STRUCTURAL_KEYS = STRUCTURAL_KEYS

return M
