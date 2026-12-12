-- External `patch` source-patcher capability provider (`core-ports/toolchains/patch--gnu/provider.lua`).
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")

local M = { name = "patch", priority = 100 }

function M.available(opts)
    local bin, src = tools.resolve("patch", opts and opts.store_root)
    if src and src ~= "host" then return true end
    return exec.have(bin)
end

function M.apply(srcDir, patchPath, opts)
    opts = opts or {}
    local patchBin = tools.resolve("patch", opts.store_root)
    local patchEnv = tools.env(opts.store_root)
    local rc = exec.run({ patchBin, "-p1", "--forward", "--batch", "-i", patchPath },
                        { cwd = srcDir, env = patchEnv, log = opts.log, check = false, toolchain = false })
    if rc ~= 0 then
        error("failed to apply patch " .. tostring(patchPath) .. " in " .. tostring(srcDir))
    end
    return true
end

return M
