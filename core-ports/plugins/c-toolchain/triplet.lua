-- Generic microkernel plugin loader & dispatcher for target triplets.
--
-- Microkernel boundary: `lua/gcpkg/` contains ZERO platform/OS/compiler/
-- build-tool specifics. Every triplet is an independent plugin port under
-- `core-ports/triplets/<name>/` (`triplet.lua` + `features.yaml` + `build.lua`).
-- Any plugin-defined adapter method (e.g. `cmake_defines`, `autotools_args`,
-- or custom tool adapters) is forwarded dynamically via `__index` / `M.call`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")

local M = {}

local _portDir = _G.GCPKG_PORT_DIR
local _pmeta = nil
local function pmeta()
    if _pmeta then return _pmeta end
    if _portDir then
        local fp = util.join(_portDir, "features.yaml")
        if fs.isfile(fp) then
            local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
            if ok and type(parsed) == "table" and type(parsed.plugin) == "table" then
                _pmeta = parsed.plugin
                return _pmeta
            end
        end
    end
    _pmeta = {}
    return _pmeta
end

local cache = {}
local pluginCache = {}
local currentName = nil
local cliName = nil

local function resolve_roots(roots)
    local ok, portMod = pcall(require, "gcpkg.port")
    local list = nil
    if type(roots) == "table" and #roots > 0 then
        list = roots
    elseif ok and portMod then
        local r = portMod.get_roots and portMod.get_roots() or nil
        if type(r) == "table" and #r > 0 then list = r
        elseif portMod.default_roots then list = portMod.default_roots() end
    end
    if ok and portMod and portMod.expand_roots then
        return portMod.expand_roots(list or {})
    end
    return list or {}
end

local function sha256Str(s)
    if gcpkg.sys.sha256_str then
        local h = gcpkg.sys.sha256_str(tostring(s or ""))
        if h and h ~= "" then return h end
    end
    return require("gcpkg.options").short_hash(tostring(s or ""))
end

function M.scalar(v)
    if v == nil then return "" end
    if type(v) == "boolean" then return v and "1" or "" end
    if type(v) == "number" then
        if v == math.floor(v) then return tostring(math.floor(v)) end
        return tostring(v)
    end
    return tostring(v)
end

function M.dir()
    return util.join(require("gcpkg.paths").state_root(), "triplets")
end

function M.file(name)
    return util.join(M.dir(), name .. ".yaml")
end

function M.global_spec(name)
    local y = require("gcpkg.config").read() or {}
    local t = type(y.triplets) == "table" and y.triplets or {}
    local s = t[name]
    return type(s) == "table" and s or {}
end

function M.file_spec(name)
    local p = M.file(name)
    if fs.isfile(p) then return yaml.parse_file(p) or {} end
    return {}
end

function M.load(name, roots)
    local searchRoots = resolve_roots(roots)
    local cacheKey = tostring(name) .. "|" .. table.concat(searchRoots, "|")
    if pluginCache[cacheKey] then return pluginCache[cacheKey] end

    local function tryLoad(tName)
        for _, root in ipairs(searchRoots) do
            local dir = util.join(root, "triplets", tName)
            local entry = util.join(dir, "triplet.lua")
            if fs.isfile(entry) then
                local prevDir = _G.GCPKG_PORT_DIR
                _G.GCPKG_PORT_DIR = dir
                local ok, mod = pcall(gcpkg.sys.loadchunk, entry)
                _G.GCPKG_PORT_DIR = prevDir
                if not ok then error(mod) end
                assert(type(mod) == "table", "triplet plugin must return a table: " .. entry)
                return mod
            end
        end
        return nil
    end

    local plugin = tryLoad(name)
    if not plugin then
        -- Allow user-created YAML override triplets (`<state>/triplets/<name>.yaml` or
        -- `config.yaml` `triplets.<name>`) to inherit the `native` plugin, but NEVER
        -- silently swallow a misspelled/non-existent `--triplet=...` name.
        local hasOverride = (name == "native") or fs.isfile(M.file(name)) or next(M.global_spec(name)) ~= nil
        if hasOverride then
            plugin = tryLoad("native")
        end
    end
    if not plugin then
        error("triplet plugin '" .. tostring(name) ..
              "' not found under triplets/ in roots: " .. table.concat(searchRoots, ", "))
    end
    pluginCache[cacheKey] = plugin
    return plugin
end

function M.active(opts)
    local req = opts and opts.triplet
    if type(req) == "string" and req ~= "" then return req end
    if type(cliName) == "string" and cliName ~= "" then return cliName end
    if type(currentName) == "string" and currentName ~= "" then return currentName end
    local y = require("gcpkg.config").read() or {}
    if type(y.triplet) == "string" and y.triplet ~= "" then return y.triplet end
    return "native"
end

function M.is_cli_selected()
    return type(cliName) == "string" and cliName ~= ""
end

function M.set_cli(name)
    cliName = name
    currentName = nil
    cache = {}
end

local function merge_spec_tables(base, over)
    if type(over) ~= "table" then return base end
    local nested = {}
    for _, k in ipairs(pmeta().triplet_nested_keys or { "target", "abi", "compiler", "facts" }) do
        nested[k] = true
    end
    for k, v in pairs(over) do
        if nested[k] and type(v) == "table" and type(base[k]) == "table" then
            base[k] = util.merge(base[k], util.deepcopy(v))
        else
            base[k] = util.deepcopy(v)
        end
    end
    return base
end

function M.spec(name, roots)
    local plugin = M.load(name, roots)
    local base = {
        name = name,
        description = plugin.description,
        target = util.deepcopy(plugin.target or {}),
        abi = util.deepcopy(plugin.abi or {}),
        compiler = util.deepcopy(plugin.compiler or {}),
        facts = util.deepcopy(plugin.facts or {}),
    }
    merge_spec_tables(base, M.file_spec(name))
    merge_spec_tables(base, M.global_spec(name))
    base.name = name
    return base
end

function M.preset(name, roots)
    name = name or M.active()
    local plugin = M.load(name, roots)
    local spec = M.spec(name, roots)
    if type(plugin.preset) == "function" then
        return plugin.preset(spec)
    end
    return { name = name }
end

function M.list(roots)
    local searchRoots = resolve_roots(roots)
    local names = {}
    for _, root in ipairs(searchRoots) do
        local tdir = util.join(root, "triplets")
        if fs.isdir(tdir) then
            for _, entry in ipairs(fs.listdir(tdir) or {}) do
                if entry:sub(1, 1) ~= "." and entry:sub(1, 1) ~= "_" then
                    local sub = util.join(tdir, entry)
                    if fs.isdir(sub) and fs.isfile(util.join(sub, "triplet.lua")) then
                        names[#names + 1] = entry
                    end
                end
            end
        end
    end
    if fs.isdir(M.dir()) then
        for _, f in ipairs(fs.listdir(M.dir()) or {}) do
            local n = tostring(f):match("^(.*)%.yaml$")
            if n and n ~= "" and not n:match("%.facts$") then
                names[#names + 1] = n
            end
        end
    end
    local y = require("gcpkg.config").read() or {}
    if type(y.triplets) == "table" then
        for k in pairs(y.triplets) do names[#names + 1] = k end
    end
    names = util.uniq(names)
    table.sort(names)
    return names
end

function M.fingerprint(opts)
    local name = M.active(opts)
    local fileSpec, globalSpec = M.file_spec(name), M.global_spec(name)
    local payload = name .. "|" ..
                    json.encode(fileSpec) .. "|" ..
                    json.encode(globalSpec)
    return sha256Str(payload):sub(1, 12)
end

function M.ensure(opts)
    opts = opts or {}
    local name = M.active(opts)
    local tc = require("gcpkg.toolchain")
    local memKey = name .. "|" .. tc.fingerprint("cxx")
    if not opts.force_probe and cache[memKey] then
        currentName = name
        return cache[memKey]
    end
    local plugin = M.load(name, opts.roots)
    local spec = M.spec(name, opts.roots)
    local f = plugin.probe(spec, opts)
    if type(plugin.apply_overrides) == "function" then
        plugin.apply_overrides(f, plugin.facts)
        plugin.apply_overrides(f, M.file_spec(name).facts)
        plugin.apply_overrides(f, M.global_spec(name).facts)
    end
    if type(plugin.write_facts) == "function" then
        plugin.write_facts(M.dir(), name, f)
    end
    cache[memKey] = f
    currentName = name
    local log = require("gcpkg.log")
    log.info("  triplet " .. name .. ": " .. (f.cross_static_probe and "static cross probe" or "one gcpkg probe")
             .. " (" .. tostring(f.byte_order) .. "-endian, " .. tostring(f.pointer_size)
             .. "-byte pointers, " .. tostring(f.os) .. "/" .. tostring(f.arch)
             .. ", cc=" .. tostring(f.compiler) .. ")")
    return f
end

function M.facts(opts)
    local name = M.active(opts)
    local memKey = name .. "|" .. require("gcpkg.toolchain").fingerprint("cxx")
    if cache[memKey] then return cache[memKey] end
    return M.ensure(opts)
end

function M.kernel_at_least(major, minor, opts)
    minor = minor or 0
    local f = M.facts(opts)
    local rel = tostring(f.kernel_release or "")
    local ma, mi = rel:match("^(%d+)%.(%d+)")
    ma, mi = tonumber(ma), tonumber(mi)
    if not ma then return false end
    if ma ~= major then return ma > major end
    return mi >= minor
end

function M.set_active(name)
    local config = require("gcpkg.config")
    local p = config.path()
    assert(p and p ~= "", "gcpkg: config path unavailable")
    local out = {}
    for _, l in ipairs(fs.isfile(p) and fs.lines(p) or {}) do
        if not l:match("^triplet%s*:") then out[#out + 1] = l end
    end
    out[#out + 1] = "triplet: " .. tostring(name)
    fs.write(p, table.concat(out, "\n") .. "\n")
    cache = {}
    currentName = name
end

function M.create(name)
    fs.mkdirs(M.dir())
    local p = M.file(name)
    if fs.isfile(p) then error("triplet already exists: " .. p) end
    local tmpl = pmeta().triplet_template_lines or {
        "schema: 1",
        "name: {name}",
        "description: User triplet override (or create core-ports/triplets/{name}/ for a full plugin)",
        "facts: {}",
    }
    local lines = {}
    for _, line in ipairs(tmpl) do
        lines[#lines + 1] = tostring(line):gsub("{name}", tostring(name))
    end
    lines[#lines + 1] = ""
    fs.write(p, table.concat(lines, "\n"))
    return p
end

function M.describe(name)
    name = name or M.active()
    local f = M.facts({ triplet = name })
    local l = {
        "triplet: " .. name,
        "  compiler      : " .. tostring(f.compiler or ""),
        "  os / arch     : " .. tostring(f.os) .. " / " .. tostring(f.arch),
        "  compiler_id   : " .. tostring(f.compiler_id),
        "  cxx_standard  : " .. tostring(f.cxx_standard) ..
            " (C++17=" .. tostring(f.cxx17_capable) ..
            ", C++20=" .. tostring(f.cxx20_capable) .. ")",
        "  byte_order    : " .. M.scalar(f.byte_order),
        "  pointer_size  : " .. M.scalar(f.pointer_size),
        "  facts file    : " .. util.join(M.dir(), name .. ".facts.yaml"),
    }
    return table.concat(l, "\n")
end

function M.sanitize_host_path(rawPath, keepRoot)
    local name = M.active()
    local plugin = M.load(name)
    if type(plugin.sanitize_host_path) == "function" then
        return plugin.sanitize_host_path(rawPath, keepRoot)
    end
    local plat = require("gcpkg.platform")
    return plat.call("sanitize_host_path", rawPath, keepRoot) or rawPath
end

-- Generic dynamic dispatch to any plugin-implemented adapter method
-- (build-tool / platform adapters live purely in `core-ports/triplets/<name>/triplet.lua`).
function M.call(method, opts)
    local name = M.active(opts)
    local plugin = M.load(name, opts and opts.roots)
    local fn = plugin[method]
    if type(fn) ~= "function" then
        error("triplet plugin '" .. name .. "' does not implement '" .. tostring(method) .. "'")
    end
    return fn(M.facts(opts), opts)
end

return setmetatable(M, {
    __index = function(_, method)
        return function(opts)
            return M.call(method, opts)
        end
    end,
})
