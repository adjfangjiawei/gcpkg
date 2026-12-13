-- gcpkg.runner -- Pure microkernel multi-store & cross-machine executable port runner.
--
-- Supports:
--   gcpkg run --store <S1> <port1> <port2> --store <S2> <port3> <port4>
--
-- Contract:
--   1. Strict `install`-before-`run`: every port and its `runtime_deps` MUST be
--      installed in its target `--store` beforehand (`gcpkg install --store <S> <port>`).
--      Pass `--install` explicitly to opt in to installing before running.
--   2. Strict compile-time vs runtime separation: `build_deps` are NOT required
--      and NOT loaded into runtime `LD_LIBRARY_PATH` / `ctx.dep(...)`.
--   3. Pre-registered native plugin chaining: `ctx.plugin(portOrPluginName)`
--      loads already-installed `.so` plugins from the store with ABI verification
--      and ZERO recompilation.
--   4. Long-running services (`run_mode: service`): started sequentially so
--      downstream/upstream endpoints chain cleanly via `GCPKG_RUN_SERVICES`,
--      supporting `--keep-alive` and `--duration=SEC`.
--   5. Unified cross-machine stores: remote store URIs are parsed & dispatched
--      purely through registered `remote_transfer` services (zero protocol
--      hardcoding in the microkernel).
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local config = require("gcpkg.config")
local storeMod = require("gcpkg.store")
local features = require("gcpkg.features")
local plugins = require("gcpkg.plugins")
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

-- Parse a store specification via registered `remote_transfer` providers so
-- remote store URIs are never corrupted by `util.abs()`.
function M.parse_store_spec(raw)
    local s = tostring(raw or "")
    for _, entry in ipairs(bus.service_entries("remote_transfer")) do
        local prov = entry.impl
        if type(prov) == "table" and type(prov.parse_target) == "function" then
            local ok, parsed = pcall(prov.parse_target, s)
            if ok and type(parsed) == "table" and parsed.kind and parsed.kind ~= "local" then
                parsed._provider = prov
                return parsed
            end
        end
    end
    return { kind = "local", path = util.abs(s), raw = s }
end

local function add_ports_arg(list, raw)
    for _, tok in ipairs(util.split(tostring(raw or ""), ":")) do
        if tok ~= "" then list[#list + 1] = tok end
    end
end

-- Parse `gcpkg run --store S1 p1 p2 --store S2 p3 p4 [flags...]` into ordered
-- `{ groups = { { store = ..., remote = ..., ports = { ... } }, ... }, opts = ... }`.
function M.parse_run_args(args)
    local groups = {}
    local curGroup = nil
    local opts = {
        requests = {}, options = {}, jobs = gcpkg.sys.nproc(),
        no_cache = false, verbose = false, ready_timeout_ms = 20000,
        auto_install = false, keep_alive = false, duration = nil,
        ports_list = {}, extra_ports = {},
        pass_flags = {},
    }
    local function ensure_group(storePath)
        if storePath ~= nil then
            local target = M.parse_store_spec(storePath)
            if target.kind ~= "local" then
                curGroup = { store = target.raw, remote = target, ports = {} }
            else
                curGroup = { store = target.path, remote = nil, ports = {} }
            end
            groups[#groups + 1] = curGroup
        elseif not curGroup then
            local defStore = config.resolve(nil)
            local target = M.parse_store_spec(defStore)
            if target.kind ~= "local" then
                curGroup = { store = target.raw, remote = target, ports = {} }
            else
                curGroup = { store = target.path, remote = nil, ports = {} }
            end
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
            local v = nextval()
            add_ports_arg(opts.ports_list, v)
            opts.pass_flags[#opts.pass_flags + 1] = "--ports=" .. v
        elseif flag_val(a, "--ports=") then
            local v = flag_val(a, "--ports=")
            add_ports_arg(opts.ports_list, v)
            opts.pass_flags[#opts.pass_flags + 1] = a
        elseif a == "--add-ports" or a == "-P" then
            local v = nextval()
            add_ports_arg(opts.extra_ports, v)
            opts.pass_flags[#opts.pass_flags + 1] = "--add-ports=" .. v
        elseif flag_val(a, "--add-ports=") then
            local v = flag_val(a, "--add-ports=")
            add_ports_arg(opts.extra_ports, v)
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
        elseif a == "--install" then
            opts.auto_install = true
            opts.pass_flags[#opts.pass_flags + 1] = "--install"
        elseif a == "--keep-alive" then
            opts.keep_alive = true
        elseif a == "--duration" then
            opts.duration = tonumber(nextval())
        elseif flag_val(a, "--duration=") then
            opts.duration = tonumber(flag_val(a, "--duration="))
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
    local raw
    if type(opts.ports_list) == "table" and #opts.ports_list > 0 then
        raw = util.deepcopy(opts.ports_list)
    elseif type(opts.ports) == "string" and opts.ports ~= "" then
        raw = util.split(opts.ports, ":")
    else
        raw = port.default_roots()
    end
    if type(opts.extra_ports) == "table" and #opts.extra_ports > 0 then
        raw = util.concat(opts.extra_ports, raw)
    end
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

-- Verify that `portSpec` AND every transitive `runtime_dep` are installed in `st`.
-- Compile-time `build_deps` are intentionally NOT required at runtime!
local function resolve_installed_for_run(st, portSpec, roots, autoInstall, cfg)
    local port = require("gcpkg.port")
    local manifest = port.find_installed(st, portSpec, roots)
    if not manifest then
        if autoInstall == true then
            manifest = port.install_or_backend(portSpec, cfg)
        else
            error("E_NOT_INSTALLED: port '" .. tostring(portSpec) .. "' is not installed in store '" ..
                  st.root .. "' (run: gcpkg install --store '" .. st.root .. "' '" .. tostring(portSpec) .. "')", 0)
        end
    end
    -- Check transitive runtime_deps exist in `st` (never require build_deps).
    local visited = {}
    local function verify_runtime(m)
        if not m or not m.key or visited[m.key] then return end
        visited[m.key] = true
        local rdeps = (type(m.runtime_deps) == "table") and m.runtime_deps or (m.deps or {})
        for _, depKey in ipairs(rdeps) do
            local dm = storeMod.read_manifest(st, depKey)
            if not dm then
                error("E_RUNTIME_DEP_MISSING: runtime dependency '" .. tostring(depKey) .. "' of '" ..
                      tostring(m.name or m.key) .. "' is missing in store '" .. st.root ..
                      "' (run: gcpkg install --store '" .. st.root .. "' '" .. tostring(portSpec) .. "')", 0)
            end
            verify_runtime(dm)
        end
    end
    verify_runtime(manifest)
    return manifest
end

-- Execute a single executable port inside its own isolated store process (`gcpkg _run-one`).
function M.cli_run_one(args)
    local storePath = nil
    local readyFile = nil
    local portSpec = nil
    local opts = {
        requests = {}, options = {}, jobs = gcpkg.sys.nproc(),
        no_cache = false, auto_install = false,
        ports_list = {}, extra_ports = {},
    }
    local i = 1
    while i <= #args do
        local a = args[i]
        local function nextval() i = i + 1; return args[i] end
        if a == "_run-one" then
        elseif a == "--store" then storePath = nextval()
        elseif flag_val(a, "--store=") then storePath = flag_val(a, "--store=")
        elseif a == "--ready-file" then readyFile = nextval()
        elseif flag_val(a, "--ready-file=") then readyFile = flag_val(a, "--ready-file=")
        elseif a == "--ports" then add_ports_arg(opts.ports_list, nextval())
        elseif flag_val(a, "--ports=") then add_ports_arg(opts.ports_list, flag_val(a, "--ports="))
        elseif a == "--add-ports" or a == "-P" then add_ports_arg(opts.extra_ports, nextval())
        elseif flag_val(a, "--add-ports=") then add_ports_arg(opts.extra_ports, flag_val(a, "--add-ports="))
        elseif a == "--share" then opts.share = nextval()
        elseif flag_val(a, "--share=") then opts.share = flag_val(a, "--share=")
        elseif a == "--verbose" or a == "-v" then opts.verbose = true
        elseif a == "--no-cache" then opts.no_cache = true
        elseif a == "--install" then opts.auto_install = true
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
    local manifest = resolve_installed_for_run(st, portSpec, roots, opts.auto_install, cfg)
    local runtimeEnv, runtimeClosure = port.runtime_env({ manifest }, st)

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
        runtime_deps = runtimeClosure,
        runtime_env = runtimeEnv,
        options = optVals,
        option = function(k, def)
            if optVals[k] ~= nil then return optVals[k] end
            return def
        end,
        services = servicesMeta,
        service = function(svcName)
            for _, s in ipairs(servicesMeta) do
                if type(s) == "table" and (s.service == svcName or s.port_name == svcName) then
                    return s
                end
            end
            return nil
        end,
        dep = function(depName)
            local canonDep = port.resolve_name(depName, roots)
            for _, m in ipairs(runtimeClosure) do
                if m.name == depName or m.name == canonDep or m.key == depName then
                    return m
                end
            end
            return nil
        end,
        plugin = function(nameOrPort, popts)
            local canon = port.resolve_name(nameOrPort, roots)
            if plugins.find_in_store(canon, st) then
                return plugins.use(canon, st, popts)
            end
            return plugins.use(nameOrPort, st, popts)
        end,
        ready = function(payload)
            local body = type(payload) == "table" and util.deepcopy(payload) or { ready = true }
            body.port_name = info.name
            body.store = effStore
            local encoded = json.encode(body)
            if readyFile and readyFile ~= "" then
                fs.write(readyFile, encoded)
            end
            if gcpkg.sys.getenv("GCPKG_READY_STDOUT") == "1" then
                io.stdout:write("GCPKG_READY_JSON:" .. encoded .. "\n")
                io.stdout:flush()
            end
        end,
        load_plugin = function(spec)
            return plugins.load(spec)
        end,
        exec = gcpkg.exec,
        capture = gcpkg.capture,
        log = log,
    }

    local rc = info.spec.run(ctx)
    if type(rc) == "number" then return rc end
    return 0
end

local function now_sec()
    if gcpkg.sys.now then return gcpkg.sys.now() end
    return os.time()
end

-- Orchestrate multi-store & cross-machine executable port execution:
--   gcpkg run --store S1 port1 port2 --store S2 port3 port4
function M.cli_run(args)
    local groups, opts = M.parse_run_args(args)
    if opts.verbose then gcpkg.sys.set_verbose(true) end

    local totalPorts = 0
    for _, g in ipairs(groups) do totalPorts = totalPorts + #g.ports end
    if totalPorts == 0 then
        error("gcpkg run: specify at least one executable port (e.g. `gcpkg run --store S1 p1 --store S2 p2`)")
    end

    -- Configure primary boundary on the first local store (or default store if all remote).
    local primaryLocalStore = nil
    for _, g in ipairs(groups) do
        if not g.remote then
            primaryLocalStore = g.store
            break
        end
    end
    if not primaryLocalStore then
        primaryLocalStore = util.abs(config.resolve(nil))
    end
    paths.configure(primaryLocalStore)
    local localStores = {}
    for _, g in ipairs(groups) do
        if not g.remote then
            paths.allow_root(g.store)
            localStores[g.store] = storeMod.new(g.store)
        end
    end
    local roots = resolve_roots(opts)
    local port = require("gcpkg.port")

    -- Classify all requested ports across all stores into `services` and `tasks`,
    -- and perform strict `install`-before-`run` pre-flight check on every local port!
    local services, tasks = {}, {}
    for gIdx, g in ipairs(groups) do
        for pIdx, pSpec in ipairs(g.ports) do
            local meta = inspect_executable_port(pSpec, roots)
            local rtEnv = {}
            if not g.remote then
                local st = localStores[g.store]
                local cfg = {
                    store = st, ports = roots, requests = opts.requests, options = opts.options,
                    jobs = opts.jobs, no_cache = opts.no_cache, share = opts.share or gcpkg.sys.share(),
                }
                local manifest = resolve_installed_for_run(st, pSpec, roots, opts.auto_install, cfg)
                rtEnv = port.runtime_env({ manifest }, st)
            end
            local item = {
                group_index = gIdx,
                port_index = pIdx,
                store = g.store,
                remote = g.remote,
                spec_arg = pSpec,
                name = meta.name,
                run_mode = meta.run_mode,
                runtime_env = rtEnv,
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
    local readyDir = util.join(primaryLocalStore, ".gcpkg", "run-" .. runId)
    fs.mkdirs(readyDir)

    local spawned = {}
    local readyInfos = {}

    local function build_child_cmd(item, readyFile, extraEnv)
        local storeArg = item.remote and item.remote.path or item.store
        local childArgs = { "_run-one", "--store=" .. storeArg }
        if readyFile and not item.remote then
            childArgs[#childArgs + 1] = "--ready-file=" .. readyFile
        end
        for _, fl in ipairs(opts.pass_flags) do childArgs[#childArgs + 1] = fl end
        childArgs[#childArgs + 1] = item.spec_arg
        if item.remote then
            local prov = item.remote._provider
            assert(prov and type(prov.build_remote_run_cmd) == "function",
                "gcpkg run: remote transfer provider '" .. tostring(item.remote.scheme) ..
                "' does not implement build_remote_run_cmd()")
            return prov.build_remote_run_cmd(item.remote, childArgs, { env = extraEnv or {} })
        end
        return util.concat({ exe }, childArgs)
    end

    local function cleanup()
        for idx = #spawned, 1, -1 do
            local s = spawned[idx]
            if s.pid and s.pid > 0 then
                pcall(gcpkg.sys.stop_pid, s.pid, 2000)
            end
        end
        pcall(fs.rm, readyDir)
    end

    local function wait_services_until_done()
        local stopAt = (opts.duration and opts.duration > 0) and (now_sec() + opts.duration) or nil
        if stopAt then
            log.step(string.format("services running (will stop cleanly after %.1fs)...", opts.duration))
        else
            log.step("services running in long-running mode (press Ctrl+C to stop)...")
        end
        while true do
            if stopAt and now_sec() >= stopAt then
                log.step("duration elapsed; stopping services cleanly")
                break
            end
            local anyRunning = false
            for _, s in ipairs(spawned) do
                local running = gcpkg.sys.poll_pid(s.pid)
                if running then anyRunning = true end
            end
            if not anyRunning then break end
            gcpkg.sys.sleep_ms(50)
        end
    end

    local okRun, exitCodeOrErr = pcall(function()
        -- 1. Launch `service` ports sequentially in CLI order so each service receives
        --    previously started services' live endpoints in `GCPKG_RUN_SERVICES`!
        for idx, svc in ipairs(services) do
            local rf = util.join(readyDir, "svc-" .. tostring(idx) .. ".ready.json")
            local svcEnv = util.merge(svc.runtime_env or {}, {
                GCPKG_RUN_SERVICES = json.encode(readyInfos),
            })
            if svc.remote then
                svcEnv.GCPKG_READY_STDOUT = "1"
            end
            log.step(string.format("starting service %s (store=%s)", svc.name, svc.store))
            local pid = gcpkg.sys.spawn_bg({
                cmd = build_child_cmd(svc, rf, svcEnv),
                env = svc.remote and {} or svcEnv,
            })
            local rec = { item = svc, pid = pid, ready_file = rf }
            spawned[#spawned + 1] = rec

            -- Wait for this service to become ready before launching downstream/upstream stages.
            if not svc.remote then
                local deadline = now_sec() + (opts.ready_timeout_ms / 1000.0)
                while not fs.isfile(rf) do
                    local running, rc = gcpkg.sys.poll_pid(pid)
                    if not running then
                        error("service port '" .. svc.name .. "' exited before becoming ready (exit " .. tostring(rc) .. ")")
                    end
                    if now_sec() >= deadline then
                        error("timed out waiting for service port '" .. svc.name .. "' to become ready")
                    end
                    gcpkg.sys.sleep_ms(20)
                end
                local raw = fs.read(rf) or "{}"
                local okJ, info = pcall(json.decode, raw)
                readyInfos[#readyInfos + 1] = (okJ and type(info) == "table") and info
                    or { port_name = svc.name, service = svc.name, store = svc.store }
            else
                readyInfos[#readyInfos + 1] = { port_name = svc.name, service = svc.name, store = svc.store, remote = true }
            end
            log.step(string.format("service ready: %s (pid=%d, store=%s)", svc.name, pid, svc.store))
        end

        -- 2. If ONLY services were requested (no tasks), run as long-running services.
        if #tasks == 0 then
            wait_services_until_done()
            return 0
        end

        -- 3. Execute each foreground `task` port in its own store with live service metadata.
        local svcEnvJson = json.encode(readyInfos)
        local finalRc = 0
        for _, t in ipairs(tasks) do
            local taskEnv = util.merge(t.runtime_env or {}, { GCPKG_RUN_SERVICES = svcEnvJson })
            log.step(string.format("running task %s (store=%s)", t.name, t.store))
            local rc = gcpkg.sys.exec({
                cmd = build_child_cmd(t, nil, taskEnv),
                env = t.remote and {} or taskEnv,
            })
            if rc ~= 0 then
                finalRc = rc
                error("task port '" .. t.name .. "' failed with exit code " .. tostring(rc))
            end
        end

        -- 4. If `--keep-alive` was requested, keep services running after tasks complete!
        if opts.keep_alive and #spawned > 0 then
            wait_services_until_done()
        end
        return finalRc
    end)

    cleanup()
    if not okRun then error(exitCodeOrErr, 0) end
    return exitCodeOrErr or 0
end

return M
