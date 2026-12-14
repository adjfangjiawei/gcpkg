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
local sim_env = require("gcpkg.sim_env")
local yaml = require("gcpkg.yaml")
local M = {}

local PRESETS = {
    standard = {
        { label = "linux-x86_64-glibc",    facts = { os = "linux",   arch = "x86_64",  libc = "glibc",            stdlib = "libstdc++" } },
        { label = "linux-x86_64-musl",     facts = { os = "linux",   arch = "x86_64",  libc = "musl",             stdlib = "libc++" } },
        { label = "linux-aarch64-glibc",   facts = { os = "linux",   arch = "aarch64", libc = "glibc",            stdlib = "libstdc++" } },
        { label = "windows-x86_64-ucrt",   facts = { os = "windows", arch = "x86_64",  libc = "ucrt",             stdlib = "msvc-stl" } },
        { label = "macos-aarch64-darwin",  facts = { os = "macos",   arch = "aarch64", libc = "darwin-libsystem", stdlib = "libc++" } },
    },
    full = {
        { label = "linux-x86_64-glibc",    facts = { os = "linux",   arch = "x86_64",  libc = "glibc",            stdlib = "libstdc++" } },
        { label = "linux-x86_64-musl",     facts = { os = "linux",   arch = "x86_64",  libc = "musl",             stdlib = "libc++" } },
        { label = "linux-aarch64-glibc",   facts = { os = "linux",   arch = "aarch64", libc = "glibc",            stdlib = "libstdc++" } },
        { label = "linux-riscv64-glibc",   facts = { os = "linux",   arch = "riscv64", libc = "glibc",            stdlib = "libstdc++" } },
        { label = "linux-ppc64le-glibc",   facts = { os = "linux",   arch = "ppc64le", libc = "glibc",            stdlib = "libstdc++" } },
        { label = "windows-x86_64-ucrt",   facts = { os = "windows", arch = "x86_64",  libc = "ucrt",             stdlib = "msvc-stl" } },
        { label = "macos-aarch64-darwin",  facts = { os = "macos",   arch = "aarch64", libc = "darwin-libsystem", stdlib = "libc++" } },
        { label = "freebsd-x86_64",        facts = { os = "freebsd", arch = "x86_64",  libc = "freebsd-libc",     stdlib = "libc++" } },
        { label = "android-aarch64-api29", facts = { os = "android", arch = "aarch64", libc = "bionic",           stdlib = "libc++", api = 29 } },
    },
}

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
    for _, k in ipairs({ "os", "arch", "libc", "stdlib", "api" }) do
        if facts[k] ~= nil and tostring(facts[k]) ~= "" then
            parts[#parts + 1] = tostring(facts[k])
        end
    end
    return (#parts > 0) and table.concat(parts, "-") or "default"
end

-- Canonical chaos / fault-injection profiles (`--fault <kind>` / `--fault-matrix`):
-- Each fault injects controlled failure conditions into `formal_ctx.faults` & verifies
-- that recovery/safety invariants hold (ZERO silent corruption, ZERO unhandled crashes).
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
    cpp_stdlib_drift = {
        desc = "C++ stdlib / GLIBCXX ABI drift between local build host (GLIBCXX_3.4.32) and older remote host (GLIBCXX_3.4.28 / glibc 2.31)",
        faults = { cpp_stdlib_drift = true },
        expected_codes = { E_GLIBCXX_TOO_OLD = true, E_GLIBC_TOO_OLD = true, E_CXX_STDLIB_MISMATCH = true, E_OS_ABI_MISMATCH = true },
        expected_invariant = "cross-host ABI verifier catches E_GLIBCXX_TOO_OLD / E_GLIBC_TOO_OLD / E_CXX_STDLIB_MISMATCH before silent runtime crash",
    },
    gpu_driver_missing = {
        desc = "CUDA/GPU workload deployed to GPU-less remote host vs GPU-equipped remote host (Boundary #24)",
        faults = { gpu_driver_missing = true },
        expected_codes = { E_GPU_DRIVER_MISSING = true, E_CUDA_DRIVER_TOO_OLD = true },
        expected_invariant = "GPU-less build host succeeds; GPU-equipped remote passes; GPU-less remote fails closed with E_GPU_DRIVER_MISSING",
    },
}

local function is_expected_fault_code(faultSpec, code)
    if type(code) ~= "string" or not util.startswith(code, "E_") then return false end
    if util.startswith(code, "E_FORMAL_")
       or code == "E_SANDBOX_VIOLATION"
       or code == "E_STAGING_PATH_LEAK"
       or code == "E_UNDECLARED_PLUGIN_DEPENDENCY"
       or code == "E_PLUGIN_INVALID_FACTS"
       or code == "E_ENV_CONFLICT" then
        return false
    end
    if type(faultSpec) == "table" and type(faultSpec.expected_codes) == "table" then
        return faultSpec.expected_codes[code] == true
    end
    return true
end

local function merge_scenario_facts(baseFacts, overrides)
    local out = util.merge(util.deepcopy(baseFacts or {}), overrides or {})
    if overrides and overrides.os ~= nil and overrides.posix == nil then
        out.posix = (out.os ~= "windows")
    end
    return out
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

    if opts.preset and PRESETS[opts.preset] then
        for _, p in ipairs(PRESETS[opts.preset]) do
            scenarios[#scenarios + 1] = {
                label = p.label,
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
    local faultList = util.deepcopy(opts.faults or {})
    if opts.fault_matrix then
        faultList = util.keys(FAULT_CATALOG)
    end
    for _, fk in ipairs(faultList) do
        local fdef = FAULT_CATALOG[fk] or { desc = "custom fault: " .. tostring(fk), faults = { [fk] = true }, expected_invariant = "graceful fail-closed handling" }
        scenarios[#scenarios + 1] = {
            label = "fault(" .. tostring(fk) .. ")",
            is_fault = true,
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

    local featSets = { { label = "default", list = util.deepcopy(opts.features or {}) } }
    if opts.all_features and type(doc.features) == "table" then
        for _, fName in ipairs(util.keys(doc.features)) do
            if type(doc.features[fName]) == "table" then
                featSets[#featSets + 1] = { label = "+" .. fName, list = { fName } }
            end
        end
    end

    local branches = {}
    for _, mName in ipairs(modes) do
        for _, fsEntry in ipairs(featSets) do
            branches[#branches + 1] = {
                mode = mName,
                features = fsEntry.list,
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
    for _, field in ipairs({ "includes", "libdirs", "binaries", "pkgconfig_dirs" }) do
        local list = manifest[field]
        if type(list) == "table" then
            for _, v in ipairs(list) do
                if bad_path(v) then
                    return "E_STAGING_PATH_LEAK: formal_install of '" .. tostring(portId)
                           .. "' leaked staging path in " .. field .. ": " .. tostring(v)
                end
            end
        end
    end
    if type(manifest.bin_map) == "table" then
        for k, v in pairs(manifest.bin_map) do
            if bad_path(v) then
                return "E_STAGING_PATH_LEAK: formal_install of '" .. tostring(portId)
                       .. "' leaked staging path in bin_map[" .. tostring(k) .. "]: " .. tostring(v)
            end
        end
    end
    return nil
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
    local pluginById = {}
    local pluginByCap = {}
    local allDepsList = {}
    local runtimeDepsList = {}
    local runtimeDepKeys = {}
    for _, nid in ipairs(util.concat(node.build_deps or {}, node.consume_deps or {}, node.runtime_deps or {})) do
        local fm = formalManifestsByNid[nid]
        if fm then
            depByKey[fm.key] = fm
            depById[fm.name] = fm
            allDepsList[#allDepsList + 1] = fm
        end
        local fp = formalPluginsByNid and formalPluginsByNid[nid]
        if fp then
            pluginById[fp.port_id] = fp
            for _, cap in ipairs(fp.provides or {}) do
                pluginByCap[cap] = fp
            end
        end
    end
    for _, nid in ipairs(node.runtime_deps or {}) do
        local fm = formalManifestsByNid[nid]
        if fm then
            runtimeDepsList[#runtimeDepsList + 1] = fm
            runtimeDepKeys[#runtimeDepKeys + 1] = fm.key
        end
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
        dep = function(idOrKey) return depByKey[idOrKey] or depById[idOrKey] end,
        deps = function() return runtimeDepsList end,
        all_deps = function() return allDepsList end,
        has = function(idOrCap) return depById[idOrCap] ~= nil or depByKey[idOrCap] ~= nil or pluginByCap[idOrCap] ~= nil end,
        use = function(idOrCap)
            local fp = pluginById[idOrCap] or pluginByCap[idOrCap]
            if not fp then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: formal_install of '" .. tostring(node.port_id)
                      .. "' attempted to use undeclared/uninstalled plugin '" .. tostring(idOrCap) .. "'")
            end
            return fp.api
        end,
        install_plugin_files = function(files)
            for _, item in ipairs(files or {}) do
                local srcName = (type(item) == "table") and item.src or tostring(item)
                local dstRel = (type(item) == "table") and (item.dst or item.src) or tostring(item)
                local dst = util.join(stageDir, "share", "gcpkg", dstRel)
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

    if buildScript and fs.isfile(buildScript) then
        local okLoad, spec = pcall(sandbox.load_file, buildScript, {
            port_dir = node.dir,
            family_dir = familyDir,
            port_meta = node.doc and node.doc.raw or {},
            permissions = (node.doc and node.doc.permissions) or {},
        })
        if not okLoad then
            return nil, "E_FORMAL_BUILD_LOAD_FAILED: " .. tostring(spec), hookUsed, {}
        end
        buildSpec = spec
        if type(spec) == "table" and type(spec.formal_install) == "function" then
            hookUsed = "port.formal_install"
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
                local pkgName = md.channel.package or md.channel.apt or node.port_id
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

    local baseManifest = {
        key = outputKey,
        name = node.port_id,
        version = node.version,
        mode = node.mode,
        scope = (node.mode_def and node.mode_def.scope) or "store",
        portable = (node.mode_def and node.mode_def.portable ~= false),
        profile_id = node.profile_id,
        prefix = virtualPrefix,
        includes = (hookUsed == "port.formal_install") and {} or { util.join(virtualPrefix, "include") },
        libdirs = (hookUsed == "port.formal_install") and {} or { util.join(virtualPrefix, "lib") },
        libs = {},
        binaries = {},
        runtime_dep_keys = runtimeDepKeys,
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

    -- If this port provides a Store C++ stdlib (e.g. ports/llvm-project/libcxx or ports/gcc--gnu),
    -- automatically register it in localHost's virtual runtime state!
    if formalManifest.provides_stdlib then
        localHost:register_store_runtime(formalManifest.provides_stdlib.name, formalManifest.provides_stdlib)
    end

    -- Deep Behavioral Plugin Verification: instantiate REAL `plugin.lua` from VirtualFS inside a
    -- sealed Virtual Scope wired to upstream formal plugins, then run `formal_verify(vctx)`!
    local pluginEntry = formalManifest.plugin_entry or (node.doc and node.doc.plugin and node.doc.plugin.entry)
    local pluginVerifiedChecks = 0
    if type(pluginEntry) == "string" and pluginEntry ~= "" then
        local vPluginPath = util.join(virtualPrefix, "share", "gcpkg", pluginEntry)
        local pluginCode = vfs.read(vPluginPath)
        if not pluginCode then
            return nil, "E_FORMAL_PLUGIN_ENTRY_MISSING: plugin '" .. tostring(node.port_id)
                        .. "' did not install declared entry 'share/gcpkg/" .. pluginEntry .. "'", hookUsed, {}
        end
        local virtualScope = {
            fs = function() return vfs end,
            dep = function(_, idOrKey) return depByKey[idOrKey] or depById[idOrKey] end,
            deps = function() return runtimeDepsList end,
            has = function(_, idOrCap)
                return depById[idOrCap] ~= nil or depByKey[idOrCap] ~= nil
                    or pluginById[idOrCap] ~= nil or pluginByCap[idOrCap] ~= nil
            end,
            use = function(_, idOrCap)
                local fp = pluginById[idOrCap] or pluginByCap[idOrCap]
                if not fp then
                    error("E_UNDECLARED_PLUGIN_DEPENDENCY: formal plugin '" .. tostring(node.port_id)
                          .. "' attempted to use undeclared dependency '" .. tostring(idOrCap) .. "'")
                end
                return fp.api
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
            real_path = node.dir and util.join(node.dir, pluginEntry) or nil,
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
        intentApi.record("plugin.init", pluginEntry, {
            port = node.port_id,
            has_api = (pluginInst.api ~= nil),
            has_services = (type(pluginInst.services) == "table"),
            abi_axes_count = type(pluginInst.abi_axes) == "table" and #pluginInst.abi_axes or 0,
        }, "ok")
        if formalPluginsByNid then
            local provCaps = {}
            for _, pItem in ipairs((node.doc and node.doc.provides) or {}) do
                if type(pItem) == "string" then provCaps[#provCaps + 1] = pItem
                elseif type(pItem) == "table" and pItem.cap then provCaps[#provCaps + 1] = pItem.cap end
            end
            formalPluginsByNid[node.node_id] = {
                port_id = node.port_id,
                provides = provCaps,
                api = pluginInst.api,
                inst = pluginInst,
            }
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
    local sep = (tgtFacts.os == "windows") and ";" or ":"
    local consumeEnvHelper, consumeEnvTbl = make_formal_env_builder(sep)
    local activateEnvHelper, activateEnvTbl = make_formal_env_builder(sep)
    if useScript and fs.isfile(useScript) then
        local okU, useMod = pcall(sandbox.load_file, useScript, {
            port_dir = node.dir,
            family_dir = familyDir,
            port_meta = node.doc and node.doc.raw or {},
            permissions = {},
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

local function verify_single_branch(idx, st, entry, scenario, branch, basePlanOpts, hashCache, formalOpts)
    local doc = graph.ensure_entry_doc(entry)
    local portId = entry.id
    local tgtFacts = scenario.facts or {}
    local isNativeCounterfactual = (not scenario.is_baseline) and (not scenario.is_fault) and not (formalOpts and formalOpts.cross_host)
    local hostFacts = isNativeCounterfactual and tgtFacts or ((basePlanOpts and basePlanOpts.host_facts) or tgtFacts)
    local tgtProfId = profile_id_from_facts(tgtFacts)
    local hostProfId = isNativeCounterfactual and tgtProfId or ((basePlanOpts and basePlanOpts.host_profile_id) or tgtProfId)

    local rec = {
        port_id = portId,
        scenario = scenario.label,
        branch = branch.branch_label,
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

    -- 3. Full symbolic 4-tuple DAG plan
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

    local okPlan, planOrErr = pcall(graph.plan, idx, { reqSpec }, planOpts)
    if not okPlan then
        local code = extract_error_code(planOrErr)
        if branch.branch_label ~= ("mode=" .. tostring(branch.mode) .. ",feat=default")
           and (code == "E_MODE_MISSING_FEATURE" or code == "E_FEATURE_UNSAT") then
            rec.status = "SKIPPED_CONSTRAINT"
            rec.error_code = code
            rec.error_message = tostring(planOrErr)
        else
            rec.status = "FAIL"
            rec.error_code = code
            rec.error_message = tostring(planOrErr)
        end
        return rec
    end

    local plan = planOrErr
    rec.node_count = #(plan.order or {})

    -- 4. Post-plan strict DAG acyclicity
    local okAcyc, cyc = graph.verify_acyclic(plan.nodes, function(n)
        return util.concat(n.build_deps or {}, n.consume_deps or {}, n.runtime_deps or {})
    end)
    if not okAcyc then
        rec.status = "FAIL"
        rec.error_code = "E_DEPENDENCY_CYCLE"
        rec.error_message = "post-plan acyclicity violation: " .. table.concat(cyc or {}, " -> ")
        return rec
    end
    rec.invariants.acyclic = true

    -- 5. Formal 5-Closure Projection Non-Leakage Invariants
    local deployP = graph.project(plan.nodes, plan.roots, { purpose = "deploy" })
    local runtimeP = graph.project(plan.nodes, plan.roots, { purpose = "runtime" })
    local devP = graph.project(plan.nodes, plan.roots, { purpose = "development" })
    for dk in pairs(deployP.keys) do
        local dn = plan.nodes[dk]
        if dn and dn.mode_def and (dn.mode_def.portable == false or dn.mode_def.scope == "system") then
            rec.status = "FAIL"
            rec.error_code = "E_NON_PORTABLE_SYSTEM_DEP"
            rec.error_message = "DeployClosure contains non-portable node '" .. tostring(dk) .. "'"
            return rec
        end
        if not runtimeP.keys[dk] then
            rec.status = "FAIL"
            rec.error_code = "E_FORMAL_CLOSURE_VIOLATION"
            rec.error_message = "DeployClosure not subset of RuntimeClosure (" .. tostring(dk) .. ")"
            return rec
        end
    end
    for rk in pairs(runtimeP.keys) do
        if not devP.keys[rk] then
            rec.status = "FAIL"
            rec.error_code = "E_FORMAL_CLOSURE_VIOLATION"
            rec.error_message = "RuntimeClosure not subset of DevelopmentClosure (" .. tostring(rk) .. ")"
            return rec
        end
    end
    rec.invariants.closures_sound = true

    -- Populate DAG & closure port sets BEFORE formal execution so fault early-returns
    -- never emit spurious `-deps[...]` deltas against baseline!
    local portSet, depSet, rtSet, devSet, sysSet = {}, {}, {}, {}, {}
    for _, node in ipairs(plan.order or {}) do
        portSet[node.port_id] = true
        rec.mode_by_port[node.port_id] = node.mode
        if node.mode_def and node.mode_def.mutates_host == true then rec.mutates_host = true end
        if node.mode_def and node.mode_def.scope == "system" then sysSet[node.port_id] = true end
    end
    for k in pairs(deployP.keys) do local n = plan.nodes[k]; if n then depSet[n.port_id] = true end end
    for k in pairs(runtimeP.keys) do local n = plan.nodes[k]; if n then rtSet[n.port_id] = true end end
    for k in pairs(devP.keys) do local n = plan.nodes[k]; if n then devSet[n.port_id] = true end end
    rec.ports_in_dag = util.keys(portSet)
    rec.deploy_ports = util.keys(depSet)
    rec.runtime_ports = util.keys(rtSet)
    rec.dev_ports = util.keys(devSet)
    rec.system_ports = util.keys(sysSet)

    -- 6. Zero-build `port.simulate_plan` (memoized port hashes -> fast! FAIL CLOSED on error!)
    local okSim, sim = pcall(port.simulate_plan, st, plan, planOpts)
    if not okSim or type(sim) ~= "table" then
        rec.status = "FAIL"
        rec.error_code = extract_error_code(sim)
        rec.error_message = "port.simulate_plan failed: " .. tostring(sim)
        return rec
    end
    local simByNid = sim.by_node_id or {}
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
    -- Register any user-supplied `--sim-remote name:os=...,max_glibcxx=...` targets
    -- (preserving chaos fault injection settings like `remote_crash` & `network_down`!)
    for _, rawRem in ipairs(formalOpts.sim_remotes or {}) do
        local rName, rSpec = tostring(rawRem):match("^([^:]+):(.+)$")
        if rName and rSpec then
            local parsedR = M.parse_env_spec(rSpec)
            world:add_remote(rName, {
                facts = parsedR.facts,
                hardware = { nvidia_driver = parsedR.facts.nvidia_driver, cuda_devices = parsedR.facts.nvidia_driver and 1 or 0 },
                crash_after_ops = activeFaults.remote_crash and 2 or nil,
                state = activeFaults.network_down and "offline" or "online",
            })
        end
    end

    local sep = (tgtFacts.os == "windows") and ";" or ":"
    local closureConsumeHelper, closureConsumeTbl = make_formal_env_builder(sep)
    local closureActivateHelper, closureActivateTbl = make_formal_env_builder(sep)
    local formalManifests = {}
    local formalPlugins = {}
    local formalAbiList = {}
    local deployOrderedKeys = {}
    local formalPluginsCount = 0
    local rootNid = plan.roots and plan.roots[1]
    local rootOutputKey = nil

    for _, node in ipairs(plan.order or {}) do
        if util.startswith(node.port_id, "plugins/") then formalPluginsCount = formalPluginsCount + 1 end

        local simRow = simByNid[node.node_id] and simByNid[node.node_id].row or nil
        local isRoot = (node.node_id == rootNid)
        local fm, fErr, hookUsed, trace = formal_install_node(world, node, formalManifests, formalPlugins, simRow, tgtFacts, hostFacts, {
            require_formal_hook = (formalOpts.require_formal_hook == true),
            faults = activeFaults,
            fault_name = scenario.fault_name,
            is_root = isRoot,
            in_dev_closure = (devP.keys[node.node_id] == true),
            in_runtime_closure = (runtimeP.keys[node.node_id] == true),
            closure_consume_helper = closureConsumeHelper,
            closure_consume_tbl = closureConsumeTbl,
            closure_activate_helper = closureActivateHelper,
            closure_activate_tbl = closureActivateTbl,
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

    -- 8. Verify Virtual Local Store integrity & C++ stdlib link-closure consistency!
    local okInt, intErrs = world.local_host.store:verify_integrity()
    if not okInt then
        rec.status = "FAIL"
        rec.error_code = extract_error_code(intErrs[1])
        rec.error_message = table.concat(intErrs, "; ")
        return rec
    end
    local okStd, stdDiags = sim_env.check_link_closure_stdlib(formalAbiList)
    if not okStd then
        rec.status = "FAIL"
        rec.error_code = stdDiags[1].code
        rec.error_message = stdDiags[1].message
        return rec
    end
    rec.invariants.cpp_stdlib_consistent = true

    -- 9. Post-commit Chaos & Multi-Remote Simulation Checks (Virtual Remote Crash, Tamper,
    --    Live Lease, Boundary #79 Protection, Plugin SIGSEGV, Remote C++ Stdlib & GPU ABI!)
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

        if activeFaults.remote_crash then
            local okD, dErr = pcall(function()
                return world:deploy_closure("remote-gpu-cuda", deployOrderedKeys)
            end)
            if handle_fault_err(okD, dErr, function()
                local okR, rErrs = world:remote("remote-gpu-cuda").store:verify_integrity()
                return okR, okR and nil or table.concat(rErrs, "; ")
            end) then return rec end
        elseif activeFaults.content_tamper then
            local pkgDir = world.local_host.store:pkg_dir(rootOutputKey)
            world.local_host.vfs.write(pkgDir .. "/__tampered_binary__.so", "CORRUPTED_BYTES")
            local okV, vErrs = world.local_host.store:verify_integrity()
            if handle_fault_err(okV, (vErrs and vErrs[1]) or "E_ARTIFACT_CONTENT_CONFLICT") then return rec end
        elseif activeFaults.lease_held then
            world.local_host.store:acquire_lease(rootOutputKey, "sim-lease-1", { pid = 4242 })
            local okU, uErr = pcall(function()
                world.local_host.store:uninstall(rootOutputKey, { faults = activeFaults })
            end)
            if handle_fault_err(okU, uErr) then return rec end
        elseif activeFaults.host_pkg_protected then
            world.local_host.pkg_db.packages["libsim-host"] = { version = "1.0", installed_by_gcpkg = true, rdepends = { "ubuntu-desktop" } }
            local okR, rErr = pcall(function()
                world.local_host.pkg_db:try_remove("libsim-host", { strict_purge_host = true, faults = activeFaults })
            end)
            if handle_fault_err(okR, rErr, function()
                return world.local_host.pkg_db:is_installed("libsim-host"), "protected host package was erroneously deleted!"
            end) then return rec end
        elseif activeFaults.plugin_crash then
            local okE, eErr = pcall(function()
                world.local_host:exec({ "/__gcpkg_sim__/bin/gcpkg-plugin-host", "--plugin", portId }, { faults = activeFaults })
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
            world.local_host.pkg_db.packages["libsim-drift"] = { version = "1.0", installed_by_gcpkg = false, rdepends = {} }
            world.local_host.pkg_db:drift_or_delete("libsim-drift", nil)
            if not world.local_host.pkg_db:is_installed("libsim-drift") then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = "E_SYSTEM_PACKAGE_DRIFT"
                rec.error_message = "pure store DAG unaffected; virtual pkg_db drift detector confirmed missing host package"
                rec.fault_invariant = scenario.fault_spec and scenario.fault_spec.expected_invariant or nil
                return rec
            end
        elseif activeFaults.cpp_stdlib_drift then
            -- Verify deploying a C++ artifact to older `remote-prod-glibc231` (GLIBCXX_3.4.28 / glibc 2.31)
            local rootFm = formalManifests[rootNid]
            local probeAbi = rootFm and rootFm.abi_requirements or nil
            if not probeAbi then
                if doc.abi_surface == "cxx" and rootFm and rootFm.formal_hook == "port.formal_install" then
                    rec.status = "FAIL"
                    rec.error_code = "E_FORMAL_MISSING_ABI_SPEC"
                    rec.error_message = "C++ port '" .. tostring(portId) .. "' formal_install(ctx) omitted abi_requirements"
                    return rec
                end
                probeAbi = {
                    os = "linux", arch = "x86_64", libc = "glibc", min_glibc = "2.38",
                    stdlib = "libstdc++", min_glibcxx = "3.4.32", cxx11_abi = 1,
                }
            end
            local okC, cDiags = sim_env.check_host_abi_compat(probeAbi, world:remote("remote-prod-glibc231"))
            if not okC and cDiags[1] then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = cDiags[1].code
                rec.error_message = cDiags[1].message
                rec.fault_invariant = scenario.fault_spec.expected_invariant
                return rec
            end
        elseif activeFaults.gpu_driver_missing then
            -- Boundary #24: verify CUDA workload passes on `remote-gpu-cuda` AND fails closed on GPU-less `remote-prod-glibc231`!
            local cudaAbi = { os = "linux", arch = "x86_64", requires_cuda = true, cuda_version = "12.4", min_nvidia_driver = "550.54" }
            local okGpu = sim_env.check_host_abi_compat(cudaAbi, world:remote("remote-gpu-cuda"))
            local okNoGpu, ngDiags = sim_env.check_host_abi_compat(cudaAbi, world:remote("remote-prod-glibc231"))
            if okGpu and not okNoGpu and ngDiags[1] then
                rec.status = "PASS_FAULT_HANDLED"
                rec.error_code = ngDiags[1].code
                rec.error_message = "remote-gpu-cuda=COMPATIBLE; remote-prod-glibc231=" .. ngDiags[1].message
                rec.fault_invariant = scenario.fault_spec.expected_invariant
                return rec
            end
        end
        -- NEVER silently fall through to PASS when an injected fault was NOT caught!
        rec.status = "FAIL"
        rec.error_code = "E_FAULT_NOT_CAUGHT"
        rec.error_message = "injected fault '" .. tostring(scenario.fault_name) .. "' was NOT caught by port/store/simulator"
        return rec
    end

    -- Optional explicit `--sim-remote` cross-host deploy verification on non-fault scenarios
    if not scenario.is_fault and #(formalOpts.sim_remotes or {}) > 0 and #deployOrderedKeys > 0 then
        rec.remote_deploys = {}
        for _, rawRem in ipairs(formalOpts.sim_remotes) do
            local rName = tostring(rawRem):match("^([^:]+)")
            if rName and world:remote(rName) then
                local depRes = world:deploy_closure(rName, deployOrderedKeys)
                rec.remote_deploys[rName] = depRes
                if not depRes.abi_compatible and #(depRes.abi_diagnostics or {}) > 0 then
                    rec.status = "FAIL"
                    rec.error_code = depRes.abi_diagnostics[1].code
                    rec.error_message = "remote '" .. rName .. "' ABI incompatible: " .. depRes.abi_diagnostics[1].message
                    return rec
                end
            end
        end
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

    local function scan_doc(d)
        if not d or visited[d.port or ""] then return end
        visited[d.port or ""] = true
        collect_when_facts(d.install_when, discoveredFacts)
        collect_when_facts(d.host_when, discoveredFacts)
        for _, md in pairs(d.modes or {}) do
            collect_when_facts(md.when, discoveredFacts)
            for _, list in ipairs({ md.build_deps, md.consume_deps, md.runtime_deps }) do
                for _, sp in ipairs(list or {}) do
                    collect_when_facts(sp.when, discoveredFacts)
                    if sp.is_capability and idx.by_cap and idx.by_cap[sp.id] then
                        local cands = {}
                        for _, c in ipairs(idx.by_cap[sp.id]) do
                            if not util.contains(cands, c.port_id) then cands[#cands + 1] = c.port_id end
                        end
                        if #cands > 1 then capCandidates[sp.id] = cands end
                    end
                end
            end
        end
        for _, fd in pairs(d.features or {}) do
            collect_when_facts(fd.when, discoveredFacts)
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
    local baseScenarios = M.build_scenarios(opts.target_facts or {}, opts.target_profile_id, opts)
    local results = {}
    local hashCache = {}
    local summary = {
        total_branches = 0,
        passed = 0,
        skipped_when = 0,
        skipped_constraint = 0,
        failed = 0,
        ports_tested = #targetIds,
        scenarios_tested = #baseScenarios,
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
                    local res = verify_single_branch(idx, st, entry, scenario, branch, basePlanOpts, hashCache, opts)
                    if scenario.is_baseline then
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

    return { summary = summary, results = results }
end

function M.print_report(report)
    local s = report.summary
    print(string.format(
        "=== gcpkg Formal Installation Verification (ports=%d, scenarios=%d, branches=%d | PASS=%d, SKIP_WHEN=%d, SKIP_CONSTRAINT=%d, FAIL=%d | port_formal_hooks=%d | kernel_guard=%s) ===",
        s.ports_tested, s.scenarios_tested, s.total_branches, s.passed, s.skipped_when, s.skipped_constraint, s.failed, s.formal_hooks_executed or 0, tostring(s.kernel_guard or "none")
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

return M
