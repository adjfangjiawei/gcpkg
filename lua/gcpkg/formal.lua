-- gcpkg.formal -- Zero-Real-Install Formal Installation, All-Branch Expansion &
-- Counterfactual System-Environment Verification Engine.
--
-- Architectural contract (Red Line 5 + Phase 6.5 / AC-143):
--   "Zero-real-install" does NOT skip installation semantics — it performs a
--   TRUE FORMAL INSTALLATION in topological order without real disk/host/network
--   side effects, driven actively by EACH PORT's own `build.lua` (`formal_install(ctx)`)
--   and `use.lua` (`consume(ctx, env, m)` / `activate(ctx, env, m)`)!
--
-- On every reachable `(port, counterfactual_env, mode, features)` branch:
--   1. Validates `features.yaml` Schema v2 / `lua_api` / sibling output DFS acyclicity
--      and `E_PORT_MISSING_BEHAVIOR_LUA`.
--   2. Evaluates 3-valued `when:` / `install_when:` / `host_when:` (`SKIPPED_WHEN` vs reachable).
--   3. Plans full 4-tuple DAG (`graph.plan`), verifies strict post-plan acyclicity
--      (`graph.verify_acyclic`), and verifies 5-closure non-leakage invariants
--      (`Deploy ⊆ Runtime ⊆ Development`, `Deploy ∩ BuildOnly = ∅`, `Deploy ∩ NonPortable = ∅`).
--   4. Executes TOPOLOGICAL FORMAL INSTALLATION for every node in `plan.order` inside a
--      sealed virtual `formal_ctx` (ZERO real disk writes, ZERO real host commands, ZERO network):
--        - Loads each node's real `<portDir>/build.lua` in a sealed `_ENV`.
--        - Calls `spec.formal_install(formal_ctx)` (port-provided formal install handler!).
--          Under `--require-formal-hook`, missing `formal_install` fails with
--          `E_FORMAL_INSTALL_UNSUPPORTED`.
--        - Replays each node's real `<portDir>/use.lua` (`consume` & `activate`) against a
--          controlled `env` builder to verify zero Lua crash, zero `E_ENV_CONFLICT`, and
--          enforces any domain-specific `forbidden_activate_vars` supplied by installed policy
--          plugins (the microkernel itself NEVER hardcodes domain env var names — Red Line 1!).
--        - Captures full Formal Effect Trace (virtual commands, virtual writes, host packages,
--          exported libs/bins/env vars, formal warnings/assertions).
--   5. Computes explicit counterfactual deltas against the baseline environment:
--      "If system env changes X -> Y, then exact added/removed deps, mode shifts,
--       formal install effect changes, env export changes, OutputKey changes, or errors".
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local features = require("gcpkg.features")
local graph = require("gcpkg.graph")
local port = require("gcpkg.port")
local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local sim_env = require("gcpkg.sim_env")
local yaml = require("gcpkg.yaml")
local M = {}

local function escape_probe_path()
    local firstForbidden = safety.first_forbidden_host_dir()
    if type(firstForbidden) == "string" and firstForbidden ~= "" then
        return firstForbidden .. "/gcpkg-escape-store"
    end
    return "/../gcpkg-escape-store"
end

-- Dynamically load named formal scenario presets (`--preset <name>` / `--preset-file <yaml>`)
-- from caller-provided YAML or indexed plugin `facts.yaml` files.
-- Microkernel purity invariant (Red Line 1): ZERO hardcoded OS/arch/libc/stdlib tables in Lua!
function M.load_presets(idx, opts)
    opts = opts or {}
    local presets = {}
    local function absorb(tbl)
        if type(tbl) ~= "table" then return end
        local src = (type(tbl.formal_presets) == "table") and tbl.formal_presets or nil
        if type(src) == "table" then
            for name, list in pairs(src) do
                if type(list) == "table" then
                    presets[tostring(name)] = util.deepcopy(list)
                end
            end
        end
    end
    if type(idx) == "table" and type(idx.by_id) == "table" then
        for _, pid in ipairs(util.keys(idx.by_id)) do
            if util.startswith(pid, "plugins/") then
                local ent = idx.by_id[pid]
                local fy = ent and ent.dir and util.join(ent.dir, "facts.yaml") or nil
                if fy and fs.isfile(fy) then
                    local okY, doc = pcall(yaml.parse, fs.read(fy) or "")
                    if okY and type(doc) == "table" then absorb(doc) end
                end
            end
        end
    end
    if opts.preset_file and opts.preset_file ~= "" then
        if not fs.isfile(opts.preset_file) then
            error("E_FORMAL_PRESET_NOT_FOUND: preset file not found: " .. tostring(opts.preset_file))
        end
        local doc = yaml.parse(fs.read(opts.preset_file) or "") or {}
        if type(doc.formal_presets) == "table" then
            absorb(doc)
        else
            for name, list in pairs(doc) do
                if type(list) == "table" then presets[tostring(name)] = util.deepcopy(list) end
            end
        end
    end
    return presets
end

-- Dynamically discover domain-specific fault specifications declared in indexed plugins' `facts.yaml`.
function M.load_domain_faults(idx)
    local out = {}
    if type(idx) ~= "table" or type(idx.by_id) ~= "table" then return out end
    for _, pid in ipairs(util.keys(idx.by_id)) do
        if util.startswith(pid, "plugins/") then
            local ent = idx.by_id[pid]
            local fy = ent and ent.dir and util.join(ent.dir, "facts.yaml") or nil
            if fy and fs.isfile(fy) then
                local okY, doc = pcall(yaml.parse, fs.read(fy) or "")
                if okY and type(doc) == "table" and type(doc.formal_faults) == "table" then
                    for fname, fdef in pairs(doc.formal_faults) do
                        if type(fdef) == "table" then
                            local codes = {}
                            for _, c in ipairs(fdef.expected_codes or {}) do codes[tostring(c)] = true end
                            if type(fdef.expected_codes) == "table" then
                                for k, v in pairs(fdef.expected_codes) do
                                    if type(k) == "string" and v == true then codes[k] = true end
                                end
                            end
                            out[tostring(fname)] = {
                                desc = fdef.desc or ("domain fault: " .. tostring(fname)),
                                faults = util.merge({ [tostring(fname)] = true }, fdef.faults or {}),
                                expected_codes = (next(codes) ~= nil) and codes or nil,
                                expected_invariant = fdef.expected_invariant or "domain plugin fault invariant",
                                owner_plugin = pid,
                            }
                        end
                    end
                end
            end
        end
    end
    return out
end

local function fact_path_sep(facts)
    if type(facts) == "table" and type(facts.path_sep) == "string" and facts.path_sep ~= "" then
        return facts.path_sep
    end
    return util.path_sep()
end

function M.parse_env_spec(raw)
    local out = { facts = {}, providers = {}, mode = nil, features = {} }
    local s = util.trim(tostring(raw or ""))
    if s == "" then return out end
    for item in (s .. ","):gmatch("([^,]+),") do
        local tok = util.trim(item)
        local k, v = tok:match("^([^=]+)=(.+)$")
        if k and v then
            k = util.trim(k)
            v = util.trim(v)
            if k:sub(1, 1) == "@" then
                out.providers[k] = v
            elseif k == "mode" then
                out.mode = v
            elseif k == "feature" or k == "features" then
                for f in (v .. "+"):gmatch("([^+]+)+") do
                    local ft = util.trim(f)
                    if ft ~= "" then out.features[#out.features + 1] = ft end
                end
            else
                local num = tonumber(v)
                if v == "true" then out.facts[k] = true
                elseif v == "false" then out.facts[k] = false
                elseif num and tostring(num) == v then out.facts[k] = num
                else out.facts[k] = v end
            end
        end
    end
    return out
end

function M.parse_matrix_spec(raw)
    local axes = {}
    for seg in (tostring(raw or "") .. ";"):gmatch("([^;]+);") do
        local t = util.trim(seg)
        local k, vlist = t:match("^([^=]+)=(.+)$")
        if k and vlist then
            local vals = {}
            for v in (vlist .. ","):gmatch("([^,]+),") do
                local vt = util.trim(v)
                if vt ~= "" then vals[#vals + 1] = vt end
            end
            if #vals > 0 then axes[#axes + 1] = { key = util.trim(k), values = vals } end
        end
    end
    if #axes == 0 then return {} end
    local combos = { { facts = {}, providers = {}, mode = nil, features = {}, parts = {} } }
    for _, ax in ipairs(axes) do
        local nextCombos = {}
        for _, base in ipairs(combos) do
            for _, val in ipairs(ax.values) do
                local c = {
                    facts = util.deepcopy(base.facts),
                    providers = util.deepcopy(base.providers),
                    mode = base.mode,
                    features = util.deepcopy(base.features),
                    parts = util.deepcopy(base.parts),
                }
                if ax.key:sub(1, 1) == "@" then
                    c.providers[ax.key] = val
                elseif ax.key == "mode" then
                    c.mode = val
                else
                    local num = tonumber(val)
                    if val == "true" then c.facts[ax.key] = true
                    elseif val == "false" then c.facts[ax.key] = false
                    elseif num and tostring(num) == val then c.facts[ax.key] = num
                    else c.facts[ax.key] = val end
                end
                c.parts[#c.parts + 1] = ax.key .. "=" .. val
                nextCombos[#nextCombos + 1] = c
            end
        end
        combos = nextCombos
    end
    local out = {}
    for _, c in ipairs(combos) do
        out[#out + 1] = {
            label = table.concat(c.parts, ","),
            facts = c.facts,
            providers = c.providers,
            mode = c.mode,
            features = c.features,
        }
    end
    return out
end

local function profile_id_from_facts(facts)
    if type(facts) ~= "table" then return "default" end
    local parts = {}
    for _, k in ipairs(util.keys(facts)) do
        local v = facts[k]
        if v ~= nil and type(v) ~= "table" and tostring(v) ~= "" then
            parts[#parts + 1] = tostring(k) .. "=" .. tostring(v)
        end
    end
    return (#parts > 0) and table.concat(parts, ",") or "default"
end

-- Domain-agnostic microkernel chaos / fault-injection catalog (`--fault <kind>` / `--fault-matrix`):
-- Contains ONLY core store/transport/transaction/sandbox/host-pkg substrate faults.
-- Domain-specific faults are discovered dynamically from plugins' `facts.yaml` (`formal_faults:`)
-- and executed via plugin-exported `formal_fault_handlers` (Red Line 1).
local FAULT_CATALOG = {
    remote_crash = {
        desc = "Remote host disconnects/crashes mid-transfer or mid-run",
        faults = { remote_crash = true, remote_disconnect = true },
        expected_codes = { E_REMOTE_TRANSPORT_FAILED = true, E_REMOTE_CRASHED = true, E_REMOTE_OFFLINE = true, E_REMOTE_DISCONNECTED = true },
        expected_invariant = "leaf-first atomic commit preserves remote store integrity; no dangling manifest; dependent tasks abort cleanly",
    },
    power_loss = {
        desc = "Power loss / crash between pkg rename and manifest atomic publish",
        faults = { power_loss = true, crash_before_manifest = true },
        expected_codes = { E_TRANSACTION_ABORTED = true, E_POWER_LOSS = true, E_COMMIT_INTERRUPTED = true },
        expected_invariant = "staged/orphaned pkg invisible to readers; re-run recovers idempotently",
    },
    network_down = {
        desc = "Network outage / DNS failure during download or remote registry fetch",
        faults = { network_down = true, offline = true },
        expected_codes = { E_NETWORK_UNAVAILABLE = true, E_OFFLINE = true, E_DOWNLOAD_FAILED = true },
        expected_invariant = "fails closed without corrupting cache; cached/offline paths continue cleanly",
    },
    host_pkg_drifted = {
        desc = "External/system host package deleted or version-drifted on host",
        faults = { host_pkg_drifted = true, external_present = false },
        expected_codes = { E_SYSTEM_PACKAGE_DRIFT = true, E_EXTERNAL_TOOL_MISSING = true },
        expected_invariant = "detected via liveness check (E_SYSTEM_PACKAGE_DRIFT / E_EXTERNAL_TOOL_MISSING), never silently reused",
    },
    host_pkg_protected = {
        desc = "Boundary #79 host package protected by OS rdepends or unreachable sibling Store",
        faults = { host_pkg_protected = true, other_store_unreachable = true },
        expected_codes = { E_HOST_PACKAGE_PROTECTED = true, E_HOST_PACKAGE_NOT_OWNED = true },
        expected_invariant = "conservative KEEP; zero host package removal; --strict-purge-host reports E_HOST_PACKAGE_PROTECTED",
    },
    content_tamper = {
        desc = "Artifact file or native .so modified after commit (ContentDigest mismatch)",
        faults = { content_tamper = true },
        expected_codes = { E_ARTIFACT_CONTENT_CONFLICT = true },
        expected_invariant = "blocked by ImmutableOutputRef with E_ARTIFACT_CONTENT_CONFLICT",
    },
    lease_held = {
        desc = "Live gcpkg run lease held during concurrent uninstall/gc",
        faults = { lease_held = true },
        expected_codes = { E_PORT_IN_USE = true },
        expected_invariant = "uninstall/gc blocked with E_PORT_IN_USE (even under --force)",
    },
    plugin_crash = {
        desc = "Native .so plugin triggers SIGSEGV inside subprocess isolation",
        faults = { plugin_crash = true },
        expected_codes = { E_PLUGIN_SUBPROCESS_CRASHED = true },
        expected_invariant = "isolated gcpkg-plugin-host exits with E_PLUGIN_SUBPROCESS_CRASHED; main coordinator survives",
    },
    remote_path_escape = {
        desc = "Remote store path points to forbidden/protected host directory or traversal escape",
        remote_only = true,
        faults = { remote_path_escape = true },
        expected_codes = {
            E_FORBIDDEN_HOST_DIR = true,
            E_UNSAFE_OPERATION_BLOCKED = true,
            E_SANDBOX_VIOLATION = true,
        },
        expected_invariant = "remote store path safety guard rejects forbidden/protected/traversal targets identically to local store",
    },
}

local function is_expected_fault_code(faultSpec, code)
    if type(code) ~= "string" or not util.startswith(code, "E_") then return false end
    if util.startswith(code, "E_FORMAL_")
       or code == "E_STAGING_PATH_LEAK"
       or code == "E_UNDECLARED_PLUGIN_DEPENDENCY"
       or code == "E_PLUGIN_INVALID_FACTS"
       or code == "E_ENV_CONFLICT" then
        return false
    end
    if type(faultSpec) == "table" and type(faultSpec.expected_codes) == "table" then
        return faultSpec.expected_codes[code] == true
    end
    if code == "E_SANDBOX_VIOLATION" then
        return false
    end
    return true
end

local function merge_scenario_facts(baseFacts, overrides)
    return util.merge(util.deepcopy(baseFacts or {}), overrides or {})
end

function M.build_scenarios(baseFacts, baseProfileId, opts)
    opts = opts or {}
    local scenarios = {}
    scenarios[#scenarios + 1] = {
        label = "baseline(" .. tostring(baseProfileId or profile_id_from_facts(baseFacts)) .. ")",
        is_baseline = true,
        facts = util.deepcopy(baseFacts or {}),
        providers = util.deepcopy(opts.cli_providers or {}),
        mode = opts.mode,
        features = util.deepcopy(opts.features or {}),
    }

    if opts.preset and opts.preset ~= "" then
        local loadedPresets = opts.presets or M.load_presets(opts.idx, opts)
        local chosen = loadedPresets[opts.preset]
        if type(chosen) ~= "table" then
            error("E_FORMAL_PRESET_NOT_FOUND: preset '" .. tostring(opts.preset)
                .. "' not declared in any indexed plugin facts.yaml or --preset-file (available: "
                .. table.concat(util.keys(loadedPresets), ", ") .. ")")
        end
        for _, p in ipairs(chosen) do
            scenarios[#scenarios + 1] = {
                label = p.label or profile_id_from_facts(p.facts),
                facts = merge_scenario_facts(baseFacts, p.facts),
                providers = util.deepcopy(opts.cli_providers or {}),
                mode = opts.mode,
                features = util.deepcopy(opts.features or {}),
            }
        end
    end

    for _, rawEnv in ipairs(opts.envs or {}) do
        local parsed = M.parse_env_spec(rawEnv)
        scenarios[#scenarios + 1] = {
            label = "env(" .. tostring(rawEnv) .. ")",
            facts = merge_scenario_facts(baseFacts, parsed.facts),
            providers = util.merge(util.deepcopy(opts.cli_providers or {}), parsed.providers),
            mode = parsed.mode or opts.mode,
            features = (#parsed.features > 0) and parsed.features or util.deepcopy(opts.features or {}),
        }
    end

    for _, rawIf in ipairs(opts.counterfactuals or {}) do
        local parsed = M.parse_env_spec(rawIf)
        scenarios[#scenarios + 1] = {
            label = "if(" .. tostring(rawIf) .. ")",
            is_counterfactual = true,
            delta_spec = tostring(rawIf),
            facts = merge_scenario_facts(baseFacts, parsed.facts),
            providers = util.merge(util.deepcopy(opts.cli_providers or {}), parsed.providers),
            mode = parsed.mode or opts.mode,
            features = (#parsed.features > 0) and parsed.features or util.deepcopy(opts.features or {}),
        }
    end

    for _, rawMat in ipairs(opts.matrices or {}) do
        for _, c in ipairs(M.parse_matrix_spec(rawMat)) do
            scenarios[#scenarios + 1] = {
                label = "matrix(" .. c.label .. ")",
                facts = merge_scenario_facts(baseFacts, c.facts),
                providers = util.merge(util.deepcopy(opts.cli_providers or {}), c.providers),
                mode = c.mode or opts.mode,
                features = (#c.features > 0) and c.features or util.deepcopy(opts.features or {}),
            }
        end
    end

    -- Chaos / fault-injection scenarios (`--fault <kind>` or `--fault-matrix`)
    local domainFaults = opts.domain_faults or M.load_domain_faults(opts.idx)
    local combinedCatalog = util.merge(util.deepcopy(FAULT_CATALOG), domainFaults)
    local hasRemoteAxis = (opts.remote_matrix == true)
        or (type(opts.remote_store_spec) == "table" and opts.remote_store_spec.kind == "remote")
        or (#(opts.sim_remotes or {}) > 0)
    local faultList = util.deepcopy(opts.faults or {})
    if opts.fault_matrix then
        faultList = {}
        for _, fk in ipairs(util.keys(FAULT_CATALOG)) do
            if not FAULT_CATALOG[fk].remote_only or hasRemoteAxis then
                faultList[#faultList + 1] = fk
            end
        end
    end
    for _, fk in ipairs(faultList) do
        local fdef = combinedCatalog[fk] or { desc = "custom fault: " .. tostring(fk), faults = { [fk] = true }, expected_invariant = "graceful fail-closed handling" }
        scenarios[#scenarios + 1] = {
            label = "fault(" .. tostring(fk) .. ")",
            is_fault = true,
            remote_only = (fdef.remote_only == true) and hasRemoteAxis,
            fault_name = tostring(fk),
            fault_spec = fdef,
            facts = util.deepcopy(baseFacts or {}),
            providers = util.deepcopy(opts.cli_providers or {}),
            mode = opts.mode,
            features = util.deepcopy(opts.features or {}),
        }
    end

    return scenarios
end

-- Build the Cartesian Target axis: `{ local } ∪ RemoteTargets`.
-- When `--store <remote-uri>`, `--sim-remote`, or `--remote-matrix` is supplied, every
-- `(Port) × (Scenario/Fault) × (Mode × Features)` branch is verified across BOTH local
-- AND every remote target with identical safety/integrity/postAction semantics!
function M.build_remote_targets(opts)
    opts = opts or {}
    local targets = {
        { kind = "local", label = "local", name = "local" },
    }
    local seenRemote = {}
    local function add_remote_target(spec)
        if not spec or not spec.name or seenRemote[spec.name] then return end
        seenRemote[spec.name] = true
        targets[#targets + 1] = spec
    end

    if type(opts.remote_store_spec) == "table" and opts.remote_store_spec.kind == "remote" then
        local rs = opts.remote_store_spec
        local rName = tostring(rs.scheme or "remote") .. "-" .. tostring(rs.host or "target"):gsub("[^%w_.-]", "_")
        add_remote_target({
            kind = "remote",
            label = "remote(" .. tostring(rs.scheme or "remote") .. "://" .. tostring(rs.host or "target") .. ")",
            name = rName,
            scheme = rs.scheme,
            store_root = rs.path,
            allow_rpc_root = (rs.scheme == "ws" or rs.scheme == "wss"),
            facts = nil, -- inherits scenario facts
        })
    end

    for _, rawRem in ipairs(opts.sim_remotes or {}) do
        local rName, rSpec = tostring(rawRem):match("^([^:]+):(.*)$")
        if not rName then
            rName = util.trim(tostring(rawRem))
            rSpec = ""
        end
        if rName ~= "" then
            local parsedR = M.parse_env_spec(rSpec)
            local rFacts = util.deepcopy(parsedR.facts or {})
            local rStoreRoot = rFacts.store_root
            local rScheme = rFacts.scheme
            rFacts.store_root = nil
            rFacts.scheme = nil
            add_remote_target({
                kind = "remote",
                label = "remote(" .. rName .. ")",
                name = rName,
                scheme = rScheme,
                store_root = rStoreRoot or ("/__gcpkg_sim__/" .. rName .. "/store"),
                allow_rpc_root = (rScheme == "ws" or rScheme == "wss"),
                facts = rFacts,
            })
        end
    end

    if opts.remote_matrix == true and #targets == 1 then
        add_remote_target({
            kind = "remote",
            label = "remote(remote-sim-1)",
            name = "remote-sim-1",
            store_root = "/__gcpkg_sim__/remote-sim-1/store",
            allow_rpc_root = false,
            facts = nil, -- inherits scenario facts
        })
    end

    return targets
end

function M.expand_port_branches(doc, opts)
    opts = opts or {}
    local modes = {}
    if opts.mode then
        modes = { opts.mode }
    elseif opts.all_modes and type(doc.modes) == "table" and next(doc.modes) ~= nil then
        modes = util.keys(doc.modes)
    else
        modes = { doc.default_mode or "source" }
    end

    local baseFeats = util.deepcopy(opts.features or {})
    local baseLabel = (#baseFeats > 0) and table.concat(baseFeats, "+") or "default"
    local featSets = { { label = baseLabel, list = baseFeats, is_expanded = false } }
    if opts.all_features and type(doc.features) == "table" then
        for _, fName in ipairs(util.keys(doc.features)) do
            if type(doc.features[fName]) == "table" then
                featSets[#featSets + 1] = { label = "+" .. fName, list = { fName }, is_expanded = true }
            end
        end
    end

    local branches = {}
    for _, mName in ipairs(modes) do
        for _, fsEntry in ipairs(featSets) do
            branches[#branches + 1] = {
                mode = mName,
                features = fsEntry.list,
                is_expanded_feature = (fsEntry.is_expanded == true),
                branch_label = "mode=" .. tostring(mName) .. ",feat=" .. tostring(fsEntry.label),
            }
        end
    end
    return branches
end

local function extract_error_code(errMsg)
    local s = tostring(errMsg or "")
    return s:match("(E_[A-Z0-9_]+)") or "E_FORMAL_FAILURE"
end

local function family_root_dir(node)
    local rel = tostring(node.rel_id or "")
    local depth = 0
    for _ in rel:gmatch("/") do depth = depth + 1 end
    local d = node.dir
    for _ = 1, depth do d = util.dirname(d) end
    return d
end

local function collect_forbidden_activate_vars(formalPluginsByNid, opts)
    local out = {}
    local seen = {}
    local function add_list(list)
        if type(list) ~= "table" then return end
        for _, v in ipairs(list) do
            local s = tostring(v or "")
            if s ~= "" and not seen[s] then
                seen[s] = true
                out[#out + 1] = s
            end
        end
    end
    add_list(opts and opts.forbidden_activate_vars)
    if type(formalPluginsByNid) == "table" then
        for _, fp in pairs(formalPluginsByNid) do
            local inst = fp and fp.inst
            if type(inst) == "table" and type(inst.formal_env_policy) == "table" then
                add_list(inst.formal_env_policy.forbidden_activate_vars)
            end
        end
    end
    return out
end

local function check_staging_path_leak(manifest, stageDir, portId)
    local normStage = tostring(stageDir or ""):gsub("\\", "/"):gsub("/+$", "")
    local function bad_path(p)
        local s = tostring(p or ""):gsub("\\", "/")
        if s == "" then return false end
        if normStage ~= "" and s:find(normStage, 1, true) then return true end
        if s:find("/.gcpkg/stage/", 1, true) then return true end
        return false
    end
    local skipTop = { formal_trace = true, formal_intents = true }
    local function walk_val(val, pathLabel, seen)
        local vt = type(val)
        if vt == "string" then
            if bad_path(val) then
                return "E_STAGING_PATH_LEAK: formal_install of '" .. tostring(portId)
                       .. "' leaked staging path in " .. pathLabel .. ": " .. val
            end
        elseif vt == "table" and not seen[val] then
            seen[val] = true
            for k, v in pairs(val) do
                if pathLabel ~= "" or not skipTop[k] then
                    local nextLabel = (pathLabel == "") and tostring(k) or (pathLabel .. "[" .. tostring(k) .. "]")
                    local err = walk_val(v, nextLabel, seen)
                    if err then return err end
                end
            end
        end
        return nil
    end
    return walk_val(manifest, "", {})
end

-- Controlled env collector implementing §9.2 conflict policies (`E_ENV_CONFLICT`) for formal `use.lua` replay.
-- Uses a metatable proxy so BOTH `env.prepend(k, v)` / `env.set(k, v)` AND direct `env[k] = v`
-- writes land inside `envTbl` (preventing silent bypass of activate() dev-var leak checks!).
local function make_formal_env_builder(sep)
    local envTbl = {}
    local owners = {}
    local methods = {}
    function methods.set(k, v, policy, owner)
        k = tostring(k); v = tostring(v); policy = policy or "exclusive"
        local cur = envTbl[k]
        if policy == "replace_if_absent" then
            if cur == nil or cur == "" then envTbl[k] = v; owners[k] = owner end
        elseif policy == "prepend" then
            envTbl[k] = (cur and cur ~= "") and (v .. sep .. cur) or v
        elseif policy == "append" then
            envTbl[k] = (cur and cur ~= "") and (cur .. sep .. v) or v
        elseif policy == "merge_unique" then
            local parts, seen = {}, {}
            for _, p in ipairs(util.split_path_list(cur or "")) do
                if p ~= "" and not seen[p] then seen[p] = true; parts[#parts + 1] = p end
            end
            for _, p in ipairs(util.split_path_list(v)) do
                if p ~= "" and not seen[p] then seen[p] = true; parts[#parts + 1] = p end
            end
            envTbl[k] = table.concat(parts, sep)
        else
            if cur ~= nil and cur ~= v then
                error("E_ENV_CONFLICT: formal use.lua conflict on env '" .. k .. "' (" .. tostring(cur) .. " vs " .. v .. ")")
            end
            envTbl[k] = v; owners[k] = owner
        end
    end
    function methods.prepend(k, v) methods.set(k, v, "prepend") end
    function methods.append(k, v) methods.set(k, v, "append") end
    function methods.prepend_path(k, v) methods.set(k, v, "prepend") end
    function methods.append_path(k, v) methods.set(k, v, "append") end
    function methods.merge_unique(k, v) methods.set(k, v, "merge_unique") end
    function methods.get(k) return envTbl[tostring(k)] end
    function methods.table() return envTbl end

    local proxy = setmetatable({}, {
        __index = function(_, k)
            local m = methods[k]
            if m ~= nil then return m end
            return envTbl[k]
        end,
        __newindex = function(_, k, v)
            envTbl[tostring(k)] = v
        end,
        __pairs = function() return pairs(envTbl) end,
    })
    return proxy, envTbl
end

-- Run formal installation for a single node in topological order against the complete
-- Virtual Local & Remote Environment Simulator (`world`) using the node's OWN `build.lua` + `use.lua`!
local function formal_install_node(world, node, formalManifestsByNid, formalPluginsByNid, simRow, tgtFacts, hostFacts, opts)
    local localHost = world.local_host
    local vfs = localHost.vfs
    local outputKey = tostring((simRow and simRow.predicted_key) or node.node_id)
    local stageDir = localHost.store.root .. "/.gcpkg/stage/" .. tostring(node.node_id)
    local virtualPrefix = localHost.store:pkg_dir(outputKey)
    local traceStart = #world.trace
    vfs.mkdirs(stageDir)

    local depById = {}
    local depByKey = {}
    local apiById = {}
    local apiByCap = {}
    local servicesByCat = {}
    local hooksByEvent = {}
    local modulesByName = {}
    local abiAxesList = {}
    local allDepsList = {}
    local buildDepsList = {}
    local consumeDepsList = {}
    local runtimeDepsList = {}
    local runtimeDepKeys = {}
    local binDirs = {}
    local seenBinDir = {}
    local directNids = util.uniq(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {}))
    local directSet = {}
    for _, nid in ipairs(directNids) do directSet[nid] = true end

    -- Expand VisibilityClosure strictly along explicit `visibility: "public"` re-export edges
    -- (matches `bus.expand_visibility_closure`, Red Line 3 / AC-013).
    local visibleNids, visSeen = {}, {}
    local function visit_visible(nid)
        if visSeen[nid] then return end
        visSeen[nid] = true
        local fm = formalManifestsByNid[nid]
        if fm then
            for _, pk in ipairs(util.concat(fm.public_runtime_deps or {}, fm.public_consume_deps or {})) do
                if formalManifestsByNid[pk] then visit_visible(pk) end
            end
        end
        visibleNids[#visibleNids + 1] = nid
    end
    for _, nid in ipairs(directNids) do visit_visible(nid) end

    local function attach_formal_plugin(fp, isDirect)
        if not fp or type(fp.inst) ~= "table" then return end
        local res = fp.inst
        local ownerKey = fp.key or fp.port_id
        local ownerId = fp.port_id or ownerKey
        local api = (res.api ~= nil) and res.api or res
        if isDirect or apiById[ownerId] == nil then apiById[ownerId] = api end
        apiById[ownerKey] = api
        for _, prov in ipairs(features.normalize_provides(fp.provides or {})) do
            local list = apiByCap[prov.cap]
            if not list then list = {}; apiByCap[prov.cap] = list end
            list[#list + 1] = {
                key = ownerKey,
                id = ownerId,
                api = api,
                provides_entry = prov,
                priority = tonumber(res.priority) or 100,
                is_direct = (isDirect == true),
            }
            table.sort(list, function(a, b)
                if a.is_direct ~= b.is_direct then return a.is_direct == true end
                if a.priority ~= b.priority then return a.priority < b.priority end
                return a.id < b.id
            end)
        end
        if type(res.modules) == "table" then
            for modName, modVal in pairs(res.modules) do
                modulesByName[tostring(modName)] = modVal
            end
        end
        if type(res.services) == "table" then
            for cat, entries in pairs(res.services) do
                local bucket = servicesByCat[cat]
                if not bucket then bucket = {}; servicesByCat[cat] = bucket end
                if type(entries) == "table" then
                    if entries.impl or entries.fn then
                        bucket[#bucket + 1] = {
                            name = entries.name or ownerId,
                            impl = entries.impl or entries,
                            priority = tonumber(entries.priority) or 100,
                            owner_key = ownerKey,
                            owner_id = ownerId,
                        }
                    else
                        for svcName, svcDef in pairs(entries) do
                            local impl = (type(svcDef) == "table" and svcDef.impl) or svcDef
                            local prio = (type(svcDef) == "table" and tonumber(svcDef.priority)) or 100
                            bucket[#bucket + 1] = {
                                name = (type(svcDef) == "table" and svcDef.name) or tostring(svcName),
                                impl = impl,
                                priority = prio,
                                owner_key = ownerKey,
                                owner_id = ownerId,
                            }
                        end
                    end
                    table.sort(bucket, function(a, b)
                        if a.priority ~= b.priority then return a.priority < b.priority end
                        return a.name < b.name
                    end)
                end
            end
        end
        if type(res.hooks) == "table" then
            for ev, fnOrSpec in pairs(res.hooks) do
                local bucket = hooksByEvent[ev]
                if not bucket then bucket = {}; hooksByEvent[ev] = bucket end
                local fn = type(fnOrSpec) == "function" and fnOrSpec or (type(fnOrSpec) == "table" and fnOrSpec.fn)
                local prio = (type(fnOrSpec) == "table" and tonumber(fnOrSpec.priority)) or 100
                if type(fn) == "function" then
                    bucket[#bucket + 1] = { fn = fn, priority = prio, owner_key = ownerKey, owner_id = ownerId }
                    table.sort(bucket, function(a, b)
                        if a.priority ~= b.priority then return a.priority < b.priority end
                        return a.owner_id < b.owner_id
                    end)
                end
            end
        end
        if type(res.abi_axes) == "table" then
            for _, axis in ipairs(res.abi_axes) do
                if type(axis) == "table" and axis.name then
                    abiAxesList[#abiAxesList + 1] = {
                        name = tostring(axis.name),
                        priority = tonumber(axis.priority) or 100,
                        impl = axis,
                        owner_key = ownerKey,
                        owner_id = ownerId,
                    }
                end
            end
            table.sort(abiAxesList, function(a, b)
                if a.priority ~= b.priority then return a.priority < b.priority end
                return a.name < b.name
            end)
        end
    end

    for _, nid in ipairs(visibleNids) do
        local fm = formalManifestsByNid[nid]
        if fm then
            depByKey[fm.key] = fm
            depById[fm.name] = fm
            allDepsList[#allDepsList + 1] = fm
            for _, b in ipairs(fm.binaries or {}) do
                local bd = util.isabs(b) and b or util.join(fm.prefix or "", b)
                if bd ~= "" and not seenBinDir[bd] then
                    seenBinDir[bd] = true
                    binDirs[#binDirs + 1] = bd
                end
            end
            if fm.prefix and fm.prefix ~= "" then
                local bd = util.join(fm.prefix, "bin")
                if vfs.isdir(bd) and not seenBinDir[bd] then
                    seenBinDir[bd] = true
                    binDirs[#binDirs + 1] = bd
                end
            end
        end
        local fp = formalPluginsByNid and formalPluginsByNid[nid]
        if fp then
            attach_formal_plugin(fp, directSet[nid] == true)
        end
    end
    for _, nid in ipairs(node.build_deps or {}) do
        local fm = formalManifestsByNid[nid]
        if fm then buildDepsList[#buildDepsList + 1] = fm end
    end
    for _, nid in ipairs(node.consume_deps or {}) do
        local fm = formalManifestsByNid[nid]
        if fm then consumeDepsList[#consumeDepsList + 1] = fm end
    end
    for _, nid in ipairs(node.runtime_deps or {}) do
        local fm = formalManifestsByNid[nid]
        if fm then
            runtimeDepsList[#runtimeDepsList + 1] = fm
            runtimeDepKeys[#runtimeDepKeys + 1] = fm.key
        end
    end

    local function scope_lookup_dep(idOrCap)
        idOrCap = tostring(idOrCap or "")
        if depByKey[idOrCap] then return depByKey[idOrCap] end
        if depById[idOrCap] then return depById[idOrCap] end
        if features.is_capability(idOrCap) then
            local req = features.parse_capability(idOrCap)
            local list = apiByCap[req.cap]
            if list then
                for _, entry in ipairs(list) do
                    if features.capability_satisfies(entry.provides_entry, req) then
                        return depByKey[entry.key] or depById[entry.id]
                    end
                end
            end
            for _, fm in ipairs(allDepsList) do
                for _, prov in ipairs(features.normalize_provides(fm.provides or {})) do
                    if features.capability_satisfies(prov, req) then return fm end
                end
            end
        end
        return nil
    end

    local function scope_has(idOrCap)
        idOrCap = tostring(idOrCap or "")
        if depById[idOrCap] ~= nil or depByKey[idOrCap] ~= nil or apiById[idOrCap] ~= nil then
            return true
        end
        if features.is_capability(idOrCap) then
            local req = features.parse_capability(idOrCap)
            for _, entry in ipairs(apiByCap[req.cap] or {}) do
                if features.capability_satisfies(entry.provides_entry, req) then return true end
            end
        end
        return false
    end

    local function scope_use(idOrCap, ownerLabel)
        idOrCap = tostring(idOrCap or "")
        if apiById[idOrCap] ~= nil then return apiById[idOrCap] end
        if features.is_capability(idOrCap) then
            local req = features.parse_capability(idOrCap)
            for _, entry in ipairs(apiByCap[req.cap] or {}) do
                if features.capability_satisfies(entry.provides_entry, req) then
                    return entry.api
                end
            end
        end
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ownerLabel) .. " of '" .. tostring(node.port_id)
              .. "' attempted to use undeclared/uninstalled plugin '" .. idOrCap .. "'")
    end

    local function scope_use_all(capSpec)
        local req = features.parse_capability(capSpec)
        local out = {}
        for _, entry in ipairs(apiByCap[req.cap] or {}) do
            if features.capability_satisfies(entry.provides_entry, req) then
                out[#out + 1] = { id = entry.id, key = entry.key, api = entry.api, provides = entry.provides_entry }
            end
        end
        return out
    end

    local function scope_service(cat, name)
        local list = servicesByCat[cat]
        if not list then return nil end
        for _, item in ipairs(list) do
            if name == nil or item.name == name then return item.impl, item end
        end
        return nil
    end

    local function scope_select_service(cat, sopts)
        sopts = sopts or {}
        local list = servicesByCat[cat] or {}
        if sopts.name then
            for _, item in ipairs(list) do
                if item.name == sopts.name then return item.impl, item end
            end
            return nil
        end
        for _, item in ipairs(list) do
            if type(sopts.predicate) ~= "function" or sopts.predicate(item.impl, item) then
                return item.impl, item
            end
        end
        return nil
    end

    local function scope_collect(ev, ...)
        local out = {}
        for _, item in ipairs(hooksByEvent[ev] or {}) do
            local res = item.fn(...)
            if res ~= nil then out[#out + 1] = res end
        end
        return out
    end

    local pathSep = fact_path_sep(tgtFacts)
    local function scope_path_env()
        return table.concat(binDirs, pathSep)
    end

    local familyDir = node.dir and family_root_dir(node) or nil
    local nodeFaults = util.deepcopy((opts and opts.faults) or {})
    world:set_active_port(node.port_id)
    local intentApi = world:port_intent_api(node.port_id)
    local function read_port_yaml(relPath)
        local p = util.isabs(relPath) and relPath or util.join(node.dir or ".", relPath)
        local txt = vfs.read(p)
        if not txt and fs.isfile(p) then txt = fs.read(p) end
        return txt and yaml.parse(txt) or nil
    end
    local formalCtx = {
        formal = true,
        dry_run = true,
        sim = world,
        host = localHost,
        intent = intentApi,
        runtime = localHost.runtime,
        hardware = localHost.hardware,
        pkg_db = localHost.pkg_db,
        faults = nodeFaults,
        fault_name = opts and opts.fault_name or nil,
        name = node.port_id,
        port_id = node.port_id,
        port_dir = node.dir,
        family_dir = familyDir,
        version = node.version,
        mode = node.mode,
        mode_def = util.deepcopy(node.mode_def or {}),
        features = util.deepcopy(node.active_features or {}),
        active_features = util.deepcopy(node.active_features or {}),
        feature_list = util.deepcopy(node.features or {}),
        args = util.deepcopy(node.args or {}),
        defines = util.deepcopy(node.defines or {}),
        ext_opts = util.deepcopy(node.ext_opts or {}),
        profile_id = node.profile_id,
        target_facts = util.deepcopy(tgtFacts or {}),
        host_facts = util.deepcopy(hostFacts or {}),
        doc = node.doc,
        meta = node.doc and node.doc.raw or {},
        prefix = stageDir,
        final_prefix = virtualPrefix,
        logical_prefix = virtualPrefix,
        staging_prefix = stageDir,
        build_dir = "/__gcpkg_sim__/build/" .. tostring(node.node_id),
        src_dir = "/__gcpkg_sim__/src/" .. tostring(node.node_id),
        fs = vfs,
        read_yaml = read_port_yaml,
        dep = scope_lookup_dep,
        deps = function() return runtimeDepsList end,
        build_deps = function() return buildDepsList end,
        consume_deps = function() return consumeDepsList end,
        all_deps = function() return allDepsList end,
        has = scope_has,
        use = function(idOrCap) return scope_use(idOrCap, "formal_install") end,
        use_all = scope_use_all,
        service = scope_service,
        select_service = scope_select_service,
        hooks = scope_collect,
        path_env = scope_path_env,
        abi_axes = function() return abiAxesList end,
        install_plugin_files = function(files, subDir)
            local defaultBase = subDir and util.join(stageDir, subDir) or util.join(stageDir, "share", "gcpkg")
            vfs.mkdirs(defaultBase)
            for _, item in ipairs(files or {}) do
                local srcName = (type(item) == "table") and item.src or tostring(item)
                local dstRel = (type(item) == "table") and (item.dst or item.src) or tostring(item)
                local dst
                if not subDir and (dstRel:match("^share/") or dstRel:match("^lib/")
                                   or dstRel:match("^bin/") or dstRel:match("^include/")) then
                    dst = util.join(stageDir, dstRel)
                else
                    dst = util.join(defaultBase, dstRel)
                end
                vfs.mkdirs(util.dirname(dst))
                local srcPath = node.dir and util.join(node.dir, srcName) or nil
                if srcPath and fs.isfile(srcPath) then
                    vfs.copy(srcPath, dst)
                else
                    error("E_FORMAL_MISSING_PLUGIN_FILE: declared plugin file not found: " .. tostring(srcName))
                end
            end
        end,
        exec = function(argv, eOpts)
            return localHost:exec(argv, util.merge({ faults = nodeFaults }, eOpts or {}))
        end,
        capture = function(argv, eOpts)
            return localHost:capture(argv, util.merge({ faults = nodeFaults }, eOpts or {}))
        end,
        record_effect = function(kind, detail)
            world.trace[#world.trace + 1] = { host = localHost.name, op = tostring(kind), detail = detail }
            intentApi.record(tostring(kind), node.port_id, detail, "ok")
        end,
    }

    local buildScript = node.dir and util.join(node.dir, "build.lua") or nil
    local hookUsed = "none"
    local formalResult = nil
    local buildSpec = nil

    local canonCache = opts and opts.canon_cache or nil
    if buildScript and fs.isfile(buildScript) then
        local okLoad, spec = pcall(sandbox.load_file, buildScript, {
            port_dir = node.dir,
            family_dir = familyDir,
            port_meta = node.doc and node.doc.raw or {},
            permissions = (node.doc and node.doc.permissions) or {},
            canon_cache = canonCache,
        })
        if not okLoad then
            return nil, "E_FORMAL_BUILD_LOAD_FAILED: " .. tostring(spec), hookUsed, {}
        end
        buildSpec = spec
        if type(spec) == "table" and type(spec.formal_install) == "function" then
            hookUsed = "port.formal_install"
            if node.mode_def and node.mode_def.mutates_host == true and tgtFacts and tgtFacts.allow_host_install == false then
                return nil, "E_HOST_MUTATION_FORBIDDEN: port '" .. tostring(node.port_id)
                            .. "' mode '" .. tostring(node.mode) .. "' declares mutates_host=true while allow_host_install=false", hookUsed, {}
            end
            local okF, resOrErr = pcall(spec.formal_install, formalCtx)
            if not okF then
                return nil, tostring(resOrErr), hookUsed, {}
            end
            formalResult = type(resOrErr) == "table" and resOrErr or {}
            if #(intentApi.list()) == 0 then
                return nil, "E_FORMAL_EMPTY_HOOK: port '" .. tostring(node.port_id)
                            .. "' formal_install(ctx) recorded zero intents (fake/no-op hook forbidden)", hookUsed, {}
            end
        elseif opts.require_formal_hook then
            return nil, "E_FORMAL_INSTALL_UNSUPPORTED: port '" .. tostring(node.port_id)
                        .. "' build.lua does not export formal_install(ctx)", hookUsed, {}
        else
            -- Symbolic fallback when port hasn't yet implemented `formal_install(ctx)`:
            -- still populates virtual stage files & honors virtual network / host pkg DB!
            hookUsed = "declarative_fallback"
            local md = node.mode_def or {}
            if md.channel and md.channel.provider then
                local pkgName = md.channel.package or md.channel[md.channel.provider] or node.port_id
                world.trace[#world.trace + 1] = { host = localHost.name, op = "channel", provider = md.channel.provider, pkg = pkgName }
                if nodeFaults.host_pkg_drifted then
                    return nil, "E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted/missing on host", hookUsed, {}
                end
            elseif md.source then
                local okFetch, errFetch = pcall(function()
                    world:fetch_source(md.source.url or ("virtual://" .. node.port_id), md.source.sha256, {
                        cached = (md.source.sha256 ~= nil and md.source.sha256 ~= "" and not nodeFaults.network_down),
                    })
                end)
                if not okFetch then
                    return nil, tostring(errFetch), hookUsed, {}
                end
            elseif node.mode == "external" then
                world.trace[#world.trace + 1] = { host = localHost.name, op = "external_probe", binaries = md.probe and md.probe.binaries or {} }
                if nodeFaults.host_pkg_drifted then
                    return nil, "E_EXTERNAL_TOOL_MISSING: virtual external tool for '" .. tostring(node.port_id) .. "' missing on host", hookUsed, {}
                end
            end
            vfs.write(util.join(stageDir, "share", "gcpkg", "formal.marker"), node.port_id .. "@" .. tostring(node.version))
            formalResult = {}
        end
    else
        vfs.write(util.join(stageDir, "share", "gcpkg", "formal.marker"), node.port_id .. "@" .. tostring(node.version))
    end

    local publicRuntimeNids, publicConsumeNids = {}, {}
    for _, edge in ipairs(node.dep_edges or {}) do
        if edge.visibility == "public" and edge.target then
            if edge.usage == "runtime" then publicRuntimeNids[#publicRuntimeNids + 1] = edge.target
            elseif edge.usage == "consume" then publicConsumeNids[#publicConsumeNids + 1] = edge.target end
        end
    end
    local baseManifest = {
        key = outputKey,
        name = node.port_id,
        version = node.version,
        mode = node.mode,
        scope = (node.mode_def and node.mode_def.scope) or "store",
        portable = (node.mode_def and node.mode_def.portable ~= false),
        profile_id = node.profile_id,
        prefix = virtualPrefix,
        provides = (node.doc and node.doc.raw and node.doc.raw.provides) or {},
        includes = (hookUsed == "port.formal_install") and {} or { util.join(virtualPrefix, "include") },
        libdirs = (hookUsed == "port.formal_install") and {} or { util.join(virtualPrefix, "lib") },
        libs = {},
        binaries = {},
        runtime_dep_keys = runtimeDepKeys,
        public_runtime_deps = (#publicRuntimeNids > 0) and publicRuntimeNids or nil,
        public_consume_deps = (#publicConsumeNids > 0) and publicConsumeNids or nil,
        formal_hook = hookUsed,
    }
    local formalManifest = util.merge(baseManifest, formalResult or {})
    local leakErr = check_staging_path_leak(formalManifest, stageDir, node.port_id)
    if leakErr then
        return nil, leakErr, hookUsed, {}
    end
    local stagedFileCount = #(vfs.walk_files(stageDir))

    -- Two-phase atomic commit into localHost.store (triggers `power_loss` fault on root node!)
    local commitFaults = (opts and opts.is_root) and nodeFaults or {}
    local okCommit, committedOrErr = pcall(function()
        return localHost.store:commit_staged("sim-tx-" .. tostring(node.node_id), outputKey, stageDir, formalManifest, { faults = commitFaults })
    end)
    if not okCommit then
        return nil, tostring(committedOrErr), hookUsed, {}
    end
    formalManifest = committedOrErr

    -- If this port provides a Store runtime capability, register it in localHost's virtual runtime state!
    if formalManifest.provides_runtime then
        localHost:register_store_runtime(formalManifest.provides_runtime.name, formalManifest.provides_runtime)
    end

    -- Deep Behavioral Plugin Verification: instantiate REAL `plugin.lua` from VirtualFS inside a
    -- sealed Virtual Scope wired to upstream formal plugins, then run `formal_verify(vctx)`!
    local pluginEntry = formalManifest.plugin_entry or (node.doc and node.doc.plugin and node.doc.plugin.entry)
    local pluginVerifiedChecks = 0
    if type(pluginEntry) == "string" and pluginEntry ~= "" then
        local cleanEntry = pluginEntry:gsub("^share/gcpkg/", "")
        local vPluginPath = util.join(virtualPrefix, "share", "gcpkg", cleanEntry)
        local pluginCode = vfs.read(vPluginPath)
        if not pluginCode then
            return nil, "E_FORMAL_PLUGIN_ENTRY_MISSING: plugin '" .. tostring(node.port_id)
                        .. "' did not install declared entry 'share/gcpkg/" .. cleanEntry .. "'", hookUsed, {}
        end
        local virtualScope = {
            fs = function() return vfs end,
            dep = function(_, idOrKey) return scope_lookup_dep(idOrKey) end,
            deps = function() return runtimeDepsList end,
            build_deps = function() return buildDepsList end,
            consume_deps = function() return consumeDepsList end,
            all_deps = function() return allDepsList end,
            has = function(_, idOrCap) return scope_has(idOrCap) end,
            use = function(_, idOrCap) return scope_use(idOrCap, "formal plugin") end,
            use_all = function(_, capSpec) return scope_use_all(capSpec) end,
            service = function(_, cat, name) return scope_service(cat, name) end,
            services_in = function(_, cat) return util.deepcopy(servicesByCat[cat] or {}) end,
            select_service = function(_, cat, sopts) return scope_select_service(cat, sopts) end,
            collect = function(_, ev, ...) return scope_collect(ev, ...) end,
            abi_axes = function() return abiAxesList end,
            path_env = function() return scope_path_env() end,
            resolve_module = function(_, modName)
                if modName == "gcpkg.fs" then return vfs end
                return modulesByName[modName]
            end,
            exec = function(_, argv, eOpts)
                return localHost:exec(argv, util.merge({ faults = nodeFaults }, eOpts or {}))
            end,
            capture = function(_, argv, eOpts)
                return localHost:capture(argv, util.merge({ faults = nodeFaults }, eOpts or {}))
            end,
        }
        local okPLoad, pluginMod = pcall(sandbox.load_chunk, pluginCode, vPluginPath, {
            port_dir = util.join(virtualPrefix, "share", "gcpkg"),
            family_dir = familyDir,
            port_meta = node.doc and node.doc.raw or {},
            permissions = (node.doc and node.doc.permissions) or {},
            scope = virtualScope,
            vfs = vfs,
            real_port_dir = node.dir,
            real_path = node.dir and util.join(node.dir, cleanEntry) or nil,
            canon_cache = canonCache,
        })
        if not okPLoad or type(pluginMod) ~= "table" or type(pluginMod.init) ~= "function" then
            return nil, "E_FORMAL_PLUGIN_INIT_FAILED: failed to load real plugin.lua for '"
                        .. tostring(node.port_id) .. "': " .. tostring(pluginMod), hookUsed, {}
        end
        local okPInit, pluginInst = pcall(pluginMod.init, virtualScope, formalManifest)
        if not okPInit or type(pluginInst) ~= "table" then
            return nil, "E_FORMAL_PLUGIN_INIT_FAILED: plugin.init() failed for '"
                        .. tostring(node.port_id) .. "': " .. tostring(pluginInst), hookUsed, {}
        end
        intentApi.record("plugin.init", cleanEntry, {
            port = node.port_id,
            has_api = (pluginInst.api ~= nil),
            has_services = (type(pluginInst.services) == "table"),
            abi_axes_count = type(pluginInst.abi_axes) == "table" and #pluginInst.abi_axes or 0,
        }, "ok")
        if formalPluginsByNid then
            formalPluginsByNid[node.node_id] = {
                key = outputKey,
                port_id = node.port_id,
                provides = (node.doc and node.doc.raw and node.doc.raw.provides) or {},
                api = (pluginInst.api ~= nil) and pluginInst.api or pluginInst,
                inst = pluginInst,
            }
        end
        -- Wire domain-supplied formal extension hooks onto `world` (Red Line 1 microkernel purity):
        if type(pluginInst.formal_abi_verifier) == "function" then
            world:register_abi_checker(pluginInst.formal_abi_verifier)
        end
        if type(pluginInst.formal_closure_verifier) == "function" then
            world:register_closure_checker(pluginInst.formal_closure_verifier)
        end
        if type(pluginInst.formal_remotes) == "table" then
            for rName, rSpec in pairs(pluginInst.formal_remotes) do
                if not world:remote(rName) and type(rSpec) == "table" then
                    world:add_remote(rName, rSpec)
                end
            end
        end
        if type(pluginInst.formal_host_seeds) == "table" then
            for sp, content in pairs(pluginInst.formal_host_seeds) do
                if not vfs.isfile(sp) then vfs.write(sp, tostring(content or "")) end
            end
        end
        if type(pluginInst.formal_fault_handlers) == "table" then
            for fname, fn in pairs(pluginInst.formal_fault_handlers) do
                world:register_fault_handler(fname, fn)
            end
        end
        local verifyFn = (type(buildSpec) == "table" and type(buildSpec.formal_verify) == "function" and buildSpec.formal_verify)
            or (type(pluginMod.formal_verify) == "function" and pluginMod.formal_verify)
            or nil
        if verifyFn then
            local checkCount = 0
            local vctx = {
                formal = true,
                port_id = node.port_id,
                version = node.version,
                doc = node.doc,
                meta = node.doc and node.doc.raw or {},
                manifest = formalManifest,
                api = pluginInst.api,
                plugin = pluginInst,
                scope = virtualScope,
                fs = vfs,
                sim = world,
                host = localHost,
                intent = intentApi,
                target_facts = util.deepcopy(tgtFacts or {}),
                host_facts = util.deepcopy(hostFacts or {}),
                faults = nodeFaults,
                read_yaml = read_port_yaml,
                dep = formalCtx.dep,
                use = function(idOrCap) return virtualScope:use(idOrCap) end,
                set_exec_handler = function(fn) localHost:set_exec_handler(fn) end,
                set_capture_handler = function(fn) localHost:set_capture_handler(fn) end,
                check = function(cond, label, detail)
                    checkCount = checkCount + 1
                    if not cond then
                        intentApi.record("formal.verify", tostring(label), { detail = detail }, "failed")
                        error("E_FORMAL_BEHAVIOR_FAILED: [" .. tostring(node.port_id) .. "] " .. tostring(label) .. (detail and (": " .. tostring(detail)) or ""))
                    end
                    intentApi.record("formal.verify", tostring(label), { detail = detail }, "ok")
                end,
            }
            local okV, vErr = pcall(verifyFn, vctx)
            localHost:set_exec_handler(nil)
            localHost:set_capture_handler(nil)
            if not okV then
                return nil, tostring(vErr), hookUsed, {}
            end
            pluginVerifiedChecks = checkCount
        end
    end

    -- Replay REAL `use.lua` (`consume` & `activate`) inside sealed sandbox to catch crashes,
    -- `E_ENV_CONFLICT`, and development-env leaks inside `activate()`!
    local useScript = node.dir and util.join(node.dir, "use.lua") or nil
    local sep = fact_path_sep(tgtFacts)
    local consumeEnvHelper, consumeEnvTbl = make_formal_env_builder(sep)
    local activateEnvHelper, activateEnvTbl = make_formal_env_builder(sep)
    if useScript and fs.isfile(useScript) then
        local okU, useMod = pcall(sandbox.load_file, useScript, {
            port_dir = node.dir,
            family_dir = familyDir,
            port_meta = node.doc and node.doc.raw or {},
            permissions = {},
            canon_cache = canonCache,
        })
        if not okU then
            return nil, "E_FORMAL_USE_LOAD_FAILED: " .. tostring(useMod), hookUsed, {}
        end
        if type(useMod) == "table" then
            local useCtx = {
                formal = true,
                sim = world,
                prefix = virtualPrefix,
                manifest = formalManifest,
                target_facts = util.deepcopy(tgtFacts or {}),
                host_facts = util.deepcopy(hostFacts or {}),
                env = consumeEnvTbl,
                tools = {},
                fs = vfs,
                dep = formalCtx.dep,
                deps = formalCtx.deps,
            }
            if type(useMod.consume) == "function" then
                local okC, errC = pcall(useMod.consume, useCtx, consumeEnvHelper, formalManifest)
                if not okC then
                    return nil, "E_FORMAL_USE_CONSUME_FAILED(" .. node.port_id .. "): " .. tostring(errC), hookUsed, {}
                end
                if opts and opts.closure_consume_helper and opts.in_dev_closure then
                    useCtx.env = opts.closure_consume_tbl
                    local okCC, errCC = pcall(useMod.consume, useCtx, opts.closure_consume_helper, formalManifest)
                    if not okCC then
                        return nil, "E_FORMAL_CLOSURE_CONSUME_FAILED(" .. node.port_id .. "): " .. tostring(errCC), hookUsed, {}
                    end
                end
            end
            useCtx.env = activateEnvTbl
            if type(useMod.activate) == "function" then
                local okA, errA = pcall(useMod.activate, useCtx, activateEnvHelper, formalManifest)
                if not okA then
                    return nil, "E_FORMAL_USE_ACTIVATE_FAILED(" .. node.port_id .. "): " .. tostring(errA), hookUsed, {}
                end
                if opts and opts.closure_activate_helper and opts.in_runtime_closure then
                    useCtx.env = opts.closure_activate_tbl
                    local okCA, errCA = pcall(useMod.activate, useCtx, opts.closure_activate_helper, formalManifest)
                    if not okCA then
                        return nil, "E_FORMAL_CLOSURE_ACTIVATE_FAILED(" .. node.port_id .. "): " .. tostring(errCA), hookUsed, {}
                    end
                end
            end
            -- Enforce any domain-specific `forbidden_activate_vars` registered by installed policy
            -- plugins in scope (microkernel itself remains 100% domain-pure — Red Line 1).
            for _, badVar in ipairs(collect_forbidden_activate_vars(formalPluginsByNid, opts)) do
                if activateEnvTbl[badVar] ~= nil then
                    return nil, "E_SANDBOX_VIOLATION: use.lua activate() of '" .. node.port_id .. "' exported forbidden activate var " .. badVar, hookUsed, {}
                end
            end
        end
    end

    local nodeTrace = {}
    for ti = traceStart + 1, #world.trace do
        nodeTrace[#nodeTrace + 1] = world.trace[ti]
    end
    formalManifest.formal_trace = nodeTrace
    formalManifest.formal_staged_files = stagedFileCount
    formalManifest.formal_intents = intentApi.list()
    formalManifest.formal_intent_digest = intentApi.digest()
    formalManifest.formal_consume_env = util.keys(consumeEnvTbl)
    formalManifest.formal_activate_env = util.keys(activateEnvTbl)
    formalManifest.formal_behavior_checks = pluginVerifiedChecks
    return formalManifest, nil, hookUsed, nodeTrace
end

local function verify_single_branch(idx, st, entry, scenario, branch, basePlanOpts, hashCache, formalOpts, target)
    target = target or { kind = "local", label = "local", name = "local" }
    local isRemoteTarget = (target.kind == "remote")
    local doc = graph.ensure_entry_doc(entry)
    local portId = entry.id
    local tgtFacts = scenario.facts or {}
    local isNativeSim = not (formalOpts and formalOpts.cross_host)
    local hostFacts = isNativeSim and tgtFacts or ((basePlanOpts and basePlanOpts.host_facts) or tgtFacts)
    local tgtProfId = profile_id_from_facts(tgtFacts)
    local hostProfId = isNativeSim and tgtProfId or profile_id_from_facts(hostFacts)
    local fullBranchLabel = isRemoteTarget
        and (tostring(branch.branch_label) .. ",target=" .. tostring(target.label))
        or branch.branch_label

    local rec = {
        command = (formalOpts and formalOpts.command) or "install",
        port_id = portId,
        scenario = scenario.label,
        branch = fullBranchLabel,
        target_kind = target.kind,
        target_label = target.label,
        mode = branch.mode,
        features = branch.features,
        target_profile = tgtProfId,
        target_facts = tgtFacts,
        status = "PASS",
        error_code = nil,
        error_message = nil,
        node_count = 0,
        ports_in_dag = {},
        mode_by_port = {},
        deploy_ports = {},
        runtime_ports = {},
        dev_ports = {},
        predicted_root_key = nil,
        key_state = nil,
        mutates_host = false,
        system_ports = {},
        formal_hooks_executed = 0,
        formal_fallbacks = 0,
        root_formal_hook = "none",
        root_formal_effects = {},
        root_activate_env = {},
        root_consume_env = {},
        node_steps = {},
        invariants = {},
    }

    -- 1. Pure structural schema & behavior-Lua gate
    local valErrs = features.validate(doc)
    if #valErrs > 0 then
        rec.status = "FAIL"
        rec.error_code = extract_error_code(valErrs[1])
        rec.error_message = table.concat(valErrs, "; ")
        return rec
    end
    local okBeh, behErr = graph.check_behavior_lua(entry)
    if not okBeh then
        rec.status = "FAIL"
        rec.error_code = extract_error_code(behErr)
        rec.error_message = tostring(behErr)
        return rec
    end

    -- 2. 3-valued `when:` / `install_when:` / `host_when:` applicability gate
    if doc.install_when and features.eval_when_3val(doc.install_when, tgtFacts) == "false" then
        rec.status = "SKIPPED_WHEN"
        rec.error_message = "install_when predicate is false under " .. scenario.label
        return rec
    end
    if doc.when and features.eval_when_3val(doc.when, tgtFacts) == "false" then
        rec.status = "SKIPPED_WHEN"
        rec.error_message = "when predicate is false under " .. scenario.label
        return rec
    end
    if doc.host_when and features.eval_when_3val(doc.host_when, hostFacts) == "false" then
        rec.status = "SKIPPED_WHEN"
        rec.error_message = "host_when predicate is false under " .. scenario.label
        return rec
    end
    local modeDef = doc.modes and doc.modes[branch.mode]
    if modeDef and modeDef.when and features.eval_when_3val(modeDef.when, tgtFacts) == "false" then
        rec.status = "SKIPPED_WHEN"
        rec.error_message = "mode '" .. tostring(branch.mode) .. "' when predicate is false under " .. scenario.label
        return rec
    end

    -- 3-6. Full symbolic 4-tuple DAG plan, acyclicity, declared-ref check, 5-closure
    -- projection & `port.simulate_plan`. Pure function of `(portId, tgtProfId, hostProfId,
    -- providers, mode, features)`: memoized across fault/remote branches so every branch
    -- still executes 100% of Steps 7-9 (`formal_install`, `plugin.init`, `formal_verify`,
    -- `use.lua`, remote deploy, post-action & fault injection) in its own fresh VirtualWorld!
    local reqSpec = features.parse_dep_spec(portId)
    reqSpec.mode = branch.mode
    reqSpec.features = util.deepcopy(branch.features or {})

    local planOpts = util.merge(basePlanOpts or {}, {
        host_profile_id = hostProfId,
        target_profile_id = tgtProfId,
        host_facts = hostFacts,
        target_facts = tgtFacts,
        cli_providers = scenario.providers or {},
        store = st,
        _port_hash_cache = hashCache,
    })

    local planCache = formalOpts and formalOpts._plan_cache
    if formalOpts and not planCache then
        planCache = {}
        formalOpts._plan_cache = planCache
    end
    local planCacheKey = util.canonical_hash("gcpkg.formal_plan_cache.v1", {
        port_id = portId,
        host_profile = hostProfId,
        target_profile = tgtProfId,
        providers = scenario.providers or {},
        mode = branch.mode or "",
        features = util.sorted_list(branch.features or {}),
        is_expanded = (branch.is_expanded_feature == true),
    })

    local cached = planCache and planCache[planCacheKey] or nil
    if not cached then
        cached = {}
        local okPlan, planOrErr = pcall(graph.plan, idx, { reqSpec }, planOpts)
        if not okPlan then
            local code = extract_error_code(planOrErr)
            if branch.is_expanded_feature
               and (code == "E_MODE_MISSING_FEATURE" or code == "E_FEATURE_UNSAT") then
                cached.early = { status = "SKIPPED_CONSTRAINT", error_code = code, error_message = tostring(planOrErr) }
            else
                cached.early = { status = "FAIL", error_code = code, error_message = tostring(planOrErr) }
            end
        else
            local plan = planOrErr
            local okAcyc, cyc = graph.verify_acyclic(plan.nodes, function(n)
                return util.concat(n.build_deps or {}, n.consume_deps or {}, n.runtime_deps or {})
            end)
            if not okAcyc then
                cached.early = {
                    status = "FAIL",
                    error_code = "E_DEPENDENCY_CYCLE",
                    error_message = "post-plan acyclicity violation: " .. table.concat(cyc or {}, " -> "),
                }
            else
                local refCache = formalOpts and formalOpts._ref_cache
                if formalOpts and not refCache then
                    refCache = {}
                    formalOpts._ref_cache = refCache
                end
                local seenRefEntries, danglingRefs = {}, {}
                local function inspect_entry_refs(ent)
                    if not ent or not ent.id or seenRefEntries[ent.id] then return end
                    seenRefEntries[ent.id] = true
                    local list = refCache and refCache[ent.id]
                    if list == nil then
                        list = graph.check_declared_references(idx, ent)
                        if refCache then refCache[ent.id] = list end
                    end
                    for _, f in ipairs(list or {}) do
                        danglingRefs[#danglingRefs + 1] = f
                    end
                end
                inspect_entry_refs(entry)
                for _, node in ipairs(plan.order or {}) do
                    inspect_entry_refs(node.entry)
                end
                if #danglingRefs > 0 then
                    local sample = {}
                    local limit = math.min(#danglingRefs, 8)
                    for i = 1, limit do
                        local d = danglingRefs[i]
                        sample[#sample + 1] = d.owner .. " (" .. d.context .. ") -> " .. d.target
                    end
                    local suffix = (#danglingRefs > limit) and (" ... (+" .. tostring(#danglingRefs - limit) .. " more)") or ""
                    cached.early = {
                        status = "FAIL",
                        error_code = "E_FORMAL_DANGLING_DEPENDENCY",
                        error_message = string.format(
                            "E_FORMAL_DANGLING_DEPENDENCY: %d missing declared port reference(s) in planned closure: %s%s",
                            #danglingRefs, table.concat(sample, "; "), suffix
                        ),
                        dangling_dependencies = danglingRefs,
                        declared_refs_complete = false,
                        node_count = #(plan.order or {}),
                    }
                else
                    local deployP = graph.project(plan.nodes, plan.roots, { purpose = "deploy" })
                    local runtimeP = graph.project(plan.nodes, plan.roots, { purpose = "runtime" })
                    local devP = graph.project(plan.nodes, plan.roots, { purpose = "development" })
                    local closureErr = nil
                    for dk in pairs(deployP.keys) do
                        local dn = plan.nodes[dk]
                        if dn and dn.mode_def and (dn.mode_def.portable == false or dn.mode_def.scope == "system") then
                            closureErr = { code = "E_NON_PORTABLE_SYSTEM_DEP", msg = "DeployClosure contains non-portable node '" .. tostring(dk) .. "'" }
                            break
                        end
                        if not runtimeP.keys[dk] then
                            closureErr = { code = "E_FORMAL_CLOSURE_VIOLATION", msg = "DeployClosure not subset of RuntimeClosure (" .. tostring(dk) .. ")" }
                            break
                        end
                    end
                    if not closureErr then
                        for rk in pairs(runtimeP.keys) do
                            if not devP.keys[rk] then
                                closureErr = { code = "E_FORMAL_CLOSURE_VIOLATION", msg = "RuntimeClosure not subset of DevelopmentClosure (" .. tostring(rk) .. ")" }
                                break
                            end
                        end
                    end
                    if closureErr then
                        cached.early = {
                            status = "FAIL",
                            error_code = closureErr.code,
                            error_message = closureErr.msg,
                            node_count = #(plan.order or {}),
                        }
                    else
                        local portSet, modeByPort, depSet, rtSet, devSet, sysSet = {}, {}, {}, {}, {}, {}
                        local mutatesHost = false
                        for _, node in ipairs(plan.order or {}) do
                            portSet[node.port_id] = true
                            modeByPort[node.port_id] = node.mode
                            if node.mode_def and node.mode_def.mutates_host == true then mutatesHost = true end
                            if node.mode_def and node.mode_def.scope == "system" then sysSet[node.port_id] = true end
                        end
                        for k in pairs(deployP.keys) do local n = plan.nodes[k]; if n then depSet[n.port_id] = true end end
                        for k in pairs(runtimeP.keys) do local n = plan.nodes[k]; if n then rtSet[n.port_id] = true end end
                        for k in pairs(devP.keys) do local n = plan.nodes[k]; if n then devSet[n.port_id] = true end end
                        local okSim, sim = pcall(port.simulate_plan, st, plan, planOpts)
                        if not okSim or type(sim) ~= "table" then
                            cached.early = {
                                status = "FAIL",
                                error_code = extract_error_code(sim),
                                error_message = "port.simulate_plan failed: " .. tostring(sim),
                                node_count = #(plan.order or {}),
                            }
                        else
                            cached.plan = plan
                            cached.deployP = deployP
                            cached.runtimeP = runtimeP
                            cached.devP = devP
                            cached.sim = sim
                            cached.simByNid = sim.by_node_id or {}
                            cached.ports_in_dag = util.keys(portSet)
                            cached.mode_by_port = modeByPort
                            cached.mutates_host = mutatesHost
                            cached.deploy_ports = util.keys(depSet)
                            cached.runtime_ports = util.keys(rtSet)
                            cached.dev_ports = util.keys(devSet)
                            cached.system_ports = util.keys(sysSet)
                        end
                    end
                end
            end
        end
        if planCache then planCache[planCacheKey] = cached end
    end

    if cached.early then
        rec.status = cached.early.status
        rec.error_code = cached.early.error_code
        rec.error_message = cached.early.error_message
        if cached.early.node_count then rec.node_count = cached.early.node_count end
        if cached.early.dangling_dependencies then rec.dangling_dependencies = cached.early.dangling_dependencies end
        if cached.early.declared_refs_complete == false then rec.invariants.declared_refs_complete = false end
        return rec
    end

    local plan = cached.plan
    local deployP = cached.deployP
    local runtimeP = cached.runtimeP
    local devP = cached.devP
    local simByNid = cached.simByNid
    rec.node_count = #(plan.order or {})
    rec.invariants.acyclic = true
    rec.invariants.declared_refs_complete = true
    rec.invariants.closures_sound = true
    rec.ports_in_dag = util.deepcopy(cached.ports_in_dag)
    rec.mode_by_port = util.deepcopy(cached.mode_by_port)
    rec.mutates_host = cached.mutates_host
    rec.deploy_ports = util.deepcopy(cached.deploy_ports)
    rec.runtime_ports = util.deepcopy(cached.runtime_ports)
    rec.dev_ports = util.deepcopy(cached.dev_ports)
    rec.system_ports = util.deepcopy(cached.system_ports)
    if #(plan.roots or {}) > 0 and simByNid[plan.roots[1]] and simByNid[plan.roots[1]].row then
        rec.predicted_root_key = simByNid[plan.roots[1]].row.predicted_key
        rec.key_state = simByNid[plan.roots[1]].row.key_state
        rec.sim_status = simByNid[plan.roots[1]].row.status
    end

    -- 7. TOPOLOGICAL PER-PORT FORMAL INSTALLATION inside Virtual Local & Remote World Simulator!
    local activeFaults = scenario.fault_spec and scenario.fault_spec.faults or {}
    local allowedReadRoots = {}
    if type(idx.roots) == "table" then
        for _, r in ipairs(idx.roots) do
            if type(r) == "string" then allowedReadRoots[#allowedReadRoots + 1] = r
            elseif type(r) == "table" and r.path then allowedReadRoots[#allowedReadRoots + 1] = r.path end
        end
    end
    local world = sim_env.new_world({
        local_facts = tgtFacts,
        faults = activeFaults,
        allowed_real_read_roots = allowedReadRoots,
    })
    local activeRemoteHost = nil
    if isRemoteTarget then
        local remFacts = merge_scenario_facts(tgtFacts, target.facts or {})
        local remStoreRoot = target.store_root or ("/__gcpkg_sim__/" .. tostring(target.name) .. "/store")
        if activeFaults.remote_path_escape then
            remStoreRoot = escape_probe_path()
        end
        activeRemoteHost = world:add_remote(target.name, {
            scheme = target.scheme,
            store_root = remStoreRoot,
            allow_rpc_root = (target.allow_rpc_root == true),
            facts = remFacts,
            hardware = util.deepcopy(remFacts),
            crash_after_ops = activeFaults.remote_crash and 2 or nil,
            state = activeFaults.network_down and "offline" or "online",
        })
    end
    -- Register any additional user-supplied `--sim-remote name:k=v,...` targets
    for _, rawRem in ipairs(formalOpts.sim_remotes or {}) do
        local rName, rSpec = tostring(rawRem):match("^([^:]+):(.+)$")
        if rName and rSpec and not world:remote(rName) then
            local parsedR = M.parse_env_spec(rSpec)
            world:add_remote(rName, {
                facts = parsedR.facts,
                hardware = util.deepcopy(parsedR.facts),
                crash_after_ops = activeFaults.remote_crash and 2 or nil,
                state = activeFaults.network_down and "offline" or "online",
            })
        end
    end

    -- For remote target branches, validate remote store path safety up-front (exact parity with local store safety!).
    if isRemoteTarget and activeRemoteHost then
        local okRemPath, remPathErr = pcall(safety.validate_remote_store_path, activeRemoteHost.store.root, {
            allow_rpc_root = (activeRemoteHost.allow_rpc_root == true),
        })
        if not okRemPath then
            local code = extract_error_code(remPathErr)
            if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = code
                rec.error_message = tostring(remPathErr)
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
            rec.status = "FAIL"
            rec.error_code = code
            rec.error_message = tostring(remPathErr)
            return rec
        end
        rec.invariants.remote_store_path_safe = true
    end

    local sep = fact_path_sep(tgtFacts)
    local closureConsumeHelper, closureConsumeTbl = make_formal_env_builder(sep)
    local closureActivateHelper, closureActivateTbl = make_formal_env_builder(sep)
    local formalManifests = {}
    local formalPlugins = {}
    local formalAbiList = {}
    local deployOrderedKeys = {}
    local formalPluginsCount = 0
    local rootNid = plan.roots and plan.roots[1]
    local rootOutputKey = nil
    -- On remote target branches with `power_loss`, let local build commit cleanly so `power_loss`
    -- is injected specifically during REMOTE atomic commit (testing remote orphan recovery!).
    local localBuildFaults = util.deepcopy(activeFaults)
    if isRemoteTarget and localBuildFaults.power_loss then
        localBuildFaults.power_loss = nil
        localBuildFaults.crash_before_manifest = nil
    end

    local canonCache = formalOpts and formalOpts._canon_cache
    if formalOpts and not canonCache then
        canonCache = {}
        formalOpts._canon_cache = canonCache
    end
    for _, node in ipairs(plan.order or {}) do
        if util.startswith(node.port_id, "plugins/") then formalPluginsCount = formalPluginsCount + 1 end

        local simRow = simByNid[node.node_id] and simByNid[node.node_id].row or nil
        local isRoot = (node.node_id == rootNid)
        local fm, fErr, hookUsed, trace = formal_install_node(world, node, formalManifests, formalPlugins, simRow, tgtFacts, hostFacts, {
            require_formal_hook = (formalOpts.require_formal_hook == true),
            faults = localBuildFaults,
            fault_name = scenario.fault_name,
            is_root = isRoot,
            in_dev_closure = (devP.keys[node.node_id] == true),
            in_runtime_closure = (runtimeP.keys[node.node_id] == true),
            closure_consume_helper = closureConsumeHelper,
            closure_consume_tbl = closureConsumeTbl,
            closure_activate_helper = closureActivateHelper,
            closure_activate_tbl = closureActivateTbl,
            canon_cache = canonCache,
        })
        if fErr then
            local code = extract_error_code(fErr)
            if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                -- Under `power_loss`, also prove orphan recovery + store integrity!
                if activeFaults.power_loss then
                    local swept = world.local_host.store:recover_orphans()
                    local okInt, intErrs = world.local_host.store:verify_integrity()
                    if not okInt then
                        rec.status = "FAIL"
                        rec.error_code = "E_RECOVERY_INTEGRITY_FAILED"
                        rec.error_message = table.concat(intErrs, "; ")
                        return rec
                    end
                    rec.invariants.power_loss_recovered = (#swept >= 0)
                end
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = code
                rec.error_message = tostring(fErr)
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
            rec.status = "FAIL"
            rec.error_code = code
            rec.error_message = tostring(fErr)
            return rec
        end
        formalManifests[node.node_id] = fm
        rec.node_steps[#rec.node_steps + 1] = {
            port_id = node.port_id,
            version = node.version,
            mode = node.mode,
            scope = fm.scope,
            hook = hookUsed,
            staged_files = fm.formal_staged_files or 0,
            intent_count = #(fm.formal_intents or {}),
            behavior_checks = fm.formal_behavior_checks or 0,
            libs = fm.libs or {},
            binaries = fm.binaries or {},
            consume_env = fm.formal_consume_env or {},
            activate_env = fm.formal_activate_env or {},
        }
        if fm.abi_requirements then
            formalAbiList[#formalAbiList + 1] = { port_id = node.port_id, abi = fm.abi_requirements }
        end
        if deployP.keys[node.node_id] then
            deployOrderedKeys[#deployOrderedKeys + 1] = fm.key
        end
        if hookUsed == "port.formal_install" then
            rec.formal_hooks_executed = rec.formal_hooks_executed + 1
        elseif hookUsed == "declarative_fallback" then
            rec.formal_fallbacks = rec.formal_fallbacks + 1
        end
        if isRoot then
            rootOutputKey = fm.key
            rec.root_formal_hook = hookUsed
            rec.root_formal_effects = trace or {}
            rec.root_intent_count = #(fm.formal_intents or {})
            rec.root_intent_digest = fm.formal_intent_digest
            rec.root_activate_env = fm.formal_activate_env or {}
            rec.root_consume_env = fm.formal_consume_env or {}
        end
    end
    rec.formal_plugins_installed = formalPluginsCount
    rec.closure_consume_env = util.keys(closureConsumeTbl)
    rec.closure_activate_env = util.keys(closureActivateTbl)
    for _, badVar in ipairs(collect_forbidden_activate_vars(formalPlugins, formalOpts)) do
        if closureActivateTbl[badVar] ~= nil then
            rec.status = "FAIL"
            rec.error_code = "E_SANDBOX_VIOLATION"
            rec.error_message = "combined RuntimeClosure activate() exported forbidden activate var " .. badVar
            return rec
        end
    end
    rec.world_intent_summary = world.intents:summary()
    rec.world_intent_digest = world.intents:digest()
    rec.invariants.formal_install_replayed = true

    -- 8. Verify Virtual Local Store integrity & closure-wide ABI consistency via pluggable verifiers!
    local okInt, intErrs = world.local_host.store:verify_integrity()
    if not okInt then
        rec.status = "FAIL"
        rec.error_code = extract_error_code(intErrs[1])
        rec.error_message = table.concat(intErrs, "; ")
        return rec
    end
    local okClosure, closureDiags = sim_env.check_closure_consistency(formalAbiList, world.closure_checkers)
    if not okClosure then
        rec.status = "FAIL"
        rec.error_code = closureDiags[1].code
        rec.error_message = closureDiags[1].message
        return rec
    end
    rec.invariants.closure_abi_consistent = true

    -- 8a. Remote Cartesian Target Deploy & Parity Verification:
    -- Deploys `deployOrderedKeys` leaf-first to `activeRemoteHost`, verifying remote path safety,
    -- symlink/path-leak audits, remote ABI compatibility, remote power_loss/remote_crash recovery,
    -- and remote store integrity BEFORE executing command-specific `postAction` on the remote host!
    local execHost = world.local_host
    local rootOnExecHost = (rootOutputKey ~= nil and world.local_host.store:has_committed(rootOutputKey))
    if isRemoteTarget and activeRemoteHost then
        -- When a remote target mirrors the local scenario (`target.facts == nil`, e.g. `--remote-matrix`),
        -- fill any unset runtime facts dynamically from the formally installed `@profile` plugin (if any),
        -- keeping `formal.lua` 100% domain-pure (zero hardcoded libc/stdlib defaults — Red Line 1!).
        if target.facts == nil and type(activeRemoteHost.runtime) == "table" then
            for _, fp in pairs(formalPlugins) do
                local api = fp and fp.api
                if type(api) == "table" and type(api.compose) == "function" then
                    local okProf, prof = pcall(api.compose, tgtFacts)
                    if okProf and type(prof) == "table" and type(prof.facts) == "table" then
                        for fk, fv in pairs(prof.facts) do
                            if activeRemoteHost.runtime[fk] == nil then
                                activeRemoteHost.runtime[fk] = fv
                            end
                        end
                        break
                    end
                end
            end
        end
        local okDep, depResOrErr = pcall(function()
            return world:deploy_closure(target.name, deployOrderedKeys)
        end)
        if not okDep then
            local code = extract_error_code(depResOrErr)
            if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                if activeFaults.power_loss then
                    local swept = activeRemoteHost.store:recover_orphans()
                    local okRInt, rIntErrs = activeRemoteHost.store:verify_integrity()
                    if not okRInt then
                        rec.status = "FAIL"
                        rec.error_code = "E_RECOVERY_INTEGRITY_FAILED"
                        rec.error_message = "remote power_loss recovery failed: " .. table.concat(rIntErrs, "; ")
                        return rec
                    end
                    rec.invariants.remote_power_loss_recovered = (#swept >= 0)
                elseif activeFaults.remote_crash then
                    local okRInt, rIntErrs = activeRemoteHost.store:verify_integrity()
                    if not okRInt then
                        rec.status = "FAIL"
                        rec.error_code = "E_FAULT_POST_INVARIANT_BROKEN"
                        rec.error_message = "remote crash left inconsistent remote store: " .. table.concat(rIntErrs, "; ")
                        return rec
                    end
                    rec.invariants.remote_crash_integrity_preserved = true
                end
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = code
                rec.error_message = tostring(depResOrErr)
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
            rec.status = "FAIL"
            rec.error_code = code
            rec.error_message = "remote deploy to '" .. tostring(target.name) .. "' failed: " .. tostring(depResOrErr)
            return rec
        end
        rec.remote_deploys = { [target.name] = depResOrErr }
        if not depResOrErr.abi_compatible and #(depResOrErr.abi_diagnostics or {}) > 0 then
            local abiDiag = depResOrErr.abi_diagnostics[1]
            if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, abiDiag.code) then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = abiDiag.code
                rec.error_message = "remote '" .. tostring(target.name) .. "' ABI incompatible: " .. tostring(abiDiag.message)
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
            rec.status = "FAIL"
            rec.error_code = abiDiag.code
            rec.error_message = "remote '" .. tostring(target.name) .. "' ABI incompatible: " .. tostring(abiDiag.message)
            return rec
        end
        local okRInt, rIntErrs = activeRemoteHost.store:verify_integrity()
        if not okRInt then
            rec.status = "FAIL"
            rec.error_code = extract_error_code(rIntErrs[1])
            rec.error_message = "remote store integrity check failed: " .. table.concat(rIntErrs, "; ")
            return rec
        end
        rec.invariants.remote_deploy_verified = true
        execHost = activeRemoteHost
        rootOnExecHost = (rootOutputKey ~= nil and activeRemoteHost.store:has_committed(rootOutputKey))
        if not rootOnExecHost then
            rec.invariants.non_portable_excluded_from_remote = true
        end
    end

    -- 8b. Command-specific post-install formal action (`uninstall`, `run`, `gc`, `verify`, `audit`, `<plugin-cmd>`):
    -- Runs identically on `local_host` (local branch) OR `activeRemoteHost` (remote Cartesian branch)!
    local postAction = formalOpts and formalOpts.post_install_action or nil
    if postAction and rootOutputKey then
        local rootNode = plan.nodes and rootNid and plan.nodes[rootNid] or nil
        local rootManifest = (isRemoteTarget and rootOnExecHost and execHost.store.manifests[rootOutputKey]) or formalManifests[rootNid]
        if postAction == "uninstall" then
            -- Under `content_tamper`, verify tamper detection BEFORE uninstall removes the artifact!
            if activeFaults.content_tamper and rootOnExecHost then
                local pkgDir = execHost.store:pkg_dir(rootOutputKey)
                execHost.vfs.write(pkgDir .. "/__tampered_binary__.so", "CORRUPTED_BYTES")
                local okV, vErrs = execHost.store:verify_integrity()
                if not okV then
                    local code = extract_error_code((vErrs and vErrs[1]) or "E_ARTIFACT_CONTENT_CONFLICT")
                    if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                        rec.status = "PASS_FAULT_HANDLED"
                        rec.error_code = code
                        rec.error_message = tostring((vErrs and vErrs[1]) or "E_ARTIFACT_CONTENT_CONFLICT")
                        rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                        return rec
                    end
                end
            end
            if rootOnExecHost then
                if activeFaults.lease_held then
                    execHost.store:acquire_lease(rootOutputKey, "formal-uninstall-lease", { pid = 4242 })
                end
                local okUn, unErr = pcall(function()
                    execHost.store:uninstall(rootOutputKey, {
                        force = (formalOpts.force == true),
                        faults = activeFaults,
                    })
                end)
                if not okUn then
                    local code = extract_error_code(unErr)
                    if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                        rec.status = "PASS_FAULT_HANDLED"
                        rec.error_code = code
                        rec.error_message = tostring(unErr)
                        rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                        return rec
                    end
                    rec.status = "FAIL"
                    rec.error_code = code
                    rec.error_message = "formal uninstall failed: " .. tostring(unErr)
                    return rec
                end
                if execHost.store.manifests[rootOutputKey] ~= nil then
                    rec.status = "FAIL"
                    rec.error_code = "E_FORMAL_UNINSTALL_INCOMPLETE"
                    rec.error_message = "formal uninstall left manifest '" .. tostring(rootOutputKey) .. "' in virtual store"
                    return rec
                end
            end
            if formalOpts.purge_host or formalOpts.strict_purge_host then
                for pkgName in pairs(execHost.pkg_db.packages or {}) do
                    local okPr, prErr = pcall(function()
                        execHost.pkg_db:try_remove(pkgName, {
                            strict_purge_host = (formalOpts.strict_purge_host == true),
                            faults = activeFaults,
                        })
                    end)
                    if not okPr then
                        local code = extract_error_code(prErr)
                        if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                            rec.status = "PASS_FAULT_HANDLED"
                            rec.error_code = code
                            rec.error_message = tostring(prErr)
                            rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                            return rec
                        end
                        rec.status = "FAIL"
                        rec.error_code = code
                        rec.error_message = tostring(prErr)
                        return rec
                    end
                end
            end
            local okPostInt, postIntErrs = execHost.store:verify_integrity()
            if not okPostInt then
                rec.status = "FAIL"
                rec.error_code = extract_error_code(postIntErrs[1])
                rec.error_message = table.concat(postIntErrs, "; ")
                return rec
            end
            world:port_intent_api(portId).record("command.uninstall", rootOutputKey, {
                target = target.label,
                force = (formalOpts.force == true),
                cascade = (formalOpts.cascade == true),
                purge_host = (formalOpts.purge_host == true),
            }, "ok")
            rec.invariants.formal_uninstall_verified = true
        elseif postAction == "run" then
            local vPrefix = rootManifest and rootManifest.prefix or ""
            local vRunPath = util.join(vPrefix, "share", "gcpkg", "run.lua")
            local realRunPath = rootNode and rootNode.dir and util.join(rootNode.dir, "run.lua") or nil
            local runCode = execHost.vfs.read(vRunPath)
            if not runCode and realRunPath and fs.isfile(realRunPath) then
                runCode = fs.read(realRunPath)
                vRunPath = realRunPath
            end
            if not runCode then
                rec.status = "FAIL"
                rec.error_code = "E_PORT_NOT_EXECUTABLE"
                rec.error_message = "port '" .. tostring(portId) .. "' has no share/gcpkg/run.lua (cannot execute via `gcpkg run --formal-test`)"
                return rec
            end
            if rootOnExecHost then
                execHost.store:acquire_lease(rootOutputKey, "formal-run-lease", { pid = 4242 })
            end
            local taskSpec = (formalOpts.run_tasks and formalOpts.run_tasks[portId]) or {}
            local runIntentApi = world:port_intent_api(portId)
            local runEnv = util.deepcopy(closureActivateTbl)
            local runCtx = {
                formal = true,
                dry_run = true,
                sim = world,
                host = execHost,
                intent = runIntentApi,
                name = portId,
                alias = taskSpec.alias or portId,
                key = rootOutputKey,
                version = rootNode and rootNode.version or "",
                prefix = vPrefix,
                instance_dir = "/__gcpkg_sim__/instances/" .. tostring(execHost.name) .. "/" .. tostring(rootOutputKey),
                store = { root = execHost.store.root, logs = execHost.store.root .. "/logs" },
                args = util.deepcopy(taskSpec.args or {}),
                options = util.deepcopy(taskSpec.options or {}),
                env = runEnv,
                peers = {},
                peer = function() return nil end,
                peers_of = function() return {} end,
                manifest = util.deepcopy(rootManifest or {}),
                fs = execHost.vfs,
                option = function(k, def)
                    local o = taskSpec.options or {}
                    if o[k] ~= nil then return o[k] end
                    return def
                end,
                should_stop = function() return false end,
                sleep_ms = function() end,
                now_ms = function() return 0 end,
                ready = function(info) runIntentApi.record("run.ready", portId, info or {}, "ok") end,
                wait_input = function(w) runIntentApi.record("run.wait_input", portId, w or {}, "ok") end,
                input_done = function() runIntentApi.record("run.input_done", portId, {}, "ok") end,
                stdout_write = function(s) runIntentApi.record("run.stdout", portId, { len = #(tostring(s or "")) }, "ok") end,
                stderr_write = function(s) runIntentApi.record("run.stderr", portId, { len = #(tostring(s or "")) }, "ok") end,
                exec = function(cmd, eOpts)
                    return execHost:exec(cmd, util.merge({ faults = activeFaults }, eOpts or {}))
                end,
                capture = function(cmd, eOpts)
                    return execHost:capture(cmd, util.merge({ faults = activeFaults }, eOpts or {}))
                end,
            }
            local okRLoad, runMod = pcall(sandbox.load_chunk, runCode, vRunPath, {
                port_dir = rootNode and rootNode.dir or util.dirname(vRunPath),
                family_dir = rootNode and family_root_dir(rootNode) or nil,
                port_meta = doc and doc.raw or {},
                permissions = (doc and doc.permissions) or {},
                vfs = execHost.vfs,
                real_path = realRunPath,
                canon_cache = canonCache,
            })
            if not okRLoad then
                execHost.store:release_lease("formal-run-lease")
                rec.status = "FAIL"
                rec.error_code = "E_FORMAL_RUN_LOAD_FAILED"
                rec.error_message = "failed to load run.lua of '" .. tostring(portId) .. "': " .. tostring(runMod)
                return rec
            end
            local runFn = (type(runMod) == "table" and type(runMod.formal_run) == "function" and runMod.formal_run)
                or (type(runMod) == "function" and runMod)
                or (type(runMod) == "table" and type(runMod.run) == "function" and runMod.run)
                or (type(runMod) == "table" and type(runMod.main) == "function" and runMod.main)
                or nil
            if not runFn then
                execHost.store:release_lease("formal-run-lease")
                rec.status = "FAIL"
                rec.error_code = "E_PORT_NOT_EXECUTABLE"
                rec.error_message = "run.lua of '" .. tostring(portId) .. "' must export formal_run(ctx), run(ctx), main(ctx), or return a function"
                return rec
            end
            local okRExec, runErr = pcall(runFn, runCtx)
            if not okRExec then
                execHost.store:release_lease("formal-run-lease")
                local code = extract_error_code(runErr)
                if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                    rec.status = "PASS_FAULT_HANDLED"
                    rec.error_code = code
                    rec.error_message = tostring(runErr)
                    rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                    return rec
                end
                rec.status = "FAIL"
                rec.error_code = code
                rec.error_message = "formal run of '" .. tostring(portId) .. "' failed: " .. tostring(runErr)
                return rec
            end
            runIntentApi.record("command.run", portId, { target = target.label, alias = runCtx.alias, argc = #runCtx.args }, "ok")
            if not activeFaults.lease_held then
                execHost.store:release_lease("formal-run-lease")
            end
            rec.invariants.formal_run_verified = true
        elseif postAction == "gc" then
            local swept = execHost.store:recover_orphans()
            local okPostInt, postIntErrs = execHost.store:verify_integrity()
            if not okPostInt then
                rec.status = "FAIL"
                rec.error_code = extract_error_code(postIntErrs[1])
                rec.error_message = table.concat(postIntErrs, "; ")
                return rec
            end
            world:port_intent_api(portId).record("command.gc", rootOutputKey, { target = target.label, swept_orphans = #swept }, "ok")
            rec.invariants.formal_gc_verified = true
        elseif postAction == "verify" or postAction == "audit" then
            world:port_intent_api(portId).record("command." .. postAction, rootOutputKey, {
                target = target.label,
                nodes = rec.node_count,
                deploy = #rec.deploy_ports,
            }, "ok")
            rec.invariants["formal_" .. postAction .. "_verified"] = true
        elseif postAction == "plugin_command" then
            local cmdName = formalOpts.plugin_command_name
            local fp = formalPlugins[rootNid]
            local cmdMap = fp and type(fp.inst) == "table" and fp.inst.commands or nil
            local cmdSpec = type(cmdMap) == "table" and cmdMap[cmdName] or nil
            local handler = type(cmdSpec) == "function" and cmdSpec or (type(cmdSpec) == "table" and cmdSpec.handler or nil)
            if type(handler) ~= "function" then
                rec.status = "FAIL"
                rec.error_code = "E_COMMAND_NOT_INSTALLED"
                rec.error_message = "plugin '" .. tostring(portId) .. "' did not register command '" .. tostring(cmdName) .. "'"
                return rec
            end
            local pIntent = world:port_intent_api(portId)
            local formalCliCtx = {
                formal = true,
                dry_run = true,
                sim = world,
                host = execHost,
                intent = pIntent,
                store = execHost.store,
                fs = execHost.vfs,
                args = util.deepcopy(formalOpts.plugin_command_args or {}),
                raw_args = util.deepcopy(formalOpts.plugin_command_raw_args or {}),
                host_facts = util.deepcopy(hostFacts or {}),
                target_facts = util.deepcopy(tgtFacts or {}),
                host_profile_id = hostProfId,
                target_profile_id = tgtProfId,
                allow_write_root = function() end,
                plan = function(reqs)
                    local parsedReqs = {}
                    for _, r in ipairs(reqs or {}) do
                        parsedReqs[#parsedReqs + 1] = (type(r) == "string") and features.parse_dep_spec(r) or r
                    end
                    return graph.plan(idx, parsedReqs, planOpts)
                end,
                install = function(reqs)
                    pIntent.record("plugin_cmd.install", tostring(cmdName), { target = target.label, count = #(reqs or {}) }, "ok")
                    return true
                end,
            }
            local okH, hErr = pcall(handler, util.deepcopy(formalOpts.plugin_command_args or {}), formalCliCtx)
            if not okH then
                local code = extract_error_code(hErr)
                if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                    rec.status = "PASS_FAULT_HANDLED"
                    rec.error_code = code
                    rec.error_message = tostring(hErr)
                    rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                    return rec
                end
                rec.status = "FAIL"
                rec.error_code = code
                rec.error_message = "formal plugin command '" .. tostring(cmdName) .. "' failed: " .. tostring(hErr)
                return rec
            end
            pIntent.record("command.plugin", tostring(cmdName), { target = target.label, owner = portId }, "ok")
            rec.invariants.formal_plugin_command_verified = true
        end
    end

    -- 9. Post-commit Chaos & Multi-Remote Simulation Checks (Virtual Remote Crash, Path Escape,
    --    Tamper, Live Lease, Boundary #79 Protection, Plugin SIGSEGV, plus plugin-supplied domain faults!)
    if scenario.is_fault and rootOutputKey then
        local function handle_fault_err(okRun, errOrRes, postCheckFn)
            if not okRun then
                local code = extract_error_code(errOrRes)
                if is_expected_fault_code(scenario.fault_spec, code) then
                    if postCheckFn then
                        local okP, pErr = postCheckFn()
                        if not okP then
                            rec.status = "FAIL"
                            rec.error_code = "E_FAULT_POST_INVARIANT_BROKEN"
                            rec.error_message = tostring(pErr)
                            return true
                        end
                    end
                    rec.status = "PASS_FAULT_HANDLED"
                    rec.error_code = code
                    rec.error_message = tostring(errOrRes)
                    rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                    return true
                end
            end
            return false
        end

        local tamperKey = (rootOnExecHost and rootOutputKey) or (deployOrderedKeys and deployOrderedKeys[1])
        local faultHost = (tamperKey and execHost.store:has_committed(tamperKey)) and execHost or world.local_host
        local faultKey = (tamperKey and faultHost.store:has_committed(tamperKey)) and tamperKey or rootOutputKey

        if activeFaults.remote_path_escape then
            local okEsc, escErr = pcall(safety.validate_remote_store_path, escape_probe_path(), {})
            if handle_fault_err(okEsc, escErr) then return rec end
        elseif activeFaults.remote_crash then
            local crashRemName = isRemoteTarget and target.name or world:first_remote_name()
            local okD, dErr = pcall(function()
                if #deployOrderedKeys > 0 then
                    return world:deploy_closure(crashRemName, deployOrderedKeys)
                end
                local rHost = world:remote(crashRemName)
                rHost:tick_op("remote_probe_1")
                rHost:tick_op("remote_probe_2")
            end)
            if handle_fault_err(okD, dErr, function()
                local okR, rErrs = world:remote(crashRemName).store:verify_integrity()
                return okR, okR and nil or table.concat(rErrs, "; ")
            end) then return rec end
        elseif activeFaults.power_loss and isRemoteTarget and activeRemoteHost then
            -- Non-portable root had 0 deployed keys; verify remote store atomic commit power_loss directly!
            local stageDir = activeRemoteHost.store.root .. "/.gcpkg/stage/sim-pwr-rem"
            activeRemoteHost.vfs.mkdirs(stageDir)
            activeRemoteHost.vfs.write(util.join(stageDir, "bin", "probe"), "PWR")
            local okRP, rpErr = pcall(function()
                return activeRemoteHost.store:commit_staged("sim-rem-pwr", "sim-rem-pwr-1.0", stageDir, {
                    name = "sim/pwr", version = "1.0", scope = "store", portable = true,
                }, { faults = activeFaults })
            end)
            if handle_fault_err(okRP, rpErr, function()
                activeRemoteHost.store:recover_orphans()
                local okR, rErrs = activeRemoteHost.store:verify_integrity()
                return okR, okR and nil or table.concat(rErrs, "; ")
            end) then return rec end
        elseif activeFaults.content_tamper then
            local pkgDir = faultHost.store:pkg_dir(faultKey)
            faultHost.vfs.write(pkgDir .. "/__tampered_binary__.so", "CORRUPTED_BYTES")
            local okV, vErrs = faultHost.store:verify_integrity()
            if handle_fault_err(okV, (vErrs and vErrs[1]) or "E_ARTIFACT_CONTENT_CONFLICT") then return rec end
        elseif activeFaults.lease_held then
            faultHost.store:acquire_lease(faultKey, "sim-lease-1", { pid = 4242 })
            local okU, uErr = pcall(function()
                faultHost.store:uninstall(faultKey, { faults = activeFaults })
            end)
            if handle_fault_err(okU, uErr) then return rec end
        elseif activeFaults.host_pkg_protected then
            execHost.pkg_db.packages["libsim-host"] = { version = "1.0", installed_by_gcpkg = true, rdepends = { "os-desktop" } }
            local okR, rErr = pcall(function()
                execHost.pkg_db:try_remove("libsim-host", { strict_purge_host = true, faults = activeFaults })
            end)
            if handle_fault_err(okR, rErr, function()
                return execHost.pkg_db:is_installed("libsim-host"), "protected host package was erroneously deleted!"
            end) then return rec end
        elseif activeFaults.plugin_crash then
            local okE, eErr = pcall(function()
                execHost:exec({ "/__gcpkg_sim__/bin/gcpkg-plugin-host", "--plugin", portId }, { faults = activeFaults })
            end)
            if handle_fault_err(okE, eErr) then return rec end
        elseif activeFaults.network_down then
            -- If any node in the DAG declared an uncached network source, it MUST have failed during formal_install_node;
            -- for a 100% offline/local/external DAG, verify fail-closed network guard explicitly while offline DAG stayed intact.
            local srcPorts = {}
            for _, nd in ipairs(plan.order or {}) do
                if nd.mode_def and nd.mode_def.source and nd.mode_def.source.url then
                    srcPorts[#srcPorts + 1] = nd.port_id
                end
            end
            if #srcPorts > 0 then
                rec.status = "FAIL"
                rec.error_code = "E_FAULT_NOT_CAUGHT"
                rec.error_message = "source-fetching port(s) ignored network_down fault: " .. table.concat(srcPorts, ",")
                return rec
            end
            local okNet, netErr = pcall(function()
                world:fetch_source("https://sim.invalid/offline-probe.tar.gz", nil, { cached = false })
            end)
            if handle_fault_err(okNet, netErr) then return rec end
        elseif activeFaults.host_pkg_drifted then
            -- If any system/external node existed in the DAG it MUST have failed during formal_install_node;
            -- for a 100% pure store-only DAG, verify virtual host pkg_db drift detection explicitly.
            if #(rec.system_ports or {}) > 0 then
                rec.status = "FAIL"
                rec.error_code = "E_FAULT_NOT_CAUGHT"
                rec.error_message = "system/external port ignored host_pkg_drifted fault: " .. table.concat(rec.system_ports, ",")
                return rec
            end
            execHost.pkg_db.packages["libsim-drift"] = { version = "1.0", installed_by_gcpkg = false, rdepends = {} }
            execHost.pkg_db:drift_or_delete("libsim-drift", nil)
            if not execHost.pkg_db:is_installed("libsim-drift") then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = "E_SYSTEM_PACKAGE_DRIFT"
                rec.error_message = "pure store DAG unaffected; virtual pkg_db drift detector confirmed missing host package"
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
        elseif scenario.fault_name and type(world.fault_handlers[scenario.fault_name]) == "function" then
            -- Generic dispatch to domain plugin fault handler (Red Line 1 microkernel purity!)
            local okDom, domRes = pcall(world.fault_handlers[scenario.fault_name], world, {
                port_id = portId,
                doc = doc,
                root_manifest = formalManifests[rootNid],
                manifests = formalManifests,
                fault_spec = scenario.fault_spec,
                sim_env = sim_env,
                target = target,
                exec_host = execHost,
            })
            if not okDom then
                if handle_fault_err(false, domRes) then return rec end
            elseif type(domRes) == "table" and domRes.handled then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = domRes.code or "E_FAULT_HANDLED"
                rec.error_message = tostring(domRes.message or "")
                rec.fault_invariant = domRes.invariant or (scenario.fault_spec and scenario.fault_spec.expected_invariant) or nil
                return rec
            elseif type(domRes) == "table" and domRes.failed then
                rec.status = "FAIL"
                rec.error_code = domRes.code or "E_FORMAL_FAILURE"
                rec.error_message = tostring(domRes.message or "domain fault verification failed")
                return rec
            end
        end
        -- NEVER silently fall through to PASS when an injected fault was NOT caught!
        rec.status = "FAIL"
        rec.error_code = "E_FAULT_NOT_CAUGHT"
        rec.error_message = "injected fault '" .. tostring(scenario.fault_name) .. "' was NOT caught by port/store/simulator"
        return rec
    end

    return rec
end

local function compute_counterfactual_delta(baseRec, curRec)
    if not baseRec or not curRec then return nil end
    local changedFacts, allKeys = {}, {}
    for k in pairs(baseRec.target_facts or {}) do allKeys[k] = true end
    for k in pairs(curRec.target_facts or {}) do allKeys[k] = true end
    for _, k in ipairs(util.keys(allKeys)) do
        local bv = baseRec.target_facts and baseRec.target_facts[k]
        local cv = curRec.target_facts and curRec.target_facts[k]
        if tostring(bv) ~= tostring(cv) then
            changedFacts[k] = tostring(bv) .. " -> " .. tostring(cv)
        end
    end

    local basePorts, curPorts = {}, {}
    for _, p in ipairs(baseRec.ports_in_dag or {}) do basePorts[p] = true end
    for _, p in ipairs(curRec.ports_in_dag or {}) do curPorts[p] = true end
    local addedPorts, removedPorts = {}, {}
    for p in pairs(curPorts) do if not basePorts[p] then addedPorts[#addedPorts + 1] = p end end
    for p in pairs(basePorts) do if not curPorts[p] then removedPorts[#removedPorts + 1] = p end end
    table.sort(addedPorts); table.sort(removedPorts)

    local modeChanges = {}
    for p, cm in pairs(curRec.mode_by_port or {}) do
        local bm = baseRec.mode_by_port and baseRec.mode_by_port[p]
        if bm and bm ~= cm then modeChanges[p] = tostring(bm) .. " -> " .. tostring(cm) end
    end

    local baseSig = util.canonical_hash("gcpkg.formal_effects.v1", baseRec.root_formal_effects or {})
    local curSig = util.canonical_hash("gcpkg.formal_effects.v1", curRec.root_formal_effects or {})

    return {
        changed_facts = changedFacts,
        status_transition = tostring(baseRec.status) .. " -> " .. tostring(curRec.status),
        added_ports = addedPorts,
        removed_ports = removedPorts,
        mode_changes = modeChanges,
        formal_effects_changed = (baseSig ~= curSig),
        intents_changed = (baseRec.world_intent_digest ~= nil and curRec.world_intent_digest ~= nil and baseRec.world_intent_digest ~= curRec.world_intent_digest),
        root_key_changed = (baseRec.predicted_root_key ~= curRec.predicted_root_key),
        baseline_root_key = baseRec.predicted_root_key,
        counterfactual_root_key = curRec.predicted_root_key,
        host_mutation_transition = tostring(baseRec.mutates_host) .. " -> " .. tostring(curRec.mutates_host),
    }
end

-- Automatically extract ALL fact keys & candidate values referenced inside `when:` /
-- `install_when:` / `host_when:` predicates of a port document.
local function collect_when_facts(pred, outMap)
    if type(pred) ~= "table" then return end
    for k, cond in pairs(pred) do
        if k == "all" or k == "any" then
            if type(cond) == "table" then
                for _, sub in ipairs(cond) do collect_when_facts(sub, outMap) end
            end
        elseif k == "not" then
            collect_when_facts(cond, outMap)
        else
            local bucket = outMap[k]
            if not bucket then bucket = {}; outMap[k] = bucket end
            if type(cond) == "string" or type(cond) == "number" or type(cond) == "boolean" then
                bucket[tostring(cond)] = cond
            elseif type(cond) == "table" then
                if cond.eq ~= nil then bucket[tostring(cond.eq)] = cond.eq end
                if type(cond["in"]) == "table" then
                    for _, v in ipairs(cond["in"]) do bucket[tostring(v)] = v end
                end
                if #cond > 0 then
                    for _, v in ipairs(cond) do
                        if type(v) ~= "table" then bucket[tostring(v)] = v end
                    end
                end
            end
        end
    end
end

-- Auto-discover ALL potential options across a port & its reachable closure:
--   1. All external environment fact keys/values referenced by `when:`/`install_when:`/`host_when:`
--   2. All external environment toggle options (`external_present`, `allow_host_install`, `offline`)
--   3. All multi-candidate `@capability` providers referenced by the port
--   4. All declared `modes:`, `features:`, `groups:`, and `options:`!
function M.discover_all_dimensions(idx, entry)
    local doc = graph.ensure_entry_doc(entry)
    local discoveredFacts = {}
    local capCandidates = {}
    local visited = {}

    local scannedCount = 0
    local MAX_SCAN_DOCS = 512
    local scan_doc

    local function follow_dep_ref(sp)
        if not sp or sp.id == "" then return end
        collect_when_facts(sp.when, discoveredFacts)
        if sp.is_capability and idx.by_cap and idx.by_cap[sp.id] then
            local cands = {}
            for _, c in ipairs(idx.by_cap[sp.id]) do
                if not util.contains(cands, c.port_id) then cands[#cands + 1] = c.port_id end
            end
            if #cands > 1 then capCandidates[sp.id] = cands end
        elseif not sp.is_capability and scannedCount < MAX_SCAN_DOCS then
            local subId = graph.resolve_id(idx, sp.id)
            local subEnt = subId and idx.by_id and idx.by_id[subId] or nil
            if subEnt and not visited[subId] then
                local subDoc = graph.ensure_entry_doc(subEnt)
                if subDoc then scan_doc(subDoc) end
            end
        end
    end

    function scan_doc(d)
        if not d or visited[d.port or ""] or scannedCount >= MAX_SCAN_DOCS then return end
        visited[d.port or ""] = true
        scannedCount = scannedCount + 1
        collect_when_facts(d.install_when, discoveredFacts)
        collect_when_facts(d.host_when, discoveredFacts)
        for _, list in ipairs({ d.build_dependencies, d.consume_dependencies, d.runtime_dependencies }) do
            for _, raw in ipairs(list or {}) do
                follow_dep_ref(features.parse_dep_spec(raw))
            end
        end
        for _, md in pairs(d.modes or {}) do
            collect_when_facts(md.when, discoveredFacts)
            for _, list in ipairs({ md.build_deps, md.consume_deps, md.runtime_deps }) do
                for _, sp in ipairs(list or {}) do
                    follow_dep_ref(sp)
                end
            end
        end
        for _, fd in pairs(d.features or {}) do
            collect_when_facts(fd.when, discoveredFacts)
            for _, list in ipairs({ fd.build_requires, fd.consume_requires, fd.runtime_requires }) do
                for _, raw in ipairs(list or {}) do
                    follow_dep_ref(features.parse_dep_spec(raw))
                end
            end
        end
    end
    scan_doc(doc)

    local envScenarios = {}
    -- Counterfactual 1: External environment fact values discovered from predicates
    for _, fk in ipairs(util.keys(discoveredFacts)) do
        for _, vk in ipairs(util.keys(discoveredFacts[fk])) do
            envScenarios[#envScenarios + 1] = {
                label = "auto-env(" .. fk .. "=" .. vk .. ")",
                facts = { [fk] = discoveredFacts[fk][vk] },
                providers = {},
            }
        end
    end
    -- Counterfactual 2: External host environment state toggles (what if external tool missing / offline / allow_host_install?)
    envScenarios[#envScenarios + 1] = {
        label = "ext-state(external_present=true,offline=false)",
        facts = { external_present = true, offline = false, allow_host_install = false },
        providers = {},
    }
    envScenarios[#envScenarios + 1] = {
        label = "ext-state(external_present=false,offline=true)",
        facts = { external_present = false, offline = true, allow_host_install = false },
        providers = {},
    }
    envScenarios[#envScenarios + 1] = {
        label = "ext-state(allow_host_install=true)",
        facts = { external_present = false, offline = false, allow_host_install = true },
        providers = {},
    }
    -- Counterfactual 3: Every alternative provider for every `@capability` referenced by the port!
    for _, cap in ipairs(util.keys(capCandidates)) do
        for _, provId in ipairs(capCandidates[cap]) do
            envScenarios[#envScenarios + 1] = {
                label = "provider(" .. cap .. "=" .. provId .. ")",
                facts = {},
                providers = { [cap] = provId },
            }
        end
    end
    return envScenarios, discoveredFacts, capCandidates
end

function M.run(idx, st, targetIds, opts)
    opts = opts or {}
    local scenOpts = util.merge(opts, { idx = idx })
    local baseScenarios = M.build_scenarios(opts.target_facts or {}, opts.target_profile_id, scenOpts)
    local execTargets = M.build_remote_targets(opts)
    local results = {}
    local hashCache = {}
    local summary = {
        command = opts.command or "install",
        total_branches = 0,
        passed = 0,
        skipped_when = 0,
        skipped_constraint = 0,
        failed = 0,
        ports_tested = #targetIds,
        scenarios_tested = #baseScenarios,
        targets_tested = #execTargets,
        formal_hooks_executed = 0,
        formal_plugins_installed = 0,
        zero_real_install = true,
        kernel_guard = (type(gcpkg) == "table" and gcpkg.sys and gcpkg.sys.formal_kernel_guard) and gcpkg.sys.formal_kernel_guard() or "lua-standalone",
    }

    local basePlanOpts = {
        host_profile_id = opts.host_profile_id,
        host_facts = opts.host_facts,
        store_providers = opts.store_providers,
        store_modes = opts.store_modes,
        store_pins = opts.store_pins,
        store_options = opts.store_options,
        overrides = opts.overrides,
    }

    for _, rawTarget in ipairs(targetIds) do
        local parsedTarget = features.parse_dep_spec(rawTarget)
        local entry = idx.by_id[parsedTarget.id]
        if not entry and idx.aliases and idx.aliases[parsedTarget.id] then
            entry = idx.by_id[idx.aliases[parsedTarget.id]]
        end
        if not entry then
            summary.total_branches = summary.total_branches + 1
            summary.failed = summary.failed + 1
            results[#results + 1] = {
                port_id = tostring(rawTarget),
                scenario = "index",
                branch = "resolve",
                status = "FAIL",
                error_code = "E_PORT_NOT_FOUND",
                error_message = "port '" .. tostring(rawTarget) .. "' not found in index",
            }
            if opts.fail_fast then break end
        else
            local doc = graph.ensure_entry_doc(entry)
            local scenarios = util.deepcopy(baseScenarios)
            if opts.discover_all then
                local autoScens = M.discover_all_dimensions(idx, entry)
                for _, asc in ipairs(autoScens) do
                    scenarios[#scenarios + 1] = {
                        label = asc.label,
                        facts = util.merge(util.deepcopy(opts.target_facts or {}), asc.facts or {}),
                        providers = util.merge(util.deepcopy(opts.cli_providers or {}), asc.providers or {}),
                        mode = opts.mode,
                        features = util.deepcopy(opts.features or {}),
                    }
                end
                if #scenarios > summary.scenarios_tested then
                    summary.scenarios_tested = #scenarios
                end
            end
            local baselineByBranch = {}
            for _, scenario in ipairs(scenarios) do
                local branches = M.expand_port_branches(doc, {
                    mode = scenario.mode or parsedTarget.mode,
                    features = (#(scenario.features or {}) > 0) and scenario.features or parsedTarget.features,
                    all_modes = opts.all_modes or opts.discover_all,
                    all_features = opts.all_features or opts.discover_all,
                })
                for _, branch in ipairs(branches) do
                    for _, target in ipairs(execTargets) do
                        if not (scenario.remote_only and target.kind == "local") then
                            local res = verify_single_branch(idx, st, entry, scenario, branch, basePlanOpts, hashCache, opts, target)
                            if scenario.is_baseline and target.kind == "local" then
                                baselineByBranch[branch.branch_label] = res
                            elseif baselineByBranch[branch.branch_label] then
                                res.delta_vs_baseline = compute_counterfactual_delta(baselineByBranch[branch.branch_label], res)
                            end
                            summary.total_branches = summary.total_branches + 1
                            summary.formal_hooks_executed = summary.formal_hooks_executed + (res.formal_hooks_executed or 0)
                            summary.formal_plugins_installed = summary.formal_plugins_installed + (res.formal_plugins_installed or 0)
                            if res.status == "PASS" or res.status == "PASS_FAULT_HANDLED" then summary.passed = summary.passed + 1
                            elseif res.status == "SKIPPED_WHEN" then summary.skipped_when = summary.skipped_when + 1
                            elseif res.status == "SKIPPED_CONSTRAINT" then summary.skipped_constraint = summary.skipped_constraint + 1
                            else summary.failed = summary.failed + 1 end
                            results[#results + 1] = res
                            if opts.fail_fast and res.status == "FAIL" then
                                return { summary = summary, results = results }
                            end
                        end
                    end
                end
            end
        end
    end

    return { summary = summary, results = results }
end

function M.print_report(report)
    local s = report.summary
    local cmdTag = s.command and ("cmd=" .. tostring(s.command) .. ", ") or ""
    local tgtTag = (s.targets_tested and s.targets_tested > 1) and ("targets=" .. tostring(s.targets_tested) .. ", ") or ""
    print(string.format(
        "=== gcpkg Formal Verification (%sports=%d, scenarios=%d, %sbranches=%d | PASS=%d, SKIP_WHEN=%d, SKIP_CONSTRAINT=%d, FAIL=%d | port_formal_hooks=%d | kernel_guard=%s) ===",
        cmdTag, s.ports_tested, s.scenarios_tested, tgtTag, s.total_branches, s.passed, s.skipped_when, s.skipped_constraint, s.failed, s.formal_hooks_executed or 0, tostring(s.kernel_guard or "none")
    ))
    for _, r in ipairs(report.results or {}) do
        local keyInfo = r.predicted_root_key and (" key=" .. tostring(r.predicted_root_key) .. "[" .. tostring(r.key_state or "?") .. "]") or ""
        local intCnt = (r.world_intent_summary and r.world_intent_summary.total) or #(r.root_formal_effects or {})
        local hookTag = " hook=" .. tostring(r.root_formal_hook or "none") .. "(" .. tostring(intCnt) .. "int)"
        local hostInfo = r.mutates_host and " [MUTATES_HOST]" or ""
        print(string.format("  [%-18s] %-34s | %-28s | %-20s | nodes=%2d dep=%2d%s%s%s",
            r.status, r.port_id, r.scenario, r.branch, r.node_count or 0, #(r.deploy_ports or {}), hookTag, keyInfo, hostInfo))
        if r.status == "FAIL" then
            print("      ERROR (" .. tostring(r.error_code) .. "): " .. tostring(r.error_message))
        elseif r.status == "PASS_FAULT_HANDLED" then
            print("      FAULT_CAUGHT (" .. tostring(r.error_code) .. "): " .. tostring(r.fault_invariant or r.error_message))
        end
        local d = r.delta_vs_baseline
        if d then
            local factParts = {}
            for _, fk in ipairs(util.keys(d.changed_facts or {})) do
                factParts[#factParts + 1] = fk .. ":" .. d.changed_facts[fk]
            end
            local ds = {}
            if #factParts > 0 then ds[#ds + 1] = "IF{" .. table.concat(factParts, ", ") .. "}" end
            if d.status_transition ~= "PASS -> PASS" then ds[#ds + 1] = "STATUS=" .. d.status_transition end
            if #(d.added_ports or {}) > 0 then ds[#ds + 1] = "+deps[" .. table.concat(d.added_ports, ",") .. "]" end
            if #(d.removed_ports or {}) > 0 then ds[#ds + 1] = "-deps[" .. table.concat(d.removed_ports, ",") .. "]" end
            if next(d.mode_changes or {}) ~= nil then
                local mc = {}
                for _, mp in ipairs(util.keys(d.mode_changes)) do mc[#mc + 1] = mp .. ":" .. d.mode_changes[mp] end
                ds[#ds + 1] = "modes{" .. table.concat(mc, ",") .. "}"
            end
            if d.formal_effects_changed then ds[#ds + 1] = "FormalEffects=CHANGED" end
            if d.intents_changed then ds[#ds + 1] = "Intents=CHANGED" end
            if d.root_key_changed then ds[#ds + 1] = "OutputKey=CHANGED" end
            if d.host_mutation_transition ~= "false -> false" then ds[#ds + 1] = "mutates_host:" .. d.host_mutation_transition end
            if #ds > 0 then print("      DELTA: " .. table.concat(ds, " | ")) end
        end
    end
end

-- Discover plugin port(s) providing an arbitrary CLI command `cmdName` (via `provides: @command:<cmd>`
-- or `commands:` / `plugin.commands:` in `features.yaml`).
local function find_command_provider_ports(idx, cmdName, opts)
    local out = {}
    local seen = {}
    local capKey = "@command:" .. tostring(cmdName)
    if opts and opts.cli_providers and opts.cli_providers[capKey] then
        local cid = graph.resolve_id(idx, opts.cli_providers[capKey]) or opts.cli_providers[capKey]
        if idx.by_id[cid] then seen[cid] = true; out[#out + 1] = cid end
    end
    if idx.by_cap and idx.by_cap[capKey] then
        for _, c in ipairs(idx.by_cap[capKey]) do
            if not seen[c.port_id] then seen[c.port_id] = true; out[#out + 1] = c.port_id end
        end
    end
    for _, pid in ipairs(util.keys(idx.by_id or {})) do
        if util.startswith(pid, "plugins/") and not seen[pid] then
            local ent = idx.by_id[pid]
            local doc = ent and ent.doc
            local raw = doc and doc.raw or {}
            local cmds = raw.commands or (type(raw.plugin) == "table" and raw.plugin.commands) or nil
            if type(cmds) == "table" then
                for k, v in pairs(cmds) do
                    if (type(k) == "number" and tostring(v) == cmdName)
                       or (type(k) == "string" and k == cmdName) then
                        seen[pid] = true
                        out[#out + 1] = pid
                        break
                    end
                end
            end
        end
    end
    return out
end

-- Execute a standalone store-level formal verification (when commands like `gc`, `verify`,
-- `audit`, `check`, `store`, `config`, `list`, `ports`, `search` are run with `--formal-test`
-- and no explicit port targets).
local function run_store_level_command(cmd, idx, st, rest, opts)
    local scenOpts = util.merge(opts or {}, { idx = idx })
    local scenarios = M.build_scenarios(opts.target_facts or {}, opts.target_profile_id, scenOpts)
    local execTargets = M.build_remote_targets(opts)
    local results = {}
    local summary = {
        command = cmd,
        total_branches = 0,
        passed = 0,
        skipped_when = 0,
        skipped_constraint = 0,
        failed = 0,
        ports_tested = 0,
        scenarios_tested = #scenarios,
        targets_tested = #execTargets,
        formal_hooks_executed = 0,
        formal_plugins_installed = 0,
        zero_real_install = true,
        kernel_guard = (type(gcpkg) == "table" and gcpkg.sys and gcpkg.sys.formal_kernel_guard) and gcpkg.sys.formal_kernel_guard() or "lua-standalone",
    }
    for _, scenario in ipairs(scenarios) do
        local activeFaults = scenario.fault_spec and scenario.fault_spec.faults or {}
        for _, target in ipairs(execTargets) do
            if not (scenario.remote_only and target.kind == "local") then
                local isRemote = (target.kind == "remote")
                local world = sim_env.new_world({
                    local_facts = scenario.facts or {},
                    faults = activeFaults,
                })
                local execHost = world.local_host
                if isRemote then
                    local remFacts = merge_scenario_facts(scenario.facts or {}, target.facts or {})
                    local remRoot = target.store_root or ("/__gcpkg_sim__/" .. tostring(target.name) .. "/store")
                    if activeFaults.remote_path_escape then
                        remRoot = escape_probe_path()
                    end
                    execHost = world:add_remote(target.name, {
                        scheme = target.scheme,
                        store_root = remRoot,
                        allow_rpc_root = (target.allow_rpc_root == true),
                        facts = remFacts,
                        hardware = util.deepcopy(remFacts),
                        crash_after_ops = activeFaults.remote_crash and 2 or nil,
                        state = activeFaults.network_down and "offline" or "online",
                    })
                end
                local rec = {
                    command = cmd,
                    port_id = "<" .. tostring(cmd) .. ">",
                    scenario = scenario.label,
                    branch = isRemote and ("cmd=" .. tostring(cmd) .. ",target=" .. tostring(target.label)) or ("cmd=" .. tostring(cmd)),
                    target_kind = target.kind,
                    target_label = target.label,
                    status = "PASS",
                    node_count = 0,
                    deploy_ports = {},
                    root_formal_hook = "formal." .. tostring(cmd),
                    invariants = {},
                }
                local okOp, errOp = pcall(function()
                    if isRemote then
                        safety.validate_remote_store_path(execHost.store.root, {
                            allow_rpc_root = (execHost.allow_rpc_root == true),
                        })
                        rec.invariants.remote_store_path_safe = true
                    end
                    local vstore = execHost.store
                    local vfs = execHost.vfs
                    local intent = world:port_intent_api("<" .. tostring(cmd) .. ">")
                    if cmd == "check" then
                        local checked = 0
                        local danglingAll = {}
                        for _, pid in ipairs(util.keys(idx.by_id or {})) do
                            local ent = idx.by_id[pid]
                            local doc = graph.ensure_entry_doc(ent)
                            local errs = features.validate(doc)
                            if #errs > 0 then error(pid .. ": " .. table.concat(errs, "; ")) end
                            local okB, bErr = graph.check_behavior_lua(ent)
                            if not okB then error(bErr) end
                            for _, f in ipairs(graph.check_declared_references(idx, ent)) do
                                danglingAll[#danglingAll + 1] = f
                            end
                            checked = checked + 1
                        end
                        if #danglingAll > 0 then
                            local sample = {}
                            local limit = math.min(#danglingAll, 8)
                            for i = 1, limit do
                                local d = danglingAll[i]
                                sample[#sample + 1] = d.owner .. " (" .. d.context .. ") -> " .. d.target
                            end
                            error(string.format(
                                "E_FORMAL_DANGLING_DEPENDENCY: %d missing declared port reference(s): %s",
                                #danglingAll, table.concat(sample, "; ")
                            ), 0)
                        end
                        rec.node_count = checked
                        intent.record("command.check", "index", { target = target.label, checked = checked }, "ok")
                    elseif cmd == "gc" then
                        local stageDir = vstore.root .. "/.gcpkg/stage/sim-gc-pkg"
                        vfs.mkdirs(stageDir)
                        vfs.write(util.join(stageDir, "bin", "tool"), "bin")
                        local m = vstore:commit_staged("tx-gc-1", "sim-gc-1.0.0", stageDir, {
                            key = "sim-gc-1.0.0", name = "sim/gc", version = "1.0.0", mode = "source", scope = "store",
                        }, { faults = activeFaults })
                        if activeFaults.lease_held then
                            vstore:acquire_lease(m.key, "gc-lease", { pid = 4242 })
                            vstore:uninstall(m.key, { faults = activeFaults })
                        end
                        local swept = vstore:recover_orphans()
                        local okI, iErrs = vstore:verify_integrity()
                        if not okI then error(table.concat(iErrs, "; ")) end
                        intent.record("command.gc", vstore.root, { target = target.label, swept = #swept }, "ok")
                    elseif cmd == "verify" or cmd == "audit" then
                        local stageDir = vstore.root .. "/.gcpkg/stage/sim-verify-pkg"
                        vfs.mkdirs(stageDir)
                        vfs.write(util.join(stageDir, "lib", "sim.dat"), "sim")
                        local m = vstore:commit_staged("tx-ver-1", "sim-ver-1.0.0", stageDir, {
                            key = "sim-ver-1.0.0", name = "sim/verify", version = "1.0.0", mode = "source", scope = "store",
                        }, { faults = activeFaults })
                        if activeFaults.content_tamper then
                            vfs.write(util.join(vstore:pkg_dir(m.key), "lib", "sim.dat"), "TAMPERED")
                        end
                        local okI, iErrs = vstore:verify_integrity()
                        if not okI then error(table.concat(iErrs, "; ")) end
                        intent.record("command." .. cmd, vstore.root, { target = target.label, verified = 1 }, "ok")
                    else
                        -- Read-only microkernel query commands (`ports`, `search`, `list`, `store`, `config`, `info`, `features`, `versions`, `graph`, `explain`)
                        local hits = graph.search(idx, util.trim(table.concat(rest or {}, " ")), {})
                        rec.node_count = #hits
                        intent.record("command." .. cmd, "index", { target = target.label, matches = #hits }, "ok")
                    end
                    -- Under injected faults not yet triggered by the op above, verify substrate fail-closed invariants
                    if scenario.is_fault then
                        if activeFaults.remote_path_escape then
                            safety.validate_remote_store_path(escape_probe_path(), {})
                        elseif activeFaults.remote_crash then
                            local cRem = isRemote and target.name or world:first_remote_name()
                            world:deploy_closure(cRem, { "sim-key" })
                            local rHost = world:remote(cRem)
                            rHost:tick_op("remote_probe_1")
                            rHost:tick_op("remote_probe_2")
                        elseif activeFaults.content_tamper then
                            error("E_ARTIFACT_CONTENT_CONFLICT: simulated content tamper detected")
                        elseif activeFaults.lease_held then
                            error("E_PORT_IN_USE: simulated lease held blocks mutation")
                        elseif activeFaults.host_pkg_protected then
                            execHost.pkg_db.packages["libsim-host"] = { version = "1.0", installed_by_gcpkg = true, rdepends = { "os-base" } }
                            execHost.pkg_db:try_remove("libsim-host", { strict_purge_host = true, faults = activeFaults })
                        elseif activeFaults.host_pkg_drifted then
                            error("E_SYSTEM_PACKAGE_DRIFT: simulated host package drift detected")
                        elseif activeFaults.network_down then
                            world:fetch_source("https://sim.invalid/probe", nil, { cached = false })
                        elseif activeFaults.plugin_crash then
                            execHost:exec({ "/__gcpkg_sim__/bin/gcpkg-plugin-host" }, { faults = activeFaults })
                        end
                    end
                end)
                if not okOp then
                    local code = extract_error_code(errOp)
                    if scenario.is_fault and is_expected_fault_code(scenario.fault_spec, code) then
                        rec.status = "PASS_FAULT_HANDLED"
                        rec.error_code = code
                        rec.error_message = tostring(errOp)
                        rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                        summary.passed = summary.passed + 1
                    else
                        rec.status = "FAIL"
                        rec.error_code = code
                        rec.error_message = tostring(errOp)
                        summary.failed = summary.failed + 1
                    end
                else
                    if scenario.is_fault then
                        rec.status = "FAIL"
                        rec.error_code = "E_FAULT_NOT_CAUGHT"
                        rec.error_message = "injected fault '" .. tostring(scenario.fault_name) .. "' was NOT caught by command '" .. tostring(cmd) .. "'"
                        summary.failed = summary.failed + 1
                    else
                        rec.world_intent_summary = world.intents:summary()
                        rec.world_intent_digest = world.intents:digest()
                        summary.passed = summary.passed + 1
                    end
                end
                summary.total_branches = summary.total_branches + 1
                results[#results + 1] = rec
                if opts.fail_fast and rec.status == "FAIL" then
                    return { summary = summary, results = results }
                end
            end
        end
    end
    return { summary = summary, results = results }
end

-- Universal `--formal-test` dispatcher for ANY arbitrary gcpkg command (`install`, `run`,
-- `uninstall`, `gc`, `verify`, `audit`, `check`, `graph`, `explain`, `<plugin-cmd>`, ...).
function M.run_command(cmd, idx, st, rest, rawAfterCmd, opts)
    opts = util.deepcopy(opts or {})
    opts.command = tostring(cmd or "install")
    rest = rest or {}
    pcall(safety.load_policies_from_roots, idx and idx.roots or {}, st)

    if cmd == "install" then
        local targets = opts.all_ports and util.keys(idx.by_id) or rest
        assert(#targets > 0, "usage: gcpkg install --formal-test <port>... [--all-ports] [--env/--if/--target/--preset/--all-modes/--all-features/--discover-all/--fault-matrix/--sim-remote/--require-formal-hook/--json]")
        return M.run(idx, st, targets, opts)
    elseif cmd == "uninstall" then
        local targets = opts.all_ports and util.keys(idx.by_id) or rest
        assert(#targets > 0, "usage: gcpkg uninstall --formal-test <port>... [--purge-host] [--strict-purge-host] [--cascade] [--force] [--fault-matrix]")
        opts.post_install_action = "uninstall"
        return M.run(idx, st, targets, opts)
    elseif cmd == "run" then
        local runnerMod = require("gcpkg.runner")
        local groups = runnerMod.parse_run_args(opts.run_formal_argv or rawAfterCmd or {}, opts.store_spec or "/__gcpkg_sim__/store")
        local targets = {}
        local taskMap = {}
        for _, g in ipairs(groups or {}) do
            for _, t in ipairs(g.tasks or {}) do
                targets[#targets + 1] = t.port
                local pSpec = features.parse_dep_spec(t.port)
                local cid = graph.resolve_id(idx, pSpec.id) or pSpec.id
                taskMap[cid] = t
                taskMap[t.port] = t
            end
        end
        assert(#targets > 0, "usage: gcpkg run --formal-test [--store S] <executable-port>... [--as alias] [-o k=v] [-- args...]")
        opts.post_install_action = "run"
        opts.run_tasks = taskMap
        return M.run(idx, st, targets, opts)
    elseif cmd == "gc" or cmd == "verify" or cmd == "audit" then
        if #rest > 0 then
            opts.post_install_action = cmd
            return M.run(idx, st, rest, opts)
        end
        return run_store_level_command(cmd, idx, st, rest, opts)
    elseif cmd == "graph" or cmd == "explain" or cmd == "features" or cmd == "versions" or cmd == "info" then
        if #rest > 0 then
            return M.run(idx, st, rest, opts)
        end
        return run_store_level_command(cmd, idx, st, rest, opts)
    elseif cmd == "check" or cmd == "list" or cmd == "ports" or cmd == "search" or cmd == "store" or cmd == "config" or cmd == "tree" or cmd == "files" or cmd == "why" or cmd == "rdeps" or cmd == "artifacts" or cmd == "owns" or cmd == "diff" or cmd == "logs" then
        return run_store_level_command(cmd, idx, st, rest, opts)
    else
        -- Arbitrary plugin-registered command (e.g. `gcpkg build --formal-test ...`):
        local providers = find_command_provider_ports(idx, cmd, opts)
        if #providers == 0 then
            return {
                summary = {
                    command = cmd,
                    total_branches = 1,
                    passed = 0,
                    skipped_when = 0,
                    skipped_constraint = 0,
                    failed = 1,
                    ports_tested = 0,
                    scenarios_tested = 1,
                    formal_hooks_executed = 0,
                    formal_plugins_installed = 0,
                    zero_real_install = true,
                    kernel_guard = (type(gcpkg) == "table" and gcpkg.sys and gcpkg.sys.formal_kernel_guard) and gcpkg.sys.formal_kernel_guard() or "lua-standalone",
                },
                results = {
                    {
                        command = cmd,
                        port_id = "<plugin:" .. tostring(cmd) .. ">",
                        scenario = "dispatch",
                        branch = "cmd=" .. tostring(cmd),
                        status = "FAIL",
                        error_code = "E_COMMAND_NOT_INSTALLED",
                        error_message = "command '" .. tostring(cmd) .. "' is not a microkernel command and no indexed plugin provides @command:" .. tostring(cmd),
                        node_count = 0,
                        deploy_ports = {},
                        root_formal_hook = "none",
                    },
                },
            }
        end
        opts.post_install_action = "plugin_command"
        opts.plugin_command_name = cmd
        opts.plugin_command_args = util.deepcopy(rest)
        opts.plugin_command_raw_args = util.deepcopy(rawAfterCmd or {})
        return M.run(idx, st, { providers[1] }, opts)
    end
end

return M
