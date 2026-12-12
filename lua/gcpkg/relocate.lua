-- gcpkg.relocate -- port scope classification (store-only vs system-affecting),
-- granular package/store migration, prefix & ELF RPATH relocation (patchelf),
-- and cross-machine SSH transport (`ssh://[user@]host[:port]/path` or `user@host:/path`).
--
-- Scope contract:
--   * scope = "store"  (default): port writes strictly inside <store>/pkg/<key>.
--     Portable across machines/store paths via copy + text prefix rewrite + patchelf.
--   * scope = "system": port touches host/system paths (udev, systemd, /etc, kernel
--     modules, OS package manager, or binds to a host-installed external SDK).
--     Migration to a new machine MUST reinstall/re-probe this port rather than
--     copying its store prefix.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local storeMod = require("gcpkg.store")
local paths = require("gcpkg.paths")

local M = {}

local function is_elf(path)
    local data = fs.read_head(path, 4)
    return data ~= nil and data:sub(1, 4) == "\127ELF"
end

local function is_text_script(path)
    local data = fs.read_head(path, 2)
    return data ~= nil and data:sub(1, 2) == "#!"
end

local function walk_files(dir, maxDepth, depth, out)
    depth = depth or 0
    out = out or {}
    if depth > (maxDepth or 4) or not fs.isdir(dir) then return out end
    local entries = fs.listdir(dir) or {}
    table.sort(entries)
    for _, name in ipairs(entries) do
        local p = util.join(dir, name)
        if fs.isfile(p) then
            out[#out + 1] = p
        elseif fs.isdir(p) then
            walk_files(p, maxDepth, depth + 1, out)
        end
    end
    return out
end

local function shquote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

--- Parse a store target string into local or SSH descriptor.
-- Supports:
--   * ssh://[user@]host[:port]/abs/or/rel/path
--   * [user@]host:/abs/path  (excluding single-letter Windows drive paths like F:/...)
--   * /local/path
function M.parse_target(spec)
    if not spec or spec == "" then
        return { kind = "local", path = "", raw = "" }
    end
    local s = tostring(spec)
    local rest = s:match("^ssh://(.+)$")
    if rest then
        local authHost, rpath = rest:match("^([^/]+)(/.*)$")
        if not authHost or not rpath then
            error("invalid SSH store URI (expected ssh://[user@]host[:port]/path): " .. s)
        end
        local user, hostPort = authHost:match("^([^@]+)@(.+)$")
        if not user then hostPort = authHost end
        local host, port = hostPort:match("^([^:]+):(%d+)$")
        if not host then host = hostPort end
        rpath = rpath:gsub("/+$", "")
        if rpath == "" then rpath = "/" end
        return {
            kind = "ssh",
            user = user,
            host = host,
            port = port,
            path = rpath,
            raw = s,
        }
    end
    -- SCP-style user@host:/path or host:/path (guard against Windows C:/... drive letters)
    local scUser, scHost, scPath = s:match("^([%w%._%-]+)@([%w%._%-]+):(/.*)$")
    if scUser and scHost and scPath then
        scPath = scPath:gsub("/+$", "")
        if scPath == "" then scPath = "/" end
        return { kind = "ssh", user = scUser, host = scHost, port = nil, path = scPath, raw = s }
    end
    local hostOnly, hPath = s:match("^([%w%._%-][%w%._%-]+):(/.*)$")
    if hostOnly and hPath then
        hPath = hPath:gsub("/+$", "")
        if hPath == "" then hPath = "/" end
        return { kind = "ssh", user = nil, host = hostOnly, port = nil, path = hPath, raw = s }
    end
    return { kind = "local", path = s:gsub("/+$", ""), raw = s }
end

function M.is_remote(spec)
    return M.parse_target(spec).kind == "ssh"
end

local function ssh_cmd_parts(target, opts)
    opts = opts or {}
    local parts = { "ssh", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=accept-new" }
    if target.port then
        parts[#parts + 1] = "-p"
        parts[#parts + 1] = tostring(target.port)
    end
    local keyFile = opts.ssh_key or gcpkg.sys.getenv("GCPKG_SSH_KEY")
    if keyFile and keyFile ~= "" then
        parts[#parts + 1] = "-i"
        parts[#parts + 1] = keyFile
    end
    local extra = gcpkg.sys.getenv("GCPKG_SSH_OPTS")
    if extra and extra ~= "" then
        for tok in extra:gmatch("%S+") do
            parts[#parts + 1] = tok
        end
    end
    local dest = target.user and (target.user .. "@" .. target.host) or target.host
    parts[#parts + 1] = dest
    return parts
end

--- Inspect an installed port prefix and classify its scope, real ELF audit,
--- coupling ring, and minimal relocation strategy.
function M.inspect(prefix, spec, exports, storeRoot)
    spec = spec or {}
    exports = exports or {}
    local isMeta = (spec._is_meta == true) or (exports.meta == true)
    local scope = exports.scope or spec.scope
    if not scope then
        if spec.sdk and not isMeta then
            scope = "system"
        else
            scope = "store"
        end
    end
    local effects = exports.system_effects or spec.system_effects
    if not effects then
        if scope == "system" and spec.sdk and spec.sdk.env then
            effects = { "host-sdk:" .. tostring(spec.sdk.env) }
        else
            effects = {}
        end
    end

    if scope == "system" then
        return {
            scope = "system",
            system_effects = effects,
            relocation = {
                strategy = "reinstall",
                needs_patchelf = false,
                needs_prefix_rewrite = false,
                elf_count = 0,
            },
        }
    end

    if isMeta or not prefix or not fs.isdir(prefix) then
        return {
            scope = "store",
            system_effects = effects,
            relocation = {
                strategy = "copy",
                needs_patchelf = false,
                needs_prefix_rewrite = false,
                elf_count = 0,
            },
        }
    end

    local elfMod = require("gcpkg.elf")
    local elfAudit = elfMod.inspect_prefix(prefix, storeRoot or prefix)
    local elfCount = elfAudit.elf_count or 0
    local needsPrefixRewrite = false

    for _, sub in ipairs({ "bin", "sbin" }) do
        for _, f in ipairs(walk_files(util.join(prefix, sub), 2)) do
            if not is_elf(f) and is_text_script(f) then
                local txt = fs.read(f)
                if txt and (txt:find(prefix, 1, true) or (storeRoot and txt:find(storeRoot, 1, true))) then
                    needsPrefixRewrite = true
                end
            end
        end
    end
    for _, sub in ipairs({ "lib", "lib64" }) do
        local d = util.join(prefix, sub)
        if fs.isdir(d) then
            for _, name in ipairs(fs.listdir(d) or {}) do
                local f = util.join(d, name)
                if fs.isfile(f) and name:match("%.la$") then
                    local txt = fs.read(f)
                    if txt and (txt:find(prefix, 1, true) or (storeRoot and txt:find(storeRoot, 1, true))) then
                        needsPrefixRewrite = true
                    end
                end
            end
            for _, cfgSub in ipairs({ "pkgconfig", "cmake" }) do
                for _, f in ipairs(walk_files(util.join(d, cfgSub), 3)) do
                    if f:match("%.pc$") or f:match("%.cmake$") then
                        local txt = fs.read(f)
                        if txt and (txt:find(prefix, 1, true) or (storeRoot and txt:find(storeRoot, 1, true))) then
                            needsPrefixRewrite = true
                        end
                    end
                end
            end
        end
    end

    for _, cfgDir in ipairs({ "share/pkgconfig", "share/cmake" }) do
        for _, f in ipairs(walk_files(util.join(prefix, cfgDir), 3)) do
            if f:match("%.pc$") or f:match("%.cmake$") then
                local txt = fs.read(f)
                if txt and (txt:find(prefix, 1, true) or (storeRoot and txt:find(storeRoot, 1, true))) then
                    needsPrefixRewrite = true
                end
            end
        end
    end

    -- ONLY mark `needs_patchelf` when dynamic ELFs actually embed store paths
    -- in RPATH/RUNPATH (never for static binaries or `$ORIGIN`-only ELFs!).
    local needsPatchelf = (elfAudit.has_old_store_rpath == true)
    local strategy = "reuse-direct"
    if needsPatchelf then
        strategy = "patchelf"
    elseif needsPrefixRewrite then
        strategy = "rewrite-prefix"
    end

    return {
        scope = "store",
        system_effects = effects,
        elf_audit = elfAudit,
        relocation = {
            strategy = strategy,
            needs_patchelf = needsPatchelf,
            needs_prefix_rewrite = needsPrefixRewrite,
            elf_count = elfCount,
            static_only = elfAudit.static_only == true,
            highest_ring = elfAudit.highest_ring or 0,
        },
    }
end

local function find_patchelf(st)
    local tools = require("gcpkg.tools")
    local bin, src = tools.resolve("patchelf", st and st.root)
    if src ~= "host" then return bin end
    local ok, out = pcall(gcpkg.capture, { "which", "patchelf" }, {})
    if ok and out then
        local p = out:gsub("%s+$", "")
        if p ~= "" and fs.isfile(p) then return p end
    end
    return nil
end

local function replace_literal(str, old, new)
    if type(str) ~= "string" or not old or old == "" or old == new then
        return str, false
    end
    local escaped = old:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    local repl = new:gsub("%%", "%%%%")
    local out, n = str:gsub(escaped, repl)
    return out, n > 0
end

local function rewrite_list(list, old, new)
    local out = {}
    for i, v in ipairs(list or {}) do
        out[i] = select(1, replace_literal(v, old, new))
    end
    return out
end

--- Select manifest keys to migrate/relocate, optionally expanding transitive deps.
function M.select_keys(st, opts)
    opts = opts or {}
    local allKeys = storeMod.list_manifests(st)
    local requested = opts.pkgs
    if not requested or #requested == 0 then
        return allKeys
    end

    local manifestMap = {}
    for _, k in ipairs(allKeys) do
        manifestMap[k] = storeMod.read_manifest(st, k)
    end

    local seeds = {}
    for _, want in ipairs(requested) do
        local matched = false
        for _, k in ipairs(allKeys) do
            local m = manifestMap[k]
            if k == want or (m and m.name == want) then
                seeds[#seeds + 1] = k
                matched = true
            end
        end
        if not matched then
            error("relocate/migrate: package '" .. tostring(want) .. "' not found in store " .. st.root)
        end
    end

    local selected, seen = {}, {}
    local withDeps = (opts.with_deps ~= false)
    local function visit(k)
        if seen[k] then return end
        seen[k] = true
        local m = manifestMap[k]
        if withDeps and m and type(m.deps) == "table" then
            for _, dk in ipairs(m.deps) do
                if manifestMap[dk] then visit(dk) end
            end
        end
        selected[#selected + 1] = k
    end
    for _, k in ipairs(seeds) do visit(k) end
    return selected
end

--- Relocate one manifest + its installed prefix on disk from `old_store` -> `new_store`,
--- driven by the 4-tier compatibility comparison (`abi.compare`) against `targetHost`.
local function relocate_one(st, key, old_store, new_store, patchelf, opts, report)
    local m = storeMod.read_manifest(st, key)
    if not m then return end
    local abiMod = require("gcpkg.abi")
    local targetHost = opts.target_host
    if not targetHost and opts.check_host ~= false then
        local okHf, hf = pcall(require, "gcpkg.host_facts")
        if okHf then targetHost = hf.collect() end
    end

    local cmp = abiMod.compare(m, targetHost or {}, {
        old_store = old_store,
        new_store = new_store,
        strict_gpu_sass = opts.strict_gpu_sass,
        allow_ring3_relocate = opts.allow_ring3_relocate,
    })
    for _, w in ipairs(cmp.warnings or {}) do
        report.warnings[#report.warnings + 1] = key .. " [" .. tostring(w.code) .. "]: " .. tostring(w.detail)
    end

    if cmp.decision == "rebuild" then
        local entry = {
            key = key,
            name = m.name,
            version = m.version,
            features = m.features or {},
            effects = m.system_effects or {},
            ring = cmp.ring,
            reasons = cmp.reasons,
        }
        report.reinstall_required[#report.reinstall_required + 1] = entry
        if report.rebuild_required then
            report.rebuild_required[#report.rebuild_required + 1] = entry
        end
        return
    end

    local strat = cmp.decision
    local diskPrefix = util.join(st.pkg, key)
    local newPrefix = select(1, replace_literal(m.prefix or (old_store .. "/pkg/" .. key), old_store, new_store))
    local touchedFiles, patchedElfs = 0, 0

    if fs.isdir(diskPrefix) then
        -- 1. Rewrite text configs (.pc, .cmake, .la, shebang scripts) ONLY when needed
        if strat == "rewrite-prefix" or strat == "patchelf" or (old_store ~= new_store) then
            for _, sub in ipairs({ "bin", "sbin", "lib", "lib64", "share/pkgconfig", "share/cmake" }) do
                local maxD = (sub == "lib" or sub == "lib64") and 3 or 3
                for _, f in ipairs(walk_files(util.join(diskPrefix, sub), maxD)) do
                    if f:match("%.pc$") or f:match("%.cmake$") or f:match("%.la$") or is_text_script(f) then
                        local txt = fs.read(f)
                        if txt and txt:find(old_store, 1, true) then
                            local updated, changed = replace_literal(txt, old_store, new_store)
                            if changed and not opts.dry_run then
                                fs.write(f, updated)
                                touchedFiles = touchedFiles + 1
                            end
                        end
                    end
                end
            end
            local compPath = storeMod.compdb_json(st, key)
            if fs.isfile(compPath) then
                local ctxt = fs.read(compPath)
                if ctxt and ctxt:find(old_store, 1, true) then
                    local updated, changed = replace_literal(ctxt, old_store, new_store)
                    if changed and not opts.dry_run then
                        fs.write(compPath, updated)
                        touchedFiles = touchedFiles + 1
                    end
                end
            end
        end

        -- 2. Surgically run patchelf ONLY when decision == "patchelf" (ABI proven compatible,
        --    and RPATH or PT_INTERP genuinely needs updating). NEVER touch static or $ORIGIN ELFs!
        if strat == "patchelf" then
            local elfTargets, seenReal = {}, {}
            local function pushElf(f)
                local rp = (fs.realpath and fs.realpath(f)) or f
                if not seenReal[rp] and is_elf(f) then
                    seenReal[rp] = true
                    elfTargets[#elfTargets + 1] = f
                end
            end
            for _, sub in ipairs({ "bin", "sbin" }) do
                for _, f in ipairs(walk_files(util.join(diskPrefix, sub), 2)) do
                    pushElf(f)
                end
            end
            for _, sub in ipairs({ "lib", "lib64" }) do
                for _, f in ipairs(walk_files(util.join(diskPrefix, sub), 2)) do
                    if util.basename(f):match("%.so") then
                        pushElf(f)
                    end
                end
            end

            if #elfTargets > 0 then
                if not patchelf then
                    report.warnings[#report.warnings + 1] =
                        key .. ": " .. #elfTargets .. " ELF file(s) need patchelf, but patchelf is not installed (run: gcpkg install patchelf)"
                else
                    for _, ef in ipairs(elfTargets) do
                        local didPatch = false
                        local ok, rpath, rcR = pcall(gcpkg.capture, { patchelf, "--print-rpath", ef }, { toolchain = false })
                        if ok and rcR == 0 and rpath then
                            rpath = rpath:gsub("%s+$", "")
                            if rpath ~= "" and rpath:find(old_store, 1, true) then
                                local newRpath = select(1, replace_literal(rpath, old_store, new_store))
                                if not opts.dry_run then
                                    local okSet = pcall(gcpkg.exec, { patchelf, "--set-rpath", newRpath, ef }, { toolchain = false })
                                    if not okSet then
                                        report.warnings[#report.warnings + 1] = key .. ": patchelf --set-rpath failed on " .. ef
                                    else
                                        didPatch = true
                                    end
                                else
                                    didPatch = true
                                end
                            end
                        end
                        if targetHost and targetHost.interp then
                            local okI, curInterp, rcI = pcall(gcpkg.capture, { patchelf, "--print-interpreter", ef }, { toolchain = false })
                            if okI and rcI == 0 and curInterp then
                                curInterp = curInterp:gsub("%s+$", "")
                                if curInterp ~= "" and curInterp ~= targetHost.interp then
                                    if not opts.dry_run then
                                        local okSet = pcall(gcpkg.exec, { patchelf, "--set-interpreter", targetHost.interp, ef }, { toolchain = false })
                                        if not okSet then
                                            report.warnings[#report.warnings + 1] = key .. ": patchelf --set-interpreter failed on " .. ef
                                        else
                                            didPatch = true
                                        end
                                    else
                                        didPatch = true
                                    end
                                end
                            end
                        end
                        if didPatch then patchedElfs = patchedElfs + 1 end
                    end
                end
            end
        end
    end

    -- 3. Update manifest fields to point at new_store (preserve nil fields cleanly)
    m.prefix = newPrefix
    if type(m.src) == "string" and m.src ~= "" then
        m.src = select(1, replace_literal(m.src, old_store, new_store))
    end
    m.includes = rewrite_list(m.includes, old_store, new_store)
    m.libdirs = rewrite_list(m.libdirs, old_store, new_store)
    m.binaries = rewrite_list(m.binaries, old_store, new_store)
    m.link_flags = rewrite_list(m.link_flags, old_store, new_store)
    if type(m.pkgconfig_dirs) == "table" then
        m.pkgconfig_dirs = rewrite_list(m.pkgconfig_dirs, old_store, new_store)
    end
    if type(m.elf_audit) == "table" and type(m.elf_audit.rpaths) == "table" then
        m.elf_audit.rpaths = rewrite_list(m.elf_audit.rpaths, old_store, new_store)
        m.elf_audit.has_old_store_rpath = false
    end
    if type(m.compdb) == "string" and m.compdb ~= "" then
        m.compdb = select(1, replace_literal(m.compdb, old_store, new_store))
    end
    if type(m.compdb_jsonl) == "string" and m.compdb_jsonl ~= "" then
        m.compdb_jsonl = select(1, replace_literal(m.compdb_jsonl, old_store, new_store))
    end
    if not opts.dry_run then
        storeMod.write_manifest(st, key, m)
    end

    report.relocated[#report.relocated + 1] = {
        key = key,
        strategy = strat,
        ring = cmp.ring,
        rewritten_files = touchedFiles,
        patched_elfs = patchedElfs,
    }
end

--- Compute a read-only 4-tier migration plan (`reuse-direct` / `rewrite-prefix`
--- / `patchelf` / `rebuild`) for every selected package in `st` against `targetHost`.
function M.plan_migration(st, old_store, new_store, targetHost, opts)
    opts = opts or {}
    local abiMod = require("gcpkg.abi")
    if not targetHost then
        targetHost = require("gcpkg.host_facts").collect()
    end
    local plan = {
        old_store = old_store or st.root,
        new_store = new_store or st.root,
        target_host = targetHost,
        reuse_direct = {},
        rewrite_prefix = {},
        patchelf = {},
        rebuild = {},
    }
    for _, key in ipairs(M.select_keys(st, opts)) do
        local m = storeMod.read_manifest(st, key)
        if m then
            local cmp = abiMod.compare(m, targetHost, {
                old_store = plan.old_store,
                new_store = plan.new_store,
                strict_gpu_sass = opts.strict_gpu_sass,
                allow_ring3_relocate = opts.allow_ring3_relocate,
            })
            local rec = {
                key = key, name = m.name, version = m.version,
                decision = cmp.decision, ring = cmp.ring,
                reasons = cmp.reasons, warnings = cmp.warnings,
            }
            if cmp.decision == "reuse-direct" then
                plan.reuse_direct[#plan.reuse_direct + 1] = rec
            elseif cmp.decision == "rewrite-prefix" then
                plan.rewrite_prefix[#plan.rewrite_prefix + 1] = rec
            elseif cmp.decision == "patchelf" then
                plan.patchelf[#plan.patchelf + 1] = rec
            else
                plan.rebuild[#plan.rebuild + 1] = rec
            end
        end
    end
    return plan
end

--- Relocate packages in-place inside local store `st` from `old_store` to `new_store`.
function M.relocate_store(st, old_store, new_store, opts)
    opts = opts or {}
    new_store = new_store or st.root
    local patchelf = find_patchelf(opts.tool_store or st)
    local report = {
        relocated = {},
        reinstall_required = {},
        rebuild_required = {},
        warnings = {},
    }
    local keys = M.select_keys(st, opts)
    for _, key in ipairs(keys) do
        relocate_one(st, key, old_store, new_store, patchelf, opts, report)
    end
    return report
end

local function is_core_os_so(soname)
    return soname:match("^libc%.so") or soname:match("^libm%.so")
        or soname:match("^libdl%.so") or soname:match("^libpthread%.so")
        or soname:match("^librt%.so") or soname:match("^libresolv%.so")
        or soname:match("^libgcc_s%.so") or soname:match("^libstdc%+%+%.so")
        or soname:match("^ld%-linux") or soname:match("^linux%-vdso")
        or soname:match("^ld%-musl") or soname:match("^libc%.musl")
end

--- Bundle the gcpkg binary + Lua engine (+ non-glibc runtime .so libs + optional ports registry) into `stageDir`.
local function bundle_gcpkg_runtime(stageDir, patchelf, opts)
    local binDst = util.join(stageDir, "bin")
    local libDst = util.join(stageDir, "lib", "gcpkg")
    local shareDst = util.join(stageDir, "share", "gcpkg")
    fs.mkdirs(binDst)
    fs.mkdirs(shareDst)

    local exe = gcpkg.exe
    if exe and fs.isfile(exe) then
        local dstExe = util.join(binDst, "gcpkg")
        gcpkg.exec({ "cp", "-af", exe, dstExe }, {})
        local intercept = util.join(util.dirname(exe), "gcpkg-intercept")
        if fs.isfile(intercept) then
            gcpkg.exec({ "cp", "-af", intercept, util.join(binDst, "gcpkg-intercept") }, {})
        end
        -- Bundle non-glibc shared library dependencies (liblua5.4, libyaml-cpp, libarchive, libcurl, ...)
        -- and stamp $ORIGIN/../lib/gcpkg RUNPATH so the migrated gcpkg runs on clean hosts.
        if patchelf then
            local ok, lddOut = pcall(gcpkg.capture, { "ldd", exe }, {})
            if ok and lddOut then
                local bundled = 0
                for line in lddOut:gmatch("[^\r\n]+") do
                    local soname, resolved = line:match("^%s*([^%s]+)%s*=>%s*(/[^%s]+)")
                    if soname and resolved and not is_core_os_so(soname) and fs.isfile(resolved) then
                        if bundled == 0 then fs.mkdirs(libDst) end
                        gcpkg.exec({ "cp", "-Lf", resolved, util.join(libDst, soname) }, {})
                        bundled = bundled + 1
                    end
                end
                if bundled > 0 then
                    pcall(gcpkg.exec, { patchelf, "--force-rpath", "--set-rpath", "$ORIGIN/../lib/gcpkg", dstExe }, {})
                end
            end
        end
    end
    local share = gcpkg.share
    if share and fs.isdir(util.join(share, "lua")) then
        gcpkg.exec({ "cp", "-af", util.join(share, "lua"), util.join(shareDst, "lua") }, {})
    end
    if opts.with_ports ~= false and share and fs.isdir(util.join(share, "ports")) then
        gcpkg.exec({ "cp", "-af", util.join(share, "ports"), util.join(shareDst, "ports") }, {})
    end
    if opts.with_ports ~= false and share and fs.isdir(util.join(share, "core-ports")) then
        gcpkg.exec({ "cp", "-af", util.join(share, "core-ports"), util.join(shareDst, "core-ports") }, {})
    end
end

--- Emit REINSTALL_SYSTEM_PORTS.txt and executable reinstall-system-ports.sh
-- inside `stageDir` whenever `scope=system` packages were present in the selection.
local function write_reinstall_plan(stageDir, targetPath, reinstallList)
    if not reinstallList or #reinstallList == 0 then return end
    local lines = {
        "# System-scoped packages that MUST be reinstalled on the destination host:",
        "# Target store: " .. tostring(targetPath),
        "",
    }
    local script = {
        "#!/usr/bin/env bash",
        "set -euo pipefail",
        'export GCPKG_STORE="${GCPKG_STORE:-' .. tostring(targetPath):gsub('["$`\\]', "\\%0") .. '}"',
        'GCPKG_BIN="${GCPKG_BIN:-$GCPKG_STORE/bin/gcpkg}"',
        '[ -x "$GCPKG_BIN" ] || GCPKG_BIN="gcpkg"',
        "",
    }
    for _, r in ipairs(reinstallList) do
        local fstr = ""
        for _, f in ipairs(r.features or {}) do
            fstr = fstr .. " --feature=" .. shquote(f)
        end
        lines[#lines + 1] = string.format("- %s (%s@%s) effects=[%s]",
            r.key, r.name, tostring(r.version or ""), table.concat(r.effects or {}, ", "))
        local targetSpec = (r.version and tostring(r.version) ~= "")
            and (tostring(r.name) .. "@" .. tostring(r.version))
            or tostring(r.name)
        script[#script + 1] = string.format('"$GCPKG_BIN" install %s%s',
            shquote(targetSpec), fstr)
    end
    fs.write(util.join(stageDir, "REINSTALL_SYSTEM_PORTS.txt"), table.concat(lines, "\n") .. "\n")
    local shPath = util.join(stageDir, "reinstall-system-ports.sh")
    fs.write(shPath, table.concat(script, "\n") .. "\n")
    fs.chmod(shPath, 493) -- 0755
end

--- Migrate/relocate packages across local paths or over SSH:
--   * Local -> Local (in-place when src==dst, or copy+relocate when src~=dst)
--   * Local -> Remote SSH (`ssh://[user@]host[:port]/path` or `user@host:/path`)
--   * Remote SSH -> Local
-- Options:
--   pkgs        : optional list of port names or keys (default: all)
--   with_deps   : include transitive closure when pkgs is set (default: true)
--   with_gcpkg  : bundle gcpkg binary + lua engine (+ ports unless with_ports=false)
--   with_src    : also migrate <store>/src/<key> (for remote clangd source navigation)
--   ssh_key     : optional SSH identity file path
--   dry_run     : compute migration plan without modifying files or transferring
function M.migrate(src_spec, dst_spec, opts)
    opts = opts or {}
    local src = M.parse_target(src_spec)
    local dst = M.parse_target(dst_spec)

    if src.kind == "ssh" and dst.kind == "ssh" then
        error("relocate/migrate: SSH-to-SSH direct transfer is not supported; pull locally then push")
    end

    -- Case 1: Remote SSH -> Local pull + relocate
    if src.kind == "ssh" and dst.kind == "local" then
        local dstRoot = util.abs(dst.path)
        paths.allow_root(dstRoot)
        local dstStore = storeMod.new(dstRoot)
        if not opts.dry_run then
            local sshParts = ssh_cmd_parts(src, opts)
            local sshPrefix = {}
            for _, p in ipairs(sshParts) do sshPrefix[#sshPrefix + 1] = shquote(p) end
            local tools = require("gcpkg.tools")
            local tarBin = tools.resolve("tar", dstRoot)
            local remoteCmd = "cd " .. shquote(src.path) ..
                              " && dirs=''; for d in pkg manifest compdb; do [ -d \"$d\" ] && dirs=\"$dirs $d\"; done;" ..
                              " [ -n \"$dirs\" ] && tar -cf - $dirs"
            local pipeline = "set -o pipefail; " .. table.concat(sshPrefix, " ") .. " " .. shquote(remoteCmd) ..
                             " | " .. shquote(tarBin) .. " -xf - -C " .. shquote(dstRoot)
            gcpkg.exec({ "bash", "-c", pipeline }, { env = tools.env(dstRoot), toolchain = false })
        end
        return M.relocate_store(dstStore, src.path, dstRoot, opts)
    end

    -- Source is local
    local srcRoot = util.abs(src.path)
    paths.allow_root(srcRoot)
    local srcStore = storeMod.new(srcRoot)

    -- Case 2: Local -> Local in-place relocation (same directory, rewriting old_prefix -> new_prefix)
    if dst.kind == "local" and util.abs(dst.path) == srcRoot then
        paths.allow_root(srcRoot)
        return M.relocate_store(srcStore, opts.old_prefix or srcRoot, srcRoot, opts)
    end

    -- Case 3: Local -> Local (different path) OR Local -> Remote SSH
    local keys = M.select_keys(srcStore, opts)
    local stageDir
    local cleanupStage = false
    if dst.kind == "local" then
        stageDir = util.abs(dst.path)
        paths.allow_root(stageDir)
    else
        stageDir = util.join(srcRoot, ".migrate-stage-" .. tostring(math.floor(gcpkg.sys.now() * 1000)))
        cleanupStage = true
        paths.allow_root(srcRoot)
    end

    local stageStore = storeMod.new(stageDir)
    local report = {
        relocated = {},
        reinstall_required = {},
        rebuild_required = {},
        warnings = {},
        bundled_gcpkg = (opts.with_gcpkg == true),
        target = dst.raw,
    }
    local patchelf = find_patchelf(srcStore)
    -- When pushing to a remote SSH host without explicit `opts.target_host`,
    -- do NOT compare/patch against the LOCAL host's ABI/PT_INTERP.
    local relocOpts = opts
    if dst.kind == "ssh" and not opts.target_host then
        relocOpts = util.merge(opts, { check_host = false })
    end

    local okRun, runErr = pcall(function()
        if not opts.dry_run then
            fs.mkdirs(stageStore.pkg)
            fs.mkdirs(stageStore.manifest)
            fs.mkdirs(stageStore.compdb)
            if opts.with_src then fs.mkdirs(stageStore.src) end
        end

        for _, key in ipairs(keys) do
            local m = storeMod.read_manifest(srcStore, key)
            if m then
                local scope = m.scope or "store"
                local strat = m.relocation and m.relocation.strategy or (scope == "system" and "reinstall" or "copy")
                if scope == "system" or strat == "reinstall" then
                    report.reinstall_required[#report.reinstall_required + 1] = {
                        key = key,
                        name = m.name,
                        version = m.version,
                        features = m.features or {},
                        effects = m.system_effects or {},
                    }
                else
                    if not opts.dry_run then
                        local srcPkg = util.join(srcStore.pkg, key)
                        if fs.isdir(srcPkg) then
                            local dstPkg = util.join(stageStore.pkg, key)
                            if fs.exists(dstPkg) then fs.rm(dstPkg) end
                            gcpkg.exec({ "cp", "-af", srcPkg, dstPkg }, { toolchain = false })
                        end
                        local srcMan = storeMod.manifest_path(srcStore, key)
                        if fs.isfile(srcMan) then
                            fs.copy(srcMan, storeMod.manifest_path(stageStore, key))
                        end
                        local srcComp = storeMod.compdb_json(srcStore, key)
                        if fs.isfile(srcComp) then
                            fs.copy(srcComp, storeMod.compdb_json(stageStore, key))
                        end
                        if opts.with_src then
                            local srcTree = util.join(srcStore.src, key)
                            if fs.isdir(srcTree) then
                                local dstTree = util.join(stageStore.src, key)
                                if fs.exists(dstTree) then fs.rm(dstTree) end
                                gcpkg.exec({ "cp", "-af", srcTree, dstTree }, { toolchain = false })
                            end
                        end
                    end
                    relocate_one(opts.dry_run and srcStore or stageStore, key, srcRoot, dst.path, patchelf, relocOpts, report)
                end
            end
        end

        if not opts.dry_run then
            if opts.with_gcpkg then
                bundle_gcpkg_runtime(stageDir, patchelf, opts)
            end
            write_reinstall_plan(stageDir, dst.path, report.reinstall_required)

            if dst.kind == "ssh" then
                local tools = require("gcpkg.tools")
                local tarBin = tools.resolve("tar", srcRoot)
                local sshParts = ssh_cmd_parts(dst, opts)
                local sshPrefix = {}
                for _, p in ipairs(sshParts) do sshPrefix[#sshPrefix + 1] = shquote(p) end
                local remoteCmd = "mkdir -p " .. shquote(dst.path) .. " && tar -xf - -C " .. shquote(dst.path)
                local pipeline = "set -o pipefail; " .. shquote(tarBin) .. " -cf - -C " .. shquote(stageDir) .. " . | " ..
                                 table.concat(sshPrefix, " ") .. " " .. shquote(remoteCmd)
                gcpkg.exec({ "bash", "-c", pipeline }, { env = tools.env(srcRoot), toolchain = false })
            end
        end
    end)

    if cleanupStage and fs.isdir(stageDir) then
        fs.rm(stageDir)
    end
    if not okRun then
        error(runErr, 0)
    end

    return report
end

return M
