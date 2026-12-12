-- Stable on-disk layout. Dependency source trees live here permanently, which
-- is what makes cross-library clangd navigation work: the absolute paths inside
-- compile_commands.json stay valid after the build finishes.
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local util = require("gcpkg.util")
local M = {}

local SUBDIRS = { "src", "build", "pkg", "compdb", "logs", "manifest", "bin", "cache" }

function M.new(root)
    root = util.join(root)
    local s = { root = root }
    for _, name in ipairs(SUBDIRS) do
        s[name] = root .. "/" .. name
        fs.mkdirs(s[name])
    end
    return s
end

function M.sanitize_key(s)
    -- Map tree path separator `/` to `__` so `<pkg>--<owner>/<subport>` stays
    -- distinct and reversible inside flat store keys (`sokol--floooh__gfx`).
    local out = tostring(s or ""):gsub("/", "__"):gsub("[^%w%.%-%+_]", "_")
    out = out:gsub("^_+", ""):gsub("_+$", "")
    if out == "" or out == "." or out == ".." then
        return "0"
    end
    return out
end

function M.key(name, version, variantHash)
    local base = M.sanitize_key(name) .. "-" .. M.sanitize_key(version)
    if variantHash and tostring(variantHash) ~= "" then
        return base .. "-" .. M.sanitize_key(variantHash)
    end
    return base
end

function M.manifest_path(store, key)
    return store.manifest .. "/" .. key .. ".json"
end

function M.read_manifest(store, key)
    local text = fs.read(M.manifest_path(store, key))
    if not text then
        return nil
    end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then
        return nil
    end
    return value
end

function M.write_manifest(store, key, manifest)
    local target = M.manifest_path(store, key)
    local tmp = target .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
    fs.write(tmp, json.encode(manifest, true) .. "\n")
    if not fs.rename(tmp, target) then
        fs.write(target, json.encode(manifest, true) .. "\n")
        fs.rm(tmp)
    end
end

function M.list_manifests(store)
    local out = {}
    local entries = fs.listdir(store.manifest) or {}
    table.sort(entries)
    for _, name in ipairs(entries) do
        local key = name:match("^(.+)%.json$")
        if key then out[#out + 1] = key end
    end
    return out
end

function M.compdb_jsonl(store, key)
    return store.compdb .. "/" .. key .. ".jsonl"
end

function M.compdb_json(store, key)
    return store.compdb .. "/" .. key .. ".json"
end

function M.log_path(store, key)
    return store.logs .. "/" .. key .. ".log"
end

function M.fingerprint(parts)
    return table.concat(util.sorted_list(parts), "|")
end

function M.is_fresh(manifest, fingerprint)
    if not manifest or manifest.fingerprint ~= fingerprint then
        return false
    end
    if manifest.prefix and tostring(manifest.prefix) ~= "" and not fs.isdir(manifest.prefix) then
        return false
    end
    if type(manifest.compdb) ~= "string" or manifest.compdb == "" or not fs.isfile(manifest.compdb) then
        return false
    end
    for _, p in ipairs(manifest.includes or {}) do
        if not fs.isdir(p) then
            return false
        end
    end
    for _, p in ipairs(manifest.libdirs or {}) do
        if not fs.isdir(p) then
            return false
        end
    end
    return true
end

return M
