-- gcpkg.relocate -- port scope classification (store-only vs system-affecting)
-- and store export/migration relocation (prefix rewrite + patchelf RPATH fixup).
--
-- Scope contract:
--   * scope = "store"  (default): port writes strictly inside <store>/pkg/<key>.
--     Portable across machines/store paths via copy + text prefix rewrite + patchelf.
--   * scope = "system": port touches host/system paths (udev, systemd, /etc, kernel
--     modules, or binds to a host-installed external SDK). Migration to a new machine
--     MUST reinstall/re-probe this port rather than copying its store prefix.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local storeMod = require("gcpkg.store")

local M = {}

local function is_elf(path)
    local data = fs.read(path)
    return data ~= nil and data:sub(1, 4) == "\127ELF"
end

local function is_text_script(path)
    local data = fs.read(path)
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

--- Inspect an installed port prefix and classify its scope & relocation strategy.
function M.inspect(prefix, spec, exports)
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

    local elfCount = 0
    local needsPrefixRewrite = false

    -- 1. Check ELF binaries & shared objects (bin/, sbin/, lib/, lib64/)
    for _, sub in ipairs({ "bin", "sbin" }) do
        for _, f in ipairs(walk_files(util.join(prefix, sub), 2)) do
            if is_elf(f) then
                elfCount = elfCount + 1
            elseif is_text_script(f) then
                local txt = fs.read(f)
                if txt and txt:find(prefix, 1, true) then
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
                if fs.isfile(f) then
                    if name:match("%.so") and is_elf(f) then
                        elfCount = elfCount + 1
                    elseif name:match("%.la$") then
                        local txt = fs.read(f)
                        if txt and txt:find(prefix, 1, true) then
                            needsPrefixRewrite = true
                        end
                    end
                end
            end
            for _, cfgSub in ipairs({ "pkgconfig", "cmake" }) do
                for _, f in ipairs(walk_files(util.join(d, cfgSub), 3)) do
                    if f:match("%.pc$") or f:match("%.cmake$") then
                        local txt = fs.read(f)
                        if txt and txt:find(prefix, 1, true) then
                            needsPrefixRewrite = true
                        end
                    end
                end
            end
        end
    end

    local strategy = "copy"
    if elfCount > 0 then
        strategy = "patchelf"
    elseif needsPrefixRewrite then
        strategy = "rewrite-prefix"
    end

    return {
        scope = "store",
        system_effects = effects,
        relocation = {
            strategy = strategy,
            needs_patchelf = elfCount > 0,
            needs_prefix_rewrite = needsPrefixRewrite,
            elf_count = elfCount,
        },
    }
end

local function find_patchelf(st)
    if st and st.root then
        local pkgs = fs.listdir(util.join(st.root, "pkg")) or {}
        for _, name in ipairs(pkgs) do
            if name:match("^patchelf%-") then
                local cand = util.join(st.root, "pkg", name, "bin", "patchelf")
                if fs.isfile(cand) then return cand end
            end
        end
    end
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

--- Relocate all store-scoped packages in `st` from `old_store` to `new_store`.
-- System-scoped packages are NEVER blindly relocated and are returned in
-- `reinstall_required` so the caller can reinstall them cleanly on the new host.
function M.relocate_store(st, old_store, new_store, opts)
    opts = opts or {}
    new_store = new_store or st.root
    local patchelf = find_patchelf(st)
    local report = {
        relocated = {},
        reinstall_required = {},
        warnings = {},
    }

    local keys = storeMod.list_manifests(st)
    for _, key in ipairs(keys) do
        local m = storeMod.read_manifest(st, key)
        if m then
            local scope = m.scope or "store"
            local strat = m.relocation and m.relocation.strategy or (scope == "system" and "reinstall" or "copy")
            if scope == "system" or strat == "reinstall" then
                report.reinstall_required[#report.reinstall_required + 1] = {
                    key = key,
                    name = m.name,
                    version = m.version,
                    effects = m.system_effects or {},
                }
            else
                local newPrefix = select(1, replace_literal(m.prefix or "", old_store, new_store))
                local touchedFiles, patchedElfs = 0, 0

                if newPrefix ~= "" and fs.isdir(newPrefix) then
                    -- Rewrite text configs (.pc, .cmake, .la, shebang scripts)
                    for _, sub in ipairs({ "bin", "sbin", "lib/pkgconfig", "lib/cmake", "lib64/pkgconfig", "lib64/cmake" }) do
                        for _, f in ipairs(walk_files(util.join(newPrefix, sub), 3)) do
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

                    -- Rewrite ELF RPATH/RUNPATH using patchelf
                    local elfTargets = {}
                    for _, sub in ipairs({ "bin", "sbin" }) do
                        for _, f in ipairs(walk_files(util.join(newPrefix, sub), 2)) do
                            if is_elf(f) then elfTargets[#elfTargets + 1] = f end
                        end
                    end
                    for _, sub in ipairs({ "lib", "lib64" }) do
                        local d = util.join(newPrefix, sub)
                        if fs.isdir(d) then
                            for _, name in ipairs(fs.listdir(d) or {}) do
                                local f = util.join(d, name)
                                if name:match("%.so") and fs.isfile(f) and is_elf(f) then
                                    elfTargets[#elfTargets + 1] = f
                                end
                            end
                        end
                    end

                    if #elfTargets > 0 then
                        if not patchelf then
                            report.warnings[#report.warnings + 1] =
                                key .. ": " .. #elfTargets .. " ELF file(s) need patchelf, but patchelf is not installed (run: gcpkg install patchelf)"
                        else
                            for _, ef in ipairs(elfTargets) do
                                local ok, rpath = pcall(gcpkg.capture, { patchelf, "--print-rpath", ef }, {})
                                if ok and rpath then
                                    rpath = rpath:gsub("%s+$", "")
                                    if rpath ~= "" and rpath:find(old_store, 1, true) then
                                        local newRpath = select(1, replace_literal(rpath, old_store, new_store))
                                        if not opts.dry_run then
                                            gcpkg.exec({ patchelf, "--set-rpath", newRpath, ef }, {})
                                        end
                                        patchedElfs = patchedElfs + 1
                                    end
                                end
                            end
                        end
                    end
                end

                -- Update manifest fields
                m.prefix = newPrefix
                m.src = select(1, replace_literal(m.src or "", old_store, new_store))
                m.includes = rewrite_list(m.includes, old_store, new_store)
                m.libdirs = rewrite_list(m.libdirs, old_store, new_store)
                m.binaries = rewrite_list(m.binaries, old_store, new_store)
                m.link_flags = rewrite_list(m.link_flags, old_store, new_store)
                m.compdb = select(1, replace_literal(m.compdb or "", old_store, new_store))
                m.compdb_jsonl = select(1, replace_literal(m.compdb_jsonl or "", old_store, new_store))
                if not opts.dry_run then
                    storeMod.write_manifest(st, key, m)
                end

                report.relocated[#report.relocated + 1] = {
                    key = key,
                    strategy = strat,
                    rewritten_files = touchedFiles,
                    patched_elfs = patchedElfs,
                }
            end
        end
    end

    return report
end

return M
