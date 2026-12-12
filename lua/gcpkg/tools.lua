-- gcpkg.tools -- pure microkernel store-first tool resolver.
--
-- Contains ZERO hardcoded tool names or port-owner mappings. All tool-to-port
-- stems, executable aliases, core PATH tool ports, and doctor tool lists are
-- loaded declaratively from `<ports-root>/toolchains/tools.yaml`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}
local regCache = nil

local function effective_roots(roots)
    if type(roots) == "table" and #roots > 0 then return roots end
    local okPort, port = pcall(require, "gcpkg.port")
    if okPort and port and port.get_roots then
        local r = port.get_roots()
        if type(r) == "table" and #r > 0 then return r end
    end
    local share = gcpkg and gcpkg.sys and gcpkg.sys.share and gcpkg.sys.share() or nil
    if share and share ~= "" then
        local out = {}
        local cp = util.join(share, "core-ports")
        if fs.isdir(cp) then out[#out + 1] = cp end
        local p = util.join(share, "ports")
        if fs.isdir(p) then out[#out + 1] = p end
        if #out > 0 then return out end
    end
    return {}
end

function M.registry(roots)
    if regCache and not roots then return regCache end
    local merged = {
        tool_ports = {},
        bin_names = {},
        core_path_ports = {},
        doctor_tools = {},
    }
    local list = effective_roots(roots)
    for i = #list, 1, -1 do
        local p = util.join(list[i], "toolchains", "tools.yaml")
        if fs.isfile(p) then
            local ok, doc = pcall(yaml.parse_file, p)
            if ok and type(doc) == "table" then
                if type(doc.tool_ports) == "table" then
                    for k, v in pairs(doc.tool_ports) do
                        merged.tool_ports[tostring(k)] = util.deepcopy(v)
                    end
                end
                if type(doc.bin_names) == "table" then
                    for k, v in pairs(doc.bin_names) do
                        merged.bin_names[tostring(k)] = util.deepcopy(v)
                    end
                end
                if type(doc.core_path_ports) == "table" then
                    merged.core_path_ports = util.deepcopy(doc.core_path_ports)
                end
                if type(doc.doctor_tools) == "table" then
                    merged.doctor_tools = util.deepcopy(doc.doctor_tools)
                end
            end
        end
    end
    if not roots then regCache = merged end
    return merged
end

function M.reset()
    regCache = nil
end

function M.doctor_tools(roots)
    return util.deepcopy(M.registry(roots).doctor_tools or {})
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
                        if fs.isfile(cand .. ext) then
                            return cand .. ext, dirName
                        end
                    end
                end
            end
        end
    end
    return nil
end

function M.resolve(toolName, storeRoot)
    local storeBin, pkgKey = find_in_store(toolName, storeRoot)
    if storeBin then
        return storeBin, "store:" .. pkgKey
    end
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
                if fs.isdir(b) then
                    bindirs[#bindirs + 1] = b
                end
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
