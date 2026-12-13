-- External `patch` source-patcher capability provider (`core-ports/toolchains/patch--gnu/provider.lua`).
-- Pure behavior over sibling `features.yaml` (`provider:`).
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = type(FMETA.provider) == "table" and FMETA.provider or {}

local M = {
    name = tostring(PMETA.name or "patch"),
    priority = tonumber(PMETA.priority) or 100,
}

function M.available(opts)
    local bin, src = tools.resolve("patch", opts and opts.store_root)
    if src and src ~= "host" then return true end
    return exec.have(bin)
end

function M.apply(srcDir, patchPath, opts)
    opts = opts or {}
    local patchBin = tools.resolve("patch", opts.store_root)
    local patchEnv = tools.env(opts.store_root)
    local cmd = { patchBin }
    for _, a in ipairs(PMETA.default_args or { "-p1", "--forward", "--batch" }) do
        cmd[#cmd + 1] = tostring(a)
    end
    cmd[#cmd + 1] = "-i"
    cmd[#cmd + 1] = patchPath
    local rc = exec.run(cmd, { cwd = srcDir, env = patchEnv, log = opts.log, check = false, toolchain = false })
    if rc ~= 0 then
        error("failed to apply patch " .. tostring(patchPath) .. " in " .. tostring(srcDir))
    end
    return true
end

return M
