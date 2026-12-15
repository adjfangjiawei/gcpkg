-- gcpkg.runner -- 100% Store-Self-Contained Executable Port & Multi-Store Pipeline Runner.
--
-- Microkernel purity invariants:
--   - ZERO `--ports` dependency at run time: loads `<prefix>/share/gcpkg/run.lua` and
--     each runtime dependency's `<dep.prefix>/share/gcpkg/use.lua` directly from Store!
--   - Runtime closure contains ONLY `runtime_deps` (ZERO `build_deps` / compilers / CMake!).
--   - ZERO hardcoded business env vars (`SSL_CERT_FILE`, `FONTCONFIG_FILE`, `HOME`, etc.)
--     and ZERO passive YAML `exports_env:` magic! Every dependency actively configures the
--     runtime environment via its own `use.lua` `activate(ctx, env)` hook (Red Line 5 & #73/#76).
--   - Boundary #81: Continuous multi-port local & remote log capture (zero 64KB pipe deadlock),
--     nonce-protected control frames (`GCPKG_CTRL_V1`), log rotation, single-owner stdin focus
--     routing with non-blocking `stdin_write_queue`, `input_wait_queue`, focus exit handoff,
--     `kind="secret"` zero-log-write, and interactive `Ctrl+]` focus switching.
--   - Remote stores (`--store ssh://...` / `ws://...` / `adb://...`) delegate strictly via
--     installed `@store:<scheme>` provider (`E_STORE_PROTOCOL_NOT_INSTALLED` if missing).
--   - Writes active GC lease files (`<store>/.gcpkg/leases/<instance_id>.json`) for duration of run.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
local json = require("gcpkg.json")
local store = require("gcpkg.store")
local port = require("gcpkg.port")
local bus = require("gcpkg.bus")
local abi = require("gcpkg.abi")
local sandbox = require("gcpkg.sandbox")
local exec = require("gcpkg.exec")
local log = require("gcpkg.log")
local sys = gcpkg.sys
local M = {}

local MAX_PARTIAL_LINE = 65536
local MAX_STDIN_QUEUE = 1024 * 1024
local MAX_LOG_BUF_BYTES = 4 * 1024 * 1024

local function resolve_run_entry(manifest)
    local cands = {}
    if type(manifest.run_entry) == "string" and manifest.run_entry ~= "" then
        cands[#cands + 1] = util.isabs(manifest.run_entry) and manifest.run_entry
                            or util.join(manifest.prefix or "", manifest.run_entry)
    end
    cands[#cands + 1] = util.join(manifest.prefix or "", "share", "gcpkg", "run.lua")
    cands[#cands + 1] = util.join(manifest.prefix or "", "run.lua")
    for _, p in ipairs(cands) do
        if fs.isfile(p) then return p end
    end
    return nil
end

local function resolve_use_entry(manifest)
    local cands = {}
    if type(manifest.use_entry) == "string" and manifest.use_entry ~= "" then
        cands[#cands + 1] = util.isabs(manifest.use_entry) and manifest.use_entry
                            or util.join(manifest.prefix or "", manifest.use_entry)
    end
    cands[#cands + 1] = util.join(manifest.prefix or "", "share", "gcpkg", "use.lua")
    cands[#cands + 1] = util.join(manifest.prefix or "", "use.lua")
    for _, p in ipairs(cands) do
        if fs.isfile(p) then return p end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Control Plane Frame Protocol (§8.11 Contract 10 & §8.12 Model 5):
--   Dedicated isolated `pipe_ctrl` FD (preferred) or nonce-protected `GCPKG_CTRL_V1`.
--   Legacy un-nonced `GCPKG_READY_JSON` / `GCPKG_INPUT_WAIT` frames are removed!
-------------------------------------------------------------------------------
local function emit_ctrl(nonce, kind, payload)
    local enc = json.encode(payload or {})
    local n = (nonce and nonce ~= "") and nonce or "ctrl"
    local frame = "GCPKG_CTRL_V1 " .. n .. " " .. kind .. " " .. enc .. "\n"
    if exec.ctrl_has() then
        exec.ctrl_write(frame)
    else
        sys.stdout_write(frame)
    end
end

local function parse_ctrl_line(line, expectedNonce)
    local n, kind, j = line:match("^GCPKG_CTRL_V1%s+(%S+)%s+(%S+)%s+(.+)$")
    if not (n and kind and j) then
        return nil, nil
    end
    if expectedNonce and expectedNonce ~= "" and n ~= expectedNonce then
        return nil, nil
    end
    local ok, tbl = pcall(json.decode, j)
    if ok and type(tbl) == "table" then
        return kind, tbl
    end
    return nil, nil
end

local function make_runtime_env_helper(envTbl)
    local sep = (sys.os() == "windows") and ";" or ":"
    local owners = {}
    return function(k, v, policy, owner)
        k = tostring(k); v = tostring(v); policy = policy or "exclusive"
        local cur = envTbl[k]
        if policy == "replace_if_absent" then
            if cur == nil or cur == "" then envTbl[k] = v; owners[k] = owner end
        elseif policy == "append" then
            envTbl[k] = (cur and cur ~= "") and (cur .. sep .. v) or v
        elseif policy == "prepend" then
            envTbl[k] = (cur and cur ~= "") and (v .. sep .. cur) or v
        elseif policy == "merge_unique" then
            if not cur or cur == "" then
                envTbl[k] = v
            else
                local parts = util.split_path_list(cur)
                if not util.contains(parts, v) then envTbl[k] = cur .. sep .. v end
            end
        elseif policy == "exclusive" then
            if cur ~= nil and cur ~= "" and cur ~= v then
                error("E_ENV_CONFLICT: runtime env variable '" .. k .. "' conflict between '"
                      .. tostring(owners[k] or "existing") .. "' and '" .. tostring(owner or "provider") .. "'")
            end
            envTbl[k] = v; owners[k] = owner
        else
            error("E_ENV_CONFLICT: unknown env policy '" .. tostring(policy) .. "'")
        end
    end
end

local function resolve_host_manifest(st, portSpec)
    local hostProf = sys.os() .. "-" .. sys.arch()
    local curHostId = store.host_id()
    local rawMatches = port.find_all_installed(st, portSpec)
    local matches = {}
    for _, m in ipairs(rawMatches) do
        if m.install_state ~= "retired" then matches[#matches + 1] = m end
    end
    if #matches == 1 then
        return matches[1]
    elseif #matches > 1 then
        local hostMatches = {}
        for _, m in ipairs(matches) do
            if not m.profile_id or m.profile_id == "" or m.profile_id == "host"
               or m.profile_id == "none" or m.profile_id == hostProf then
                if m.scope ~= "system" or not m.host_id or m.host_id == "" or m.host_id == curHostId then
                    hostMatches[#hostMatches + 1] = m
                end
            end
        end
        if #hostMatches == 1 then
            return hostMatches[1]
        end
        return port.find_installed(st, portSpec)
    end
    return nil
end

-------------------------------------------------------------------------------
-- Execute a single installed executable port in a local store (`_run-one`)
-------------------------------------------------------------------------------
function M.run_one(st, portSpec, opts)
    opts = opts or {}
    local curHostId = store.host_id()
    local manifest = resolve_host_manifest(st, portSpec)
    if not manifest then
        error("E_PORT_NOT_INSTALLED: executable port '" .. tostring(portSpec)
              .. "' is not installed in store " .. st.root)
    end
    if manifest.scope == "system" and manifest.host_id and manifest.host_id ~= "" and manifest.host_id ~= curHostId then
        error("E_SYSTEM_PACKAGE_DRIFT: system-scoped port '" .. tostring(manifest.name)
              .. "' (" .. tostring(manifest.key) .. ") was bound on host '" .. tostring(manifest.host_id)
              .. "' and cannot run on current host '" .. curHostId .. "'")
    end
    if opts.required_profile and manifest.profile_id and manifest.profile_id ~= "none"
       and manifest.profile_id ~= opts.required_profile then
        error("E_PLACEMENT_UNSAT: port '" .. tostring(manifest.name) .. "' (profile=" .. tostring(manifest.profile_id)
              .. ") cannot be placed on target profile '" .. tostring(opts.required_profile) .. "'")
    end
    local runPath = resolve_run_entry(manifest)
    if not runPath then
        error("E_PORT_NOT_EXECUTABLE: installed port '" .. tostring(manifest.name)
              .. "' (" .. tostring(manifest.key) .. ") has no share/gcpkg/run.lua")
    end

    -- Verify runtime_deps closure integrity (`E_BROKEN_PLUGIN_DEPENDENCY`).
    local allManifests = store.all_manifests(st)
    local okClosure, errClosure = bus.verify_runtime_closure(allManifests, manifest.key)
    if not okClosure then
        error("E_BROKEN_PLUGIN_DEPENDENCY: cannot run '" .. tostring(manifest.name) .. "': " .. tostring(errClosure))
    end

    -- Runtime-ONLY closure (`manifest.key` + transitive `runtime_deps` + local `HostBinding`; ZERO `build_deps`!).
    local hostBindings = store.read_host_bindings(st)
    for _, rc in ipairs(manifest.runtime_contracts or {}) do
        if type(rc) == "table" and rc.optional ~= true then
            local ch = rc.contract_hash or util.canonical_hash("gcpkg.contract.v1", rc)
            local hb = hostBindings[ch]
            if not hb then
                error("E_RUNTIME_CONTRACT_UNRESOLVED: port '" .. tostring(manifest.name)
                      .. "' requires unresolved runtime_contract '" .. tostring(rc.id or ch)
                      .. "' on host '" .. curHostId .. "' (gcpkg run never builds implicitly)")
            end
            if type(hb) == "table" and (hb.satisfied == false or (hb.resolved_system_key and not allManifests[hb.resolved_system_key])) then
                error("E_RUNTIME_CONTRACT_UNSAT: host binding for runtime_contract '" .. tostring(rc.id or ch)
                      .. "' on host '" .. curHostId .. "' is unsatisfied: " .. tostring(hb.reason or "missing bound artifact"))
            end
        end
    end
    local runtimeClosure = bus.expand_closure(allManifests, { manifest.key })
    for _, rc in ipairs(manifest.runtime_contracts or {}) do
        local ch = type(rc) == "table" and (rc.contract_hash or util.canonical_hash("gcpkg.contract.v1", rc)) or nil
        local hb = ch and hostBindings[ch] or nil
        if type(hb) == "table" and hb.resolved_system_key and allManifests[hb.resolved_system_key]
           and not util.contains(runtimeClosure, hb.resolved_system_key) then
            runtimeClosure[#runtimeClosure + 1] = hb.resolved_system_key
        end
    end

    -- Allocate per-instance isolated working directory & write GC lease.
    local instanceId = store.sanitize_key(opts.alias or manifest.name) .. "-"
                       .. tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
    local instanceDir = util.join(st.instances, instanceId)
    fs.mkdirs(instanceDir)
    store.write_lease(st, instanceId, {
        id = instanceId,
        port = manifest.name,
        keys = runtimeClosure,
        started_at = os.time(),
    })

    local ctrlNonce = sys.getenv("GCPKG_CTRL_NONCE") or ""
    local stdinBuf = ""
    local stdinEof = false

    local okExec, result = pcall(function()
        local runScope = bus.create_scope(st, runtimeClosure, {
            lifecycle = "run",
            all_manifests = allManifests,
            read_roots = { manifest.prefix, instanceDir },
            write_roots = { instanceDir, st.logs },
            permissions = manifest.permissions or {},
        })

        -- Multi-machine / multi-triplet ABI compatibility gate before executing portable artifacts.
        if #(runScope:abi_axes() or {}) > 0 then
            local hostFacts = abi.probe_host(runScope, {})
            local cmp = abi.compare_host(runScope, manifest, hostFacts, {})
            if not cmp.compatible then
                error("E_ABI_INCOMPATIBLE: cannot run '" .. tostring(manifest.name)
                      .. "' (" .. tostring(manifest.key) .. ") on this host:\n  "
                      .. table.concat(cmp.errors or {}, "\n  "))
            end
        end

        -- Minimal clean runtime env; each runtime dep's `use.lua` actively enriches `runtimeEnv`.
        local runtimeEnv = {
            PATH = runScope:path_env(),
        }

        local fsProxy = runScope:fs()
        local secretFn = sandbox.make_secret_fn(manifest.permissions)

        local function wait_input_fn(wopts)
            wopts = type(wopts) == "table" and wopts or { prompt = tostring(wopts or "") }
            emit_ctrl(ctrlNonce, "INPUT_WAIT", {
                prompt = tostring(wopts.prompt or ""),
                kind = tostring(wopts.kind or "line"),
                timeout_ms = wopts.timeout_ms and tonumber(wopts.timeout_ms) or nil,
            })
        end

        local function input_done_fn()
            emit_ctrl(ctrlNonce, "INPUT_DONE", {})
        end

        local function read_input_line_fn(ropts)
            if ropts ~= nil then
                wait_input_fn(ropts)
            end
            local timeoutMs = (type(ropts) == "table" and tonumber(ropts.timeout_ms)) or nil
            local deadline = timeoutMs and (sys.now_ms() + timeoutMs) or nil
            local lineOut = nil
            while not sys.interrupted() do
                local nl = stdinBuf:find("\n", 1, true)
                if nl then
                    lineOut = stdinBuf:sub(1, nl - 1):gsub("\r$", "")
                    stdinBuf = stdinBuf:sub(nl + 1)
                    break
                end
                if stdinEof then
                    if #stdinBuf > 0 then
                        lineOut = stdinBuf:gsub("\r$", "")
                        stdinBuf = ""
                    end
                    break
                end
                if deadline and sys.now_ms() >= deadline then
                    break
                end
                local chunk, eof = sys.stdin_read(4096)
                if chunk and #chunk > 0 then
                    stdinBuf = stdinBuf .. chunk
                elseif eof then
                    stdinEof = true
                else
                    local waitSlice = 50
                    if deadline then
                        local rem = deadline - sys.now_ms()
                        if rem <= 0 then break end
                        if rem < waitSlice then waitSlice = rem end
                    end
                    sys.poll_channels({}, waitSlice, true)
                end
            end
            if ropts ~= nil then
                input_done_fn()
            end
            return lineOut
        end

        local ctx = {
            name = manifest.name,
            alias = opts.alias or manifest.name,
            key = manifest.key,
            version = manifest.version,
            prefix = manifest.prefix,
            instance_dir = instanceDir,
            store = { root = st.root, logs = st.logs },
            args = util.deepcopy(opts.args or {}),
            options = util.deepcopy(opts.options or {}),
            env = runtimeEnv,
            peers = util.deepcopy(opts.peers or {}),
            peer = function(aliasOrName)
                local pmap = opts.peers or {}
                if pmap[aliasOrName] then return pmap[aliasOrName] end
                for _, info in pairs(pmap) do
                    if type(info) == "table" and info._port == aliasOrName then return info end
                end
                return nil
            end,
            peers_of = function(portName)
                local out = {}
                for k, info in pairs(opts.peers or {}) do
                    if k == portName or (type(info) == "table" and info._port == portName) then
                        out[#out + 1] = info
                    end
                end
                return out
            end,
            manifest = util.deepcopy(manifest),
            permissions = util.deepcopy(manifest.permissions or {}),
            fs = fsProxy,
            secret = secretFn,
            option = function(k, default)
                local o = opts.options or {}
                if o[k] ~= nil then return o[k] end
                local mopts = manifest.options or {}
                if mopts[k] ~= nil then return mopts[k] end
                return default
            end,
            dep = function(idOrCap) return runScope:dep(idOrCap) end,
            deps = function() return runScope:deps() end,
            has = function(idOrCap) return runScope:has(idOrCap) end,
            use = function(idOrCap) return runScope:use(idOrCap) end,
            use_all = function(cap) return runScope:use_all(cap) end,
            service = function(cat, name) return runScope:service(cat, name) end,
            select_service = function(cat, sopts) return runScope:select_service(cat, sopts) end,
            plugin = function(portId)
                local target = portId or manifest.key
                return runScope:plugin(target)
            end,
            should_stop = function() return sys.interrupted() end,
            sleep_ms = function(ms) sys.sleep_ms(tonumber(ms) or 10) end,
            now_ms = function() return sys.now_ms() end,
            ready = function(info) emit_ctrl(ctrlNonce, "READY", info) end,
            wait_input = wait_input_fn,
            input_done = input_done_fn,
            read_input_line = read_input_line_fn,
            stdout_write = function(s) sys.stdout_write(tostring(s or "")) end,
            stderr_write = function(s) sys.stderr_write(tostring(s or "")) end,
            exec = function(cmd, eopts)
                eopts = util.merge({ clean_env = true }, eopts or {})
                eopts.env = util.merge(runtimeEnv, eopts.env or {})
                return runScope:exec(cmd, eopts)
            end,
            capture = function(cmd, eopts)
                eopts = util.merge({ clean_env = true }, eopts or {})
                eopts.env = util.merge(runtimeEnv, eopts.env or {})
                return runScope:capture(cmd, eopts)
            end,
            spawn_channel = function(cmd, eopts)
                eopts = util.merge({ clean_env = true }, eopts or {})
                eopts.env = util.merge(runtimeEnv, eopts.env or {})
                return runScope:spawn_channel(cmd, eopts)
            end,
            channel_read = exec.channel_read,
            channel_write = exec.channel_write,
            channel_close = exec.channel_close,
            poll_channels = exec.poll_channels,
            poll_pid = exec.poll_pid,
            stop_pid = exec.stop_pid,
        }

        -- Invoke every runtime dependency's active `use.lua` `activate(ctx, env)` ONLY
        -- inside an isolated `use_activate` sub-scope (NEVER `consume`, §8.12 Model 2 & §9.2),
        -- ordered deterministically by `(topo_level, output_key)` (AC-053).
        local topoLevel = {}
        local function compute_level(k, visiting)
            if topoLevel[k] ~= nil then return topoLevel[k] end
            if visiting[k] then return 0 end
            visiting[k] = true
            local dm = allManifests[k]
            local maxChild = -1
            if dm then
                for _, rk in ipairs(dm.runtime_deps or {}) do
                    local ck = type(rk) == "table" and (rk.output_key or rk.key) or rk
                    if allManifests[ck] then
                        local lv = compute_level(ck, visiting)
                        if lv > maxChild then maxChild = lv end
                    end
                end
            end
            visiting[k] = nil
            topoLevel[k] = maxChild + 1
            return topoLevel[k]
        end
        local sortedClosure = {}
        for _, dk in ipairs(runtimeClosure) do
            compute_level(dk, {})
            sortedClosure[#sortedClosure + 1] = dk
        end
        table.sort(sortedClosure, function(a, b)
            local la, lb = topoLevel[a] or 0, topoLevel[b] or 0
            if la ~= lb then return la < lb end
            return tostring(a) < tostring(b)
        end)
        local setEnv = make_runtime_env_helper(runtimeEnv)
        ctx.env_set = function(k, v, pol) setEnv(k, v, pol, manifest.name) end
        for _, dk in ipairs(sortedClosure) do
            local dm = allManifests[dk]
            local usePath = dm and resolve_use_entry(dm) or nil
            if usePath then
                local useScope = bus.create_scope(st, { dk }, {
                    lifecycle = "use_activate",
                    all_manifests = allManifests,
                    runtime_dep_keys = dm.runtime_deps or {},
                    read_roots = { dm.prefix },
                    permissions = dm.permissions or {},
                })
                local useMod = sandbox.load_file(usePath, {
                    port_dir = util.dirname(usePath),
                    extra_code_roots = { dm.prefix },
                    scope = useScope,
                    permissions = dm.permissions or {},
                })
                local useCtx = setmetatable({
                    env_set = function(k, v, pol) setEnv(k, v, pol, dm.name or dk) end,
                }, { __index = ctx })
                if type(useMod) == "table" and type(useMod.activate) == "function" then
                    useMod.activate(useCtx, runtimeEnv, util.deepcopy(dm))
                elseif type(useMod) == "function" then
                    useMod(useCtx, runtimeEnv, util.deepcopy(dm))
                end
            end
        end

        -- Execute `<prefix>/share/gcpkg/run.lua` inside a fresh sealed `_ENV`!
        local runMod = sandbox.load_file(runPath, {
            port_dir = util.dirname(runPath),
            extra_code_roots = { manifest.prefix },
            scope = runScope,
            permissions = manifest.permissions or {},
        })
        if type(runMod) == "function" then
            return runMod(ctx)
        elseif type(runMod) == "table" and type(runMod.run) == "function" then
            return runMod.run(ctx)
        elseif type(runMod) == "table" and type(runMod.main) == "function" then
            return runMod.main(ctx)
        else
            error("run.lua of '" .. tostring(manifest.name) .. "' must export run(ctx) or return a function")
        end
    end)

    store.remove_lease(st, instanceId)
    if not opts.keep_instance_dir and fs.isdir(instanceDir) then
        fs.rm(instanceDir)
    end
    if not okExec then error(result, 0) end
    return result
end

-------------------------------------------------------------------------------
-- Multi-Store Group Parser:
--   `gcpkg run [--focus A] [--log-dir D] [--log-prefix=auto|always|never]
--              [--no-log-files] [--log-max-mb N] [--escape K|--no-escape]
--              [--direct-stdio] --store S1 p1 [--as a1] [-o k=v] --store S2 p2`
-------------------------------------------------------------------------------
local function parse_escape_byte(spec)
    if not spec or spec == "" or spec == "none" then return nil end
    local s = tostring(spec):lower()
    if s == "ctrl+]" or s == "^]" then return string.char(0x1d) end
    if s:match("^%^([a-z])$") then
        local c = s:match("^%^([a-z])$")
        return string.char(c:byte(1) - string.byte("a") + 1)
    end
    if s:match("^ctrl%+([a-z])$") then
        local c = s:match("^ctrl%+([a-z])$")
        return string.char(c:byte(1) - string.byte("a") + 1)
    end
    if #spec == 1 then return spec end
    return string.char(0x1d)
end

function M.parse_run_args(argv, defaultStore)
    local groups = {}
    local runOpts = {
        focus = nil,
        auto_focus = true,
        log_prefix = "auto",   -- auto | always | never
        log_dir = nil,
        no_log_files = false,
        log_max_mb = 64,
        escape_byte = string.char(0x1d), -- Ctrl+]
        no_escape = false,
        direct_stdio = false,
        restart_policy = "never",        -- never | on-failure | always
        log_overflow = "rotate",         -- rotate | drop | block
    }
    local curGroup = nil
    local curTask = nil
    local i = 1

    local function ensure_group(storeSpec)
        curGroup = {
            store = storeSpec or defaultStore,
            tasks = {},
            options = {},
            features = {},
        }
        groups[#groups + 1] = curGroup
        curTask = nil
    end

    while i <= #argv do
        local a = argv[i]
        if a == "--store" then
            i = i + 1; ensure_group(argv[i])
        elseif util.startswith(a, "--store=") then
            ensure_group(a:sub(9))
        elseif a == "--focus" then
            i = i + 1; runOpts.focus = argv[i]
        elseif util.startswith(a, "--focus=") then
            runOpts.focus = a:sub(9)
        elseif a == "--auto-focus" then
            runOpts.auto_focus = true
        elseif a == "--no-auto-focus" then
            runOpts.auto_focus = false
        elseif a == "--log-prefix" then
            i = i + 1; runOpts.log_prefix = argv[i] or "auto"
        elseif util.startswith(a, "--log-prefix=") then
            runOpts.log_prefix = a:sub(14)
        elseif a == "--log-dir" then
            i = i + 1; runOpts.log_dir = argv[i]
        elseif util.startswith(a, "--log-dir=") then
            runOpts.log_dir = a:sub(11)
        elseif a == "--no-log-files" then
            runOpts.no_log_files = true
        elseif a == "--log-max-mb" then
            i = i + 1; runOpts.log_max_mb = tonumber(argv[i]) or 64
        elseif util.startswith(a, "--log-max-mb=") then
            runOpts.log_max_mb = tonumber(a:sub(14)) or 64
        elseif a == "--escape" then
            i = i + 1; runOpts.escape_byte = parse_escape_byte(argv[i])
        elseif util.startswith(a, "--escape=") then
            runOpts.escape_byte = parse_escape_byte(a:sub(10))
        elseif a == "--no-escape" then
            runOpts.no_escape = true
        elseif a == "--direct-stdio" then
            runOpts.direct_stdio = true
        elseif a == "--restart" then
            i = i + 1; runOpts.restart_policy = argv[i] or "never"
        elseif util.startswith(a, "--restart=") then
            runOpts.restart_policy = a:sub(11)
        elseif a == "--log-overflow" then
            i = i + 1; runOpts.log_overflow = argv[i] or "rotate"
        elseif util.startswith(a, "--log-overflow=") then
            runOpts.log_overflow = a:sub(16)
        elseif a == "--as" then
            i = i + 1
            if curTask then curTask.alias = argv[i] end
        elseif util.startswith(a, "--as=") then
            if curTask then curTask.alias = a:sub(6) end
        elseif a == "-o" or a == "--opt" then
            i = i + 1
            local kv = argv[i] or ""
            local k, v = kv:match("^([^=]+)=(.*)$")
            if k then
                if curTask then curTask.options[k] = v
                else
                    if not curGroup then ensure_group(defaultStore) end
                    curGroup.options[k] = v
                end
            end
        elseif util.startswith(a, "-o=") or util.startswith(a, "--opt=") then
            local kv = a:gsub("^%-+o[pt]*=", "")
            local k, v = kv:match("^([^=]+)=(.*)$")
            if k then
                if curTask then curTask.options[k] = v
                else
                    if not curGroup then ensure_group(defaultStore) end
                    curGroup.options[k] = v
                end
            end
        elseif a == "--" then
            if curTask then
                for j = i + 1, #argv do curTask.args[#curTask.args + 1] = argv[j] end
            end
            break
        elseif not util.startswith(a, "-") then
            if not curGroup then ensure_group(defaultStore) end
            curTask = {
                port = a,
                alias = nil,
                options = util.deepcopy(curGroup.options),
                args = {},
            }
            curGroup.tasks[#curGroup.tasks + 1] = curTask
        else
            if curTask then
                curTask.args[#curTask.args + 1] = a
            end
        end
        i = i + 1
    end

    return groups, runOpts
end

-------------------------------------------------------------------------------
-- Unified Multi-Port (Local + Remote) Log Multiplexer & Input Focus Router
-------------------------------------------------------------------------------
local function append_log_capped(path, text, maxBytes)
    if not path or not text or #text == 0 then return end
    if maxBytes and maxBytes > 0 and fs.isfile(path) and fs.size(path) >= maxBytes then
        local bak = path .. ".1"
        if fs.isfile(bak) then fs.rm(bak) end
        fs.rename(path, bak)
    end
    fs.append(path, text)
end

local function make_local_channel(h)
    return {
        chan_id = type(h) == "table" and h.id or h,
        raw_handle = h,
        read = function(stream) return exec.channel_read(h, stream, 65536) end,
        write = function(data) return exec.channel_write(h, data) end,
        close_stdin = function() exec.channel_close(h, 0) end,
        poll_status = function() return exec.poll_pid(h) end,
        stop = function() return exec.stop_pid(h, 2000) end,
    }
end

local function wrap_remote_channel(rh)
    if type(rh.read) == "function" and type(rh.poll_status) == "function" then
        return rh
    end
    -- Compatibility adapter for remote providers returning `{ handle = ... }` or `{ remote_stop = ... }`.
    if rh.handle then
        return make_local_channel(rh.handle)
    end
    local stopped = false
    return {
        chan_id = nil,
        read = function() return nil, true end,
        write = function() return false, 0 end,
        close_stdin = function() end,
        poll_status = function() return not stopped, 0 end,
        stop = function()
            stopped = true
            if type(rh.remote_stop) == "function" then pcall(rh.remote_stop) end
            return 0
        end,
    }
end

function M.run_groups(controlStore, groups, runOpts)
    runOpts = runOpts or {}
    local totalTasks = 0
    local hasRemote = false
    for _, g in ipairs(groups) do
        totalTasks = totalTasks + #g.tasks
        if store.is_remote(g.store) then hasRemote = true end
    end
    if totalTasks == 0 then
        error("gcpkg run: specify at least one installed executable port")
    end

    -- Boundary #81: Direct in-process stdio pass-through ONLY when explicitly requested
    -- on a single local port with `--direct-stdio --no-log-files --no-escape`.
    if #groups == 1 and #groups[1].tasks == 1 and not hasRemote
       and runOpts.direct_stdio and runOpts.no_log_files and runOpts.no_escape then
        local g = groups[1]
        local parsed = store.parse_spec(g.store)
        local targetSt = store.new(parsed.path)
        local t = g.tasks[1]
        return M.run_one(targetSt, t.port, {
            alias = t.alias,
            options = t.options,
            args = t.args,
        })
    end

    -- Prepare run log directory (`<controlStore>/logs/run-<run_id>/` or `--log-dir`).
    local logDir = nil
    local logMaxBytes = (tonumber(runOpts.log_max_mb) or 64) * 1024 * 1024
    if not runOpts.no_log_files then
        if runOpts.log_dir and runOpts.log_dir ~= "" then
            logDir = util.abs(runOpts.log_dir)
            paths.allow_root(logDir)
        elseif controlStore and controlStore.logs then
            local runId = tostring(os.time()) .. "-" .. tostring(sys.pid and sys.pid() or math.random(1000, 9999))
            logDir = util.join(controlStore.logs, "run-" .. runId)
        end
        if logDir then fs.mkdirs(logDir) end
    end
    local combinedLogPath = logDir and util.join(logDir, "combined.log") or nil

    local usePrefix = (runOpts.log_prefix == "always")
                      or (runOpts.log_prefix ~= "never" and (totalTasks > 1 or hasRemote))
    local ctrlNonce = util.short_hash(
        tostring(os.time()) .. ":" .. tostring(sys.now_ms()) .. ":" .. tostring(math.random(1, 1000000000)), 16)
    local isTty = exec.stdin_isatty()
    local escapeEnabled = isTty and not runOpts.no_escape and runOpts.escape_byte ~= nil
    local escapeByte = runOpts.escape_byte or string.char(0x1d)

    local exe = sys.exe()
    local procs = {}      -- ordered list of proc records
    local procByAlias = {}
    local peers = {}
    local focusedAlias = nil
    local inputWaitQueue = {} -- ordered { { alias, prompt, kind } }
    local parentStdinEof = false
    local ttyLineBuf = ""
    local userQuit = false

    local function remove_from_wait_queue(alias)
        for idx = #inputWaitQueue, 1, -1 do
            if inputWaitQueue[idx].alias == alias then
                table.remove(inputWaitQueue, idx)
            end
        end
    end

    local function upsert_wait_queue(alias, prompt, kind)
        for _, item in ipairs(inputWaitQueue) do
            if item.alias == alias then
                item.prompt = prompt
                item.kind = kind
                return
            end
        end
        inputWaitQueue[#inputWaitQueue + 1] = { alias = alias, prompt = prompt, kind = kind }
    end

    local function is_waiting_input(alias)
        for _, item in ipairs(inputWaitQueue) do
            if item.alias == alias then return item end
        end
        return nil
    end

    local function set_focus(alias, reason)
        if alias == nil then
            focusedAlias = nil
            sys.stderr_write("[gcpkg:input] focus released (observe-only mode)\n")
            return
        end
        local p = procByAlias[alias]
        if not p or not p.alive or p.stdin_closed then
            sys.stderr_write("[gcpkg:input] cannot focus '" .. tostring(alias) .. "' (not running or stdin closed)\n")
            return
        end
        focusedAlias = alias
        local extra = (reason and reason ~= "") and (" — " .. reason) or ""
        sys.stderr_write("[gcpkg:input] focus -> " .. p.display_alias .. " (" .. p.store_label .. ")" .. extra .. "\n")
    end

    local function handoff_focus_after_exit(exitedAlias)
        remove_from_wait_queue(exitedAlias)
        if focusedAlias ~= exitedAlias then return end
        focusedAlias = nil
        -- Priority 1: next live port waiting in `input_wait_queue`
        while #inputWaitQueue > 0 do
            local nxt = table.remove(inputWaitQueue, 1)
            local np = procByAlias[nxt.alias]
            if np and np.alive and not np.stdin_closed then
                set_focus(np.alias, "previous focused port exited; waiting: " .. tostring(nxt.prompt or ""))
                return
            end
        end
        -- Priority 2: next live input-capable port if `--auto-focus`
        if runOpts.auto_focus then
            for _, p in ipairs(procs) do
                if p.alive and not p.stdin_closed and p.stdin_mode ~= "none" then
                    set_focus(p.alias, "previous focused port exited")
                    return
                end
            end
        end
    end

    local function enqueue_stdin(p, data)
        if not p or not p.alive or p.stdin_closed or not data or #data == 0 then return end
        if #p.stdin_queue + #data > MAX_STDIN_QUEUE then
            sys.stderr_write("[gcpkg:input] warning: '" .. p.display_alias .. "' stdin buffer full (>1 MiB); dropping input\n")
            return
        end
        p.stdin_queue = p.stdin_queue .. data
    end

    local function flush_stdin_queues()
        for _, p in ipairs(procs) do
            if p.alive and not p.stdin_closed and #p.stdin_queue > 0 then
                local okW, written = p.chan.write(p.stdin_queue)
                if not okW then
                    p.stdin_closed = true
                    p.stdin_eof_pending = false
                    p.stdin_queue = ""
                elseif written and written > 0 then
                    p.stdin_queue = p.stdin_queue:sub(written + 1)
                end
            end
            if p.alive and not p.stdin_closed and p.stdin_eof_pending and #p.stdin_queue == 0 then
                p.chan.close_stdin()
                p.stdin_closed = true
                p.stdin_eof_pending = false
            end
        end
    end

    local combinedLogBuf = {}
    local combinedLogBytes = 0
    local combinedDropped = 0

    local function flush_log_buffers()
        if not logDir then return end
        for _, p in ipairs(procs) do
            if p.out_log_buf and #p.out_log_buf > 0 then
                if (p.out_log_dropped or 0) > 0 then
                    p.out_log_buf[#p.out_log_buf + 1] = "[gcpkg:log] dropped " .. tostring(p.out_log_dropped) .. " line(s) under backpressure\n"
                    p.out_log_dropped = 0
                end
                append_log_capped(p.out_log, table.concat(p.out_log_buf), logMaxBytes)
                p.out_log_buf = {}
                p.out_log_bytes = 0
            end
            if p.err_log_buf and #p.err_log_buf > 0 then
                if (p.err_log_dropped or 0) > 0 then
                    p.err_log_buf[#p.err_log_buf + 1] = "[gcpkg:log] dropped " .. tostring(p.err_log_dropped) .. " line(s) under backpressure\n"
                    p.err_log_dropped = 0
                end
                append_log_capped(p.err_log, table.concat(p.err_log_buf), logMaxBytes)
                p.err_log_buf = {}
                p.err_log_bytes = 0
            end
        end
        if #combinedLogBuf > 0 then
            if combinedDropped > 0 then
                combinedLogBuf[#combinedLogBuf + 1] = "[gcpkg:log] dropped " .. tostring(combinedDropped) .. " combined line(s) under backpressure\n"
                combinedDropped = 0
            end
            append_log_capped(combinedLogPath, table.concat(combinedLogBuf), logMaxBytes)
            combinedLogBuf = {}
            combinedLogBytes = 0
        end
    end

    local function emit_log_line(p, stream, rawLine)
        local clean = sandbox.redact_secrets(rawLine)
        local tag = (stream == 2) and (p.display_alias .. "|err") or p.display_alias
        if logDir then
            local lineEntry = clean .. "\n"
            if stream == 2 then
                p.err_log_buf = p.err_log_buf or {}
                p.err_log_bytes = p.err_log_bytes or 0
                if p.err_log_bytes + #lineEntry <= MAX_LOG_BUF_BYTES then
                    p.err_log_buf[#p.err_log_buf + 1] = lineEntry
                    p.err_log_bytes = p.err_log_bytes + #lineEntry
                else
                    p.err_log_dropped = (p.err_log_dropped or 0) + 1
                end
            else
                p.out_log_buf = p.out_log_buf or {}
                p.out_log_bytes = p.out_log_bytes or 0
                if p.out_log_bytes + #lineEntry <= MAX_LOG_BUF_BYTES then
                    p.out_log_buf[#p.out_log_buf + 1] = lineEntry
                    p.out_log_bytes = p.out_log_bytes + #lineEntry
                else
                    p.out_log_dropped = (p.out_log_dropped or 0) + 1
                end
            end
            local combEntry = "[" .. tag .. "] " .. lineEntry
            if combinedLogBytes + #combEntry <= MAX_LOG_BUF_BYTES then
                combinedLogBuf[#combinedLogBuf + 1] = combEntry
                combinedLogBytes = combinedLogBytes + #combEntry
            else
                combinedDropped = combinedDropped + 1
            end
        end
        if not p.muted then
            local outLine = usePrefix and ("[" .. tag .. "] " .. clean .. "\n") or (clean .. "\n")
            if stream == 2 then
                sys.stderr_write(outLine)
            else
                sys.stdout_write(outLine)
            end
        end
    end

    local function handle_ctrl_frame(p, kind, info)
        if kind == "READY" then
            info._port = p.port_name
            peers[p.alias] = info
            p.ready = true
        elseif kind == "INPUT_WAIT" then
            local prompt = tostring(info.prompt or "")
            local inputKind = tostring(info.kind or "line")
            p.waiting_kind = inputKind
            if focusedAlias == p.alias then
                if prompt ~= "" then
                    sys.stderr_write("[gcpkg:input] " .. p.display_alias .. ": " .. prompt .. "\n")
                end
            elseif focusedAlias == nil and runOpts.auto_focus then
                set_focus(p.alias, prompt)
            else
                upsert_wait_queue(p.alias, prompt, inputKind)
                local hint = escapeEnabled and (" — enter Ctrl+] f " .. p.alias .. " to switch focus") or ""
                sys.stderr_write("[gcpkg:input] '" .. p.display_alias .. "' (" .. p.store_label
                                 .. ") is waiting for input"
                                 .. (prompt ~= "" and (" (" .. prompt .. ")") or "") .. hint .. "\n")
            end
        elseif kind == "INPUT_DONE" then
            p.waiting_kind = nil
            remove_from_wait_queue(p.alias)
        end
    end

    local function process_stream_buf(p, stream, forceFlush)
        local buf = (stream == 3) and (p.ctrl_buf or "") or ((stream == 2) and p.err_buf or p.out_buf)
        while true do
            local nl = buf:find("\n", 1, true)
            if not nl then break end
            local line = buf:sub(1, nl - 1):gsub("\r$", "")
            buf = buf:sub(nl + 1)
            if stream == 3 then
                local kind, info = parse_ctrl_line(line, ctrlNonce)
                if kind then handle_ctrl_frame(p, kind, info) end
            elseif stream == 1 then
                local kind, info = parse_ctrl_line(line, ctrlNonce)
                if kind then
                    handle_ctrl_frame(p, kind, info)
                else
                    emit_log_line(p, 1, line)
                end
            else
                emit_log_line(p, 2, line)
            end
        end
        if forceFlush or #buf >= MAX_PARTIAL_LINE then
            if #buf > 0 then
                if stream == 3 then
                    local kind, info = parse_ctrl_line(buf:gsub("\r$", ""), ctrlNonce)
                    if kind then handle_ctrl_frame(p, kind, info) end
                else
                    emit_log_line(p, stream, buf:gsub("\r$", ""))
                end
                buf = ""
            end
        end
        if stream == 3 then p.ctrl_buf = buf elseif stream == 2 then p.err_buf = buf else p.out_buf = buf end
    end

    local function drain_proc(p, maxReads)
        local limit = maxReads or 1000000
        -- Drain dedicated isolated Control Plane FD first (highest priority, §8.12 Model 5)
        if p.has_ctrl and not p.ctrl_eof then
            local n = 0
            while n < limit do
                n = n + 1
                local chunk, eof = p.chan.read(3)
                if chunk and #chunk > 0 then
                    p.ctrl_buf = (p.ctrl_buf or "") .. chunk
                    process_stream_buf(p, 3, false)
                elseif eof then
                    p.ctrl_eof = true
                    process_stream_buf(p, 3, true)
                    break
                else
                    break
                end
            end
        end
        if not p.out_eof then
            local n = 0
            while n < limit do
                n = n + 1
                local chunk, eof = p.chan.read(1)
                if chunk and #chunk > 0 then
                    p.out_buf = p.out_buf .. chunk
                    process_stream_buf(p, 1, false)
                elseif eof then
                    p.out_eof = true
                    process_stream_buf(p, 1, true)
                    break
                else
                    break
                end
            end
        end
        if not p.err_eof then
            local n = 0
            while n < limit do
                n = n + 1
                local chunk, eof = p.chan.read(2)
                if chunk and #chunk > 0 then
                    p.err_buf = p.err_buf .. chunk
                    process_stream_buf(p, 2, false)
                elseif eof then
                    p.err_eof = true
                    process_stream_buf(p, 2, true)
                    break
                else
                    break
                end
            end
        end
    end

    local function drain_all(maxReads)
        for _, p in ipairs(procs) do drain_proc(p, maxReads) end
        flush_log_buffers()
    end

    local function handle_escape_command(cmdStr)
        local c = util.trim(cmdStr)
        if c == "" or c == "l" or c == "list" then
            sys.stderr_write("[gcpkg:ports]\n")
            for idx, p in ipairs(procs) do
                local mark = (focusedAlias == p.alias) and "*" or " "
                local w = is_waiting_input(p.alias)
                local badges = {}
                if not p.alive then badges[#badges + 1] = "EXITED(" .. tostring(p.exit_code or 0) .. ")" end
                if w then badges[#badges + 1] = "WAITING INPUT" .. (w.prompt ~= "" and (": " .. w.prompt) or "") end
                if p.muted then badges[#badges + 1] = "MUTED" end
                if p.stdin_mode == "none" then badges[#badges + 1] = "NO-STDIN" end
                local bStr = (#badges > 0) and (" [" .. table.concat(badges, ", ") .. "]") or ""
                sys.stderr_write(string.format("  %s %d. %-24s (%s)%s\n", mark, idx, p.display_alias, p.store_label, bStr))
            end
        elseif c == "b" then
            set_focus(nil)
        elseif c == "e" then
            if focusedAlias and procByAlias[focusedAlias] then
                local fp = procByAlias[focusedAlias]
                fp.chan.close_stdin()
                fp.stdin_closed = true
                sys.stderr_write("[gcpkg:input] sent EOF to '" .. fp.display_alias .. "'\n")
            end
        elseif c == "q" or c == "quit" then
            sys.stderr_write("[gcpkg:input] stopping all ports...\n")
            userQuit = true
        elseif c == "\t" or c == "tab" then
            if #inputWaitQueue > 0 then
                set_focus(inputWaitQueue[1].alias, inputWaitQueue[1].prompt)
                return
            end
            local cands = {}
            local curIdx = 0
            for _, p in ipairs(procs) do
                if p.alive and not p.stdin_closed and p.stdin_mode ~= "none" then
                    cands[#cands + 1] = p.alias
                    if p.alias == focusedAlias then curIdx = #cands end
                end
            end
            if #cands > 0 then
                set_focus(cands[(curIdx % #cands) + 1])
            end
        elseif c:match("^[1-9]$") then
            local p = procs[tonumber(c)]
            if p then set_focus(p.alias) end
        elseif c:match("^f%s+(.+)$") then
            local target = util.trim(c:match("^f%s+(.+)$"))
            set_focus(target)
        elseif c == "m" or c:match("^m%s+(.+)$") then
            local target = util.trim(c:match("^m%s+(.+)$") or focusedAlias or "")
            local p = procByAlias[target]
            if p then
                p.muted = not p.muted
                sys.stderr_write("[gcpkg:log] '" .. p.display_alias .. "' " .. (p.muted and "muted" or "unmuted") .. "\n")
            end
        else
            sys.stderr_write("[gcpkg:input] commands: l (list), f <alias> / 1..9 / Tab (focus), b (blur), e (EOF), m [alias] (mute), q (quit)\n")
        end
    end

    local function count_live_input_procs()
        local n = 0
        for _, p in ipairs(procs) do
            if p.alive and not p.stdin_closed and p.stdin_mode ~= "none" then
                n = n + 1
            end
        end
        return n
    end

    local function dispatch_buffered_stdin()
        local fp = focusedAlias and procByAlias[focusedAlias] or nil
        if not fp or not fp.alive or fp.stdin_closed then return end
        if escapeEnabled then
            while true do
                local nl = ttyLineBuf:find("\n", 1, true)
                if not nl then break end
                local rawLine = ttyLineBuf:sub(1, nl)
                ttyLineBuf = ttyLineBuf:sub(nl + 1)
                if rawLine:sub(1, 1) == escapeByte then
                    handle_escape_command(rawLine:sub(2):gsub("[\r\n]+$", ""))
                    fp = focusedAlias and procByAlias[focusedAlias] or nil
                    if not fp or not fp.alive or fp.stdin_closed then break end
                else
                    -- Secret inputs (`waiting_kind == "secret"`) go ONLY to target stdin, NEVER to any log file!
                    enqueue_stdin(fp, rawLine)
                    fp.waiting_kind = nil
                end
            end
            if parentStdinEof and #ttyLineBuf > 0 then
                fp = focusedAlias and procByAlias[focusedAlias] or nil
                if fp and fp.alive and not fp.stdin_closed and ttyLineBuf:sub(1, 1) ~= escapeByte then
                    enqueue_stdin(fp, ttyLineBuf)
                end
                ttyLineBuf = ""
            end
        elseif #ttyLineBuf > 0 then
            local liveInputs = count_live_input_procs()
            if liveInputs <= 1 and fp.waiting_kind == nil then
                enqueue_stdin(fp, ttyLineBuf)
                ttyLineBuf = ""
            elseif fp.waiting_kind ~= nil then
                local nl = ttyLineBuf:find("\n", 1, true)
                if nl then
                    enqueue_stdin(fp, ttyLineBuf:sub(1, nl))
                    ttyLineBuf = ttyLineBuf:sub(nl + 1)
                    fp.waiting_kind = nil
                elseif parentStdinEof then
                    enqueue_stdin(fp, ttyLineBuf)
                    ttyLineBuf = ""
                    fp.waiting_kind = nil
                end
            end
        end
        if parentStdinEof then
            fp = focusedAlias and procByAlias[focusedAlias] or nil
            if fp and fp.alive and not fp.stdin_closed and #ttyLineBuf == 0 then
                fp.stdin_eof_pending = true
            end
        end
    end

    local function consume_parent_stdin()
        if not parentStdinEof then
            local chunk, eof = exec.stdin_read(65536)
            if chunk and #chunk > 0 then
                ttyLineBuf = ttyLineBuf .. chunk
            elseif eof then
                parentStdinEof = true
            end
        end
        dispatch_buffered_stdin()
        flush_stdin_queues()
    end

    local function collect_poll_ids()
        local ids = {}
        for _, p in ipairs(procs) do
            if p.chan.chan_id and (not p.out_eof or not p.err_eof or (p.has_ctrl and not p.ctrl_eof)) then
                ids[#ids + 1] = p.chan.chan_id
            end
        end
        return ids
    end

    local function stop_all()
        for idx = #procs, 1, -1 do
            local p = procs[idx]
            if p.chan then
                pcall(p.chan.stop)
                drain_proc(p)
                p.alive = false
            end
        end
        flush_log_buffers()
    end

    local okAll, runErr = pcall(function()
        -- Ensure unique aliases across all groups.
        local aliasCount = {}
        local function unique_alias(base)
            local n = (aliasCount[base] or 0) + 1
            aliasCount[base] = n
            return n == 1 and base or (base .. "#" .. tostring(n))
        end

        for _, g in ipairs(groups) do
            local parsed = store.parse_spec(g.store)
            if parsed.kind == "remote" then
                local prov = store.resolve_remote_provider(controlStore, parsed)
                if type(prov.run_group) ~= "function" then
                    error("E_STORE_PROTOCOL_NOT_INSTALLED: remote provider for '" .. parsed.scheme
                          .. "://' does not implement run_group()")
                end
                local hostLabel = tostring(parsed.authority_and_path or parsed.uri):match("^([^/]+)") or parsed.scheme
                local handles = prov.run_group(parsed, g.tasks, {
                    peers = peers,
                    ctrl_nonce = ctrlNonce,
                })
                for _, rh in ipairs(handles or {}) do
                    local alias = unique_alias(rh.alias or rh.port or "remote")
                    local isService = (rh.is_service == true or rh.run_mode == "service")
                    local stdinMode = rh.stdin_mode or (isService and "none" or "line")
                    local safeA = store.sanitize_key(alias)
                    local proc = {
                        alias = alias,
                        display_alias = hostLabel .. ":" .. alias,
                        port_name = rh.port or alias,
                        store_label = parsed.uri or g.store,
                        is_service = isService,
                        stdin_mode = stdinMode,
                        stdin_closed = (stdinMode == "none"),
                        stdin_queue = "",
                        chan = wrap_remote_channel(rh),
                        alive = true,
                        exit_code = nil,
                        ready = (rh.ready_info ~= nil),
                        muted = false,
                        out_buf = "",
                        err_buf = "",
                        out_eof = false,
                        err_eof = false,
                        out_log = logDir and util.join(logDir, safeA .. ".out.log") or nil,
                        err_log = logDir and util.join(logDir, safeA .. ".err.log") or nil,
                    }
                    if stdinMode == "none" then proc.chan.close_stdin() end
                    if rh.ready_info then
                        rh.ready_info._port = proc.port_name
                        peers[alias] = rh.ready_info
                    end
                    procs[#procs + 1] = proc
                    procByAlias[alias] = proc
                end
            else
                local targetSt = store.new(parsed.path)
                for _, t in ipairs(g.tasks) do
                    local m = resolve_host_manifest(targetSt, t.port)
                    if not m then
                        error("E_PORT_NOT_INSTALLED: '" .. tostring(t.port) .. "' not installed in " .. targetSt.root)
                    end
                    local alias = unique_alias(t.alias or m.name)
                    local cmd = {
                        exe, "_run-one",
                        "--store", targetSt.root,
                        "--port", m.key,
                        "--alias", alias,
                        "--options-json", json.encode(t.options or {}),
                        "--peers-json", json.encode(peers),
                    }
                    if #(t.args or {}) > 0 then
                        cmd[#cmd + 1] = "--"
                        for _, a in ipairs(t.args) do cmd[#cmd + 1] = a end
                    end
                    -- Boundary #54: pre-compute runtime_deps library search paths strictly from manifest declarations (Red Line 1).
                    local preEnv = { GCPKG_CTRL_NONCE = ctrlNonce }
                    local allM = store.all_manifests(targetSt)
                    local rtKeys = bus.expand_closure(allM, { m.key })
                    local libDirs = {}
                    for _, rk in ipairs(rtKeys) do
                        local rm = allM[rk]
                        if rm and type(rm.libdirs) == "table" then
                            for _, ld in ipairs(rm.libdirs) do
                                if type(ld) == "string" and ld ~= "" then
                                    local absLd = util.isabs(ld) and ld or (rm.prefix and util.join(rm.prefix, ld) or ld)
                                    if fs.isdir(absLd) then libDirs[#libDirs + 1] = absLd end
                                end
                            end
                        end
                    end
                    if #libDirs > 0 then
                        local hostOs = sys.os()
                        if hostOs == "darwin" then
                            preEnv.DYLD_LIBRARY_PATH = table.concat(util.uniq(libDirs), ":")
                        elseif hostOs == "windows" then
                            preEnv.PATH = table.concat(util.uniq(libDirs), ";")
                        else
                            preEnv.LD_LIBRARY_PATH = table.concat(util.uniq(libDirs), ":")
                        end
                    end
                    local isService = (m.run_mode == "service")
                    local stdinMode = m.stdin_mode or (isService and "none" or "line")
                    local h = exec.spawn_channel(cmd, {
                        env = preEnv,
                        clean_env = false,
                        pipe_stdin = true,
                        pipe_stdout = true,
                        pipe_stderr = true,
                        pipe_ctrl = true,
                    })
                    local safeA = store.sanitize_key(alias)
                    local proc = {
                        alias = alias,
                        display_alias = alias,
                        port_name = m.name,
                        store_label = "local",
                        is_service = isService,
                        stdin_mode = stdinMode,
                        stdin_closed = (stdinMode == "none"),
                        stdin_eof_pending = false,
                        stdin_queue = "",
                        chan = make_local_channel(h),
                        has_ctrl = true,
                        ctrl_buf = "",
                        ctrl_eof = false,
                        manifest = m,
                        alive = true,
                        exit_code = nil,
                        ready = not isService,
                        muted = false,
                        out_buf = "",
                        err_buf = "",
                        out_eof = false,
                        err_eof = false,
                        out_log = logDir and util.join(logDir, safeA .. ".out.log") or nil,
                        err_log = logDir and util.join(logDir, safeA .. ".err.log") or nil,
                    }
                    if stdinMode == "none" then proc.chan.close_stdin() end
                    procs[#procs + 1] = proc
                    procByAlias[alias] = proc

                    -- Wait for service READY while continuously draining ALL already-running services!
                    if isService then
                        while not proc.ready and not sys.interrupted() and not userQuit do
                            drain_all()
                            if proc.ready then break end
                            local running, code = proc.chan.poll_status()
                            if not running then
                                drain_proc(proc)
                                proc.alive = false
                                proc.exit_code = code
                                if not proc.ready then
                                    error("service '" .. alias .. "' exited before signaling ready (exit " .. tostring(code) .. ")")
                                end
                                break
                            end
                            exec.poll_channels(collect_poll_ids(), 30, false)
                        end
                    end
                end
            end
        end

        -- Select initial single-owner stdin focus (`--focus` > unique task > first input-capable port).
        if runOpts.focus and procByAlias[runOpts.focus] then
            focusedAlias = runOpts.focus
        else
            local inputTasks, inputAny = {}, {}
            for _, p in ipairs(procs) do
                if p.alive and not p.stdin_closed and p.stdin_mode ~= "none" then
                    inputAny[#inputAny + 1] = p.alias
                    if not p.is_service then inputTasks[#inputTasks + 1] = p.alias end
                end
            end
            if #inputTasks == 1 then
                focusedAlias = inputTasks[1]
            elseif #inputAny > 0 then
                focusedAlias = inputAny[1]
            end
        end

        local hasTask = false
        for _, p in ipairs(procs) do
            if not p.is_service then hasTask = true end
        end

        -- Main unified event loop: continuously drain ALL stdout/stderr, route stdin, monitor exits.
        while not sys.interrupted() and not userQuit do
            local wantStdinTop = (not parentStdinEof) and (escapeEnabled or focusedAlias ~= nil)
            if wantStdinTop or #ttyLineBuf > 0 or parentStdinEof then
                consume_parent_stdin()
            end
            flush_stdin_queues()
            drain_all(8)
            dispatch_buffered_stdin()
            flush_stdin_queues()

            local remainingTasks = 0
            local remainingAlive = 0
            for _, p in ipairs(procs) do
                if p.alive then
                    local running, code = p.chan.poll_status()
                    if not running then
                        drain_proc(p)
                        flush_log_buffers()
                        p.alive = false
                        p.exit_code = code
                        handoff_focus_after_exit(p.alias)
                        if code ~= 0 then
                            error((p.is_service and "service" or "task") .. " '" .. tostring(p.display_alias)
                                  .. "' exited with code " .. tostring(code))
                        end
                    else
                        remainingAlive = remainingAlive + 1
                        if not p.is_service then remainingTasks = remainingTasks + 1 end
                    end
                end
            end

            if hasTask and remainingTasks == 0 then break end
            if not hasTask and remainingAlive == 0 then break end

            local wantStdin = (not parentStdinEof) and (escapeEnabled or focusedAlias ~= nil)
            local _, stdinReady = exec.poll_channels(collect_poll_ids(), 40, wantStdin)
            if stdinReady then
                consume_parent_stdin()
                flush_stdin_queues()
            end
        end

        drain_all()
    end)

    stop_all()
    if not okAll then error(runErr, 0) end
    return 0
end

return M
