-- Core relocate/migrate plugin activation (`core-ports/plugins/relocate/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    bus.register_module("gcpkg.relocate", dir .. "/relocate.lua", dir)

    bus.register_command("migrate-info", function(o, cfg)
        local relocate = require("gcpkg.relocate")
        local storeMod = require("gcpkg.store")
        local log = require("gcpkg.log")
        local st = cfg.store
        local filter = o.positional[2]
        local keys = storeMod.list_manifests(st)
        local nStore, nSystem = 0, 0
        for _, key in ipairs(keys) do
            local m = storeMod.read_manifest(st, key)
            if m and (not filter or m.name == filter or key == filter) then
                local scope = m.scope
                local rel = m.relocation
                if not scope or not rel then
                    local info = relocate.inspect(m.prefix, {}, {})
                    scope = scope or info.scope
                    rel = rel or info.relocation
                end
                if scope == "system" then nSystem = nSystem + 1 else nStore = nStore + 1 end
                local eff = (m.system_effects and #m.system_effects > 0)
                            and (" effects=[" .. table.concat(m.system_effects, ",") .. "]") or ""
                log.info(string.format("  %-30s scope=%-6s strategy=%-14s binaries=%d%s",
                    key, scope, rel.strategy or "?", tonumber(rel.binary_count or rel.elf_count or 0), eff))
            end
        end
        log.step(string.format("migration summary: %d store-portable, %d system (reinstall required)", nStore, nSystem))
        return 0
    end, {
        group = "Store",
        usage = "gcpkg migrate-info [PKG]",
        help = "inspect portability scope & relocation strategy of installed packages",
        port_id = portId,
    })

    local function run_relocate_or_migrate(cmd, o, cfg, env)
        local util = require("gcpkg.util")
        local fs = require("gcpkg.fs")
        local paths = require("gcpkg.paths")
        local storeMod = require("gcpkg.store")
        local relocate = require("gcpkg.relocate")
        local log = require("gcpkg.log")
        local storeRoot = cfg.store.root

        local srcArg = o.positional[2]
        local dstArg = o.positional[3]
        if cmd == "migrate" and not dstArg then
            dstArg = srcArg
            srcArg = storeRoot
        elseif cmd == "relocate" and not dstArg then
            dstArg = storeRoot
        end
        if not srcArg or srcArg == "" or not dstArg or dstArg == "" then
            error(cmd .. " needs <SRC_STORE> <DST_STORE> (supports local paths or registered remote transfer URIs)")
        end
        if o.plan then
            if relocate.is_remote(srcArg) then
                error("migrate --plan currently requires a local source store")
            end
            local srcRoot = util.abs(srcArg)
            local srcSt = {
                root = srcRoot,
                manifest = util.join(srcRoot, "manifest"),
                pkg = util.join(srcRoot, "pkg"),
            }
            local targetHost = nil
            if relocate.is_remote(dstArg) then
                local dstParsed = relocate.parse_target(dstArg)
                if dstParsed._provider and type(dstParsed._provider.probe_host) == "function" then
                    local okP, probed = pcall(dstParsed._provider.probe_host, dstParsed, { ssh_key = o.ssh_key })
                    if okP and type(probed) == "table" then targetHost = probed end
                end
            end
            local plan = relocate.plan_migration(srcSt, srcSt.root, dstArg, targetHost, {
                pkgs = o.pkgs,
                with_deps = not o.no_deps,
            })
            log.step(string.format("migration plan (%s -> %s):", srcSt.root, dstArg))
            log.info(string.format("  Level 0 reuse-direct    : %d package(s)", #plan.reuse_direct))
            log.info(string.format("  Level 1 rewrite-prefix  : %d package(s)", #plan.rewrite_prefix))
            log.info(string.format("  Level 2 binary-relocate : %d package(s)", #plan.binary_relocate))
            log.info(string.format("  Level 3 rebuild         : %d package(s)", #plan.rebuild))
            for _, r in ipairs(plan.rebuild) do
                local rs = {}
                for _, d in ipairs(r.reasons or {}) do
                    rs[#rs + 1] = tostring(d.code) .. "(" .. tostring(d.detail) .. ")"
                end
                log.warn(string.format("  REBUILD %s [ring=%d]: %s", r.key, tonumber(r.ring or 0), table.concat(rs, "; ")))
            end
            return 0
        end
        local rep
        if cmd == "relocate" and not relocate.is_remote(srcArg) and not relocate.is_remote(dstArg)
           and not fs.isdir(srcArg) and fs.isdir(dstArg) then
            local dstSt = storeMod.new(util.abs(dstArg))
            paths.allow_root(dstSt.root)
            rep = relocate.relocate_store(dstSt, srcArg, dstSt.root, {
                packages = o.pkgs, pkgs = o.pkgs,
                with_deps = not o.no_deps, dry_run = o.dry_run,
            })
        else
            if not relocate.is_remote(dstArg) then
                paths.allow_root(util.abs(dstArg))
            end
            rep = relocate.migrate(srcArg, dstArg, {
                packages = o.pkgs, pkgs = o.pkgs,
                with_deps = not o.no_deps,
                with_gcpkg = o.with_gcpkg,
                with_ports = not o.no_ports,
                with_src = o.with_src,
                ssh_key = o.ssh_key,
                dry_run = o.dry_run,
                force_abi = o.force_abi,
            })
        end
        for _, w in ipairs(rep.warnings or {}) do log.warn("  " .. w) end
        for _, r in ipairs(rep.reinstall_required or {}) do
            local rs = {}
            for _, d in ipairs(r.reasons or {}) do
                rs[#rs + 1] = tostring(d.code) .. ": " .. tostring(d.detail)
            end
            local detail = #rs > 0 and table.concat(rs, "; ") or table.concat(r.effects or {}, ", ")
            log.warn(string.format("  REBUILD/REINSTALL REQUIRED (ring=%s): %s [%s]",
                tostring(r.ring or "system"), r.key, detail))
        end
        log.step(string.format("%s complete: %d store-portable package(s) -> %s%s; %d require host rebuild/reinstall",
            cmd, #(rep.relocated or {}), dstArg,
            rep.bundled_gcpkg and " (+ bundled gcpkg runtime)" or "",
            #(rep.reinstall_required or {})))
        return 0
    end

    bus.register_command("migrate", function(o, cfg, env)
        return run_relocate_or_migrate("migrate", o, cfg, env)
    end, {
        group = "Store",
        usage = "gcpkg migrate [SRC] DST [--plan] [--with-gcpkg]",
        help = "ABI-verified migration of store packages to a local or remote store",
        port_id = portId,
    })

    bus.register_command("relocate", function(o, cfg, env)
        return run_relocate_or_migrate("relocate", o, cfg, env)
    end, {
        group = "Store",
        usage = "gcpkg relocate OLD_STORE [NEW_STORE]",
        help = "rewrite text prefixes & binary RPATH/interpreter after moving a store",
        port_id = portId,
    })
end

return M
