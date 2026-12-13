-- Port = ONE build.lua + ONE features.yaml, nothing else.
--
-- install() is the whole library lifecycle: resolve features -> recurse into
-- dependencies -> fetch source -> run the Lua build hook with an instrumented
-- environment -> turn intercepted compiler calls into a compilation database
-- -> write a manifest that projects and other ports can consume.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local yaml = require("gcpkg.yaml")
local toolchain = require("gcpkg.toolchain")
local features = require("gcpkg.features")
local store = require("gcpkg.store")
local compdb = require("gcpkg.compdb")
local net = require("gcpkg.net")
local backends = require("gcpkg.backends")
local proxy = require("gcpkg.proxy")
local paths = require("gcpkg.paths")
local optionsMod = require("gcpkg.options")
local versionMod = require("gcpkg.version")
local M = { roots = nil }

-- Expand a list of port roots so that any `.../ports` root automatically pairs
-- with its sibling `.../core-ports` directory (if it exists), keeping `ports/`
-- and `core-ports/` mutually referenceable as one unified port namespace.
function M.expand_roots(roots)
    local out = {}
    for _, r in ipairs(roots or {}) do
        out[#out + 1] = r
        local parent, leaf = r:match("^(.*)[/\\]([^/\\]+)[/\\]?$")
        if leaf == "ports" and parent and parent ~= "" then
            local sib = util.join(parent, "core-ports")
            if fs.isdir(sib) then
                out[#out + 1] = sib
            end
        end
    end
    return util.uniq(out)
end

function M.default_roots()
    local roots = {}
    local env = gcpkg.sys.getenv("GCPKG_PORTS")
    if env then
        for _, p in ipairs(util.split(env, ":")) do
            roots[#roots + 1] = p
        end
    end
    roots[#roots + 1] = gcpkg.sys.share() .. "/ports"
    roots[#roots + 1] = gcpkg.sys.share() .. "/core-ports"
    roots[#roots + 1] = fs.cwd() .. "/ports"
    roots[#roots + 1] = fs.cwd() .. "/core-ports"
    roots[#roots + 1] = fs.cwd() .. "/gcpkg/ports"
    roots[#roots + 1] = fs.cwd() .. "/gcpkg/core-ports"
    return M.expand_roots(roots)
end

-- Load explicit `<root>/aliases.yaml` short-name mappings across port roots
-- in O(roots) without walking the entire port tree. Never guesses leaf names implicitly.
local function load_aliases(roots)
    local aliases = {}
    for _, root in ipairs(roots or {}) do
        local aliasPath = util.join(root, "aliases.yaml")
        if fs.isfile(aliasPath) then
            local ok, doc = pcall(yaml.parse_file, aliasPath)
            if ok and type(doc) == "table" then
                local tbl = type(doc.aliases) == "table" and doc.aliases or doc
                for k, v in pairs(tbl) do
                    if k ~= "schema" and type(v) == "string" and not aliases[k] then
                        aliases[k] = v
                    end
                end
            end
        end
    end
    return aliases
end

local function ensure_aliases(roots)
    local effRoots = roots or M.get_roots()
    local key = table.concat(effRoots, "\0")
    if M._aliases_key ~= key or not M._aliases then
        M._aliases = load_aliases(effRoots)
        M._aliases_key = key
        M._find_cache = {}
    end
    return effRoots, M._aliases
end

local function safe_rel_port(s)
    if s == "" or s:sub(1, 1) == "/" or s:find("%.%.", 1, true) then
        return false
    end
    return true
end

local function direct_find(rel, effRoots)
    if not safe_rel_port(rel) then return nil end
    for _, root in ipairs(effRoots) do
        local dir = util.join(root, rel)
        if fs.isfile(util.join(dir, "build.lua")) then
            return dir
        end
    end
    return nil
end

function M.set_roots(roots)
    M.roots = roots
    M._aliases = nil
    M._aliases_key = nil
    M._find_cache = nil
    if type(roots) == "table" and #roots > 0 then
        local okB, bus = pcall(require, "gcpkg.bus")
        if okB and bus and type(bus.activate_roots) == "function" then
            bus.activate_roots(roots)
        end
    end
end

function M.get_roots()
    return M.roots or M.default_roots()
end

function M.aliases(roots)
    local _, aliases = ensure_aliases(roots)
    return aliases
end

-- O(1) direct tree-path lookup (`ports/<pkg>--<owner>[/<subport>...]/build.lua`),
-- falling back strictly to explicit `<root>/aliases.yaml` (never guesses leaf names).
function M.find(name, roots)
    local effRoots, aliases = ensure_aliases(roots)
    local s = tostring(name or "")
    local cached = M._find_cache and M._find_cache[s]
    if cached ~= nil then
        if cached == false then return nil, s end
        return cached.dir, cached.canon
    end
    local dir = direct_find(s, effRoots)
    if dir then
        M._find_cache[s] = { dir = dir, canon = s }
        return dir, s
    end
    local mapped = aliases[s]
    if mapped then
        dir = direct_find(mapped, effRoots)
        if dir then
            M._find_cache[s] = { dir = dir, canon = mapped }
            return dir, mapped
        end
    end
    M._find_cache[s] = false
    return nil, s
end

function M.resolve_name(name, roots)
    local _, canon = M.find(name, roots)
    return canon
end

function M.load(dir)
    local fspec = M.features_file(dir) or {}
    local prevDir = _G.GCPKG_PORT_DIR
    local prevMeta = _G.GCPKG_PORT_META
    _G.GCPKG_PORT_DIR = dir
    _G.GCPKG_PORT_META = fspec
    local ok, spec = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
    _G.GCPKG_PORT_DIR = prevDir
    _G.GCPKG_PORT_META = prevMeta
    if not ok then
        error(spec, 0)
    end
    if type(spec) ~= "table" then
        error(dir .. "/build.lua must return a table")
    end
    features.hydrate_spec(spec, fspec)
    return spec
end

function M.features_file(dir)
    local path = util.join(dir, "features.yaml")
    if not fs.isfile(path) then
        return nil
    end
    return yaml.parse_file(path)
end

local function parseDep(dep)
    if type(dep) == "table" then
        local rawName = tostring(dep.name or dep[1] or "")
        local bracketFeats = {}
        local base, bracket = rawName:match("^(.-)%[([^%]]+)%]$")
        if base then
            rawName = base
            for _, bf in ipairs(util.split(bracket, ",")) do
                bf = util.trim(bf)
                if bf ~= "" then bracketFeats[#bracketFeats + 1] = bf end
            end
        end
        local name, verFromName = rawName:match("^([^@]+)@(.+)$")
        name = name or rawName
        local feats = util.concat(bracketFeats, type(dep.features) == "table" and dep.features or {})
        local ver = dep.version or verFromName
        return {
            name = name,
            version = ver,
            features = feats,
            explicit_version = ver ~= nil,
            explicit_features = #feats > 0,
            backend = dep.backend,
            options = optionsMod.normalize_port(dep),
        }
    end
    local s = tostring(dep)
    if s:find(":") then
        return { name = s, version = nil, features = {} }
    end
    local feats = {}
    local base, bracket = s:match("^(.-)%[([^%]]+)%]$")
    if base then
        s = base
        for _, bf in ipairs(util.split(bracket, ",")) do
            bf = util.trim(bf)
            if bf ~= "" then feats[#feats + 1] = bf end
        end
    end
    local name, version = s:match("^([^@]+)@(.+)$")
    return {
        name = name or s,
        version = version,
        features = feats,
        explicit_version = version ~= nil,
        explicit_features = #feats > 0,
    }
end

local function appendFlag(existing, extra)
    existing = util.trim(existing or "")
    extra = util.trim(extra or "")
    if extra == "" then return existing ~= "" and existing or nil end
    if existing == "" then return extra end
    return existing .. " " .. extra
end

-- Auto-discover installed headers, libraries and binaries in a prefix.
-- Used for ad-hoc/inline packages, `kind: auto` recipes, or when a project
-- requests `exports: { auto: true }`.
function M.discover_exports(prefix)
    local includes, libdirs, libs, binaries = {}, {}, {}, {}
    local inc = util.join(prefix, "include")
    if fs.isdir(inc) then
        includes[#includes + 1] = inc
    end
    local seenLib = {}
    for _, sub in ipairs({ "lib", "lib64" }) do
        local d = util.join(prefix, sub)
        if fs.isdir(d) then
            local foundAny = false
            for _, entry in ipairs(fs.listdir(d) or {}) do
                local p = util.join(d, entry)
                if fs.isfile(p) then
                    local libName = entry:match("^lib([^/]+)%.a$")
                                    or entry:match("^lib([^/]+)%.so$")
                                    or entry:match("^lib([^/]+)%.dylib$")
                    if libName and not seenLib[libName] then
                        seenLib[libName] = true
                        libs[#libs + 1] = libName
                        foundAny = true
                    end
                end
            end
            if foundAny or #libdirs == 0 then
                libdirs[#libdirs + 1] = d
            end
        end
    end
    table.sort(libs)
    local bin = util.join(prefix, "bin")
    if fs.isdir(bin) and #(fs.listdir(bin) or {}) > 0 then
        binaries[#binaries + 1] = bin
    end
    return {
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        binaries = util.uniq(binaries),
    }
end

-- All transitive dependency manifests, dependencies first (bottom-up).
function M.transitive(manifests, st)
    local ordered, seen = {}, {}
    local function visit(m)
        if not m or not m.key or seen[m.key] then
            return
        end
        seen[m.key] = true
        for _, depKey in ipairs(m.deps or {}) do
            visit(store.read_manifest(st, depKey))
        end
        ordered[#ordered + 1] = m
    end
    for _, m in ipairs(manifests) do
        visit(m)
    end
    return ordered
end

-- Runtime-only transitive closure: traverses ONLY `runtime_deps` (falling back
-- to `deps` for manifests without `runtime_deps`), NEVER `build_deps`.
function M.runtime_transitive(manifests, st)
    local ordered, seen = {}, {}
    local function visit(m)
        if not m or not m.key or seen[m.key] then
            return
        end
        seen[m.key] = true
        local rdeps = (type(m.runtime_deps) == "table") and m.runtime_deps or (m.deps or {})
        for _, depKey in ipairs(rdeps) do
            visit(store.read_manifest(st, depKey))
        end
        ordered[#ordered + 1] = m
    end
    for _, m in ipairs(manifests or {}) do
        visit(m)
    end
    return ordered
end

-- Build clean runtime environment (`LD_LIBRARY_PATH` / platform shared-lib var
-- + `PATH`) strictly from `runtime_deps` (never leaking `build_deps`).
function M.runtime_env(manifests, st)
    local closure = M.runtime_transitive(manifests, st)
    local libdirs, bins = {}, {}
    for _, m in ipairs(closure) do
        for _, d in ipairs(m.libdirs or {}) do
            if type(d) == "string" and d ~= "" and fs.isdir(d) then
                libdirs[#libdirs + 1] = d
            end
        end
        for _, b in ipairs(m.binaries or {}) do
            if type(b) == "string" and b ~= "" and fs.isdir(b) then
                bins[#bins + 1] = b
            end
        end
    end
    libdirs = util.uniq(libdirs)
    bins = util.uniq(bins)
    local plat = require("gcpkg.platform")
    local sep = plat.field("list_sep", ":")
    local ldVar = plat.field("shared_lib_path_var", "LD_LIBRARY_PATH")
    local env = {}
    if #libdirs > 0 then
        local cur = gcpkg.sys.getenv(ldVar) or ""
        env[ldVar] = table.concat(libdirs, sep) .. (cur ~= "" and (sep .. cur) or "")
    end
    if #bins > 0 then
        local cur = gcpkg.sys.getenv("PATH") or ""
        env.PATH = table.concat(bins, sep) .. (cur ~= "" and (sep .. cur) or "")
    end
    return env, closure
end

-- Read-only lookup of an already-installed port manifest in `st` (NEVER builds).
function M.find_installed(st, portSpec, roots)
    assert(type(st) == "table" and st.root, "port.find_installed: valid store required")
    local d = parseDep(portSpec)
    local canon = M.resolve_name(d.name, roots)
    local keys = store.list_manifests(st)
    local best = nil
    for _, k in ipairs(keys) do
        local m = store.read_manifest(st, k)
        if type(m) == "table" and (m.name == canon or m.name == d.name or m.key == tostring(portSpec)) then
            if not d.version or tostring(m.version) == tostring(d.version) then
                best = m
                if not m.variant then
                    return m
                end
            end
        end
    end
    return best
end

-- Expose lower-level libraries to higher-level builds via generic compiler/linker
-- env vars (`CPPFLAGS`, `CPATH`, `LDFLAGS`, `LIBRARY_PATH`, `PATH`), plus any
-- ecosystem-specific env vars contributed dynamically by registered `channels`
-- and `build_rules` plugins (`plugin.dependency_env(ordered, env, helpers)`).
function M.dependency_env(ordered, opts)
    opts = opts or {}
    local includeFlags = opts.include_flags ~= false
    local directKeys = opts.direct_keys
    if #ordered == 0 then
        return {}
    end
    local includes, libdirs, defines, prefixes = {}, {}, {}, {}
    local directLibdirs, directPrefixes, bins = {}, {}, {}
    local runtimeKeys = opts.runtime_keys
    local runtimeOrdered = {}
    for _, m in ipairs(ordered) do
        bins = util.concat(bins, m.binaries or {})
        local isRuntime = (not runtimeKeys) or (m.key and runtimeKeys[m.key])
        if isRuntime then
            runtimeOrdered[#runtimeOrdered + 1] = m
            includes = util.concat(includes, m.includes or {})
            libdirs = util.concat(libdirs, m.libdirs or {})
            defines = util.concat(defines, m.defines or {})
            if m.prefix then
                prefixes[#prefixes + 1] = m.prefix
            end
            if not directKeys or (m.key and directKeys[m.key]) then
                directLibdirs = util.concat(directLibdirs, m.libdirs or {})
                if m.prefix then directPrefixes[#directPrefixes + 1] = m.prefix end
            end
        end
    end
    local cpp, ld = {}, {}
    for _, i in ipairs(util.uniq(includes)) do
        cpp[#cpp + 1] = "-I" .. i
    end
    for _, d in ipairs(util.uniq(defines)) do
        cpp[#cpp + 1] = "-D" .. d
    end
    for _, l in ipairs(util.uniq(directLibdirs)) do
        ld[#ld + 1] = "-L" .. l
    end
    local pathSep = require("gcpkg.platform").field("list_sep", ":")
    local env = {}
    if includeFlags and #cpp > 0 then
        env.CPPFLAGS = table.concat(cpp, " ")
        env.CPATH = table.concat(util.uniq(includes), pathSep)
    end
    if #ld > 0 then
        env.LDFLAGS = table.concat(ld, " ")
        env.LIBRARY_PATH = table.concat(util.uniq(directLibdirs), pathSep)
    end
    if #bins > 0 then
        local curPath = gcpkg.sys.getenv("PATH") or ""
        env.PATH = table.concat(util.uniq(bins), pathSep) .. (curPath ~= "" and (pathSep .. curPath) or "")
    end

    -- Dispatch ecosystem-specific dependency env vars to plugins (zero hardcoding in kernel).
    local depHelpers = {
        path_sep = pathSep,
        direct_prefixes = util.uniq(directPrefixes),
        all_prefixes = util.uniq(prefixes),
        prepend_path = function(existing, dirs)
            local uniqDirs = util.uniq(dirs or {})
            if #uniqDirs == 0 then return existing end
            local head = table.concat(uniqDirs, pathSep)
            existing = tostring(existing or "")
            return existing ~= "" and (head .. pathSep .. existing) or head
        end,
    }
    local roots = opts.roots or M.get_roots()
    local okCh, chMod = pcall(require, "gcpkg.channels")
    if okCh and chMod and chMod.ordered_channels then
        for _, entry in ipairs(chMod.ordered_channels(roots)) do
            local okM, mod = pcall(chMod.load, entry.name, { direct = true, roots = roots })
            if okM and type(mod) == "table" and type(mod.dependency_env) == "function" then
                pcall(mod.dependency_env, runtimeOrdered, env, depHelpers)
            end
        end
    end
    local okBr, brMod = pcall(require, "gcpkg.build_rules")
    if okBr and brMod and brMod.ordered_plugins then
        for _, entry in ipairs(brMod.ordered_plugins(roots)) do
            local okM, mod = pcall(brMod.load, entry.name, { direct = true, roots = roots })
            if okM and type(mod) == "table" and type(mod.dependency_env) == "function" then
                pcall(mod.dependency_env, runtimeOrdered, env, depHelpers)
            end
        end
    end
    return env
end

local function assertSaneCompilerFlags(env)
    local keys = { "CFLAGS", "CXXFLAGS", "CPPFLAGS", "GCPKG_COMPILER_FLAGS", "LDFLAGS" }
    for _, key in ipairs(keys) do
        local seen, count = {}, 0
        for token in tostring(env[key] or ""):gmatch("%S+") do
            local prefix = token:sub(1, 2)
            if prefix == "-I" or prefix == "-L" then
                count = count + 1
                if seen[token] then
                    error("gcpkg: duplicate " .. prefix .. " flag " .. token .. " in " .. key)
                end
                seen[token] = true
            end
        end
        if count > 64 then
            error("gcpkg: refusing " .. count .. " -I/-L flags in " .. key ..
                  "; dependency paths must be scoped and deduplicated")
        end
    end
    for _, key in ipairs({ "CPATH", "LIBRARY_PATH" }) do
        local value = tostring(env[key] or "")
        if value ~= "" then
            local seen, count = {}, 0
            for path in value:gmatch("[^:]+") do
                count = count + 1
                if seen[path] then
                    error("gcpkg: duplicate " .. key .. " entry " .. path)
                end
                seen[path] = true
            end
            if count > 64 then
                error("gcpkg: refusing " .. count .. " " .. key .. " entries in a port build")
            end
        end
    end
end

local function compilerValue(kind)
    local ok, v = pcall(gcpkg.sys.compiler, kind)
    if not ok or not v or v == "" or v:find("gcpkg-intercept") or
       v:find("/cc$") or v:find("/c%+%+$") then
        local ok2, real = pcall(toolchain.compiler_for_files, kind)
        return (ok2 and real) or toolchain.default_compiler(kind)
    end
    return v
end

-- install_or_backend(dep, cfg): native ports are built, "<adapter>:<name>"
-- specs are delegated to an external package manager adapter.
function M.install_or_backend(dep, cfg)
    local d = parseDep(dep)
    -- 1. Per-consumer explicit dependency provider override (`dep_providers`)
    if type(cfg.dep_providers_override) == "table" and cfg.dep_providers_override[d.name] ~= nil then
        local prov = optionsMod.parse_provider(d.name, cfg.dep_providers_override[d.name])
        d.name = prov.name or d.name
        if prov.version then
            d.version = prov.version
            d.explicit_version = true
        end
        if prov.features and #prov.features > 0 then
            d.features = prov.features
            d.explicit_features = true
        end
    -- 2. Global default provider selection (`providers:` in gcpkg.yaml / config)
    --    applies whenever the consumer did NOT explicitly pin a version/feature.
    elseif type(cfg.providers) == "table" and cfg.providers[d.name] ~= nil then
        local prov = cfg.providers[d.name]
        if type(prov) ~= "table" or not prov.name then
            prov = optionsMod.parse_provider(d.name, prov)
        end
        if not d.explicit_version and not d.explicit_features and prov.name then
            d.name = prov.name
        end
        if not d.explicit_version and prov.version then
            d.version = prov.version
        end
        if not d.explicit_features and prov.features and #prov.features > 0 then
            d.features = prov.features
        end
    end

    local savedInProgress = cfg.in_progress
    local savedResolved = cfg._resolved
    cfg.in_progress = nil
    cfg._resolved = nil
    local sub = util.deepcopy(cfg)
    cfg.in_progress = savedInProgress
    cfg._resolved = savedResolved
    sub.requests = util.deepcopy(cfg.requests or {})
    sub.in_progress = savedInProgress  -- shared across recursion for cycle detection
    sub._resolved = savedResolved      -- shared across recursion for O(N) DAG memoization
    sub.dep_options = nil
    sub.dep_providers_override = nil
    sub.explicit_version = d.explicit_version and d.version or nil
    if d.options and next(d.options) ~= nil then
        sub.dep_options = { [d.name] = d.options }
    end
    if d.backend or d.name:find(":") then
        local spec = (d.backend and (d.backend .. ":" .. d.name)) or d.name
        return backends.resolve(spec, sub)
    end
    for _, f in ipairs(type(d.features) == "table" and d.features or {}) do
        local fs_s = tostring(f)
        if fs_s:sub(1, 1) == "-" then
            features.add_request(sub.requests, "-" .. d.name .. ":" .. fs_s:sub(2))
        else
            features.add_request(sub.requests, d.name .. ":" .. fs_s)
        end
    end
    local name = d.version and (d.name .. "@" .. d.version) or d.name
    return M.install(name, sub)
end

local function run_shell_hooks(hooks, ctx, label)
    if type(hooks) ~= "table" or #hooks == 0 then return end
    for _, cmd in ipairs(hooks) do
        gcpkg.log.step(label .. ": " .. tostring(cmd))
        if type(cmd) == "table" then
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        else
            ctx.exec({ "sh", "-c", tostring(cmd) }, { cwd = ctx.src, log = ctx.log })
        end
    end
end

function M.install(spec_name, cfg)
    cfg = cfg or {}
    cfg.requests = cfg.requests or {}
    cfg.in_progress = cfg.in_progress or {}
    local st = cfg.store
    if not st then
        error("port.install: missing cfg.store")
    end

    local rawName, wanted = tostring(spec_name):match("^([^@]+)@(.+)$")
    rawName = rawName or tostring(spec_name)
    local name = M.resolve_name(rawName, cfg.ports)

    local inlineExtra = cfg.dep_options and (cfg.dep_options[name] or cfg.dep_options[rawName]) or nil
    local portOpts = optionsMod.for_port(cfg.options, name, inlineExtra)
    if rawName ~= name then
        local aliasOpts = optionsMod.for_port(cfg.options, rawName)
        portOpts = optionsMod.merge_port(aliasOpts, portOpts)
    end
    if portOpts.source and portOpts.source.dir and cfg.project_dir and
       not util.isabs(portOpts.source.dir) then
        portOpts.source.dir = util.abs(portOpts.source.dir, cfg.project_dir)
    end

    local inlineSpec = cfg.inline_specs and (cfg.inline_specs[rawName] or cfg.inline_specs[name]) or nil
    local dir = (not inlineSpec) and M.find(name, cfg.ports) or nil
    local spec, fspec
    local isInline = false
    if inlineSpec then
        spec = util.deepcopy(inlineSpec)
        fspec = {}
        isInline = true
    elseif dir then
        spec = M.load(dir)
        fspec = M.features_file(dir) or {}
    elseif portOpts.source and (portOpts.source.url or portOpts.source.git or portOpts.source.dir) then
        local recipe = require("gcpkg.recipe")
        spec = recipe.define({
            name = name,
            version = portOpts.version or wanted or "0",
            kind = portOpts.kind or "auto",
            source = util.deepcopy(portOpts.source),
            dependencies = portOpts.dependencies or {},
        })
        fspec = {}
        isInline = true
    else
        error("port '" .. name .. "' not found. Looked in:\n  " ..
              table.concat(cfg.ports or M.get_roots(), "\n  ") ..
              "\nTip: you can also declare an inline package with `url:`, `git:`, or `dir:` in gcpkg.yaml, or use `github:owner/repo@tag`.")
    end

    -- Explicit edge pin (`dep@ver[feat]` or `dep_providers`) wins for THIS edge;
    -- otherwise project option `version:` overrides default version.
    local effectiveWanted = cfg.explicit_version or portOpts.version or wanted

    -- Flexible multi-version resolution: project source -> features.yaml versions
    -- -> build.lua default -> url_template -> automatic URL derivation.
    local vres = versionMod.resolve(name, spec, fspec, effectiveWanted, portOpts, cfg)
    spec.version = vres.version
    spec.source = vres.source
    if vres.dependencies then
        spec.dependencies = vres.dependencies
    end
    if type(vres.options) == "table" then
        portOpts = optionsMod.merge_port(optionsMod.normalize_port(vres.options), portOpts)
    end

    -- Allow a project to switch a port's build kind explicitly (e.g. `kind: auto`).
    if portOpts.kind and not isInline and portOpts.kind ~= spec._recipe_kind then
        local recipe = require("gcpkg.recipe")
        spec = recipe.define({
            name = spec.name or name,
            version = spec.version,
            version_range = spec.version_range,
            description = spec.description,
            license = spec.license,
            homepage = spec.homepage,
            source = spec.source,
            dependencies = spec.dependencies,
            abi_surface = spec.abi_surface,
            compat_ring = spec.compat_ring,
            driver_binding = spec.driver_binding,
            compiler_policy = spec.compiler_policy,
            stdlib_support = spec.stdlib_support,
            scope = spec.scope,
            relocation_policy = spec.relocation_policy,
            channels = spec.channels,
            kind = portOpts.kind,
            exports = spec.exports,
        })
    end

    local portName = spec.name or name
    local version = vres.version or spec.version or "0"
    local cycleKey = portName .. "@" .. version

    if cfg.in_progress[cycleKey] then
        error("dependency cycle detected at " .. cycleKey)
    end
    cfg.in_progress[cycleKey] = true

    local function doInstall()

    -- Merge per-port feature toggles declared inside `options:` / `packages:`
    local localRequests = util.deepcopy(cfg.requests or {})
    -- Forward explicit CLI/YAML feature requests written against an alias (e.g. `-f zlib:shared`)
    -- onto the resolved canonical ID (`zlib--madler`) without overwriting either list.
    if rawName ~= name and type(localRequests[rawName]) == "table" then
        local rawEntry = localRequests[rawName]
        local canonEntry = localRequests[name] or { enable = {}, disable = {} }
        localRequests[name] = {
            enable = util.concat(rawEntry.enable or {}, canonEntry.enable or {}),
            disable = util.concat(rawEntry.disable or {}, canonEntry.disable or {}),
        }
    end
    if cfg.options and cfg.options["*"] and cfg.options["*"].features then
        optionsMod.apply_features_to_requests(localRequests, "*", cfg.options["*"].features)
    end
    if portOpts.features then
        optionsMod.apply_features_to_requests(localRequests, portName, portOpts.features)
    end
    local fdefs = fspec.features or fspec
    -- Sync universal `linkage` / `shared` option with features.yaml `shared`/`static`
    -- switches so setting `options.<port>.shared = true` disables default `static`!
    if portOpts.linkage and type(fdefs) == "table" then
        if portOpts.linkage == "shared" and type(fdefs["shared"]) == "table" then
            features.add_request(localRequests, portName .. ":shared")
            if type(fdefs["static"]) == "table" then
                features.add_request(localRequests, "-" .. portName .. ":static")
            end
        elseif portOpts.linkage == "static" and type(fdefs["static"]) == "table" then
            features.add_request(localRequests, portName .. ":static")
            if type(fdefs["shared"]) == "table" then
                features.add_request(localRequests, "-" .. portName .. ":shared")
            end
        end
    end
    if portOpts.skip_tests == true and type(fdefs) == "table" then
        if type(fdefs["no-tests"]) == "table" then
            features.add_request(localRequests, portName .. ":no-tests")
        elseif type(fdefs["tests"]) == "table" then
            features.add_request(localRequests, "-" .. portName .. ":tests")
        end
    end

    local abiMod = require("gcpkg.abi")
    local cxxRules = require("gcpkg.cxx_abi_rules")
    local compilerPolicy = cxxRules.normalize_compiler_policy(spec, fspec)

    local function req_has(reqTbl, targetPort, featName, kind)
        for _, scope in ipairs({ targetPort, "*" }) do
            local e = reqTbl and reqTbl[scope]
            if type(e) == "table" then
                for _, item in ipairs(e[kind] or {}) do
                    if item == featName then return true end
                end
            end
        end
        return false
    end

    local explicitStatic = (portOpts.linkage == "static")
        or req_has(localRequests, portName, "static", "enable")
    local explicitShared = (portOpts.linkage == "shared")
        or req_has(localRequests, portName, "shared", "enable")

    local polInfo = toolchain.policy_info(compilerPolicy)

    -- Toolchain drivers that require shared linkage for cross-compiler ABI
    -- interoperability default to `shared` unless the caller forces `[static]`.
    local defaultRequests = {}
    if polInfo.default_linkage == "shared" and type(fdefs) == "table" and type(fdefs["shared"]) == "table" then
        features.add_request(defaultRequests, portName .. ":shared")
        if type(fdefs["static"]) == "table" then
            features.add_request(defaultRequests, "-" .. portName .. ":static")
        end
        if not explicitStatic and not explicitShared then
            features.add_request(localRequests, portName .. ":shared")
            if type(fdefs["static"]) == "table" then
                features.add_request(localRequests, "-" .. portName .. ":static")
            end
        end
    end

    local f = features.resolve(fspec, portName, localRequests)
    local defaultF = features.resolve(fspec, portName, defaultRequests)
    local mopts = optionsMod.resolve_manifest(fspec, portName, portOpts)

    local requestedLinkage = "static"
    if explicitStatic or (f.enabled["static"] and not f.enabled["shared"]) then
        requestedLinkage = "static"
    elseif explicitShared or f.enabled["shared"] or polInfo.default_linkage == "shared" then
        requestedLinkage = "shared"
    end

    -- Per-session DAG memoization: on dense diamond dependency graphs (e.g.
    -- atomic Abseil/Boost/Qt/LLVM), visit each unique resolved node once O(N)
    -- instead of re-traversing shared subtrees exponentially O(2^D).
    cfg._resolved = cfg._resolved or {}
    local function serialize_requests(reqTbl)
        if type(reqTbl) ~= "table" then return "" end
        local parts = {}
        for _, scope in ipairs(util.keys(reqTbl)) do
            local e = reqTbl[scope]
            if type(e) == "table" then
                local en = util.deepcopy(e.enable or {})
                local dis = util.deepcopy(e.disable or {})
                table.sort(en)
                table.sort(dis)
                parts[#parts + 1] = tostring(scope) .. ":+" .. table.concat(en, ",") .. ":-" .. table.concat(dis, ",")
            end
        end
        return table.concat(parts, ";")
    end
    local function serialize_providers(p)
        if type(p) ~= "table" then return "" end
        local parts = {}
        for _, k in ipairs(util.keys(p)) do
            parts[#parts + 1] = tostring(k) .. "=" .. tostring(p[k])
        end
        return table.concat(parts, ";")
    end
    local okTr, tripletMod = pcall(require, "gcpkg.triplet")
    local tripletFp = (okTr and tripletMod and tripletMod.fingerprint) and tripletMod.fingerprint() or ""
    local memoKey = table.concat({
        tostring(st.root),
        portName,
        version,
        tostring(f.hash),
        tostring(optionsMod.variant_hash(portOpts) or ""),
        tostring(requestedLinkage),
        tostring(toolchain.fingerprint("cxx")),
        tostring(tripletFp),
        serialize_requests(cfg.requests),
        serialize_providers(portOpts.dep_providers),
        serialize_providers(cfg.dep_providers_override),
        tostring(cfg.no_cache == true),
    }, "\0")
    if cfg._resolved[memoKey] then
        cfg.in_progress[cycleKey] = nil
        return cfg._resolved[memoKey]
    end

    -- Determine port ABI surface (`c` | `cxx` | `header` | `tool`) up front so
    -- build-time tool dependencies (`abi_surface == "tool"`, e.g. `suites/cmake`,
    -- `systems/cmake`, `channels/*`) stay strictly separated from
    -- runtime link dependencies (`manifest.deps` vs `manifest.build_deps`).
    local hostFactsMod = require("gcpkg.host_facts")
    local hostFacts = hostFactsMod.collect({ skip_gpu = true })
    local abiSurface = spec.abi_surface or (type(fspec) == "table" and fspec.abi_surface) or nil
    if not abiSurface then
        if spec._recipe_kind == "header" or spec._is_meta then
            abiSurface = "header"
        elseif type(spec.exports) == "table" then
            local hasLibs = type(spec.exports.libs) == "table" and #spec.exports.libs > 0
            local hasBins = type(spec.exports.binaries) == "table" and #spec.exports.binaries > 0
            local hasIncs = type(spec.exports.includes) == "table" and #spec.exports.includes > 0
            if hasBins and not hasLibs and not hasIncs then
                abiSurface = "tool"
            elseif hasIncs and not hasLibs and not hasBins then
                abiSurface = "header"
            else
                abiSurface = "cxx"
            end
        else
            abiSurface = "cxx"
        end
    end
    abiSurface = abiMod.normalize_surface(abiSurface)

    -- 1. Dependencies strictly split into:
    --    * `sharedDeps`: legacy `dependencies` + feature `requires` + option `requires` (both build & runtime)
    --    * `buildOnlyDeps`: `build_dependencies` + feature `build_requires` (compile-time ONLY)
    --    * `runtimeOnlyDeps`: `runtime_dependencies` + feature `runtime_requires` (runtime ONLY)
    local sharedDeps, buildOnlyDeps, runtimeOnlyDeps = {}, {}, {}
    if portOpts.dependencies ~= nil then
        sharedDeps = util.deepcopy(portOpts.dependencies)
    else
        local yamlDeps = (type(fspec) == "table" and type(fspec.dependencies) == "table") and fspec.dependencies or {}
        local yamlBuildDeps = (type(fspec) == "table" and type(fspec.build_dependencies) == "table") and fspec.build_dependencies or {}
        local yamlRuntimeDeps = (type(fspec) == "table" and type(fspec.runtime_dependencies) == "table") and fspec.runtime_dependencies or {}
        sharedDeps = util.uniq(util.concat(spec.dependencies or {}, yamlDeps, f.requires or {}, mopts.requires or {}))
        buildOnlyDeps = util.uniq(util.concat(spec.build_dependencies or {}, yamlBuildDeps, f.build_requires or {}))
        runtimeOnlyDeps = util.uniq(util.concat(spec.runtime_dependencies or {}, yamlRuntimeDeps, f.runtime_requires or {}))
    end
    if portOpts.add_dependencies then
        local have = {}
        for _, d in ipairs(sharedDeps) do have[parseDep(d).name] = true end
        for _, d in ipairs(portOpts.add_dependencies) do
            if not have[parseDep(d).name] then
                sharedDeps[#sharedDeps + 1] = d
                have[parseDep(d).name] = true
            end
        end
    end
    if portOpts.remove_dependencies and #portOpts.remove_dependencies > 0 then
        local drop = {}
        for _, d in ipairs(portOpts.remove_dependencies) do drop[tostring(d)] = true end
        local function filterDeps(list)
            local kept = {}
            for _, d in ipairs(list) do
                if not drop[parseDep(d).name] then kept[#kept + 1] = d end
            end
            return kept
        end
        sharedDeps = filterDeps(sharedDeps)
        buildOnlyDeps = filterDeps(buildOnlyDeps)
        runtimeOnlyDeps = filterDeps(runtimeOnlyDeps)
    end

    -- Deduplicated install order: shared -> build_only -> runtime_only, tracking exact role per dep.
    -- When the same dependency appears in both `dependencies` (e.g. `ffmpeg/avutil`)
    -- and a feature's `requires` (e.g. `ffmpeg/avutil[cuvid]`), merge their feature lists
    -- and version pins instead of dropping the feature request!
    local function mergeRawDep(existing, incoming)
        if type(existing) ~= "string" or type(incoming) ~= "string" then
            return existing
        end
        local e = parseDep(existing)
        local inc = parseDep(incoming)
        local mergedFeats = util.uniq(util.concat(e.features or {}, inc.features or {}))
        local ver = inc.version or e.version
        local out = e.name
        if ver and ver ~= "" then out = out .. "@" .. ver end
        if #mergedFeats > 0 then out = out .. "[" .. table.concat(mergedFeats, ",") .. "]" end
        return out
    end
    local deps, depRoles = {}, {}
    local function pushDep(rawDep, role)
        local dName = parseDep(rawDep).name
        local entry = depRoles[dName]
        if not entry then
            deps[#deps + 1] = rawDep
            entry = { idx = #deps, raw = rawDep, shared = false, build_only = false, runtime_only = false }
            depRoles[dName] = entry
        else
            local merged = mergeRawDep(entry.raw, rawDep)
            entry.raw = merged
            deps[entry.idx] = merged
        end
        entry[role] = true
    end
    for _, d in ipairs(sharedDeps) do pushDep(d, "shared") end
    for _, d in ipairs(buildOnlyDeps) do pushDep(d, "build_only") end
    for _, d in ipairs(runtimeOnlyDeps) do pushDep(d, "runtime_only") end

    -- Propagate explicit dependency feature requests (e.g. `ffmpeg/avutil[cuvid]`)
    -- into `subCfg.requests` so transitive siblings in diamond graphs converge on
    -- a single unified variant instead of triggering E_DIAMOND_VERSION_CONFLICT.
    local subRequests = util.deepcopy(cfg.requests or {})
    for _, dep in ipairs(deps) do
        local parsed = parseDep(dep)
        if parsed.features and #parsed.features > 0 then
            local canonDep = M.resolve_name(parsed.name, cfg.ports)
            for _, ftok in ipairs(parsed.features) do
                if ftok:sub(1, 1) == "-" then
                    features.add_request(subRequests, "-" .. canonDep .. ":" .. ftok:sub(2))
                else
                    features.add_request(subRequests, canonDep .. ":" .. ftok)
                end
            end
        end
    end

    local subCfg = util.merge(cfg, {
        requests = subRequests,
        dep_options = nil,
        explicit_version = nil,
        dep_providers_override = portOpts.dep_providers,
    })
    local manifests, compileManifests, runtimeManifests = {}, {}, {}
    local depKeys, buildDepKeys, runtimeDepKeys = {}, {}, {}
    for _, dep in ipairs(deps) do
        local dName = parseDep(dep).name
        local role = depRoles[dName] or { shared = true }
        local manifest = M.install_or_backend(dep, subCfg)
        manifests[#manifests + 1] = manifest
        local isExplicitRuntime = role.runtime_only == true
        local isExplicitBuildOnly = role.build_only == true and not role.shared and not isExplicitRuntime
        local isBuildToolDep = (not isExplicitRuntime) and (abiSurface ~= "tool" and manifest.abi_surface == "tool")
        if isExplicitBuildOnly then
            if manifest.key then buildDepKeys[#buildDepKeys + 1] = manifest.key end
            -- Compile-time library/header deps MUST still be visible during build(ctx)!
            if manifest.abi_surface ~= "tool" then
                compileManifests[#compileManifests + 1] = manifest
            end
        elseif isBuildToolDep then
            if manifest.key then buildDepKeys[#buildDepKeys + 1] = manifest.key end
        else
            compileManifests[#compileManifests + 1] = manifest
            runtimeManifests[#runtimeManifests + 1] = manifest
            if manifest.key then
                depKeys[#depKeys + 1] = manifest.key
                runtimeDepKeys[#runtimeDepKeys + 1] = manifest.key
            end
        end
    end
    local ordered = M.transitive(manifests, st)
    local compileOrdered = M.transitive(compileManifests, st)
    local runtimeOrdered = M.runtime_transitive(runtimeManifests, st)
    local compileKeys = {}
    for _, m in ipairs(compileOrdered) do
        if m.key then compileKeys[m.key] = true end
    end
    local depIncludes, depLibdirs, depLibs, depDefines, depLinkFlags = {}, {}, {}, {}, {}
    local depVariantTag = {}
    for _, m in ipairs(compileOrdered) do
        depIncludes = util.concat(depIncludes, m.includes or {})
        depLibdirs = util.concat(depLibdirs, m.libdirs or {})
        depLibs = util.concat(depLibs, m.libs or {})
        depDefines = util.concat(depDefines, m.defines or {})
        depLinkFlags = util.concat(depLinkFlags, m.link_flags or {})
        if m.variant or m.abi_tag or (type(m.source) == "table" and
                         (m.source.origin == "project" or m.source.origin == "derived")) then
            depVariantTag[#depVariantTag + 1] = tostring(m.key or "")
        end
    end
    table.sort(depVariantTag)

    local activeAbi = toolchain.abi_profile(hostFacts)
    local forcedFamily = type(compilerPolicy) == "string" and compilerPolicy:match("^([%w_%-]+)%-only$") or nil
    local portCompilerFamily = forcedFamily or toolchain.active_compiler_family()

    -- Gate 1 inside port builds: reject incompatible dependency graphs (including
    -- `E_COMPILER_STATIC_MIX` when a gcc-only `[static]` port is linked alongside
    -- a Clang static port or inside a Clang port) BEFORE compiling this port.
    if #compileOrdered > 0 and abiSurface ~= "tool" then
        local compatMod = require("gcpkg.compat")
        local depCheck = compatMod.check_graph(compileOrdered, activeAbi, hostFacts, {
            consumer_name = portName,
            consumer_compiler = portCompilerFamily,
            is_meta_consumer = (spec._is_meta == true),
        })
        if #(depCheck.warnings or {}) > 0 then
            gcpkg.log.warn(compatMod.format_report({ warnings = depCheck.warnings }, "dependency audit for port " .. portName))
        end
        if not depCheck.ok then
            error(compatMod.format_report(depCheck, "dependency compatibility check failed for port " .. portName), 0)
        end
    end

    -- Enforce compiler-driver stdlib constraints generically via driver policy metadata.
    if polInfo.forced_stdlib and abiSurface == "cxx" and activeAbi.cxx_stdlib ~= polInfo.forced_stdlib then
        local compatMod = require("gcpkg.compat")
        local selfCheck = compatMod.check_graph({
            {
                name = portName,
                version = version,
                abi_surface = abiSurface,
                compiler_policy = compilerPolicy,
                compiler_family = portCompilerFamily,
                linkage = requestedLinkage,
                stdlib_support = polInfo.stdlib_support or { polInfo.forced_stdlib },
                dep_path = { portName },
            },
        }, activeAbi, hostFacts, { consumer_name = portName, consumer_compiler = portCompilerFamily })
        if not selfCheck.ok then
            error(compatMod.format_report(selfCheck, "compiler/stdlib compatibility check failed for port " .. portName), 0)
        end
    end

    local effAbi = cxxRules.effective_for_surface(activeAbi, abiSurface, hostFacts)
    if polInfo.forced_family and abiSurface ~= "header" and abiSurface ~= "tool" then
        effAbi.backend = polInfo.forced_family
        if abiSurface == "cxx" and polInfo.forced_stdlib then
            effAbi.cxx_stdlib = polInfo.forced_stdlib
        end
    end
    local abiTag = abiMod.slot_tag(effAbi, abiSurface, { host = hostFacts })

    local extraParts = {}
    -- Non-default feature sets (e.g. binary vs source, shared vs static) get
    -- their own variant key so multiple install modes and versions coexist
    -- side by side in the same store without overwriting each other.
    if f.hash ~= defaultF.hash then
        extraParts[#extraParts + 1] = "feat=" .. tostring(f.hash)
    end
    if #depVariantTag > 0 then
        extraParts[#extraParts + 1] = "deps=" .. table.concat(depVariantTag, ",")
    end
    local optHash = optionsMod.variant_hash(
        portOpts, #extraParts > 0 and table.concat(extraParts, "|") or nil
    )
    local slotSuffix = nil
    if abiTag and optHash then
        slotSuffix = abiTag .. "-" .. optHash
    elseif abiTag then
        slotSuffix = abiTag
    elseif optHash then
        slotSuffix = optHash
    end
    local key = store.key(portName, version, slotSuffix)

    -- Port files are part of the build recipe: editing build.lua or
    -- features.yaml must invalidate the cached build (CMake defines live in
    -- build.lua, so a stale cache would silently keep old options).
    local buildHash = dir and (net.sha256_cached(util.join(dir, "build.lua")) or "") or "inline"
    if dir then
        local entries = fs.listdir(dir) or {}
        table.sort(entries)
        for _, fname in ipairs(entries) do
            if fname ~= "build.lua" and fname ~= "features.yaml" and
               (fname:match("%.lua$") or fname:match("%.yaml$")) then
                local p = util.join(dir, fname)
                if fs.isfile(p) then
                    buildHash = buildHash .. ":" .. (net.sha256_cached(p) or "")
                end
            end
        end
    end
    -- A nested port can load _common.lua / probes.yaml from any enclosing family, and an
    -- umbrella can load its own. Include those helpers in its cache identity.
    if dir then
        local _, depth = portName:gsub("/", "")
        local current = dir
        for _ = 0, depth do
            for _, helperName in ipairs({ "_common.lua", "probes.yaml" }) do
                local helper = util.join(current, helperName)
                if fs.isfile(helper) then
                    buildHash = buildHash .. ":" .. (net.sha256_cached(helper) or "")
                end
            end
            current = util.dirname(current)
        end
    end
    local featureHash = dir and (net.sha256_cached(util.join(dir, "features.yaml")) or "") or ""
    local srcId = "custom"
    if type(spec.source) == "table" then
        srcId = tostring(spec.source.url or spec.source.git or spec.source.dir or "custom")
        if spec.source.ref then srcId = srcId .. "@" .. tostring(spec.source.ref) end
        if spec.source.commit then srcId = srcId .. "#" .. tostring(spec.source.commit) end
        if spec.source.sha256 then srcId = srcId .. ":" .. tostring(spec.source.sha256) end
    end
    local fpItems = {
        portName, version, f.hash,
        srcId,
        gcpkg.sys.os(), gcpkg.sys.arch(), table.concat(depKeys, ","), table.concat(buildDepKeys, ","),
        "toolchain=" .. toolchain.fingerprint(abiSurface),
        "triplet=" .. tostring(tripletFp),
        "build=" .. buildHash, "features=" .. featureHash,
        "options=" .. (optHash or "default"),
    }
    if portCompilerFamily ~= toolchain.default_backend() or not polInfo.is_default_family then
        fpItems[#fpItems + 1] = "compiler=" .. portCompilerFamily
        fpItems[#fpItems + 1] = "linkage=" .. requestedLinkage
    end
    local fingerprint = store.fingerprint(util.concat(fpItems))

    local cached = store.read_manifest(st, key)
    if not cfg.no_cache and store.is_fresh(cached, fingerprint) then
        -- Re-materialise this library's own compile_commands.json only when
        -- missing or older than the intercept JSONL.
        local jsonl = store.compdb_jsonl(st, key)
        local compdbJson = store.compdb_json(st, key)
        if not fs.isfile(compdbJson) or (fs.isfile(jsonl) and (fs.mtime(jsonl) or 0) > (fs.mtime(compdbJson) or 0)) then
            local entries = compdb.write(compdb.read(jsonl), compdbJson)
            cached.compdb = compdbJson
            cached.compdb_jsonl = jsonl
            cached.compdb_entries = #entries
            store.write_manifest(st, key, cached)
        end
        -- Ensure installed native plugin descriptors are registered in the store index even on cache hit.
        local pluginsMod = require("gcpkg.plugins")
        if type(cached.native_plugin) == "table" then
            pcall(pluginsMod.register_in_store, st, cached.name or portName, cached.key or key, cached.native_plugin)
        end
        for _, np in ipairs(cached.native_plugins or {}) do
            if type(np) == "table" then
                pcall(pluginsMod.register_in_store, st, cached.name or portName, cached.key or key, np)
            end
        end
        gcpkg.log.step("reusing " .. key .. " [" .. table.concat(f.list, ",") .. "]")
        cfg._resolved[memoKey] = cached
        return cached
    end

    -- Run the entire port build strictly confined to the store write boundary.
    local ok, manifestOrErr = pcall(paths.store_only, function()
        -- 2. workspace
        local src = util.join(st.src, key)
        local buildDir = util.join(st.build, key)
        local prefix = util.join(st.pkg, key)
        fs.mkdirs(src)
        fs.mkdirs(buildDir)
        fs.mkdirs(prefix)
        local logPath = store.log_path(st, key)
        fs.write(logPath, "== gcpkg build " .. key .. " ==\n")

        local resolvedSourceMeta = {}
        if spec.source then
            src, resolvedSourceMeta = net.prepare(spec.source, src, {
                cache_dir = st.cache,
                log = logPath,
            })
        end
        if portOpts.patches and #portOpts.patches > 0 then
            net.apply_patches(src, portOpts.patches, {
                log = logPath,
                project_dir = cfg.project_dir,
            })
        end

        -- 3. compiler interception. Upstream build systems stay untouched: we only
        -- point CC/CXX at symlinks of gcpkg-intercept. Only create/update the
        -- symlink when missing so concurrent `gcpkg install` processes never
        -- unlink `$GCPKG_STORE/bin/cc` out from under an active build.
        local wrapper = gcpkg.sys.wrapper_bin()
        local wrapperReal = fs.realpath(wrapper) or wrapper
        local ccLink = util.join(st.bin, "cc")
        local cxxLink = util.join(st.bin, "c++")
        if not fs.isfile(ccLink) or fs.realpath(ccLink) ~= wrapperReal then fs.symlink(wrapper, ccLink) end
        if not fs.isfile(cxxLink) or fs.realpath(cxxLink) ~= wrapperReal then fs.symlink(wrapper, cxxLink) end
        local jsonl = store.compdb_jsonl(st, key)
        fs.write(jsonl, "")
        local ccReal = compilerValue("cc")
        local cxxReal = compilerValue("cxx")
        ccReal, cxxReal = toolchain.resolve_port_compilers(compilerPolicy, abiSurface, st, ccReal, cxxReal)
        local directKeys = {}
        local function addDirect(m)
            if not m or not m.key or directKeys[m.key] then return end
            directKeys[m.key] = true
            -- Umbrella / meta ports forward their atomic components as direct
            -- dependencies so CMake/pkg-config/linker immediately see all members.
            if m.meta then
                for _, dk in ipairs(m.deps or {}) do
                    for _, om in ipairs(ordered) do
                        if om.key == dk then
                            addDirect(om)
                            break
                        end
                    end
                end
            end
        end
        for _, m in ipairs(manifests) do
            addDirect(m)
        end
        local baseEnv = util.merge(M.dependency_env(ordered, { include_flags = false, direct_keys = directKeys, runtime_keys = compileKeys }), f.env, mopts.env, proxy.env())
        local env = util.merge(baseEnv, toolchain.env(baseEnv, { compiler_family = portCompilerFamily }), mopts.override_env, portOpts.env or {}, {
            CC = ccLink,
            CXX = cxxLink,
            GCPKG_CC_REAL = ccReal,
            GCPKG_CXX_REAL = cxxReal,
            GCPKG_INTERCEPT_LOG = jsonl,
            GCPKG_INTERCEPT_TAG = key,
        })
        -- Delegate host-OS PATH sanitization to the active triplet/platform plugin.
        if okTr and tripletMod and type(tripletMod.sanitize_host_path) == "function" then
            local rawPath = env.PATH or gcpkg.sys.getenv("PATH") or ""
            local cleanPath = tripletMod.sanitize_host_path(rawPath, st.root)
            if cleanPath and cleanPath ~= "" and cleanPath ~= rawPath then
                env.PATH = cleanPath
            end
        end
        if portOpts.cflags then env.CFLAGS = appendFlag(env.CFLAGS, portOpts.cflags) end
        if portOpts.cxxflags then env.CXXFLAGS = appendFlag(env.CXXFLAGS, portOpts.cxxflags) end
        if portOpts.cppflags then env.CPPFLAGS = appendFlag(env.CPPFLAGS, portOpts.cppflags) end
        if portOpts.ldflags then env.LDFLAGS = appendFlag(env.LDFLAGS, portOpts.ldflags) end

        -- Effective linkage: explicit project option > explicit feature request
        local function resolveLinkage()
            if portOpts.linkage then return portOpts.linkage end
            local reqPort = localRequests[portName] or {}
            local reqGlob = localRequests["*"] or {}
            local explicitShared, explicitStatic = false, false
            for _, r in ipairs(util.concat(reqGlob.enable or {}, reqPort.enable or {})) do
                if r == "shared" then explicitShared = true end
                if r == "static" then explicitStatic = true end
            end
            if explicitShared and explicitStatic then return "both" end
            if explicitShared then return "shared" end
            if explicitStatic then return "static" end
            if polInfo.default_linkage == "shared" then return "shared" end
            return nil
        end

        -- 4. build hook context
        local ctx
        ctx = {
            name = portName,
            version = version,
            version_range = spec.version_range,
            license = spec.license,
            homepage = spec.homepage,
            description = spec.description,
            abi_surface = abiSurface,
            meta = fspec,
            key = key,
            port_dir = dir,
            src = src,
            build_dir = buildDir,
            prefix = prefix,
            store = st,
            log = logPath,
            jobs = portOpts.jobs or cfg.jobs or gcpkg.sys.nproc(),
            arch = toolchain.target_arch(),
            os = toolchain.target_os(),
            compiler_policy = compilerPolicy,
            compiler_family = portCompilerFamily,
            features = f,
            options = portOpts,
            manifest_options = mopts,
            opt = mopts.values,
            env = env,
            dependencies = compileManifests,
            all_dependencies = compileOrdered,
            runtime_dependencies = runtimeOrdered,
            build_dependencies = ordered,
            includes = util.uniq(depIncludes),
            libdirs = util.uniq(depLibdirs),
            libs = util.uniq(depLibs),
            defines = util.uniq(util.concat(depDefines, f.defines or {}, mopts.cpp_defines or {})),
            link_flags = util.uniq(depLinkFlags),
            compiler = { cc = ccReal, cxx = cxxReal, wrapper_cc = ccLink, wrapper_cxx = cxxLink },
            intercept_log = jsonl,
            option = function(k, default)
                if portOpts.custom and portOpts.custom[k] ~= nil then return portOpts.custom[k] end
                if portOpts[k] ~= nil then return portOpts[k] end
                if mopts.values[k] ~= nil then return mopts.values[k] end
                return default
            end,
            linkage = resolveLinkage,
            build_type = function()
                return portOpts.build_type
            end,
            feature_args = function()
                return util.deepcopy(f.args)
            end,
            option_args = function()
                return util.concat(util.deepcopy(mopts.override_args or {}), util.deepcopy(portOpts.args or {}))
            end,
            filter_args = function(baseArgs)
                return optionsMod.apply_args(baseArgs, portOpts)
            end,
            all_args = function(baseArgs)
                return optionsMod.apply_args(
                    util.concat(mopts.args or {}, baseArgs or {}, f.args or {}, mopts.override_args or {}),
                    portOpts
                )
            end,
            feature_env = function()
                return util.deepcopy(f.env)
            end,
            feature_defines = function()
                return util.deepcopy(f.defines or {})
            end,
            dep = function(depName)
                local canonDep = M.resolve_name(depName, cfg.ports)
                for _, m in ipairs(ordered) do
                    if m.name == depName or m.name == canonDep or m.key == depName then
                        return m
                    end
                end
                return nil
            end,
            plugin = function(depName, popts)
                local canonDep = M.resolve_name(depName, cfg.ports)
                local pluginsMod = require("gcpkg.plugins")
                if pluginsMod.find_in_store(canonDep, st) then
                    return pluginsMod.use(canonDep, st, popts)
                end
                return pluginsMod.use(depName, st, popts)
            end,
            ports = cfg.ports,
            -- Load a build-system adapter (microkernel bootstrap primitive or
            -- versioned `core-ports/systems/<name>/` tool port declared in build-systems.yaml).
            build_rule = function(kind, extraOpts)
                local buildRules = require("gcpkg.build_rules")
                return buildRules.load(kind, util.merge({ store = st, roots = cfg.ports, ctx = ctx }, extraOpts or {}))
            end,
            -- Load a Lua build-rule helper installed by a build-rules dependency
            -- port (`<dep.prefix>/share/gcpkg-rules/<ruleName>.lua`). Keeps all
            -- family/subsystem build rules versioned inside the dependency graph.
            load_rule = function(depName, ruleName)
                local canonDep = M.resolve_name(depName, cfg.ports)
                local m = nil
                for _, dm in ipairs(ordered) do
                    if dm.name == depName or dm.name == canonDep or dm.key == depName then m = dm; break end
                end
                assert(m and m.prefix,
                       "gcpkg: build-rules dependency '" .. tostring(depName) .. "' is not in dependencies")
                local rulesDir = util.join(m.prefix, "share", "gcpkg-rules")
                local p
                if ruleName and tostring(ruleName) ~= "" then
                    local clean = tostring(ruleName):gsub("%.lua$", "")
                    p = util.join(rulesDir, clean .. ".lua")
                else
                    local luaFiles = {}
                    for _, f in ipairs(fs.listdir(rulesDir) or {}) do
                        if f:match("%.lua$") then luaFiles[#luaFiles + 1] = util.join(rulesDir, f) end
                    end
                    table.sort(luaFiles)
                    p = luaFiles[1] or util.join(rulesDir, "rules.lua")
                end
                assert(fs.isfile(p),
                       "gcpkg: build-rule missing in " .. tostring(depName) .. " (" .. tostring(p) .. ")")
                local prevRuleDir = _G.GCPKG_RULE_DIR
                _G.GCPKG_RULE_DIR = rulesDir
                local okRule, modRule = pcall(gcpkg.sys.loadchunk, p)
                _G.GCPKG_RULE_DIR = prevRuleDir
                if not okRule then error(modRule) end
                return modRule
            end,
        }
        ctx.exec = function(cmd, o)
            o = o or {}
            local childEnv = util.merge(env, o.env or {})
            assertSaneCompilerFlags(childEnv)
            return gcpkg.exec(cmd, {
                cwd = o.cwd or ctx.src,
                env = childEnv,
                log = o.log or logPath,
                quiet = o.quiet,
                check = o.check,
            })
        end
        ctx.capture = function(cmd, o)
            o = o or {}
            return gcpkg.capture(cmd, { cwd = o.cwd or ctx.src, env = util.merge(env, o.env or {}) })
        end
        ctx.record = function(entry)
            return compdb.record(jsonl, entry)
        end

        if type(spec.build) ~= "function" then
            error(key .. "/build.lua must define build(ctx)")
        end
        toolchain.describe_once()
        local verTag = vres.derived and (" (derived from " .. vres.origin .. ")") or ""
        gcpkg.log.step("building " .. key .. verTag .. " features=[" .. table.concat(f.list, ",") .. "]")
        run_shell_hooks(portOpts.pre_build_cmd, ctx, "pre_build_cmd")
        local buildStart = gcpkg.sys.now and gcpkg.sys.now() or nil
        local exports = spec.build(ctx) or {}
        run_shell_hooks(portOpts.post_install_cmd, ctx, "post_install_cmd")
        if buildStart and gcpkg.sys.now then
            gcpkg.log.info("  compiled in " ..
                           string.format("%.1fs", gcpkg.sys.now() - buildStart))
        end

        -- Auto-discover exports if none were returned or if requested by project.
        local needAuto = (portOpts.exports and portOpts.exports.auto == true)
                         or (isInline and #(exports.includes or {}) == 0 and
                             #(exports.libs or {}) == 0 and #(exports.binaries or {}) == 0)
        if needAuto then
            local disc = M.discover_exports(prefix)
            if #(exports.includes or {}) == 0 then exports.includes = disc.includes end
            if #(exports.libdirs or {}) == 0 then exports.libdirs = disc.libdirs end
            if #(exports.libs or {}) == 0 then exports.libs = disc.libs end
            if #(exports.binaries or {}) == 0 then exports.binaries = disc.binaries end
        end

        -- Apply explicit project exports overrides.
        if type(portOpts.exports) == "table" then
            local pe = portOpts.exports
            local safePrefix = tostring(prefix):gsub("%%", "%%%%")
            local safeLibdir = tostring(util.join(prefix, "lib")):gsub("%%", "%%%%")
            local function expandPath(list)
                local out = {}
                for _, item in ipairs(list) do
                    local s = tostring(item):gsub("@PREFIX@", safePrefix)
                                            :gsub("@LIBDIR@", safeLibdir)
                    out[#out + 1] = s
                end
                return out
            end
            if pe.includes then exports.includes = expandPath(pe.includes) end
            if pe.libdirs then exports.libdirs = expandPath(pe.libdirs) end
            if pe.libs then exports.libs = pe.libs end
            if pe.defines then exports.defines = pe.defines end
            if pe.link_flags then exports.link_flags = pe.link_flags end
            if pe.binaries then exports.binaries = expandPath(pe.binaries) end
        end

        -- 5. compilation database (intercepted + build-system-native ones).
        -- Rewrite the JSONL with the UNION so it is the single source of truth:
        -- cache hits (and project merges) then never lose CMake/Meson entries.
        local entries = compdb.read(jsonl)
        for _, extra in ipairs(exports.compdb_files or {}) do
            entries = util.concat(entries, compdb.read(extra, "json"))
        end
        entries = compdb.dedup(entries)
        local lines = {}
        for _, e in ipairs(entries) do
            lines[#lines + 1] = json.encode(e)
        end
        fs.write(jsonl, #lines > 0 and (table.concat(lines, "\n") .. "\n") or "")
        local compdbJson = store.compdb_json(st, key)
        entries = compdb.write(entries, compdbJson)
        gcpkg.log.info("  " .. compdb.summary(entries))

        -- 6. manifest (includes store-only vs system scope, real ELF audit,
        --    coupling ring, ABI profile, host facts, and relocation metadata)
        local relocate = require("gcpkg.relocate")
        local relInfo = relocate.inspect(prefix, spec, exports, st.root)
        local compatRing = tonumber(spec.compat_ring)
            or (type(fspec) == "table" and tonumber(fspec.compat_ring))
            or (relInfo.elf_audit and relInfo.elf_audit.highest_ring)
            or (relInfo.scope == "system" and abiMod.RING.KERNEL_DRIVER or 0)
        local driverBinding = spec.driver_binding
            or (type(fspec) == "table" and fspec.driver_binding)
            or "hard"
        local stdlibSupport = spec.stdlib_support
            or (type(fspec) == "table" and fspec.stdlib_support)
            or (abiSurface == "cxx" and polInfo.stdlib_support or nil)
        local detectedLinkage = relInfo.elf_audit and relInfo.elf_audit.detected_linkage or nil
        local resolvedLinkage = requestedLinkage
        if abiSurface == "header" or abiSurface == "tool" then
            resolvedLinkage = abiSurface
        elseif spec._is_meta == true or exports.meta == true then
            resolvedLinkage = "meta"
        elseif detectedLinkage == "shared" or detectedLinkage == "static" then
            resolvedLinkage = detectedLinkage
        end
        local manifest = {
            schema = 2,
            name = portName,
            version = version,
            meta = (spec._is_meta == true) or (exports.meta == true) or nil,
            scope = relInfo.scope,
            system_effects = relInfo.system_effects,
            relocation = relInfo.relocation,
            abi_surface = abiSurface,
            abi_tag = abiTag,
            abi = effAbi,
            compiler_policy = compilerPolicy,
            compiler_family = portCompilerFamily,
            requested_linkage = requestedLinkage,
            linkage = resolvedLinkage,
            compat_ring = compatRing,
            driver_binding = driverBinding,
            stdlib_support = stdlibSupport,
            page_size_sensitive = (spec.page_size_sensitive == true)
                or (type(fspec) == "table" and fspec.page_size_sensitive == true) or nil,
            elf_audit = relInfo.elf_audit,
            host_profile = hostFactsMod.compact(hostFacts),
            key = key,
            variant = optHash,
            prefix = prefix,
            src = src,
            includes = util.uniq(exports.includes or {}),
            libdirs = util.uniq(exports.libdirs or {}),
            libs = util.uniq(exports.libs or {}),
            defines = util.uniq(util.concat(exports.defines or {}, f.defines or {}, mopts.cpp_defines or {})),
            link_flags = util.uniq(exports.link_flags or {}),
            binaries = util.uniq(exports.binaries or {}),
            provides = util.uniq(f.provides),
            features = f.list,
            options = optionsMod.build_subset(portOpts),
            source = util.merge(resolvedSourceMeta, { origin = vres.origin }),
            compdb = compdbJson,
            compdb_jsonl = jsonl,
            compdb_entries = #entries,
            deps = depKeys,
            runtime_deps = runtimeDepKeys,
            build_deps = buildDepKeys,
            native_plugin = type(exports.native_plugin) == "table" and util.deepcopy(exports.native_plugin) or nil,
            native_plugins = type(exports.native_plugins) == "table" and util.deepcopy(exports.native_plugins) or nil,
            fingerprint = fingerprint,
        }
        -- Gate 2 post-build ELF / archive ABI closure verification
        local compatMod = require("gcpkg.compat")
        local auditRes = compatMod.verify_artifact(manifest, effAbi)
        if #(auditRes.warnings or {}) > 0 then
            gcpkg.log.warn(compatMod.format_report({ warnings = auditRes.warnings }, "post-build audit " .. key))
        end
        if not auditRes.ok then
            local msg = compatMod.format_report(auditRes, "post-build ABI audit failed for " .. key)
            if abiTag ~= nil or cfg.strict_abi == true then
                error(msg, 0)
            else
                gcpkg.log.warn(msg)
            end
        end
        store.write_manifest(st, key, manifest)
        -- Register compiled native `.so` plugin(s) into the store index so downstream
        -- ports can invoke them directly via `ctx.plugin(...)` with zero recompilation.
        local pluginsMod = require("gcpkg.plugins")
        if type(manifest.native_plugin) == "table" then
            pluginsMod.register_in_store(st, portName, key, manifest.native_plugin)
        end
        for _, np in ipairs(manifest.native_plugins or {}) do
            if type(np) == "table" then
                pluginsMod.register_in_store(st, portName, key, np)
            end
        end
        gcpkg.log.step("installed " .. key .. " -> " .. prefix)
        return manifest
    end)

    if not ok then
        error(manifestOrErr, 0)
    end
    cfg._resolved[memoKey] = manifestOrErr
    return manifestOrErr
    end -- doInstall

    local okInstall, resOrErr = pcall(doInstall)
    cfg.in_progress[cycleKey] = nil
    if not okInstall then
        error(resOrErr, 0)
    end
    return resOrErr
end

return M
