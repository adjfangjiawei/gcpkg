-- gcpkg.runner -- Pure microkernel multi-store executable port runner.
--
-- Supports:
--   gcpkg run --store <S1> <port1> <port2> --store <S2> <port3> <port4>
--
-- Executable port contract:
--   * `features.yaml` sets `executable: true` and optional `run_mode: service | task`
--     (defaults to `"task"`).
--   * `build.lua` defines `run(ctx)` (and standard `build(ctx)` to install/compile
--     its binaries or native `.so` plugins into `ctx.prefix`).
--   * Service ports run concurrently in isolated child processes (each bound strictly
--     to its own `--store` R20 root!) via `gcpkg.sys.spawn_bg`, signal readiness via
--     `ctx.ready(infoTable)`, and are cleanly torn down via `gcpkg.sys.stop_pid` once
--     all foreground `task` ports complete.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local config = require("gcpkg.config")
local storeMod = require("gcpkg.store")
local features = require("gcpkg.features")
local bus = require("gcpkg.bus")
local log = require("gcpkg.log")

local M = {}

local function flag_val(arg, prefix)
    if util.startswith(arg, prefix) then return arg:sub(#prefix + 1) end
    return nil
end

local function add_option(optionsTbl, spec)
    local okOpt, optMod = pcall(require, "gcpkg.options")
    if okOpt and optMod and type(optMod.add_cli) == "function" then
        optMod.add_cli(optionsTbl, spec)
        return
    end
    local portName, rest = tostring(spec):match("^([^:]+):(.+)$")
    if not portName then portName, rest = "*", tostring(spec) end
    local k, v = rest:match("^([^=]+)=(.*)$")
    if k then
        optionsTbl[portName] = optionsTbl[portName] or {}
        optionsTbl[portName][k] = v
    end
end

-- Parse `gcpkg run --store S1 p1 p2 --store S2 p3 p4 [flags...]` into ordered
-- `{ groups = { { store = ..., ports = { ... } }, ... }, opts = ... }`.
function M.parse_run_args(args)
    local groups = {}
    local curGroup = nil
    local opts = {
        requests = {}, options = {}, jobs = gcpkg.sys.nproc(),
        no_cache = false, verbose = false, ready_timeout_ms = 15000,
        pass_flags = {},
    }
    local function ensure_group(storePath)
        if storePath ~= nil then
            curGroup = { store = util.abs(storePath), ports = {} }
            groups[#groups + 1] = curGroup
        elseif not curGroup then
            local defStore = config.resolve(nil)
            curGroup = { store = util.abs(defStore), ports = {} }
            groups[#groups + 1] = curGroup
        end
        return curGroup
    end

    local i = 1
    local skippedCmd = false
    while i <= #args do
        local a = args[i]
        local function nextval()
            i = i + 1
            if not args[i] then error("gcpkg run: missing value for " .. a) end
            return args[i]
        end
        if not skippedCmd and a == "run" then
            skippedCmd = true
        elseif a == "--store" then
            ensure_group(nextval())
        elseif flag_val(a, "--store=") then
            ensure_group(flag_val(a, "--store="))
        elseif a == "--ports" then
            opts.ports = nextval()
            opts.pass_flags[#opts.pass_flags + 1] = "--ports=" .. opts.ports
        elseif flag_val(a, "--ports=") then
            opts.ports = flag_val(a, "--ports=")
            opts.pass_flags[#opts.pass_flags + 1] = a
        elseif a == "--share" then
            opts.share = nextval()
            opts.pass_flags[#opts.pass_flags + 1] = "--share=" .. opts.share
        elseif flag_val(a, "--share=") then
            opts.share = flag_val(a, "--share=")
            opts.pass_flags[#opts.pass_flags + 1] = a
        elseif a == "--verbose" or a == "-v" then
            opts.verbose = true
            opts.pass_flags[#opts.pass_flags + 1] = "--verbose"
        elseif a == "--no-cache" then
            opts.no_cache = true
            opts.pass_flags[#opts.pass_flags + 1] = "--no-cache"
        elseif a == "-f" or a == "--feature" then
            local v = nextval()
            features.add_request(opts.requests, v)
            opts.pass_flags[#opts.pass_flags + 1] = "--feature=" .. v
        elseif flag_val(a, "--feature=") then
            features.add_request(opts.requests, flag_val(a, "--feature="))
            opts.pass_flags[#opts.pass_flags + 1] = a
        elseif a == "-o" or a == "--option" then
            local v = nextval()
            add_option(opts.options, v)
            opts.pass_flags[#opts.pass_flags + 1] = "--option=" .. v
        elseif flag_val(a, "--option=") then
            add_option(opts.options, flag_val(a, "--option="))
            opts.pass_flags[#opts.pass_flags + 1] = a
        elseif flag_val(a, "--ready-timeout=") then
            opts.ready_timeout_ms = tonumber(flag_val(a, "--ready-timeout=")) or opts.ready_timeout_ms
        elseif a == "-j" or a == "--jobs" then
            opts.jobs = tonumber(nextval()) or opts.jobs
        elseif flag_val(a, "--jobs=") then
            opts.jobs = tonumber(flag_val(a, "--jobs=")) or opts.jobs
        elseif a:sub(1, 1) == "-" then
            opts.pass_flags[#opts.pass_flags + 1] = a
        else
            local g = ensure_group(nil)
            g.ports[#g.ports + 1] = a
        end
        i = i + 1
    end
    return groups, opts
end

local function resolve_roots(opts)
    local port = require("gcpkg.port")
    local raw = opts.ports and util.split(opts.ports, ":") or port.default_roots()
    local roots = port.expand_roots(util.map(raw, function(r) return util.abs(r) end))
    port.set_roots(roots)
    return roots
end

local function inspect_executable_port(portSpec, roots)
    local port = require("gcpkg.port")
    local rawName = tostring(portSpec):match("^([^@%[]+)") or tostring(portSpec)
    local dir, canon = port.find(rawName, roots)
    if not dir then
        error("gcpkg run: executable port '" .. rawName .. "' not found")
    end
    local fspec = port.features_file(dir) or {}
    local spec = port.load(dir)
    local isExec = (fspec.executable == true) or (spec.executable == true) or (type(spec.run) == "function")
    if not isExec or type(spec.run) ~= "function" then
        error("gcpkg run: port '" .. canon .. "' is not an executable port (missing `executable: true` or `run(ctx)` in build.lua)")
    end
    local mode = tostring(fspec.run_mode or spec.run_mode or "task"):lower()
    if mode ~= "service" and mode ~= "task" then
        error("gcpkg run: port '" .. canon .. "' has invalid run_mode='" .. mode .. "' (expected 'service' or 'task')")
    end
    return {
        spec_arg = portSpec,
        name = canon,
        dir = dir,
        fspec = fspec,
        spec = spec,
        run_mode = mode,
    }
end

-- Execute a single executable port inside its own isolated store process (`gcpkg _run-one`).
function M.cli_run_one(args)
    local storePath = nil
    local readyFile = nil
    local portSpec = nil
    local opts = { requests = {}, options = {}, jobs = gcpkg.sys.nproc(), no_cache = false }
    local i = 1
    while i <= #args do
        local a = args[i]
        local function nextval() i = i + 1; return args[i] end
        if a == "_run-one" then
        elseif a == "--store" then storePath = nextval()
        elseif flag_val(a, "--store=") then storePath = flag_val(a, "--store=")
        elseif a == "--ready-file" then readyFile = nextval()
        elseif flag_val(a, "--ready-file=") then readyFile = flag_val(a, "--ready-file=")
        elseif a == "--ports" then opts.ports = nextval()
        elseif flag_val(a, "--ports=") then opts.ports = flag_val(a, "--ports=")
        elseif a == "--share" then opts.share = nextval()
        elseif flag_val(a, "--share=") then opts.share = flag_val(a, "--share=")
        elseif a == "--verbose" or a == "-v" then opts.verbose = true
        elseif a == "--no-cache" then opts.no_cache = true
        elseif flag_val(a, "--feature=") then features.add_request(opts.requests, flag_val(a, "--feature="))
        elseif flag_val(a, "--option=") then add_option(opts.options, flag_val(a, "--option="))
        elseif a:sub(1, 1) ~= "-" and not portSpec then portSpec = a
        end
        i = i + 1
    end

    if opts.verbose then gcpkg.sys.set_verbose(true) end
    local effStore = util.abs(storePath or config.resolve(nil))
    paths.configure(effStore)
    if readyFile and readyFile ~= "" then
        paths.allow_root(util.dirname(util.abs(readyFile)))
    end

    local roots = resolve_roots(opts)
    local st = storeMod.new(effStore)
    bus.emit("cli_prepare", opts, { store = st, roots = roots })

    assert(portSpec and portSpec ~= "", "_run-one: missing port name")
    local info = inspect_executable_port(portSpec, roots)
    local port = require("gcpkg.port")
    local cfg = {
        store = st, ports = roots, requests = opts.requests, options = opts.options,
        jobs = opts.jobs, no_cache = opts.no_cache, share = opts.share or gcpkg.sys.share(),
    }
    local manifest = port.install_or_backend(portSpec, cfg)

    -- Resolve effective option values (features.yaml defaults + CLI `-o`).
    local optVals = {}
    local okOpt, optionsMod = pcall(require, "gcpkg.options")
    if okOpt and optionsMod then
        local portOpts = optionsMod.for_port(opts.options, info.name)
        local mopts = optionsMod.resolve_manifest(info.fspec, info.name, portOpts)
        for k, v in pairs(mopts.values or {}) do optVals[k] = v end
        for k, v in pairs(portOpts.custom or {}) do optVals[k] = v end
    end

    local servicesMeta = {}
    local rawSvc = gcpkg.sys.getenv("GCPKG_RUN_SERVICES")
    if type(rawSvc) == "string" and rawSvc ~= "" then
        local okJ, decoded = pcall(json.decode, rawSvc)
        if okJ and type(decoded) == "table" then servicesMeta = decoded end
    end

    local ctx = {
        name = info.name,
        version = manifest.version,
        run_mode = info.run_mode,
        port_dir = info.dir,
        prefix = manifest.prefix,
        store = st,
        manifest = manifest,
        options = optVals,
        option = function(k, def)
            if optVals[k] ~= nil then return optVals[k] end
            return def
        end,
        services = servicesMeta,
        ready = function(payload)
            if readyFile and readyFile ~= "" then
                local body = type(payload) == "table" and util.deepcopy(payload) or { ready = true }
                body.port_name = info.name
                body.store = effStore
                fs.write(readyFile, json.encode(body))
            end
        end,
        load_plugin = function(spec)
            return require("gcpkg.plugins").load(spec)
        end,
        exec = gcpkg.exec,
        capture = gcpkg.capture,
        log = log,
    }

    local rc = info.spec.run(ctx)
    if type(rc) == "number" then return rc end
    return 0
end

-- Orchestrate multi-store executable port execution:
--   gcpkg run --store S1 port1 port2 --store S2 port3 port4
function M.cli_run(args)
    local groups, opts = M.parse_run_args(args)
    if opts.verbose then gcpkg.sys.set_verbose(true) end

    local totalPorts = 0
    for _, g in ipairs(groups) do totalPorts = totalPorts + #g.ports end
    if totalPorts == 0 then
        error("gcpkg run: specify at least one executable port (e.g. `gcpkg run --store S1 p1 --store S2 p2`)")
    end

    -- Configure primary boundary on the first group's store and allow sibling stores.
    paths.configure(groups[1].store)
    for _, g in ipairs(groups) do
        paths.allow_root(g.store)
        storeMod.new(g.store)
    end
    local roots = resolve_roots(opts)

    -- Classify all requested ports across all stores into `services` and `tasks`.
    local services, tasks = {}, {}
    for gIdx, g in ipairs(groups) do
        for pIdx, pSpec in ipairs(g.ports) do
            local meta = inspect_executable_port(pSpec, roots)
            local item = {
                group_index = gIdx,
                port_index = pIdx,
                store = g.store,
                spec_arg = pSpec,
                name = meta.name,
                run_mode = meta.run_mode,
            }
            if meta.run_mode == "service" then
                services[#services + 1] = item
            else
                tasks[#tasks + 1] = item
            end
        end
    end

    local exe = assert(gcpkg.exe and gcpkg.exe ~= "" and gcpkg.exe, "gcpkg run: gcpkg.exe path unavailable")
    local runId = tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
    local readyDir = util.join(groups[1].store, ".gcpkg", "run-" .. runId)
    fs.mkdirs(readyDir)

    local spawned = {}
    local readyInfos = {}

    local function build_child_cmd(item, readyFile)
        local cmd = { exe, "_run-one", "--store=" .. item.store }
        if readyFile then cmd[#cmd + 1] = "--ready-file=" .. readyFile end
        for _, fl in ipairs(opts.pass_flags) do cmd[#cmd + 1] = fl end
        cmd[#cmd + 1] = item.spec_arg
        return cmd
    end

    local function cleanup()
        for _, s in ipairs(spawned) do
            if s.pid and s.pid > 0 then
                pcall(gcpkg.sys.stop_pid, s.pid, 2000)
            end
        end
        pcall(fs.rm, readyDir)
    end

    local okRun, exitCodeOrErr = pcall(function()
        -- 1. Launch all `service` ports concurrently in their respective stores!
        for idx, svc in ipairs(services) do
            local rf = util.join(readyDir, "svc-" .. tostring(idx) .. ".ready.json")
            log.step(string.format("starting service %s (store=%s)", svc.name, svc.store))
            local pid = gcpkg.sys.spawn_bg({
                cmd = build_child_cmd(svc, rf),
                env = {},
            })
            spawned[#spawned + 1] = { item = svc, pid = pid, ready_file = rf }
        end

        -- 2. Wait for every service to signal readiness (or fail fast on crash).
        if #spawned > 0 then
            local deadline = (gcpkg.sys.now and gcpkg.sys.now() or os.time()) + (opts.ready_timeout_ms / 1000.0)
            for _, s in ipairs(spawned) do
                while not fs.isfile(s.ready_file) do
                    local running, rc = gcpkg.sys.poll_pid(s.pid)
                    if not running then
                        error("service port '" .. s.item.name .. "' exited before becoming ready (exit " .. tostring(rc) .. ")")
                    end
                    local now = (gcpkg.sys.now and gcpkg.sys.now() or os.time())
                    if now >= deadline then
                        error("timed out waiting for service port '" .. s.item.name .. "' to become ready")
                    end
                    gcpkg.sys.sleep_ms(20)
                end
                local raw = fs.read(s.ready_file) or "{}"
                local okJ, info = pcall(json.decode, raw)
                readyInfos[#readyInfos + 1] = (okJ and type(info) == "table") and info or { port = s.item.name, store = s.item.store }
                log.step(string.format("service ready: %s (pid=%d, store=%s)", s.item.name, s.pid, s.item.store))
            end
        end

        -- 3. If ONLY services were requested (no tasks), wait until services exit.
        if #tasks == 0 then
            while true do
                local anyRunning = false
                for _, s in ipairs(spawned) do
                    local running = gcpkg.sys.poll_pid(s.pid)
                    if running then anyRunning = true end
                end
                if not anyRunning then break end
                gcpkg.sys.sleep_ms(50)
            end
            return 0
        end

        -- 4. Execute each foreground `task` port in its own store with live service metadata.
        local svcEnvJson = json.encode(readyInfos)
        local finalRc = 0
        for _, t in ipairs(tasks) do
            log.step(string.format("running task %s (store=%s)", t.name, t.store))
            local rc = gcpkg.sys.exec({
                cmd = build_child_cmd(t, nil),
                env = { GCPKG_RUN_SERVICES = svcEnvJson },
            })
            if rc ~= 0 then
                finalRc = rc
                error("task port '" .. t.name .. "' failed with exit code " .. tostring(rc))
            end
        end
        return finalRc
    end)

    cleanup()
    if not okRun then error(exitCodeOrErr, 0) end
    return exitCodeOrErr or 0
end

return M
