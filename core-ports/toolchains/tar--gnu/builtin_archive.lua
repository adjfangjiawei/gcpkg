-- Builtin C++ libarchive extractor provider wrapping `gcpkg.sys.builtin_extract`.
-- Registered as an ordinary interchangeable provider (priority 80).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = (type(FMETA.providers) == "table" and type(FMETA.providers.builtin_archive) == "table") and FMETA.providers.builtin_archive or {}

local M = {
    name = tostring(PMETA.name or "builtin-archive"),
    priority = tonumber(PMETA.priority) or 80,
    extensions = PMETA.extensions or {},
}

function M.available()
    local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
    return caps.archive == true and type(gcpkg.sys.builtin_extract) == "function"
end

function M.can_extract(archive)
    local p = tostring(archive or ""):lower()
    for _, ext in ipairs(M.extensions) do
        if util.endswith(p, ext) then return true end
    end
    -- Also sniff zip magic if extension was stripped
    local ok, data = pcall(fs.read_head, archive, 4)
    if ok and type(data) == "string" and #data >= 4 then
        local b1, b2, b3, b4 = data:byte(1, 4)
        if b1 == 0x50 and b2 == 0x4b and b3 == 0x03 and b4 == 0x04 then return true end
    end
    return false
end

function M.extract(archive, dest, strip, opts)
    opts = opts or {}
    local stripCount = strip == nil and 1 or math.floor(tonumber(strip) or 0)
    if opts.log then
        fs.append(opts.log, string.format(
            "[gcpkg:tool] extract source=builtin:archive path=%s archive=%s dest=%s strip=%d\n",
            gcpkg.exe or "gcpkg", archive, dest, stripCount))
    end
    local ok, countOrErr = gcpkg.sys.builtin_extract(archive, dest, stripCount, opts.extract_paths)
    if ok then
        return true
    end
    local errMsg = tostring(countOrErr or "")
    -- Never fall back to external extractors on security rejections!
    if errMsg:match("^unsafe archive") then
        fs.rm(dest)
        error("extract blocked (" .. errMsg .. "): " .. archive)
    end
    fs.rm(dest)
    fs.mkdirs(dest)
    return false, errMsg
end

return M
