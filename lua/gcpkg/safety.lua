-- gcpkg.safety -- Pure Microkernel Operation Safety Verifier, Declarative Policy
-- Registry & `--safe` System-Touch Trace / Confirmation Interceptor (Boundary #87).
--
-- Microkernel purity invariant (Red Line 1):
--   ZERO hardcoded OS directory names, OS names, package-manager names, shell names,
--   or dynamic-loader env vars in this file!
--   Intrinsic microkernel invariants are strictly structural (`""`, `"/"`, bare drive
--   roots `^[a-z]:/?$`, path traversal `..`, NUL/CR/LF control chars, and Store-root
--   containment). ALL OS-specific safety rules and runtime hints are registered
--   declaratively from YAML (`plugins/os/*/facts.yaml`, installed OS/policy plugins
--   via `bus.lua`, and `<store>/.gcpkg/config.yaml`).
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

local function new_policy_store()
    return {
        policy_count = 0,
        loaded_sources = {},
        forbidden_host_dirs = {},
        forbidden_host_dirs_set = {},
        protected_exact = {},
        protected_subtrees = {},
        protected_subtrees_set = {},
        host_system_prefixes = {},
        host_system_prefixes_set = {},
        conventional_system_dirs = {},
        conventional_system_dirs_set = {},
        critical_write_prefixes = {},
        critical_write_prefixes_set = {},
        readonly_pseudo_fs_prefixes = {},
        readonly_pseudo_fs_prefixes_set = {},
        low_risk_read_exact = {},
        low_risk_read_prefixes = {},
        low_risk_read_prefixes_set = {},
        forbidden_read_exact = {},
        forbidden_read_patterns = {},
        forbidden_read_patterns_set = {},
        privilege_escalators = {},
        host_mutators = {},
        destructive_cmds = {},
        raw_device_cmds = {},
        raw_device_tokens = {},
        raw_device_tokens_set = {},
        shell_cmds = {},
        catastrophic_shell_patterns = {},
        catastrophic_shell_patterns_set = {},
        os_hints = {},
        all_exec_exts = {},
        all_exec_exts_set = {},
    }
end

local _policy = new_policy_store()
local _canonRootCache = {}

local function norm_lower(p)
    if type(p) ~= "string" then return "" end
    local s = p:gsub("\\", "/"):gsub("/+", "/"):gsub("/+$", "")
    if s == "" and p:sub(1, 1) == "/" then s = "/" end
    return s:lower()
end

local function is_structural_root(low)
    return low == "" or low == "/" or low:match("^[a-z]:/?$") ~= nil
end

local function matches_prefix_list(low, prefixes)
    if low == "" then return false, nil end
    for _, pref in ipairs(prefixes) do
        if low == pref or util.startswith(low, pref .. "/") then
            return true, pref
        end
    end
    return false, nil
end

local function add_norm_set(dstSet, list)
    if type(list) ~= "table" then return end
    for _, v in ipairs(list) do
        local low = norm_lower(tostring(v or ""))
        if low ~= "" then dstSet[low] = true end
    end
end

local function add_norm_list(dstList, dstSet, list)
    if type(list) ~= "table" then return end
    for _, v in ipairs(list) do
        local low = norm_lower(tostring(v or ""))
        if low ~= "" and not dstSet[low] then
            dstSet[low] = true
            dstList[#dstList + 1] = low
        end
    end
end

local function add_raw_list(dstList, dstSet, list)
    if type(list) ~= "table" then return end
    for _, v in ipairs(list) do
        local s = tostring(v or "")
        if s ~= "" and not dstSet[s] then
            dstSet[s] = true
            dstList[#dstList + 1] = s
        end
    end
end

local function add_cmd_set(dstSet, list)
    if type(list) ~= "table" then return end
    for _, v in ipairs(list) do
        local s = tostring(v or ""):lower()
        if s ~= "" then dstSet[s] = true end
    end
end

-------------------------------------------------------------------------------
-- Declarative Safety Policy & OS Runtime Hints Registry
-------------------------------------------------------------------------------
function M.clear_policies()
    _policy = new_policy_store()
end

function M.has_policies()
    return _policy.policy_count > 0
end

function M.register_policy(pol, sourceId)
    if type(pol) ~= "table" then return false end
    local sid = sourceId and tostring(sourceId) or nil
    if sid and _policy.loaded_sources["pol:" .. sid] then
        return true
    end
    if sid then _policy.loaded_sources["pol:" .. sid] = true end
    _policy.policy_count = _policy.policy_count + 1

    add_norm_list(_policy.forbidden_host_dirs, _policy.forbidden_host_dirs_set, pol.forbidden_host_dirs)
    if sys and type(sys.fs_gate_add_forbidden_dir) == "function" and type(pol.forbidden_host_dirs) == "table" then
        for _, d in ipairs(pol.forbidden_host_dirs) do
            if type(d) == "string" and d ~= "" then
                pcall(sys.fs_gate_add_forbidden_dir, d)
            end
        end
    end
    add_norm_set(_policy.protected_exact, pol.protected_exact)
    add_norm_list(_policy.protected_subtrees, _policy.protected_subtrees_set, pol.protected_subtrees)
    add_norm_list(_policy.host_system_prefixes, _policy.host_system_prefixes_set, pol.host_system_prefixes)
    add_norm_list(_policy.conventional_system_dirs, _policy.conventional_system_dirs_set, pol.conventional_system_dirs)
    add_norm_list(_policy.critical_write_prefixes, _policy.critical_write_prefixes_set, pol.critical_write_prefixes)
    add_norm_list(_policy.readonly_pseudo_fs_prefixes, _policy.readonly_pseudo_fs_prefixes_set, pol.readonly_pseudo_fs_prefixes)
    add_norm_set(_policy.low_risk_read_exact, pol.low_risk_read_exact)
    add_norm_list(_policy.low_risk_read_prefixes, _policy.low_risk_read_prefixes_set, pol.low_risk_read_prefixes)
    add_norm_set(_policy.forbidden_read_exact, pol.forbidden_read_exact)
    add_raw_list(_policy.forbidden_read_patterns, _policy.forbidden_read_patterns_set, pol.forbidden_read_patterns)
    add_cmd_set(_policy.privilege_escalators, pol.privilege_escalators)
    add_cmd_set(_policy.host_mutators, pol.host_mutators)
    add_cmd_set(_policy.destructive_cmds, pol.destructive_cmds)
    add_cmd_set(_policy.raw_device_cmds, pol.raw_device_cmds)
    add_raw_list(_policy.raw_device_tokens, _policy.raw_device_tokens_set, pol.raw_device_tokens)
    add_cmd_set(_policy.shell_cmds, pol.shell_cmds)
    add_raw_list(_policy.catastrophic_shell_patterns, _policy.catastrophic_shell_patterns_set, pol.catastrophic_shell_patterns)
    return true
end

function M.register_os_hints(osName, hints)
    if type(osName) ~= "string" or osName == "" or type(hints) ~= "table" then return false end
    local key = osName:lower()
    local prev = _policy.os_hints[key] or {}
    if hints.posix ~= nil then prev.posix = (hints.posix == true) end
    if type(hints.lib_path_var) == "string" and hints.lib_path_var ~= "" then
        prev.lib_path_var = hints.lib_path_var
    end
    if type(hints.executable_extensions) == "table" then
        local exts = {}
        for _, e in ipairs(hints.executable_extensions) do
            local s = tostring(e or ""):lower()
            if s ~= "" then
                if s:sub(1, 1) ~= "." then s = "." .. s end
                exts[#exts + 1] = s
                if not _policy.all_exec_exts_set[s] then
                    _policy.all_exec_exts_set[s] = true
                    _policy.all_exec_exts[#_policy.all_exec_exts + 1] = s
                end
            end
        end
        prev.executable_extensions = exts
    end
    _policy.os_hints[key] = prev
    return true
end

function M.load_policy_yaml_file(filePath)
    if type(filePath) ~= "string" or filePath == "" then return false end
    if _policy.loaded_sources["file:" .. filePath] then return true end
    local fs = require("gcpkg.fs")
    if not fs.isfile(filePath) then return false end
    local yaml = require("gcpkg.yaml")
    local ok, doc = pcall(yaml.parse_file, filePath)
    if not ok or type(doc) ~= "table" then return false end
    _policy.loaded_sources["file:" .. filePath] = true
    if type(doc.os) == "string" and doc.os ~= "" then
        M.register_os_hints(doc.os, {
            posix = doc.posix,
            lib_path_var = doc.lib_path_var,
            executable_extensions = doc.executable_extensions,
        })
    end
    if type(doc.safety_policy) == "table" then
        M.register_policy(doc.safety_policy, filePath)
        return true
    end
    return false
end

-- Declaratively load pure YAML safety policies & OS hints (ZERO uninstalled Lua execution!).
-- Sources:
--   1. `<store>/.gcpkg/config.yaml` (`safety_policy:` section)
--   2. Installed `<store>/pkg/*/share/gcpkg/facts.yaml`
--   3. Discovered `<root>/plugins/os/*/facts.yaml` and `<root>/os/*/facts.yaml` across port roots
function M.load_policies_from_roots(roots, st)
    local fs = require("gcpkg.fs")
    if type(st) == "table" and type(st.state) == "string" and st.state ~= "" then
        M.load_policy_yaml_file(util.join(st.state, "config.yaml"))
    end
    if type(st) == "table" and type(st.pkg) == "string" and fs.isdir(st.pkg) then
        for _, slot in ipairs(fs.listdir(st.pkg) or {}) do
            local fp = util.join(st.pkg, slot, "share", "gcpkg", "facts.yaml")
            if fs.isfile(fp) then M.load_policy_yaml_file(fp) end
        end
    end
    local searchRoots = {}
    local seenR = {}
    local function push_root(r)
        if type(r) == "string" and r ~= "" and not seenR[r] then
            seenR[r] = true
            searchRoots[#searchRoots + 1] = r
        end
    end
    for _, r in ipairs(roots or {}) do push_root(r) end
    if sys and type(sys.roots) == "function" then
        local okR, sr = pcall(sys.roots)
        if okR and type(sr) == "table" then
            for _, r in ipairs(sr) do push_root(r) end
        end
    end
    if sys and type(sys.share) == "function" then
        local okS, sh = pcall(sys.share)
        if okS and type(sh) == "string" and sh ~= "" then push_root(sh) end
    end
    for _, r in ipairs(searchRoots) do
        for _, sub in ipairs({ util.join(r, "plugins", "os"), util.join(r, "os") }) do
            if fs.isdir(sub) then
                for _, entry in ipairs(fs.listdir(sub) or {}) do
                    local fp = util.join(sub, entry, "facts.yaml")
                    if fs.isfile(fp) then M.load_policy_yaml_file(fp) end
                end
            end
        end
    end
    return _policy.policy_count
end

function M.export_state()
    return {
        safe = _state.safe,
        store_root = _state.store_root,
        policy = util.deepcopy(_policy),
    }
end

function M.import_state(snap)
    if type(snap) ~= "table" then return end
    if snap.safe ~= nil then _state.safe = (snap.safe == true) end
    if snap.store_root ~= nil then _state.store_root = snap.store_root end
    if type(snap.policy) == "table" then
        _policy = util.deepcopy(snap.policy)
    end
end

-------------------------------------------------------------------------------
-- Policy Queries (100% Driven by Structural Invariants + Registered Policy)
-------------------------------------------------------------------------------
function M.is_forbidden_host_dir_lexical(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_lower(util.norm_path(p))
    return (matches_prefix_list(low, _policy.forbidden_host_dirs))
end

function M.is_forbidden_host_dir(p)
    if type(p) ~= "string" or p == "" then return false end
    if M.is_forbidden_host_dir_lexical(p) then return true end
    if sys and type(sys.realpath) == "function" then
        local ok, can = pcall(sys.realpath, p)
        if ok and type(can) == "string" and can ~= "" then
            if M.is_forbidden_host_dir_lexical(can) then return true end
        end
    end
    return false
end

function M.first_forbidden_host_dir()
    return _policy.forbidden_host_dirs[1]
end

local function is_forbidden_sensitive_path(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_lower(p)
    if matches_prefix_list(low, _policy.forbidden_host_dirs) then
        return true
    end
    if _policy.forbidden_read_exact[low] then return true end
    for _, pat in ipairs(_policy.forbidden_read_patterns) do
        if low:match(pat) then return true end
    end
    return false
end
M.is_forbidden_sensitive_path = is_forbidden_sensitive_path

local function is_protected_exact(p)
    local low = norm_lower(p)
    if is_structural_root(low) then return true end
    return _policy.protected_exact[low] == true
end
M.is_protected_exact = is_protected_exact

function M.is_protected_system_path(p)
    if type(p) ~= "string" or p == "" then return true end
    local low = norm_lower(util.norm_path(p))
    if is_structural_root(low) then return true end
    if _policy.protected_exact[low] then return true end
    local inSub = matches_prefix_list(low, _policy.protected_subtrees)
    return inSub == true
end

local function is_host_system_path(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_lower(p)
    if is_structural_root(low) then return true end
    local ok = matches_prefix_list(low, _policy.host_system_prefixes)
    return ok == true
end
M.is_host_system_path = is_host_system_path

function M.is_conventional_system_dir(p)
    if type(p) ~= "string" or p == "" then return false end
    if M.is_forbidden_host_dir(p) then return false end
    local low = norm_lower(util.norm_path(p))
    if is_structural_root(low) then return false end
    local ok = matches_prefix_list(low, _policy.conventional_system_dirs)
    return ok == true
end

function M.get_conventional_system_dirs()
    return _policy.conventional_system_dirs
end

function M.is_readonly_pseudo_fs(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_lower(util.norm_path(p))
    local ok = matches_prefix_list(low, _policy.readonly_pseudo_fs_prefixes)
    return ok == true
end

function M.classify_external_dir_risk(action, targetPath, opts)
    opts = opts or {}
    local low = norm_lower(util.norm_path(tostring(targetPath or "")))
    if action == "HOST_MUTATE" then
        return "CRITICAL", "port declares host_mutate=true (may modify host OS packages/files)"
    end
    if action == "WRITE" then
        if matches_prefix_list(low, _policy.critical_write_prefixes) then
            return "CRITICAL", "requests WRITE access to core OS system directory"
        end
        return "HIGH", "requests WRITE access to conventional system installation directory outside --store"
    end
    if targetPath == "*" then
        return "MEDIUM", "authorized external channel requests READ discovery across conventional system installation directories"
    end
    if _policy.low_risk_read_exact[low] or matches_prefix_list(low, _policy.low_risk_read_prefixes) then
        return "LOW", "read-only OS/hardware metadata probe"
    end
    return "MEDIUM", "requests READ access to conventional system installation directory outside --store"
end

function M.get_lib_path_var(osName)
    local key = tostring(osName or (sys and sys.os and sys.os()) or ""):lower()
    local h = _policy.os_hints[key]
    if h and type(h.lib_path_var) == "string" and h.lib_path_var ~= "" then
        return h.lib_path_var
    end
    if util.path_sep() == ";" then return "PATH" end
    return nil
end

function M.get_executable_extensions(osName)
    local key = tostring(osName or (sys and sys.os and sys.os()) or ""):lower()
    local h = _policy.os_hints[key]
    if h and type(h.executable_extensions) == "table" then
        return h.executable_extensions
    end
    return {}
end

function M.has_executable_extension(fname)
    if type(fname) ~= "string" or fname == "" then return false end
    local low = fname:lower()
    for _, ext in ipairs(_policy.all_exec_exts) do
        if util.endswith(low, ext) then return true end
    end
    return false
end

function M.strip_executable_extension(name)
    local s = tostring(name or "")
    local low = s:lower()
    for _, ext in ipairs(_policy.all_exec_exts) do
        if util.endswith(low, ext) then
            return s:sub(1, #s - #ext)
        end
    end
    return s
end

function M.is_posix_os(osName)
    local key = tostring(osName or (sys and sys.os and sys.os()) or ""):lower()
    local h = _policy.os_hints[key]
    if h and h.posix ~= nil then return h.posix == true end
    return util.path_sep() ~= ";"
end

local function prog_basename(prog)
    local s = tostring(prog or ""):gsub("\\", "/")
    local b = (s:match("([^/]+)$") or s):lower()
    return M.strip_executable_extension(b)
end
M.prog_basename = prog_basename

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
        if type(targetPath) == "string" and is_host_system_path(targetPath) and not is_inside_any(targetPath, safeRoots) then
            bump("HOST_SYSTEM_TOUCH", "copy source is host system path: " .. tostring(targetPath))
        end
        local t2, r2 = inspect_target(extraPath, "copy destination")
        bump(t2, r2)
    elseif op == "symlink" then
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

    -- 1. Always hard-block destructive commands targeting protected OS roots or raw devices.
    if _policy.destructive_cmds[base] then
        for i = 2, #(argv or {}) do
            local a = tostring(argv[i] or "")
            local aLow = a:lower()
            local isRawDev = false
            if _policy.raw_device_cmds[base] then
                for _, tok in ipairs(_policy.raw_device_tokens) do
                    if aLow:find(tok, 1, true) then isRawDev = true; break end
                end
            end
            if is_protected_exact(a) then
                bump("DANGEROUS_BLOCKED", "destructive command '" .. base .. "' targets protected OS root: " .. a)
            elseif isRawDev then
                bump("DANGEROUS_BLOCKED", "raw block device command '" .. base .. "' targets: " .. a)
            elseif is_host_system_path(a) and not is_inside_any(a, safeRoots) then
                bump("HOST_MUTATION_PRIVILEGED", "destructive command '" .. base .. "' targets host system path: " .. a)
            end
        end
    end

    -- 2. Shell one-liner scanning driven by registered policy patterns
    if _policy.shell_cmds[base] then
        local joined = table.concat(argv or {}, " ")
        local low = joined:lower()
        for _, pat in ipairs(_policy.catastrophic_shell_patterns) do
            if low:match(pat) then
                bump("DANGEROUS_BLOCKED", "shell command contains catastrophic recursive deletion of OS system directory")
                break
            end
        end
        for privCmd in pairs(_policy.host_mutators) do
            if low:match("(^|[%s;|&`%(])" .. privCmd:gsub("%-", "%%-") .. "([%s;|&`%)])") then
                bump("HOST_MUTATION_PRIVILEGED", "shell command invokes host-mutating tool '" .. privCmd .. "'")
            end
        end
    end

    -- 3. Privilege escalators & host package managers / system mutators
    if _policy.privilege_escalators[base] then
        if not (ctx.mutates_host == true or execOpts.allow_host_mutate == true) then
            bump("DANGEROUS_BLOCKED", "unauthorized privilege escalation via '" .. base .. "' (port did not declare mutates_host)")
        else
            bump("HOST_MUTATION_PRIVILEGED", "privilege escalation via '" .. base .. "'")
        end
    elseif _policy.host_mutators[base] then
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

    if cls.tier == "DANGEROUS_BLOCKED" then
        _state.traces[#_state.traces + 1] = ev
        error("E_UNSAFE_OPERATION_BLOCKED: " .. table.concat(cls.reasons or { "unsafe operation" }, "; "))
    end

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

-- Validate a remote Store path with FULL parity to local host protections:
--   1. Rejects path traversal (`..`) and control chars (`E_SANDBOX_VIOLATION`).
--   2. Rejects policy-registered forbidden host dirs (`E_FORBIDDEN_HOST_DIR`).
--   3. Rejects sensitive credential/kernel/device paths and protected OS roots/subtrees (`E_UNSAFE_OPERATION_BLOCKED`).
function M.validate_remote_store_path(remotePath, opts)
    opts = opts or {}
    if type(remotePath) ~= "string" or remotePath == "" then
        error("E_SANDBOX_VIOLATION: remote store path must be a non-empty string")
    end
    if remotePath:find("[%z\r\n]") then
        error("E_SANDBOX_VIOLATION: remote store path contains illegal control characters")
    end
    local rawSlash = remotePath:gsub("\\", "/")
    if rawSlash:match("^%.%./") or rawSlash:match("/%.%./") or rawSlash:match("/%.%.$") or rawSlash == ".." then
        error("E_SANDBOX_VIOLATION: remote store path contains traversal '..': " .. remotePath)
    end
    if not opts.allow_relative and not util.isabs(rawSlash) then
        error("E_SANDBOX_VIOLATION: remote store path must be absolute: " .. remotePath)
    end
    local norm = util.norm_path(rawSlash)
    local low = norm_lower(norm)
    if opts.allow_rpc_root and (low == "/" or low == "") then
        return "/"
    end
    if matches_prefix_list(low, _policy.forbidden_host_dirs) then
        error("E_FORBIDDEN_HOST_DIR: remote store path targets permanently forbidden host directory '"
              .. remotePath .. "'")
    end
    if is_forbidden_sensitive_path(norm) then
        error("E_UNSAFE_OPERATION_BLOCKED: remote store path targets sensitive credential/kernel/device path: " .. remotePath)
    end
    if is_protected_exact(norm) then
        error("E_UNSAFE_OPERATION_BLOCKED: remote store path targets protected OS root: " .. remotePath)
    end
    local inSub, pref = matches_prefix_list(low, _policy.protected_subtrees)
    if inSub then
        error("E_UNSAFE_OPERATION_BLOCKED: remote store path inside protected OS subtree '"
              .. tostring(pref) .. "': " .. remotePath)
    end
    return norm
end

local REMOTE_READONLY_OPS = {
    list = true, info = true, artifacts = true, tree = true, files = true,
    why = true, rdeps = true, owns = true, logs = true, verify = true, audit = true,
    probe_host = true, inspect_manifest = true, pull = true, status = true,
}

function M.guard_remote_op(op, targetOrSpec, detail, ctx)
    detail = detail or {}
    local target = (type(targetOrSpec) == "table") and targetOrSpec or { raw = tostring(targetOrSpec or "") }
    local rPath = target.path
    if type(rPath) == "string" and rPath ~= "" then
        M.validate_remote_store_path(rPath, {
            allow_rpc_root = (target.scheme == "ws" or target.scheme == "wss") and (detail.allow_rpc_root ~= false),
            allow_relative = (detail.allow_relative == true),
        })
    end
    local opName = tostring(op or "remote_op")
    local tier = "HOST_SYSTEM_TOUCH"
    local reasons = {}
    local uriLabel = tostring(target.raw or target.uri or ((target.scheme or "remote") .. "://" .. tostring(target.host or "") .. tostring(rPath or "")))
    if REMOTE_READONLY_OPS[opName] then
        tier = "HOST_READ_DECLARED"
        reasons[#reasons + 1] = "remote read operation '" .. opName .. "' against " .. uriLabel
    elseif detail.allow_host_install or detail.purge_host or detail.purge_host_transitive or detail.strict_purge_host then
        tier = "HOST_MUTATION_PRIVILEGED"
        reasons[#reasons + 1] = "privileged remote host-mutating operation '" .. opName .. "' against " .. uriLabel
    else
        tier = "HOST_SYSTEM_TOUCH"
        reasons[#reasons + 1] = "remote store mutation '" .. opName .. "' against " .. uriLabel
    end
    local cls = {
        tier = tier,
        reasons = reasons,
        target = uriLabel,
        extra = rPath,
    }
    return enforce_event("REMOTE_" .. opName:upper(), cls, ctx)
end

return M
