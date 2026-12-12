-- Project mode.
--
-- A project is just a directory containing gcpkg.lua (build description) and
-- gcpkg.yaml (feature selection). `gcpkg build <dir>` builds every dependency,
-- then builds the project, then writes ONE compile_commands.json covering the
-- project AND all transitive dependencies. clangd can therefore jump from
-- project code into a dependency's headers/sources and back again.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local features = require("gcpkg.features")
local store = require("gcpkg.store")
local compdb = require("gcpkg.compdb")
local port = require("gcpkg.port")
local workspace = require("gcpkg.workspace")
local proxy = require("gcpkg.proxy")
local inject = require("gcpkg.inject")
local inner = require("gcpkg.inner")
local toolchain = require("gcpkg.toolchain")
local optionsMod = require("gcpkg.options")
local paths = require("gcpkg.paths")
local M = {}

local function load(project_dir)
    local luaPath = util.join(project_dir, "gcpkg.lua")
    local buildLuaPath = util.join(project_dir, "build.lua")
    local yamlPath = util.join(project_dir, "gcpkg.yaml")
    local y = yaml.parse_file(yamlPath) or {}
    gcpkg.sys.add_root(util.join(project_dir, "lua"))
    gcpkg.sys.add_root(util.join(project_dir, ".gcpkg", "lua"))
    local scriptPath = nil
    if fs.isfile(luaPath) then
        scriptPath = luaPath
    elseif fs.isfile(buildLuaPath) and fs.isfile(yamlPath) then
        scriptPath = buildLuaPath
    end
    if not scriptPath then
        -- A project can be described by gcpkg.yaml alone.  gcpkg then drives
        -- the project's OWN build systems (CMake, GN, Meson, Conan, Makefile)
        -- without ever rewriting its sources.
        if not fs.isfile(yamlPath) then
            error("no gcpkg.lua, build.lua, or gcpkg.yaml in " .. project_dir)
        end
        local auto = {
            name = y.project or util.basename(project_dir),
            version = y.version or "0",
            dependencies = {},
            systems = y.systems or y.system,
            commands = y.commands or {},
            cmd = y.cmd,
            conan_cmd = y.conan_cmd or y.canon_cmd,
            canon_cmd = y.canon_cmd,
        }
        auto.build = function(ctx)
            return inner.run(ctx, {
                systems = ctx.cfg and (ctx.cfg.systems or ctx.cfg.system) or auto.systems,
                commands = auto.commands,
                conan_cmd = auto.conan_cmd,
                canon_cmd = auto.canon_cmd,
                cmd = (ctx.cfg and ctx.cfg.cmd) or auto.cmd,
                build_dir = ctx.build_dir,
                install_prefix = ctx.install_prefix,
            })
        end
        return auto, y
    end
    local spec = gcpkg.sys.loadchunk(scriptPath)
    if type(spec) ~= "table" then
        error(scriptPath .. " must return a table")
    end
    return spec, y
end

local function mergeRequests(base, fromYaml)
    local out = util.deepcopy(base or {})
    for _, portName in ipairs(util.keys(fromYaml)) do
        local entry = fromYaml[portName]
        for _, f in ipairs(entry.enable or {}) do
            features.add_request(out, portName .. ":" .. f)
        end
        for _, f in ipairs(entry.disable or {}) do
            features.add_request(out, "-" .. portName .. ":" .. f)
        end
    end
    return out
end

local function collectManifests(manifests, cfg)
    local ordered, seen = {}, {}
    local function visit(m)
        if not m or not m.key or seen[m.key] then
            return
        end
        seen[m.key] = true
        for _, depKey in ipairs(m.deps or {}) do
            visit(store.read_manifest(cfg.store, depKey))
        end
        ordered[#ordered + 1] = m
    end
    for _, m in ipairs(manifests) do
        visit(m)
    end
    return ordered
end

function M.build(projectDir, cfg, opts)
    opts = opts or {}
    cfg = cfg or {}
    projectDir = fs.realpath(projectDir or fs.cwd())
    paths.allow_root(projectDir)
    local spec, y = load(projectDir)
    local prevTc = toolchain.with_project_abi(y.abi, y.toolchain)
    local okRun, resOrErr = pcall(function()
    local requests = mergeRequests(cfg.requests, features.from_yaml(y))
    local mergedOpts = optionsMod.from_project(y, spec, cfg.options)
    -- Project-private ports (gcpkg-ports/) + the user registry + the public
    -- registry. First match wins, so a project can override one library
    -- without forking the shared registry.
    local roots = workspace.roots(projectDir, cfg.ports or port.get_roots(), y)
    local mergedProviders = util.merge(cfg.providers or {}, optionsMod.providers_from_yaml(y))
    local projectCfg = util.merge(cfg, {
        requests = requests,
        ports = roots,
        options = mergedOpts,
        providers = mergedProviders,
        project_dir = projectDir,
        strict_versions = cfg.strict_versions or y.strict_versions == true,
    })

    -- Deps may live in gcpkg.lua, in the project's managed gcpkg.yaml block,
    -- or (opt-in) in the user's global gcpkg.yaml. First declaration wins.
    local depSpecs = workspace.effective_dependencies(projectDir, y,
        cfg.store and cfg.store.root, spec)
    local manifests = {}
    for _, dep in ipairs(depSpecs) do
        manifests[#manifests + 1] = port.install_or_backend(dep, projectCfg)
    end
    local ordered = collectManifests(manifests, projectCfg)

    -- Gate 1: graph-time ABI / libc / C++ stdlib / diamond version / ISA conflict check
    local hostFacts = require("gcpkg.host_facts").collect({ skip_gpu = true })
    local activeAbi = toolchain.abi_profile(hostFacts)
    local compatMod = require("gcpkg.compat")
    local graphCheck = compatMod.check_graph(ordered, activeAbi, hostFacts, {
        project_name = spec.name or y.project or util.basename(projectDir),
        consumer_name = spec.name or y.project or util.basename(projectDir),
        consumer_compiler = toolchain.active_compiler_family(),
    })
    if #(graphCheck.warnings or {}) > 0 then
        require("gcpkg.log").warn(compatMod.format_report({ warnings = graphCheck.warnings }))
    end
    if not graphCheck.ok then
        error(compatMod.format_report(graphCheck, "dependency compatibility check failed for project " .. tostring(spec.name or util.basename(projectDir))), 0)
    end
    if cfg.frozen_lockfile or y.frozen_lockfile == true then
        workspace.verify_lock(projectDir, ordered, activeAbi)
    end

    local includes, libdirs, libs, defines, linkFlags = {}, {}, {}, {}, {}
    for _, m in ipairs(ordered) do
        includes = util.concat(includes, m.includes or {})
        libdirs = util.concat(libdirs, m.libdirs or {})
        defines = util.concat(defines, m.defines or {})
        linkFlags = util.concat(linkFlags, m.link_flags or {})
    end
    -- Static linking: dependents before dependencies, BUT keep the order of
    -- libs inside one manifest (libssl before libcrypto, brotlidec before
    -- brotlicommon, ...). Reversing a flat list would break those pairs.
    for i = #ordered, 1, -1 do
        libs = util.concat(libs, ordered[i].libs or {})
    end

    local gdir = util.join(projectDir, ".gcpkg")
    local buildDir = util.join(gdir, "build")
    local installPrefix = util.abs(spec.install_prefix or y.install_prefix or
                                   util.join(gdir, "install"), projectDir)
    local projectLog = util.join(gdir, "logs", "project.log")
    local jsonl = util.join(gdir, "compdb", "project.jsonl")
    fs.mkdirs(buildDir)
    fs.mkdirs(installPrefix)
    fs.mkdirs(util.dirname(projectLog))
    fs.mkdirs(util.dirname(jsonl))
    -- vcpkg-style injection: toolchain/cache/native files, env scripts,
    -- pkg-config dir, CANON_* / GCPKG_* variables, all generated under .gcpkg.
    local injection = inject.generate(ordered, {
        out_dir = util.join(gdir, "inject"), project_dir = projectDir,
        workspace_root = projectDir, project_name = spec.name or y.project or util.basename(projectDir),
        build_dir = buildDir, install_prefix = installPrefix,
        compdb = util.join(buildDir, "compile_commands.json"),
        systems = cfg.systems or cfg.system or spec.systems or y.systems or y.system,
        projects = spec.projects or y.projects or {},
        roots = roots,
    })
    if opts.skip_build ~= true then
        fs.write(projectLog, "== gcpkg project " .. (spec.name or util.basename(projectDir)) .. " ==\n")
        fs.write(jsonl, "")
    end

    -- Same interception trick for projects: any build system invoked through
    -- ctx.exec (make, autotools, cargo, ...) contributes compdb entries too.
    local wrapper = gcpkg.sys.wrapper_bin()
    local wrapperReal = fs.realpath(wrapper) or wrapper
    local binDir = util.join(gdir, "bin")
    local ccLink, cxxLink = util.join(binDir, "cc"), util.join(binDir, "c++")
    if not fs.isfile(ccLink) or fs.realpath(ccLink) ~= wrapperReal then fs.symlink(wrapper, ccLink) end
    if not fs.isfile(cxxLink) or fs.realpath(cxxLink) ~= wrapperReal then fs.symlink(wrapper, cxxLink) end
    local function safeCompiler(kind)
        local c = gcpkg.sys.compiler(kind)
        local cReal = c and fs.realpath(c) or c
        if not c or c == "" or c == ccLink or c == cxxLink or cReal == wrapperReal or tostring(c):find("gcpkg-intercept", 1, true) then
            c = toolchain.compiler_for_files(kind)
        end
        return c
    end
    local ccReal = safeCompiler("cc")
    local cxxReal = safeCompiler("cxx")
    local injectBase = util.merge(proxy.env(), injection.env)
    local interceptEnv = util.merge(injectBase, toolchain.env(injectBase), {
        CC = ccLink,
        CXX = cxxLink,
        GCPKG_CC_REAL = ccReal,
        GCPKG_CXX_REAL = cxxReal,
        GCPKG_INTERCEPT_LOG = jsonl,
        GCPKG_INTERCEPT_TAG = "project:" .. (spec.name or "project"),
    })
    if gcpkg.sys.os() == "linux" then
        local rawPath = interceptEnv.PATH or gcpkg.sys.getenv("PATH") or ""
        if rawPath:find("/mnt/", 1, true) then
            local storeRoot = (cfg.store and cfg.store.root or ""):gsub("/+$", "")
            local storePrefix = storeRoot ~= "" and (storeRoot .. "/") or nil
            local kept, dropped = {}, 0
            for seg in rawPath:gmatch("[^:]+") do
                local inStore = storePrefix and ((seg == storeRoot) or (seg:sub(1, #storePrefix) == storePrefix))
                if not inStore and (seg:match("^/mnt/[a-zA-Z]/") or seg:match("^/mnt/[a-zA-Z]$")) then
                    dropped = dropped + 1
                else
                    kept[#kept + 1] = seg
                end
            end
            if dropped > 0 and #kept > 0 then
                interceptEnv.PATH = table.concat(kept, ":")
            end
        end
    end

    local log = require("gcpkg.log")
    local ctx = {
        name = spec.name or y.project or util.basename(projectDir),
        version = spec.version or "0",
        project_dir = projectDir,
        build_dir = buildDir,
        gcpkg_dir = gdir,
        inject = injection,
        inject_dir = injection.dir,
        install_prefix = installPrefix,
        cfg = projectCfg,
        ports = roots,
        store = projectCfg.store,
        log = projectLog,
        jobs = cfg.jobs or gcpkg.sys.nproc(),
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        defines = util.uniq(defines),
        link_flags = util.uniq(linkFlags),
        dependencies = ordered,
        features = requests,
        arch = toolchain.target_arch(),
        os = toolchain.target_os(),
        intercept_log = jsonl,
        compdb_log = jsonl,
        env = interceptEnv,
        compiler = { cc = ccReal, cxx = cxxReal,
                     wrapper_cc = ccLink, wrapper_cxx = cxxLink },
    }
    ctx.exec = function(cmd, o)
        o = o or {}
        return gcpkg.exec(cmd, {
            cwd = o.cwd or projectDir,
            env = util.merge(interceptEnv, o.env or {}),
            log = o.log or projectLog,
            quiet = o.quiet,
            check = o.check,
        })
    end
    ctx.capture = function(cmd, o)
        o = o or {}
        return gcpkg.capture(cmd, { cwd = o.cwd or projectDir,
                                    env = util.merge(interceptEnv, o.env or {}) })
    end
    ctx.record = function(entry)
        return compdb.record(jsonl, entry)
    end
    ctx.dep = function(name)
        for _, m in ipairs(ordered) do
            if m.name == name or m.key == name then
                return m
            end
        end
        return nil
    end
    ctx.inner = function(o) return inner.run(ctx, o) end

    if opts.skip_build ~= true then
        local explicitSys = opts.systems or opts.system or cfg.systems or cfg.system
        local explicitCmd = opts.cmd or cfg.cmd
        local hasExplicitSys = false
        if type(explicitSys) == "table" then
            hasExplicitSys = #explicitSys > 0
        elseif explicitSys ~= nil and explicitSys ~= "" and explicitSys ~= "gcpkg" and explicitSys ~= "lua" then
            hasExplicitSys = true
        end
        local useExplicitInner = (explicitCmd ~= nil and explicitCmd ~= "") or hasExplicitSys
        if not useExplicitInner and type(spec.build) ~= "function" then
            error(projectDir .. "/gcpkg.lua (or build.lua) must define build(ctx), or remove it to auto-drive the inner build system")
        end
        toolchain.describe_once()
        log.step("building project " .. ctx.name)
        local buildStart = gcpkg.sys.now and gcpkg.sys.now() or nil
        local extras
        if useExplicitInner then
            extras = inner.run(ctx, {
                systems = explicitSys,
                commands = y.commands or {},
                conan_cmd = y.conan_cmd or y.canon_cmd,
                canon_cmd = y.canon_cmd,
                cmd = explicitCmd,
                build_dir = ctx.build_dir,
                install_prefix = ctx.install_prefix,
            }) or {}
        else
            extras = spec.build(ctx) or {}
        end
        if buildStart and gcpkg.sys.now then
            log.info("  compiled in " ..
                     string.format("%.1fs", gcpkg.sys.now() - buildStart))
        end
        if #(extras.compdb_files or {}) > 0 then
            local json = require("gcpkg.json")
            local lines = {}
            for _, extra in ipairs(extras.compdb_files) do
                for _, e in ipairs(compdb.read(extra, "json")) do
                    lines[#lines + 1] = json.encode(e)
                end
            end
            if #lines > 0 then
                fs.append(jsonl, table.concat(lines, "\n") .. "\n")
            end
        end
    end

    -- Merge: project entries + every dependency's entries (transitively).
    local entries = compdb.read(jsonl)
    for _, m in ipairs(ordered) do
        -- Both sources are merged (dedup makes this idempotent): native build
        -- systems such as CMake emit compile_commands.json, while hand-written
        -- Makefiles are captured by gcpkg-intercept into JSONL.
        if m.compdb_jsonl then
            entries = util.concat(entries, compdb.read(m.compdb_jsonl))
        end
        if m.compdb then
            entries = util.concat(entries, compdb.read(m.compdb, "json"))
        end
    end
    local outPath = util.join(projectDir, "compile_commands.json")
    entries = compdb.write(entries, outPath)
    compdb.write_clangd(projectDir, ctx.includes,
        util.map(ctx.defines, function(d) return "-D" .. d end))
    fs.write(util.join(gdir, "compdb", "compile_commands.json"),
             require("gcpkg.json").encode(entries, true) .. "\n")

    log.step("compile database: " .. outPath .. " (" .. compdb.summary(entries) .. ")")
    log.info("  clangd can now navigate project + dependency sources")
    -- Per-project resolution record: which versions/scopes/ABI slots were actually used.
    workspace.write_lock(projectDir, y, projectCfg, ordered, spec)
    return { compile_commands = outPath, entries = #entries, dependencies = ordered, abi = activeAbi }
    end)
    toolchain.restore(prevTc)
    if not okRun then
        error(resOrErr, 0)
    end
    return resOrErr
end

return M
