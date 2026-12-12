-- Fast JSON codec delegating to native C++ `gcpkg.sys.json_encode/decode`.
local M = {}

function M.encode(value, pretty)
    return gcpkg.sys.json_encode(value, pretty == true)
end

function M.decode(text)
    return gcpkg.sys.json_decode(tostring(text or ""))
end

return M
