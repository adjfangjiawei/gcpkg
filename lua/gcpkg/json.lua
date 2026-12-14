-- Fast RFC 8259 JSON & §9.4 canonical_encode_v1 codec delegating to native C++.
local sys = gcpkg.sys
local M = {}

M.null = sys.json_null

function M.empty_array(t)
    return sys.empty_array(t)
end

function M.as_array(t)
    return sys.empty_array(type(t) == "table" and t or nil)
end

function M.encode(value, pretty)
    return sys.json_encode(value, pretty == true)
end

function M.decode(text, preserveNull)
    return sys.json_decode(tostring(text or ""), preserveNull == true)
end

function M.canonical_encode_v1(value)
    return sys.canonical_encode_v1(value)
end

function M.canonical_hash_v1(domain, value)
    return sys.canonical_hash_v1(tostring(domain), value)
end

return M
