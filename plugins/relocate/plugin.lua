-- Local Store Relocation Facade & `gcpkg relocate` CLI Command (Boundaries #1, #4, #27, #62).
-- Combines `plugins/relocate/text` + any installed `@relocate:binary` (patchelf/codesign).
-- Strictly local — ZERO store transport dependencies!
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local log = require("gcpkg.log")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local textReloc = scope:use("plugins/relocate/text")

        local function relocate_one(storeRoot, key, oldStore, newStore, opts, report)
            local manPath = util.join(storeRoot, "manifest", key .. ".json")
            if not fs.isfile(manPath) then return end
            local m = json.decode(fs.read(manPath) or "")
            if type(m) ~= "table" then return end
            if m.scope == "system" then
                report.system_reinstall[#report.system_reinstall + 1] = { key = key, name = m.name or key }
                return
            end
            local prefix = util.join(storeRoot, "pkg", key)
            local textCount = textReloc.relocate_prefix(prefix, oldStore, newStore, opts)
            local binCount = 0
            local binReloc = scope:service("relocator_binary")
            if binReloc and type(binReloc.relocate_prefix) == "function" then
                binCount = binReloc.relocate_prefix(prefix, oldStore, newStore, opts, report) or 0
            end
            textReloc.relocate_manifest(m, oldStore, newStore, opts)
            if not (opts and opts.dry_run) then
                local manTmp = manPath .. ".tmp"
                fs.write(manTmp, json.encode(m))
                fs.rename(manTmp, manPath)
                for _, ext in ipairs({ ".json", ".jsonl" }) do
                    local cp = util.join(storeRoot, "compdb", key .. ext)
                    if fs.isfile(cp) then
                        local updated, changed = textReloc.rewrite_str(fs.read(cp) or "", oldStore, newStore, opts and opts.target_os)
                        if changed then
                            local cpTmp = cp .. ".tmp"
                            fs.write(cpTmp, updated)
                            fs.rename(cpTmp, cp)
                        end
                    end
                end
            end
            report.relocated[#report.relocated + 1] = {
                key = key,
                name = m.name or key,
                text_rewritten = textCount,
                patched_binaries = binCount,
            }
        end

        local function relocate_store(storeRoot, oldStore, newStore, opts)
            opts = opts or {}
            local report = {
                old_store = oldStore,
                new_store = newStore,
                dry_run = opts.dry_run == true,
                relocated = {},
                system_reinstall = {},
                warnings = {},
            }
            local keys = opts.keys
            if not keys then
                keys = {}
                local manDir = util.join(storeRoot, "manifest")
                if fs.isdir(manDir) then
                    for _, fn in ipairs(fs.listdir(manDir) or {}) do
                        if fn:match("%.json$") then keys[#keys + 1] = fn:gsub("%.json$", "") end
                    end
                    table.sort(keys)
                end
            end
            for _, k in ipairs(keys) do
                relocate_one(storeRoot, k, oldStore, newStore, opts, report)
            end
            return report
        end

        local api = {
            relocate_one = relocate_one,
            relocate_store = relocate_store,
        }

        local function cmd_relocate(args, cliCtx)
            local oldStore = args[1]
            local newStore = args[2] or (cliCtx and cliCtx.store and cliCtx.store.root)
            if not oldStore or not newStore then
                error("usage: gcpkg relocate <OLD_STORE> [NEW_STORE]")
            end
            local rep = relocate_store(newStore, oldStore, newStore, { dry_run = false })
            for _, w in ipairs(rep.warnings) do log.warn(w) end
            log.step(string.format("relocated %d package(s) in %s (%d system packages require reinstall)",
                #rep.relocated, newStore, #rep.system_reinstall))
            return 0
        end

        return {
            api = api,
            commands = {
                relocate = {
                    handler = cmd_relocate,
                    summary = "Rewrite text prefixes & binary RPATHs after moving a store locally",
                    usage = "gcpkg relocate <OLD_STORE> [NEW_STORE]",
                },
            },
        }
    end,
}
