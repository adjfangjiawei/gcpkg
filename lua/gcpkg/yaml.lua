local fs = require("gcpkg.fs")
local M = {}

function M.parse(text)
    local value = gcpkg.sys.yaml_parse(text)
    if value == nil then return {} end
    if type(value) ~= "table" then
        error("gcpkg.yaml: expected top-level mapping/sequence, got " .. type(value))
    end
    return value
end

function M.parse_file(path)
    if gcpkg.sys.yaml_parse_file then
        if not fs.isfile(path) then
            return nil
        end
        local value = gcpkg.sys.yaml_parse_file(path)
        if value == nil then return {} end
        if type(value) ~= "table" then
            error("gcpkg.yaml: expected top-level mapping/sequence in " .. tostring(path) .. ", got " .. type(value))
        end
        return value
    end
    local text = fs.read(path)
    if not text then
        return nil
    end
    return M.parse(text)
end

return M
