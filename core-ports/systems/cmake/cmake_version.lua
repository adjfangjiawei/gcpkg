-- Detect the installed CMake version and provide compatibility settings for
-- upstream projects whose cmake_minimum_required() predates CMake 3.5.
-- CMake 4 removed compatibility with < 3.5; the same minimum can be supplied
-- externally as a cache entry or as an environment variable.
local exec = require("gcpkg.exec")
local M = {}
local cachedByPath = {}

function M.reset()
    cachedByPath = {}
end

function M.major(env)
    local pathKey = (type(env) == "table" and type(env.PATH) == "string") and env.PATH or (gcpkg.sys.getenv("PATH") or "")
    if cachedByPath[pathKey] ~= nil then
        return cachedByPath[pathKey]
    end
    local capOpts = { toolchain = false }
    if type(env) == "table" then capOpts.env = env end
    local ok, out, code = pcall(exec.capture, { "cmake", "--version" }, capOpts)
    local maj = 0
    if ok and code == 0 then
        maj = tonumber((out or ""):match("cmake version (%d+)") or "") or 0
    end
    cachedByPath[pathKey] = maj
    return maj
end

function M.policy_version(env)
    return M.major(env) >= 4 and "3.5" or nil
end

function M.policy_arg(env)
    local v = M.policy_version(env)
    return v and "-DCMAKE_POLICY_VERSION_MINIMUM=" .. v or nil
end

-- Respect an explicit value already supplied by the caller. The returned
-- table is safe to merge over an existing child-process environment.
function M.policy_env(base)
    local v = M.policy_version(base)
    if not v then
        return {}
    end
    local existing = base and base.CMAKE_POLICY_VERSION_MINIMUM or nil
    if existing and existing ~= "" then
        return {}
    end
    return { CMAKE_POLICY_VERSION_MINIMUM = v }
end

return M
