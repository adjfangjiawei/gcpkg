-- External `sha256sum` fallback hasher provider.
local fs = require("gcpkg.fs")
local exec = require("gcpkg.exec")

local M = { name = "sha256sum", priority = 10 }

function M.available()
    return fs.isfile("/usr/bin/sha256sum") or exec.have("sha256sum")
end

function M.sha256(path)
    local bin = fs.isfile("/usr/bin/sha256sum") and "/usr/bin/sha256sum" or "sha256sum"
    local out, code = exec.capture({ bin, path }, { toolchain = false })
    if code ~= 0 then return nil end
    return out:match("^(%x+)")
end

return M
