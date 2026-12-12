-- Builtin C++ SHA-256 hasher provider wrapping `gcpkg.sys.builtin_sha256`.
local M = { name = "builtin-sha256", priority = 100 }

function M.available()
    local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
    return caps.sha256 == true and type(gcpkg.sys.builtin_sha256) == "function"
end

function M.sha256(path)
    return gcpkg.sys.builtin_sha256(path)
end

return M
