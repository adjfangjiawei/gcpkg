-- Port registry inspection + bottom-up dependency ordering.
-- Feature requests can add dependencies (`requires:` in features.yaml), so the
-- graph is computed from *effective* dependencies, not just build.lua's static
-- `dependencies` list. port.install() uses the same rule.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local features = require("gcpkg.features")
local optionsMod = require("gcpkg.options")
local M = {}

function M.dep_name(dep)
    if type(dep) == "table" then
        return tostring(dep.name or dep[1]):gsub("%[.*%]$", ""):gsub("@.*$", "")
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
}

-- name -> {dir, spec}; first root wins (so a user registry can override).
-- Supports both 1-level (`ports/<name>/`) and 2-level ecosystem family
-- directories (`ports/<family>/<name>/`).
function M.ports(roots)
    local out = {}
    local function register(entry, dir)
        if not out[entry] and fs.isfile(util.join(dir, "build.lua")) then
            local ok, spec = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
            if ok and type(spec) == "table" then
                out[entry] = { dir = dir, spec = spec }
            else
                out[entry] = { dir = dir, error = tostring(spec) }
            end
        end
    end
    for _, root in ipairs(roots or {}) do
        if fs.isdir(root) then
            for _, entry in ipairs(fs.listdir(root)) do
                if entry:sub(1, 1) ~= "." and entry:sub(1, 1) ~= "_" then
                    local dir = util.join(root, entry)
                    register(entry, dir)
                    if fs.isdir(dir) and not NON_PORT_SUBDIRS[entry] then
                        for _, sub in ipairs(fs.listdir(dir) or {}) do
                            if sub:sub(1, 1) ~= "." and sub:sub(1, 1) ~= "_" and not NON_PORT_SUBDIRS[sub] then
                                register(sub, util.join(dir, sub))
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

-- build.lua dependencies + `requires:` of every currently enabled feature,
-- plus any project-level dependency overrides (`dependencies`, `add_dependencies`,
-- `remove_dependencies`).
function M.deps(entry, requests, name, allOpts)
    local portName = name or (entry and entry.spec or {}).name
    local portOpts = allOpts and portName and optionsMod.for_port(allOpts, portName) or {}
    local out
    if portOpts.dependencies ~= nil then
        out = util.deepcopy(portOpts.dependencies)
    else
        out = util.deepcopy((entry and entry.spec or {}).dependencies or {})
        if entry and fs.isfile(util.join(entry.dir, "features.yaml")) then
            local ok, fspec = pcall(yaml.parse_file, util.join(entry.dir, "features.yaml"))
            if ok and type(fspec) == "table" then
                local localReq = util.deepcopy(requests or {})
                if portOpts.features then
                    optionsMod.apply_features_to_requests(localReq, portName, portOpts.features)
                end
                local resolved, f = pcall(features.resolve, fspec.features or fspec,
                                          portName, localReq)
                if resolved then
                    for _, r in ipairs(f.requires or {}) do
                        out[#out + 1] = r
                    end
                end
                local okM, mopts = pcall(optionsMod.resolve_manifest, fspec, portName, portOpts)
                if okM and mopts then
                    for _, r in ipairs(mopts.requires or {}) do
                        out[#out + 1] = r
                    end
                end
            end
        end
    end
    if portOpts.add_dependencies then
        local have = {}
        for _, d in ipairs(out) do have[M.dep_name(d)] = true end
        for _, d in ipairs(portOpts.add_dependencies) do
            if not have[M.dep_name(d)] then
                out[#out + 1] = d
                have[M.dep_name(d)] = true
            end
        end
    end
    if portOpts.remove_dependencies and #portOpts.remove_dependencies > 0 then
        local drop = {}
        for _, d in ipairs(portOpts.remove_dependencies) do drop[tostring(d)] = true end
        local kept = {}
        for _, d in ipairs(out) do
            if not drop[M.dep_name(d)] then kept[#kept + 1] = d end
        end
        out = kept
    end
    return out
end

-- DFS post-order: dependencies first ("bottom-up"), i.e. the exact order in
-- which gcpkg will build them.
function M.order(name, ports, requests, allOpts)
    local order, seen, stack = {}, {}, {}
    local function visit(n)
        if seen[n] then
            return
        end
        if stack[n] then
            error("dependency cycle: " .. table.concat(util.keys(stack), " -> ") .. " -> " .. n)
        end
        stack[n] = true
        local entry = ports[n]
        if entry and entry.spec then
            for _, dep in ipairs(M.deps(entry, requests, n, allOpts)) do
                local d = M.dep_name(dep)
                if not M.is_external(d) and ports[d] then
                    visit(d)
                end
            end
        end
        stack[n] = nil
        seen[n] = true
        order[#order + 1] = n
    end
    visit(name)
    return order
end

function M.layers(ports, requests)
    local memo = {}
    local function layer(n, path)
        if memo[n] then
            return memo[n]
        end
        if path[n] then
            return 0
        end
        path[n] = true
        local entry = ports[n]
        local best = 0
        if entry and entry.spec then
            for _, dep in ipairs(M.deps(entry, requests, n)) do
                local d = M.dep_name(dep)
                if not M.is_external(d) and ports[d] then
                    best = math.max(best, layer(d, path) + 1)
                end
            end
        end
        path[n] = nil
        memo[n] = best
        return best
    end
    local out = {}
    for name in pairs(ports) do
        out[name] = layer(name, {})
    end
    return out
end

function M.validate(ports, requests)
    local problems = {}
    for name, entry in pairs(ports) do
        if entry.error then
            problems[#problems + 1] = name .. ": build.lua error: " .. entry.error
        end
        if not fs.isfile(util.join(entry.dir, "features.yaml")) then
            problems[#problems + 1] = name .. ": missing features.yaml"
        end
        for _, dep in ipairs(M.deps(entry, requests, name)) do
            local d = M.dep_name(dep)
            if not M.is_external(d) and not ports[d] then
                problems[#problems + 1] = name .. ": unknown dependency '" .. d .. "'"
            end
        end
    end
    return problems
end

return M
