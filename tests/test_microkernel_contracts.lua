-- tests/test_microkernel_contracts.lua
-- Executable contract tests for Cycle 2 microkernel invariants (AC-002 ~ AC-022, AC-099):
--   1. Sealed `_ENV` sandbox isolation & `require("gcpkg.features")` pure exports
--   2. `features.lua` schema:2 validation (`E_LUA_API_INCOMPATIBLE`, legacy rejection, multi-node sibling output cycle DFS, 3-valued `eval_when_3val`)
--   3. `version.lua` natural & semver boundary cases
--   4. `sandbox.lua` permission lattice monotonicity, isolation/resource bounds, `verify_trusted_mechanism` explicit anchor & nil-digest rejection, secret redaction
--   5. `bus.lua` `VisibilityClosure ⊆ InstallationClosure` isolation & map-keyed `ImmutableOutputRef` anti-conflict check
--   6. `util.canonical_encode_v1` exact wire encoding matching all 5 frozen §9.4 test vectors

local scriptPath = debug.getinfo(1, "S").source:sub(2)
local repoRoot = scriptPath:match("^(.*)/tests/[^/]+$") or "."
package.path = repoRoot .. "/lua/?.lua;" .. repoRoot .. "/lua/?/init.lua;" .. package.path

local pass, fail = 0, 0
local function check(name, cond, detail)
    if cond then
        pass = pass + 1
    else
        fail = fail + 1
        io.stderr:write("FAIL: " .. name .. (detail and (" :: " .. tostring(detail)) or "") .. "\n")
    end
end

-- Provide a minimal mock `gcpkg.sys` when invoked under standalone `lua5.4` (no C++ binary).
local function mk_tmp_dir(tag)
    local p = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/mk-tests/mk_test_" .. tag .. "_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
    os.execute("mkdir -p '" .. p .. "'")
    return p
end

if not _G.gcpkg then
    local lfs_ok = false
    local function sh_ok(cmd)
        local ok, _, code = os.execute(cmd)
        return ok == true or code == 0
    end
    local NULL_SENTINEL = setmetatable({}, { __tostring = function() return "null" end })
    local ARRAY_MT = { __gcpkg_array = true }
    local function pure_canonical_encode_v1(v)
        if v == nil or v == NULL_SENTINEL then return "N;" end
        local tv = type(v)
        if tv == "boolean" then return v and "B1;" or "B0;" end
        if tv == "number" then
            if math.type and math.type(v) == "integer" then
                return "I" .. string.format("%d", v) .. ";"
            end
            if v ~= v or v == math.huge or v == -math.huge then error("NaN/Inf forbidden") end
            if v == 0.0 then v = 0.0 end
            local packed = string.pack(">d", v)
            local hex = packed:gsub(".", function(c) return string.format("%02x", string.byte(c)) end)
            return "F" .. hex .. ";"
        end
        if tv == "string" then
            return "S" .. tostring(#v) .. ":" .. v .. ";"
        end
        if tv == "table" then
            local mt = getmetatable(v)
            local isArr = (mt == ARRAY_MT)
            if not isArr then
                local n = 0
                local maxI = 0
                local allInt = true
                for k, _ in pairs(v) do
                    if type(k) == "number" and math.type(k) == "integer" and k >= 1 then
                        n = n + 1
                        if k > maxI then maxI = k end
                    else
                        allInt = false; break
                    end
                end
                isArr = allInt and n > 0 and n == maxI
            end
            if isArr then
                local parts = {}
                local len = #v
                for i = 1, len do parts[#parts + 1] = pure_canonical_encode_v1(v[i]) end
                return "A" .. tostring(len) .. "[" .. table.concat(parts) .. "]"
            else
                local ks = {}
                for k, _ in pairs(v) do ks[#ks + 1] = tostring(k) end
                table.sort(ks)
                local parts = {}
                for _, k in ipairs(ks) do
                    parts[#parts + 1] = pure_canonical_encode_v1(k) .. pure_canonical_encode_v1(v[k])
                end
                return "M" .. tostring(#ks) .. "{" .. table.concat(parts) .. "}"
            end
        end
        error("unsupported type: " .. tv)
    end
    local function sha256_str_fn(s)
        local tmp = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/mk-tests/sha_" .. tostring(math.random(100000, 999999))
        local f = assert(io.open(tmp, "wb")); f:write(s); f:close()
        local h = assert(io.popen("sha256sum '" .. tmp .. "'"))
        local line = h:read("*l") or ""
        h:close()
        os.remove(tmp)
        return line:match("^([0-9a-f]+)")
    end
    local function pure_json_encode(v)
        local tv = type(v)
        if v == nil or v == NULL_SENTINEL then return "null" end
        if tv == "boolean" then return v and "true" or "false" end
        if tv == "number" then return tostring(v) end
        if tv == "string" then
            return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t') .. '"'
        end
        if tv == "table" then
            local mt = getmetatable(v)
            local isArr = (mt == ARRAY_MT)
            if not isArr then
                local n, maxI, allInt = 0, 0, true
                for k in pairs(v) do
                    if type(k) == "number" and math.type(k) == "integer" and k >= 1 then
                        n = n + 1; if k > maxI then maxI = k end
                    else allInt = false; break end
                end
                isArr = allInt and n > 0 and n == maxI
            end
            if isArr then
                local parts = {}
                for i = 1, #v do parts[#parts + 1] = pure_json_encode(v[i]) end
                return "[" .. table.concat(parts, ",") .. "]"
            else
                local ks = {}
                for k in pairs(v) do ks[#ks + 1] = tostring(k) end
                table.sort(ks)
                local parts = {}
                for _, k in ipairs(ks) do
                    parts[#parts + 1] = pure_json_encode(k) .. ":" .. pure_json_encode(v[k])
                end
                return "{" .. table.concat(parts, ",") .. "}"
            end
        end
        return "null"
    end
    local function pure_json_decode(s)
        local pos = 1
        local function skip() while pos <= #s and s:sub(pos, pos):match("%s") do pos = pos + 1 end end
        local parse_val
        local function parse_str()
            pos = pos + 1
            local out = {}
            while pos <= #s do
                local c = s:sub(pos, pos)
                if c == '"' then pos = pos + 1; return table.concat(out) end
                if c == '\\' then
                    pos = pos + 1
                    local e = s:sub(pos, pos)
                    if e == 'n' then out[#out + 1] = '\n'
                    elseif e == 'r' then out[#out + 1] = '\r'
                    elseif e == 't' then out[#out + 1] = '\t'
                    else out[#out + 1] = e end
                else out[#out + 1] = c end
                pos = pos + 1
            end
            error("unterminated string")
        end
        parse_val = function()
            skip()
            local c = s:sub(pos, pos)
            if c == '"' then return parse_str()
            elseif c == '{' then
                pos = pos + 1; local obj = {}; skip()
                if s:sub(pos, pos) == '}' then pos = pos + 1; return obj end
                while true do
                    skip(); local k = parse_str(); skip()
                    assert(s:sub(pos, pos) == ':'); pos = pos + 1
                    obj[k] = parse_val(); skip()
                    local sep = s:sub(pos, pos); pos = pos + 1
                    if sep == '}' then return obj end
                    assert(sep == ',')
                end
            elseif c == '[' then
                pos = pos + 1; local arr = {}; skip()
                if s:sub(pos, pos) == ']' then pos = pos + 1; return setmetatable(arr, ARRAY_MT) end
                while true do
                    arr[#arr + 1] = parse_val(); skip()
                    local sep = s:sub(pos, pos); pos = pos + 1
                    if sep == ']' then return arr end
                    assert(sep == ',')
                end
            elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
            elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
            elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
            else
                local numStr = s:match("^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
                pos = pos + #numStr
                return tonumber(numStr)
            end
        end
        return parse_val()
    end
    local function pure_yaml_scalar(raw)
        local v = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if v == "[]" or v == "{}" then return {} end
        if v == "true" then return true end
        if v == "false" then return false end
        local dq = v:match('^"(.*)"$')
        if dq then return dq:gsub('\\"', '"'):gsub("\\\\", "\\") end
        local sq = v:match("^'(.*)'$")
        if sq then return sq end
        if v:match("^%-?%d+$") then return tonumber(v) end
        return v
    end
    local function pure_yaml_parse(text)
        local root = {}
        local stack = { { indent = -1, tbl = root } }
        for line in tostring(text or ""):gmatch("[^\r\n]+") do
            local stripped = line
            if not stripped:match('^%s*["\']') then
                stripped = stripped:gsub("%s+#.*$", "")
            end
            if stripped:match("%S") and not stripped:match("^%s*#") then
                local indent = #(stripped:match("^(%s*)") or "")
                while #stack > 1 and indent <= stack[#stack].indent do
                    stack[#stack] = nil
                end
                local parent = stack[#stack].tbl
                local item = stripped:match("^%s*%-%s+(.+)$")
                if item then
                    parent[#parent + 1] = pure_yaml_scalar(item)
                else
                    local k, v = stripped:match("^%s*['\"]?([^:'\"]+)['\"]?:%s*(.*)$")
                    if k then
                        k = k:gsub("^%s+", ""):gsub("%s+$", "")
                        v = v:gsub("^%s+", ""):gsub("%s+$", "")
                        if v == "" then
                            local child = {}
                            parent[k] = child
                            stack[#stack + 1] = { indent = indent, tbl = child }
                        else
                            parent[k] = pure_yaml_scalar(v)
                        end
                    end
                end
            end
        end
        return root
    end
    _G.gcpkg = {
        sys = {
            null = NULL_SENTINEL,
            json_null = NULL_SENTINEL,
            empty_array = function(t) return setmetatable(t or {}, ARRAY_MT) end,
            json_encode = pure_json_encode,
            json_decode = pure_json_decode,
            yaml_parse = pure_yaml_parse,
            canonical_encode_v1 = pure_canonical_encode_v1,
            canonical_hash_v1 = function(domain, val)
                return sha256_str_fn(pure_canonical_encode_v1(tostring(domain)) .. pure_canonical_encode_v1(val))
            end,
            os = function() return "linux" end,
            arch = function() return "x86_64" end,
            host_id = function() return "test-host-id" end,
            exists = function(p) return sh_ok("test -e '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            isfile = function(p) return sh_ok("test -f '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            isdir = function(p) return sh_ok("test -d '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            islink = function(p) return sh_ok("test -L '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            is_symlink = function(p) return sh_ok("test -L '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            mkdir = function(p) return sh_ok("mkdir -p '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            mkdirs = function(p) return sh_ok("mkdir -p '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            rm = function(p) return sh_ok("rm -rf '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            readfile = function(p)
                local f = io.open(p, "rb")
                if not f then return nil end
                local s = f:read("*a"); f:close(); return s
            end,
            writefile = function(p, s)
                local f = assert(io.open(p, "wb"))
                f:write(tostring(s or "")); f:close(); return true
            end,
            listdir = function(p)
                local out = {}
                local h = io.popen("ls -A '" .. tostring(p):gsub("'", "'\\''") .. "' 2>/dev/null")
                if h then
                    for line in h:lines() do out[#out + 1] = line end
                    h:close()
                end
                return out
            end,
            getenv = function(k) return os.getenv(k) end,
            realpath = function(p) return p end,
            pid = function() return 42424 end,
            pid_alive = function(p) return p == 42424 end,
            pid_start_time = function(p) return p == 42424 and 99999 or 0 end,
            now_ms = function() return os.time() * 1000 end,
            rename = function(a, b) return os.rename(a, b) ~= nil end,
            write = function(p, s)
                local f = assert(io.open(p, "wb"))
                f:write(tostring(s or "")); f:close(); return true
            end,
            read = function(p)
                local f = io.open(p, "rb")
                if not f then return nil end
                local s = f:read("*a"); f:close(); return s
            end,
            fsync_file = function() return true end,
            fsync_dir = function() return true end,
            lock_file = function() return 1 end,
            unlock_file = function() return true end,
            walk_tree = function(dir)
                local out = {}
                local h = io.popen("cd '" .. tostring(dir):gsub("'", "'\\''") .. "' && find . -mindepth 1 | sort")
                if h then
                    for line in h:lines() do
                        local rel = line:gsub("^%./", "")
                        local full = dir .. "/" .. rel
                        if sh_ok("test -L '" .. full:gsub("'", "'\\''") .. "'") then
                            out[#out + 1] = { path = rel, type = "symlink", target = "" }
                        elseif sh_ok("test -d '" .. full:gsub("'", "'\\''") .. "'") then
                            out[#out + 1] = { path = rel, type = "dir" }
                        else
                            out[#out + 1] = { path = rel, type = "file", executable = sh_ok("test -x '" .. full:gsub("'", "'\\''") .. "'") }
                        end
                    end
                    h:close()
                end
                return out
            end,
            sha256_file = function(p)
                local h = assert(io.popen("sha256sum '" .. tostring(p):gsub("'", "'\\''") .. "'"))
                local line = h:read("*l") or ""
                h:close()
                return line:match("^([0-9a-f]+)")
            end,
            loadchunk_env = function(path, env)
                local fn, err = loadfile(path, "t", env)
                if not fn then error(err, 0) end
                return fn()
            end,
            sha256_str = function(s)
                local tmp = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/mk-tests/sha_" .. tostring(math.random(100000, 999999))
                local f = assert(io.open(tmp, "wb")); f:write(s); f:close()
                local h = assert(io.popen("sha256sum '" .. tmp .. "'"))
                local line = h:read("*l") or ""
                h:close()
                os.remove(tmp)
                return line:match("^([0-9a-f]+)")
            end,
        },
        log = {
            info = function() end,
            warn = function() end,
            err = function() end,
            debug = function() end,
        },
    }
end

local util = require("gcpkg.util")
local version = require("gcpkg.version")
local features = require("gcpkg.features")
local sandbox = require("gcpkg.sandbox")
local bus = require("gcpkg.bus")

-------------------------------------------------------------------------------
-- 1. Sealed `_ENV` isolation & safe `require("gcpkg.features")` exports
-------------------------------------------------------------------------------
local tmpDir = mk_tmp_dir("sandbox")
local portScript = tmpDir .. "/probe.lua"
do
    local f = assert(io.open(portScript, "wb"))
    f:write([[
local feat = require("gcpkg.features")
return {
    has_sys = (gcpkg and gcpkg.sys ~= nil),
    has_io = (io ~= nil),
    has_dofile = (dofile ~= nil),
    has_loadfile = (loadfile ~= nil),
    has_debug = (debug ~= nil),
    has_os_exec = (os and os.execute ~= nil),
    has_os_getenv = (os and os.getenv ~= nil),
    env_denied = (not pcall(function() return os.getenv("PATH") end)),
    feat_eval_when = (type(feat.eval_when) == "function"),
    feat_eval_when_3val = (type(feat.eval_when_3val) == "function"),
    feat_parse_cap = (type(feat.parse_capability) == "function"),
    feat_parse_dep = (type(feat.parse_dep_spec) == "function"),
    feat_no_fs_load = (feat.load == nil),
    feat_no_nil_legacy = (feat.parse_dep_entry == nil and feat.match_when == nil),
}
]])
    f:close()
end

local res = sandbox.load_file(portScript, { port_dir = tmpDir, permissions = {} })
check("sealed _ENV hides gcpkg.sys", res.has_sys == false)
check("sealed _ENV hides io", res.has_io == false)
check("sealed _ENV hides dofile", res.has_dofile == false)
check("sealed _ENV hides loadfile", res.has_loadfile == false)
check("sealed _ENV hides debug", res.has_debug == false)
check("sealed _ENV hides os.execute", res.has_os_exec == false)
check("sealed _ENV denies os.getenv(PATH) without env_read", res.env_denied == true)
check("safe features exposes eval_when", res.feat_eval_when == true)
check("safe features exposes eval_when_3val", res.feat_eval_when_3val == true)
check("safe features exposes parse_capability", res.feat_parse_cap == true)
check("safe features exposes parse_dep_spec", res.feat_parse_dep == true)
check("safe features does NOT expose fs-reading load()", res.feat_no_fs_load == true)
check("safe features has no dead legacy keys", res.feat_no_nil_legacy == true)

-- Test env_read whitelist
local envScript = tmpDir .. "/env_probe.lua"
do
    local f = assert(io.open(envScript, "wb"))
    f:write([[local okP, errP = pcall(function() return os.getenv("PATH") end); return { okP = okP, errP = tostring(errP), h = os.getenv("HOME") }]])
    f:close()
end
local envRes = sandbox.load_file(envScript, { port_dir = tmpDir, permissions = { env_read = { "HOME" } } })
check("env_read whitelist allows HOME", envRes.h ~= nil)
check("env_read whitelist still blocks PATH with E_SANDBOX_VIOLATION", envRes.okP == false and envRes.errP:find("E_SANDBOX_VIOLATION", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 2. `features.lua` schema:2 validation + 3-valued eval + sibling cycle DFS
-------------------------------------------------------------------------------
check("eval_when_3val true", features.eval_when_3val({ os = "linux" }, { os = "linux" }) == "true")
check("eval_when_3val false", features.eval_when_3val({ os = "linux" }, { os = "windows" }) == "false")
check("eval_when_3val unknown", features.eval_when_3val({ libc = "glibc" }, { os = "linux" }) == "unknown")
check("eval_when_3val any short-circuits true", features.eval_when_3val({ any = { { os = "linux" }, { libc = "glibc" } } }, { os = "linux" }) == "true")
check("eval_when_3val any stays unknown", features.eval_when_3val({ any = { { os = "windows" }, { libc = "glibc" } } }, { os = "linux" }) == "unknown")

local okDoc = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo",
    version = "1.0.0",
    outputs = {
        runtime = {},
        development = { consume_outputs = { "runtime" } },
    },
}, "demo")
check("valid schema:2 lua_api 1.0 + acyclic outputs passes validate", #features.validate(okDoc) == 0)

local badApiDoc = features.parse_doc({
    schema = 2,
    lua_api = "2.0",
    port = "ports/demo",
    version = "1.0.0",
}, "demo")
local apiErrs = features.validate(badApiDoc)
check("lua_api 2.0 rejected with E_LUA_API_INCOMPATIBLE", #apiErrs > 0 and table.concat(apiErrs, ";"):find("E_LUA_API_INCOMPATIBLE", 1, true) ~= nil)

local cycOutDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    outputs = {
        a = { consume_outputs = { "b" } },
        b = { consume_outputs = { "c" } },
        c = { consume_outputs = { "a" } },
    },
}, "demo")
local cycErrs = features.validate(cycOutDoc)
check("3-node sibling consume_outputs cycle rejected", #cycErrs > 0 and table.concat(cycErrs, ";"):find("E_DEPENDENCY_CYCLE", 1, true) ~= nil)

local legacyDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    dependencies = { "ports/zlib--madler" },
}, "demo")
check("legacy dependencies: shorthand rejected", #features.validate(legacyDoc) > 0)

local featDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { features = { "tls" } } },
    features = {
        tls = { conflicts = { "notls" } },
        notls = {},
    },
}, "demo")
local okConflict, errConflict = pcall(function()
    features.resolve(featDoc, { mode = "source", features = { "tls", "notls" } })
end)
check("conflicting features raise E_FEATURE_UNSAT", (not okConflict) and tostring(errConflict):find("E_FEATURE_UNSAT", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 3. `version.lua` boundary cases
-------------------------------------------------------------------------------
check("natural: 1.1.1w > 1.1.1v", version.compare("1.1.1w", "1.1.1v") > 0)
check("natural: 76-1 > 75-2", version.compare("76-1", "75-2") > 0)
check("natural: vulkan-sdk-1.3.296.0 > vulkan-sdk-1.3.290.0", version.compare("vulkan-sdk-1.3.296.0", "vulkan-sdk-1.3.290.0") > 0)
check("natural: 20240722.0 > 20240116.2", version.compare("20240722.0", "20240116.2") > 0)
check("prerelease: 2.0.0-rc1 < 2.0.0", version.compare("2.0.0-rc1", "2.0.0") < 0)
check("caret ^0.2.3 satisfies 0.2.9", version.satisfies("0.2.9", "^0.2.3") == true)
check("caret ^0.2.3 rejects 0.3.0", version.satisfies("0.3.0", "^0.2.3") == false)
check("caret ^0.0.3 satisfies 0.0.3", version.satisfies("0.0.3", "^0.0.3") == true)
check("caret ^0.0.3 rejects 0.0.4", version.satisfies("0.0.4", "^0.0.3") == false)

-------------------------------------------------------------------------------
-- 4. `sandbox.lua` permission lattice + TrustedMechanismProvider + redaction
-------------------------------------------------------------------------------
local eff = sandbox.synthesize_permissions(
    { exec = true, net = true, isolation = "in_process", limits = { cpu_seconds = 600, memory_mb = 4096, max_fds = 1024, max_pids = 128 }, secrets = { "A", "B" } },
    { exec = true, net = false, min_isolation = "sandboxed", limits = { cpu_seconds = 120, max_fds = 256 }, secrets = { "B", "C" } },
    { net = true, isolation = "subprocess", limits = { memory_mb = 1024, max_pids = 64 } }
)
check("permission lattice: net = true ∩ false ∩ true = false", eff.net == false)
check("permission lattice: isolation = max(in_process, sandboxed, subprocess) = sandboxed", eff.isolation == "sandboxed")
check("permission lattice: cpu_seconds = min(600, 120) = 120", eff.limits.cpu_seconds == 120)
check("permission lattice: memory_mb = min(4096, 1024) = 1024", eff.limits.memory_mb == 1024)
check("permission lattice: max_fds = min(1024, 256) = 256", eff.limits.max_fds == 256)
check("permission lattice: max_pids = min(128, 64) = 64", eff.limits.max_pids == 64)
check("permission lattice: secrets = {A,B} ∩ {B,C} = {B}", #eff.secrets == 1 and eff.secrets[1] == "B")

local okWildR, errWildR = pcall(function()
    sandbox.synthesize_permissions({ fs_read = "*" }, {}, {}, { owner_id = "ports/untrusted" })
end)
check("permission lattice: non-channel fs_read='*' denied with E_PERMISSION_DENIED", (not okWildR) and tostring(errWildR):find("E_PERMISSION_DENIED", 1, true) ~= nil)
local okWildW, errWildW = pcall(function()
    sandbox.synthesize_permissions({ fs_write = "*" }, {}, {}, { owner_id = "plugins/channels/apt" })
end)
check("permission lattice: fs_write='*' denied with E_PERMISSION_DENIED", (not okWildW) and tostring(errWildW):find("E_PERMISSION_DENIED", 1, true) ~= nil)

-- TrustedMechanismProvider strict checks
local mechDir = mk_tmp_dir("mech")
local mechMan = { key = "mech-k1", name = "plugins/sandbox/bwrap", prefix = mechDir, runtime_deps = {} }
local okStrictEmpty, errStrictEmpty = sandbox.verify_trusted_mechanism(mechMan, "sandbox", {}, { ["mech-k1"] = mechMan }, { require_explicit_trust = true })
check("verify_trusted_mechanism rejects missing anchor under require_explicit_trust", not okStrictEmpty and errStrictEmpty:find("E_PERMISSION_DENIED", 1, true) ~= nil)

local okNilDigest, _ = sandbox.verify_trusted_mechanism(
    mechMan, -- content_digest is nil!
    "sandbox",
    { trusted_mechanism_providers = { sandbox = { { port = "plugins/sandbox/bwrap", content_digest = "sha256:expected" } } } },
    { ["mech-k1"] = mechMan }
)
check("verify_trusted_mechanism rejects nil content_digest when anchor specifies content_digest", not okNilDigest)

mechMan.content_digest = "sha256:expected"
local okGoodAnchor, errGoodAnchor = sandbox.verify_trusted_mechanism(
    mechMan,
    "sandbox",
    { trusted_mechanism_providers = { sandbox = { { port = "plugins/sandbox/bwrap", content_digest = "sha256:expected" } } } },
    { ["mech-k1"] = mechMan },
    { require_explicit_trust = true }
)
check("verify_trusted_mechanism accepts matching explicit anchor", okGoodAnchor == true, errGoodAnchor)

sandbox.register_secret_redaction("supersecret123")
check("secret redaction masks registered secret values", sandbox.redact_secrets("token=supersecret123 ok") == "token=*** ok")
check("secret redaction masks URI userinfo", sandbox.redact_secrets("https://user:pass@example.com/a") == "https://***@example.com/a")

-------------------------------------------------------------------------------
-- 5. `bus.lua` VisibilityClosure ⊆ InstallationClosure & ImmutableOutputRef
-------------------------------------------------------------------------------
local visRoot = mk_tmp_dir("vis")
local pA, pB, pC = visRoot .. "/A", visRoot .. "/B", visRoot .. "/C"
os.execute("mkdir -p '" .. pA .. "/bin' '" .. pB .. "/bin' '" .. pC .. "/bin'")
do
    local fB = assert(io.open(pB .. "/plugin.lua", "wb"))
    fB:write([[return { init = function() return { api = { tag = "B_PRIVATE" } } end }]])
    fB:close()
    local fC = assert(io.open(pC .. "/plugin.lua", "wb"))
    fC:write([[return { init = function() return { api = { tag = "C_PUBLIC" } } end }]])
    fC:close()
    local fA = assert(io.open(pA .. "/plugin.lua", "wb"))
    fA:write([[return { init = function(scope)
        local b = scope:use("plugins/private-b")
        local c = scope:use("plugins/public-c")
        return { api = { tag = "A_DIRECT", got_b = b.tag, got_c = c.tag } }
    end }]])
    fA:close()
end

local fakeManifests = {
    ["kB"] = { key = "kB", name = "plugins/private-b", prefix = pB, plugin_entry = "plugin.lua", runtime_deps = {}, content_digest = "shaB", manifest_digest = "manB" },
    ["kC"] = { key = "kC", name = "plugins/public-c", prefix = pC, plugin_entry = "plugin.lua", runtime_deps = {}, content_digest = "shaC", manifest_digest = "manC" },
    ["kA"] = {
        key = "kA",
        name = "plugins/direct-a",
        prefix = pA,
        plugin_entry = "plugin.lua",
        runtime_deps = { "kB", "kC" },
        public_runtime_deps = { "kC" },
        runtime_dep_refs = {
            ["kB"] = { output_key = "kB", expected_content_digest = "shaB", expected_manifest_digest = "manB" },
            ["kC"] = { output_key = "kC", expected_content_digest = "shaC", expected_manifest_digest = "manC" },
        },
        content_digest = "shaA",
        manifest_digest = "manA",
    },
}

local scopeP = bus.create_scope(nil, { "kA" }, { all_manifests = fakeManifests, build_dep_keys = { "kA" } })
local apiA = scopeP:use("plugins/direct-a")
check("VisibilityClosure: direct plugin A loads and uses its own private dep B", apiA.tag == "A_DIRECT" and apiA.got_b == "B_PRIVATE" and apiA.got_c == "C_PUBLIC")
check("VisibilityClosure: public re-export C IS visible to Port P", scopeP:has("plugins/public-c") and scopeP:use("plugins/public-c").tag == "C_PUBLIC")
check("VisibilityClosure: private transitive dep B is NOT visible to Port P (has=false)", scopeP:has("plugins/private-b") == false)
check("VisibilityClosure: dep('plugins/private-b') returns nil", scopeP:dep("plugins/private-b") == nil)
local okUseB, errUseB = pcall(function() scopeP:use("plugins/private-b") end)
check("VisibilityClosure: use('plugins/private-b') throws E_UNDECLARED_PLUGIN_DEPENDENCY", (not okUseB) and tostring(errUseB):find("E_UNDECLARED_PLUGIN_DEPENDENCY", 1, true) ~= nil)
check("VisibilityClosure: private dep B bin/ is NOT leaked into Port P PATH", scopeP:path_env():find(pB, 1, true) == nil)
check("VisibilityClosure: direct dep A bin/ IS in Port P PATH", scopeP:path_env():find(pA, 1, true) ~= nil)

-- Test map-keyed `runtime_dep_refs` tamper detection (`E_ARTIFACT_CONTENT_CONFLICT`)
fakeManifests["kB"].content_digest = "TAMPERED"
local okVerifyTamper, errVerifyTamper = bus.verify_runtime_closure(fakeManifests, "kA")
check("map-keyed ImmutableOutputRef detects content_digest tamper", (not okVerifyTamper) and tostring(errVerifyTamper):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil)
fakeManifests["kB"].content_digest = nil
local okVerifyNil, errVerifyNil = bus.verify_runtime_closure(fakeManifests, "kA")
check("map-keyed ImmutableOutputRef rejects nil content_digest bypass", (not okVerifyNil) and tostring(errVerifyNil):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 6. §9.4 `canonical_encode_v1` 5 Frozen Test Vectors
-------------------------------------------------------------------------------
local vectors = {
    {
        name = "empty_obj",
        domain = "gcpkg.slot.v1",
        val = {},
        wire = "S13:gcpkg.slot.v1;M0{}",
        sha = "8d317b134ad3a77e6b3c5618b5fd3ba6f40edfe5fc59eccfc579b0ffda0b3b84",
    },
    {
        name = "empty_arr",
        domain = "gcpkg.slot.v1",
        val = util.empty_array(),
        wire = "S13:gcpkg.slot.v1;A0[]",
        sha = "4b393aeda5b3d9a7d03739f2dc2bfc3f15bacd8c6cd05ea78fb4a8a566a999e6",
    },
    {
        name = "scalar_distinction",
        domain = "gcpkg.slot.v1",
        val = { gcpkg.sys.json_null or gcpkg.sys.null, false, 0, "0", "" },
        wire = "S13:gcpkg.slot.v1;A5[N;B0;I0;S1:0;S0:;]",
        sha = "76dc5b674c19a642fd845d7284b37ce4cbabd495f328c6b9c0dcd4ef64f7aa30",
    },
    {
        name = "sorted_map_ordered_args",
        domain = "gcpkg.slot.v1",
        val = { z = 1, a = { "-O2", "-D_FOO" } },
        wire = "S13:gcpkg.slot.v1;M2{S1:a;A2[S3:-O2;S6:-D_FOO;]S1:z;I1;}",
        sha = "a31e35a35cdef00f316ad62d0f0e7ac59ffe667ba9449abf87494b356a33ca64",
    },
    {
        name = "definition_v1",
        domain = "gcpkg.definition.v1",
        val = {
            schema = 2,
            id = "ports/demo",
            ver = "1.0.0",
            files = {
                { "ports/demo/build.lua", "file", false, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" },
            },
        },
        wire = "S19:gcpkg.definition.v1;M4{S5:files;A1[A4[S20:ports/demo/build.lua;S4:file;B0;S64:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855;]]S2:id;S10:ports/demo;S6:schema;I2;S3:ver;S5:1.0.0;}",
        sha = "66168f66109381580608b4ab2d7c52d2554f157583c01567ee532fedd214a1ff",
    },
}

for _, v in ipairs(vectors) do
    local enc = util.canonical_encode(v.domain, v.val)
    check("canonical_encode_v1 wire [" .. v.name .. "]", enc == v.wire, "got: " .. tostring(enc))
    local h = util.canonical_hash(v.domain, v.val)
    check("canonical_hash_v1 SHA-256 [" .. v.name .. "]", h == v.sha, "got: " .. tostring(h))
end

-------------------------------------------------------------------------------
-- 7. Cycle 3 Store Commit, Collision, Cross-Host Lease & Graph 5-Closure Tests
-------------------------------------------------------------------------------
local store = require("gcpkg.store")
local graph = require("gcpkg.graph")
local stDir = mk_tmp_dir("store")
local st = store.new(stDir)

-- Stage & commit artifact A
local stage1 = st.pkg .. "/.stage-demo-1"
os.execute("mkdir -p '" .. stage1 .. "/lib'")
do local f = assert(io.open(stage1 .. "/lib/a.so", "wb")); f:write("ELF-V1"); f:close() end
local _, m1 = store.commit_staged(st, "demo-1.0-aaaa1111bbbb2222", stage1, {
    name = "ports/demo", version = "1.0", derivation_key = "deriv-1", output_digest = "aaaa1111bbbb2222cccc3333dddd4444",
    binaries = { stage1 .. "/bin" },
    libdirs = { stage1 .. "/lib" },
})
check("store.commit_staged commits manifest with content_digest & manifest_digest", m1.content_digest ~= nil and m1.manifest_digest ~= nil)

-- Relocatable ManifestDigest invariant (§8.11 Contract 1): moving Store root preserves exact manifest_digest!
local m1Reloc = util.deepcopy(m1)
local fakeNewPfx = "/relocated/other/store/pkg/demo-1.0-aaaa1111bbbb2222"
m1Reloc.prefix = fakeNewPfx
m1Reloc.binaries = { fakeNewPfx .. "/bin" }
m1Reloc.libdirs = { fakeNewPfx .. "/lib" }
check("store.compute_manifest_digest is 100% invariant under Store relocation",
    store.compute_manifest_digest(m1Reloc) == m1.manifest_digest)
m1Reloc.version = "9.9.9"
check("store.compute_manifest_digest detects metadata tamper",
    store.compute_manifest_digest(m1Reloc) ~= m1.manifest_digest)

-- Idempotent reuse: same key + same output_digest + same content
local stage2 = st.pkg .. "/.stage-demo-2"
os.execute("mkdir -p '" .. stage2 .. "/lib'")
do local f = assert(io.open(stage2 .. "/lib/a.so", "wb")); f:write("ELF-V1"); f:close() end
local _, m2 = store.commit_staged(st, "demo-1.0-aaaa1111bbbb2222", stage2, {
    name = "ports/demo", version = "1.0", derivation_key = "deriv-1", output_digest = "aaaa1111bbbb2222cccc3333dddd4444",
    binaries = { stage2 .. "/bin" },
    libdirs = { stage2 .. "/lib" },
})
check("store.commit_staged idempotent reuse preserves committed manifest", m2.content_digest == m1.content_digest and m2.manifest_digest == m1.manifest_digest)

-- Same key + same output_digest + DIFFERENT content -> E_ARTIFACT_CONTENT_CONFLICT
local stage3 = st.pkg .. "/.stage-demo-3"
os.execute("mkdir -p '" .. stage3 .. "/lib'")
do local f = assert(io.open(stage3 .. "/lib/a.so", "wb")); f:write("ELF-V2-DRIFT"); f:close() end
local okDrift, errDrift = pcall(store.commit_staged, st, "demo-1.0-aaaa1111bbbb2222", stage3, {
    name = "ports/demo", version = "1.0", derivation_key = "deriv-1", output_digest = "aaaa1111bbbb2222cccc3333dddd4444",
})
check("store.commit_staged rejects same OutputKey + different ContentDigest with E_ARTIFACT_CONTENT_CONFLICT",
    (not okDrift) and tostring(errDrift):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil)

-- Same 16-hex short key + DIFFERENT full 64-hex output_digest -> E_SLOT_PREFIX_COLLISION
local stage4 = st.pkg .. "/.stage-demo-4"
os.execute("mkdir -p '" .. stage4 .. "/lib'")
do local f = assert(io.open(stage4 .. "/lib/a.so", "wb")); f:write("ELF-V1"); f:close() end
local okColl, errColl = pcall(store.commit_staged, st, "demo-1.0-aaaa1111bbbb2222", stage4, {
    name = "ports/demo", version = "1.0", derivation_key = "deriv-DIFFERENT", output_digest = "aaaa1111bbbb2222ffffffffffffffff",
})
check("store.commit_staged rejects 16-hex prefix collision with E_SLOT_PREFIX_COLLISION",
    (not okColl) and tostring(errColl):find("E_SLOT_PREFIX_COLLISION", 1, true) ~= nil)

-- Cross-host lease safety: foreign host PID (99999, dead locally!) with future expires_at MUST remain alive!
store.write_lease(st, "foreign-run", { host_id = "other-host-xyz", pid = 99999, keys = { "kForeign" }, expires_at = os.time() + 600 })
store.write_lease(st, "local-dead", { host_id = store.host_id(), pid = 99999, keys = { "kLocalDead" }, expires_at = os.time() + 600 })
store.write_lease(st, "local-alive", { host_id = store.host_id(), pid = 42424, keys = { "kLocalAlive" }, expires_at = os.time() + 600 })
local activeLeased = store.active_leased_keys(st)
check("cross-host lease with future expires_at stays ALIVE (never probed against local PID table)", activeLeased["kForeign"] == true)
check("local dead PID lease is NOT alive", activeLeased["kLocalDead"] == nil)
check("local live PID lease IS alive", activeLeased["kLocalAlive"] == true)

-- Transaction metadata records tx_id, pid, host_id and transitions preparing -> publishing -> committed / aborted
local tx = store.begin_transaction(st, { op = "install" })
check("begin_transaction records tx_id, pid, host_id", tx.tx_id ~= nil and tx.pid == 42424 and tx.host_id == store.host_id())
check("begin_transaction starts in state=preparing", tx.state == "preparing")
local seenStates = {}
local origUpdate = store.update_transaction
store.update_transaction = function(s, t)
    seenStates[#seenStates + 1] = t.state
    return origUpdate(s, t)
end
store.commit_transaction(st, tx)
store.update_transaction = origUpdate
check("commit_transaction transitions preparing -> publishing -> committed",
    #seenStates == 2 and seenStates[1] == "publishing" and seenStates[2] == "committed" and tx.state == "committed")
local txAbrt = store.begin_transaction(st, { op = "install" })
store.abort_transaction(st, txAbrt, "injected failure")
check("abort_transaction transitions preparing -> aborted with error", txAbrt.state == "aborted" and txAbrt.error == "injected failure")

-- commit_staged rejects stagePrefix outside store root with E_PATH_BOUNDARY_VIOLATION
local outsideStage = mk_tmp_dir("outside-stage")
local okOut, errOut = pcall(store.commit_staged, st, "esc-1.0-1111222233334444", outsideStage, { name = "ports/esc", version = "1.0" })
check("store.commit_staged rejects stagePrefix outside store root",
    (not okOut) and tostring(errOut):find("E_PATH_BOUNDARY_VIOLATION", 1, true) ~= nil)

-- open_readonly blocks mutators with E_STORE_READONLY
local stRo = store.open_readonly(stDir)
local okRo, errRo = pcall(store.write_manifest, stRo, "ro-test", { name = "ports/ro" })
check("store.open_readonly rejects mutating operations with E_STORE_READONLY",
    (not okRo) and tostring(errRo):find("E_STORE_READONLY", 1, true) ~= nil)

-- Missing vs corrupt store metadata: corrupt explicit.json MUST throw E_STORE_METADATA_CORRUPT (never silently return {})
local rootsPath = store.explicit_roots_path(st)
do local f = assert(io.open(rootsPath, "wb")); f:write("{corrupt json!!!"); f:close() end
local okCorrupt, errCorrupt = pcall(store.read_explicit_roots, st)
check("read_explicit_roots throws E_STORE_METADATA_CORRUPT on corrupt file",
    (not okCorrupt) and tostring(errCorrupt):find("E_STORE_METADATA_CORRUPT", 1, true) ~= nil)
local resAllow, errAllow = store.read_explicit_roots(st, { allow_corrupt = true })
check("read_explicit_roots with allow_corrupt returns nil, err",
    resAllow == nil and tostring(errAllow):find("E_STORE_METADATA_CORRUPT", 1, true) ~= nil)
os.remove(rootsPath)
check("read_explicit_roots returns {} when file is legitimately absent", next(store.read_explicit_roots(st)) == nil)

-- Graph 5-closure algebra (`graph.project` + `graph.verify_acyclic`)
local sampleGraph = {
    App    = { runtime_deps = { "LibSO" }, consume_deps = { "LibA" }, build_deps = { "Compiler" }, portable = true },
    LibA   = { runtime_deps = { "LibSO" }, consume_deps = { "Hdrs" }, build_deps = { "Compiler" }, portable = true },
    LibSO  = { runtime_deps = {}, consume_deps = { "LibSOHdrs" }, build_deps = { "Compiler" }, portable = true },
    Hdrs   = { runtime_deps = {}, consume_deps = {}, build_deps = {}, portable = true },
    LibSOHdrs = { runtime_deps = {}, consume_deps = {}, build_deps = {}, portable = true },
    Compiler = { runtime_deps = {}, consume_deps = {}, build_deps = {}, portable = true },
}
local deployP = graph.project(sampleGraph, { "App" }, { purpose = "deploy" })
check("DeployClosure includes App & LibSO", deployP.keys["App"] == true and deployP.keys["LibSO"] == true)
check("DeployClosure excludes Compiler, LibA, Hdrs, LibSOHdrs",
    not deployP.keys["Compiler"] and not deployP.keys["LibA"] and not deployP.keys["Hdrs"] and not deployP.keys["LibSOHdrs"])
local devP = graph.project(sampleGraph, { "App" }, { purpose = "development" })
check("DevelopmentClosure includes App, LibA, Hdrs, LibSO (and excludes Compiler & LibSOHdrs via runtime->consume non-propagation)",
    devP.keys["App"] and devP.keys["LibA"] and devP.keys["Hdrs"] and devP.keys["LibSO"] and not devP.keys["Compiler"] and not devP.keys["LibSOHdrs"])
local okAcyc1 = graph.verify_acyclic(sampleGraph, function(r) return r.runtime_deps end)
check("verify_acyclic accepts DAG", okAcyc1 == true)
local cycGraph = { A = { deps = { "B" } }, B = { deps = { "A" } } }
local okAcyc2, cycPath = graph.verify_acyclic(cycGraph, function(r) return r.deps end)
check("verify_acyclic rejects cycle A -> B -> A", okAcyc2 == false and type(cycPath) == "table" and #cycPath >= 3)

-------------------------------------------------------------------------------
-- 8. Virtual Local & Remote Simulator (`gcpkg.sim_env`), IntentLedger & Formal
--    (Red Line 1: microkernel sim_env/formal are 100% domain-pure; domain ABI
--     verifiers & remotes are plugged in from domain plugins!)
-------------------------------------------------------------------------------
local sim_env = require("gcpkg.sim_env")
local formal = require("gcpkg.formal")
local safety = require("gcpkg.safety")
safety.load_policies_from_roots({ repoRoot }, nil)

-- 8a. Domain-pure generic declarative ABI & closure rules in microkernel sim_env
local wPure = sim_env.new_world({
    local_facts = { platform = "p1", abi_ver = "2.5" },
    remotes = {
        ["remote-old"] = { facts = { platform = "p1", abi_ver = "2.1" }, hardware = {} },
        ["remote-accel"] = { facts = { platform = "p1", abi_ver = "2.5" }, hardware = { accel_drv = "5.0" } },
    },
})
local pureSpec = {
    require_eq = { { key = "platform", value = "p1", code = "E_PLATFORM_MISMATCH" } },
    require_min_version = { { min = "2.5", host_key = "abi_ver", store_runtime = "rt_a", code = "E_ABI_TOO_OLD" } },
}
check("sim_env (pure): declarative min_version passes on local host", sim_env.check_host_abi_compat(pureSpec, wPure.local_host) == true)
local okOldPure, oldPureDiags = sim_env.check_host_abi_compat(pureSpec, wPure:remote("remote-old"))
check("sim_env (pure): declarative min_version rejects older remote with E_ABI_TOO_OLD", okOldPure == false and oldPureDiags[1].code == "E_ABI_TOO_OLD")
wPure:remote("remote-old"):register_store_runtime("rt_a", { abi_ver = "2.5" })
check("sim_env (pure): store-registered runtime satisfies remote declarative min_version", sim_env.check_host_abi_compat(pureSpec, wPure:remote("remote-old")) == true)
local okUniq, uniqDiags = sim_env.check_closure_consistency({
    { port_id = "a", abi = { unique_axes = { rt = { value = "v1", code = "E_RT_MIX" } } } },
    { port_id = "b", abi = { unique_axes = { rt = { value = "v2", code = "E_RT_MIX" } } } },
})
check("sim_env (pure): unique_axes rejects incompatible closure axis mix", okUniq == false and uniqDiags[1].code == "E_RT_MIX")

-- 8b. Domain ABI verifiers loaded from REAL plugins (`c-toolchain` + `hw/cuda`) wired into pure sim_env!
local tcMod = dofile(repoRoot .. "/plugins/toolchain/c-toolchain/plugin.lua").init({
    fs = function() return gcpkg.sys end,
    has = function() return false end,
    use = function(_, id)
        if id == "@c-driver" then return { name = "clang", abi_family = "clang" } end
        return {}
    end,
}, { prefix = "/__nonexistent__" })
local cudaMod = dofile(repoRoot .. "/plugins/hw/cuda/plugin.lua").init({
    fs = function() return gcpkg.sys end,
    select_service = function() return nil end,
    dep = function() return nil end,
}, { prefix = "/__nonexistent__" })

local w = sim_env.new_world({
    local_facts = { os = "linux", arch = "x86_64", libc = "glibc", max_glibc = "2.38", stdlib = "libstdc++", max_glibcxx = "3.4.32", cxx11_abi = 1 },
    remotes = {
        ["remote-prod-glibc231"] = {
            facts = { os = "linux", arch = "x86_64", libc = "glibc", max_glibc = "2.31", stdlib = "libstdc++", max_glibcxx = "3.4.28", max_cxxabi = "1.3.12", cxx11_abi = 1 },
            hardware = {},
        },
        ["remote-gpu-cuda"] = {
            facts = { os = "linux", arch = "x86_64", libc = "glibc", max_glibc = "2.38", stdlib = "libstdc++", max_glibcxx = "3.4.32", max_cxxabi = "1.3.15", cxx11_abi = 1 },
            hardware = { nvidia_driver = "550.54.14", cuda_devices = 2 },
        },
    },
})
w:register_abi_checker(tcMod.formal_abi_verifier)
w:register_abi_checker(cudaMod.formal_abi_verifier)
w:register_closure_checker(tcMod.formal_closure_verifier)

local modernCxxAbi = {
    os = "linux", arch = "x86_64", libc = "glibc", min_glibc = "2.38",
    stdlib = "libstdc++", min_glibcxx = "3.4.32", cxx11_abi = 1,
}
check("plugin c-toolchain verifier: modern C++ artifact compatible with local glibc 2.38 / GLIBCXX_3.4.32",
    sim_env.check_host_abi_compat(modernCxxAbi, w.local_host, w.abi_checkers) == true)

local okOldRem, oldRemDiags = sim_env.check_host_abi_compat(modernCxxAbi, w:remote("remote-prod-glibc231"), w.abi_checkers)
check("plugin c-toolchain verifier: modern C++ artifact rejected on remote-prod-glibc231 (E_GLIBC_TOO_OLD / E_GLIBCXX_TOO_OLD)",
    okOldRem == false and #oldRemDiags >= 2)

w:remote("remote-prod-glibc231"):register_store_runtime("libstdc++", { max_glibcxx = "3.4.32", max_cxxabi = "1.3.15", cxx11_abi = 1, provider = "store" })
local okAfterStore = sim_env.check_host_abi_compat(
    { os = "linux", arch = "x86_64", libc = "glibc", min_glibc = "2.31", stdlib = "libstdc++", min_glibcxx = "3.4.32", cxx11_abi = 1 },
    w:remote("remote-prod-glibc231"), w.abi_checkers
)
check("plugin c-toolchain verifier: store-provided libstdc++ satisfies remote GLIBCXX_3.4.32", okAfterStore == true)

local okMix1, mixD1 = sim_env.check_closure_consistency({ { port_id = "a", abi = { stdlib = "libstdc++" } }, { port_id = "b", abi = { stdlib = "libc++" } } }, w.closure_checkers)
check("plugin c-toolchain closure verifier: detects libstdc++ vs libc++ mix", okMix1 == false and mixD1[1].code == "E_CXX_STDLIB_MISMATCH")
local okMix2, mixD2 = sim_env.check_closure_consistency({ { port_id = "a", abi = { stdlib = "libstdc++", cxx11_abi = 1 } }, { port_id = "b", abi = { stdlib = "libstdc++", cxx11_abi = 0 } } }, w.closure_checkers)
check("plugin c-toolchain closure verifier: detects CXX11_ABI=1 vs 0 mix", okMix2 == false and mixD2[1].code == "E_CXX11_ABI_MISMATCH")
local okMix3, mixD3 = sim_env.check_closure_consistency({ { port_id = "a", abi = { stdlib = "msvc-stl", crt_linkage = "MD" } }, { port_id = "b", abi = { stdlib = "msvc-stl", crt_linkage = "MT" } } }, w.closure_checkers)
check("plugin c-toolchain closure verifier: detects MSVC /MD vs /MT mix", okMix3 == false and mixD3[1].code == "E_MSVC_CRT_MIX")

-- Boundary #24 GPU cross-host via hw/cuda plugin verifier
local cudaAbi = { os = "linux", arch = "x86_64", requires_cuda = true, cuda_version = "12.4", min_nvidia_driver = "550.54" }
check("plugin hw/cuda verifier: CUDA artifact passes on remote-gpu-cuda", sim_env.check_host_abi_compat(cudaAbi, w:remote("remote-gpu-cuda"), w.abi_checkers) == true)
local okNoGpu, noGpuDiags = sim_env.check_host_abi_compat(cudaAbi, w:remote("remote-prod-glibc231"), w.abi_checkers)
check("plugin hw/cuda verifier: CUDA artifact fails closed on GPU-less remote with E_GPU_DRIVER_MISSING", okNoGpu == false and noGpuDiags[1].code == "E_GPU_DRIVER_MISSING")

-- 8c. VirtualStore power_loss crash + orphan recovery + remote_crash zero-dangling-manifest invariant!
local wCrash = sim_env.new_world({ faults = { remote_crash = true } })
local crashRem = wCrash:first_remote_name()
local sLeaf = "/__gcpkg_sim__/stage/leaf"
wCrash.local_host.vfs.write(sLeaf .. "/lib/libleaf.so", "LEAF_BYTES")
local mLeaf = wCrash.local_host.store:commit_staged("tx-1", "leaf-k1", sLeaf, { name = "ports/leaf", portable = true, scope = "store" })
local sApp = "/__gcpkg_sim__/stage/app"
wCrash.local_host.vfs.write(sApp .. "/bin/app", "APP_BYTES")
local mApp = wCrash.local_host.store:commit_staged("tx-2", "app-k2", sApp, { name = "ports/app", portable = true, scope = "store", runtime_dep_keys = { mLeaf.key } })
local okDepCrash, errDepCrash = pcall(function() return wCrash:deploy_closure(crashRem, { mLeaf.key, mApp.key }) end)
check("sim_env: remote_crash aborts deploy with E_REMOTE_TRANSPORT_FAILED",
    (not okDepCrash) and tostring(errDepCrash):find("E_REMOTE_TRANSPORT_FAILED", 1, true) ~= nil)
local okRemInt = wCrash:remote(crashRem).store:verify_integrity()
check("sim_env: crashed remote store preserves 100% integrity (zero dangling manifests)", okRemInt == true)

local wPwr = sim_env.new_world({ faults = { power_loss = true } })
local sPwr = "/__gcpkg_sim__/stage/pwr"
wPwr.local_host.vfs.write(sPwr .. "/bin/x", "X")
local okPwr, errPwr = pcall(function() return wPwr.local_host.store:commit_staged("tx-pwr", "pwr-k1", sPwr, { name = "ports/pwr" }, { faults = { power_loss = true } }) end)
check("sim_env: power_loss crashes between pkg rename and manifest publish", (not okPwr) and tostring(errPwr):find("E_TRANSACTION_ABORTED", 1, true) ~= nil)
check("sim_env: uncommitted pkg invisible to store readers", wPwr.local_host.store:has_committed("pwr-k1") == false)
local swept = wPwr.local_host.store:recover_orphans()
check("sim_env: recover_orphans sweeps orphaned pkg cleanly", #swept == 1 and swept[1] == "pwr-k1" and wPwr.local_host.store:verify_integrity() == true)

-- 8d. IntentLedger recording, full-path exec enforcement, VFS host-isolation, empty-stage rejection & counterfactual diffing
local wA = sim_env.new_world({ local_facts = { os = "linux", arch = "x86_64", libc = "glibc", stdlib = "libstdc++" } })
local ia = wA:port_intent_api("ports/demo")
ia.fetch("https://example.org/demo-1.0.tar.gz", "abcd1234")
ia.exec({ "/__gcpkg_sim__/bin/clang++", "-stdlib=libstdc++", "demo.cpp" })
ia.abi({ axis = "stdlib", value = "libstdc++", min_glibcxx = "3.4.32" })

-- Adversarial negative checks: bare command, env -S, host /etc/passwd leak, empty stage commit MUST FAIL!
local okBareSim, errBareSim = pcall(ia.exec, { "clang++", "demo.cpp" })
check("sim_env: bare command name rejected with E_UNREGISTERED_EXECUTABLE",
    (not okBareSim) and tostring(errBareSim):find("E_UNREGISTERED_EXECUTABLE", 1, true) ~= nil)
local okEnvS, errEnvS = pcall(ia.exec, { "/usr/bin/env", "-S", "/bin/ls" })
check("sim_env: env -S bypass rejected with E_UNREGISTERED_EXECUTABLE",
    (not okEnvS) and tostring(errEnvS):find("E_UNREGISTERED_EXECUTABLE", 1, true) ~= nil)
check("sim_env: VFS blocks real-host /etc/passwd leak", wA.local_host.vfs.read("/etc/passwd") == nil)
local emptyStage = "/__gcpkg_sim__/stage/empty_bad"
wA.local_host.vfs.mkdirs(emptyStage)
local okEmptyCommit, errEmptyCommit = pcall(function()
    wA.local_host.store:commit_staged("tx-empty", "empty-k1", emptyStage, { name = "ports/empty" })
end)
check("sim_env: empty staged directory rejected with E_ARTIFACT_EMPTY",
    (not okEmptyCommit) and tostring(errEmptyCommit):find("E_ARTIFACT_EMPTY", 1, true) ~= nil)

local wB = sim_env.new_world({ local_facts = { os = "linux", arch = "x86_64", libc = "musl", stdlib = "libc++" } })
local ib = wB:port_intent_api("ports/demo")
ib.fetch("https://example.org/demo-1.0.tar.gz", "abcd1234")
ib.exec({ "/__gcpkg_sim__/bin/clang++", "-stdlib=libc++", "demo.cpp" })
ib.abi({ axis = "stdlib", value = "libc++" })

local idiff = wA.intents:diff(wB.intents, "ports/demo")
check("IntentLedger records port intents and computes deterministic counterfactual diff",
    #ia.list() >= 3 and idiff.changed == true and ia.digest() ~= ib.digest())

-- 8e. Formal CLI spec parsers, boolean false parsing, universal `formal.run_command`, & dynamic preset rejection
local pe = formal.parse_env_spec("os=linux,arch=aarch64,libc=musl,allow_host_install=false,offline=true,api=29,@http=plugins/acquire/curl-http,mode=source,features=shared+tls")
check("formal.parse_env_spec parses facts, booleans (incl. false!), numbers, @provider, mode, and features",
    pe.facts.os == "linux" and pe.facts.arch == "aarch64" and pe.facts.libc == "musl"
    and pe.facts.allow_host_install == false and pe.facts.offline == true and pe.facts.api == 29
    and pe.providers["@http"] == "plugins/acquire/curl-http" and pe.mode == "source" and #pe.features == 2)
local pm = formal.parse_matrix_spec("os=linux,macos;libc=glibc,musl")
check("formal.parse_matrix_spec generates full Cartesian product (2x2=4)", #pm == 4)
local okBadPreset, errBadPreset = pcall(formal.build_scenarios, {}, "default", { preset = "nonexistent_preset" })
check("formal.build_scenarios rejects unknown preset with E_FORMAL_PRESET_NOT_FOUND (no hardcoded fallback)",
    (not okBadPreset) and tostring(errBadPreset):find("E_FORMAL_PRESET_NOT_FOUND", 1, true) ~= nil)

local emptyIdx = { by_id = {}, by_cap = {}, aliases = {}, roots = {} }
local gcRep = formal.run_command("gc", emptyIdx, nil, {}, {}, { target_facts = { os = "linux", arch = "x86_64" }, fault_matrix = true })
check("formal.run_command('gc', fault_matrix=true) passes baseline + all 8 chaos faults",
    gcRep.summary.command == "gc" and gcRep.summary.failed == 0 and gcRep.summary.passed == 9)
local verRep = formal.run_command("verify", emptyIdx, nil, {}, {}, { target_facts = { os = "linux", arch = "x86_64" }, fault_matrix = true })
check("formal.run_command('verify', fault_matrix=true) passes baseline + all 8 chaos faults",
    verRep.summary.command == "verify" and verRep.summary.failed == 0 and verRep.summary.passed == 9)

-- 8e-2. Cartesian Product Remote Formal Verification & Remote Safety Parity
local gcRemMatRep = formal.run_command("gc", emptyIdx, nil, {}, {}, {
    target_facts = { os = "linux", arch = "x86_64" },
    fault_matrix = true,
    remote_matrix = true,
})
check("formal.run_command('gc', fault_matrix=true, remote_matrix=true) verifies full Local x Remote Cartesian product incl. remote_path_escape",
    gcRemMatRep.summary.targets_tested == 2 and gcRemMatRep.summary.failed == 0 and gcRemMatRep.summary.passed == 19,
    "targets=" .. tostring(gcRemMatRep.summary.targets_tested) .. " passed=" .. tostring(gcRemMatRep.summary.passed) .. " failed=" .. tostring(gcRemMatRep.summary.failed))

local badRemSpecRep = formal.run_command("verify", emptyIdx, nil, {}, {}, {
    target_facts = { os = "linux", arch = "x86_64" },
    remote_store_spec = { kind = "remote", scheme = "ssh", host = "prod", path = "/tmp/unsafe-remote-store" },
})
local sawRemForbidden = false
for _, r in ipairs(badRemSpecRep.results or {}) do
    if r.target_kind == "remote" and r.status == "FAIL" and r.error_code == "E_FORBIDDEN_HOST_DIR" then
        sawRemForbidden = true
    end
end
check("formal.run_command with unsafe remote --store /tmp/... fails closed with E_FORBIDDEN_HOST_DIR",
    badRemSpecRep.summary.failed == 1 and sawRemForbidden)

-- Remote deploy safety parity in sim_env: forbidden remote store root, path leak, symlink escape, active lease
local wRemSafe = sim_env.new_world({
    remotes = {
        ["bad-tmp"] = { store_root = "/tmp/evil-store" },
        ["good-rem"] = { store_root = "/__gcpkg_sim__/good-rem/store" },
    },
})
local sClean = "/__gcpkg_sim__/stage/clean"
wRemSafe.local_host.vfs.write(sClean .. "/lib/ok.so", "CLEAN_BYTES")
local mClean = wRemSafe.local_host.store:commit_staged("tx-c", "clean-k1", sClean, { name = "ports/clean", portable = true, scope = "store" })
local okBadRem, errBadRem = pcall(function() return wRemSafe:deploy_closure("bad-tmp", { mClean.key }) end)
check("sim_env deploy_closure blocks forbidden remote /tmp store with E_FORBIDDEN_HOST_DIR",
    (not okBadRem) and tostring(errBadRem):find("E_FORBIDDEN_HOST_DIR", 1, true) ~= nil)

local sLeak = "/__gcpkg_sim__/stage/leak"
wRemSafe.local_host.vfs.write(sLeak .. "/lib/pkg.pc", "prefix=" .. wRemSafe.local_host.store.root .. "/pkg/leak-k1")
local mLeak = wRemSafe.local_host.store:commit_staged("tx-l", "leak-k1", sLeak, { name = "ports/leak", portable = true, scope = "store" })
local okLeak, errLeak = pcall(function() return wRemSafe:deploy_closure("good-rem", { mLeak.key }) end)
check("sim_env deploy_closure blocks unrelocated local store path leak with E_STAGING_PATH_LEAK",
    (not okLeak) and tostring(errLeak):find("E_STAGING_PATH_LEAK", 1, true) ~= nil)

local sSym = "/__gcpkg_sim__/stage/sym"
wRemSafe.local_host.vfs.symlink("/etc/passwd", sSym .. "/bin/escape")
local mSym = wRemSafe.local_host.store:commit_staged("tx-s", "sym-k1", sSym, { name = "ports/sym", portable = true, scope = "store" })
local okSym, errSym = pcall(function() return wRemSafe:deploy_closure("good-rem", { mSym.key }) end)
check("sim_env deploy_closure blocks symlink escape with E_SANDBOX_VIOLATION",
    (not okSym) and tostring(errSym):find("E_SANDBOX_VIOLATION", 1, true) ~= nil)

wRemSafe:remote("good-rem").store:acquire_lease(mClean.key, "rem-lease", { pid = 777 })
local okRemLease, errRemLease = pcall(function() return wRemSafe:deploy_closure("good-rem", { mClean.key }) end)
check("sim_env deploy_closure blocks overwrite of leased remote artifact with E_PORT_IN_USE",
    (not okRemLease) and tostring(errRemLease):find("E_PORT_IN_USE", 1, true) ~= nil)

local badCmdRep = formal.run_command("formal-test", emptyIdx, nil, {}, {}, { target_facts = { os = "linux", arch = "x86_64" } })
check("formal.run_command rejects removed standalone 'formal-test' subcommand with E_COMMAND_NOT_INSTALLED",
    badCmdRep.summary.failed == 1 and badCmdRep.results[1].error_code == "E_COMMAND_NOT_INSTALLED")
local okDenyHost, errDenyHost = pcall(function()
    wA.local_host.pkg_db:install("clang-23", "23.1.7", { allow_host_install = false })
end)
check("sim_env pkg_db:install fails closed with E_HOST_MUTATION_FORBIDDEN when allow_host_install=false",
    (not okDenyHost) and tostring(errDenyHost):find("E_HOST_MUTATION_FORBIDDEN", 1, true) ~= nil)

-- 8f. Formal Verification Dangling-Dependency Gate (Anti-Blind-Spot Negative Regression):
-- Mirrors real LLVM bug where transitive subport `llvm/http` declares `default: false` feature
-- `httplib` depending on missing `ports/cpp-httplib--yhirose`!
local dangDir = mk_tmp_dir("dangling")
local rootPDir = dangDir .. "/ports/demo-umbrella"
local subPDir = dangDir .. "/ports/demo-umbrella/http"
os.execute("mkdir -p '" .. rootPDir .. "' '" .. subPDir .. "'")
do
    local f1 = assert(io.open(rootPDir .. "/build.lua", "wb"))
    f1:write("return { build = function() end, formal_install = function() return { scope = 'store', portable = true } end }\n")
    f1:close()
    local f2 = assert(io.open(rootPDir .. "/use.lua", "wb"))
    f2:write("return { consume = function() end, activate = function() end }\n")
    f2:close()
    local f3 = assert(io.open(subPDir .. "/build.lua", "wb"))
    f3:write("return { build = function() end, formal_install = function() return { scope = 'store', portable = true } end }\n")
    f3:close()
    local f4 = assert(io.open(subPDir .. "/use.lua", "wb"))
    f4:write("return { consume = function() end, activate = function() end }\n")
    f4:close()
end
local rootDoc = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo-umbrella",
    version = "1.0.0",
    default_mode = "source",
    modes = {
        source = {
            scope = "store",
            portable = true,
            consume_dependencies = { "ports/demo-umbrella/http" },
        },
    },
}, "demo-umbrella")
local subDoc = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo-umbrella/http",
    version = "1.0.0",
    default_mode = "source",
    modes = {
        source = {
            scope = "store",
            portable = true,
            build_dependencies = {},
        },
    },
    features = {
        httplib = {
            default = false,
            consume_requires = { "ports/nonexistent-httplib--test" },
        },
    },
}, "demo-umbrella/http")
local dangIdx = {
    by_id = {
        ["ports/demo-umbrella"] = { id = "ports/demo-umbrella", dir = rootPDir, family_dir = rootPDir, doc = rootDoc },
        ["ports/demo-umbrella/http"] = { id = "ports/demo-umbrella/http", dir = subPDir, family_dir = rootPDir, doc = subDoc },
    },
    by_cap = {},
    aliases = {},
    roots = { dangDir },
}
local refFindings = graph.check_declared_references(dangIdx, dangIdx.by_id["ports/demo-umbrella/http"])
check("graph.check_declared_references detects missing default:false optional feature port",
    #refFindings == 1 and refFindings[1].target == "ports/nonexistent-httplib--test"
    and refFindings[1].context:find("default=false", 1, true) ~= nil)
local dangInstallRep = formal.run_command("install", dangIdx, nil, { "ports/demo-umbrella" }, {}, {
    target_facts = { os = "linux", arch = "x86_64" },
})
check("formal.run_command('install') FAILS with E_FORMAL_DANGLING_DEPENDENCY on transitive subport default:false missing port",
    dangInstallRep.summary.failed == 1
    and dangInstallRep.results[1].error_code == "E_FORMAL_DANGLING_DEPENDENCY"
    and tostring(dangInstallRep.results[1].error_message):find("ports/nonexistent-httplib--test", 1, true) ~= nil,
    tostring(dangInstallRep.results[1] and dangInstallRep.results[1].error_message))
local dangCheckRep = formal.run_command("check", dangIdx, nil, {}, {}, {
    target_facts = { os = "linux", arch = "x86_64" },
})
check("formal.run_command('check') FAILS with E_FORMAL_DANGLING_DEPENDENCY on dangling port reference",
    dangCheckRep.summary.failed == 1
    and dangCheckRep.results[1].error_code == "E_FORMAL_DANGLING_DEPENDENCY",
    tostring(dangCheckRep.results[1] and dangCheckRep.results[1].error_message))

-- 11. Pure microkernel `examples:` metadata parsing, validation & `graph.search_examples`
local exDocA = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo/alpha",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { scope = "store", portable = true } },
    examples = {
        {
            id = "link-auditor",
            path = "examples/link-auditor",
            title = "RFC3986 Link & Redirect Auditor",
            description = "Parses sitemaps and audits URL normalization, query canonicalization, and security rules.",
            tags = { "url", "audit", "rfc3986" },
            uses = { "ports/zlib--madler/libz" },
            min_loc = 500,
        },
    },
}, "demo/alpha")
local exDocB = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo/beta",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { scope = "store", portable = true } },
    no_example_reason = "L0 header-only config layer with no standalone runtime symbols",
}, "demo/beta")
local exDocC = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo/gamma",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { scope = "store", portable = true } },
}, "demo/gamma")
local exDocBad = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo/bad",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { scope = "store", portable = true } },
    examples = {
        { id = "dup", path = "../escape", description = "" },
        { id = "dup", path = "examples/ok", description = "valid desc" },
    },
}, "demo/bad")
check("features.validate accepts valid examples metadata", #features.validate(exDocA) == 0)
local badExErrs = features.validate(exDocBad)
check("features.validate rejects escaping example path, empty description, and duplicate id",
    #badExErrs >= 3, table.concat(badExErrs, " | "))
local exIdx = {
    by_id = {
        ["ports/demo/alpha"] = { id = "ports/demo/alpha", rel_id = "demo/alpha", root_name = "ports", dir = "/fake/alpha", doc = exDocA },
        ["ports/demo/beta"]  = { id = "ports/demo/beta",  rel_id = "demo/beta",  root_name = "ports", dir = "/fake/beta",  doc = exDocB },
        ["ports/demo/gamma"] = { id = "ports/demo/gamma", rel_id = "demo/gamma", root_name = "ports", dir = "/fake/gamma", doc = exDocC },
    },
    by_cap = {},
    aliases = {},
    roots = {},
}
local hitsQuery = graph.search_examples(exIdx, "sitemap normalization")
check("graph.search_examples matches functional description keywords",
    #hitsQuery == 1 and hitsQuery[1].id == "link-auditor" and hitsQuery[1].port_id == "ports/demo/alpha")
local hitsTag = graph.search_examples(exIdx, "", { tag = "rfc3986" })
check("graph.search_examples filters by --tag",
    #hitsTag == 1 and hitsTag[1].id == "link-auditor")
local hitsUses = graph.search_examples(exIdx, "zlib")
check("graph.search_examples matches third-party uses metadata",
    #hitsUses == 1 and hitsUses[1].id == "link-auditor")
local hitsMissing = graph.search_examples(exIdx, "", { missing = true })
check("graph.search_examples --missing reports ONLY ports lacking both examples and no_example_reason",
    #hitsMissing == 1 and hitsMissing[1].port_id == "ports/demo/gamma")

-- Cleanup temp dirs
os.execute("rm -rf '" .. tmpDir .. "' '" .. mechDir .. "' '" .. visRoot .. "' '" .. stDir .. "' '" .. dangDir .. "'")

print(string.format("test_microkernel_contracts: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
