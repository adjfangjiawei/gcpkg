-- gcpkg.safety -- Microkernel Operation Safety Verifier & `--safe` System-Touch
-- Trace / Interactive Confirmation Interceptor (Boundary #87).
--
-- Responsibilities:
--   1. Always hard-block catastrophic / dangerous host operations (deleting or mutating
--      protected OS root directories, unauthorized privilege escalation, raw block
--      device writes) with `E_UNSAFE_OPERATION_BLOCKED`.
--   2. Classify every `exec` and `fs` operation into deterministic risk tiers:
--      SAFE_STORE_INTERNAL | HOST_READ_DECLARED | HOST_SYSTEM_TOUCH |
--      HOST_MUTATION_PRIVILEGED | DANGEROUS_BLOCKED.
--   3. In `--safe` mode (`gcpkg install --safe`, `uninstall --safe`, `run --safe`):
--      - Pre-flight plan safety audit showing all host-touching nodes & permissions
--        before any build/host action executes.
--      - Real-time interception of any command or FS operation that touches the host
--        system, printing a full structured trace (port, mode, key, action, argv/paths,
--        risk reasons, and Lua call stack trace) and requiring explicit user confirmation
--        (`[y]es once / [a]llow port for session / [n]o abort`), or denying with
--        `E_SAFE_MODE_DENIED` in non-interactive terminals.
--   4. Provide static safety assessment for `gcpkg audit safety`.
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local sys = gcpkg and gcpkg.sys or nil

local M = {}

local _state = {
    safe = false,
    store_root = nil,
    prompt_fn = nil,           -- optional custom callback(event) -> "y"|"a"|"n"|true|false (for tests/UI)
    session_allowed_ports = {},
    traces = {},
    ctx_stack = {},
}

-- Protected OS system roots (writing/deleting these directly is ALWAYS dangerous).
-- Sensitive credential / kernel-memory / raw-disk paths (even READING these is ALWAYS dangerous!).
local PROTECTED_EXACT = {
    [""] = true, ["/"] = true, ["/etc"] = true, ["/usr"] = true, ["/bin"] = true,
    ["/sbin"] = true, ["/lib"] = true, ["/lib64"] = true, ["/boot"] = true,
    ["/dev"] = true, ["/proc"] = true, ["/sys"] = true, ["/var"] = true,
    ["/opt"] = true, ["/root"] = true, ["/system"] = true, ["/vendor"] = true,
    ["/library"] = true, ["/applications"] = true,
    ["c:"] = true, ["c:/"] = true, ["c:/windows"] = true,
    ["c:/program files"] = true, ["c:/program files (x86)"] = true,
    ["c:/programdata"] = true, ["c:/users"] = true,
}

-- High-sensitivity credential, private-key, kernel-memory & raw-device paths:
-- READING or accessing these is ALWAYS hard-blocked (`DANGEROUS_BLOCKED`), even for channels!
local FORBIDDEN_READ_EXACT = {
    ["/etc/shadow"] = true,
    ["/etc/gshadow"] = true,
    ["/etc/master.passwd"] = true,
    ["/etc/sudoers"] = true,
    ["/proc/kcore"] = true,
    ["/proc/kmsg"] = true,
    ["/dev/mem"] = true,
    ["/dev/kmem"] = true,
    ["/dev/port"] = true,
    ["c:/windows/system32/config/sam"] = true,
    ["c:/windows/system32/config/security"] = true,
    ["c:/windows/system32/config/system"] = true,
}

local FORBIDDEN_READ_PATTERNS = {
    "^/etc/sudoers%.d/",
    "^/proc/%d+/mem$",
    "^/proc/%d+/environ$",
    "^/proc/self/mem$",
    "^/proc/self/environ$",
    "^/dev/sd[a-z]",
    "^/dev/nvme%d",
    "^/dev/hd[a-z]",
    "^/dev/vd[a-z]",
    "^/dev/disk%d",
    "^c:/windows/ntds/",
    "/%.ssh/",
    "/%.ssh$",
    "/%.aws/",
    "/%.aws$",
    "/%.gnupg/",
    "/%.gnupg$",
    "/%.kube/config$",
    "/%.docker/config%.json$",
    "/%.netrc$",
    "/%.git%-credentials$",
    "/%.npmrc$",
    "/%.pypirc$",
}

local function is_forbidden_sensitive_path(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = p:gsub("\\", "/"):gsub("/+", "/"):gsub("/+$", ""):lower()
    if low == "/tmp" or low:sub(1, 5) == "/tmp/"
       or low == "/var/tmp" or low:sub(1, 9) == "/var/tmp/"
       or low == "/root/.cache" or low:sub(1, 13) == "/root/.cache/" then
        return true
    end
    if FORBIDDEN_READ_EXACT[low] then return true end
    for _, pat in ipairs(FORBIDDEN_READ_PATTERNS) do
        if low:match(pat) then return true end
    end
    return false
end

M.is_forbidden_sensitive_path = is_forbidden_sensitive_path

-- System directory prefixes considered "host system territory".
local HOST_SYSTEM_PREFIXES = {
    "/usr", "/etc", "/bin", "/sbin", "/lib", "/lib64", "/opt", "/var",
    "/boot", "/dev", "/proc", "/sys", "/system", "/vendor", "/library",
    "/libexec", "/applications",
    "c:/windows", "c:/program files", "c:/program files (x86)", "c:/programdata",
}

-- Commands that mutate host OS state or elevate privileges.
local PRIVILEGED_OR_HOST_MUTATORS = {
    sudo = true, su = true, doas = true, pkexec = true, runas = true,
    apt = true, ["apt-get"] = true, dpkg = true, aptitude = true,
    dnf = true, yum = true, rpm = true, microdnf = true,
    pacman = true, apk = true, zypper = true, pkg = true,
    brew = true, port = true,
    winget = true, choco = true, scoop = true, msiexec = true,
    systemctl = true, service = true, launchctl = true,
    ldconfig = true, ["update-ca-certificates"] = true,
    mount = true, umount = true, losetup = true,
    modprobe = true, insmod = true, rmmod = true,
    sysctl = true, useradd = true, usermod = true, userdel = true,
    groupadd = true, passwd = true, chown = true,
    reg = true, sc = true, netsh = true, bcdedit = true, diskpart = true,
}

local PRIVILEGE_ESCALATORS = {
    sudo = true, su = true, doas = true, pkexec = true, runas = true,
}

local DESTRUCTIVE_CMDS = {
    rm = true, rmdir = true, unlink = true, shred = true,
    del = true, erase = true, rd = true,
    dd = true, mkfs = true, fdisk = true, parted = true, format = true,
}

local function norm_lower(p)
    if type(p) ~= "string" then return "" end
    local s = p:gsub("\\", "/"):gsub("/+$", "")
    if s == "" and p:sub(1, 1) == "/" then s = "/" end
    return s:lower()
end

local _canonRootCache = {}

local function is_inside_any(p, roots)
    if type(p) ~= "string" or p == "" then return false end
    local np = paths.norm(p)
    for _, r in ipairs(roots or {}) do
        if type(r) == "string" and r ~= "" then
            local canonR = _canonRootCache[r]
            if not canonR then
                canonR = paths.norm(r)
                _canonRootCache[r] = canonR
            end
            if paths.within_canon(np, canonR) then
                return true
            end
        end
    end
    return false
end

local function is_protected_exact(p)
    local low = norm_lower(p)
    return PROTECTED_EXACT[low] == true
end

local function is_host_system_path(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_lower(p)
    if low == "/" then return true end
    for _, pref in ipairs(HOST_SYSTEM_PREFIXES) do
        if low == pref or util.startswith(low, pref .. "/") then
            return true
        end
    end
    return false
end

local function prog_basename(prog)
    local s = tostring(prog or ""):gsub("\\", "/")
    local b = s:match("([^/]+)$") or s
    b = b:lower():gsub("%.exe$", ""):gsub("%.cmd$", ""):gsub("%.bat$", "")
    return b
end

-------------------------------------------------------------------------------
-- Configuration & Context Stack
-------------------------------------------------------------------------------
function M.configure(opts)
    opts = opts or {}
    if opts.safe ~= nil then _state.safe = (opts.safe == true) end
    if opts.store_root ~= nil then _state.store_root = opts.store_root end
    if opts.prompt_fn ~= nil then _state.prompt_fn = opts.prompt_fn end
    if opts.reset == true then
        _state.session_allowed_ports = {}
        _state.traces = {}
        _state.ctx_stack = {}
    end
end

function M.is_safe_mode()
    return _state.safe == true
end

function M.get_traces()
    return _state.traces
end

function M.clear_traces()
    _state.traces = {}
end

function M.push_context(ctx)
    _state.ctx_stack[#_state.ctx_stack + 1] = ctx or {}
end

function M.pop_context()
    if #_state.ctx_stack > 0 then
        table.remove(_state.ctx_stack)
    end
end

function M.current_context()
    return _state.ctx_stack[#_state.ctx_stack] or {}
end

-------------------------------------------------------------------------------
-- Classification: FS & EXEC Operations
-------------------------------------------------------------------------------
function M.classify_fs(op, targetPath, extraPath, ctx)
    ctx = ctx or M.current_context()
    local storeRoot = ctx.store_root or _state.store_root
    local safeRoots = {}
    if storeRoot and storeRoot ~= "" then safeRoots[#safeRoots + 1] = storeRoot end
    for _, r in ipairs(ctx.write_roots or {}) do safeRoots[#safeRoots + 1] = r end

    local isMutating = (op == "write" or op == "append" or op == "mkdirs"
        or op == "copy" or op == "copy_tree" or op == "rename"
        or op == "chmod" or op == "rm" or op == "symlink")
    local reasons = {}

    local function inspect_target(p, role)
        if type(p) ~= "string" or p == "" then return nil end
        -- Reading OR mutating sensitive credentials / kernel memory / raw disks is ALWAYS hard-blocked!
        if is_forbidden_sensitive_path(p) then
            return "DANGEROUS_BLOCKED", role .. " accesses sensitive credential/kernel/device path: " .. tostring(p)
        end
        if isMutating and is_protected_exact(p) then
            return "DANGEROUS_BLOCKED", role .. " targets protected OS root path: " .. tostring(p)
        end
        if isMutating and not is_inside_any(p, safeRoots) then
            if is_host_system_path(p) then
                return "HOST_MUTATION_PRIVILEGED", role .. " mutates host system path outside Store: " .. tostring(p)
            elseif storeRoot and storeRoot ~= "" then
                return "HOST_SYSTEM_TOUCH", role .. " mutates path outside Store root: " .. tostring(p)
            end
        end
        if not isMutating and not is_inside_any(p, safeRoots) then
            if is_host_system_path(p) then
                return "HOST_SYSTEM_TOUCH", role .. " reads host system path outside Store: " .. tostring(p)
            elseif storeRoot and storeRoot ~= "" and util.isabs(p) then
                return "HOST_READ_DECLARED", role .. " reads path outside Store root: " .. tostring(p)
            end
        end
        return nil
    end

    local tier = "SAFE_STORE_INTERNAL"
    local rank = {
        SAFE_STORE_INTERNAL = 1,
        HOST_READ_DECLARED = 2,
        HOST_SYSTEM_TOUCH = 3,
        HOST_MUTATION_PRIVILEGED = 4,
        DANGEROUS_BLOCKED = 5,
    }
    local function bump(t, r)
        if t and rank[t] > rank[tier] then tier = t end
        if r then reasons[#reasons + 1] = r end
    end

    if op == "copy" or op == "copy_tree" then
        -- src is read, dst is written
        if type(targetPath) == "string" and is_host_system_path(targetPath) and not is_inside_any(targetPath, safeRoots) then
            bump("HOST_SYSTEM_TOUCH", "copy source is host system path: " .. tostring(targetPath))
        end
        local t2, r2 = inspect_target(extraPath, "copy destination")
        bump(t2, r2)
    elseif op == "symlink" then
        -- targetPath is link target, extraPath is link path
        if type(targetPath) == "string" and is_host_system_path(targetPath) and not is_inside_any(targetPath, safeRoots) then
            bump("HOST_SYSTEM_TOUCH", "symlink points to host system path: " .. tostring(targetPath))
        end
        local t2, r2 = inspect_target(extraPath, "symlink path")
        bump(t2, r2)
    elseif op == "rename" then
        local t1, r1 = inspect_target(targetPath, "rename source")
        local t2, r2 = inspect_target(extraPath, "rename destination")
        bump(t1, r1); bump(t2, r2)
    else
        local t1, r1 = inspect_target(targetPath, op)
        bump(t1, r1)
    end

    return {
        tier = tier,
        reasons = reasons,
        op = op,
        target = targetPath,
        extra = extraPath,
    }
end

function M.classify_exec(argv, execOpts, ctx)
    execOpts = execOpts or {}
    ctx = ctx or M.current_context()
    local storeRoot = execOpts.store_root or ctx.store_root or _state.store_root
    local safeRoots = {}
    if storeRoot and storeRoot ~= "" then safeRoots[#safeRoots + 1] = storeRoot end
    for _, r in ipairs(execOpts.allowed_exec_roots or {}) do safeRoots[#safeRoots + 1] = r end

    local prog = tostring((argv or {})[1] or "")
    local base = prog_basename(prog)
    local resolved = tostring(execOpts.resolved_prog or prog)
    local reasons = {}
    local tier = "SAFE_STORE_INTERNAL"
    local rank = {
        SAFE_STORE_INTERNAL = 1,
        HOST_READ_DECLARED = 2,
        HOST_SYSTEM_TOUCH = 3,
        HOST_MUTATION_PRIVILEGED = 4,
        DANGEROUS_BLOCKED = 5,
    }
    local function bump(t, r)
        if t and rank[t] > rank[tier] then tier = t end
        if r then reasons[#reasons + 1] = r end
    end

    -- 1. Always hard-block catastrophic commands targeting protected OS roots or raw devices.
    if DESTRUCTIVE_CMDS[base] then
        for i = 2, #(argv or {}) do
            local a = tostring(argv[i] or "")
            if is_protected_exact(a) then
                bump("DANGEROUS_BLOCKED", "destructive command '" .. base .. "' targets protected OS root: " .. a)
            elseif (base == "dd" or base == "mkfs" or base == "fdisk" or base == "parted")
                   and (a:lower():find("/dev/", 1, true) or a:lower():find("of=/dev/", 1, true)) then
                bump("DANGEROUS_BLOCKED", "raw block device command '" .. base .. "' targets: " .. a)
            elseif is_host_system_path(a) and not is_inside_any(a, safeRoots) then
                bump("HOST_MUTATION_PRIVILEGED", "destructive command '" .. base .. "' targets host system path: " .. a)
            end
        end
    end

    -- 2. Shell one-liner scanning (`sh -c`, `bash -c`, `cmd /c`, `powershell -Command`)
    if base == "sh" or base == "bash" or base == "dash" or base == "zsh"
       or base == "cmd" or base == "powershell" or base == "pwsh" then
        local joined = table.concat(argv or {}, " ")
        local low = joined:lower()
        if low:match("rm%s+%-[%w]*r[%w]*f?%s+/%s*$")
           or low:match("rm%s+%-[%w]*r[%w]*f?%s+/([%s;\"'])")
           or low:match("rm%s+%-[%w]*f[%w]*r%s+/%s*$")
           or low:match("rm%s+%-[%w]*r[%w]*f?%s+/(etc|usr|bin|sbin|lib|lib64|boot|dev|proc|sys|var|opt)(%s|$|;)") then
            bump("DANGEROUS_BLOCKED", "shell command contains catastrophic recursive deletion of OS system directory")
        end
        for privCmd in pairs(PRIVILEGED_OR_HOST_MUTATORS) do
            if low:match("(^|[%s;|&`%(])" .. privCmd:gsub("%-", "%%-") .. "([%s;|&`%)])") then
                bump("HOST_MUTATION_PRIVILEGED", "shell command invokes host-mutating tool '" .. privCmd .. "'")
            end
        end
    end

    -- 3. Privilege escalators & host package managers / system mutators
    if PRIVILEGE_ESCALATORS[base] then
        if not (ctx.mutates_host == true or execOpts.allow_host_mutate == true) then
            bump("DANGEROUS_BLOCKED", "unauthorized privilege escalation via '" .. base .. "' (port did not declare mutates_host)")
        else
            bump("HOST_MUTATION_PRIVILEGED", "privilege escalation via '" .. base .. "'")
        end
    elseif PRIVILEGED_OR_HOST_MUTATORS[base] then
        bump("HOST_MUTATION_PRIVILEGED", "host system/package mutator command: '" .. base .. "'")
    end

    -- 4. Executable outside Store / clean_env disabled
    if resolved ~= "" and is_host_system_path(resolved) and not is_inside_any(resolved, safeRoots) then
        bump("HOST_SYSTEM_TOUCH", "executes host system binary outside Store: " .. resolved)
    elseif execOpts.clean_env ~= true then
        bump("HOST_SYSTEM_TOUCH", "executes with clean_env=false (host PATH exposed): " .. prog)
    end

    -- 5. Arguments referencing sensitive credential/kernel paths OR host system paths outside Store
    for i = 2, #(argv or {}) do
        local a = tostring(argv[i] or "")
        -- Strip common `-I/usr/...`, `-L/usr/...`, `--prefix=/usr/...` prefixes for path detection
        local candidate = a:match("^%-[IL](.+)$") or a:match("^%-[%w_%-]+=(.+)$") or a
        if is_forbidden_sensitive_path(candidate) then
            bump("DANGEROUS_BLOCKED", "command argument accesses sensitive credential/kernel/device path: " .. a)
        elseif is_host_system_path(candidate) and not is_inside_any(candidate, safeRoots) then
            bump("HOST_SYSTEM_TOUCH", "command argument references host system path: " .. a)
        end
    end

    return {
        tier = tier,
        reasons = reasons,
        prog = prog,
        resolved = resolved,
        argv = argv,
        cwd = execOpts.cwd,
    }
end

-------------------------------------------------------------------------------
-- Live Enforcement + `--safe` Trace & Interactive Confirmation
-------------------------------------------------------------------------------
local function format_trace_block(ev)
    local lines = {}
    lines[#lines + 1] = "========================================================================"
    lines[#lines + 1] = string.format("[SAFE-MODE INTERCEPT] Risk=%s  Action=%s", tostring(ev.tier), tostring(ev.action))
    lines[#lines + 1] = string.format("  Port   : %s (mode=%s, key=%s)",
        tostring(ev.port or "<microkernel>"), tostring(ev.mode or "-"), tostring(ev.key or "-"))
    if ev.argv then
        lines[#lines + 1] = "  Command: " .. table.concat(ev.argv, " ")
    end
    if ev.resolved and ev.resolved ~= "" then
        lines[#lines + 1] = "  Binary : " .. tostring(ev.resolved)
    end
    if ev.target then
        lines[#lines + 1] = "  Path   : " .. tostring(ev.target) .. (ev.extra and (" -> " .. tostring(ev.extra)) or "")
    end
    if ev.cwd then
        lines[#lines + 1] = "  Cwd    : " .. tostring(ev.cwd)
    end
    lines[#lines + 1] = "  Reasons:"
    for _, r in ipairs(ev.reasons or {}) do
        lines[#lines + 1] = "    - " .. tostring(r)
    end
    if ev.stack and ev.stack ~= "" then
        lines[#lines + 1] = "  Trace  :"
        for line in ev.stack:gmatch("[^\r\n]+") do
            lines[#lines + 1] = "    " .. line
        end
    end
    lines[#lines + 1] = "========================================================================"
    return table.concat(lines, "\n")
end

local function write_err(msg)
    if sys and type(sys.write_stderr) == "function" then
        sys.write_stderr(msg)
    elseif io and io.stderr then
        io.stderr:write(msg)
        io.stderr:flush()
    else
        local log = require("gcpkg.log")
        for line in tostring(msg or ""):gmatch("[^\r\n]+") do
            log.warn(line)
        end
    end
end

local function read_stdin_line()
    if io and type(io.read) == "function" then
        return io.read("*l")
    end
    if sys and type(sys.stdin_read) == "function" then
        local chunks = {}
        while true do
            local chunk = sys.stdin_read(1)
            if not chunk or chunk == "" or chunk == "\n" then break end
            if chunk ~= "\r" then chunks[#chunks + 1] = chunk end
        end
        return table.concat(chunks)
    end
    return ""
end

local function prompt_user_confirm(ev)
    if type(_state.prompt_fn) == "function" then
        local ans = _state.prompt_fn(ev)
        if ans == true or ans == "y" or ans == "yes" then return "once" end
        if ans == "a" or ans == "allow" then return "session" end
        return "deny"
    end
    local block = format_trace_block(ev)
    write_err("\n" .. block .. "\n")

    local isTty = (sys and sys.stdin_isatty and sys.stdin_isatty()) or false
    if not isTty then
        write_err("[SAFE-MODE] Non-interactive stdin: automatically DENYING system-touching operation.\n")
        return "deny"
    end
    write_err("Allow this system-touching operation? [y]es once / [a]llow port for session / [n]o abort (default: n): ")
    local line = read_stdin_line()
    local ans = util.trim(tostring(line or "")):lower()
    if ans == "y" or ans == "yes" then return "once" end
    if ans == "a" or ans == "allow" then return "session" end
    return "deny"
end

local function enforce_event(action, cls, ctx)
    -- Fast exit before allocating event/stack trace when allowed & not in `--safe` mode.
    if cls.tier ~= "DANGEROUS_BLOCKED" then
        if not _state.safe or cls.tier == "SAFE_STORE_INTERNAL" then
            return true
        end
    end

    ctx = ctx or M.current_context()
    local stack = debug and debug.traceback and debug.traceback("", 3) or ""
    local ev = {
        timestamp = os.time(),
        action = action,
        tier = cls.tier,
        reasons = cls.reasons or {},
        port = ctx.port or ctx.port_id,
        mode = ctx.mode,
        key = ctx.key,
        argv = cls.argv,
        resolved = cls.resolved,
        cwd = cls.cwd,
        target = cls.target,
        extra = cls.extra,
        stack = stack,
    }

    -- 1. Hard-block DANGEROUS_BLOCKED ALWAYS (even without `--safe`!).
    if cls.tier == "DANGEROUS_BLOCKED" then
        _state.traces[#_state.traces + 1] = ev
        error("E_UNSAFE_OPERATION_BLOCKED: " .. table.concat(cls.reasons or { "unsafe operation" }, "; "))
    end

    -- 2. In `--safe` mode, intercept HOST_READ_DECLARED, HOST_SYSTEM_TOUCH & HOST_MUTATION_PRIVILEGED
    --    (reading outside the Store is also risky and must be traced + user-confirmed in `--safe` mode!).
    _state.traces[#_state.traces + 1] = ev
    local portKey = tostring(ev.port or "")
    if portKey ~= "" and _state.session_allowed_ports[portKey] == true then
        ev.decision = "session_allowed"
        return true
    end

    local decision = prompt_user_confirm(ev)
    ev.decision = decision
    if decision == "session" and portKey ~= "" then
        _state.session_allowed_ports[portKey] = true
        return true
    elseif decision == "once" then
        return true
    end
    error("E_SAFE_MODE_DENIED: user denied system-touching operation ("
          .. tostring(action) .. " in " .. tostring(ev.port or "<microkernel>") .. "): "
          .. table.concat(cls.reasons or {}, "; "))
end

function M.guard_exec(argv, execOpts, ctx)
    local cls = M.classify_exec(argv, execOpts, ctx)
    return enforce_event("EXEC", cls, ctx)
end

local MUTATING_FS_OPS = {
    write = true, append = true, mkdirs = true, chmod = true, rm = true,
}

function M.guard_fs(op, targetPath, extraPath, ctx)
    -- Zero-syscall fast path outside `--safe` mode: only `DANGEROUS_BLOCKED` can fail,
    -- which depends solely on pure-string sensitive/protected-exact path checks.
    if not _state.safe then
        local dangerous = is_forbidden_sensitive_path(targetPath) or is_forbidden_sensitive_path(extraPath)
        if not dangerous then
            if op == "copy" or op == "copy_tree" or op == "symlink" then
                dangerous = is_protected_exact(extraPath)
            elseif op == "rename" then
                dangerous = is_protected_exact(targetPath) or is_protected_exact(extraPath)
            elseif MUTATING_FS_OPS[op] then
                dangerous = is_protected_exact(targetPath)
            end
        end
        if not dangerous then
            return true
        end
    end
    local cls = M.classify_fs(op, targetPath, extraPath, ctx)
    return enforce_event("FS_" .. tostring(op):upper(), cls, ctx)
end

-------------------------------------------------------------------------------
-- Static Safety Assessment (Pre-Flight Plan Audit + `gcpkg audit safety`)
-------------------------------------------------------------------------------
function M.assess_node_safety(node)
    local reasons = {}
    local score = 0
    local perms = node.effective_permissions or node.permissions
        or (node.doc and node.doc.permissions) or {}
    local scope = node.scope or (node.mode_def and node.mode_def.scope) or "store"
    local mutatesHost = (node.mutates_host == true)
        or (node.mode_def and node.mode_def.mutates_host == true)
        or (perms.host_mutate == true)

    if mutatesHost then
        score = score + 40
        reasons[#reasons + 1] = "mutates_host=true (may modify host OS packages/files)"
    end
    if scope == "system" then
        score = score + 20
        reasons[#reasons + 1] = "scope=system (binds to host OS binaries/libraries)"
    end
    if perms.unrestricted_read == true or perms.fs_read == "*" then
        score = score + 30
        reasons[#reasons + 1] = "fs_read='*' (unrestricted host filesystem read)"
    elseif type(perms.fs_read) == "table" and #perms.fs_read > 0 then
        score = score + 10
        reasons[#reasons + 1] = "fs_read host paths: " .. table.concat(perms.fs_read, ", ")
    end
    if perms.fs_write == "*" or (type(perms.fs_write) == "table" and #perms.fs_write > 0) then
        score = score + 30
        local fw = (type(perms.fs_write) == "table") and table.concat(perms.fs_write, ", ") or tostring(perms.fs_write)
        reasons[#reasons + 1] = "fs_write outside slot: " .. fw
    end
    if perms.allow_external_symlink == true then
        score = score + 15
        reasons[#reasons + 1] = "allow_external_symlink=true"
    end
    if type(perms.host_caps) == "table" and #perms.host_caps > 0 then
        score = score + 15
        reasons[#reasons + 1] = "host_caps: " .. table.concat(perms.host_caps, ", ")
    end
    if perms.net == true then
        score = score + 5
        reasons[#reasons + 1] = "net=true (network access)"
    end
    if perms.exec == true then
        score = score + 5
        reasons[#reasons + 1] = "exec=true (spawns subprocesses)"
    end

    local level = "LOW"
    if score >= 60 then level = "CRITICAL"
    elseif score >= 35 then level = "HIGH"
    elseif score >= 15 then level = "MEDIUM" end

    return {
        port = node.port_id or node.name,
        key = node.key or node.predicted_key,
        mode = node.mode or "source",
        scope = scope,
        mutates_host = mutatesHost,
        risk_score = score,
        risk_level = level,
        reasons = reasons,
        permissions = perms,
    }
end

function M.audit_plan(plan, opts)
    opts = opts or {}
    local findings = {}
    local risky = {}
    for _, node in ipairs((plan and plan.order) or {}) do
        local res = M.assess_node_safety(node)
        findings[#findings + 1] = res
        if res.risk_level ~= "LOW" then
            risky[#risky + 1] = res
        end
    end
    return {
        total_nodes = #findings,
        risky_count = #risky,
        findings = findings,
        risky = risky,
    }
end

function M.confirm_plan_if_safe(plan)
    if not _state.safe then return true end
    local report = M.audit_plan(plan)
    if report.risky_count == 0 then
        return true
    end
    local ev = {
        timestamp = os.time(),
        action = "PLAN_PREFLIGHT",
        tier = "HOST_SYSTEM_TOUCH",
        port = "<install-plan>",
        mode = "safe",
        key = tostring(report.total_nodes) .. " node(s)",
        reasons = {},
        stack = "",
    }
    for _, r in ipairs(report.risky) do
        ev.reasons[#ev.reasons + 1] = string.format("[%s] %s (mode=%s, scope=%s): %s",
            r.risk_level, tostring(r.port), tostring(r.mode), tostring(r.scope),
            table.concat(r.reasons, "; "))
    end
    local decision = prompt_user_confirm(ev)
    if decision == "deny" then
        error("E_SAFE_MODE_DENIED: user aborted install plan after pre-flight safety audit ("
              .. tostring(report.risky_count) .. " host-touching node(s))")
    end
    return true
end

return M
