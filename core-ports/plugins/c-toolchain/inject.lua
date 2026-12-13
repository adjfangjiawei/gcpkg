-- Pure microkernel dependency injection orchestrator.
--
-- Collects generic transitive dependency facts (`includes`, `libdirs`,
-- `libs`, `defines`, `link_flags`, `prefixes`, `binaries`), writes universal
-- metadata (`gcpkg-deps.json`, `gcpkg-env.sh`), and dispatches ALL ecosystem-
-- and build-system-specific injection formats (env vars, symlinks, toolchains,
-- wrappers) to registered `channels` and `build_rules` plugins via
-- `inject_collect` / `inject_prepare` / `inject_write`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local toolchain = require("gcpkg.toolchain")
local port = require("gcpkg.port")
local workspace = require("gcpkg.workspace")
local storeMod = require("gcpkg.store")
local buildRules = require("gcpkg.build_rules")
local channels = require("gcpkg.channels")

local M = {}

local function shquote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function envName(s)
    return (tostring(s):upper():gsub("[^%w]", "_"))
end

local function colon(list) return table.concat(util.uniq(list or {}), ":") end
local function semicolon(list) return table.concat(util.uniq(list or {}), ";") end
local function getenv(k) return gcpkg.sys.getenv(k) or "" end

local function appendVar(name, value, sep)
    local prev = getenv(name)
    if prev == "" then return value end
    if value == "" then return prev end
    return value .. (sep or " ") .. prev
end

local function libFlag(lib)
    local s = tostring(lib)
    if s:sub(1, 1) == "-" or s:sub(1, 1) == "/" or s:match("%.a$") or s:match("%.so") then
        return s
    end
    return "-l" .. s
end

local function flagStrings(list, prefix)
    local out = {}
    for _, v in ipairs(util.uniq(list or {})) do
        out[#out + 1] = prefix .. tostring(v)
    end
    return out
end

local function writeWrapper(path, body)
    local plat = require("gcpkg.platform")
    if plat.current() and type(plat.current().write_wrapper) == "function" then
        plat.current().write_wrapper(path, body)
        return
    end
    fs.write(path, tostring(body or ""))
end

local function chmod(paths)
    if not paths or #paths == 0 then return end
    for _, p in ipairs(util.uniq(paths)) do
        fs.chmod(p, 493)
    end
end

local function systems(v)
    if v == nil then return nil end
    if type(v) == "table" then
        local out = {}
        for _, x in ipairs(v) do out[#out + 1] = tostring(x) end
        return out
    end
    return { tostring(v) }
end

local helpers = {
    shquote = shquote,
    envName = envName,
    colon = colon,
    semicolon = semicolon,
    getenv = getenv,
    appendVar = appendVar,
    write_wrapper = writeWrapper,
}

local function discoverPlugins(roots)
    local list = {}
    for _, entry in ipairs(channels.ordered_channels(roots)) do
        local ok, mod = pcall(channels.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" and (
            type(mod.inject_collect) == "function" or
            type(mod.inject_prepare) == "function" or
            type(mod.inject_write) == "function"
        ) then
            list[#list + 1] = { name = "channel:" .. entry.name, mod = mod }
        end
    end
    for _, entry in ipairs(buildRules.ordered_plugins(roots)) do
        local ok, mod = pcall(buildRules.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" and (
            type(mod.inject_collect) == "function" or
            type(mod.inject_prepare) == "function" or
            type(mod.inject_write) == "function"
        ) then
            list[#list + 1] = { name = "system:" .. entry.name, mod = mod }
        end
    end
    return list
end

local function collect(ordered, opts, plugins)
    opts = opts or {}
    ordered = ordered or {}
    local projects = opts.projects or {}
    local f = {
        prefixes = {}, includes = {}, libdirs = {}, binaries = {},
        defines = {}, libs = {}, link_flags = {},
        dependencies = {}, projects = {},
    }
    local function add(list, values)
        for _, v in ipairs(values or {}) do
            if v and v ~= "" then list[#list + 1] = tostring(v) end
        end
    end
    for _, m in ipairs(ordered) do
        add(f.prefixes, { m.prefix })
        add(f.includes, m.includes)
        add(f.libdirs, m.libdirs)
        add(f.binaries, m.binaries)
        add(f.defines, m.defines)
        add(f.link_flags, m.link_flags)
        f.dependencies[#f.dependencies + 1] = {
            name = m.name, version = m.version, key = m.key, prefix = m.prefix,
            includes = m.includes or {}, libdirs = m.libdirs or {},
            binaries = m.binaries or {}, libs = m.libs or {},
            defines = m.defines or {}, link_flags = m.link_flags or {},
        }
    end
    for _, p in ipairs(projects) do
        add(f.prefixes, { p.prefix })
        add(f.includes, p.includes)
        add(f.libdirs, p.libdirs)
        add(f.binaries, p.binaries)
        add(f.defines, p.defines)
        add(f.link_flags, p.link_flags)
        f.projects[#f.projects + 1] = {
            name = p.name, path = p.path, prefix = p.prefix,
            includes = p.includes or {}, libdirs = p.libdirs or {},
            binaries = p.binaries or {}, libs = p.libs or {},
        }
    end
    for i = #projects, 1, -1 do add(f.libs, projects[i].libs) end
    for i = #ordered, 1, -1 do add(f.libs, ordered[i].libs) end
    add(f.prefixes, opts.extra_prefixes)

    for k, v in pairs(f) do
        if k ~= "dependencies" and k ~= "projects" then f[k] = util.uniq(v) end
    end
    -- Let plugins attach ecosystem-specific fact arrays.
    for _, pl in ipairs(plugins or {}) do
        if type(pl.mod.inject_collect) == "function" then
            pcall(pl.mod.inject_collect, f, ordered, opts)
        end
    end
    f.include_args = flagStrings(f.includes, "-I")
    f.define_args = flagStrings(f.defines, "-D")
    f.libdir_args = flagStrings(f.libdirs, "-L")
    f.lib_args = util.map(util.uniq(f.libs), libFlag)
    f.link_args = util.concat(f.libdir_args, flagStrings(f.link_flags, ""), f.lib_args)
    f.cflags = util.concat(f.include_args, f.define_args)
    f.cppflags = table.concat(f.cflags, " ")
    f.ldflags = table.concat(util.concat(f.libdir_args, flagStrings(f.link_flags, "")), " ")
    f.ldlibs = table.concat(f.lib_args, " ")
    return f
end

local function baseFiles(opts)
    local dir = util.abs(opts.out_dir or util.join(opts.project_dir or fs.cwd(), ".gcpkg", "inject"))
    local projectDir = util.abs(opts.project_dir or fs.cwd())
    local workspaceRoot = util.abs(opts.workspace_root or projectDir)
    local buildDir = util.abs(opts.build_dir or util.join(workspaceRoot, ".gcpkg", "build", opts.project_name or "project"))
    local installPrefix = util.abs(opts.install_prefix or util.join(workspaceRoot, ".gcpkg", "prefix", opts.project_name or "project"))
    local plat = require("gcpkg.platform")
    local envExt = plat.field("env_script_ext", ".sh")
    local compdbMod = require("gcpkg.compdb")
    local defaultCompdb = compdbMod.default_output_path(buildDir) or util.join(buildDir, "compdb.json")
    return {
        root = workspaceRoot,
        project_dir = projectDir,
        project_name = opts.project_name or util.basename(projectDir),
        dir = dir,
        build_dir = buildDir,
        install_prefix = installPrefix,
        triplet = toolchain.target_triplet(),
        deps = util.join(dir, "gcpkg-deps.json"),
        env = util.join(dir, "gcpkg-env" .. envExt),
        compdb = util.abs(opts.compdb or defaultCompdb),
    }
end

local function buildBaseEnv(f, files, ordered)
    local base = port.dependency_env(ordered) or {}
    local env = {}
    local function set(name, value)
        if value ~= nil then env[name] = tostring(value) end
    end
    set("GCPKG_ROOT", files.root)
    set("GCPKG_PROJECT_DIR", files.project_dir)
    set("GCPKG_PROJECT_NAME", files.project_name)
    set("GCPKG_INJECT_DIR", files.dir)
    set("GCPKG_BUILD_DIR", files.build_dir)
    set("GCPKG_INSTALL_PREFIX", files.install_prefix)
    set("GCPKG_TARGET_TRIPLET", files.triplet)
    set("GCPKG_DEPS_JSON", files.deps)
    set("GCPKG_ENV_FILE", files.env)
    set("GCPKG_COMPILE_COMMANDS", files.compdb)
    set("GCPKG_PREFIX_PATH", colon(f.prefixes))
    set("GCPKG_INCLUDE_PATH", colon(f.includes))
    set("GCPKG_LIBRARY_PATH", colon(f.libdirs))
    set("GCPKG_BINARY_PATH", colon(f.binaries))
    set("GCPKG_CPPFLAGS", f.cppflags)
    set("GCPKG_CFLAGS", f.cppflags)
    set("GCPKG_CXXFLAGS", f.cppflags)
    set("GCPKG_LDFLAGS", f.ldflags)
    set("GCPKG_LDLIBS", f.ldlibs)
    set("GCPKG_LINK_LIBRARIES", table.concat(f.lib_args, " "))
    for _, p in ipairs(f.projects) do
        set("GCPKG_PROJECT_PREFIX_" .. envName(p.name), p.prefix or "")
    end
    for _, d in ipairs(f.dependencies) do
        set("GCPKG_DEP_PREFIX_" .. envName(d.name), d.prefix or "")
    end
    set("CPPFLAGS", appendVar("CPPFLAGS", f.cppflags, " "))
    set("CFLAGS", appendVar("CFLAGS", f.cppflags, " "))
    set("CXXFLAGS", appendVar("CXXFLAGS", f.cppflags, " "))
    set("LDFLAGS", appendVar("LDFLAGS", f.ldflags, " "))
    set("LDLIBS", appendVar("LDLIBS", f.ldlibs, " "))
    set("CPATH", appendVar("CPATH", colon(f.includes), ":"))
    set("C_INCLUDE_PATH", appendVar("C_INCLUDE_PATH", colon(f.includes), ":"))
    set("CPLUS_INCLUDE_PATH", appendVar("CPLUS_INCLUDE_PATH", colon(f.includes), ":"))
    set("LIBRARY_PATH", appendVar("LIBRARY_PATH", colon(f.libdirs), ":"))
    set("LD_LIBRARY_PATH", appendVar("LD_LIBRARY_PATH", colon(f.libdirs), ":"))
    local prevPath = base.PATH or getenv("PATH")
    if colon(f.binaries) ~= "" then
        set("PATH", colon(f.binaries) .. (prevPath ~= "" and ":" .. prevPath or ""))
    elseif prevPath ~= "" then
        set("PATH", prevPath)
    end
    for k, v in pairs(toolchain.env(env)) do set(k, v) end
    set("GCPKG_TARGET_TRIPLET", env.GCPKG_TARGET_TRIPLET or files.triplet)
    set("GCPKG_TARGET_TRIPLE", env.GCPKG_TARGET_TRIPLE or files.triplet)
    set("GCPKG_CROSS_PREFIX", env.GCPKG_CROSS_PREFIX or "")
    set("GCPKG_SYSROOT", env.GCPKG_SYSROOT or "")
    set("GCPKG_COMPILER_FLAGS", env.GCPKG_COMPILER_FLAGS or "")
    return env, base
end

local function writeBaseEnvScript(path, f, files, env, pluginEnvLines)
    local plat = require("gcpkg.platform")
    local cxxAbiStr = table.concat(toolchain.cxx_abi_flags(), " ")
    local ldExtraStr = util.trim(table.concat(util.concat(toolchain.abi_link_flags(), toolchain.linker_flags()), " "))
    local exports = {
        { key = "GCPKG_ROOT", value = files.root },
        { key = "GCPKG_PROJECT_DIR", value = files.project_dir },
        { key = "GCPKG_PROJECT_NAME", value = files.project_name },
        { key = "GCPKG_INJECT_DIR", value = files.dir },
        { key = "GCPKG_BUILD_DIR", value = files.build_dir },
        { key = "GCPKG_INSTALL_PREFIX", value = files.install_prefix },
        { key = "GCPKG_TARGET_TRIPLET", value = files.triplet },
        { key = "GCPKG_DEPS_JSON", value = files.deps },
        { key = "GCPKG_ENV_FILE", value = files.env },
        { key = "GCPKG_COMPILE_COMMANDS", value = files.compdb },
        { key = "GCPKG_TARGET_TRIPLE", value = env.GCPKG_TARGET_TRIPLE or files.triplet },
        { key = "GCPKG_CROSS_PREFIX", value = env.GCPKG_CROSS_PREFIX or "" },
        { key = "GCPKG_SYSROOT", value = env.GCPKG_SYSROOT or "" },
        { key = "GCPKG_COMPILER_FLAGS", value = env.GCPKG_COMPILER_FLAGS or "" },
        { key = "GCPKG_PREFIX_PATH", value = colon(f.prefixes) },
        { key = "GCPKG_INCLUDE_PATH", value = colon(f.includes) },
        { key = "GCPKG_LIBRARY_PATH", value = colon(f.libdirs) },
        { key = "GCPKG_BINARY_PATH", value = colon(f.binaries) },
        { key = "GCPKG_CPPFLAGS", value = f.cppflags },
        { key = "GCPKG_CFLAGS", value = f.cppflags },
        { key = "GCPKG_CXXFLAGS", value = util.trim(f.cppflags .. " " .. cxxAbiStr) },
        { key = "GCPKG_LDFLAGS", value = util.trim(f.ldflags .. " " .. ldExtraStr) },
        { key = "GCPKG_LDLIBS", value = f.ldlibs },
        { key = "GCPKG_LINK_LIBRARIES", value = table.concat(f.lib_args, " ") },
    }
    for _, k in ipairs(util.keys(toolchain.inject_env())) do
        if env[k] ~= nil then exports[#exports + 1] = { key = k, value = env[k] } end
    end
    for _, p in ipairs(f.projects) do
        exports[#exports + 1] = { key = "GCPKG_PROJECT_PREFIX_" .. envName(p.name), value = p.prefix or "" }
    end
    for _, d in ipairs(f.dependencies) do
        exports[#exports + 1] = { key = "GCPKG_DEP_PREFIX_" .. envName(d.name), value = d.prefix or "" }
    end
    local prependVars = {
        { key = "CPATH", value = colon(f.includes) },
        { key = "C_INCLUDE_PATH", value = colon(f.includes) },
        { key = "CPLUS_INCLUDE_PATH", value = colon(f.includes) },
        { key = "LIBRARY_PATH", value = colon(f.libdirs) },
        { key = "LD_LIBRARY_PATH", value = colon(f.libdirs) },
        { key = "PATH", value = colon(f.binaries) },
    }
    local appendLines = {}
    for _, line in ipairs(pluginEnvLines or {}) do appendLines[#appendLines + 1] = line end
    if plat.current() and type(plat.current().write_env_script) == "function" then
        plat.current().write_env_script(path, exports, prependVars, appendLines)
        return
    end
    local out = {}
    for _, item in ipairs(exports) do
        out[#out + 1] = item.key .. "=" .. tostring(item.value)
    end
    fs.write(path, table.concat(out, "\n") .. "\n")
end

function M.generate(ordered, opts)
    opts = opts or {}
    ordered = ordered or {}
    local plugins = discoverPlugins(opts.roots or port.get_roots())
    local f = collect(ordered, opts, plugins)
    local files = baseFiles(opts)
    fs.mkdirs(files.dir)
    fs.mkdirs(files.build_dir)
    fs.mkdirs(files.install_prefix)
    fs.mkdirs(util.dirname(files.compdb))

    local env, baseEnv = buildBaseEnv(f, files, ordered)
    local pluginEnvLines = {}
    local makeVars = {}
    local innerPMs = {}

    local ictx = {
        dir = files.dir,
        flags = f,
        files = files,
        env = env,
        base_env = baseEnv,
        opts = opts,
        helpers = helpers,
        make_vars = makeVars,
    }

    -- Phase A: plugins register files, env vars, and shell exports.
    for _, pl in ipairs(plugins) do
        if type(pl.mod.inject_prepare) == "function" then
            local prep = pl.mod.inject_prepare(ictx) or {}
            for k, v in pairs(prep.files or {}) do files[k] = v end
            for k, v in pairs(prep.env or {}) do env[k] = tostring(v) end
            for _, line in ipairs(prep.env_lines or {}) do pluginEnvLines[#pluginEnvLines + 1] = line end
            for k, v in pairs(prep.make_vars or {}) do makeVars[k] = v end
            for _, pm in ipairs(prep.inner_package_managers or {}) do innerPMs[#innerPMs + 1] = pm end
        end
    end

    -- Phase B: write universal metadata (`gcpkg-deps.json`) and shell env (`gcpkg-env.sh`).
    local flagsMeta = {
        prefixes = f.prefixes, includes = f.includes, libdirs = f.libdirs,
        binaries = f.binaries, defines = f.defines, libs = f.libs,
        link_flags = f.link_flags, cflags = f.cflags, link_args = f.link_args,
        cppflags = f.cppflags, ldflags = f.ldflags, ldlibs = f.ldlibs,
    }
    for k, v in pairs(f) do
        if flagsMeta[k] == nil and k ~= "dependencies" and k ~= "projects"
           and k ~= "include_args" and k ~= "define_args" and k ~= "libdir_args" and k ~= "lib_args" then
            flagsMeta[k] = v
        end
    end
    local metadata = {
        schema = 1,
        generator = "gcpkg",
        kind = "dependency-injection",
        root = files.root,
        inject_dir = files.dir,
        project_dir = files.project_dir,
        project_name = files.project_name,
        build_dir = files.build_dir,
        install_prefix = files.install_prefix,
        triplet = files.triplet,
        files = files,
        flags = flagsMeta,
        dependencies = f.dependencies,
        projects = f.projects,
        systems = systems(opts.systems or opts.system) or { "auto" },
        inner_package_managers = util.uniq(innerPMs),
    }
    ictx.metadata = metadata
    fs.write(files.deps, json.encode(metadata, true) .. "\n")
    writeBaseEnvScript(files.env, f, files, env, pluginEnvLines)

    -- Phase C: plugins emit native injection files and wrappers.
    local executables = { files.env }
    local result = {
        dir = files.dir,
        files = files,
        env = env,
        flags = f,
        metadata = metadata,
        ordered = ordered,
    }
    for _, pl in ipairs(plugins) do
        if type(pl.mod.inject_write) == "function" then
            local wres = pl.mod.inject_write(ictx) or {}
            for _, p in ipairs(wres.executables or {}) do
                executables[#executables + 1] = p
            end
            for k, v in pairs(wres.extra_return or {}) do
                result[k] = v
            end
        end
    end
    chmod(executables)
    return result
end

M.from_manifests = M.generate

local function expandPath(p, base)
    p = tostring(p or "")
    if p == "" then return "" end
    if p:sub(1, 2) == "~/" then
        return util.join(gcpkg.sys.getenv("HOME") or "", p:sub(3))
    end
    if p:sub(1, 2) == "./" then return util.abs(p, base) end
    if util.isabs(p) then return util.abs(p) end
    return util.abs(p, base)
end

function M.from_lock(projectDir, cfg, opts)
    opts = opts or {}
    cfg = cfg or {}
    projectDir = util.abs(projectDir or fs.cwd())
    local y = workspace.read_yaml(util.join(projectDir, "gcpkg.yaml")) or {}
    local injectOpts = util.deepcopy(opts)
    injectOpts.project_dir = projectDir
    injectOpts.workspace_root = opts.workspace_root or projectDir
    injectOpts.project_name = opts.project_name or y.project or util.basename(projectDir)
    injectOpts.system = opts.system or y.system
    injectOpts.systems = systems(opts.systems or opts.system or y.systems or y.system)
    injectOpts.out_dir = opts.out or opts.out_dir or util.join(projectDir, ".gcpkg", "inject")
    injectOpts.build_dir = opts.build_dir or util.join(projectDir, ".gcpkg", "build")
    injectOpts.install_prefix = opts.install_prefix or util.join(projectDir, ".gcpkg", "install")
    injectOpts.roots = opts.roots or workspace.roots(projectDir, cfg.ports or port.get_roots(), y)
    if opts.install then
        local ordered = workspace.install_project(projectDir, cfg)
        return M.generate(ordered, injectOpts)
    end
    local lock = workspace.read_lock(projectDir)
    if not lock or not lock.resolved or #lock.resolved == 0 then
        error("no resolved dependencies in " .. workspace.lock_path(projectDir) ..
              "; run `gcpkg install` in the project first (or pass --install)")
    end
    local candidates = {}
    if cfg.store then candidates[#candidates + 1] = cfg.store end
    if lock.store then
        local lockStoreRoot = expandPath(lock.store, projectDir)
        if fs.isdir(util.join(lockStoreRoot, "manifest")) then
            candidates[#candidates + 1] = {
                root = lockStoreRoot,
                manifest = util.join(lockStoreRoot, "manifest"),
                pkg = util.join(lockStoreRoot, "pkg"),
                compdb = util.join(lockStoreRoot, "compdb"),
            }
        end
    end
    local problems = {}
    for _, st in ipairs(candidates) do
        local manifests, ok = {}, true
        for _, resolved in ipairs(lock.resolved) do
            local m = resolved.key and storeMod.read_manifest(st, tostring(resolved.key)) or nil
            if m then
                manifests[#manifests + 1] = m
            else
                ok = false
                problems[#problems + 1] = tostring(resolved.key or "?")
                break
            end
        end
        if ok then
            local ordered = port.transitive(manifests, st)
            return M.generate(ordered, injectOpts)
        end
    end
    error("cached manifests for " .. table.concat(problems, ", ") ..
          " not found in the active store; run `gcpkg install` with the same --store")
end

return M
