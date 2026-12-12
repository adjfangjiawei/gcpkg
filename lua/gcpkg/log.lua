local M = {}

local function emit(level, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring(select(i, ...))
    end
    gcpkg.sys.log(level, table.concat(parts, " "))
end

function M.info(...)
    emit("info", ...)
end

function M.step(...)
    emit("step", ...)
end

function M.warn(...)
    emit("warn", ...)
end

function M.error(...)
    emit("error", ...)
end

function M.debug(...)
    local v = gcpkg.sys.getenv("GCPKG_DEBUG")
    if v and v ~= "" and v ~= "0" and v ~= "false" then
        emit("debug", ...)
    end
end

return M
