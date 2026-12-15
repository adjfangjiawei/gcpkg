-- Pure in-memory Lua 5.4 unit test suite for Boundary #87:
--   1. Hardened least-privilege sandbox (`lua/gcpkg/sandbox.lua`)
--   2. Operation safety verifier & `--safe` trace/confirmation interceptor (`lua/gcpkg/safety.lua`)
--   3. Full-visibility Store audit (`lua/gcpkg/inspect.lua`: bins, dirs, perms, safety)
--   4. Port-First runtime & hw plugins (`plugins/runtime/libc++`, `plugins/hw/vulkan`)
--
-- Run (from repo root):
--   lua5.4 tests/test_safety_and_audit.lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

-- Minimal in-memory mock of `gcpkg.sys` (pure unit test, zero external processes/host touches).
local mockFiles = {}
local mockDirs = {}
local mockSymlinks = {}
local mockExec = {}

local function normP(p)
    return (tostring(p or ""):gsub("\\", "/"):gsub("/+$", ""))
end

-- Minimal in-memory pure-Lua JSON & YAML helpers for standalone `lua5.4` test runner.
local function mock_json_encode(v)
    local t = type(v)
    if v == nil then return "null" end
    if t == "boolean" then return v and "true" or "false" end
    if t == "number" then return tostring(v) end
    if t == "string" then
        return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r') .. '"'
    end
    if t == "table" then
        local isArr = (#v > 0)
        if not isArr then
            for k in pairs(v) do if type(k) ~= "number" then isArr = false; break end end
        end
        local parts = {}
        if isArr then
            for i = 1, #v do parts[i] = mock_json_encode(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            for k, val in pairs(v) do
                parts[#parts + 1] = mock_json_encode(tostring(k)) .. ":" .. mock_json_encode(val)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

local function mock_json_decode(s)
    local i, n = 1, #s
    local function skip() while i <= n and s:sub(i, i):match("%s") do i = i + 1 end end
    local parse_val
    local function parse_str()
        i = i + 1
        local out = {}
        while i <= n do
            local c = s:sub(i, i)
            if c == '"' then i = i + 1; return table.concat(out) end
            if c == '\\' then
                i = i + 1; local e = s:sub(i, i)
                out[#out + 1] = (e == "n" and "\n") or (e == "r" and "\r") or (e == "t" and "\t") or e
            else
                out[#out + 1] = c
            end
            i = i + 1
        end
        return table.concat(out)
    end
    parse_val = function()
        skip()
        local c = s:sub(i, i)
        if c == '"' then return parse_str()
        elseif c == '{' then
            i = i + 1; local obj = {}; skip()
            if s:sub(i, i) == '}' then i = i + 1; return obj end
            while i <= n do
                skip(); local k = parse_str(); skip(); i = i + 1
                obj[k] = parse_val(); skip()
                local sep = s:sub(i, i); i = i + 1
                if sep == '}' then break end
            end
            return obj
        elseif c == '[' then
            i = i + 1; local arr = {}; skip()
            if s:sub(i, i) == ']' then i = i + 1; return arr end
            while i <= n do
                arr[#arr + 1] = parse_val(); skip()
                local sep = s:sub(i, i); i = i + 1
                if sep == ']' then break end
            end
            return arr
        elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
        elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
        else
            local num = s:sub(i):match("^%-?%d+%.?%d*")
            i = i + #(num or "")
            return tonumber(num)
        end
    end
    return parse_val()
end

local function mock_yaml_scalar(raw)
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

local function mock_yaml_parse(text)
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
                parent[#parent + 1] = mock_yaml_scalar(item)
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
                        parent[k] = mock_yaml_scalar(v)
                    end
                end
            end
        end
    end
    return root
end

_G.gcpkg = {
    version = "test-0.1",
    sys = {
        os = function() return "linux" end,
        arch = function() return "x86_64" end,
        path_sep = function() return ":" end,
        getenv = function() return nil end,
        stdin_isatty = function() return false end,
        cwd = function() return "/mock-cwd" end,
        json_encode = function(v) return mock_json_encode(v) end,
        json_decode = function(s) return mock_json_decode(s) end,
        yaml_parse = function(s) return mock_yaml_parse(s) end,
        isfile = function(p) return mockFiles[normP(p)] ~= nil end,
        isdir = function(p) return mockDirs[normP(p)] == true end,
        exists = function(p)
            local np = normP(p)
            return mockFiles[np] ~= nil or mockDirs[np] == true or mockSymlinks[np] ~= nil
        end,
        is_symlink = function(p) return mockSymlinks[normP(p)] ~= nil end,
        readlink = function(p) return mockSymlinks[normP(p)] end,
        realpath = function(p)
            local np = normP(p)
            return mockSymlinks[np] or np
        end,
        is_executable = function(p) return mockExec[normP(p)] == true end,
        read = function(p) return mockFiles[normP(p)] end,
        write = function(p, d) mockFiles[normP(p)] = tostring(d or "") end,
        mkdirs = function(p) mockDirs[normP(p)] = true end,
        listdir = function(p)
            local np = normP(p)
            local prefix = np .. "/"
            local seen, out = {}, {}
            local function scan(tbl)
                for k in pairs(tbl) do
                    if k:sub(1, #prefix) == prefix then
                        local rest = k:sub(#prefix + 1)
                        local first = rest:match("^([^/]+)")
                        if first and not seen[first] then
                            seen[first] = true
                            out[#out + 1] = first
                        end
                    end
                end
            end
            scan(mockFiles); scan(mockDirs); scan(mockSymlinks)
            table.sort(out)
            return out
        end,
        size = function(p) local s = mockFiles[normP(p)]; return s and #s or 0 end,
        mtime = function() return 0 end,
        sha256_str = function(s) return string.rep("a", 64) end,
        sha256_file = function() return string.rep("a", 64) end,
        canonical_encode_v1 = function(v) return tostring(v) end,
    },
}

local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local inspect = require("gcpkg.inspect")
local json = require("gcpkg.json")

local passed = 0
local function check(cond, msg)
    if not cond then error("ASSERTION FAILED: " .. tostring(msg), 2) end
    passed = passed + 1
end

-------------------------------------------------------------------------------
-- 0. Pure Structural Microkernel Invariants + Declarative YAML Policy Loading
-------------------------------------------------------------------------------
do
    safety.clear_policies()
    check(safety.has_policies() == false, "fresh safety module has zero hardcoded OS policies")
    check(safety.is_protected_system_path("/") == true, "structural invariant blocks '/' even with zero OS policies")
    check(safety.is_protected_system_path("C:/") == true, "structural invariant blocks bare drive root even with zero OS policies")
    check(not pcall(safety.validate_remote_store_path, "/opt/store/../../etc"), "structural invariant blocks '..' traversal")

    -- Load REAL declarative OS safety policies from plugins/os/*/facts.yaml (zero hardcoded tables in Lua!)
    for _, osName in ipairs({ "linux", "windows", "macos", "freebsd", "android" }) do
        local fp = "plugins/os/" .. osName .. "/facts.yaml"
        local raw = assert(io.open(fp, "rb")):read("*a")
        local doc = mock_yaml_parse(raw)
        if doc.os then
            safety.register_os_hints(doc.os, {
                posix = doc.posix,
                lib_path_var = doc.lib_path_var,
                executable_extensions = doc.executable_extensions,
            })
        end
        if type(doc.safety_policy) == "table" then
            safety.register_policy(doc.safety_policy, fp)
        end
    end
    check(safety.has_policies() == true, "declarative OS safety policies loaded from plugins/os/*/facts.yaml")
    check(safety.get_lib_path_var("linux") == "LD_LIBRARY_PATH", "linux lib_path_var from facts.yaml")
    check(safety.get_lib_path_var("macos") == "DYLD_LIBRARY_PATH", "macos lib_path_var from facts.yaml")
    check(safety.get_lib_path_var("windows") == "PATH", "windows lib_path_var from facts.yaml")
end

-------------------------------------------------------------------------------
-- 1. Hardened Sandbox Least-Privilege Tests
-------------------------------------------------------------------------------
do
    -- 1a. host.hardware.probe MUST NEVER grant unrestricted_read or allow_external_symlink!
    local p = sandbox.synthesize_permissions({
        fs_read = { "/proc/driver/nvidia/version" },
        host_caps = { "host.hardware.probe" },
    }, {}, nil, { owner_id = "plugins/hw/cuda" })
    check(p.unrestricted_read == false, "host.hardware.probe must NOT grant unrestricted_read")
    check(p.allow_external_symlink == false, "host.hardware.probe must NOT grant allow_external_symlink")
    check(p.is_authorized_channel == false, "plugins/hw/cuda is not an external channel")

    -- 1b. Non-channel port requesting fs_read="*" MUST be rejected with E_PERMISSION_DENIED!
    local okBad, errBad = pcall(sandbox.synthesize_permissions, { fs_read = "*" }, {}, nil, { owner_id = "ports/rogue" })
    check(not okBad and tostring(errBad):find("E_PERMISSION_DENIED", 1, true) ~= nil,
        "non-channel fs_read='*' must fail with E_PERMISSION_DENIED, got: " .. tostring(errBad))

    -- 1c. Authorized plugins/channels/* requesting fs_read="*" succeeds and emits MEDIUM [HOST-DIR-ACCESS] warning
    sandbox.clear_host_dir_access_warnings()
    local chP = sandbox.synthesize_permissions({
        fs_read = "*",
        allow_external_symlink = true,
    }, {}, nil, { owner_id = "plugins/channels/external" })
    check(chP.unrestricted_read == true, "authorized channel gets unrestricted_read")
    check(chP.allow_external_symlink == true, "explicit allow_external_symlink allowed")
    check(chP.is_authorized_channel == true, "channel recognized as authorized")

    -- 1d. Permanently banned host directories (/tmp, /var/tmp, /root/.cache) can NEVER be requested!
    for _, bannedDir in ipairs({ "/tmp", "/tmp/sub", "/var/tmp/x", "/root/.cache", "/root/.cache/clang" }) do
        local okR, errR = pcall(sandbox.synthesize_permissions, { fs_read = { bannedDir } }, {}, nil, { owner_id = "ports/bad-read" })
        check(not okR and tostring(errR):find("E_FORBIDDEN_HOST_DIR", 1, true) ~= nil,
            "requesting fs_read on banned '" .. bannedDir .. "' must fail with E_FORBIDDEN_HOST_DIR, got: " .. tostring(errR))
        local okW, errW = pcall(sandbox.synthesize_permissions, { fs_write = { bannedDir } }, {}, nil, { owner_id = "ports/bad-write" })
        check(not okW and tostring(errW):find("E_FORBIDDEN_HOST_DIR", 1, true) ~= nil,
            "requesting fs_write on banned '" .. bannedDir .. "' must fail with E_FORBIDDEN_HOST_DIR, got: " .. tostring(errW))
    end

    -- 1e. External directory permissions are STRICTLY restricted to conventional system installation dirs!
    for _, nonSysDir in ipairs({ "/", "/root", "/root/data", "/home/alice", "/mnt/c/Users/bob", "/srv/random" }) do
        local okNS, errNS = pcall(sandbox.synthesize_permissions, { fs_read = { nonSysDir } }, {}, nil, { owner_id = "ports/non-sys" })
        check(not okNS and tostring(errNS):find("E_PERMISSION_DENIED", 1, true) ~= nil,
            "non-conventional external dir '" .. nonSysDir .. "' must fail with E_PERMISSION_DENIED, got: " .. tostring(errNS))
    end

    -- 1f. Conventional system dir requests emit explicit risk-graded [HOST-DIR-ACCESS] warnings (LOW/MEDIUM/HIGH/CRITICAL)
    sandbox.clear_host_dir_access_warnings()
    sandbox.synthesize_permissions({ fs_read = { "/proc/cpuinfo" } }, {}, nil, { owner_id = "plugins/arch/x86_64" })
    sandbox.synthesize_permissions({ fs_read = { "/usr/lib" } }, {}, nil, { owner_id = "plugins/runtime/glibc" })
    sandbox.synthesize_permissions({ fs_write = { "/opt/custom-tool" } }, {}, nil, { owner_id = "ports/sys-opt" })
    sandbox.synthesize_permissions({ fs_write = { "/etc/custom.conf" }, host_mutate = true }, {}, { host_mutate = true }, { owner_id = "ports/sys-etc" })
    local warns = sandbox.get_host_dir_access_warnings()
    local sawRisk = {}
    for _, w in ipairs(warns) do
        sawRisk[w.port .. "|" .. w.action .. "|" .. w.path] = w.risk
    end
    check(sawRisk["plugins/arch/x86_64|READ|/proc/cpuinfo"] == "LOW", "proc read classified LOW risk")
    check(sawRisk["plugins/runtime/glibc|READ|/usr/lib"] == "MEDIUM", "usr/lib read classified MEDIUM risk")
    check(sawRisk["ports/sys-opt|WRITE|/opt/custom-tool"] == "HIGH", "/opt write classified HIGH risk")
    check(sawRisk["ports/sys-etc|WRITE|/etc/custom.conf"] == "CRITICAL", "/etc write classified CRITICAL risk")
    check(sawRisk["ports/sys-etc|HOST_MUTATE|<system>"] == "CRITICAL", "host_mutate classified CRITICAL risk")
end

-------------------------------------------------------------------------------
-- 2. Operation Safety Verifier & `--safe` Trace/Confirmation Interceptor Tests
-------------------------------------------------------------------------------
do
    safety.configure({ safe = false, store_root = "/mock-store", reset = true })

    -- 2a. Always hard-blocks catastrophic `rm -rf /` even with --safe OFF
    local okRm, errRm = pcall(safety.guard_exec, { "rm", "-rf", "/" }, { clean_env = true })
    check(not okRm and tostring(errRm):find("E_UNSAFE_OPERATION_BLOCKED", 1, true) ~= nil,
        "rm -rf / must ALWAYS be hard-blocked: " .. tostring(errRm))

    -- 2b. Always hard-blocks sensitive host READS (/etc/shadow, ~/.ssh/id_rsa, /proc/1/environ, SAM) even with --safe OFF!
    for _, sensPath in ipairs({ "/etc/shadow", "/home/alice/.ssh/id_rsa", "/proc/1/environ", "C:/Windows/System32/config/SAM" }) do
        local okSens, errSens = pcall(safety.guard_fs, "read", sensPath)
        check(not okSens and tostring(errSens):find("E_UNSAFE_OPERATION_BLOCKED", 1, true) ~= nil,
            "sensitive read '" .. sensPath .. "' must ALWAYS be hard-blocked: " .. tostring(errSens))
    end
    local okCat, errCat = pcall(safety.guard_exec, { "cat", "/etc/shadow" }, { clean_env = true })
    check(not okCat and tostring(errCat):find("E_UNSAFE_OPERATION_BLOCKED", 1, true) ~= nil,
        "exec reading /etc/shadow must ALWAYS be hard-blocked: " .. tostring(errCat))

    -- 2c. Always hard-blocks unauthorized `sudo` when port did not declare mutates_host
    safety.push_context({ port = "ports/demo", mode = "source", mutates_host = false, store_root = "/mock-store" })
    local okSudo, errSudo = pcall(safety.guard_exec, { "sudo", "apt", "install", "foo" }, { clean_env = true })
    safety.pop_context()
    check(not okSudo and tostring(errSudo):find("E_UNSAFE_OPERATION_BLOCKED", 1, true) ~= nil,
        "unauthorized sudo must ALWAYS be hard-blocked: " .. tostring(errSudo))

    -- 2d. `--safe` mode intercepts BOTH host system READS and host system EXEC/WRITES, captures trace, and respects [n]/[y]/[a]
    local capturedEvents = {}
    local nextAnswer = "n"
    safety.configure({
        safe = true,
        store_root = "/mock-store",
        reset = true,
        prompt_fn = function(ev)
            capturedEvents[#capturedEvents + 1] = ev
            return nextAnswer
        end,
    })

    -- Store-internal command & Store-internal read MUST NOT trigger prompt!
    safety.push_context({ port = "ports/zlib", mode = "source", key = "zlib-1", mutates_host = false, store_root = "/mock-store" })
    local okStore = pcall(safety.guard_exec,
        { "/mock-store/pkg/clang-1/bin/clang", "-c", "/mock-store/build/a.c" },
        { resolved_prog = "/mock-store/pkg/clang-1/bin/clang", clean_env = true, allowed_exec_roots = { "/mock-store" } })
    local okStoreRead = pcall(safety.guard_fs, "read", "/mock-store/pkg/zlib-1/include/zlib.h")
    check(okStore == true and okStoreRead == true and #capturedEvents == 0, "Store-internal exec & read must pass silently in --safe mode")

    -- Reading host system file outside Store in `--safe` mode MUST be intercepted + traced + denied on 'n'!
    nextAnswer = "n"
    local okHostRead, errHostRead = pcall(safety.guard_fs, "read", "/etc/os-release")
    check(not okHostRead and tostring(errHostRead):find("E_SAFE_MODE_DENIED", 1, true) ~= nil,
        "--safe must intercept and deny unconfirmed host read: " .. tostring(errHostRead))
    check(#capturedEvents == 1 and capturedEvents[1].action == "FS_READ" and capturedEvents[1].target == "/etc/os-release",
        "--safe host read trace records FS_READ and exact target path")

    -- Host-mutating `apt-get` triggers intercept + trace + DENY on "n"
    nextAnswer = "n"
    local okDeny, errDeny = pcall(safety.guard_exec,
        { "/usr/bin/apt-get", "install", "-y", "libfoo-dev" },
        { resolved_prog = "/usr/bin/apt-get", clean_env = false })
    check(not okDeny and tostring(errDeny):find("E_SAFE_MODE_DENIED", 1, true) ~= nil,
        "--safe must deny on 'n': " .. tostring(errDeny))
    check(#capturedEvents == 2, "intercepted event recorded")
    check(capturedEvents[2].port == "ports/zlib", "trace records owning port")
    check(capturedEvents[2].tier == "HOST_MUTATION_PRIVILEGED", "apt-get classified as HOST_MUTATION_PRIVILEGED")
    check(type(capturedEvents[2].stack) == "string" and #capturedEvents[2].stack > 0, "trace includes Lua stack traceback")

    -- Allow once on "y"
    nextAnswer = "y"
    local okOnce = pcall(safety.guard_exec, { "/usr/bin/apt-get", "update" }, { resolved_prog = "/usr/bin/apt-get", clean_env = false })
    check(okOnce == true and #capturedEvents == 3, "--safe allows once on 'y'")

    -- Allow port for session on "a" (next call for same port does not prompt again!)
    nextAnswer = "a"
    local okSess1 = pcall(safety.guard_exec, { "/usr/bin/apt-get", "install", "bar" }, { resolved_prog = "/usr/bin/apt-get", clean_env = false })
    local okSess2 = pcall(safety.guard_exec, { "/usr/bin/apt-get", "install", "baz" }, { resolved_prog = "/usr/bin/apt-get", clean_env = false })
    check(okSess1 == true and okSess2 == true and #capturedEvents == 4, "--safe session allow suppresses repeat prompts for same port")
    safety.pop_context()

    -- Pre-flight plan audit scores store-only LOW vs host-mutating HIGH/CRITICAL
    local rep = safety.audit_plan({
        order = {
            { port_id = "ports/zlib", mode = "source", scope = "store", permissions = { exec = true } },
            { port_id = "ports/curl", mode = "apt", scope = "system", mutates_host = true, permissions = { host_mutate = true, fs_read = "*" } },
        },
    })
    check(rep.total_nodes == 2 and rep.risky_count == 1, "plan safety audit flags 1 risky node out of 2")
    check(rep.findings[1].risk_level == "LOW", "store-only node is LOW risk")
    check(rep.findings[2].risk_level == "CRITICAL", "host-mutating wildcard channel node is CRITICAL risk")

    -- 2e. Remote Store Safety Protection Parity (identical bans + --safe trace/confirm on remote targets!)
    for _, badRem in ipairs({ "/tmp/gcpkg-store", "/var/tmp/store", "/root/.cache/gcpkg" }) do
        local okR, errR = pcall(safety.validate_remote_store_path, badRem)
        check(not okR and tostring(errR):find("E_FORBIDDEN_HOST_DIR", 1, true) ~= nil,
            "remote store path '" .. badRem .. "' must fail with E_FORBIDDEN_HOST_DIR, got: " .. tostring(errR))
    end
    for _, protRem in ipairs({ "/", "/etc", "/etc/gcpkg", "/usr", "/bin", "/etc/shadow", "C:/Windows/System32" }) do
        local okP, errP = pcall(safety.validate_remote_store_path, protRem)
        check(not okP and tostring(errP):find("E_UNSAFE_OPERATION_BLOCKED", 1, true) ~= nil,
            "remote protected path '" .. protRem .. "' must fail with E_UNSAFE_OPERATION_BLOCKED, got: " .. tostring(errP))
    end
    for _, escRem in ipairs({ "/opt/store/../../etc", "relative/store", "/opt/store\nrm -rf /" }) do
        local okE, errE = pcall(safety.validate_remote_store_path, escRem)
        check(not okE and tostring(errE):find("E_SANDBOX_VIOLATION", 1, true) ~= nil,
            "remote traversal/malformed path '" .. escRem .. "' must fail with E_SANDBOX_VIOLATION, got: " .. tostring(errE))
    end
    check(pcall(safety.validate_remote_store_path, "/opt/gcpkg-store") == true, "clean remote store path /opt/gcpkg-store accepted")
    check(pcall(safety.validate_remote_store_path, "/", { allow_rpc_root = true }) == true, "RPC root '/' accepted only with allow_rpc_root=true")

    local remEvents = {}
    local remAnswer = "n"
    safety.configure({
        safe = true,
        store_root = "/mock-store",
        reset = true,
        prompt_fn = function(ev)
            remEvents[#remEvents + 1] = ev
            return remAnswer
        end,
    })
    local okRemDeny, errRemDeny = pcall(safety.guard_remote_op, "push", { scheme = "ssh", host = "prod", path = "/opt/gcpkg-store" }, {})
    check(not okRemDeny and tostring(errRemDeny):find("E_SAFE_MODE_DENIED", 1, true) ~= nil,
        "--safe must intercept and deny unconfirmed remote op: " .. tostring(errRemDeny))
    check(#remEvents == 1 and remEvents[1].action == "REMOTE_PUSH", "--safe remote trace records REMOTE_PUSH")
    remAnswer = "y"
    local okRemAllow = pcall(safety.guard_remote_op, "push", { scheme = "ssh", host = "prod", path = "/opt/gcpkg-store" }, {})
    check(okRemAllow == true and #remEvents == 2, "--safe allows remote op on 'y'")
    safety.configure({ safe = false, reset = true })
end

-------------------------------------------------------------------------------
-- 3. Full-Visibility Store Audit Tests (`audit_bins`, `audit_dirs`, `audit_perms`, `audit_safety`)
-------------------------------------------------------------------------------
do
    local stRoot = "/mock-store"
    local st = {
        root = stRoot,
        store_id = "mock-store-01",
        pkg = stRoot .. "/pkg",
        manifest = stRoot .. "/manifest",
        cache = stRoot .. "/cache",
        src = stRoot .. "/src",
        build = stRoot .. "/build",
        logs = stRoot .. "/logs",
        work = stRoot .. "/.gcpkg/work",
        meta = stRoot .. "/.gcpkg",
    }
    mockDirs[st.root] = true; mockDirs[st.pkg] = true; mockDirs[st.manifest] = true
    mockDirs[st.meta] = true; mockDirs[st.cache] = true; mockDirs[st.logs] = true

    -- Artifact 1: Store-built `ports/7zip--ip7zip` (source mode)
    local kStore = "7zip-26.06.1-src-aaa"
    local pStore = st.pkg .. "/" .. kStore
    mockDirs[pStore] = true; mockDirs[pStore .. "/bin"] = true; mockDirs[pStore .. "/share/gcpkg"] = true
    mockFiles[pStore .. "/bin/7zz"] = "ELF"
    mockExec[pStore .. "/bin/7zz"] = true
    mockFiles[st.manifest .. "/" .. kStore .. ".json"] = json.encode({
        key = kStore,
        name = "ports/7zip--ip7zip",
        version = "26.06.1",
        mode = "source",
        scope = "store",
        prefix = pStore,
        binaries = { pStore .. "/bin" },
        permissions = { exec = true },
        effective_permissions = { exec = true, net = false, host_mutate = false, isolation = "subprocess", allow_external_symlink = false, unrestricted_read = false },
    })

    -- Artifact 2: Host-system `ports/7zip--ip7zip` (external mode pointing to /usr/bin/7z)
    local kSys = "7zip-23.01-ext-bbb"
    local pSys = st.pkg .. "/" .. kSys
    mockDirs[pSys] = true; mockDirs[pSys .. "/bin"] = true
    mockSymlinks[pSys .. "/bin/7z"] = "/usr/bin/7z"
    mockExec[pSys .. "/bin/7z"] = true
    mockFiles[st.manifest .. "/" .. kSys .. ".json"] = json.encode({
        key = kSys,
        name = "ports/7zip--ip7zip",
        actual_version = "23.01",
        version = "26.06.1",
        mode = "external",
        scope = "system",
        prefix = pSys,
        binaries = { pSys .. "/bin" },
        bin_map = { ["7z"] = "/usr/bin/7z" },
        external_origin = "/usr",
        liveness_paths = { "/usr/bin/7z" },
        permissions = {},
        effective_permissions = { exec = false, net = false, host_mutate = false, isolation = "subprocess", allow_external_symlink = true, unrestricted_read = false },
    })

    local binsRep = inspect.audit_bins(st)
    check(binsRep.total == 2, "audit_bins found both commands (got " .. tostring(binsRep.total) .. ")")
    check(binsRep.store_count == 1 and binsRep.system_count == 1, "audit_bins distinguishes 1 store vs 1 system")
    local sawStore, sawSystem = false, false
    for _, c in ipairs(binsRep.commands) do
        if c.command == "7zz" then
            check(c.source == "store" and c.port == "ports/7zip--ip7zip", "7zz attributed to store")
            sawStore = true
        elseif c.command == "7z" then
            check(c.source == "system" and c.port == "ports/7zip--ip7zip" and c.host_target == "/usr/bin/7z",
                "system 7z explicitly names owning port and /usr/bin/7z host target")
            sawSystem = true
        end
    end
    check(sawStore and sawSystem, "both store and system commands verified")

    local dirsRep = inspect.audit_dirs(st)
    check(dirsRep.total_store_dirs >= 10, "audit_dirs lists all Store infrastructure directory types")
    check(dirsRep.total_artifact_dirs >= 4, "audit_dirs lists typed artifact directories")

    local permsRep = inspect.audit_perms(st)
    check(permsRep.total == 2, "audit_perms covers all 2 managed artifacts")

    local safetyRep = inspect.audit_safety(st)
    check(safetyRep.counts.LOW == 1 and safetyRep.counts.HIGH == 1,
        "audit_safety classifies store artifact LOW and external symlink system artifact HIGH")
end

-------------------------------------------------------------------------------
-- 4. Port-First Runtime (`libc++`) & Hardware (`vulkan`) Plugin Tests
-------------------------------------------------------------------------------
do
    -- Load plugins/runtime/libc++/plugin.lua with a Store-provided `ports/llvm-project/libcxx`
    local libcxxPrefix = "/mock-store/pkg/libcxx-1"
    mockDirs[libcxxPrefix] = true
    mockDirs[libcxxPrefix .. "/include/c++/v1"] = true
    mockDirs[libcxxPrefix .. "/lib"] = true
    local plugPrefix = "/mock-store/pkg/plug-libcxx"
    local realLibcxxFacts = assert(io.open("plugins/runtime/libc++/facts.yaml", "rb")):read("*a")
    mockFiles[plugPrefix .. "/share/gcpkg/facts.yaml"] = realLibcxxFacts

    local fakeScope = {
        fs = function() return _G.gcpkg.sys end,
        select_service = function(_, name)
            if name == "os" then return { facts = { os = "linux" } } end
            return nil
        end,
        dep = function(_, id)
            if id == "ports/llvm-project/libcxx" then return { prefix = libcxxPrefix, libdirs = { libcxxPrefix .. "/lib" } } end
            return nil
        end,
    }
    local libcxxPlug = dofile("plugins/runtime/libc++/plugin.lua").init(fakeScope, { prefix = plugPrefix })
    local cflags = libcxxPlug.api.cxx_flags()
    local lflags = libcxxPlug.api.link_flags()
    check(table.concat(cflags, " "):find("-nostdinc++", 1, true) ~= nil, "libc++ cxx_flags injects Store -nostdinc++")
    check(table.concat(lflags, " "):find("-L" .. libcxxPrefix .. "/lib", 1, true) ~= nil, "libc++ link_flags injects Store -L")
    local hostProbe = libcxxPlug.abi_axes[1].probe_host()
    check(hostProbe.has_libcxx == true and hostProbe.provider == "store", "libc++ probe_host prioritizes Store port")
    local diags = libcxxPlug.abi_axes[1].compare_host({ stdlib = "libc++" }, { stdlib = "libstdc++", has_libcxx = false })
    check(#diags == 0, "Store-provided libc++ passes compare_host even when host /usr/lib has NO libc++!")

    -- Load plugins/hw/vulkan/plugin.lua with Store-provided `ports/vulkan--khronosgroup`
    local vkPlugPrefix = "/mock-store/pkg/plug-vk"
    mockFiles[vkPlugPrefix .. "/share/gcpkg/facts.yaml"] = "hw: vulkan\nicd_dirs: []\nsoname_patterns:\n  - '^libvulkan%.so'\n"
    local vkScope = {
        fs = function() return _G.gcpkg.sys end,
        select_service = function() return nil end,
        dep = function(_, id)
            if id == "ports/vulkan--khronosgroup" then return { prefix = "/mock-store/pkg/vk-loader-1" } end
            return nil
        end,
    }
    local vkPlug = dofile("plugins/hw/vulkan/plugin.lua").init(vkScope, { prefix = vkPlugPrefix })
    local vkHost = vkPlug.abi_axes[1].probe_host()
    check(vkHost.has_loader == true and vkHost.loader_provider == "store", "hw/vulkan prioritizes Store vulkan loader")
    local vkDiags = vkPlug.abi_axes[1].compare_host({ uses_vulkan = true, needed = { "libvulkan.so.1" } }, { has_loader = false, icd_count = 0 })
    check(#vkDiags == 0, "Store-provided Vulkan loader passes compare_host even when host /usr/lib has NO libvulkan!")
end

-------------------------------------------------------------------------------
-- 5. Runtime Atomic Granularity Contract (Cohesive Functional Atoms + Explicit `max_sources` Gate)
-------------------------------------------------------------------------------
do
    local atomicFactory = dofile("plugins/recipe/atomic.lua")
    local atomic = atomicFactory({ fs = function() return _G.gcpkg.sys end }, {
        target_profile = function() return { os = "linux", arch = "x86_64" } end,
        compiler = function() error("reached_direct_cc_as_expected") end,
    })
    local sixSources = { "a.c", "b.c", "c.c", "d.c", "e.c", "f.c" }
    local fakeCtx = {
        port_id = "ports/demo/cohesive",
        doc = { raw = {} },
        fs = _G.gcpkg.sys,
        build_dir = "/mock-store/work/demo",
        work_dir = "/mock-store/work/demo",
        prefix = "/mock-store/pkg/demo",
        use = function() error("reached_cmake_as_expected") end,
    }
    -- 5a. Cohesive multi-file functional atoms are NOT blocked by an arbitrary 5-file wall
    local okCoh, errCoh = pcall(atomic.build_atomic_lib, fakeCtx, {
        lib_name = "demo_cohesive",
        sources = sixSources,
    })
    check(not okCoh and tostring(errCoh):find("reached_direct_cc_as_expected", 1, true) ~= nil,
        "cohesive multi-file functional atom must proceed to direct cc build without arbitrary 5-file wall, got: " .. tostring(errCoh))
    local okCohCm, errCohCm = pcall(atomic.build_atomic_lib, fakeCtx, {
        lib_name = "demo_cohesive_cm",
        sources = sixSources,
        use_cmake = true,
    })
    check(not okCohCm and tostring(errCohCm):find("reached_cmake_as_expected", 1, true) ~= nil,
        "cohesive multi-file functional atom with use_cmake=true must proceed to cmake, got: " .. tostring(errCohCm))

    -- 5b. Explicit `max_sources` budget hard-crashes build_atomic_lib with E_ATOMIC_BLOATED_UNIT
    local okLib, errLib = pcall(atomic.build_atomic_lib, fakeCtx, {
        lib_name = "demo_bloated",
        sources = sixSources,
        max_sources = 4,
    })
    check(not okLib and tostring(errLib):find("E_ATOMIC_BLOATED_UNIT", 1, true) ~= nil,
        "build_atomic_lib exceeding explicit max_sources must hard-crash with E_ATOMIC_BLOATED_UNIT, got: " .. tostring(errLib))

    -- 5c. Explicit `max_sources` budget hard-crashes build_atomic_exe with E_ATOMIC_BLOATED_UNIT
    local okExe, errExe = pcall(atomic.build_atomic_exe, fakeCtx, {
        exe_name = "demo_bloated_cli",
        sources = sixSources,
        max_sources = 4,
    })
    check(not okExe and tostring(errExe):find("E_ATOMIC_BLOATED_UNIT", 1, true) ~= nil,
        "build_atomic_exe exceeding explicit max_sources must hard-crash with E_ATOMIC_BLOATED_UNIT, got: " .. tostring(errExe))
end

-------------------------------------------------------------------------------
-- 6. Pluggable Policy Plugin (`plugins/policy/atomic`) — All 5 E_ATOMIC_* Codes
-------------------------------------------------------------------------------
do
    local polChunk = assert(loadfile("plugins/policy/atomic/plugin.lua"))()
    local fakeFs = {
        files = {
            ["/p/a/build.lua"] = 'return { build = function() local sources = {"a.c","b.c","c.c","d.c","e.c","f.c"} end }',
            ["/p/a/features.yaml"] = "schema: 2\n",
            ["/p/b/build.lua"] = 'return { post_install = function(ctx) fs.rm(ctx.prefix .. "/x") end, build = function() local sources = {"a.c"} end }',
            ["/p/b/features.yaml"] = "args:\n  - -DFOO_BUNDLED=ON\n",
            ["/p/c/build.lua"] = 'return { build = function() ctx.exec({"./configure"}) end }',
            ["/p/c/features.yaml"] = "schema: 2\n",
        },
    }
    fakeFs.isfile = function(p) return fakeFs.files[p] ~= nil end
    fakeFs.read = function(p) return fakeFs.files[p] end
    local polMod = polChunk.init({ fs = function() return fakeFs end }, {})
    local res = polMod.api.check({
        by_id = {
            ["ports/demo/a"] = { dir = "/p/a" },
            ["ports/demo/b"] = { dir = "/p/b" },
            ["ports/demo/c"] = { dir = "/p/c" },
        },
    }, {})
    local joined = table.concat(res.errors or {}, "\n")
    check(not res.ok, "policy/atomic must reject violating ports")
    check(joined:find("E_ATOMIC_BLOATED_UNIT", 1, true) ~= nil, "policy/atomic catches E_ATOMIC_BLOATED_UNIT")
    check(joined:find("E_ATOMIC_DUPLICATE_SUBPORT_SRC", 1, true) ~= nil, "policy/atomic catches E_ATOMIC_DUPLICATE_SUBPORT_SRC")
    check(joined:find("E_ATOMIC_PRUNE_FORBIDDEN", 1, true) ~= nil, "policy/atomic catches E_ATOMIC_PRUNE_FORBIDDEN")
    check(joined:find("E_ATOMIC_VENDORED_THIRD_PARTY", 1, true) ~= nil, "policy/atomic catches E_ATOMIC_VENDORED_THIRD_PARTY")
    check(joined:find("E_ATOMIC_MONOLITH_CONFIGURE", 1, true) ~= nil, "policy/atomic catches E_ATOMIC_MONOLITH_CONFIGURE")
end

-------------------------------------------------------------------------------
-- 7. HTTP Registry Client (`plugins/registry/http`) — 5 Security Defenses
-------------------------------------------------------------------------------
do
    local regChunk = assert(loadfile("plugins/registry/http/plugin.lua"))()
    local regMod = regChunk.init({
        fs = function() return _G.gcpkg.sys end,
        has = function() return false end,
        use = function() return { sha256_string = function(s) return string.rep("0", 64) end, sha256_file = function() return string.rep("0", 64) end } end,
    }, {})
    local api = regMod.api

    -- 7a. Non-loopback plaintext HTTP rejected
    local okHttp, errHttp = pcall(api.assert_safe_transport, "http://evil.example.com/reg", {})
    check(not okHttp and tostring(errHttp):find("E_REGISTRY_INSECURE_HTTP", 1, true) ~= nil,
        "non-loopback http:// must fail with E_REGISTRY_INSECURE_HTTP, got: " .. tostring(errHttp))
    -- 7b. Loopback HTTP & HTTPS allowed
    check(pcall(api.assert_safe_transport, "http://127.0.0.1:18080", {}), "loopback http://127.0.0.1 allowed")
    check(pcall(api.assert_safe_transport, "https://registry.example.com", {}), "https:// allowed")
    -- 7c. Path traversal rejected
    local okTrav, errTrav = pcall(api.validate_rel_path, "ports/foo/../../etc/passwd")
    check(not okTrav and tostring(errTrav):find("E_REGISTRY_PATH_TRAVERSAL", 1, true) ~= nil,
        "path traversal must fail with E_REGISTRY_PATH_TRAVERSAL")
    -- 7d. True-ancestor family_files enforcement
    check(pcall(api.assert_true_ancestor_file, "ports/date--howardhinnant/_common.lua", "ports/date--howardhinnant/tz"),
        "true ancestor _common.lua accepted")
    local okAnc, errAnc = pcall(api.assert_true_ancestor_file, "ports/other/_common.lua", "ports/date--howardhinnant/tz")
    check(not okAnc and tostring(errAnc):find("E_REGISTRY_PATH_TRAVERSAL", 1, true) ~= nil,
        "non-ancestor family_file must fail with E_REGISTRY_PATH_TRAVERSAL")
end

-------------------------------------------------------------------------------
-- 8. Toolchain Cross-Port Link Identity Conflict (`openssl` vs `boringssl`)
-------------------------------------------------------------------------------
do
    local tcChunk = assert(loadfile("plugins/toolchain/c-toolchain/plugin.lua"))()
    local fakeScope = {
        fs = function() return _G.gcpkg.sys end,
        has = function() return false end,
        use = function(_, id)
            if id == "@c-driver" then
                return { name = "clang", abi_family = "clang", compiler = function() return "/bin/clang" end, linker = function() return "lld" end }
            elseif id == "plugins/profiles/compose" then
                return { compose = function() return { id = "linux-x86_64", os = "linux", arch = "x86_64" } end }
            elseif id == "plugins/toolchain/compdb" then
                return { read_jsonl = function() return {} end, write = function() return {} end }
            end
            return {}
        end,
    }
    local tcPrefix = "/mock-store/pkg/plug-c-toolchain"
    local realTcFacts = assert(io.open("plugins/toolchain/c-toolchain/facts.yaml", "rb")):read("*a")
    mockFiles[tcPrefix .. "/share/gcpkg/facts.yaml"] = realTcFacts
    local tcMod = tcChunk.init(fakeScope, { prefix = tcPrefix })
    local res = tcMod.api.check_graph({
        { name = "ports/openssl/ssl", key = "k1", linkage = "static" },
        { name = "ports/boringssl--google/ssl", key = "k2", linkage = "static" },
    })
    check(not res.compatible and table.concat(res.errors or {}, "\n"):find("E_DIAMOND_VERSION_CONFLICT", 1, true) ~= nil,
        "mixing openssl + boringssl in one link closure must fail with E_DIAMOND_VERSION_CONFLICT")
end

print(string.format("[test_safety_and_audit] ALL %d ASSERTIONS PASSED!", passed))
