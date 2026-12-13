-- gcpkg.relocate -- Pure microkernel store scope classification, granular
-- package/store migration, text prefix rewriting, binary relocation dispatch,
-- and pluggable remote store transfer.
--
-- Microkernel contract:
--   Contains ZERO binary format magic bytes, ZERO `patchelf` / `ldd` / `readelf`
--   invocations, ZERO `.pc`/`.cmake`/`.la` rules, ZERO `cp -af`/`tar`/`ssh`/`bash`
--   commands, and ZERO hardcoded core OS library lists.
--   All concrete mechanics delegate dynamically to:
--     * `gcpkg.channels` & `gcpkg.build_rules` (`relocatable_patterns()`)
--     * `gcpkg.providers.select("relocator")` (e.g. `patchelf--nixos/relocator.lua`)
--     * `gcpkg.providers.select("remote_transfer")` (e.g. `channels/ssh/provider.lua`)
--     * `gcpkg.platform` (`write_activate_script`)
--     * `gcpkg.elf` (platform-dispatched binary inspection)
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local storeMod = require("gcpkg.store")
local paths = require("gcpkg.paths")
local providers = require("gcpkg.providers")
local platform = require("gcpkg.platform")
local yaml = require("gcpkg.yaml")

local M = {}

local _portDir = _G.GCPKG_PORT_DIR
local _rmeta = nil
local function rmeta()
    if _rmeta then return _rmeta end
    if _portDir then
        local p = util.join(_portDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.relocate) == "table" then
                _rmeta = parsed.relocate
                return _rmeta
            end
        end
    end
    _rmeta = {}
    return _rmeta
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

local function copy_tree(src, dst)
    if fs.isdir(src) then
        fs.mkdirs(dst)
        for _, entry in ipairs(fs.listdir(src) or {}) do
            copy_tree(util.join(src, entry), util.join(dst, entry))
        end
    elseif fs.isfile(src) then
        fs.copy(src, dst)
    end
end

local function collect_relocatable_patterns()
    local subdirs, exts = {}, {}
    local seenSub, seenExt = {}, {}
    local function add(tbl)
        if type(tbl) ~= "table" then return end
        for _, d in ipairs(tbl.subdirs or {}) do
            if not seenSub[d] then seenSub[d] = true; subdirs[#subdirs + 1] = d end
        end
        for _, e in ipairs(tbl.extensions or {}) do
            if not seenExt[e] then seenExt[e] = true; exts[#exts + 1] = e end
        end
    end
    local okBr, brMod = pcall(require, "gcpkg.build_rules")
    if okBr and brMod and type(brMod.loaded_plugins) == "function" then
        for _, item in ipairs(brMod.loaded_plugins()) do
            if type(item.mod.relocatable_patterns) == "function" then
                local ok, r = pcall(item.mod.relocatable_patterns)
                if ok then add(r) end
            end
        end
    end
    local okCh, chMod = pcall(require, "gcpkg.channels")
    if okCh and chMod and type(chMod.loaded_plugins) == "function" then
        for _, item in ipairs(chMod.loaded_plugins()) do
            if type(item.mod.relocatable_patterns) == "function" then
                local ok, r = pcall(item.mod.relocatable_patterns)
                if ok then add(r) end
            end
        end
    end
    return subdirs, exts
end

--- Parse a store target string using registered `remote_transfer` providers,
-- falling back to a local store path descriptor.
function M.parse_target(spec)
    if not spec or spec == "" then
        return { kind = "local", path = "", raw = "" }
    end
    local s = tostring(spec)
    for _, tr in ipairs(providers.all("remote_transfer")) do
        if type(tr.parse_target) == "function" then
            local ok, parsed = pcall(tr.parse_target, s)
            if ok and type(parsed) == "table" then
                parsed._provider = tr
                return parsed
            end
        end
    end
    return { kind = "local", path = s:gsub("/+$", ""), raw = s }
end

function M.is_remote(spec)
    return M.parse_target(spec).kind ~= "local"
end

function M.inspect(prefix, spec, exports, storeRoot)
    spec = spec or {}
    exports = exports or {}
    local isMeta = (spec._is_meta == true) or (exports.meta == true)
    local scope = exports.scope or spec.scope
    if not scope then
        scope = (spec.sdk and not isMeta) and "system" or "store"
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
                needs_binary_relocate = false,
                needs_prefix_rewrite = false,
                binary_count = 0,
                elf_count = 0,
            },
        }
    end

    if isMeta or not prefix or not fs.isdir(prefix) then
        return {
            scope = "store",
            system_effects = {},
            relocation = {
                strategy = "copy",
                needs_binary_relocate = false,
                needs_prefix_rewrite = false,
                binary_count = 0,
                elf_count = 0,
            },
        }
    end

    local binMod = require("gcpkg.elf")
    local audit = binMod.inspect_prefix(prefix, storeRoot)
    local binCount = tonumber(audit.binary_count) or tonumber(audit.elf_count) or 0
    local needsBinaryReloc = (binCount > 0) and (audit.has_old_store_rpath == true)
    local needsTextRewrite = false

    local relocSubdirs, relocExts = collect_relocatable_patterns()
    for _, sub in ipairs(relocSubdirs) do
        local files = walk_files(util.join(prefix, sub), 3)
        if #files > 0 then
            if storeRoot and storeRoot ~= "" then
                for _, f in ipairs(files) do
                    local txt = fs.read(f)
                    if txt and txt:find(storeRoot, 1, true) then
                        needsTextRewrite = true
                        break
                    end
                end
            else
                needsTextRewrite = true
            end
        end
        if needsTextRewrite then break end
    end
    if not needsTextRewrite and #relocExts > 0 then
        for _, sub in ipairs(rmeta().lib_subdirs or { "lib", "lib64" }) do
            for _, f in ipairs(walk_files(util.join(prefix, sub), 2)) do
                local base = util.basename(f)
                for _, extPat in ipairs(relocExts) do
                    if base:match(extPat) then
                        local txt = fs.read(f)
                        if not storeRoot or storeRoot == "" or (txt and txt:find(storeRoot, 1, true)) then
                            needsTextRewrite = true
                            break
                        end
                    end
                end
                if needsTextRewrite then break end
            end
            if needsTextRewrite then break end
        end
    end
    if not needsTextRewrite and fs.isdir(util.join(prefix, "bin")) then
        for _, f in ipairs(walk_files(util.join(prefix, "bin"), 1)) do
            if is_text_script(f) then
                local txt = fs.read(f)
                if txt and storeRoot and storeRoot ~= "" and txt:find(storeRoot, 1, true) then
                    needsTextRewrite = true
                    break
                end
            end
        end
    end

    local strategy = "copy"
    if needsBinaryReloc then
        strategy = "binary-relocate"
    elseif needsTextRewrite then
        strategy = "text-rewrite"
    end

    return {
        scope = "store",
        system_effects = {},
        binary_audit = audit,
        elf_audit = audit,
        highest_ring = audit.highest_ring or 0,
        relocation = {
            strategy = strategy,
            needs_binary_relocate = needsBinaryReloc,
            needs_prefix_rewrite = needsTextRewrite,
            binary_count = binCount,
            elf_count = binCount,
            static_only = audit.static_only == true,
            highest_ring = audit.highest_ring or 0,
        },
    }
end

local function rewrite_str(s, old_store, new_store)
    if type(s) ~= "string" or old_store == "" or old_store == new_store then
        return s, false
    end
    local escaped = old_store:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    local repl = new_store:gsub("%%", "%%%%")
    local out, n = s:gsub(escaped, repl)
    return out, (n > 0)
end

local function rewrite_list(list, old_store, new_store)
    if type(list) ~= "table" then return list end
    local out = {}
    for i, v in ipairs(list) do
        if type(v) == "string" then
            local nv = rewrite_str(v, old_store, new_store)
            out[i] = nv
        else
            out[i] = v
        end
    end
    return out
end

local function rewrite_text_file(path, old_store, new_store, dryRun)
    local text = fs.read(path)
    if not text or not text:find(old_store, 1, true) then return false end
    if not dryRun then
        local updated = rewrite_str(text, old_store, new_store)
        fs.write(path, updated)
    end
    return true
end

function M.collect_closure(st, seedKeys)
    local visited, ordered = {}, {}
    local function visit(key)
        if not key or key == "" or visited[key] then return end
        visited[key] = true
        local m = storeMod.read_manifest(st, key)
        if not m then return end
        for _, d in ipairs(m.deps or {}) do
            if type(d) == "string" then visit(d) end
        end
        ordered[#ordered + 1] = key
    end
    if seedKeys and #seedKeys > 0 then
        for _, k in ipairs(seedKeys) do visit(k) end
    else
        for _, k in ipairs(storeMod.list_manifests(st)) do visit(k) end
    end
    return ordered
end

function M.resolve_keys(st, names)
    local allKeys = storeMod.list_manifests(st)
    if not names or #names == 0 then return allKeys end
    local matched, seen = {}, {}
    for _, raw in ipairs(names) do
        local q = tostring(raw)
        local found = false
        for _, k in ipairs(allKeys) do
            if k == q then
                if not seen[k] then seen[k] = true; matched[#matched + 1] = k end
                found = true
            end
        end
        if not found then
            for _, k in ipairs(allKeys) do
                local m = storeMod.read_manifest(st, k)
                if m and (m.name == q or m.key == q or k:sub(1, #q + 1) == q .. "-") then
                    if not seen[k] then seen[k] = true; matched[#matched + 1] = k end
                    found = true
                end
            end
        end
        if not found then
            error("package '" .. q .. "' not found in store " .. st.root)
        end
    end
    return M.collect_closure(st, matched)
end

local function relocate_one(st, key, old_store, new_store, opts, report)
    local m = storeMod.read_manifest(st, key)
    if not m then return end
    local scope = m.scope or "store"
    if scope == "system" then
        local item = {
            key = key, name = m.name or key, version = m.version or "",
            system_effects = m.system_effects or {},
            effects = m.system_effects or {},
        }
        report.system_reinstall[#report.system_reinstall + 1] = item
        if report.reinstall_required then
            report.reinstall_required[#report.reinstall_required + 1] = item
        end
        return
    end

    local prefix = util.join(st.pkg, key)
    local textRewritten, patchedBins = 0, 0
    if fs.isdir(prefix) and old_store ~= "" and old_store ~= new_store then
        local relocSubdirs, relocExts = collect_relocatable_patterns()
        local textTargets, seenText = {}, {}
        local function addText(f)
            if not seenText[f] then seenText[f] = true; textTargets[#textTargets + 1] = f end
        end
        for _, sub in ipairs(relocSubdirs) do
            for _, f in ipairs(walk_files(util.join(prefix, sub), 4)) do addText(f) end
        end
        if #relocExts > 0 then
            for _, sub in ipairs(rmeta().lib_subdirs or { "lib", "lib64" }) do
                for _, f in ipairs(walk_files(util.join(prefix, sub), 2)) do
                    local base = util.basename(f)
                    for _, extPat in ipairs(relocExts) do
                        if base:match(extPat) then addText(f); break end
                    end
                end
            end
        end
        for _, sub in ipairs(rmeta().bin_subdirs or { "bin", "sbin" }) do
            for _, f in ipairs(walk_files(util.join(prefix, sub), 1)) do
                if is_text_script(f) then addText(f) end
            end
        end
        for _, tf in ipairs(textTargets) do
            if rewrite_text_file(tf, old_store, new_store, opts.dry_run) then
                textRewritten = textRewritten + 1
            end
        end

        local relocator = providers.select("relocator", { store = opts.tool_store or st })
        if relocator and type(relocator.relocate_prefix) == "function" then
            patchedBins = relocator.relocate_prefix(prefix, old_store, new_store,
                util.merge(opts, { key = key, store = st }), report) or 0
        end
    end

    if old_store ~= "" and old_store ~= new_store then
        for _, field in ipairs(rmeta().manifest_path_fields or { "prefix", "compdb", "compdb_jsonl", "source_dir", "build_dir" }) do
            if type(m[field]) == "string" then m[field] = rewrite_str(m[field], old_store, new_store) end
        end
        for k, v in pairs(m) do
            if type(v) == "table" and #v > 0 and type(v[1]) == "string" then
                m[k] = rewrite_list(v, old_store, new_store)
            end
        end
        local audit = m.binary_audit or m.elf_audit
        if type(audit) == "table" and type(audit.rpaths) == "table" then
            audit.rpaths = rewrite_list(audit.rpaths, old_store, new_store)
            audit.has_old_store_rpath = false
        end
        if type(m.native_plugin) == "table" and type(m.native_plugin.path) == "string" then
            m.native_plugin.path = rewrite_str(m.native_plugin.path, old_store, new_store)
        end
        if type(m.native_plugins) == "table" then
            for _, np in ipairs(m.native_plugins) do
                if type(np) == "table" and type(np.path) == "string" then
                    np.path = rewrite_str(np.path, old_store, new_store)
                end
            end
        end
        if not opts.dry_run then
            storeMod.write_manifest(st, key, m)
            for _, p in ipairs({ storeMod.compdb_json(st, key), storeMod.compdb_jsonl(st, key) }) do
                if fs.isfile(p) then rewrite_text_file(p, old_store, new_store, false) end
            end
        end
    end

    report.relocated[#report.relocated + 1] = {
        key = key, name = m.name or key, version = m.version or "",
        text_rewritten = textRewritten,
        patched_binaries = patchedBins,
        patched_elfs = patchedBins,
    }
end

local function has_ring3_manifest(st, keys)
    local abi = require("gcpkg.abi")
    for _, key in ipairs(keys or {}) do
        local m = storeMod.read_manifest(st, key)
        if m and m.scope ~= "system" then
            local audit = m.binary_audit or m.elf_audit or {}
            local rel = m.relocation or {}
            local ring = tonumber(m.compat_ring) or tonumber(audit.highest_ring) or tonumber(rel.highest_ring) or 0
            if ring >= abi.RING.KERNEL_DRIVER then
                return true
            end
        end
    end
    return false
end

function M.plan(st, targetHost, opts)
    opts = opts or {}
    local abi = require("gcpkg.abi")
    local pkgFilter = opts.packages or opts.pkgs
    local keys = pkgFilter and #pkgFilter > 0
        and M.resolve_keys(st, pkgFilter)
        or storeMod.list_manifests(st)
    local needSlow = (not targetHost) and has_ring3_manifest(st, keys)
    local target = targetHost or require("gcpkg.host_facts").collect({ fast = not needSlow })
    local plan = {
        target_host = target,
        total = #keys,
        reuse_direct = {},
        rewrite_prefix = {},
        binary_relocate = {},
        rebuild = {},
        reinstall = {},
        items = {},
    }
    for _, key in ipairs(keys) do
        local m = storeMod.read_manifest(st, key)
        if m then
            local cmp = abi.compare_host(m, target, {
                new_store = opts.new_store,
                old_store = opts.old_store or st.root,
                require_cxx_stdlib = opts.require_cxx_stdlib,
                allow_in_place = opts.allow_in_place,
            })
            local rec = {
                key = key, name = m.name or key, version = m.version or "",
                ring = cmp.ring or 0, reasons = cmp.reasons or {}, compare = cmp,
            }
            plan.items[#plan.items + 1] = rec
            if cmp.decision == "reuse-direct" or cmp.decision == "copy" then
                plan.reuse_direct[#plan.reuse_direct + 1] = rec
            elseif cmp.decision == "rewrite-prefix" or cmp.decision == "text-rewrite" then
                plan.rewrite_prefix[#plan.rewrite_prefix + 1] = rec
            elseif cmp.decision == "binary-relocate" then
                plan.binary_relocate[#plan.binary_relocate + 1] = rec
            elseif cmp.decision == "reinstall" then
                plan.reinstall[#plan.reinstall + 1] = rec
            else
                plan.rebuild[#plan.rebuild + 1] = rec
            end
        end
    end
    return plan
end

function M.plan_migration(st, old_store, new_store, targetHost, opts)
    opts = util.merge(opts or {}, { old_store = old_store, new_store = new_store })
    return M.plan(st, targetHost, opts)
end

function M.relocate_store(st, old_store, new_store, opts)
    opts = opts or {}
    local keys = opts.packages and #opts.packages > 0
        and M.resolve_keys(st, opts.packages)
        or storeMod.list_manifests(st)
    local report = {
        old_store = old_store, new_store = new_store,
        dry_run = opts.dry_run == true,
        relocated = {}, system_reinstall = {}, reinstall_required = {},
        incompatible = {}, warnings = {},
    }
    for _, key in ipairs(keys) do
        relocate_one(st, key, old_store, new_store, opts, report)
    end
    return report
end

local function bundle_gcpkg_runtime(stageDir, opts)
    local exe = gcpkg and gcpkg.exe
    if not exe or exe == "" or not fs.isfile(exe) then return end
    local binDir = util.join(stageDir, "bin")
    local libDir = util.join(stageDir, "lib", "gcpkg")
    local shareDir = util.join(stageDir, "share", "gcpkg")
    fs.mkdirs(binDir)
    fs.mkdirs(libDir)
    fs.mkdirs(shareDir)

    local dstExe = util.join(binDir, util.basename(exe))
    fs.copy(exe, dstExe)
    fs.chmod(dstExe, 493)

    local intercept = gcpkg.sys.wrapper_bin and gcpkg.sys.wrapper_bin()
    if intercept and fs.isfile(intercept) then
        local dstInt = util.join(binDir, util.basename(intercept))
        fs.copy(intercept, dstInt)
        fs.chmod(dstInt, 493)
    end

    local relocator = providers.select("relocator", { store = opts.tool_store or opts.store })
    if relocator and type(relocator.bundle_runtime_libs) == "function" then
        relocator.bundle_runtime_libs(exe, dstExe, libDir, opts)
    end

    local srcShare = (gcpkg.sys.share and gcpkg.sys.share()) or gcpkg.share
    if srcShare and fs.isdir(util.join(srcShare, "lua")) then
        copy_tree(util.join(srcShare, "lua"), util.join(shareDir, "lua"))
    end
    if opts.with_ports and srcShare then
        for _, d in ipairs(rmeta().bundle_port_dirs or { "core-ports", "ports" }) do
            if fs.isdir(util.join(srcShare, d)) then
                copy_tree(util.join(srcShare, d), util.join(shareDir, d))
            end
        end
    end

    platform.call("write_activate_script", util.join(binDir, "activate-gcpkg.sh"),
        rmeta().activate_script_lines or {})
end

function M.migrate(srcSpec, dstSpec, opts)
    opts = opts or {}
    local src = M.parse_target(srcSpec)
    local dst = M.parse_target(dstSpec)
    local log = require("gcpkg.log")

    if src.kind ~= "local" and dst.kind ~= "local" then
        error("relocate/migrate: remote-to-remote direct transfer is not supported; pull locally then push")
    end

    -- Case 1: Remote -> Local pull + relocate
    if src.kind ~= "local" and dst.kind == "local" then
        local dstRoot = util.abs(dst.path)
        paths.allow_root(dstRoot)
        local dstStore = storeMod.new(dstRoot)
        if not opts.dry_run then
            log.step("pulling remote store " .. src.raw .. " -> " .. dstRoot)
            assert(src._provider and type(src._provider.pull) == "function",
                "remote transfer provider '" .. tostring(src.scheme) .. "' does not implement pull()")
            src._provider.pull(src, dstRoot, opts)
        end
        return M.relocate_store(dstStore, src.path, dstRoot, opts)
    end

    local srcRoot = util.abs(src.path)
    paths.allow_root(srcRoot)
    local srcStore = storeMod.new(srcRoot)

    -- Case 2: Local in-place rewrite
    if dst.kind == "local" and util.abs(dst.path) == srcRoot then
        local oldRoot = opts.old_store or srcRoot
        return M.relocate_store(srcStore, oldRoot, srcRoot, opts)
    end

    -- Case 3: Local -> Local (different path) OR Local -> Remote
    local keys = opts.packages and #opts.packages > 0
        and M.resolve_keys(srcStore, opts.packages)
        or storeMod.list_manifests(srcStore)

    local stageDir
    if dst.kind == "local" then
        stageDir = util.abs(dst.path)
        paths.allow_root(stageDir)
    else
        stageDir = util.join(srcStore.root, ".gcpkg", "migrate-stage-" .. tostring(os.time()))
        fs.rm(stageDir)
    end

    local stageStore
    if not opts.dry_run then
        stageStore = storeMod.new(stageDir)
    end

    local report = {
        old_store = srcRoot, new_store = dst.path,
        remote = dst.kind ~= "local" and dst.raw or nil,
        dry_run = opts.dry_run == true,
        relocated = {}, system_reinstall = {}, reinstall_required = {},
        incompatible = {}, warnings = {},
        bundled_gcpkg = opts.with_gcpkg == true,
        remote_host_probed = false,
    }

    -- Remote deployment ABI accuracy:
    --   1. When pushing to a remote store (`ssh://...`) and no explicit `opts.target_host`
    --      was supplied, actively probe the ACTUAL remote host ABI via `dst._provider.probe_host`.
    --   2. NEVER silently assume local host ABI == remote host ABI, and NEVER copy
    --      host-specific compiled `.so` plugin caches (`<store>/.gcpkg/plugins/`) across hosts!
    local targetHost = opts.target_host
    if dst.kind ~= "local" and not targetHost then
        if dst._provider and type(dst._provider.probe_host) == "function" then
            local okP, probed, probeErr = pcall(dst._provider.probe_host, dst, opts)
            if okP and type(probed) == "table" then
                targetHost = probed
                report.remote_host_probed = true
                report.target_host = probed
            else
                local msg = "remote ABI probe failed for " .. tostring(dst.raw) .. ": " .. tostring(probeErr or probed)
                if opts.strict_remote_abi == true then
                    error("relocate.migrate: " .. msg, 0)
                end
                report.warnings[#report.warnings + 1] = msg .. " (ABI verification skipped; pass --target-host or ensure SSH reachability)"
                targetHost = nil
            end
        end
    elseif not targetHost then
        local needSlow = has_ring3_manifest(srcStore, keys)
        targetHost = require("gcpkg.host_facts").collect({ fast = not needSlow })
    end
    local abi = require("gcpkg.abi")
    local forceAbi = opts.force_abi == true

    for _, key in ipairs(keys) do
        local m = storeMod.read_manifest(srcStore, key)
        if m then
            if m.scope == "system" then
                local item = {
                    key = key, name = m.name or key, version = m.version or "",
                    system_effects = m.system_effects or {},
                    effects = m.system_effects or {},
                }
                report.system_reinstall[#report.system_reinstall + 1] = item
                report.reinstall_required[#report.reinstall_required + 1] = item
            else
                local cmp = targetHost and abi.compare_host(m, targetHost, {
                    new_store = dst.path, old_store = srcRoot,
                    require_cxx_stdlib = opts.require_cxx_stdlib,
                }) or nil
                if cmp and not cmp.compatible and not forceAbi then
                    local incItem = {
                        key = key, name = m.name or key, version = m.version or "",
                        ring = cmp.ring, reasons = cmp.reasons,
                        diagnostics = cmp.diagnostics, decision = cmp.decision,
                    }
                    report.incompatible[#report.incompatible + 1] = incItem
                    report.reinstall_required[#report.reinstall_required + 1] = incItem
                else
                    if not opts.dry_run then
                        local srcPkg = util.join(srcStore.pkg, key)
                        if fs.isdir(srcPkg) then
                            local dstPkg = util.join(stageStore.pkg, key)
                            fs.rm(dstPkg)
                            copy_tree(srcPkg, dstPkg)
                        end
                        storeMod.write_manifest(stageStore, key, util.deepcopy(m))
                        for _, ext in ipairs({ ".json", ".jsonl" }) do
                            local sc = util.join(srcStore.compdb, key .. ext)
                            if fs.isfile(sc) then fs.copy(sc, util.join(stageStore.compdb, key .. ext)) end
                        end
                        if opts.with_src then
                            local ss = util.join(srcStore.src, key)
                            if fs.isdir(ss) then
                                local ds = util.join(stageStore.src, key)
                                fs.rm(ds)
                                copy_tree(ss, ds)
                            end
                        end
                    end
                    local relocOpts = util.merge(opts, { target_host = targetHost, tool_store = srcStore })
                    relocate_one(opts.dry_run and srcStore or stageStore, key, srcRoot, dst.path, relocOpts, report)
                end
            end
        end
    end

    -- Safety guarantee: never leak host-ABI compiled native plugin caches across stores.
    if not opts.dry_run and stageDir then
        local stagedPlugins = util.join(stageDir, ".gcpkg", "plugins")
        if fs.isdir(stagedPlugins) then
            fs.rm(stagedPlugins)
        end
    end

    if opts.with_gcpkg and not opts.dry_run then
        bundle_gcpkg_runtime(stageDir, util.merge(opts, { tool_store = srcStore }))
    end

    if dst.kind ~= "local" then
        if not opts.dry_run then
            log.step("pushing " .. #report.relocated .. " relocated package(s) -> " .. dst.raw)
            assert(dst._provider and type(dst._provider.push) == "function",
                "remote transfer provider '" .. tostring(dst.scheme) .. "' does not implement push()")
            dst._provider.push(stageDir, dst, srcRoot, opts)
            fs.rm(stageDir)
        end
    end

    return report
end

return M
