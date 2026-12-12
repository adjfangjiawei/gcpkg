-- gcpkg.net -- Pure microkernel source acquisition & preparation orchestrator.
--
-- Microkernel contract:
--   Contains ZERO hardcoded download tools (curl / builtin-libcurl / wget),
--   ZERO archive extractors (tar / unzip / builtin-libarchive / 7z),
--   ZERO VCS CLIs (git / hg / jj), ZERO patchers (patch), and ZERO hashers
--   (sha256sum / builtin-sha256).
--   Every concrete capability is selected dynamically from `gcpkg.providers`
--   (including C++ builtin wrappers and compiled native `.so` plugins) and can
--   be swapped freely via `providers.yaml`, `config.yaml`, or `providers.register`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local proxy = require("gcpkg.proxy")
local tools = require("gcpkg.tools")
local exec = require("gcpkg.exec")
local log = require("gcpkg.log")
local providers = require("gcpkg.providers")

local M = {}

local function now()
    return (gcpkg.sys and gcpkg.sys.now) and gcpkg.sys.now() or os.time()
end

local function fileSize(path)
    if gcpkg.sys and gcpkg.sys.size then
        return gcpkg.sys.size(path) or 0
    end
    local data = fs.read(path)
    return data and #data or 0
end

local function humanBytes(n)
    n = tonumber(n) or 0
    if n >= 1024 * 1024 then return string.format("%.1f MiB", n / (1024 * 1024))
    elseif n >= 1024 then return string.format("%.1f KiB", n / 1024) end
    return tostring(n) .. " B"
end

local function humanDuration(seconds)
    seconds = math.max(tonumber(seconds) or 0, 0)
    if seconds < 1 then return "<1s"
    elseif seconds < 60 then return string.format("%.1fs", seconds) end
    return string.format("%dm %.0fs", math.floor(seconds / 60), seconds % 60)
end

local function phase(opts, level, message)
    opts = opts or {}
    local safeMsg = exec.redact(message)
    log[level](safeMsg)
    if opts.log and opts.log ~= "" then
        pcall(fs.append, opts.log, "[gcpkg:" .. level .. "] " .. safeMsg .. "\n")
    end
end

local hashCache = {}
function M.clear_hash_cache()
    hashCache = {}
end

function M.sha256(path, opts)
    for _, hasher in ipairs(providers.all("hasher", opts)) do
        local okA, avail = true, true
        if type(hasher.available) == "function" then
            okA, avail = pcall(hasher.available, opts)
        end
        if okA and avail and type(hasher.sha256) == "function" then
            local okH, hex = pcall(hasher.sha256, path, opts)
            if okH and type(hex) == "string" and hex ~= "" then
                return hex
            end
        end
    end
    return nil
end

function M.sha256_cached(path, opts)
    if hashCache[path] ~= nil then return hashCache[path] end
    local h = M.sha256(path, opts)
    hashCache[path] = h
    return h
end

function M.download(url, dest, expected, opts)
    opts = opts or {}
    local safeUrl = exec.redact(url)
    fs.mkdirs(util.dirname(dest))
    if fs.isfile(dest) then
        local got = expected and M.sha256(dest, opts) or nil
        if not expected or (got and got:lower() == expected:lower()) then
            phase(opts, "info", "cached " .. util.basename(dest) ..
                  " (" .. humanBytes(fileSize(dest)) .. ")")
            return dest
        end
        phase(opts, "warn", "checksum mismatch, re-downloading " .. safeUrl)
        fs.rm(dest)
    end
    proxy.assert_reachable("download " .. safeUrl)
    phase(opts, "step", "downloading " .. safeUrl)
    local started = now()
    local env = tools.env(opts.store_root, proxy.env())

    local dl = providers.select("downloader", opts)
    if not dl or type(dl.download) ~= "function" then
        error("gcpkg.net: no available downloader provider registered")
    end
    dl.download(url, dest, expected, opts, env, phase)

    local elapsed = math.max(now() - started, 0)
    local size = fileSize(dest)
    local rate = ""
    if elapsed >= 0.1 then
        rate = string.format(" (%.1f MiB/s)", size / (1024 * 1024) / elapsed)
    end
    phase(opts, "info", string.format("downloaded %s in %s%s -> %s",
          humanBytes(size), humanDuration(elapsed), rate, dest))
    if expected then
        local got = M.sha256(dest, opts)
        if not got or got:lower() ~= expected:lower() then
            fs.rm(dest)
            error("sha256 mismatch for " .. safeUrl .. "\n  expected " .. expected ..
                  "\n  got      " .. tostring(got))
        end
    end
    return dest
end

local function fnv1a_hex(s)
    local h1, h2 = 0x811c9dc5, 0x01000193
    for i = 1, #s do
        local b = s:byte(i)
        h1 = ((h1 ~ b) * 0x01000193) & 0xffffffff
        h2 = ((h2 ~ b) * 0x01000193 + (i & 0xff)) & 0xffffffff
    end
    return string.format("%08x%08x", h1, h2)
end

function M.extract(archive, dest, strip, opts)
    opts = opts or {}
    fs.mkdirs(dest)
    local started = now()
    local base = util.basename(archive)
    local size = fileSize(archive)

    -- Collect available extractor plugins that claim this archive format.
    local candidates = {}
    if opts.raw ~= true then
        for _, ex in ipairs(providers.all("extractor", opts)) do
            local okA, avail = true, true
            if type(ex.available) == "function" then okA, avail = pcall(ex.available, opts) end
            if okA and avail and type(ex.extract) == "function" then
                local matches = true
                if type(ex.can_extract) == "function" then
                    local okC, m = pcall(ex.can_extract, archive, opts)
                    matches = okC and m == true
                end
                if matches then candidates[#candidates + 1] = ex end
            end
        end
    end

    if opts.raw == true or #candidates == 0 then
        local cleanName = base:gsub("^url%-%x+%-", "")
        phase(opts, "step", "staging raw file " .. cleanName .. " (" .. humanBytes(size) .. ") -> " .. dest)
        if not fs.copy(archive, util.join(dest, cleanName)) then
            error("failed to copy raw file " .. archive .. " -> " .. dest)
        end
        return
    end

    phase(opts, "step", "extracting " .. base .. " (" .. humanBytes(size) .. ") -> " .. dest)
    local lastErr = nil
    local extracted = false
    for _, ex in ipairs(candidates) do
        local ok, res, detail = pcall(ex.extract, archive, dest, strip, opts)
        if not ok then
            -- Security errors (e.g. archive traversal) must abort immediately without fallback.
            if tostring(res):find("extract blocked", 1, true) then
                error(res, 0)
            end
            lastErr = tostring(res)
            phase(opts, "warn", "extractor '" .. tostring(ex.name) .. "' failed (" .. lastErr .. "); trying next provider")
        elseif res ~= false then
            extracted = true
            break
        else
            lastErr = tostring(detail or "failed")
            phase(opts, "warn", "extractor '" .. tostring(ex.name) .. "' fallback (" .. lastErr .. "); trying next provider")
        end
    end
    if not extracted then
        error("all extractor providers failed for " .. archive .. ": " .. tostring(lastErr or "unknown"))
    end
    phase(opts, "info", string.format("extracted %s in %s",
          base, humanDuration(math.max(now() - started, 0))))
end

function M.vcs_clone(url, ref, dest, opts)
    opts = opts or {}
    local safeUrl = exec.redact(url)
    proxy.assert_reachable("clone " .. safeUrl)
    local commit = opts.commit
    phase(opts, "step", "cloning " .. safeUrl ..
          (commit and (" @" .. commit) or (ref and ref ~= "" and (" @" .. ref) or "")))
    local started = now()
    local vcs = providers.select("vcs", opts)
    if not vcs or type(vcs.clone_source) ~= "function" then
        error("gcpkg.net: no available VCS provider registered")
    end
    vcs.clone_source(url, ref, dest, opts)
    phase(opts, "info", string.format("cloned %s in %s", safeUrl,
          humanDuration(math.max(now() - started, 0))))
end
M.git_clone = M.vcs_clone

function M.apply_patches(srcDir, patches, opts)
    opts = opts or {}
    if type(patches) ~= "table" or #patches == 0 then return end
    local marker = util.join(srcDir, ".gcpkg-patches-applied")
    local idParts, resolvedPatches = {}, {}
    for _, p in ipairs(patches) do
        local patchPath = tostring(p)
        if opts.project_dir and not util.isabs(patchPath) then
            local cand = util.abs(patchPath, opts.project_dir)
            if fs.isfile(cand) then patchPath = cand end
        end
        if not fs.isfile(patchPath) then
            error("patch file not found: " .. patchPath)
        end
        resolvedPatches[#resolvedPatches + 1] = patchPath
        idParts[#idParts + 1] = patchPath .. ":" .. tostring(M.sha256(patchPath, opts) or "")
    end
    local id = table.concat(idParts, "\n")
    if fs.isfile(marker) and fs.read(marker) == id then return end

    local patcher = providers.select("patcher", opts)
    if not patcher or type(patcher.apply) ~= "function" then
        error("gcpkg.net: no available patcher provider registered")
    end
    for _, patchPath in ipairs(resolvedPatches) do
        phase(opts, "step", "applying patch " .. util.basename(patchPath))
        patcher.apply(srcDir, patchPath, opts)
    end
    fs.write(marker, id)
end

local function move_tree(src, dst)
    if fs.rename(src, dst) then return true end
    if fs.isdir(src) then
        fs.mkdirs(dst)
        for _, entry in ipairs(fs.listdir(src) or {}) do
            move_tree(util.join(src, entry), util.join(dst, entry))
        end
        fs.rm(src)
        return true
    end
    if fs.copy(src, dst) then
        fs.rm(src)
        return true
    end
    return false
end

function M.prepare(source, srcDir, opts)
    opts = opts or {}
    if not source then
        fs.mkdirs(srcDir)
        return srcDir, {}
    end
    if type(source) == "function" then
        fs.mkdirs(srcDir)
        source({ dir = srcDir, exec = opts.exec or exec.run, log = opts.log })
        return srcDir, { kind = "function" }
    end
    if type(source) ~= "table" then
        error("port.source must be a table or a function")
    end

    local vcsUrl = source.vcs or source.git
    local resolvedMeta = {
        url = source.url,
        git = vcsUrl,
        ref = source.ref or source.tag or source.branch,
        commit = source.commit,
        dir = source.dir,
        sha256 = source.sha256,
    }

    local marker = util.join(srcDir, ".gcpkg-source-ready")
    local identity = source.url or vcsUrl or source.dir or "custom"
    if source.sha256 then identity = identity .. "|" .. source.sha256 end
    if vcsUrl and (source.ref or source.tag or source.branch) then
        identity = identity .. "|" .. tostring(source.ref or source.tag or source.branch)
    end
    if vcsUrl and source.commit then identity = identity .. "|commit:" .. tostring(source.commit) end
    if source.submodules then identity = identity .. "|submodules:" .. tostring(source.submodules) end
    if type(source.extract_paths) == "table" and #source.extract_paths > 0 then
        identity = identity .. "|extract:" .. table.concat(source.extract_paths, ",")
    end
    if source.strip ~= nil then identity = identity .. "|strip:" .. tostring(source.strip) end
    if source.raw == true then identity = identity .. "|raw:true" end
    if source.dir and not vcsUrl then
        return util.join(source.dir), resolvedMeta
    end
    if fs.isfile(marker) then
        if fs.read(marker) == identity then
            phase(opts, "info", "reusing prepared sources " .. srcDir)
            return srcDir, resolvedMeta
        end
        phase(opts, "warn", "source identity changed, refreshing " .. srcDir)
        fs.rm(srcDir)
    end
    fs.mkdirs(srcDir)

    if vcsUrl then
        local tmp = srcDir .. ".vcs-checkout"
        fs.rm(tmp)
        M.vcs_clone(vcsUrl, source.ref or source.tag or source.branch, tmp, {
            log = opts.log,
            commit = source.commit,
            submodules = source.submodules,
            provider = source.vcs_provider,
            store_root = opts.store_root,
        })
        for _, entry in ipairs(fs.listdir(tmp) or {}) do
            move_tree(util.join(tmp, entry), util.join(srcDir, entry))
        end
        fs.rm(tmp)
    elseif source.url then
        local name = util.basename(source.url):gsub("[?#].*$", "")
        local cacheDir = opts.cache_dir or util.join(util.dirname(util.dirname(srcDir)), "cache")
        local cache = util.join(cacheDir, "url-" .. fnv1a_hex(source.url) .. "-" .. name)
        M.download(source.url, cache, source.sha256, opts)
        if not resolvedMeta.sha256 then
            resolvedMeta.sha256 = M.sha256(cache, opts)
        end
        local extractOpts = util.merge(opts, { extract_paths = source.extract_paths, raw = source.raw })
        M.extract(cache, srcDir, source.strip == nil and 1 or source.strip, extractOpts)
    else
        error("port.source needs url, vcs/git, or dir")
    end
    fs.write(marker, identity)
    return srcDir, resolvedMeta
end

return M
