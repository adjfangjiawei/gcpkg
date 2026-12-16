-- gcpkg.cli -- Pure Microkernel Command Dispatcher (ZERO domain commands hardcoded).
--
-- Microkernel invariants:
--   - ZERO `bus.activate_roots()`! Empty store = 0 active plugins.
--   - Core commands: install, uninstall, list, info, ports, graph, features, versions,
--     check, run, store, config, gc, verify, help, _run-one, _plugin-host, _host-probe.
--   - Any domain command (build, init, migrate, relocate, flash, ...) is dispatched
--     strictly to plugins installed in the active `--store`; otherwise fails with
--     `E_COMMAND_NOT_INSTALLED`.
--   - Remote `--store <scheme>://...` requires an installed `@store:<scheme>` provider
--     in the control store; otherwise fails immediately with `E_STORE_PROTOCOL_NOT_INSTALLED`.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local config = require("gcpkg.config")
local store = require("gcpkg.store")
local bus = require("gcpkg.bus")
local abi = require("gcpkg.abi")
local features = require("gcpkg.features")
local graph = require("gcpkg.graph")
local port = require("gcpkg.port")
local plugins = require("gcpkg.plugins")
local runner = require("gcpkg.runner")
local inspect = require("gcpkg.inspect")
local safety = require("gcpkg.safety")
local formal = require("gcpkg.formal")
local trace = require("gcpkg.trace")
local log = require("gcpkg.log")
local sys = gcpkg.sys
local M = {}

local function print_help(st)
    print("gcpkg " .. tostring(gcpkg.version) .. " (pure microkernel runtime & package substrate)")
    print("")
    print("Core commands:")
    print("  install <port>...       Plan 4-tuple DAG and install port(s) into --store (--safe / --dry-run supported)")
    print("  uninstall <port>...     Cleanly remove port(s) & slot artifacts (--safe/--cascade/--autoremove/--all/--purge-host/--dry-run)")
    print("  audit [all|bins|dirs|perms|safety]  Full Store audit: managed commands (store vs system), typed dirs, permissions table, safety")
    print("  search <query>...       Fuzzy search ports across local roots & configured registries")
    print("  examples [query]...     Search declared real-software examples by functionality/tags (--tag/--port/--root/--missing/--json)")
    print("  list [query]            List installed ports (supports --mode/--profile/--scope/--orphans/--broken)")
    print("  artifacts [port...]     List ALL coexisting artifacts across one or more --store(s) with full settings")
    print("  info <port|key>         Show complete artifact metadata, dependency graph (--tree/--full), and files (--files)")
    print("  tree <port|key>         Show complete recursive dependency & structural tree (--files/--runtime-only/--build-only/--depth)")
    print("  files <port|key>        Show artifact directory/file structure tree & disk size (--recursive/--depth)")
    print("  why|rdeps <port|key>    Reverse-dependency impact tree: who depends on this exact artifact")
    print("  diff <keyA> <keyB>      Compare two artifacts across all fingerprint dims & optional --files (single or dual --store)")
    print("  owns <pattern>          Reverse lookup: which installed artifact(s) provide a file, library, or binary")
    print("  explain <port>...       Explain exact 4-tuple selection & REUSE vs BUILD_NEW without building (--tree)")
    print("  logs [port|key]         Inspect build logs in <store>/logs/ (--tail N)")
    print("  ports [query]           List or fuzzy-filter discovered ports (--root plugins|sys-ports|ports)")
    print("  graph <port>...         Print 4-tuple dependency DAG (pure features.yaml; --tree/--explain)")
    print("  features <port>         Show installation modes and features of a port")
    print("  versions <port>         Show version and version_range of a port")
    print("  check                   Validate ports (schema: 2, behavior lua, deps, atomic gates)")
    print("  run [--store S] p...    Run installed executable port(s) with log capture & focus routing")
    print("  store [show|set|unset|use|pin|status|pins|diff] Manage store, active slots, health & cross-store diff")
    print("  config [show|get|set|provider|mode|pin] Manage store-scoped config, providers, modes & pins")
    print("  gc [--prune] [--clean-build] [--cache] [--registry-cache] [--dry-run] Clean stale/orphaned store artifacts (lease-safe)")
    print("  verify                  Verify store manifests, prefixes, host_id/liveness, closures, pins, and hashes")
    print("  help                    Show this help message")
    print("")
    print("Universal formal verification flag (works on ANY command: install, run, uninstall, gc, verify, <plugin-cmd>, ...):")
    print("  --formal-test           Run command with zero real side effects under kernel Seccomp-BPF/JobObject guard")
    print("                          (supports --env/--if/--target/--matrix/--preset/--fault/--fault-matrix/--all-modes/--all-features/--discover-all/--sim-remote/--remote-matrix/--require-formal-hook/--json)")

    if st then
        local scope = bus.load_installed(st)
        local cmds = util.keys(scope.commands)
        if #cmds > 0 then
            print("")
            print("Installed plugin commands (in " .. st.root .. "):")
            for _, c in ipairs(cmds) do
                local item = scope.commands[c]
                print(string.format("  %-22s %s [%s]", c, item.summary or "", item.owner_id or ""))
            end
        end
    end
end

-- Parse global flags before/around subcommand (preserving raw args for `run` and plugin commands).
local function parse_args(argv)
    local opts = {
        store = nil,
        stores = {},
        control_store = nil,
        ports = {},
        providers = {},
        pins = {},
        features = {},
        mode = nil,
        overrides = {},
        target = nil,
        profile = nil,
        scope_filter = nil,
        version_filter = nil,
        force = false,
        offline = false,
        allow_host_install = false,
        allow_network_build = false,
        allow_insecure_registry = false,
        verbose = false,
        trace = nil,           -- nil=auto (enabled on install/uninstall/gc/verify unless --json), true=--trace, false=--no-trace
        trace_verbose = false, -- true when explicit --trace passed (logs every sub-phase transition)
        trace_interval_ms = 1000,
        dry_run = false,
        prune = false,
        clean_build = false,
        clean_cache = false,
        clean_registry_cache = false,
        cascade = false,
        autoremove = false,
        all = false,
        tree = false,
        files = false,
        full = false,
        runtime_only = false,
        build_only = false,
        expand_shared = false,
        explain = false,
        orphans = false,
        broken = false,
        depth = nil,
        tail = nil,
        keep_src = false,
        keep_logs = false,
        purge_host = false,
        purge_host_transitive = false,
        strict_purge_host = false,
        installed_only = false,
        root = nil,
        tag = nil,
        port_filter = nil,
        missing = false,
        limit = nil,
        json = false,
        frozen = false,
        safe = false,
        retention_intent = nil,
        policy = nil,
        build_id = nil,
        verify_metadata = false,
        verify_content = false,
        verify_runtime = false,
        verify_development = false,
        verify_bindings = false,
        envs = {},
        counterfactuals = {},
        matrices = {},
        preset = nil,
        preset_file = nil,
        all_modes = false,
        all_features = false,
        all_ports = false,
        discover_all = false,
        require_formal_hook = false,
        faults = {},
        fault_matrix = false,
        sim_remotes = {},
        remote_matrix = false,
        fail_fast = false,
        formal_test = false,
        run_formal_argv = nil,
    }
    local cmd = nil
    local rest = {}
    local rawAfterCmd = {}
    local i = 1

    while i <= #argv do
        local a = argv[i]
        if not cmd and not util.startswith(a, "-") then
            cmd = a
            for j = i + 1, #argv do rawAfterCmd[#rawAfterCmd + 1] = argv[j] end
            if cmd == "run" or cmd == "_run-one" or cmd == "_plugin-host" then
                break
            end
        elseif a == "--store" then
            i = i + 1
            if argv[i] then
                opts.stores[#opts.stores + 1] = argv[i]
                if not opts.store then opts.store = argv[i] end
            end
        elseif util.startswith(a, "--store=") then
            local sv = a:sub(9)
            opts.stores[#opts.stores + 1] = sv
            if not opts.store then opts.store = sv end
        elseif a == "--control-store" then
            i = i + 1; opts.control_store = argv[i]
        elseif util.startswith(a, "--control-store=") then
            opts.control_store = a:sub(17)
        elseif a == "--ports" then
            i = i + 1; opts.ports[#opts.ports + 1] = argv[i]
        elseif util.startswith(a, "--ports=") then
            opts.ports[#opts.ports + 1] = a:sub(9)
        elseif a == "--provider" then
            i = i + 1
            local k, v = tostring(argv[i] or ""):match("^([^=]+)=(.+)$")
            if k then opts.providers[k] = v end
        elseif util.startswith(a, "--provider=") then
            local k, v = a:sub(12):match("^([^=]+)=(.+)$")
            if k then opts.providers[k] = v end
        elseif a == "--mode" then
            i = i + 1
            local rawM = tostring(argv[i] or "")
            local mp, mv = rawM:match("^([^=]+)=(.+)$")
            if mp and mv then
                opts.overrides[mp] = util.merge(opts.overrides[mp] or {}, { mode = mv })
            else
                opts.mode = rawM
            end
        elseif util.startswith(a, "--mode=") then
            local rawM = a:sub(8)
            local mp, mv = rawM:match("^([^=]+)=(.+)$")
            if mp and mv then
                opts.overrides[mp] = util.merge(opts.overrides[mp] or {}, { mode = mv })
            else
                opts.mode = rawM
            end
        elseif a == "--pin" then
            i = i + 1
            local pk, pv = tostring(argv[i] or ""):match("^([^=]+)=(.+)$")
            if pk and pv then opts.pins[pk] = pv end
        elseif util.startswith(a, "--pin=") then
            local pk, pv = a:sub(7):match("^([^=]+)=(.+)$")
            if pk and pv then opts.pins[pk] = pv end
        elseif a == "--opt" then
            i = i + 1
            local op, okk, ovv = tostring(argv[i] or ""):match("^([^:]+):([^=]+)=(.*)$")
            if op and okk then
                opts.overrides[op] = util.merge(opts.overrides[op] or {}, { [okk] = ovv })
            end
        elseif util.startswith(a, "--opt=") then
            local op, okk, ovv = a:sub(7):match("^([^:]+):([^=]+)=(.*)$")
            if op and okk then
                opts.overrides[op] = util.merge(opts.overrides[op] or {}, { [okk] = ovv })
            end
        elseif a == "--version" then
            if not cmd then
                cmd = "version"
            else
                i = i + 1
                local rawV = tostring(argv[i] or "")
                local vp, vv = rawV:match("^([^=]+)=(.+)$")
                if vp and vv then
                    opts.overrides[vp] = util.merge(opts.overrides[vp] or {}, { version = vv })
                elseif rawV ~= "" then
                    opts.version_filter = rawV
                end
            end
        elseif util.startswith(a, "--version=") then
            local rawV = a:sub(11)
            local vp, vv = rawV:match("^([^=]+)=(.+)$")
            if vp and vv then
                opts.overrides[vp] = util.merge(opts.overrides[vp] or {}, { version = vv })
            elseif rawV ~= "" then
                opts.version_filter = rawV
            end
        elseif a == "--feature" or a == "-f" then
            i = i + 1; opts.features[#opts.features + 1] = argv[i]
        elseif util.startswith(a, "--feature=") then
            opts.features[#opts.features + 1] = a:sub(11)
        elseif a == "--target" then
            i = i + 1; opts.target = argv[i]
        elseif util.startswith(a, "--target=") then
            opts.target = a:sub(10)
        elseif a == "--profile" then
            i = i + 1; opts.profile = argv[i]
        elseif util.startswith(a, "--profile=") then
            opts.profile = a:sub(11)
        elseif a == "--scope" then
            i = i + 1; opts.scope_filter = argv[i]
        elseif util.startswith(a, "--scope=") then
            opts.scope_filter = a:sub(9)
        elseif a == "--depth" then
            i = i + 1; opts.depth = tonumber(argv[i])
        elseif util.startswith(a, "--depth=") then
            opts.depth = tonumber(a:sub(9))
        elseif a == "--tail" then
            i = i + 1; opts.tail = tonumber(argv[i])
        elseif util.startswith(a, "--tail=") then
            opts.tail = tonumber(a:sub(8))
        elseif a == "--jobs" or a == "-j" then
            i = i + 1; opts.jobs = tonumber(argv[i]) or 1
        elseif a:match("^%-j(%d+)$") then
            opts.jobs = tonumber(a:match("^%-j(%d+)$")) or 1
        elseif util.startswith(a, "--jobs=") then
            opts.jobs = tonumber(a:sub(8)) or 1
        elseif a == "--force" then
            opts.force = true
        elseif a == "--frozen" then
            opts.frozen = true
        elseif a == "--safe" then
            opts.safe = true
        elseif a == "--retention-intent" then
            i = i + 1; opts.retention_intent = argv[i]
        elseif util.startswith(a, "--retention-intent=") then
            opts.retention_intent = a:sub(20)
        elseif a == "--policy" then
            i = i + 1; opts.policy = argv[i]
        elseif util.startswith(a, "--policy=") then
            opts.policy = a:sub(10)
        elseif a == "--env" then
            i = i + 1; if argv[i] then opts.envs[#opts.envs + 1] = argv[i] end
        elseif util.startswith(a, "--env=") then
            opts.envs[#opts.envs + 1] = a:sub(7)
        elseif a == "--if" then
            i = i + 1; if argv[i] then opts.counterfactuals[#opts.counterfactuals + 1] = argv[i] end
        elseif util.startswith(a, "--if=") then
            opts.counterfactuals[#opts.counterfactuals + 1] = a:sub(6)
        elseif a == "--matrix" then
            i = i + 1; if argv[i] then opts.matrices[#opts.matrices + 1] = argv[i] end
        elseif util.startswith(a, "--matrix=") then
            opts.matrices[#opts.matrices + 1] = a:sub(10)
        elseif a == "--preset" then
            i = i + 1; opts.preset = argv[i]
        elseif util.startswith(a, "--preset=") then
            opts.preset = a:sub(10)
        elseif a == "--preset-file" then
            i = i + 1; opts.preset_file = argv[i]
        elseif util.startswith(a, "--preset-file=") then
            opts.preset_file = a:sub(15)
        elseif a == "--all-modes" or a == "--all-branches" then
            opts.all_modes = true
            if a == "--all-branches" then opts.all_features = true end
        elseif a == "--all-features" then
            opts.all_features = true
        elseif a == "--all-ports" then
            opts.all_ports = true
        elseif a == "--discover-all" then
            opts.discover_all = true
            opts.all_modes = true
            opts.all_features = true
        elseif a == "--require-formal-hook" then
            opts.require_formal_hook = true
        elseif a == "--fault" then
            i = i + 1; if argv[i] then opts.faults[#opts.faults + 1] = argv[i] end
        elseif util.startswith(a, "--fault=") then
            opts.faults[#opts.faults + 1] = a:sub(9)
        elseif a == "--fault-matrix" then
            opts.fault_matrix = true
        elseif a == "--sim-remote" then
            i = i + 1; if argv[i] then opts.sim_remotes[#opts.sim_remotes + 1] = argv[i] end
        elseif util.startswith(a, "--sim-remote=") then
            opts.sim_remotes[#opts.sim_remotes + 1] = a:sub(14)
        elseif a == "--remote-matrix" then
            opts.remote_matrix = true
        elseif a == "--fail-fast" then
            opts.fail_fast = true
        elseif a == "--formal-test" then
            opts.formal_test = true
        elseif a == "--build-id" then
            i = i + 1; opts.build_id = argv[i]
        elseif util.startswith(a, "--build-id=") then
            opts.build_id = a:sub(12)
        elseif a == "--metadata" then
            opts.verify_metadata = true
        elseif a == "--content" then
            opts.verify_content = true
        elseif a == "--runtime" then
            opts.verify_runtime = true
        elseif a == "--development" then
            opts.verify_development = true
        elseif a == "--bindings" then
            opts.verify_bindings = true
        elseif a == "--offline" then
            opts.offline = true
        elseif a == "--allow-host-install" then
            opts.allow_host_install = true
        elseif a == "--allow-network-build" then
            opts.allow_network_build = true
        elseif a == "--allow-nonfree" then
            opts.allow_nonfree = true
        elseif a == "--allow-insecure-registry" then
            opts.allow_insecure_registry = true
        elseif a == "--verbose" or a == "-v" then
            opts.verbose = true
        elseif a == "--trace" then
            opts.trace = true
            opts.trace_verbose = true
        elseif a == "--no-trace" then
            opts.trace = false
            opts.trace_verbose = false
        elseif a == "--trace-interval" then
            i = i + 1; opts.trace_interval_ms = tonumber(argv[i]) or 1000
        elseif util.startswith(a, "--trace-interval=") then
            opts.trace_interval_ms = tonumber(a:sub(18)) or 1000
        elseif a == "--dry-run" then
            opts.dry_run = true
        elseif a == "--prune" then
            opts.prune = true
        elseif a == "--clean-build" then
            opts.clean_build = true
        elseif a == "--cache" then
            opts.clean_cache = true
        elseif a == "--registry-cache" then
            opts.clean_registry_cache = true
        elseif a == "--cascade" or a == "--recursive" then
            opts.cascade = true
        elseif a == "--autoremove" then
            opts.autoremove = true
        elseif a == "--all" then
            opts.all = true
        elseif a == "--tree" then
            opts.tree = true
        elseif a == "--files" then
            opts.files = true
        elseif a == "--full" then
            opts.full = true
            opts.tree = true
            opts.files = true
        elseif a == "--runtime-only" then
            opts.runtime_only = true
        elseif a == "--build-only" then
            opts.build_only = true
        elseif a == "--expand-shared" then
            opts.expand_shared = true
        elseif a == "--explain" then
            opts.explain = true
        elseif a == "--orphans" then
            opts.orphans = true
        elseif a == "--broken" then
            opts.broken = true
        elseif a == "--keep-src" then
            opts.keep_src = true
        elseif a == "--keep-logs" then
            opts.keep_logs = true
        elseif a == "--purge-host" then
            opts.purge_host = true
        elseif a == "--purge-host-transitive" then
            opts.purge_host_transitive = true
        elseif a == "--strict-purge-host" then
            opts.strict_purge_host = true
        elseif a == "--installed" then
            opts.installed_only = true
        elseif a == "--root" then
            i = i + 1; opts.root = argv[i]
        elseif util.startswith(a, "--root=") then
            opts.root = a:sub(8)
        elseif a == "--tag" then
            i = i + 1; opts.tag = argv[i]
        elseif util.startswith(a, "--tag=") then
            opts.tag = a:sub(7)
        elseif a == "--port" then
            i = i + 1; opts.port_filter = argv[i]
        elseif util.startswith(a, "--port=") then
            opts.port_filter = a:sub(8)
        elseif a == "--missing" then
            opts.missing = true
        elseif a == "--limit" or a == "-n" then
            i = i + 1; opts.limit = tonumber(argv[i])
        elseif util.startswith(a, "--limit=") then
            opts.limit = tonumber(a:sub(9))
        elseif a == "--json" then
            opts.json = true
        elseif a == "--help" or a == "-h" then
            if not cmd then cmd = "help" else rest[#rest + 1] = a end
        else
            rest[#rest + 1] = a
        end
        i = i + 1
    end

    -- When `cmd == "run"`, `parse_args` stops at `run` so `runner.parse_run_args` receives raw args.
    -- Also scan `rawAfterCmd` (up to `--`) for `--formal-test` and formal-only flags so BOTH
    -- `gcpkg --formal-test run ...` and `gcpkg run --formal-test ...` work identically!
    if cmd == "run" then
        local sawFormal = opts.formal_test
        for _, tok in ipairs(rawAfterCmd) do
            if tok == "--" then break end
            if tok == "--formal-test" then sawFormal = true; break end
        end
        if sawFormal then
            opts.formal_test = true
            local cleaned = {}
            local j = 1
            while j <= #rawAfterCmd do
                local a = rawAfterCmd[j]
                if a == "--" then
                    for k = j, #rawAfterCmd do cleaned[#cleaned + 1] = rawAfterCmd[k] end
                    break
                elseif a == "--formal-test" then
                    -- consumed
                elseif a == "--ports" then
                    j = j + 1; if rawAfterCmd[j] then opts.ports[#opts.ports + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--ports=") then
                    opts.ports[#opts.ports + 1] = a:sub(9)
                elseif a == "--env" then
                    j = j + 1; if rawAfterCmd[j] then opts.envs[#opts.envs + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--env=") then
                    opts.envs[#opts.envs + 1] = a:sub(7)
                elseif a == "--if" then
                    j = j + 1; if rawAfterCmd[j] then opts.counterfactuals[#opts.counterfactuals + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--if=") then
                    opts.counterfactuals[#opts.counterfactuals + 1] = a:sub(6)
                elseif a == "--target" then
                    j = j + 1; opts.target = rawAfterCmd[j]
                elseif util.startswith(a, "--target=") then
                    opts.target = a:sub(10)
                elseif a == "--matrix" then
                    j = j + 1; if rawAfterCmd[j] then opts.matrices[#opts.matrices + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--matrix=") then
                    opts.matrices[#opts.matrices + 1] = a:sub(10)
                elseif a == "--preset" then
                    j = j + 1; opts.preset = rawAfterCmd[j]
                elseif util.startswith(a, "--preset=") then
                    opts.preset = a:sub(10)
                elseif a == "--preset-file" then
                    j = j + 1; opts.preset_file = rawAfterCmd[j]
                elseif util.startswith(a, "--preset-file=") then
                    opts.preset_file = a:sub(15)
                elseif a == "--fault" then
                    j = j + 1; if rawAfterCmd[j] then opts.faults[#opts.faults + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--fault=") then
                    opts.faults[#opts.faults + 1] = a:sub(9)
                elseif a == "--fault-matrix" then
                    opts.fault_matrix = true
                elseif a == "--sim-remote" then
                    j = j + 1; if rawAfterCmd[j] then opts.sim_remotes[#opts.sim_remotes + 1] = rawAfterCmd[j] end
                elseif util.startswith(a, "--sim-remote=") then
                    opts.sim_remotes[#opts.sim_remotes + 1] = a:sub(14)
                elseif a == "--remote-matrix" then
                    opts.remote_matrix = true
                elseif a == "--require-formal-hook" then
                    opts.require_formal_hook = true
                elseif a == "--all-modes" or a == "--all-branches" then
                    opts.all_modes = true
                    if a == "--all-branches" then opts.all_features = true end
                elseif a == "--all-features" then
                    opts.all_features = true
                elseif a == "--discover-all" then
                    opts.discover_all = true; opts.all_modes = true; opts.all_features = true
                elseif a == "--fail-fast" then
                    opts.fail_fast = true
                elseif a == "--json" then
                    opts.json = true
                elseif a == "--provider" then
                    j = j + 1
                    local k, v = tostring(rawAfterCmd[j] or ""):match("^([^=]+)=(.+)$")
                    if k then opts.providers[k] = v end
                elseif util.startswith(a, "--provider=") then
                    local k, v = a:sub(12):match("^([^=]+)=(.+)$")
                    if k then opts.providers[k] = v end
                else
                    cleaned[#cleaned + 1] = a
                end
                j = j + 1
            end
            opts.run_formal_argv = cleaned
        end
    end

    return cmd or "help", opts, rest, rawAfterCmd
end

-- Build minimal host/target facts from OS bootstrap hints + any installed profile plugins.
local function resolve_profile_facts(st, targetSpec, preloadedManifests)
    local hostFacts = {
        os = sys.os(),
        arch = sys.arch(),
        posix = safety.is_posix_os(sys.os()),
    }
    local uname = sys.uname() or {}
    if uname.page_size then hostFacts.page_size = uname.page_size end

    local hostProfileId = hostFacts.os .. "-" .. hostFacts.arch
    local targetFacts = util.deepcopy(hostFacts)
    local targetProfileId = hostProfileId

    if targetSpec and targetSpec ~= "" then
        -- Check named alias in store config first (`profiles:`)
        local alias = config.read_profile_alias(targetSpec, st)
        if alias then
            for k, v in pairs(alias) do targetFacts[k] = v end
            targetProfileId = targetSpec
        elseif targetSpec:find("=", 1, true) then
            -- Parse factorized coordinates: `k1=v1,k2=v2,...`
            local parts = {}
            for tok in targetSpec:gmatch("[^,]+") do
                local k, v = tok:match("^([^=]+)=(.+)$")
                if k then
                    k = util.trim(k); v = util.trim(v)
                    if v == "true" then
                        targetFacts[k] = true
                    elseif v == "false" then
                        targetFacts[k] = false
                    else
                        targetFacts[k] = tonumber(v) or v
                    end
                    parts[#parts + 1] = k .. "=" .. v
                end
            end
            table.sort(parts)
            targetProfileId = table.concat(parts, ",")
        else
            -- Parse standard `<os>-<arch>[-<libc>...]` shorthand so `when:` predicates see target OS/arch!
            local tOs, tArch = targetSpec:match("^([a-z0-9_]+)%-([a-z0-9_]+)")
            if tOs and tArch then
                targetFacts.os = tOs
                targetFacts.arch = tArch
                targetFacts.posix = safety.is_posix_os(tOs)
            end
            targetProfileId = targetSpec
        end
    end

    -- If installed ABI-axis plugins exist in `st`, enrich host facts dynamically
    -- (activates ONLY plugins declaring `abi_axes`, avoiding loading unrelated plugins!).
    if st then
        local scope = bus.load_installed(st, {
            all_manifests = preloadedManifests,
            filter = bus.has_abi_axes_decl,
        })
        if #scope:abi_axes() > 0 then
            local probed = abi.probe_host(scope)
            for k, v in pairs(probed) do
                if k ~= "axes" and hostFacts[k] == nil then hostFacts[k] = v end
            end
        end
    end

    return hostProfileId, targetProfileId, hostFacts, targetFacts
end

-- Resolve local store OR strictly require installed `@store:<scheme>` provider for remote URIs.
local function open_store_or_remote(opts, createLocal)
    local rawStore = opts.store
    if not rawStore or rawStore == "" then
        rawStore = select(1, config.resolve(nil))
    end
    local parsed = store.parse_spec(rawStore)
    if parsed.kind == "remote" then
        local ctrlPath = opts.control_store or select(1, config.resolve(nil))
        local ctrlParsed = store.parse_spec(ctrlPath)
        local ctrlStore = ctrlParsed.kind == "local"
            and (createLocal and store.new(ctrlParsed.path) or store.open_readonly(ctrlParsed.path))
            or nil
        -- Strictly throws `E_STORE_PROTOCOL_NOT_INSTALLED` if `@store:<scheme>` is not installed!
        local provider = store.resolve_remote_provider(ctrlStore, parsed)
        return nil, provider, parsed, ctrlStore
    end
    local st = createLocal and store.new(parsed.path) or store.open_readonly(parsed.path)
    if st and not paths.configured then
        paths.configure(st.root)
    end
    if st and sys and type(sys.fs_gate_set_enforced) == "function" then
        sys.fs_gate_set_enforced(true)
    end
    if st then
        pcall(safety.load_policies_from_roots, port.resolve_roots({ ports = opts.ports, store = st }), st)
    end
    return st, nil, parsed, st
end

function M.main(argv)
    local cmd, opts, rest, rawAfterCmd = parse_args(argv or {})
    if opts.verbose then sys.set_verbose(true) end
    if opts.json then log.set_json_mode(true) end
    pcall(safety.load_policies_from_roots, opts.ports or {}, nil)
    -- Real-time live step/phase + process-tree CPU telemetry monitor:
    -- Enabled by `--trace`, `GCPKG_TRACE=1`, or automatically on long-running store ops (unless `--json`/`--no-trace`).
    local envTrace = sys.getenv and sys.getenv("GCPKG_TRACE") or nil
    if opts.trace == nil and envTrace and envTrace ~= "" then
        opts.trace = (envTrace ~= "0" and envTrace ~= "false")
        if opts.trace then opts.trace_verbose = true end
    end
    local autoTraceCmd = (cmd == "install" or cmd == "uninstall" or cmd == "gc" or cmd == "verify")
    local enableLiveTrace = (not opts.json) and (not opts.formal_test)
        and ((opts.trace == true) or (opts.trace == nil and autoTraceCmd))
    if enableLiveTrace then
        trace.configure({
            enabled = true,
            interval_ms = opts.trace_interval_ms or 1000,
            verbose = (opts.trace_verbose == true),
        })
    end

    if cmd == "version" then
        print("gcpkg " .. tostring(gcpkg.version))
        return 0
    end

    -- Internal: isolated native plugin subprocess host (`_plugin-host <so> <sym> <abi_mode>`)
    if cmd == "_plugin-host" then
        return plugins.run_subprocess_host(rawAfterCmd[1], rawAfterCmd[2], rawAfterCmd[3])
    end

    -- Internal: single local executable port runner spawned by multi-store `gcpkg run`
    if cmd == "_run-one" then
        local rStore, rPort, rAlias, rOptsJson, rPeersJson = nil, nil, nil, "{}", "{}"
        local rArgs = {}
        local j = 1
        while j <= #rawAfterCmd do
            local a = rawAfterCmd[j]
            if a == "--store" then j = j + 1; rStore = rawAfterCmd[j]
            elseif a == "--port" then j = j + 1; rPort = rawAfterCmd[j]
            elseif a == "--alias" then j = j + 1; rAlias = rawAfterCmd[j]
            elseif a == "--options-json" then j = j + 1; rOptsJson = rawAfterCmd[j]
            elseif a == "--peers-json" then j = j + 1; rPeersJson = rawAfterCmd[j]
            elseif a == "--" then
                for k = j + 1, #rawAfterCmd do rArgs[#rArgs + 1] = rawAfterCmd[k] end
                break
            end
            j = j + 1
        end
        local st = store.new(assert(rStore, "_run-one: --store required"))
        runner.run_one(st, assert(rPort, "_run-one: --port required"), {
            alias = rAlias,
            options = json.decode(rOptsJson or "{}"),
            peers = json.decode(rPeersJson or "{}"),
            args = rArgs,
        })
        return 0
    end

    -- Internal: host probe JSON (for remote orchestration / diagnostics)
    if cmd == "_host-probe" then
        local st = open_store_or_remote(opts, false)
        local scope = st and bus.load_installed(st) or nil
        local facts = {
            os = sys.os(),
            arch = sys.arch(),
            uname = sys.uname(),
            path_sep = sys.path_sep(),
            nproc = sys.nproc(),
            plugin_abi = plugins.runtime(),
            axes = scope and abi.probe_host(scope) or {},
        }
        print(json.encode(facts, true))
        return 0
    end

    -- `help`
    if cmd == "help" then
        local okSt, st = pcall(function() return open_store_or_remote(opts, false) end)
        print_help(okSt and st or nil)
        return 0
    end

    -- Universal `--formal-test` mode applicable to ANY arbitrary command (`install`, `run`,
    -- `uninstall`, `gc`, `verify`, `audit`, `check`, `graph`, `<plugin-cmd>`, ...):
    -- Irreversibly locks C++20 Seccomp-BPF/JobObject zero-side-effect guard BEFORE executing!
    if opts.formal_test then
        if sys.lock_formal_mode then sys.lock_formal_mode() end
        local parsedFormalStore = (opts.store and opts.store ~= "") and store.parse_spec(opts.store) or nil
        local remoteStoreSpec = (parsedFormalStore and parsedFormalStore.kind == "remote") and parsedFormalStore or nil
        local okSt, st = pcall(function() return open_store_or_remote(opts, false) end)
        if not okSt then st = nil end
        local roots = port.resolve_roots({ ports = opts.ports, store = st })
        safety.load_policies_from_roots(roots, st)
        local idx = graph.build_index(roots, {
            store = st,
            offline = true,
            allow_insecure_registry = opts.allow_insecure_registry,
        })
        -- Strictly pass `nil` store so baseline facts come ONLY from pure C++ bootstrap hints
        -- (ZERO real host store plugin probing or host process spawning!).
        local hostP, tgtP, hostF, tgtF = resolve_profile_facts(nil, opts.target)
        if opts.allow_host_install and tgtF.allow_host_install == nil then
            tgtF.allow_host_install = true
        end
        local formalRunOpts = {
            host_profile_id = hostP,
            target_profile_id = tgtP,
            host_facts = hostF,
            target_facts = tgtF,
            cli_providers = opts.providers,
            store_providers = st and config.read_providers(st) or {},
            store_modes = st and config.read_modes(st) or {},
            store_pins = st and config.read_pins(st) or {},
            store_options = st and config.read_options(st) or {},
            overrides = opts.overrides,
            mode = opts.mode,
            features = opts.features,
            envs = opts.envs,
            counterfactuals = opts.counterfactuals,
            matrices = opts.matrices,
            preset = opts.preset,
            preset_file = opts.preset_file,
            all_modes = opts.all_modes,
            all_features = opts.all_features,
            all_ports = opts.all_ports,
            discover_all = opts.discover_all,
            require_formal_hook = opts.require_formal_hook,
            faults = opts.faults,
            fault_matrix = opts.fault_matrix,
            sim_remotes = opts.sim_remotes,
            remote_matrix = opts.remote_matrix,
            remote_store_spec = remoteStoreSpec,
            fail_fast = opts.fail_fast,
            force = opts.force,
            cascade = opts.cascade,
            autoremove = opts.autoremove,
            purge_host = opts.purge_host,
            strict_purge_host = opts.strict_purge_host,
            prune = opts.prune,
            clean_build = opts.clean_build,
            clean_cache = opts.clean_cache,
            dry_run = opts.dry_run,
            store_spec = opts.store,
            run_formal_argv = opts.run_formal_argv,
        }
        local report = formal.run_command(cmd, idx, st, rest, rawAfterCmd, formalRunOpts)
        if opts.json then
            print(json.encode(report, true))
        else
            formal.print_report(report, opts)
        end
        return (report.summary.failed == 0) and 0 or 1
    end

    -- `run`: multi-store executable port runner (ZERO `--ports` dependency!)
    if cmd == "run" then
        local defaultStore = opts.store or select(1, config.resolve(nil))
        local groups, runOpts = runner.parse_run_args(rawAfterCmd, defaultStore)
        local ctrlPath = opts.control_store or opts.store
        if not ctrlPath then
            for _, g in ipairs(groups) do
                if not store.is_remote(g.store) then
                    ctrlPath = g.store
                    break
                end
            end
        end
        ctrlPath = ctrlPath or select(1, config.resolve(nil))
        local ctrlParsed = store.parse_spec(ctrlPath)
        local ctrlStore = ctrlParsed.kind == "local" and store.open_readonly(ctrlParsed.path) or nil
        if ctrlStore then
            if not paths.configured then
                paths.configure(ctrlStore.root)
            else
                paths.allow_root(ctrlStore.root)
            end
            if sys and type(sys.fs_gate_set_enforced) == "function" then
                sys.fs_gate_set_enforced(true)
            end
        end
        if opts.safe then
            safety.configure({ safe = true, store_root = ctrlStore and ctrlStore.root or nil })
        end
        return runner.run_groups(ctrlStore, groups, runOpts)
    end

    -- `audit`: full-visibility managed commands (store vs system), typed dirs, permissions table, safety
    if cmd == "audit" then
        local st = assert(open_store_or_remote(opts, false))
        local sub = rest[1] or "all"
        if sub == "bins" or sub == "commands" then
            local rep = inspect.audit_bins(st)
            if opts.json then print(json.encode(rep, true)) else inspect.print_audit_bins(rep) end
            return 0
        elseif sub == "dirs" or sub == "directories" then
            local rep = inspect.audit_dirs(st)
            if opts.json then print(json.encode(rep, true)) else inspect.print_audit_dirs(rep) end
            return 0
        elseif sub == "perms" or sub == "permissions" then
            local rep = inspect.audit_perms(st)
            if opts.json then print(json.encode(rep, true)) else inspect.print_audit_perms(rep) end
            return 0
        elseif sub == "safety" then
            if #rest > 1 then
                -- Static pre-flight safety assessment of prospective install plan: `gcpkg audit safety <port>...`
                local hostP, tgtP, hostF, tgtF = resolve_profile_facts(st, opts.target)
                local reqs = {}
                for idx = 2, #rest do
                    local p = features.parse_dep_spec(rest[idx])
                    if opts.mode and not p.mode then p.mode = opts.mode end
                    for _, f in ipairs(opts.features) do p.features[#p.features + 1] = f end
                    reqs[#reqs + 1] = p
                end
                local roots = port.resolve_roots({ ports = opts.ports, store = st })
                local idx = graph.build_index(roots, {
                    store = st,
                    offline = opts.offline,
                    allow_insecure_registry = opts.allow_insecure_registry,
                })
                local plan = graph.plan(idx, reqs, {
                    store = st,
                    ports = opts.ports,
                    host_profile_id = hostP,
                    target_profile_id = tgtP,
                    host_facts = hostF,
                    target_facts = tgtF,
                    cli_providers = opts.providers,
                    cli_pins = opts.pins,
                    overrides = opts.overrides,
                    store_providers = config.read_providers(st),
                    store_modes = config.read_modes(st),
                    store_pins = config.read_pins(st),
                    store_options = config.read_options(st),
                })
                local rep = safety.audit_plan(plan)
                if opts.json then
                    print(json.encode(rep, true))
                else
                    print(string.format("=== Plan Safety Audit (%d node(s), %d host-touching/elevated) ===",
                        rep.total_nodes, rep.risky_count))
                    for _, f in ipairs(rep.findings) do
                        print(string.format("  [%-8s] %-36s mode=%-8s scope=%-6s %s",
                            f.risk_level, tostring(f.port), tostring(f.mode), tostring(f.scope),
                            #f.reasons > 0 and table.concat(f.reasons, "; ") or "(store-only)"))
                    end
                end
                return 0
            end
            local rep = inspect.audit_safety(st)
            if opts.json then print(json.encode(rep, true)) else inspect.print_audit_safety(rep) end
            return 0
        elseif sub == "all" then
            local binsRep = inspect.audit_bins(st)
            local dirsRep = inspect.audit_dirs(st)
            local permsRep = inspect.audit_perms(st)
            local safetyRep = inspect.audit_safety(st)
            if opts.json then
                print(json.encode({
                    store = st.root,
                    bins = binsRep,
                    dirs = dirsRep,
                    perms = permsRep,
                    safety = safetyRep,
                }, true))
            else
                inspect.print_audit_bins(binsRep)
                print("")
                inspect.print_audit_dirs(dirsRep)
                print("")
                inspect.print_audit_perms(permsRep)
                print("")
                inspect.print_audit_safety(safetyRep)
            end
            return 0
        else
            error("usage: gcpkg audit [all|bins|dirs|perms|safety [port...]] [--store S] [--json]")
        end
    end

    -- `store`: manage default store path, active slots, health status, pins, & cross-store diff
    if cmd == "store" then
        local sub = rest[1] or "show"
        if sub == "show" then
            local resolved, src = config.resolve(opts.store)
            print("store: " .. tostring(resolved) .. " (" .. tostring(src) .. ")")
            return 0
        elseif sub == "set" then
            local p = config.set_store(rest[2])
            print("default store set to: " .. p)
            return 0
        elseif sub == "unset" then
            config.unset_store()
            print("default store cleared")
            return 0
        elseif sub == "status" then
            local st = assert(open_store_or_remote(opts, false))
            local status = inspect.store_status(st)
            if opts.json then
                print(json.encode(status, true))
            else
                inspect.print_store_status(status)
            end
            return 0
        elseif sub == "pins" then
            if rest[2] == "prune" then
                local st = assert(open_store_or_remote(opts, not opts.dry_run))
                local allM = store.all_manifests(st)
                local prunedActive = store.prune_dangling_pins(st, allM, opts.dry_run)
                local prunedConfig = config.prune_dangling_pins(st, allM, opts.dry_run)
                if opts.json then
                    print(json.encode({
                        store = st.root,
                        dry_run = opts.dry_run == true,
                        pruned_active_slots = prunedActive,
                        pruned_config_pins = prunedConfig,
                    }, true))
                else
                    local pfx = opts.dry_run and "[dry-run] would prune " or "pruned "
                    print(string.format("%s%d dangling active slot(s) and %d dangling config pin(s)",
                        pfx, #prunedActive, #prunedConfig))
                end
                return 0
            end
            local st = assert(open_store_or_remote(opts, false))
            local allM = store.all_manifests(st)
            local activeSlots = store.read_active_slots(st)
            local storePins = config.read_pins(st)
            local storeModes = config.read_modes(st)
            local storeProviders = config.read_providers(st)
            if opts.json then
                print(json.encode({
                    store = st.root,
                    active_slots = activeSlots,
                    pins = storePins,
                    modes = storeModes,
                    providers = storeProviders,
                }, true))
            else
                print("=== Store Active Slots & Config Policies (" .. st.root .. ") ===")
                print("active_slots (store-active.yaml):")
                local aKeys = util.keys(activeSlots)
                if #aKeys == 0 then print("  (none)") end
                for _, slot in ipairs(aKeys) do
                    local k = activeSlots[slot]
                    local okTag = allM[k] and "" or " [DANGLING]"
                    print(string.format("  %-36s -> %s%s", slot, tostring(k), okTag))
                end
                print("pins (config.yaml pins:):")
                local pKeys = util.keys(storePins)
                if #pKeys == 0 then print("  (none)") end
                for _, pid in ipairs(pKeys) do
                    local k = storePins[pid]
                    local okTag = allM[k] and "" or " [DANGLING]"
                    print(string.format("  %-36s -> %s%s", pid, tostring(k), okTag))
                end
                print("modes (config.yaml modes:):")
                local mKeys = util.keys(storeModes)
                if #mKeys == 0 then print("  (none)") end
                for _, pid in ipairs(mKeys) do
                    print(string.format("  %-36s -> %s", pid, tostring(storeModes[pid])))
                end
                print("providers (config.yaml providers:):")
                local prKeys = util.keys(storeProviders)
                if #prKeys == 0 then print("  (none)") end
                for _, cap in ipairs(prKeys) do
                    print(string.format("  %-36s -> %s", cap, tostring(storeProviders[cap])))
                end
            end
            return 0
        elseif sub == "diff" then
            local pathA = assert(rest[2], "usage: gcpkg store diff <storeA> <storeB> [--json]")
            local pathB = assert(rest[3], "usage: gcpkg store diff <storeA> <storeB> [--json]")
            local stA = assert(store.open_readonly(pathA), "cannot open store A: " .. tostring(pathA))
            local stB = assert(store.open_readonly(pathB), "cannot open store B: " .. tostring(pathB))
            local res = inspect.diff_stores(stA, stB)
            if opts.json then
                print(json.encode(res, true))
            else
                print("=== Store Diff ===")
                print("  A: " .. res.store_a)
                print("  B: " .. res.store_b)
                print(string.format("  shared=%d  only_in_A=%d  only_in_B=%d  divergent_ports=%d",
                    #res.shared_keys, #res.only_in_a, #res.only_in_b, #res.variant_divergence))
                if #res.only_in_a > 0 then
                    print("  Only in A:")
                    for _, k in ipairs(res.only_in_a) do print("    - " .. k) end
                end
                if #res.only_in_b > 0 then
                    print("  Only in B:")
                    for _, k in ipairs(res.only_in_b) do print("    + " .. k) end
                end
                if #res.variant_divergence > 0 then
                    print("  Same port, different variants:")
                    for _, vd in ipairs(res.variant_divergence) do
                        print("    ~ " .. vd.port)
                        print("        A: " .. table.concat(vd.keys_a, ", "))
                        print("        B: " .. table.concat(vd.keys_b, ", "))
                    end
                end
            end
            return 0
        elseif sub == "pin" or sub == "use" then
            local st = assert(open_store_or_remote(opts, true))
            if sub == "use" and rest[2] and not rest[3] then
                -- Boundary #37: `gcpkg store use <plugin>@<ver>` resolves exact installed manifest & pins slot!
                local m = assert(port.find_installed(st, rest[2]), "E_PORT_NOT_INSTALLED: " .. tostring(rest[2]))
                store.set_active_slot(st, m.name, m.key)
                print("active slot " .. m.name .. " -> " .. m.key)
            else
                store.set_active_slot(st, assert(rest[2], "store pin <slot> <manifest-key>"), assert(rest[3], "missing manifest key"))
                print("pinned " .. rest[2] .. " -> " .. rest[3])
            end
            return 0
        else
            error("unknown store subcommand: " .. tostring(sub))
        end
    end

    -- `config`: domain-agnostic store-scoped config & `@capability` providers
    if cmd == "config" then
        local sub = rest[1] or "show"
        local st = open_store_or_remote(opts, sub ~= "show" and sub ~= "get")
        if sub == "show" then
            local doc = config.read_for_store(st)
            print(json.encode(doc, true))
            return 0
        elseif sub == "get" then
            local v = config.get(rest[2], rest[3], st)
            print(type(v) == "table" and json.encode(v, true) or tostring(v or ""))
            return 0
        elseif sub == "set" then
            local sec, k, v = rest[2], rest[3], rest[4]
            if v == nil then
                config.set(sec, nil, k, st)
            else
                config.set(sec, k, v, st)
            end
            print("updated config")
            return 0
        elseif sub == "provider" then
            local cap, prov = rest[2], rest[3]
            if not cap then
                print(json.encode(config.read_providers(st), true))
            else
                config.set_provider(cap, prov, st)
                print("provider " .. cap .. " -> " .. tostring(prov or "<cleared>"))
            end
            return 0
        elseif sub == "mode" then
            local targetPort, mVal = rest[2], rest[3]
            if not targetPort then
                print(json.encode(config.read_modes(st), true))
            else
                config.set_mode(targetPort, mVal, st)
                print("mode " .. targetPort .. " -> " .. tostring(mVal or "<cleared>"))
            end
            return 0
        elseif sub == "pin" then
            local targetPort, pinKey = rest[2], rest[3]
            if not targetPort then
                print(json.encode(config.read_pins(st), true))
            else
                config.set_pin(targetPort, pinKey, st)
                print("pin " .. targetPort .. " -> " .. tostring(pinKey or "<cleared>"))
            end
            return 0
        else
            error("unknown config subcommand: " .. tostring(sub))
        end
    end

    local function format_port_not_found(index, rawTarget)
        local sug = graph.suggest(index, rawTarget, 5)
        if #sug > 0 then
            return "E_PORT_NOT_FOUND: '" .. tostring(rawTarget) .. "' not found.\nDid you mean:\n  - "
                   .. table.concat(sug, "\n  - ")
        end
        return "E_PORT_NOT_FOUND: '" .. tostring(rawTarget) .. "' not found"
    end

    -- `examples`: query declared port examples by functionality, tags, port prefix, or audit `--missing`
    if cmd == "examples" then
        local queryStr = util.trim(table.concat(rest, " "))
        local okSt, stOpt = pcall(function() return open_store_or_remote(opts, false) end)
        local roots = port.resolve_roots({ ports = opts.ports, store = okSt and stOpt or nil })
        local idx = graph.build_index(roots, {
            store = okSt and stOpt or nil,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        })
        local hits = graph.search_examples(idx, queryStr, {
            root = opts.root,
            port = opts.port_filter,
            tag = opts.tag,
            missing = opts.missing == true,
            limit = opts.limit,
            store = okSt and stOpt or nil,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        })
        if opts.json then
            print(json.encode(hits, true))
        elseif opts.missing then
            for _, h in ipairs(hits) do
                print(string.format("%-44s %s", tostring(h.port_id), tostring(h.description or "")))
            end
            print(string.format("(%d port(s) without examples or no_example_reason)", #hits))
        else
            for _, h in ipairs(hits) do
                local tagStr = (#(h.tags or {}) > 0) and (" [" .. table.concat(h.tags, ", ") .. "]") or ""
                local usesStr = (#(h.uses or {}) > 0) and (" (uses: " .. table.concat(h.uses, ", ") .. ")") or ""
                local titleStr = (h.title and h.title ~= "") and (" — " .. h.title) or ""
                print(string.format("%s :: %s%s%s", h.port_id, h.id, titleStr, tagStr))
                print(string.format("    path: %s%s", tostring(h.full_path or h.path), usesStr))
                print(string.format("    func: %s", tostring(h.description or "")))
                if type(h.use_cases) == "table" and #h.use_cases > 0 then
                    print(string.format("    scenarios: %s", table.concat(h.use_cases, " ; ")))
                end
                if h.implementation and h.implementation ~= "" then
                    print(string.format("    impl: %s", tostring(h.implementation)))
                end
            end
            print(string.format("(%d example(s))", #hits))
        end
        return 0
    end

    -- `search` & `ports`: fuzzy search or list discovered ports across configured roots
    if cmd == "search" or cmd == "ports" then
        local queryStr = util.trim(table.concat(rest, " "))
        if cmd == "search" and queryStr == "" and not opts.root and not opts.installed_only then
            error("usage: gcpkg search <query>... [--root plugins|sys-ports|ports] [--limit N] [--installed] [--json]")
        end

        local okSt, stOpt = pcall(function() return open_store_or_remote(opts, false) end)
        local installedByName = {}
        if okSt and stOpt then
            for _, m in pairs(store.all_manifests(stOpt)) do
                if m.name then installedByName[m.name] = true end
            end
        end

        if opts.installed_only then
            local st = assert(okSt and stOpt, "search --installed requires an accessible local store")
            local hits = port.search_installed(st, queryStr, { limit = opts.limit })
            if opts.json then
                local rows = {}
                for _, h in ipairs(hits) do
                    rows[#rows + 1] = {
                        id = h.manifest.name, key = h.key, version = h.manifest.version,
                        mode = h.manifest.mode, score = h.score, installed = true,
                    }
                end
                print(json.encode(rows, true))
            else
                for _, h in ipairs(hits) do
                    local m = h.manifest
                    print(string.format("%-42s %-12s mode=%-8s key=%s",
                        tostring(m.name or h.key), tostring(m.version or "?"), tostring(m.mode or "?"), h.key))
                end
                print(string.format("(%d installed match(es))", #hits))
            end
            return 0
        end

        local roots = port.resolve_roots({ ports = opts.ports, store = okSt and stOpt or nil })
        local idx = graph.build_index(roots, {
            store = okSt and stOpt or nil,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        })
        local limit = opts.limit or (cmd == "search" and 30 or nil)
        local hits = graph.search(idx, queryStr, { root = opts.root, limit = limit })
        if opts.json then
            for _, h in ipairs(hits) do
                h.installed = installedByName[h.id] == true
            end
            print(json.encode(hits, true))
        else
            for _, h in ipairs(hits) do
                local tag = installedByName[h.id] and " [installed]" or ""
                local caps = (#h.provides > 0) and (" {" .. table.concat(h.provides, ",") .. "}") or ""
                print(string.format("%-42s %-12s%s %s%s",
                    h.id, h.version, tag, h.description, caps))
            end
            if cmd == "search" or queryStr ~= "" then
                print(string.format("(%d match(es))", #hits))
            end
        end
        return 0
    end

    -- `check`: static audit (schema: 2, E_PORT_MISSING_BEHAVIOR_LUA, atomic gates, deps)
    if cmd == "check" then
        local okSt, stOpt = pcall(function() return open_store_or_remote(opts, false) end)
        local roots = port.resolve_roots({ ports = opts.ports, store = okSt and stOpt or nil })
        local res = port.check(roots, util.merge(opts, { store = okSt and stOpt or nil }))
        if opts.json then
            print(json.encode(res, true))
        else
            for _, e in ipairs(res.errors) do log.error(e) end
            for _, w in ipairs(res.warnings) do log.warn(w) end
            log.info(string.format("checked %d port(s): %d error(s), %d warning(s)",
                res.checked, #res.errors, #res.warnings))
        end
        return res.ok and 0 or 1
    end

    -- `features` & `versions` (pure `features.yaml` inspection, zero `build.lua` execution!)
    if cmd == "features" or cmd == "versions" then
        local target = assert(rest[1], "usage: gcpkg " .. cmd .. " <port>")
        local okSt, stOpt = pcall(function() return open_store_or_remote(opts, false) end)
        local idxOpts = {
            store = okSt and stOpt or nil,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        }
        local roots = port.resolve_roots({ ports = opts.ports, store = okSt and stOpt or nil })
        local idx = graph.build_index(roots, idxOpts)
        local cid = graph.resolve_id(idx, target)
        if not cid then error(format_port_not_found(idx, target)) end
        local doc = assert(graph.ensure_entry_doc(idx.by_id[cid], idxOpts), "missing features.yaml for " .. cid)
        if cmd == "versions" then
            print("port: " .. cid)
            print("version: " .. tostring(doc.version or ""))
            if doc.version_range then print("version_range: " .. doc.version_range) end
            if type(doc.versions) == "table" and next(doc.versions) ~= nil then
                print("versions:")
                for _, v in ipairs(util.keys(doc.versions)) do
                    print("  - " .. tostring(v))
                end
            end
            return 0
        end
        print("port: " .. cid .. " (" .. tostring(doc.version or "?") .. ")")
        print("default_mode: " .. tostring(doc.default_mode or "default"))
        if next(doc.modes) ~= nil then
            print("modes:")
            for _, m in ipairs(util.keys(doc.modes)) do
                local md = doc.modes[m]
                print(string.format("  - %-12s scope=%s portable=%s", m, tostring(md.scope), tostring(md.portable)))
            end
        end
        if next(doc.features) ~= nil then
            print("features:")
            for _, f in ipairs(util.keys(doc.features)) do
                local fd = doc.features[f]
                print(string.format("  - %-16s default=%-5s %s", f, tostring(fd.default), fd.description or ""))
            end
        end
        return 0
    end

    -- `graph` & `explain`: pure 4-tuple DAG planning & REUSE/BUILD_NEW simulation (zero `build.lua` execution!)
    if cmd == "graph" or cmd == "explain" then
        assert(#rest > 0, "usage: gcpkg " .. cmd .. " <port>... [--tree] [--explain] [--json]")
        local st = open_store_or_remote(opts, false)
        local preloadedM = st and store.all_manifests(st) or nil
        local roots = port.resolve_roots({ ports = opts.ports, store = st })
        safety.load_policies_from_roots(roots, st)
        local idx = graph.build_index(roots, {
            store = st,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        })
        local hostP, tgtP, hostF, tgtF = resolve_profile_facts(st, opts.target, preloadedM)
        local reqs = {}
        for _, r in ipairs(rest) do
            local p = features.parse_dep_spec(r)
            if opts.mode and not p.mode then p.mode = opts.mode end
            for _, f in ipairs(opts.features) do p.features[#p.features + 1] = f end
            reqs[#reqs + 1] = p
        end
        local planOpts = {
            host_profile_id = hostP,
            target_profile_id = tgtP,
            host_facts = hostF,
            target_facts = tgtF,
            cli_providers = opts.providers,
            cli_pins = opts.pins,
            store_providers = config.read_providers(st),
            store_modes = config.read_modes(st),
            store_pins = config.read_pins(st),
            store_options = config.read_options(st),
            overrides = opts.overrides,
            force = opts.force,
            store = st,
            _all_manifests = preloadedM,
        }
        local plan = graph.plan(idx, reqs, planOpts)
        if cmd == "explain" or opts.explain or opts.tree then
            local sim = port.simulate_plan(st, plan, planOpts)
            if opts.json then
                print(json.encode({ store = st and st.root or nil, roots = sim.roots, order = sim.order }, true))
            else
                inspect.print_explained_plan(sim, { show_tree = (opts.tree or cmd == "explain") })
            end
            return 0
        end
        if opts.json then
            print(json.encode({ roots = plan.roots, order = util.map(plan.order, function(n)
                return {
                    node_id = n.node_id, port_id = n.port_id, version = n.version,
                    mode = n.mode, features = n.features, profile_id = n.profile_id,
                    build_deps = n.build_deps, runtime_deps = n.runtime_deps,
                }
            end) }, true))
        else
            for idxNum, n in ipairs(plan.order) do
                print(string.format("%2d. %s  (build_deps=%d, runtime_deps=%d)",
                    idxNum, n.node_id, #n.build_deps, #n.runtime_deps))
            end
        end
        return 0
    end

    -- Multi-store read-only helper for `artifacts`, `owns`, `diff`
    local function open_local_stores(storeSpecs)
        local list = {}
        local rawList = (type(storeSpecs) == "table" and #storeSpecs > 0) and storeSpecs
                        or { select(1, config.resolve(nil)) }
        for _, raw in ipairs(rawList) do
            local p = store.parse_spec(raw)
            if p.kind ~= "local" then
                error("E_STORE_PROTOCOL_NOT_INSTALLED: multi-store command expects local store path, got " .. tostring(raw))
            end
            local s = assert(store.open_readonly(p.path), "cannot open store: " .. tostring(raw))
            if not paths.configured then paths.configure(s.root) else paths.allow_root(s.root) end
            if sys and type(sys.fs_gate_set_enforced) == "function" then
                sys.fs_gate_set_enforced(true)
            end
            list[#list + 1] = s
        end
        return list
    end

    local function current_filters()
        return {
            mode = opts.mode,
            profile = opts.profile,
            scope = opts.scope_filter,
            version = opts.version_filter,
            features = opts.features,
            orphans = opts.orphans,
            broken = opts.broken,
        }
    end

    -- `artifacts`: multi-store x multi-port (or all-ports) coexisting artifact listing
    if cmd == "artifacts" and #opts.stores > 1 then
        local stores = open_local_stores(opts.stores)
        local filters = current_filters()
        local outStores = {}
        for _, s in ipairs(stores) do
            local snap = inspect.store_snapshot(s)
            local matched = {}
            if #rest == 0 then
                for _, k in ipairs(util.keys(snap.all)) do
                    local rec = inspect.enrich_artifact(snap, snap.all[k], { include_files = opts.files, file_depth = opts.depth })
                    if inspect.matches_filters(rec, filters) then matched[#matched + 1] = rec end
                end
            else
                local seen = {}
                for _, q in ipairs(rest) do
                    for _, m in ipairs(port.find_all_installed(s, q)) do
                        if not seen[m.key] then
                            local rec = inspect.enrich_artifact(snap, m, { include_files = opts.files, file_depth = opts.depth })
                            if inspect.matches_filters(rec, filters) then
                                seen[m.key] = true
                                matched[#matched + 1] = rec
                            end
                        end
                    end
                end
            end
            outStores[#outStores + 1] = { store = s.root, count = #matched, artifacts = matched }
        end
        if opts.json then
            print(json.encode({ stores = outStores }, true))
        else
            for _, entry in ipairs(outStores) do
                print("=== Store: " .. entry.store .. " (" .. tostring(entry.count) .. " matching artifact(s)) ===")
                for idx, rec in ipairs(entry.artifacts) do
                    inspect.print_artifact_detail(rec, idx, #entry.artifacts)
                    if opts.files and rec.files then
                        inspect.print_file_tree(rec.files, "  ")
                    end
                end
            end
        end
        return 0
    end

    -- `owns`: reverse file / binary / library ownership across one or more stores
    if cmd == "owns" then
        local pat = assert(rest[1], "usage: gcpkg owns <filename-or-pattern> [--store S1 ...] [--json]")
        local stores = open_local_stores(opts.stores)
        local hits = inspect.find_owners(stores, pat)
        if opts.json then
            print(json.encode({ query = pat, count = #hits, owners = hits }, true))
        else
            if #hits == 0 then
                print("no installed artifacts match '" .. tostring(pat) .. "'")
            else
                for _, h in ipairs(hits) do
                    print(string.format("%s @%s  mode=%s  key=%s  [%s]",
                        tostring(h.port), tostring(h.version or "?"), tostring(h.mode or "?"), h.key, h.store))
                    for _, m in ipairs(h.matches) do
                        print(string.format("  - [%s] %s -> %s", m.kind, m.path, m.full_path))
                    end
                end
                print(string.format("(%d owning artifact(s))", #hits))
            end
        end
        return 0
    end

    -- `diff`: artifact-to-artifact diff within one store or across two `--store` paths
    if cmd == "diff" then
        local targetA = assert(rest[1], "usage: gcpkg diff <keyA|portA> <keyB|portB> [--store S1 [--store S2]] [--files] [--json]")
        local targetB = assert(rest[2], "usage: gcpkg diff <keyA|portA> <keyB|portB> [--store S1 [--store S2]] [--files] [--json]")
        local stores = open_local_stores(opts.stores)
        local stA = stores[1]
        local stB = stores[2] or stores[1]
        local mA = assert(port.find_installed(stA, targetA), "E_PORT_NOT_INSTALLED: '" .. targetA .. "' not found in " .. stA.root)
        local mB = assert(port.find_installed(stB, targetB), "E_PORT_NOT_INSTALLED: '" .. targetB .. "' not found in " .. stB.root)
        local res = inspect.diff_artifacts(stA, mA, stB, mB, { include_files = opts.files })
        if opts.json then
            print(json.encode(res, true))
        else
            inspect.print_diff(res)
        end
        return 0
    end

    -- Store-backed commands (local OR strictly installed remote `@store:<scheme>` provider)
    local needsWrite = (cmd == "install" or cmd == "uninstall" or cmd == "gc")
    local st, remoteProv, parsedStore, ctrlStore = open_store_or_remote(opts, needsWrite)

    if remoteProv then
        if opts.safe then
            safety.configure({ safe = true, store_root = ctrlStore and ctrlStore.root or nil })
        end
        safety.guard_remote_op(cmd, parsedStore, {
            allow_rpc_root = (parsedStore.scheme == "ws" or parsedStore.scheme == "wss"),
        })
        if type(remoteProv.dispatch_cli) == "function" then
            return remoteProv.dispatch_cli(cmd, parsedStore, opts, rest, ctrlStore) or 0
        end
        error("E_STORE_PROTOCOL_NOT_INSTALLED: remote provider for '" .. parsedStore.scheme
              .. "://' does not support command '" .. cmd .. "'")
    end

    local function format_list_badges(rec)
        local parts = {}
        if rec.actual_version and tostring(rec.actual_version) ~= tostring(rec.version) then
            parts[#parts + 1] = "actual=" .. tostring(rec.actual_version)
        end
        if rec.profile_id and rec.profile_id ~= "" then
            parts[#parts + 1] = "profile=" .. tostring(rec.profile_id)
        end
        if type(rec.features) == "table" and #rec.features > 0 then
            parts[#parts + 1] = "features=" .. table.concat(rec.features, ",")
        end
        if rec.external_origin and tostring(rec.external_origin) ~= "" then
            parts[#parts + 1] = "origin=" .. tostring(rec.external_origin)
        end
        if rec.active then parts[#parts + 1] = "[ACTIVE]" end
        if rec.pinned then parts[#parts + 1] = "[PINNED]" end
        if rec.health and not rec.health.ok then parts[#parts + 1] = "[BROKEN]" end
        return (#parts > 0) and ("  " .. table.concat(parts, " ")) or ""
    end

    if cmd == "list" then
        local queryStr = util.trim(table.concat(rest, " "))
        local activePlugins = bus.active_plugin_count(st)
        local snap = inspect.store_snapshot(st)
        local filters = current_filters()
        if queryStr ~= "" then
            local hits = port.search_installed(st, queryStr, { limit = opts.limit })
            local filtered = {}
            for _, h in ipairs(hits) do
                local rec = inspect.enrich_artifact(snap, h.manifest)
                if inspect.matches_filters(rec, filters) then filtered[#filtered + 1] = rec end
            end
            if opts.json then
                local keys = {}
                for _, rec in ipairs(filtered) do keys[#keys + 1] = rec.key end
                print(json.encode({ store = st.root, query = queryStr, installed = keys, active_plugins = activePlugins }, true))
            else
                for _, rec in ipairs(filtered) do
                    print(string.format("%-40s %-10s mode=%-8s key=%s%s",
                        tostring(rec.name or rec.key), tostring(rec.version or "?"), tostring(rec.mode or "?"),
                        rec.key, format_list_badges(rec)))
                end
                print(string.format("(%d matching installed package(s), %d active plugin(s))", #filtered, activePlugins))
            end
            return 0
        end
        local keys = util.keys(snap.all)
        local filtered = {}
        for _, k in ipairs(keys) do
            local rec = inspect.enrich_artifact(snap, snap.all[k])
            if inspect.matches_filters(rec, filters) then filtered[#filtered + 1] = rec end
        end
        if opts.json then
            local outKeys = {}
            for _, rec in ipairs(filtered) do outKeys[#outKeys + 1] = rec.key end
            print(json.encode({ store = st.root, installed = outKeys, active_plugins = activePlugins }, true))
        else
            for _, rec in ipairs(filtered) do
                print(string.format("%-40s %-10s mode=%-8s key=%s%s",
                    tostring(rec.name or rec.key), tostring(rec.version or "?"), tostring(rec.mode or "?"),
                    rec.key, format_list_badges(rec)))
            end
            print(string.format("(%d installed package(s), %d active plugin(s))", #filtered, activePlugins))
        end
        return 0
    end

    if cmd == "artifacts" then
        local snap = inspect.store_snapshot(st)
        local filters = current_filters()
        local records = {}
        if #rest == 0 then
            for _, k in ipairs(util.keys(snap.all)) do
                local rec = inspect.enrich_artifact(snap, snap.all[k], { include_files = opts.files, file_depth = opts.depth })
                if inspect.matches_filters(rec, filters) then records[#records + 1] = rec end
            end
        else
            local seen = {}
            for _, q in ipairs(rest) do
                for _, m in ipairs(port.find_all_installed(st, q)) do
                    if not seen[m.key] then
                        local rec = inspect.enrich_artifact(snap, m, { include_files = opts.files, file_depth = opts.depth })
                        if inspect.matches_filters(rec, filters) then
                            seen[m.key] = true
                            records[#records + 1] = rec
                        end
                    end
                end
            end
        end
        local qLabel = (#rest > 0) and table.concat(rest, ", ") or "*"
        if opts.json then
            print(json.encode({ store = st.root, query = qLabel, count = #records, artifacts = records }, true))
        else
            if #records == 0 then
                print("no installed artifacts matching '" .. qLabel .. "' in " .. st.root)
            else
                -- Group output neatly by port when listing multiple ports / all ports
                local byPort = {}
                local portOrder = {}
                for _, rec in ipairs(records) do
                    local pn = rec.name or rec.key
                    if not byPort[pn] then byPort[pn] = {}; portOrder[#portOrder + 1] = pn end
                    byPort[pn][#byPort[pn] + 1] = rec
                end
                table.sort(portOrder)
                for _, pn in ipairs(portOrder) do
                    local bucket = byPort[pn]
                    if #portOrder > 1 then
                        print("--- Port: " .. pn .. " (" .. tostring(#bucket) .. " artifact(s)) ---")
                    end
                    for idx, rec in ipairs(bucket) do
                        inspect.print_artifact_detail(rec, idx, #bucket)
                        if opts.files and rec.files then
                            inspect.print_file_tree(rec.files, "  ")
                        end
                    end
                end
                print(string.format("(%d coexisting artifact(s) matching '%s' across %d port(s) in %s)",
                    #records, qLabel, #portOrder, st.root))
            end
        end
        return 0
    end

    if cmd == "tree" then
        local target = assert(rest[1], "usage: gcpkg tree <port|manifest-key> [--files] [--runtime-only|--build-only] [--depth N] [--all] [--json]")
        local snap = inspect.store_snapshot(st)
        local matches = port.find_all_installed(st, target)
        if #matches == 0 then
            error("E_PORT_NOT_INSTALLED: '" .. tostring(target) .. "' is not installed in store " .. st.root)
        end
        local graphOpts = {
            runtime_only = opts.runtime_only,
            build_only = opts.build_only,
            depth = opts.depth,
            include_files = opts.files,
            expand_shared = opts.expand_shared,
            build_id = opts.build_id,
        }
        if #matches == 1 or opts.all then
            local results = {}
            for _, m in ipairs(matches) do
                results[#results + 1] = inspect.build_dependency_graph(snap, m.key, graphOpts)
            end
            if opts.json then
                print(json.encode(#results == 1 and results[1] or { store = st.root, query = target, trees = results }, true))
            else
                for _, r in ipairs(results) do
                    inspect.print_dependency_tree(r, { include_files = opts.files })
                end
            end
            return 0
        end
        print("Multiple coexisting artifacts match '" .. tostring(target) .. "' in " .. st.root .. " (pass exact <key> or --all):")
        for idx, m in ipairs(matches) do
            inspect.print_artifact_detail(inspect.enrich_artifact(snap, m), idx, #matches)
        end
        return 0
    end

    if cmd == "files" then
        local target = assert(rest[1], "usage: gcpkg files <port|manifest-key> [--recursive|--tree] [--depth N] [--json]")
        local snap = inspect.store_snapshot(st)
        local m = assert(port.find_installed(st, target), "E_PORT_NOT_INSTALLED: '" .. tostring(target) .. "' not found in " .. st.root)
        if opts.cascade or opts.tree then
            local res = inspect.build_dependency_graph(snap, m.key, {
                runtime_only = opts.runtime_only,
                build_only = opts.build_only,
                include_files = true,
                file_depth = opts.depth,
                expand_shared = opts.expand_shared,
            })
            if opts.json then
                print(json.encode(res, true))
            else
                inspect.print_dependency_tree(res, { include_files = true })
            end
            return 0
        end
        local fInfo = inspect.scan_artifact_files(st, m, { file_depth = opts.depth })
        if opts.json then
            print(json.encode({ store = st.root, key = m.key, port = m.name, version = m.version, mode = m.mode, files = fInfo }, true))
        else
            print("=== Files of " .. tostring(m.key) .. " (" .. tostring(m.name) .. " @" .. tostring(m.version or "?") .. ", mode=" .. tostring(m.mode or "?") .. ") ===")
            inspect.print_file_tree(fInfo, "")
        end
        return 0
    end

    if cmd == "why" or cmd == "rdeps" then
        local target = assert(rest[1], "usage: gcpkg " .. cmd .. " <port|manifest-key> [--runtime-only|--build-only] [--depth N] [--json]")
        local snap = inspect.store_snapshot(st)
        local matches = port.find_all_installed(st, target)
        if #matches == 0 then
            error("E_PORT_NOT_INSTALLED: '" .. tostring(target) .. "' is not installed in store " .. st.root)
        end
        local results = {}
        for _, m in ipairs(matches) do
            results[#results + 1] = inspect.build_reverse_tree(snap, m.key, {
                runtime_only = opts.runtime_only,
                build_only = opts.build_only,
                depth = opts.depth,
            })
        end
        if opts.json then
            print(json.encode(#results == 1 and results[1] or { store = st.root, query = target, results = results }, true))
        else
            for _, r in ipairs(results) do inspect.print_reverse_tree(r) end
        end
        return 0
    end

    if cmd == "logs" then
        local target = rest[1]
        if not target then
            local entries = fs.isdir(st.logs) and util.sorted_list(fs.listdir(st.logs) or {}) or {}
            if opts.json then
                print(json.encode({ store = st.root, logs_dir = st.logs, files = entries }, true))
            else
                print("Logs in " .. st.logs .. " (" .. tostring(#entries) .. "):")
                for _, e in ipairs(entries) do print("  - " .. e) end
            end
            return 0
        end
        local m = port.find_installed(st, target)
        local key = m and m.key or target
        local logPath = util.join(st.logs, key .. ".log")
        if not fs.isfile(logPath) then
            error("E_LOG_NOT_FOUND: no log file at " .. logPath)
        end
        local text = fs.read(logPath) or ""
        if opts.tail and opts.tail > 0 then
            local lines = util.lines(text)
            local start = math.max(1, #lines - opts.tail + 1)
            local slice = {}
            for li = start, #lines do slice[#slice + 1] = lines[li] end
            print(table.concat(slice, "\n"))
        else
            print(text)
        end
        return 0
    end

    if cmd == "info" then
        local target = assert(rest[1], "usage: gcpkg info <port|manifest-key> [--full|--tree|--files] [--all] [--json]")
        local snap = inspect.store_snapshot(st)
        local matches = port.find_all_installed(st, target)
        if #matches == 1 then
            local m = matches[1]
            if opts.tree or opts.full then
                local graphRes = inspect.build_dependency_graph(snap, m.key, {
                    runtime_only = opts.runtime_only,
                    build_only = opts.build_only,
                    depth = opts.depth,
                    include_files = opts.files,
                    expand_shared = opts.expand_shared,
                })
                if opts.json then
                    print(json.encode(graphRes, true))
                else
                    inspect.print_artifact_detail(graphRes.artifact)
                    print("")
                    inspect.print_dependency_tree(graphRes, { include_files = opts.files })
                end
                return 0
            end
            local rec = inspect.enrich_artifact(snap, m, { include_files = opts.files, file_depth = opts.depth })
            if opts.json or not opts.files then
                print(json.encode(rec, true))
            else
                inspect.print_artifact_detail(rec)
                if rec.files then inspect.print_file_tree(rec.files, "  ") end
            end
            return 0
        elseif #matches > 1 then
            if opts.all and (opts.tree or opts.full) then
                local graphs = {}
                for _, m in ipairs(matches) do
                    graphs[#graphs + 1] = inspect.build_dependency_graph(snap, m.key, {
                        runtime_only = opts.runtime_only,
                        build_only = opts.build_only,
                        depth = opts.depth,
                        include_files = opts.files,
                        expand_shared = opts.expand_shared,
                    })
                end
                if opts.json then
                    print(json.encode({ store = st.root, query = target, count = #graphs, artifacts = graphs }, true))
                else
                    for idx, g in ipairs(graphs) do
                        inspect.print_artifact_detail(g.artifact, idx, #graphs)
                        print("")
                        inspect.print_dependency_tree(g, { include_files = opts.files })
                        print("")
                    end
                end
                return 0
            end
            local records = {}
            for _, m in ipairs(matches) do
                records[#records + 1] = inspect.enrich_artifact(snap, m, { include_files = opts.files, file_depth = opts.depth })
            end
            if opts.json then
                print(json.encode({ store = st.root, query = target, count = #records, artifacts = records }, true))
            else
                for idx, rec in ipairs(records) do
                    inspect.print_artifact_detail(rec, idx, #records)
                    if opts.files and rec.files then inspect.print_file_tree(rec.files, "  ") end
                end
                print(string.format("(%d coexisting artifact(s); inspect full tree via `gcpkg info <key> --full` or `gcpkg tree <key>`)", #records))
            end
            return 0
        end
        local idxOpts = {
            store = st,
            offline = opts.offline,
            allow_insecure_registry = opts.allow_insecure_registry,
        }
        local roots = port.resolve_roots({ ports = opts.ports, store = st })
        local idx = graph.build_index(roots, idxOpts)
        local cid = graph.resolve_id(idx, target)
        local doc = cid and graph.ensure_entry_doc(idx.by_id[cid], idxOpts) or nil
        if doc then
            print(json.encode(doc.raw, true))
            return 0
        end
        error(format_port_not_found(idx, target))
    end

    if cmd == "install" then
        assert(#rest > 0, "usage: gcpkg install <port>...")
        local preloadedM = st and store.all_manifests(st) or nil
        local hostP, tgtP, hostF, tgtF = resolve_profile_facts(st, opts.target, preloadedM)
        local reqs = {}
        for _, r in ipairs(rest) do
            local p = features.parse_dep_spec(r)
            if opts.mode and not p.mode then p.mode = opts.mode end
            for _, f in ipairs(opts.features) do p.features[#p.features + 1] = f end
            reqs[#reqs + 1] = p
        end
        local installOpts = {
            ports = opts.ports,
            host_profile_id = hostP,
            target_profile_id = tgtP,
            host_facts = hostF,
            target_facts = tgtF,
            cli_providers = opts.providers,
            cli_pins = opts.pins,
            overrides = opts.overrides,
            force = opts.force,
            frozen = opts.frozen,
            safe = opts.safe,
            retention_intent = opts.retention_intent,
            offline = opts.offline,
            allow_host_install = opts.allow_host_install,
            allow_network_build = opts.allow_network_build,
            allow_nonfree = opts.allow_nonfree,
            allow_insecure_registry = opts.allow_insecure_registry,
            jobs = opts.jobs,
            trace = enableLiveTrace,
            trace_verbose = (opts.trace_verbose == true),
            trace_interval_ms = opts.trace_interval_ms or 1000,
            _all_manifests = preloadedM,
        }
        if opts.dry_run then
            local roots = port.resolve_roots({ ports = opts.ports, store = st })
            local idx = graph.build_index(roots, {
                store = st,
                offline = opts.offline,
                allow_insecure_registry = opts.allow_insecure_registry,
            })
            local planOpts = util.merge(installOpts, {
                store = st,
                store_providers = config.read_providers(st),
                store_modes = config.read_modes(st),
                store_pins = config.read_pins(st),
                store_options = config.read_options(st),
            })
            local plan = graph.plan(idx, reqs, planOpts)
            local sim = port.simulate_plan(st, plan, planOpts)
            if opts.json then
                print(json.encode({ dry_run = true, store = st.root, roots = sim.roots, order = sim.order }, true))
            else
                inspect.print_explained_plan(sim, { show_tree = true })
            end
            return 0
        end
        port.install(st, reqs, installOpts)
        return 0
    end

    if cmd == "uninstall" then
        assert(#rest > 0, "usage: gcpkg uninstall <port>... [--safe] [--cascade] [--autoremove] [--all] [--purge-host] [--purge-host-transitive] [--strict-purge-host] [--keep-src] [--keep-logs] [--dry-run] [--force]")
        if opts.safe then safety.configure({ safe = true, store_root = st.root }) end
        local res = port.uninstall(st, rest, {
            force = opts.force,
            cascade = opts.cascade,
            autoremove = opts.autoremove,
            all = opts.all,
            keep_src = opts.keep_src,
            keep_logs = opts.keep_logs,
            purge_host = opts.purge_host,
            purge_host_transitive = opts.purge_host_transitive,
            strict_purge_host = opts.strict_purge_host,
            dry_run = opts.dry_run,
        })
        if opts.json then
            print(json.encode({
                dry_run = res.dry_run,
                removed = util.map(res.removed, function(m)
                    return { name = m.name, version = m.version, key = m.key }
                end),
                cleaned_paths = res.cleaned_paths,
                unpinned = res.unpinned,
                host_will_remove = res.host_will_remove,
                host_removed = res.host_removed,
                host_kept_safe = res.host_kept_safe,
            }, true))
        elseif res.dry_run then
            print(string.format("[dry-run] would uninstall %d port(s) and remove %d store artifact(s)",
                #res.removed, #res.cleaned_paths))
            if #(res.host_will_remove or {}) > 0 then
                print("[dry-run] host packages that would be removed (" .. tostring(#res.host_will_remove) .. "):")
                for _, h in ipairs(res.host_will_remove) do
                    print(string.format("  - [%s] %s", tostring(h.channel), tostring(h.package)))
                end
            end
            if #(res.host_kept_safe or {}) > 0 then
                print("[dry-run] host packages KEPT SAFE (" .. tostring(#res.host_kept_safe) .. "):")
                for _, h in ipairs(res.host_kept_safe) do
                    print(string.format("  - [%s] %s (%s)", tostring(h.channel), tostring(h.package), tostring(h.reason)))
                end
            end
        else
            print(string.format("uninstalled %d port(s), cleaned %d store artifact(s)",
                #res.removed, #res.cleaned_paths))
            if #(res.host_removed or {}) > 0 then
                print("host packages removed (" .. tostring(#res.host_removed) .. "):")
                for _, h in ipairs(res.host_removed) do
                    print(string.format("  - [%s] %s", tostring(h.channel), tostring(h.package)))
                end
            end
            if #(res.host_kept_safe or {}) > 0 then
                print("host packages KEPT SAFE (" .. tostring(#res.host_kept_safe) .. "):")
                for _, h in ipairs(res.host_kept_safe) do
                    print(string.format("  - [%s] %s (%s)", tostring(h.channel), tostring(h.package), tostring(h.reason)))
                end
            end
        end
        return 0
    end

    if cmd == "gc" then
        local res = port.gc(st, {
            dry_run = opts.dry_run,
            prune_unpinned = opts.prune,
            clean_build = opts.clean_build,
            clean_cache = opts.clean_cache,
            clean_registry_cache = opts.clean_registry_cache,
        })
        if opts.json then
            print(json.encode(res, true))
        elseif res.dry_run then
            print(string.format("[dry-run] gc would remove %d artifact(s), %d manifest(s), %d dangling pin(s)",
                #res.removed, #res.pruned_manifests, #res.pruned_pins))
        else
            print(string.format("gc removed %d artifact(s), %d manifest(s), %d dangling pin(s)",
                #res.removed, #res.pruned_manifests, #res.pruned_pins))
        end
        return 0
    end

    if cmd == "verify" then
        local anyExplicit = opts.verify_metadata or opts.verify_content or opts.verify_runtime
                            or opts.verify_development or opts.verify_bindings or opts.full
        local verifyOpts = anyExplicit and {
            full = opts.full,
            metadata = opts.verify_metadata,
            content = opts.verify_content,
            runtime = opts.verify_runtime,
            development = opts.verify_development,
            bindings = opts.verify_bindings,
        } or {}
        local res = port.verify(st, verifyOpts)
        if opts.json then
            print(json.encode(res, true))
        else
            for _, e in ipairs(res.errors or {}) do log.error(e) end
            for _, w in ipairs(res.warnings or {}) do log.warn(w) end
            log.info(string.format("verified %d manifest(s): %d error(s), %d warning(s)",
                res.verified, #(res.errors or {}), #(res.warnings or {})))
        end
        return res.ok and 0 or 1
    end

    -- Dynamic dispatch strictly to plugins INSTALLED in `st` (Red Line 2)!
    local pluginCmd, cmdScope = bus.store_command(st, cmd)
    if pluginCmd and type(pluginCmd.handler) == "function" then
        local hostP, tgtP, hostF, tgtF = resolve_profile_facts(st, opts.target)
        local storePolicy = config.read_policy(st) or {}
        local cwdAbs = util.abs(fs.cwd())
        local function is_under(p, root)
            return util.is_within(p, root)
        end
        local extraWriteRoots = {}
        local cliCtx = {
            store = st,
            scope = cmdScope,
            opts = opts,
            args = rest,
            raw_args = rawAfterCmd,
            ports = opts.ports,
            allow_insecure_registry = opts.allow_insecure_registry == true,
            config = config.read_for_store(st),
            registries = config.read_registries(st),
            add_registry = function(entry) return config.add_registry(entry, st) end,
            remove_registry = function(nameOrUri) return config.remove_registry(nameOrUri, st) end,
            host_facts = hostF,
            target_facts = tgtF,
            host_profile_id = hostP,
            target_profile_id = tgtP,
            allow_write_root = function(dir)
                if type(dir) ~= "string" or dir == "" then return end
                local absDir = util.abs(dir)
                local sb = require("gcpkg.sandbox")
                if sb.is_forbidden_host_dir(absDir) then
                    error("E_FORBIDDEN_HOST_DIR: refusing allow_write_root on permanently forbidden host directory: " .. absDir)
                end
                if safety.is_protected_system_path(absDir) then
                    error("E_SANDBOX_VIOLATION: refusing allow_write_root on protected system path: " .. absDir)
                end
                local allowed = is_under(absDir, cwdAbs) or is_under(absDir, st.root)
                if not allowed and type(storePolicy.allowed_write_roots) == "table" then
                    for _, pr in ipairs(storePolicy.allowed_write_roots) do
                        if is_under(absDir, util.abs(tostring(pr))) then allowed = true; break end
                    end
                end
                if not allowed then
                    error("E_SANDBOX_VIOLATION: plugin command requested write root outside cwd/store/policy: " .. absDir)
                end
                paths.allow_root(absDir)
                if not util.contains(extraWriteRoots, absDir) then
                    extraWriteRoots[#extraWriteRoots + 1] = absDir
                end
                if cmdScope then
                    if type(cmdScope.allow_root) == "function" then
                        cmdScope:allow_root(absDir, true)
                    else
                        cmdScope.read_roots = cmdScope.read_roots or {}
                        cmdScope.read_roots[#cmdScope.read_roots + 1] = absDir
                        cmdScope.write_roots = cmdScope.write_roots or {}
                        cmdScope.write_roots[#cmdScope.write_roots + 1] = absDir
                    end
                end
            end,
            plan = function(reqs, popts)
                if not reqs or #reqs == 0 then return { roots = {}, order = {}, nodes = {} } end
                local parsed = {}
                for _, r in ipairs(reqs or {}) do
                    parsed[#parsed + 1] = (type(r) == "string") and features.parse_dep_spec(r) or r
                end
                popts = util.merge({
                    ports = opts.ports,
                    host_profile_id = hostP,
                    target_profile_id = tgtP,
                    host_facts = hostF,
                    target_facts = tgtF,
                    cli_providers = opts.providers,
                    allow_nonfree = opts.allow_nonfree,
                }, popts or {})
                local roots = port.resolve_roots({ ports = popts.ports, store = st })
                local idx = graph.build_index(roots, {
                    store = st,
                    offline = popts.offline or opts.offline,
                    allow_insecure_registry = popts.allow_insecure_registry or opts.allow_insecure_registry,
                })
                return graph.plan(idx, parsed, popts)
            end,
            install = function(reqs, iopts)
                if not reqs or #reqs == 0 then return {} end
                local parsed = {}
                for _, r in ipairs(reqs or {}) do
                    parsed[#parsed + 1] = (type(r) == "string") and features.parse_dep_spec(r) or r
                end
                iopts = util.merge({
                    ports = opts.ports,
                    host_profile_id = hostP,
                    target_profile_id = tgtP,
                    host_facts = hostF,
                    target_facts = tgtF,
                    cli_providers = opts.providers,
                    force = opts.force,
                    offline = opts.offline,
                    allow_host_install = opts.allow_host_install,
                    allow_network_build = opts.allow_network_build,
                    allow_nonfree = opts.allow_nonfree,
                    jobs = opts.jobs,
                }, iopts or {})
                return port.install(st, parsed, iopts)
            end,
            commit_artifact = function(stageDir, manifestSpec, copts)
                copts = copts or {}
                local dstSt = st
                if copts.store_root and tostring(copts.store_root) ~= "" and tostring(copts.store_root) ~= st.root then
                    dstSt = store.new(tostring(copts.store_root))
                end
                local pName = tostring(manifestSpec.name or "workspace/artifact")
                local pVer = tostring(manifestSpec.version or "0.1.0")
                local outName = tostring(manifestSpec.output_name or "default")
                local treeDig = store.compute_tree_digest(stageDir)
                local derivDig = manifestSpec.derivation_key or util.canonical_hash("gcpkg.derivation.v1", {
                    name = pName,
                    version = pVer,
                    profile_id = tostring(manifestSpec.profile_id or tgtP),
                    tree_digest = treeDig,
                    runtime_deps = manifestSpec.runtime_deps or {},
                })
                local outKey, outDig = store.output_key(pName, pVer, derivDig, outName)
                local finalPrefix = util.join(dstSt.pkg, outKey)
                local m = util.merge({
                    schema = 2,
                    key = outKey,
                    derivation_key = derivDig,
                    output_digest = outDig,
                    output_name = outName,
                    name = pName,
                    rel_id = pName,
                    version = pVer,
                    mode = "workspace",
                    profile_id = tgtP,
                    scope = "store",
                    portable = true,
                    hermetic = true,
                    install_state = "committed",
                    installed_at = os.time(),
                    prefix = finalPrefix,
                    prefix_rel = "pkg/" .. outKey,
                    tree_digest = treeDig,
                    content_digest = treeDig,
                    build_deps = {},
                    consume_deps = {},
                    runtime_deps = {},
                }, manifestSpec or {})
                m.key = outKey
                m.derivation_key = derivDig
                m.output_digest = outDig
                m.prefix = finalPrefix
                m.prefix_rel = "pkg/" .. outKey
                m.tree_digest = treeDig
                m.content_digest = treeDig
                -- Rewrite caller-declared relative prefix fields to finalPrefix (domain-agnostic, Red Line 1)
                for _, lf in ipairs(copts.prefix_rel_fields or {}) do
                    if type(m[lf]) == "table" then
                        for idx, v in ipairs(m[lf]) do
                            if type(v) == "string" and not util.isabs(v) then
                                m[lf][idx] = util.join(finalPrefix, v)
                            end
                        end
                    end
                end
                m.manifest_digest = store.compute_manifest_digest(m)
                local _, committed = store.commit_staged(dstSt, outKey, stageDir, m, {
                    force = copts.force == true,
                    verified_tree_digest = treeDig,
                })
                store.add_explicit_root(dstSt, outKey, { intent = copts.retention_intent or "development", port = pName })
                return committed
            end,
            load_store_scope = function(sopts)
                sopts = sopts or {}
                local rRoots = util.uniq(util.concat(extraWriteRoots, sopts.read_roots or {}))
                local wRoots = util.uniq(util.concat(extraWriteRoots, sopts.write_roots or {}))
                return bus.load_installed(st, util.merge(sopts, {
                    read_roots = rRoots,
                    write_roots = wRoots,
                    plugin_read_roots = rRoots,
                }))
            end,
        }
        return pluginCmd.handler(rest, cliCtx) or 0
    end

    error("E_COMMAND_NOT_INSTALLED: command '" .. tostring(cmd)
          .. "' is not a microkernel command and no installed plugin in store '"
          .. tostring(st.root) .. "' provides it")
end

return M
