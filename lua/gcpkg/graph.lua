-- Port registry inspection + bottom-up dependency ordering.
-- Feature requests can add dependencies (`requires:` in features.yaml), so the
-- graph is computed from *effective* dependencies, not just build.lua's static
-- `dependencies` list. port.install() uses the same rule.
--
-- Performance: uses C++ multi-threaded `sys.scan_ports` + multi-VM
-- `sys.parallel_map` to discover and parse 1,500+ ports across all CPU cores,
-- and caches `entry.fspec` so `M.deps()` never re-reads features.yaml.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local features = require("gcpkg.features")
local bus = require("gcpkg.bus")
local M = {}

local function get_options_mod()
    local ok, mod = pcall(require, "gcpkg.options")
    return ok and mod or nil
end

function M.dep_name(dep)
    if type(dep) == "table" then
        return (tostring(dep.name or dep[1]):gsub("%[.*%]$", ""):gsub("@.*$", ""))
    end
    return (tostring(dep):gsub("%[.*%]$", ""):gsub("@.*$", ""))
end

function M.is_external(dep)
    return M.dep_name(dep):find(":") ~= nil
end

local NON_PORT_SUBDIRS = {
    examples = true,
    patches = true,
    docs = true,
    tests = true,
    files = true,
    assets = true,
}

-- Load explicit short-name aliases from `<root>/aliases.yaml` across port roots.
function M.aliases(roots)
    local out = {}
    for _, root in ipairs(roots or {}) do
        local aliasPath = util.join(root, "aliases.yaml")
        if fs.isfile(aliasPath) then
            local ok, doc = pcall(yaml.parse_file, aliasPath)
            if ok and type(doc) == "table" then
                local tbl = type(doc.aliases) == "table" and doc.aliases or doc
                for k, v in pairs(tbl) do
                    if k ~= "schema" and type(v) == "string" and not out[k] then
                        out[k] = v
                    end
                end
            end
        end
    end
    return out
end

function M.resolve_name(name, ports, aliases)
    local s = tostring(name or "")
    if ports and ports[s] then return s end
    if aliases and aliases[s] and (not ports or ports[aliases[s]]) then
        return aliases[s]
    end
    return s
end

-- Worker initializer invoked once per isolated C++ Lua VM before batches run.
function M._init_worker(shared)
    _G.GCPKG_WORKER_VM = true
    bus.install_loader()
    if type(shared) == "table" and type(shared.plugin_files) == "table" and #shared.plugin_files > 0 then
        bus.activate_list(shared.plugin_files)
    else
        bus.ensure_activated()
    end
    gcpkg.bus = bus
    gcpkg.util = util
    gcpkg.path = util.join
    gcpkg.fs = fs
    gcpkg.log = require("gcpkg.log")
    gcpkg.yaml = yaml
    gcpkg.json = require("gcpkg.json")
    gcpkg.abi = require("gcpkg.abi")
    gcpkg.plugins = require("gcpkg.plugins")
    setmetatable(gcpkg, {
        __index = function(self, key)
            if type(key) ~= "string" then return nil end
            local modName = "gcpkg." .. key
            if bus._modules[modName] ~= nil then
                local ok, mod = pcall(require, modName)
                if ok and mod ~= nil then rawset(self, key, mod); return mod end
            end
            return nil
        end,
    })
    local okP, port = pcall(require, "gcpkg.port")
    if okP and port and type(shared) == "table" and type(shared.roots) == "table" then
        port.roots = shared.roots
    end
    gcpkg.import = function(name)
        local p = require("gcpkg.port")
        local dir = p.find(name)
        if not dir then error("gcpkg.import: port '" .. tostring(name) .. "' not found") end
        local fspec = p.features_file(dir) or {}
        local prevDir, prevMeta = _G.GCPKG_PORT_DIR, _G.GCPKG_PORT_META
        _G.GCPKG_PORT_DIR = dir
        _G.GCPKG_PORT_META = fspec
        local ok, mod = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
        _G.GCPKG_PORT_DIR = prevDir
        _G.GCPKG_PORT_META = prevMeta
        if not ok then error(mod, 0) end
        return mod
    end
    return true
end

-- Worker entrypoint invoked concurrently across isolated C++ Lua VMs by
-- `gcpkg.sys.parallel_map`. Returns serializable metadata (no functions).
function M._load_port_batch(batch)
    bus.install_loader()
    bus.ensure_activated()
    local results = {}
    for i, item in ipairs(batch or {}) do
        local dir = item.dir
        local rel = item.id
        local hasFeatures = item.has_features == true
        local fspec = {}
        local fErr = nil
        if hasFeatures then
            local okF, parsed = pcall(yaml.parse_file, util.join(dir, "features.yaml"))
            if okF and type(parsed) == "table" then
                fspec = parsed
            else
                fErr = tostring(parsed)
            end
        end
        local prevDir = _G.GCPKG_PORT_DIR
        local prevMeta = _G.GCPKG_PORT_META
        _G.GCPKG_PORT_DIR = dir
        _G.GCPKG_PORT_META = fspec
        local ok, spec = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
        _G.GCPKG_PORT_DIR = prevDir
        _G.GCPKG_PORT_META = prevMeta
        if ok and type(spec) == "table" then
            features.hydrate_spec(spec, fspec, rel)
            -- Keep only data fields needed for graph/search/check so LuaValue
            -- transfer across VMs stays ultra-fast and compact.
            local slimSpec = {
                name = spec.name,
                version = spec.version,
                description = spec.description,
                license = spec.license,
                homepage = spec.homepage,
                dependencies = spec.dependencies,
                build_dependencies = spec.build_dependencies,
                runtime_dependencies = spec.runtime_dependencies,
                _recipe_kind = spec._recipe_kind,
                sdk = spec.sdk,
                abi_surface = spec.abi_surface,
                compat_ring = spec.compat_ring,
                scope = spec.scope,
                aliases = spec.aliases,
            }
            results[i] = {
                id = rel,
                dir = dir,
                has_features = hasFeatures,
                fspec = fspec,
                fspec_error = fErr,
                spec = slimSpec,
            }
        else
            results[i] = {
                id = rel,
                dir = dir,
                has_features = hasFeatures,
                fspec = fspec,
                fspec_error = fErr,
                error = tostring(spec),
            }
        end
    end
    return results
end

-- canonical_id -> {dir, spec, fspec, has_features}; first root wins.
-- Recursively discovers arbitrary-depth port trees (`ports/<pkg>--<owner>[/<subport>...]/build.lua`).
function M.ports(roots)
    local out = {}
    if gcpkg.sys.scan_ports and gcpkg.sys.parallel_map then
        local discovered = gcpkg.sys.scan_ports(roots or {})
        local total = #discovered
        if total == 0 then
            return out
        end
        local nproc = gcpkg.sys.nproc and gcpkg.sys.nproc() or 4
        local workers = math.min(math.max(nproc, 2), 16)
        if total < 32 or workers <= 1 then
            local loaded = M._load_port_batch(discovered)
            for _, entry in ipairs(loaded) do
                out[entry.id] = entry
            end
            return out
        end
        -- Partition into ~4*workers fine-grained batches for dynamic work stealing.
        local numBatches = math.min(total, workers * 4)
        local batchSize = math.ceil(total / numBatches)
        local batches = {}
        local idx = 1
        while idx <= total do
            local b = {}
            local last = math.min(total, idx + batchSize - 1)
            for j = idx, last do
                b[#b + 1] = discovered[j]
            end
            batches[#batches + 1] = b
            idx = last + 1
        end
        local mapped = gcpkg.sys.parallel_map(batches, "gcpkg.graph", "_load_port_batch", {
            jobs = workers,
            init_module = "gcpkg.graph",
            init_fn = "_init_worker",
            shared = { roots = roots or {}, plugin_files = bus.discovered_plugins() },
        })
        for _, res in ipairs(mapped) do
            if res.ok and type(res.value) == "table" then
                for _, entry in ipairs(res.value) do
                    if not out[entry.id] then
                        out[entry.id] = entry
                    end
                end
            elseif not res.ok then
                error("graph.ports worker failed: " .. tostring(res.err))
            end
        end
        return out
    end

    -- Pure-Lua fallback (if running against an older binary).
    local function walk(dir, rel)
        if rel ~= "" and not out[rel] and fs.isfile(util.join(dir, "build.lua")) then
            local fp = util.join(dir, "features.yaml")
            local hasFeat = fs.isfile(fp)
            local fspec = {}
            local fErr = nil
            if hasFeat then
                local okF, parsed = pcall(yaml.parse_file, fp)
                if okF and type(parsed) == "table" then fspec = parsed else fErr = tostring(parsed) end
            end
            local prevDir = _G.GCPKG_PORT_DIR
            local prevMeta = _G.GCPKG_PORT_META
            _G.GCPKG_PORT_DIR = dir
            _G.GCPKG_PORT_META = fspec
            local ok, spec = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
            _G.GCPKG_PORT_DIR = prevDir
            _G.GCPKG_PORT_META = prevMeta
            if ok and type(spec) == "table" then
                features.hydrate_spec(spec, fspec, rel)
                out[rel] = { dir = dir, spec = spec, fspec = fspec, fspec_error = fErr, has_features = hasFeat }
            else
                out[rel] = { dir = dir, error = tostring(spec), fspec = fspec, fspec_error = fErr, has_features = hasFeat }
            end
        end
        local entries = fs.listdir(dir)
        if not entries then return end
        for _, entry in ipairs(entries) do
            if entry:sub(1, 1) ~= "." and entry:sub(1, 1) ~= "_" then
                local child = util.join(dir, entry)
                if fs.isdir(child) and (not NON_PORT_SUBDIRS[entry] or fs.isfile(util.join(child, "build.lua"))) then
                    local childRel = rel ~= "" and (rel .. "/" .. entry) or entry
                    walk(child, childRel)
                end
            end
        end
    end
    for _, root in ipairs(roots or {}) do
        if fs.isdir(root) then
            walk(root, "")
        end
    end
    return out
end

local function append_unique_deps(dst, src)
    local seen = {}
    for _, d in ipairs(dst) do
        if type(d) == "string" then seen[d] = true end
    end
    for _, d in ipairs(src or {}) do
        if type(d) ~= "string" or not seen[d] then
            dst[#dst + 1] = d
            if type(d) == "string" then seen[d] = true end
        end
    end
end

-- Resolve effective dependencies split strictly into compile-time (`build`),
-- run-time (`runtime`), and full union (`all`).
--   * `dependencies` / feature `requires` -> BOTH build & runtime (backwards-compatible)
--   * `build_dependencies` / feature `build_requires` -> build ONLY
--   * `runtime_dependencies` / feature `runtime_requires` -> runtime ONLY
function M.deps_split(entry, requests, name, allOpts)
    local optionsMod = get_options_mod()
    local portName = name or (entry and entry.spec or {}).name
    local portOpts = (optionsMod and allOpts and portName) and optionsMod.for_port(allOpts, portName) or {}
    local buildOut, runtimeOut = {}, {}
    if portOpts.dependencies ~= nil then
        append_unique_deps(buildOut, portOpts.dependencies)
        append_unique_deps(runtimeOut, portOpts.dependencies)
    else
        local spec = (entry and entry.spec) or {}
        append_unique_deps(buildOut, spec.dependencies)
        append_unique_deps(runtimeOut, spec.dependencies)
        append_unique_deps(buildOut, spec.build_dependencies)
        append_unique_deps(runtimeOut, spec.runtime_dependencies)

        local fspec = entry and entry.fspec
        if fspec == nil and entry and fs.isfile(util.join(entry.dir, "features.yaml")) then
            local ok, parsed = pcall(yaml.parse_file, util.join(entry.dir, "features.yaml"))
            if ok and type(parsed) == "table" then
                fspec = parsed
                entry.fspec = parsed
            end
        end
        if type(fspec) == "table" then
            if type(fspec.dependencies) == "table" then
                append_unique_deps(buildOut, fspec.dependencies)
                append_unique_deps(runtimeOut, fspec.dependencies)
            end
            if type(fspec.build_dependencies) == "table" then
                append_unique_deps(buildOut, fspec.build_dependencies)
            end
            if type(fspec.runtime_dependencies) == "table" then
                append_unique_deps(runtimeOut, fspec.runtime_dependencies)
            end
            local localReq = util.deepcopy(requests or {})
            if optionsMod and portOpts.features then
                optionsMod.apply_features_to_requests(localReq, portName, portOpts.features)
            end
            local resolved, f = pcall(features.resolve, fspec,
                                      portName, localReq)
            if resolved then
                append_unique_deps(buildOut, f.requires)
                append_unique_deps(runtimeOut, f.requires)
                append_unique_deps(buildOut, f.build_requires)
                append_unique_deps(runtimeOut, f.runtime_requires)
            end
            if optionsMod then
                local okM, mopts = pcall(optionsMod.resolve_manifest, fspec, portName, portOpts)
                if okM and mopts then
                    append_unique_deps(buildOut, mopts.requires)
                    append_unique_deps(runtimeOut, mopts.requires)
                end
            end
        end
    end
    if portOpts.add_dependencies then
        for _, list in ipairs({ buildOut, runtimeOut }) do
            local have = {}
            for _, d in ipairs(list) do have[M.dep_name(d)] = true end
            for _, d in ipairs(portOpts.add_dependencies) do
                if not have[M.dep_name(d)] then
                    list[#list + 1] = d
                    have[M.dep_name(d)] = true
                end
            end
        end
    end
    if portOpts.remove_dependencies and #portOpts.remove_dependencies > 0 then
        local drop = {}
        for _, d in ipairs(portOpts.remove_dependencies) do drop[tostring(d)] = true end
        local function filter(list)
            local kept = {}
            for _, d in ipairs(list) do
                if not drop[M.dep_name(d)] then kept[#kept + 1] = d end
            end
            return kept
        end
        buildOut = filter(buildOut)
        runtimeOut = filter(runtimeOut)
    end
    local allOut = {}
    append_unique_deps(allOut, buildOut)
    append_unique_deps(allOut, runtimeOut)
    return { build = buildOut, runtime = runtimeOut, all = allOut }
end

-- build.lua dependencies + `requires:` of every currently enabled feature,
-- plus any project-level dependency overrides (`dependencies`, `add_dependencies`,
-- `remove_dependencies`). Returns the full union (build + runtime).
function M.deps(entry, requests, name, allOpts)
    return M.deps_split(entry, requests, name, allOpts).all
end

function M.build_deps(entry, requests, name, allOpts)
    return M.deps_split(entry, requests, name, allOpts).build
end

function M.runtime_deps(entry, requests, name, allOpts)
    return M.deps_split(entry, requests, name, allOpts).runtime
end

local function parse_inline_req(rawDep, aliases, ports)
    local s = type(rawDep) == "table" and tostring(rawDep.name or rawDep[1] or "") or tostring(rawDep or "")
    local base, feats = s:match("^([^%[]+)%[([^%]]+)%]$")
    local namePart = base or s
    namePart = namePart:match("^([^@]+)") or namePart
    local canon = M.resolve_name(namePart, ports, aliases)
    local list = {}
    if feats then
        for tok in feats:gmatch("[^,]+") do
            tok = util.trim(tok)
            if tok ~= "" then list[#list + 1] = tok end
        end
    end
    if type(rawDep) == "table" and type(rawDep.features) == "table" then
        for _, f in ipairs(rawDep.features) do
            local fs = util.trim(tostring(f))
            if fs ~= "" then list[#list + 1] = fs end
        end
    end
    return canon, (#list > 0 and list or nil)
end

local function merged_requests(baseReq, targetName, inlineFeats)
    if not inlineFeats then return baseReq end
    local copy = util.deepcopy(baseReq or {})
    for _, f in ipairs(inlineFeats) do
        local fs = tostring(f)
        if fs:sub(1, 1) == "-" then
            features.add_request(copy, "-" .. targetName .. ":" .. fs:sub(2))
        else
            features.add_request(copy, targetName .. ":" .. fs)
        end
    end
    return copy
end

-- DFS post-order: dependencies first ("bottom-up"), i.e. the exact order in
-- which gcpkg will build them.
function M.order(name, ports, requests, allOpts, roots)
    local aliases = roots and M.aliases(roots) or {}
    local order, seenVisit, emitted, stack, stackList, activeCount = {}, {}, {}, {}, {}, {}
    local function visit(rawN, req)
        local n, inline = parse_inline_req(rawN, aliases, ports)
        local effReq = merged_requests(req, n, inline)
        local visitKey = inline and (n .. "[" .. table.concat(inline, ",") .. "]") or n
        if seenVisit[visitKey] then
            return
        end
        if stack[visitKey] then
            error("dependency cycle: " .. table.concat(stackList, " -> ") .. " -> " .. visitKey)
        end
        stack[visitKey] = true
        activeCount[n] = (activeCount[n] or 0) + 1
        stackList[#stackList + 1] = visitKey
        local entry = ports[n]
        if entry and entry.spec then
            for _, dep in ipairs(M.deps(entry, effReq, n, allOpts)) do
                local d = M.resolve_name(M.dep_name(dep), ports, aliases)
                if not M.is_external(d) and ports[d] then
                    visit(dep, effReq)
                end
            end
        end
        stackList[#stackList] = nil
        stack[visitKey] = nil
        activeCount[n] = (activeCount[n] or 1) - 1
        seenVisit[visitKey] = true
        if activeCount[n] == 0 and not emitted[n] then
            emitted[n] = true
            order[#order + 1] = n
        end
    end
    visit(name, requests)
    return order
end

function M.layers(ports, requests, roots)
    local aliases = roots and M.aliases(roots) or {}
    local memo = {}
    local function layer(rawN, path, req)
        local n, inline = parse_inline_req(rawN, aliases, ports)
        local effReq = merged_requests(req, n, inline)
        local key = inline and (n .. "[" .. table.concat(inline, ",") .. "]") or n
        if memo[key] then
            return memo[key]
        end
        if path[key] then
            return 0
        end
        path[key] = true
        local entry = ports[n]
        local best = 0
        if entry and entry.spec then
            for _, dep in ipairs(M.deps(entry, effReq, n)) do
                local d = M.resolve_name(M.dep_name(dep), ports, aliases)
                if not M.is_external(d) and ports[d] then
                    best = math.max(best, layer(dep, path, effReq) + 1)
                end
            end
        end
        path[key] = nil
        memo[key] = best
        return best
    end
    local out = {}
    for _, name in ipairs(util.keys(ports)) do
        out[name] = layer(name, {}, requests)
    end
    return out
end

function M.validate(ports, requests, roots)
    local aliases = roots and M.aliases(roots) or {}
    local problems = {}
    for _, name in ipairs(util.keys(ports)) do
        local entry = ports[name]
        if entry.error then
            problems[#problems + 1] = name .. ": build.lua error: " .. entry.error
        elseif entry.spec and entry.spec.name and entry.spec.name ~= name then
            problems[#problems + 1] = name .. ": spec.name '" .. tostring(entry.spec.name) .. "' does not match tree path '" .. name .. "'"
        end
        local hasFeat = entry.has_features
        if hasFeat == nil then
            hasFeat = fs.isfile(util.join(entry.dir, "features.yaml"))
        end
        if not hasFeat then
            problems[#problems + 1] = name .. ": missing features.yaml"
        elseif entry.fspec_error then
            problems[#problems + 1] = name .. ": features.yaml parse error: " .. entry.fspec_error
        end
        for _, dep in ipairs(M.deps(entry, requests, name)) do
            local rawD = M.dep_name(dep)
            local d = M.resolve_name(rawD, ports, aliases)
            if not M.is_external(rawD) and not ports[d] then
                problems[#problems + 1] = name .. ": unknown dependency '" .. rawD .. "'"
            end
        end
    end
    for _, alias in ipairs(util.keys(aliases)) do
        local target = aliases[alias]
        if not ports[target] then
            problems[#problems + 1] = "aliases.yaml: alias '" .. alias .. "' points to unknown port '" .. target .. "'"
        end
    end
    return problems
end

return M
