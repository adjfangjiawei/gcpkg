-- gcpkg.tools -- Pure store-first tool resolver over declarative `tools.yaml`
-- owned by `core-ports/plugins/c-toolchain/` (ZERO hardcoded tool tables in Lua).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local bus = require("gcpkg.bus")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local M = { _baseCache = nil }

local function load_base()
    if M._baseCache then return M._baseCache end
    local path = util.join(PORT_DIR, "tools.yaml")
    local doc = fs.isfile(path) and yaml.parse_file(path) or {}
    M._baseCache = {
        tool_ports = type(doc.tool_ports) == "table" and doc.tool_ports or {},
        bin_names = type(doc.bin_names) == "table" and doc.bin_names or {},
        core_path_ports = type(doc.core_path_ports) == "table" and doc.core_path_ports or {},
        doctor_tools = type(doc.doctor_tools) == "table" and doc.doctor_tools or {},
    }
    return M._baseCache
end

function M.registry(roots)
    if roots then bus.activate_roots(roots) end
    local merged = util.deepcopy(load_base())
    for _, ext in ipairs(bus.collect("tool_registry") or {}) do
        if type(ext) == "table" then
            for k, v in pairs(ext.tool_ports or {}) do merged.tool_ports[tostring(k)] = util.deepcopy(v) end
            for k, v in pairs(ext.bin_names or {}) do merged.bin_names[tostring(k)] = util.deepcopy(v) end
            for _, p in ipairs(ext.core_path_ports or {}) do merged.core_path_ports[#merged.core_path_ports + 1] = p end
            for _, t in ipairs(ext.doctor_tools or {}) do merged.doctor_tools[#merged.doctor_tools + 1] = t end
        end
    end
    return merged
end

function M.reset()
    M._baseCache = nil
end

function M.doctor_tools(roots)
    return util.uniq(M.registry(roots).doctor_tools or {})
end

local function matches_port_key(dirName, portName)
    local esc = portName:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    if dirName:match("^" .. esc .. "%-") then return true end
    if dirName:match("__" .. esc .. "%-") then return true end
    if dirName:match("^" .. esc .. "__") then return true end
    if dirName:match("__" .. esc .. "__") then return true end
    return false
end

local function active_store_root(storeRoot)
    if storeRoot and storeRoot ~= "" then return storeRoot end
    local envRoot = gcpkg.sys.getenv("GCPKG_STORE")
    if envRoot and envRoot ~= "" then return envRoot end
    return nil
end

local function find_in_store(toolName, storeRoot)
    local root = active_store_root(storeRoot)
    if not root then return nil end
    local pkgDir = util.join(root, "pkg")
    if not fs.isdir(pkgDir) then return nil end

    local reg = M.registry()
    local portNames = reg.tool_ports[toolName] or { toolName }
    local entries = fs.listdir(pkgDir) or {}
    table.sort(entries, function(a, b) return a > b end)

    local suffixes = require("gcpkg.platform").field("exe_suffixes", {})
    local binNames = reg.bin_names[toolName] or { toolName }
    for _, portName in ipairs(portNames) do
        for _, dirName in ipairs(entries) do
            if matches_port_key(dirName, portName) then
                for _, binName in ipairs(binNames) do
                    local cand = util.join(pkgDir, dirName, "bin", binName)
                    if fs.isfile(cand) then return cand, dirName end
                    for _, ext in ipairs(suffixes) do
                        if fs.isfile(cand .. ext) then return cand .. ext, dirName end
                    end
                end
            end
        end
    end
    return nil
end

function M.resolve(toolName, storeRoot)
    local storeBin, pkgKey = find_in_store(toolName, storeRoot)
    if storeBin then return storeBin, "store:" .. pkgKey end
    return toolName, "host"
end

function M.env(storeRoot, baseEnv)
    local env = util.deepcopy(baseEnv or {})
    local root = active_store_root(storeRoot)
    if not root then return env end
    local pkgDir = util.join(root, "pkg")
    if not fs.isdir(pkgDir) then return env end

    local reg = M.registry()
    local entries = fs.listdir(pkgDir) or {}
    table.sort(entries, function(a, b) return a > b end)
    local bindirs = {}
    for _, portName in ipairs(reg.core_path_ports or {}) do
        for _, dirName in ipairs(entries) do
            if matches_port_key(dirName, portName) then
                local b = util.join(pkgDir, dirName, "bin")
                if fs.isdir(b) then bindirs[#bindirs + 1] = b end
            end
        end
    end
    if #bindirs > 0 then
        bindirs = util.uniq(bindirs)
        local sep = require("gcpkg.platform").field("list_sep", ":")
        local curPath = env.PATH or gcpkg.sys.getenv("PATH") or ""
        env.PATH = table.concat(bindirs, sep) .. (curPath ~= "" and (sep .. curPath) or "")
    end
    return env
end

return M
