-- External `tar` archive extractor provider (`core-ports/toolchains/tar--gnu/provider.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = (type(FMETA.providers) == "table" and type(FMETA.providers.tar) == "table") and FMETA.providers.tar or {}

local M = {
    name = tostring(PMETA.name or "tar"),
    priority = tonumber(PMETA.priority) or 100,
    extensions = PMETA.extensions or {},
    magic_bytes = PMETA.magic_bytes or {},
}

local function matches_magic(archive, magicList)
    if type(magicList) ~= "table" or #magicList == 0 then return false end
    local ok, data = pcall(fs.read_head, archive, 8)
    if not ok or type(data) ~= "string" or #data == 0 then return false end
    for _, seq in ipairs(magicList) do
        if type(seq) == "table" and #seq > 0 and #data >= #seq then
            local matched = true
            for i = 1, #seq do
                if data:byte(i) ~= tonumber(seq[i]) then matched = false; break end
            end
            if matched then return true end
        end
    end
    return false
end

local function env_truthy(name)
    local v = gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv(name)
    return v ~= nil and v ~= "" and v ~= "0" and v ~= "false"
end

function M.effective_priority(opts)
    local _, src = tools.resolve("tar", opts and opts.store_root)
    if env_truthy("GCPKG_USE_EXTERNAL_TAR") then return 120 end
    if src and src ~= "host" then return 100 end
    return 50
end

function M.available(opts)
    local bin, src = tools.resolve("tar", opts and opts.store_root)
    if src and src ~= "host" then return true end
    return exec.have(bin)
end

function M.can_extract(archive)
    local p = tostring(archive or ""):lower()
    for _, ext in ipairs(M.extensions) do
        if util.endswith(p, ext) then return true end
    end
    return matches_magic(archive, M.magic_bytes)
end

function M.extract(archive, dest, strip, opts)
    opts = opts or {}
    local toolEnv = tools.env(opts.store_root)
    local tarBin, tarSrc = tools.resolve("tar", opts.store_root)
    if opts.log then
        fs.append(opts.log, string.format("[gcpkg:tool] extract source=%s path=%s format=tar\n", tarSrc, tarBin))
    end
    local verOut, verCode = exec.capture({ tarBin, "--version" }, { env = toolEnv, toolchain = false })
    local isGnuTar = (verCode == 0 and tostring(verOut):find("GNU tar", 1, true) ~= nil)
    local tarArgs = {
        tarBin, "-xf", archive, "-C", dest,
        "--strip-components=" .. tostring(strip == nil and 1 or math.floor(tonumber(strip) or 0)),
        "-m", "--no-same-owner", "--no-same-permissions",
    }
    if isGnuTar then
        for _, flag in ipairs(PMETA.gnu_args or {}) do tarArgs[#tarArgs + 1] = tostring(flag) end
    end
    if opts.extract_paths and #opts.extract_paths > 0 then
        if isGnuTar then tarArgs[#tarArgs + 1] = "--wildcards" end
        for _, pat in ipairs(opts.extract_paths) do
            tarArgs[#tarArgs + 1] = pat
        end
    end
    exec.run(tarArgs, { log = opts.log, env = toolEnv, toolchain = false })
    return true
end

return M
