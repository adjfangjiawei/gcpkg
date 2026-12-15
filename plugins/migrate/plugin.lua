-- Cross-Store ABI-Verified Migration Orchestrator (Boundaries #1, #22, #24, #25, #45).
-- Architectural guarantees:
--   1. Sits strictly ABOVE `plugins/store/store` and `plugins/relocate/relocate` (ZERO cycles!).
--   2. Closure traversal walks ONLY `m.runtime_deps` (NEVER `m.build_deps` — Boundary #22!).
--   3. Rejects non-`sys-ports/*` `portable == false` runtime deps (`E_NON_PORTABLE_SYSTEM_DEP` — Boundary #45).
--   4. Skips copying `sys-ports/*` (`scope == "system"`) manifests; runs remote in-place probe on target B (Boundary #24).
--   5. Verifies `--with-gcpkg` binary compatibility against remote `targetHost` (`E_REMOTE_GCPKG_ABI_MISMATCH` — Boundary #22).
--   6. NEVER copies `<store>/.gcpkg/plugins/` or `installed-plugins.json` (Boundary #25).
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local abi = require("gcpkg.abi")
local log = require("gcpkg.log")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local storeApi = scope:use("plugins/store")
        local relocApi = scope:use("plugins/relocate")

        local function read_manifest(storeRoot, key)
            local p = util.join(storeRoot, "manifest", key .. ".json")
            if not fs.isfile(p) then return nil end
            local ok, doc = pcall(json.decode, fs.read(p) or "")
            return (ok and type(doc) == "table") and doc or nil
        end

        local function list_keys(storeRoot)
            local out = {}
            local d = util.join(storeRoot, "manifest")
            if fs.isdir(d) then
                for _, fn in ipairs(fs.listdir(d) or {}) do
                    if fn:match("%.json$") then out[#out + 1] = fn:gsub("%.json$", "") end
                end
            end
            table.sort(out)
            return out
        end

        local function shquote(s)
            return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
        end

        local function norm_store_path(p)
            return tostring(p or ""):gsub("\\", "/"):gsub("/+$", "")
        end

        local function extract_dep_key(entry)
            if type(entry) == "string" then return entry, nil end
            if type(entry) == "table" then
                return entry.output_key or entry.key, entry.expected_content_digest or entry.content_digest
            end
            return nil, nil
        end

        local function format_diag_list(errs)
            local out = {}
            for _, e in ipairs(errs or {}) do
                if type(e) == "table" then
                    out[#out + 1] = (e.code and (tostring(e.code) .. ": ") or "") .. tostring(e.message or "")
                else
                    out[#out + 1] = tostring(e)
                end
            end
            return table.concat(out, "; ")
        end

        -- Boundary #22 + P0-05: Strictly collect ONLY `m.runtime_deps` closure (ZERO build_deps!),
        -- supporting both string keys and ImmutableOutputRef tables `{ output_key, expected_content_digest }`.
        local function collect_runtime_closure(storeRoot, seedKeys)
            local visited, ordered = {}, {}
            local function visit(key)
                if not key or key == "" or visited[key] then return end
                visited[key] = true
                local m = read_manifest(storeRoot, key)
                if not m then return end
                for _, depEntry in ipairs(m.runtime_deps or {}) do
                    local depKey = extract_dep_key(depEntry)
                    if depKey and depKey ~= "" then visit(depKey) end
                end
                ordered[#ordered + 1] = key
            end
            if seedKeys and #seedKeys > 0 then
                for _, k in ipairs(seedKeys) do visit(k) end
            else
                for _, k in ipairs(list_keys(storeRoot)) do visit(k) end
            end
            return ordered
        end

        local function resolve_seed_keys(storeRoot, names, targetProf)
            local all = list_keys(storeRoot)
            if not names or #names == 0 then return all end
            local features = require("gcpkg.features")
            local version = require("gcpkg.version")
            local yaml = require("gcpkg.yaml")
            local activeSlots = {}
            local actPath = util.join(storeRoot, ".gcpkg", "store-active.yaml")
            if fs.isfile(actPath) then
                local okA, ad = pcall(yaml.parse, fs.read(actPath) or "")
                if okA and type(ad) == "table" then activeSlots = ad end
            end
            local seeds = {}
            for _, qRaw in ipairs(names) do
                local q = tostring(qRaw or "")
                local exactKey = nil
                for _, k in ipairs(all) do
                    if k == q then exactKey = k; break end
                end
                if exactKey then
                    seeds[#seeds + 1] = exactKey
                else
                    local parsed = features.parse_dep_spec(q)
                    local matches = {}
                    for _, k in ipairs(all) do
                        local m = read_manifest(storeRoot, k)
                        if m and (m.name == parsed.id or m.rel_id == parsed.id or util.endswith(tostring(m.name or ""), "/" .. parsed.id)) then
                            local verOk = (not parsed.version_req)
                                          or version.satisfies(m.version or "0", parsed.version_req)
                                          or (m.actual_version and version.satisfies(m.actual_version, parsed.version_req))
                            local modeOk = (not parsed.mode) or (m.mode == parsed.mode)
                            local featOk = true
                            if #(parsed.features or {}) > 0 then
                                local mf = {}
                                for _, f in ipairs(m.features or {}) do mf[f] = true end
                                for _, rf in ipairs(parsed.features) do
                                    if rf:sub(1, 1) == "-" then
                                        if mf[rf:sub(2)] then featOk = false; break end
                                    else
                                        local cf = rf:sub(1, 1) == "+" and rf:sub(2) or rf
                                        if not mf[cf] then featOk = false; break end
                                    end
                                end
                            end
                            if verOk and modeOk and featOk then
                                matches[#matches + 1] = { key = k, m = m }
                            end
                        end
                    end
                    if #matches == 0 then
                        error("migrate: package '" .. q .. "' not found in store " .. storeRoot)
                    end
                    if #matches > 1 and targetProf and targetProf ~= "" then
                        local profMatches = {}
                        for _, item in ipairs(matches) do
                            if item.m.profile_id == targetProf then profMatches[#profMatches + 1] = item end
                        end
                        if #profMatches > 0 then matches = profMatches end
                    end
                    if #matches == 1 then
                        seeds[#seeds + 1] = matches[1].key
                    else
                        local pinKey = activeSlots[parsed.id] or activeSlots[matches[1].m.name]
                        local chosen = nil
                        if pinKey then
                            for _, item in ipairs(matches) do
                                if item.key == pinKey then chosen = item.key; break end
                            end
                        end
                        if not chosen then
                            local cands = {}
                            for _, item in ipairs(matches) do
                                cands[#cands + 1] = string.format("%s (version=%s mode=%s profile=%s)",
                                    item.key, tostring(item.m.version), tostring(item.m.mode), tostring(item.m.profile_id))
                            end
                            error("E_AMBIGUOUS_VERSION: multiple installed variants match '" .. q
                                  .. "' for migration; specify exact @ver / [mode=...] / manifest key:\n  - "
                                  .. table.concat(cands, "\n  - "))
                        end
                        seeds[#seeds + 1] = chosen
                    end
                end
            end
            return collect_runtime_closure(storeRoot, seeds)
        end

        local function migrate(srcSpec, dstSpec, opts)
            opts = opts or {}
            local src = storeApi.parse_target(srcSpec)
            local dst = storeApi.parse_target(dstSpec)
            if src.kind ~= "local" and dst.kind ~= "local" then
                error("migrate: remote-to-remote direct transfer unsupported; pull locally then push")
            end

            -- Remote -> Local pull + local relocate
            if src.kind ~= "local" and dst.kind == "local" then
                if not opts.dry_run then
                    src._provider.pull(src, dst.path, opts)
                end
                return relocApi.relocate_store(dst.path, src.path, dst.path, opts)
            end

            local srcRoot = src.path
            if dst.kind == "local" and norm_store_path(srcRoot) == norm_store_path(dst.path) then
                error("E_MIGRATE_SAME_STORE: source and destination store resolve to the same path: " .. tostring(srcRoot))
            end

            local targetHost = opts.target_host
            if dst.kind ~= "local" and not targetHost and dst._provider and dst._provider.probe_host then
                local probed, perr = dst._provider.probe_host(dst, opts)
                if type(probed) == "table" then
                    targetHost = probed
                elseif opts.strict_remote_abi ~= false then
                    error("E_REMOTE_ABI_INCOMPATIBLE: remote host probe failed: " .. tostring(perr))
                end
            elseif not targetHost then
                targetHost = abi.probe_host(scope, opts)
            end

            local targetOs = targetHost and ((targetHost.axes and targetHost.axes.os and targetHost.axes.os.os) or targetHost.os)
            local targetArch = targetHost and ((targetHost.axes and targetHost.axes.arch and targetHost.axes.arch.arch) or targetHost.arch)
            local targetProf = (targetOs and targetArch) and (tostring(targetOs) .. "-" .. tostring(targetArch)) or nil
            local keys = resolve_seed_keys(srcRoot, opts.packages, targetProf)

            local stageDir = (dst.kind == "local") and dst.path
                or util.join(srcRoot, "cache", "migrate-stage-" .. tostring(os.time()) .. "-" .. tostring(math.random(1000, 9999)))
            if dst.kind ~= "local" and not opts.dry_run then
                fs.rm(stageDir)
                fs.mkdirs(util.join(stageDir, "pkg"))
                fs.mkdirs(util.join(stageDir, "manifest"))
            end

            local report = {
                old_store = srcRoot,
                new_store = dst.path,
                remote = (dst.kind ~= "local") and dst.raw or nil,
                relocated = {},
                host_provided_sys_ports = {},
                incompatible = {},
                warnings = {},
            }

            local function cleanup_stage()
                if dst.kind ~= "local" and not opts.dry_run and stageDir and fs.isdir(stageDir) then
                    pcall(fs.rm, stageDir)
                end
            end

            local okRun, runErr = pcall(function()
                -- Boundary #22: Validate `--with-gcpkg` ABI before copying control host binary!
                if opts.with_gcpkg and targetHost then
                    local localHost = abi.probe_host(scope, {})
                    local lOs = localHost.axes and localHost.axes.os and localHost.axes.os.os
                    local lArch = localHost.axes and localHost.axes.arch and localHost.axes.arch.arch
                    local tArch = targetHost.axes and targetHost.axes.arch and targetHost.axes.arch.arch
                    if (lOs and targetOs and lOs ~= targetOs) or (lArch and tArch and lArch ~= tArch) then
                        error("E_REMOTE_GCPKG_ABI_MISMATCH: cannot copy local gcpkg (" .. tostring(lOs) .. "/" .. tostring(lArch)
                              .. ") to incompatible remote host (" .. tostring(targetOs) .. "/" .. tostring(tArch) .. ")")
                    end
                end

                for _, key in ipairs(keys) do
                    local m = read_manifest(srcRoot, key)
                    if m then
                        local isSysPort = tostring(m.name or ""):match("^sys%-ports/") ~= nil
                        if m.scope == "system" or m.portable == false then
                            if isSysPort or m.runtime_contract == "host_provided" then
                                -- Boundary #24: never copy sys-ports manifest; record for remote in-place probe!
                                report.host_provided_sys_ports[#report.host_provided_sys_ports + 1] = {
                                    key = key, name = m.name, version = m.version,
                                }
                            elseif not opts.allow_remote_reinstall and dst.kind ~= "local" then
                                error("E_NON_PORTABLE_SYSTEM_DEP: runtime dependency '" .. tostring(m.name or key)
                                      .. "' was installed with non-portable system mode (" .. tostring(m.mode)
                                      .. "); rebuild with mode=source/binary or pass --allow-remote-reinstall")
                            else
                                report.warnings[#report.warnings + 1] = "skipped non-portable system dep " .. tostring(m.name or key)
                            end
                        else
                            -- P0-05: Refuse silent overwrite when destination already has same key with conflicting ContentDigest!
                            if dst.kind == "local" and m.content_digest and m.content_digest ~= "" then
                                local dstM = read_manifest(dst.path, key)
                                if dstM and dstM.content_digest and dstM.content_digest ~= ""
                                    and dstM.content_digest ~= m.content_digest and not opts.force_overwrite then
                                    error("E_ARTIFACT_CONTENT_CONFLICT: destination store already contains '" .. key
                                          .. "' with different content_digest (" .. tostring(dstM.content_digest)
                                          .. " != " .. tostring(m.content_digest) .. ")")
                                end
                            end
                            local cmp = targetHost and abi.compare_host(scope, m, targetHost, opts) or { compatible = true, errors = {} }
                            if not cmp.compatible and not opts.force_abi then
                                report.incompatible[#report.incompatible + 1] = {
                                    key = key, name = m.name, errors = cmp.errors,
                                }
                            else
                                if not opts.dry_run then
                                    local srcPkg = util.join(srcRoot, "pkg", key)
                                    if fs.isdir(srcPkg) then
                                        local dstPkg = util.join(stageDir, "pkg", key)
                                        fs.rm(dstPkg)
                                        fs.copy_tree(srcPkg, dstPkg)
                                    end
                                    local manDir = util.join(stageDir, "manifest")
                                    fs.mkdirs(manDir)
                                    local manTmp = util.join(manDir, "." .. key .. ".json.tmp")
                                    fs.write(manTmp, json.encode(m))
                                    fs.rename(manTmp, util.join(manDir, key .. ".json"))
                                end
                                relocApi.relocate_one(opts.dry_run and srcRoot or stageDir, key, srcRoot, dst.path, util.merge(opts, {
                                    target_host = targetHost,
                                    target_os = targetOs,
                                }), report)
                            end
                        end
                    end
                end

                if #report.incompatible > 0 and not opts.force_abi then
                    local first = report.incompatible[1]
                    error("E_REMOTE_ABI_INCOMPATIBLE: " .. tostring(first.name or first.key) .. ": "
                          .. format_diag_list(first.errors))
                end

                if dst.kind ~= "local" and not opts.dry_run then
                    -- Boundary #25: NEVER leak host `.gcpkg/plugins` or `installed-plugins.json`!
                    fs.rm(util.join(stageDir, ".gcpkg"))
                    dst._provider.push(stageDir, dst, opts)
                    -- Boundary #24: Trigger remote in-place probe for host-provided sys-ports if supported.
                    if #report.host_provided_sys_ports > 0 and dst._provider.run_remote_cmd then
                        local qBin = shquote(dst.path .. "/bin/gcpkg")
                        local qStore = shquote(dst.path)
                        local remoteProbe = "if [ -x " .. qBin .. " ]; then " .. qBin .. " _host-probe --store " .. qStore .. " >/dev/null 2>&1 || true; fi"
                        pcall(dst._provider.run_remote_cmd, dst, remoteProbe, opts)
                    end
                end
            end)
            cleanup_stage()
            if not okRun then error(runErr, 0) end

            return report
        end

        local api = {
            collect_runtime_closure = collect_runtime_closure,
            migrate = migrate,
        }

        local function cmd_migrate(args, cliCtx)
            local storeRoot = cliCtx and cliCtx.store and cliCtx.store.root
            local srcArg, dstArg = args[1], args[2]
            if not dstArg then dstArg = srcArg; srcArg = storeRoot end
            if not srcArg or not dstArg then
                error("usage: gcpkg migrate [SRC_STORE] <DST_STORE> [--pkg=NAME] [--dry-run] [--force-abi]")
            end
            if cliCtx and type(cliCtx.allow_write_root) == "function" and not tostring(dstArg):find("://", 1, true) then
                cliCtx.allow_write_root(dstArg)
            end
            local rep = migrate(srcArg, dstArg, {
                packages = cliCtx and cliCtx.opts and cliCtx.opts.pkgs,
                dry_run = cliCtx and cliCtx.opts and cliCtx.opts.dry_run,
                force_abi = cliCtx and cliCtx.opts and cliCtx.opts.force_abi,
                with_gcpkg = cliCtx and cliCtx.opts and cliCtx.opts.with_gcpkg,
            })
            log.step(string.format("migrated %d runtime package(s) -> %s (%d host-provided sys-ports)",
                #rep.relocated, dstArg, #rep.host_provided_sys_ports))
            return 0
        end

        local function cmd_migrate_info(args, cliCtx)
            local storeRoot = cliCtx and cliCtx.store and cliCtx.store.root
            local filter = args[1]
            local nStore, nSys = 0, 0
            for _, k in ipairs(list_keys(storeRoot)) do
                local m = read_manifest(storeRoot, k)
                if m and (not filter or m.name == filter or k == filter) then
                    local sc = m.scope or "store"
                    if sc == "system" then nSys = nSys + 1 else nStore = nStore + 1 end
                    log.info(string.format("  %-36s scope=%-6s portable=%-5s runtime_deps=%d",
                        k, sc, tostring(m.portable ~= false), #(m.runtime_deps or {})))
                end
            end
            log.step(string.format("migration summary: %d portable, %d host-scoped", nStore, nSys))
            return 0
        end

        return {
            api = api,
            commands = {
                migrate = {
                    handler = cmd_migrate,
                    summary = "ABI-verified runtime closure migration to local or remote store",
                    usage = "gcpkg migrate [SRC_STORE] <DST_STORE>",
                },
                ["migrate-info"] = {
                    handler = cmd_migrate_info,
                    summary = "Inspect portability scope & runtime dependency counts of installed packages",
                    usage = "gcpkg migrate-info [PKG]",
                },
            },
        }
    end,
}
