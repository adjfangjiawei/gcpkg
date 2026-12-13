-- External `unzip` archive extractor provider (`core-ports/toolchains/tar--gnu/unzip_provider.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = (type(FMETA.providers) == "table" and type(FMETA.providers.unzip) == "table") and FMETA.providers.unzip or {}

local M = {
    name = tostring(PMETA.name or "unzip"),
    priority = tonumber(PMETA.priority) or 100,
    extensions = PMETA.extensions or { ".zip" },
}

local function env_truthy(name)
    local v = gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv(name)
    return v ~= nil and v ~= "" and v ~= "0" and v ~= "false"
end

function M.effective_priority(opts)
    local _, src = tools.resolve("unzip", opts and opts.store_root)
    if env_truthy("GCPKG_USE_EXTERNAL_TAR") then return 120 end
    if src and src ~= "host" then return 100 end
    return 50
end

function M.available(opts)
    local bin, src = tools.resolve("unzip", opts and opts.store_root)
    if src and src ~= "host" then return true end
    return exec.have(bin)
end

function M.can_extract(archive)
    if util.endswith(tostring(archive or ""):lower(), ".zip") then return true end
    local ok, data = pcall(fs.read_head, archive, 4)
    if ok and type(data) == "string" and #data >= 4 then
        local b1, b2, b3, b4 = data:byte(1, 4)
        if b1 == 0x50 and b2 == 0x4b and b3 == 0x03 and b4 == 0x04 then return true end
    end
    return false
end

local function move_tree(src, dst)
    if fs.rename(src, dst) then return true end
    if fs.isdir(src) then
        fs.mkdirs(dst)
        for _, entry in ipairs(fs.listdir(src) or {}) do
            move_tree(util.join(src, entry), util.join(dst, entry))
        end
        fs.rm(src)
        return true
    end
    if fs.copy(src, dst) then
        fs.rm(src)
        return true
    end
    return false
end

function M.extract(archive, dest, strip, opts)
    opts = opts or {}
    local toolEnv = tools.env(opts.store_root)
    local unzipBin, unzipSrc = tools.resolve("unzip", opts.store_root)
    if opts.log then
        fs.append(opts.log, string.format("[gcpkg:tool] extract source=%s path=%s format=zip\n", unzipSrc, unzipBin))
    end
    local stripCount = strip == nil and 1 or math.floor(tonumber(strip) or 0)
    if stripCount > 0 then
        local tmp = dest .. ".zip-extract"
        fs.rm(tmp)
        fs.mkdirs(tmp)
        exec.run({ unzipBin, "-q", "-o", archive, "-d", tmp }, { log = opts.log, env = toolEnv, toolchain = false })
        local cur = tmp
        for _ = 1, stripCount do
            local entries = fs.listdir(cur) or {}
            if #entries == 1 and fs.isdir(util.join(cur, entries[1])) then
                cur = util.join(cur, entries[1])
            else
                break
            end
        end
        for _, entry in ipairs(fs.listdir(cur) or {}) do
            move_tree(util.join(cur, entry), util.join(dest, entry))
        end
        fs.rm(tmp)
    else
        exec.run({ unzipBin, "-q", "-o", archive, "-d", dest }, { log = opts.log, env = toolEnv, toolchain = false })
    end
    return true
end

return M
