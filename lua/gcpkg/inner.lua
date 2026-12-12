-- Pure microkernel inner build-system driver for projects managed by gcpkg.
--
-- Zero build-system or foreign package-manager commands are hardcoded here:
-- `inner.run()` dynamically dispatches to whichever `core-ports/systems/<name>`
-- or `core-ports/channels/<name>` plugin implements `run_inner` (or `all`).

local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local detect = require("gcpkg.detect")
local log = require("gcpkg.log")
local buildRules = require("gcpkg.build_rules")
local channels = require("gcpkg.channels")

local M = {}

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local SYSTEM_ALIASES = {
    makefile = "make",
    canon = "conan",
}

local function normalizeSystem(s)
    local k = trim(s):lower()
    return SYSTEM_ALIASES[k] or k
end

local function systems(v)
    if v == nil or v == "" then return nil end
    if type(v) == "table" then
        local out = {}
        for _, x in ipairs(v) do
            local s = trim(x):lower()
            if s ~= "" then out[#out + 1] = s end
        end
        return #out > 0 and out or nil
    end
    local out = {}
    for part in tostring(v):gmatch("[^,%s]+") do out[#out + 1] = trim(part):lower() end
    return #out > 0 and out or nil
end

local function command(v)
    if v == nil or v == false or v == "" then return {} end
    if type(v) == "table" then
        if #v > 0 and type(v[1]) == "table" then
            local out = {}
            for _, argv in ipairs(v) do out[#out + 1] = command(argv) end
            return out
        end
        local out = {}
        for _, part in ipairs(v) do out[#out + 1] = tostring(part) end
        return out
    end
    return util.shellsplit(tostring(v))
end

local function commandSteps(v)
    local c = command(v)
    if #c == 0 then return {} end
    if type(c[1]) == "table" then return c end
    return { c }
end

local function tokens(ctx, opts)
    local inject = ctx.inject or error("inner: missing injected dependency context")
    local files = inject.files or {}
    local buildRaw = opts.build_dir or ctx.build_dir or files.build_dir
    local prefixRaw = opts.install_prefix or files.install_prefix
    local build = buildRaw and util.abs(buildRaw) or ""
    local prefix = prefixRaw and util.abs(prefixRaw) or ""
    local env = ctx.env or {}
    local out = {
        ["@root@"] = files.root, ["@workspace@"] = files.root,
        ["@project@"] = ctx.project_dir, ["@src@"] = ctx.project_dir,
        ["@build@"] = build, ["@prefix@"] = prefix, ["@inject@"] = files.dir,
        ["@jobs@"] = tostring(ctx.jobs or gcpkg.sys.nproc()),
        ["@deps@"] = files.deps, ["@env@"] = files.env,
        ["@pkgconfig@"] = files.pkgconfig, ["@compdb@"] = files.compdb,
        ["@cc@"] = env.CC or (ctx.compiler or {}).wrapper_cc or "cc",
        ["@cxx@"] = env.CXX or (ctx.compiler or {}).wrapper_cxx or "c++",
    }
    -- Dynamically expose every plugin-contributed file key as `@<key>@`.
    for k, v in pairs(files) do
        if type(v) == "string" and not out["@" .. k .. "@"] then
            out["@" .. k .. "@"] = v
        end
    end
    return out
end

local function expand(argv, ctx, opts)
    local t = tokens(ctx, opts)
    local out = {}
    for _, a in ipairs(argv) do
        -- Single-pass deterministic token substitution (prevents order-dependent re-expansion).
        local s = tostring(a):gsub("@[%w_]+@", function(tok)
            local v = t[tok]
            return v ~= nil and tostring(v) or tok
        end)
        out[#out + 1] = s
    end
    return out
end

local function exec(ctx, argv, opts, extra)
    extra = extra or {}
    local cmd = expand(argv, ctx, opts)
    log.info("  inner: " .. table.concat(cmd, " "))
    return ctx.exec(cmd, {
        cwd = extra.cwd or ctx.project_dir, log = ctx.log,
        env = extra.env, quiet = extra.quiet, check = extra.check,
    })
end

local function compdbCandidates(ctx, opts)
    local files = ctx.inject.files
    local build = util.abs(opts.build_dir or ctx.build_dir or files.build_dir)
    return {
        files.compdb,
        util.join(build, "compile_commands.json"),
        util.join(ctx.project_dir, "compile_commands.json"),
        util.join(files.dir, "compile_commands.json"),
    }
end

local function collectCompdb(ctx, opts, out)
    local seen = {}
    for _, p in ipairs(compdbCandidates(ctx, opts)) do
        if fs.isfile(p) and not seen[p] then
            seen[p] = true
            out[#out + 1] = p
        end
    end
    return out
end

local function runCustom(ctx, opts, value, compdb)
    for _, argv in ipairs(commandSteps(value)) do
        exec(ctx, argv, opts)
    end
    collectCompdb(ctx, opts, compdb)
end

local innerHelpers = {
    exec = exec,
    collect_compdb = collectCompdb,
    run_custom = runCustom,
}

local function runPlugin(ctx, system, opts, compdb)
    local canon = normalizeSystem(system)
    local roots = ctx.cfg and ctx.cfg.ports or ctx.ports
    local st = ctx.cfg and ctx.cfg.store or ctx.store

    if buildRules.spec_for(canon, roots) then
        local impl = buildRules.load(canon, { store = st, roots = roots })
        if type(impl.run_inner) == "function" then
            impl.run_inner(ctx, opts, compdb, innerHelpers)
            return true
        end
        if type(impl.all) ~= "function" then
            error("inner build-system plugin '" .. canon .. "' implements neither run_inner() nor all()")
        end
        local files = ctx.inject.files
        local result = impl.all {
            src = ctx.project_dir,
            build_dir = util.abs(opts.build_dir or ctx.build_dir or files.build_dir),
            prefix = files.install_prefix,
            exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
            env = ctx.env,
        }
        for _, p in ipairs((result and result.compdb_files) or {}) do compdb[#compdb + 1] = p end
        collectCompdb(ctx, opts, compdb)
        return true
    end

    if channels.spec_for(canon, roots) then
        local ch = channels.load(canon, { direct = true, roots = roots })
        if type(ch) == "table" and type(ch.run_inner) == "function" then
            ch.run_inner(ctx, opts, compdb, innerHelpers)
            return true
        end
    end

    return false
end

function M.systems_for(src, opts)
    opts = opts or {}
    local explicit = systems(opts.systems or opts.system)
    if explicit and #explicit > 0 then return explicit end
    local kinds = detect.build_systems(src)
    if #kinds == 0 then return { "none" } end
    return kinds
end

function M.run(ctx, opts)
    opts = opts or {}
    local compdb = {}
    if opts.cmd then
        runCustom(ctx, opts, opts.cmd, compdb)
        return { compdb_files = util.uniq(compdb) }
    end
    local list = M.systems_for(ctx.project_dir, opts)
    local commands = opts.commands or {}
    for _, rawSystem in ipairs(list) do
        local system = normalizeSystem(rawSystem)
        log.step("inner system " .. rawSystem .. " for " .. (ctx.name or util.basename(ctx.project_dir)))
        local custom = commands.all or commands[rawSystem] or commands[system]
        if custom then
            runCustom(ctx, opts, custom, compdb)
        elseif system == "auto" then
            local roots = ctx.cfg and ctx.cfg.ports or ctx.ports
            local detected = detect.build_systems(ctx.project_dir, roots)
            local subCommands = util.deepcopy(commands)
            subCommands.auto = nil
            for _, s in ipairs(detected) do
                if s ~= "auto" and s ~= "none" then
                    local innerOpts = util.merge(opts, { systems = { s }, commands = subCommands })
                    local result = M.run(ctx, innerOpts)
                    for _, p in ipairs(result.compdb_files or {}) do compdb[#compdb + 1] = p end
                end
            end
        elseif system == "none" then
            log.info("  no inner build system declared; injection files are ready")
        elseif not runPlugin(ctx, system, opts, compdb) then
            error("unsupported inner system: " .. tostring(rawSystem))
        end
    end
    return { compdb_files = util.uniq(compdb) }
end

return M
