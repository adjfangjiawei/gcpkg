-- gcpkg.log -- Secret-redacting microkernel logger.
local M = {}
local jsonMode = false

function M.set_json_mode(enabled)
    jsonMode = (enabled == true)
end

local function redact(text)
    local ok, sandbox = pcall(require, "gcpkg.sandbox")
    if ok and sandbox and type(sandbox.redact_secrets) == "function" then
        return sandbox.redact_secrets(text)
    end
    return tostring(text or "")
end

local function emit(level, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring(select(i, ...))
    end
    local msg = redact(table.concat(parts, " "))
    if jsonMode then
        if gcpkg and gcpkg.sys and type(gcpkg.sys.stderr_write) == "function" then
            gcpkg.sys.stderr_write("[gcpkg:" .. tostring(level) .. "] " .. msg .. "\n")
        elseif io and io.stderr then
            io.stderr:write("[gcpkg:" .. tostring(level) .. "] " .. msg .. "\n")
            io.stderr:flush()
        end
    else
        if gcpkg and gcpkg.sys and type(gcpkg.sys.log) == "function" then
            gcpkg.sys.log(level, msg)
        elseif io and io.stderr then
            io.stderr:write("[gcpkg:" .. tostring(level) .. "] " .. msg .. "\n")
            io.stderr:flush()
        end
    end
end

function M.info(...)  emit("info", ...) end
function M.step(...)  emit("step", ...) end
function M.warn(...)  emit("warn", ...) end
function M.error(...) emit("error", ...) end

function M.debug(...)
    local v = gcpkg.sys.getenv("GCPKG_DEBUG")
    if v and v ~= "" and v ~= "0" and v ~= "false" then
        emit("debug", ...)
    end
end

return M
