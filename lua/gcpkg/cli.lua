-- gcpkg.cli -- Pure microkernel CLI dispatcher.
--
-- Microkernel contract:
--   Contains ZERO domain subcommands (no C/C++ compiler flags, no libc/stdlib/
--   ISA flags, no proxy/workspace/migrate/triplet/toolchain commands).
--   Handles ONLY:
--     1. Generic flag parsing (forwarding arbitrary `--key=val` / `--flag` to plugins)
--     2. R20 store write boundary setup
--     3. Built-in microkernel commands: `store`, `run`, `_run-one`, `help`
--     4. Dynamic dispatch to plugin-registered commands on `gcpkg.bus`
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local fs = require("gcpkg.fs")
local features = require("gcpkg.features")
local config = require("gcpkg.config")
local bus = require("gcpkg.bus")
local M = {}

local function flag_val(arg, prefix)
    if util.startswith(arg, prefix) then return arg:sub(#prefix + 1) end
    return nil
end

local function add_option_cli(optionsTbl, spec)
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

local function add_provider_cli(providersTbl, kv)
    local pk, pv = tostring(kv):match("^([^=]+)=(.+)$")
    if not pk then return end
    local okOpt, optMod = pcall(require, "gcpkg.options")
    if okOpt and optMod and type(optMod.parse_provider) == "function" then
        providersTbl[pk] = optMod.parse_provider(pk, pv)
    else
        providersTbl[pk] = { name = pv }
    end
end

-- Flags that take a separate space-delimited argument (`--key value`) when not
-- written with `=`. Generic unknown `--key=value` flags always work automatically;
-- `--key value` is supported for core flags + common single-value options.
local VALUE_FLAGS = {
    ["--store"] = "store",
    ["--share"] = "share",
    ["--name"] = "name",
    ["--dir"] = "dir", ["-C"] = "dir",
    ["--jobs"] = "jobs", ["-j"] = "jobs",
    ["--ready-file"] = "ready_file",
    ["--out"] = "out",
    ["--url"] = "url",
    ["--path"] = "path",
    ["--ref"] = "ref",
    ["--commit"] = "commit",
    ["--only"] = "only",
    ["--repo"] = "repo",
    ["--cmd"] = "cmd",
    ["--system"] = "system",
    ["--systems"] = "systems",
    ["--depends"] = "depends",
    ["--packages"] = "packages",
    ["--triplet"] = "triplet",
    ["--target"] = "target",
    ["--triple"] = "triple",
    ["--sysroot"] = "sysroot",
    ["--ssh-key"] = "ssh_key",
    ["--message"] = "message",
    ["--sha"] = "sha",
}

local function add_ports_cli(portsList, raw)
    for _, tok in ipairs(util.split(tostring(raw or ""), ":")) do
        if tok ~= "" then portsList[#portsList + 1] = tok end
    end
end

local function parse(args)
    local o = {
        requests = {}, options = {}, providers = {},
        jobs = gcpkg.sys.nproc(), no_cache = false,
        help = false, positional = {}, driver_opts = {},
        ports_list = {}, extra_ports = {},
    }
    local i = 1
    while i <= #args do
        local a = args[i]
        local function nextval()
            i = i + 1
            if not args[i] then error("missing value for " .. a) end
            return args[i]
        end
        if a == "-h" or a == "--help" then
            o.help = true
        elseif a == "--verbose" or a == "-v" then
            o.verbose = true
        elseif a == "--no-cache" then
            o.no_cache = true
        elseif a == "--local" then
            o.local_port = true
        elseif a == "--global" or a == "-g" then
            o.global = true
        elseif flag_val(a, "--ports=") then
            add_ports_cli(o.ports_list, flag_val(a, "--ports="))
        elseif a == "--ports" then
            add_ports_cli(o.ports_list, nextval())
        elseif flag_val(a, "--add-ports=") then
            add_ports_cli(o.extra_ports, flag_val(a, "--add-ports="))
        elseif a == "--add-ports" or a == "-P" then
            add_ports_cli(o.extra_ports, nextval())
        elseif flag_val(a, "--feature=") then
            features.add_request(o.requests, flag_val(a, "--feature="))
        elseif a == "--feature" or a == "-f" then
            features.add_request(o.requests, nextval())
        elseif flag_val(a, "--option=") then
            add_option_cli(o.options, flag_val(a, "--option="))
        elseif a == "--option" or a == "-o" then
            add_option_cli(o.options, nextval())
        elseif flag_val(a, "--provider=") then
            add_provider_cli(o.providers, flag_val(a, "--provider="))
        elseif a == "--provider" then
            add_provider_cli(o.providers, nextval())
        elseif flag_val(a, "--driver-opt=") then
            local dk, dv = flag_val(a, "--driver-opt="):match("^([^=]+)=(.*)$")
            if dk then o.driver_opts[dk] = dv end
        elseif a == "--driver-opt" then
            local dk, dv = nextval():match("^([^=]+)=(.*)$")
            if dk then o.driver_opts[dk] = dv end
        elseif flag_val(a, "--abi-extra=") then
            local ak, av = flag_val(a, "--abi-extra="):match("^([^=]+)=(.*)$")
            if ak then o.abi_extra = o.abi_extra or {}; o.abi_extra[ak] = av end
        elseif a == "--abi-extra" then
            local ak, av = nextval():match("^([^=]+)=(.*)$")
            if ak then o.abi_extra = o.abi_extra or {}; o.abi_extra[ak] = av end
        elseif flag_val(a, "--pkg=") or flag_val(a, "--pkgs=") then
            local v = flag_val(a, "--pkg=") or flag_val(a, "--pkgs=")
            o.pkgs = o.pkgs or {}
            for _, tok in ipairs(util.split(v, ",")) do
                if tok ~= "" then o.pkgs[#o.pkgs + 1] = tok end
            end
        elseif a == "--pkg" or a == "--pkgs" then
            o.pkgs = o.pkgs or {}
            for _, tok in ipairs(util.split(nextval(), ",")) do
                if tok ~= "" then o.pkgs[#o.pkgs + 1] = tok end
            end
        elseif a:match("^%-j(%d+)$") then
            o.jobs = tonumber(a:match("^%-j(%d+)$"))
        elseif VALUE_FLAGS[a] then
            local k = VALUE_FLAGS[a]
            local val = nextval()
            o[k] = (k == "jobs") and (tonumber(val) or o.jobs) or val
        elseif a:match("^%-%-([%w_%-]+)=(.*)$") then
            local rawK, rawV = a:match("^%-%-([%w_%-]+)=(.*)$")
            local normK = rawK:gsub("%-", "_")
            o[normK] = (normK == "jobs") and (tonumber(rawV) or o.jobs) or rawV
            o.driver_opts[normK] = rawV
        elseif a:match("^%-%-([%w_%-]+)$") then
            local rawK = a:match("^%-%-([%w_%-]+)$")
            local normK = rawK:gsub("%-", "_")
            -- If next token exists and isn't a flag and the key is commonly value-bearing,
            -- callers can pass `--key=val`; boolean flags set `true`.
            o[normK] = true
        else
            o.positional[#o.positional + 1] = a
        end
        i = i + 1
    end
    return o
end

local function print_usage()
    local lines = {
        "gcpkg " .. (gcpkg.version or "") .. " -- Pure microkernel Lua/plugin meta package manager",
        "",
        "Core microkernel commands:",
        "  gcpkg run --store DIR PORT... [--store DIR2 PORT...]  build & execute executable ports across stores",
        "  gcpkg store show|set|unset [DIR]                      inspect or configure default store",
        "  gcpkg help                                            show this help",
    }
    local byGroup = {}
    for _, c in ipairs(bus.commands()) do
        local g = (c.meta and c.meta.group) or "Plugins"
        byGroup[g] = byGroup[g] or {}
        byGroup[g][#byGroup[g] + 1] = c
    end
    for _, g in ipairs(util.keys(byGroup)) do
        lines[#lines + 1] = ""
        lines[#lines + 1] = g .. " (plugin commands):"
        for _, c in ipairs(byGroup[g]) do
            local usage = (c.meta and c.meta.usage) or ("gcpkg " .. c.name)
            local help = (c.meta and c.meta.help) or ""
            lines[#lines + 1] = string.format("  %-44s %s", usage, help)
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Core options: --store=DIR, --ports=DIR[:DIR], --share=DIR, -C DIR, -j N, -f PORT:FEAT, -o PORT:K=V, --no-cache, --verbose, -h"
    print(table.concat(lines, "\n"))
end

local function handle_store_cmd(o)
    local log = require("gcpkg.log")
    local sub = o.positional[2] or "show"
    if sub == "set" then
        local path = o.positional[3]
        if not path then error("gcpkg store set needs a directory") end
        local absolute = config.set_store(path)
        log.step("global store set to " .. absolute)
        log.info("  config: " .. config.path())
        return 0
    elseif sub == "unset" then
        config.unset_store()
        log.step("global store setting removed")
        return 0
    elseif sub == "show" then
        local root, source = config.resolve(o.store)
        log.step("store: " .. root)
        log.info("  source: " .. source)
        log.info("  config: " .. config.path())
        log.info("  persistent: " .. (config.store() or "(none)"))
        return 0
    end
    error("unknown store action '" .. tostring(sub) .. "' (expected show|set|unset)")
end

function M.main(args)
    args = args or gcpkg.args or {}

    -- Fast-path multi-store executable port runner BEFORE flattening `--store`!
    local firstNonFlag = nil
    for _, tok in ipairs(args) do
        if tok == "-h" or tok == "--help" then break end
        if tok:sub(1, 1) ~= "-" then firstNonFlag = tok; break end
    end
    if firstNonFlag == "run" then
        local runner = require("gcpkg.runner")
        return runner.cli_run(args)
    elseif firstNonFlag == "_run-one" then
        local runner = require("gcpkg.runner")
        return runner.cli_run_one(args)
    end

    local o = parse(args)
    if o.verbose then gcpkg.sys.set_verbose(true) end

    -- Establish R20 hard write boundary BEFORE any plugin or state write.
    local okRel, relocateMod = pcall(require, "gcpkg.relocate")
    local rawStoreArg = o.store or gcpkg.sys.getenv("GCPKG_STORE")
    local remoteStoreTarget = nil
    local boundaryStore, boundarySource
    if rawStoreArg and okRel and relocateMod and relocateMod.is_remote(rawStoreArg) then
        remoteStoreTarget = relocateMod.parse_target(rawStoreArg)
        local localStage = gcpkg.sys.getenv("GCPKG_LOCAL_STAGE_STORE")
        if localStage and localStage ~= "" then
            boundaryStore, boundarySource = util.abs(localStage), "GCPKG_LOCAL_STAGE_STORE"
        else
            local cfgLocal = config.store()
            if cfgLocal and not relocateMod.is_remote(cfgLocal) then
                boundaryStore, boundarySource = util.abs(cfgLocal), "local-stage(config)"
            else
                boundaryStore, boundarySource = util.abs(util.join(fs.cwd(), ".gcpkg", "remote-stage")), "local-stage(cwd)"
            end
        end
    else
        boundaryStore, boundarySource = config.resolve(o.store)
    end
    paths.configure(boundaryStore)

    local cmd = o.positional[1]
    if o.help or not cmd or cmd == "help" then
        print_usage()
        return 0
    end
    if cmd == "store" then
        return handle_store_cmd(o)
    end

    -- Resolve port roots & activate any plugin ports inside them.
    local port = require("gcpkg.port")
    local storeMod = require("gcpkg.store")
    local okWs, ws = pcall(require, "gcpkg.workspace")
    local okMg, managed = pcall(require, "gcpkg.managed")

    local publicRoots
    if type(o.ports_list) == "table" and #o.ports_list > 0 then
        publicRoots = util.deepcopy(o.ports_list)
    elseif type(o.ports) == "string" and o.ports ~= "" then
        publicRoots = util.split(o.ports, ":")
    else
        publicRoots = port.default_roots()
    end
    if type(o.extra_ports) == "table" and #o.extra_ports > 0 then
        publicRoots = util.concat(o.extra_ports, publicRoots)
    end
    local function resolve_project_dir(opts)
        if opts.dir then return util.abs(opts.dir) end
        local extra = opts.positional[2]
        if extra and not extra:match("^%-") then return util.abs(extra) end
        return (okWs and ws and ws.find_root(fs.cwd())) or fs.cwd()
    end

    local projDir = (okWs and ws) and ws.find_root(o.dir or fs.cwd()) or nil
    if not projDir and (cmd == "inject" or cmd == "build" or cmd == "compdb") then
        local cand = resolve_project_dir(o)
        if fs.isfile(util.join(cand, "gcpkg.yaml")) or fs.isfile(util.join(cand, "gcpkg.lock")) then
            projDir = cand
        end
    end
    local py = (projDir and okWs and ws) and ws.read_yaml(util.join(projDir, "gcpkg.yaml")) or {}
    local rawRoots = (okWs and ws) and ws.roots(projDir, publicRoots, py) or publicRoots
    local roots = port.expand_roots(util.map(rawRoots, function(r) return util.abs(r) end))
    port.set_roots(roots)

    local st = storeMod.new(boundaryStore)
    st.source = boundarySource
    gcpkg.sys.add_root(util.join(st.root, "lua"))

    local wsRoot = (okMg and managed) and managed.find_root(o.dir or fs.cwd()) or nil
    local wy = (wsRoot and okWs and ws) and ws.read_yaml(util.join(wsRoot, "workspace.yaml")) or {}

    local env = {
        store = st,
        roots = roots,
        public_roots = publicRoots,
        project_dir = projDir,
        project_yaml = py,
        workspace_root = wsRoot,
        workspace_yaml = wy,
        remote_store_target = remoteStoreTarget,
        resolve_project_dir = resolve_project_dir,
    }

    -- Let registered plugins initialize their per-process state (proxy, toolchain, etc.).
    bus.emit("cli_prepare", o, env)

    local okOpt, optionsMod = pcall(require, "gcpkg.options")
    local mergedProviders = util.merge(
        config.read_providers(),
        (okOpt and optionsMod) and optionsMod.providers_from_yaml(wy) or {},
        (okOpt and optionsMod) and optionsMod.providers_from_yaml(py) or {},
        o.providers or {}
    )
    local cfg = {
        store = st, ports = roots, requests = o.requests, options = o.options,
        providers = mergedProviders,
        strict_versions = o.strict_versions,
        frozen_lockfile = o.frozen_lockfile or o.locked,
        jobs = o.jobs,
        no_cache = o.no_cache, share = o.share or gcpkg.sys.share(),
        system = o.system, systems = o.systems, cmd = o.cmd,
        commands = o.commands, out = o.out, install_prefix = o.install_prefix,
        build_dir = o.build_dir, compdb = o.compdb,
        workspace_root = o.workspace_root, project_name = o.project_name,
        dry_run = o.dry_run, update = o.update, force = o.force,
    }

    -- Dispatch to plugin-registered command.
    local entry = bus.command(cmd)
    if entry and type(entry.handler) == "function" then
        return entry.handler(o, cfg, env)
    end

    -- Fallback hooks (e.g. registered driver commands like `gcpkg clang ...`).
    for _, res in ipairs(bus.collect("cli_fallback_command", cmd, o, cfg, env) or {}) do
        if type(res) == "number" then return res end
    end

    require("gcpkg.log").error("unknown command: " .. tostring(cmd))
    print_usage()
    return 1
end

return M
