-- Pure Local Text Prefix Relocator Plugin (Boundaries #1, #27, #52).
-- ZERO store protocol coupling! Normalizes rewritten paths strictly according to the
-- TARGET OS path separator (POSIX `/` for Linux/macOS/FreeBSD/Android even when
-- staged on a Windows control host — Boundary #27!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function norm_for_target(pathStr, targetOs)
    local s = tostring(pathStr or "")
    if targetOs and targetOs ~= "windows" then
        return (s:gsub("\\", "/"))
    end
    return s
end

local function strip_trailing_sep(p)
    local s = tostring(p or "")
    if #s > 1 then s = s:gsub("[/\\]+$", "") end
    return s
end

local function rewrite_str(s, oldStore, newStore, targetOs)
    if type(s) ~= "string" or not oldStore or oldStore == "" then
        return s, false
    end
    local oldClean = strip_trailing_sep(oldStore)
    local newClean = strip_trailing_sep(newStore)
    if oldClean == "" or oldClean == newClean then return s, false end
    local targetNew = norm_for_target(newClean, targetOs)
    local changed = false
    local out = s
    -- Match both `/` and `\` variants of `oldStore` when migrating from Windows -> POSIX,
    -- and normalize any backslash path tail immediately following a rewritten Windows prefix!
    local oldVariants = util.uniq({ oldClean, (oldClean:gsub("\\", "/")), (oldClean:gsub("/", "\\")) })
    for _, oldV in ipairs(oldVariants) do
        if oldV ~= "" and out:find(oldV, 1, true) then
            local esc = oldV:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
            local n
            if targetOs and targetOs ~= "windows" and oldV:find("\\", 1, true) then
                out, n = out:gsub(esc .. "([^%s\"';,%)%]}]*)", function(tail)
                    return targetNew .. tail:gsub("\\", "/")
                end)
            else
                local rep = targetNew:gsub("%%", "%%%%")
                out, n = out:gsub(esc, rep)
            end
            if n > 0 then changed = true end
        end
    end
    return out, changed
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function is_shebang_script(path)
            local head = fs.read_head(path, 2)
            return head ~= nil and head:sub(1, 2) == "#!"
        end

        local function relocate_prefix_text(prefix, oldStore, newStore, opts)
            opts = opts or {}
            local targetOs = opts.target_os
            if not fs.isdir(prefix) or not oldStore or oldStore == "" or oldStore == newStore then
                return 0
            end
            local rewritten = 0
            local seen = {}
            local function check_file(absPath)
                if seen[absPath] or fs.is_symlink(absPath) or not fs.isfile(absPath) then return end
                seen[absPath] = true
                local txt = fs.read(absPath)
                if not txt then return end
                local updated, changed = rewrite_str(txt, oldStore, newStore, targetOs)
                if changed then
                    if not opts.dry_run then fs.write(absPath, updated) end
                    rewritten = rewritten + 1
                end
            end

            for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                local normRel = tostring(rel):gsub("\\", "/")
                local abs = util.join(prefix, rel)
                local matchExt = false
                for _, pat in ipairs(facts.text_extensions or {}) do
                    if normRel:match(pat) then matchExt = true; break end
                end
                if matchExt then
                    check_file(abs)
                elseif normRel:match("^bin/") or normRel:match("^sbin/") then
                    if is_shebang_script(abs) then check_file(abs) end
                end
            end
            return rewritten
        end

        local function relocate_manifest_fields(m, oldStore, newStore, opts)
            if type(m) ~= "table" or not oldStore or oldStore == "" or oldStore == newStore then
                return m
            end
            local targetOs = opts and opts.target_os
            for _, field in ipairs(facts.manifest_path_fields or { "prefix", "compdb", "compdb_jsonl" }) do
                if type(m[field]) == "string" then
                    m[field] = rewrite_str(m[field], oldStore, newStore, targetOs)
                end
            end
            for _, listField in ipairs({ "includes", "libdirs", "binaries" }) do
                if type(m[listField]) == "table" then
                    for i, v in ipairs(m[listField]) do
                        if type(v) == "string" then
                            m[listField][i] = rewrite_str(v, oldStore, newStore, targetOs)
                        end
                    end
                end
            end
            if type(m.bin_map) == "table" then
                for k, v in pairs(m.bin_map) do
                    if type(v) == "string" then
                        m.bin_map[k] = rewrite_str(v, oldStore, newStore, targetOs)
                    end
                end
            end
            -- Boundary #52: native_plugin uses `rel_path` (prefix-relative), never stale build absolute path.
            if type(m.native_plugin) == "table" then
                if type(m.native_plugin.path) == "string" then
                    m.native_plugin.path = rewrite_str(m.native_plugin.path, oldStore, newStore, targetOs)
                end
            end
            return m
        end

        local api = {
            name = "text",
            rewrite_str = rewrite_str,
            relocate_prefix = relocate_prefix_text,
            relocate_manifest = relocate_manifest_fields,
        }
        return {
            api = api,
            services = {
                relocator_text = { text = { name = "text", impl = api, priority = 10 } },
            },
            hooks = {
                post_build = function(ctx, _)
                    if ctx and ctx.prefix and ctx.final_prefix and ctx.prefix ~= ctx.final_prefix then
                        relocate_prefix_text(ctx.prefix, ctx.prefix, ctx.final_prefix, {
                            target_os = ctx.target_facts and ctx.target_facts.os,
                        })
                    end
                end,
                audit_staged_artifact = function(info)
                    if type(info) ~= "table" or info.strict_relocatable ~= true then return end
                    local stageDir = info.stage_dir
                    local storeRoot = strip_trailing_sep(info.store_root or "")
                    if not stageDir or storeRoot == "" or not fs.isdir(stageDir) then return end
                    local normStore = storeRoot:gsub("\\", "/")
                    local altStore = normStore:gsub("/", "\\")
                    for _, rel in ipairs(fs.walk_files(stageDir) or {}) do
                        local normRel = tostring(rel):gsub("\\", "/")
                        local matchExt = false
                        for _, pat in ipairs(facts.text_extensions or {}) do
                            if normRel:match(pat) then matchExt = true; break end
                        end
                        if matchExt then
                            local data = fs.read(util.join(stageDir, rel))
                            if data and (data:find(normStore, 1, true) or (altStore ~= normStore and data:find(altStore, 1, true))) then
                                error("E_ABSOLUTE_PREFIX_LEAK: portable artifact '" .. tostring(info.port_id)
                                      .. "' leaked absolute store prefix '" .. normStore .. "' into '" .. normRel .. "'")
                            end
                        end
                    end
                end,
            },
        }
    end,
}
