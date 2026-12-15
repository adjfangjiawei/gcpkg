-- Source Acquisition Orchestrator Plugin (Boundaries #6, #16, #40, #71, #75, §8.11 Contract 5).
-- Strictly scope-bound pure orchestrator facade: uses ONLY `@http`, `@container:*`,
-- `@compress:*`, `@hash`, `@vcs:*`, `@patch` present in the caller's dependency scope
-- (ZERO global `providers` pool and ZERO hard-wired `@http`/`@container:tar` on itself!).
-- Provides:
--   - `resolve_inputs(sourceOrCtx, opts)` for Phase B `port.lua` content-locking & `--frozen` gating
--   - `normalize_and_digest_tree(dir, opts)` for post-extract/post-patch `NormalizedSourceTreeDigest`
--   - OS-advisory-locked content-deduplicated `<store>/cache/` downloads
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local log = require("gcpkg.log")

local function fnv1a_hex(s)
    local h1, h2 = 0x811c9dc5, 0x01000193
    for i = 1, #s do
        local b = s:byte(i)
        h1 = ((h1 ~ b) * 0x01000193) & 0xffffffff
        h2 = ((h2 ~ b) * 0x01000193 + (i & 0xff)) & 0xffffffff
    end
    return string.format("%08x%08x", h1, h2)
end

local function is_inside_root(candidate, rootNorm)
    local c = tostring(candidate or ""):gsub("\\", "/"):gsub("/+$", "")
    if c == rootNorm then return true end
    return c:sub(1, #rootNorm + 1) == rootNorm .. "/"
end

local INTERNAL_MARKERS = {
    [".gcpkg-source-ready"] = true,
    [".gcpkg-patches-applied"] = true,
    [".gcpkg-source-tree-digest"] = true,
}

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        -- Tracks unlocked URL downloads already materialized during this process so Phase B
        -- `resolve_inputs` + Phase C `prepare` never double-download the same floating URL.
        local sessionUnlocked = {}
        -- Tracks SHA-256-locked cache archives already verified in this process (keyed by dest -> { sha, size, mtime })
        -- so 80+ sibling atoms sharing one tarball never contend on an exclusive flock or re-hash the tarball 80 times!
        local sessionVerifiedSha = {}

        local function normalize_scope(s)
            if not s then return scope end
            if s.port_id ~= nil or s.mode_def ~= nil or s.prefix ~= nil then
                return {
                    has = function(_, cap) return s.has and s.has(cap) or false end,
                    use = function(_, cap) return s.use(cap) end,
                    service = function(_, cat, name) return s.service and s.service(cat, name) or nil end,
                    collect = function(_, ev, ...) return s.hooks and s.hooks(ev, ...) or {} end,
                }
            end
            return s
        end

        local function pick_scope(opts)
            return normalize_scope(opts and opts.scope)
        end

        local function pick_fs(opts)
            if opts and opts.fs then return opts.fs end
            if opts and type(opts.scope) == "table" and opts.scope.fs then return opts.scope.fs end
            return fs
        end

        local function with_cache_lock(fsApi, lockPath, fn)
            if type(fsApi.with_lock) == "function" then
                return fsApi.with_lock(lockPath, fn, { exclusive = true, blocking = true })
            end
            return fn()
        end

        local function expand_source_template(source, opts)
            opts = opts or {}
            if type(source) ~= "table" then return source end
            local effVer = opts.version and tostring(opts.version) or nil
            local defVer = opts.default_version and tostring(opts.default_version) or nil
            local tpl = source.url_template or opts.url_template
            if effVer and tpl and type(tpl) == "string" and tpl ~= "" and (not defVer or effVer ~= defVer) then
                local maj, min = effVer:match("^(%d+)%.(%d+)")
                local expanded = tpl
                    :gsub("{version_underscore}", effVer:gsub("%.", "_"))
                    :gsub("{version}", effVer)
                    :gsub("{major}", maj or "")
                    :gsub("{minor}", min or "")
                local copy = util.deepcopy(source)
                copy.url = expanded
                if not opts.explicit_version_sha256 then
                    copy.sha256 = nil
                end
                return copy
            end
            return source
        end

        local function detect_format(archivePath, opts)
            local fsApi = pick_fs(opts)
            local head = fsApi.read_head(archivePath, 16) or ""
            for _, sig in ipairs(facts.magic_signatures or {}) do
                local bytes = sig.bytes or {}
                if #bytes > 0 and #head >= #bytes then
                    local ok = true
                    for i = 1, #bytes do
                        if head:byte(i) ~= tonumber(bytes[i]) then ok = false; break end
                    end
                    if ok then return sig.container, sig.compress, sig.kind end
                end
            end
            -- Check POSIX ustar magic at offset 257
            local tarHead = fsApi.read_head(archivePath, 265) or ""
            if #tarHead >= 262 and tarHead:sub(258, 262) == "ustar" then
                return "tar", "none", "tar"
            end
            local low = tostring(archivePath or ""):lower()
            local exts = util.keys(facts.extension_map or {})
            table.sort(exts, function(a, b)
                if #a ~= #b then return #a > #b end
                return a < b
            end)
            for _, ext in ipairs(exts) do
                if util.endswith(low, ext) then
                    local info = facts.extension_map[ext]
                    return info.container, info.compress, ext
                end
            end
            return nil, nil, nil
        end

        local function sha256(path, opts)
            local s = pick_scope(opts)
            local hasher = s:has("@hash") and s:use("@hash") or scope:use("@hash")
            return hasher.sha256(path)
        end

        -- Post-extract / post-patch deterministic tree normalization & `NormalizedSourceTreeDigest`
        -- (§8.11 Contract 5): verifies no escaping symlinks, normalizes POSIX file permissions
        -- (`0755` / `0644`), and hashes canonical tree structure + file contents.
        local function normalize_and_digest_tree(dir, opts)
            opts = opts or {}
            local fsApi = pick_fs(opts)
            if not fsApi.isdir(dir) then return "" end
            local rootReal = (fsApi.realpath(dir) or dir):gsub("\\", "/"):gsub("/+$", "")
            local entries = fsApi.walk_tree(dir) or {}
            table.sort(entries, function(a, b)
                return tostring(a.path or "") < tostring(b.path or "")
            end)
            local isPosix = (util.path_sep() == ":")
            local chmodEffective = isPosix and (opts.normalize_perms ~= false)
            local chmodProbed = false
            -- Pre-hash all regular files in one parallel C++ batch when supported (zero per-file realpath overhead!).
            local fileRels = {}
            for _, e in ipairs(entries) do
                local rel = tostring(e.path or ""):gsub("\\", "/")
                local base = util.basename(rel)
                if rel ~= "" and not INTERNAL_MARKERS[base] and not rel:match("^%.gcpkg%-")
                   and (e.type or e.kind) == "file" then
                    fileRels[#fileRels + 1] = rel
                end
            end
            local batchHashes = (#fileRels > 0 and type(fsApi.sha256_files) == "function")
                and fsApi.sha256_files(dir, fileRels) or nil
            local records = {}
            for _, e in ipairs(entries) do
                local rel = tostring(e.path or ""):gsub("\\", "/")
                local base = util.basename(rel)
                if rel ~= "" and not INTERNAL_MARKERS[base] and not rel:match("^%.gcpkg%-") then
                    local full = util.join(dir, rel)
                    local etype = e.type or e.kind
                    if etype == "symlink" then
                        local tgt = e.target or fsApi.readlink(full) or ""
                        if tgt:sub(1, 1) == "/" or tgt:match("^%a:") then
                            error("E_SANDBOX_VIOLATION: source tree contains absolute symlink '"
                                  .. rel .. "' -> '" .. tgt .. "'")
                        end
                        local resolved = fsApi.realpath(full)
                        if resolved and not is_inside_root(resolved, rootReal) then
                            error("E_SANDBOX_VIOLATION: source tree symlink escapes root: '"
                                  .. rel .. "' -> '" .. tgt .. "'")
                        end
                        records[#records + 1] = { p = rel, t = "l", v = tgt }
                    elseif etype == "file" then
                        local execBit = (e.executable ~= nil) and (e.executable == true) or (fsApi.is_executable(full) and true or false)
                        if chmodEffective then
                            local wantMode = execBit and 493 or 420
                            pcall(fsApi.chmod, full, wantMode)
                            if not chmodProbed then
                                chmodProbed = true
                                local okSt, st = pcall(fsApi.lstat, full)
                                if okSt and type(st) == "table" and tonumber(st.mode)
                                   and ((tonumber(st.mode) & 511) ~= wantMode) then
                                    chmodEffective = false
                                end
                            end
                        end
                        local fh = (batchHashes and batchHashes[rel])
                            or (type(fsApi.sha256_file) == "function" and fsApi.sha256_file(full))
                            or sha256(full, opts) or ""
                        records[#records + 1] = { p = rel, t = "f", x = execBit and 1 or 0, h = tostring(fh) }
                    elseif etype == "dir" then
                        records[#records + 1] = { p = rel, t = "d" }
                    end
                end
            end
            return util.canonical_hash("gcpkg.source_tree.v1", records)
        end

        local function cache_file_for(source, opts, fallbackBase)
            local name = util.basename(source.url):gsub("[?#].*$", "")
            local cacheDir = opts.cache_dir
                or (scope.store and scope.store.cache)
                or (fallbackBase and util.join(util.dirname(util.dirname(fallbackBase)), "cache"))
                or "."
            if source.sha256 and source.sha256 ~= "" then
                return util.join(cacheDir, "sha256-" .. tostring(source.sha256):lower() .. "-" .. name)
            end
            return util.join(cacheDir, "url-" .. fnv1a_hex(source.url) .. "-" .. name)
        end

        local function download(url, dest, expectedSha, opts)
            opts = opts or {}
            local fsApi = pick_fs(opts)
            local safeUrl = proxy.redact(url)
            local wantSha = (type(expectedSha) == "string" and expectedSha ~= "") and expectedSha:lower() or nil
            -- Fast lock-free path for content-addressed cache archives (C++ stat-validated SHA-256 cache
            -- is shared across all parallel worker VMs; an archive whose SHA-256 matches `wantSha` is
            -- complete and immutable, so zero DrvFs flock round-trip is required!).
            if wantSha and fsApi.isfile(dest) then
                local got = sha256(dest, opts)
                if got and got:lower() == wantSha then
                    return dest
                end
            end
            fsApi.mkdirs(util.dirname(dest))
            return with_cache_lock(fsApi, dest .. ".lock", function()
                if fsApi.isfile(dest) then
                    if wantSha then
                        local got = sha256(dest, opts)
                        if got and got:lower() == wantSha then
                            sessionVerifiedSha[dest] = {
                                sha = wantSha,
                                size = fsApi.size(dest),
                                mtime = fsApi.mtime(dest),
                            }
                            log.info("cached " .. util.basename(dest))
                            return dest
                        end
                        log.warn("checksum mismatch, re-downloading " .. safeUrl)
                        fsApi.rm(dest)
                    else
                        -- Unlocked URL: reuse strictly when `--offline` or already resolved in THIS session!
                        local sess = sessionUnlocked[dest]
                        if opts.offline or opts.reuse_unlocked_cache == true then
                            return dest
                        end
                        if sess and sess.url == url then
                            local got = sha256(dest, opts)
                            if got and got == sess.sha256 then
                                return dest
                            end
                        end
                        log.info("refreshing unlocked source " .. safeUrl)
                        fsApi.rm(dest)
                    end
                end
                if opts.offline then
                    error("E_OFFLINE_CACHE_MISS: source not found in local cache under --offline: " .. safeUrl)
                end
                local s = pick_scope(opts)
                local proxyOverride = (opts.proxy or opts.no_proxy or opts.no_proxy_list)
                    and proxy.resolve(opts) or nil
                local okProxy, reason = proxy.check(proxyOverride, s)
                if not okProxy then
                    error("cannot download " .. safeUrl .. ": " .. tostring(reason))
                end
                log.step("downloading " .. safeUrl)
                if not s:has("@http") then
                    error("E_CAPABILITY_NOT_INSTALLED: no '@http' provider in caller's dependency scope (add plugins/acquire/http-tar or @http)")
                end
                local http = s:use("@http")
                http.download(url, dest, opts)
                local actualSha = sha256(dest, opts)
                if wantSha then
                    if not actualSha or actualSha:lower() ~= wantSha then
                        fsApi.rm(dest)
                        error("sha256 mismatch for " .. safeUrl .. "\n  expected: " .. expectedSha
                              .. "\n  got:      " .. tostring(actualSha))
                    end
                    sessionVerifiedSha[dest] = {
                        sha = wantSha,
                        size = fsApi.size(dest),
                        mtime = fsApi.mtime(dest),
                    }
                else
                    sessionUnlocked[dest] = { url = url, sha256 = actualSha }
                end
                return dest
            end)
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            local fsApi = pick_fs(opts)
            fsApi.mkdirs(dest)
            if opts.raw == true then
                local clean = util.basename(archive):gsub("^sha256%-%x+%-", ""):gsub("^url%-%x+%-", "")
                fsApi.copy(archive, util.join(dest, clean))
                local digest = normalize_and_digest_tree(dest, opts)
                return true, digest
            end
            local container, compress, kind = detect_format(archive, opts)
            local s = pick_scope(opts)
            -- Enforce declared `@compress:<alg>` capability when archive uses compression (Boundary #6/#71).
            if compress and compress ~= "" and compress ~= "none" then
                local compCap = "@compress:" .. compress
                if not s:has(compCap) and not scope:has(compCap) then
                    error("E_CAPABILITY_NOT_INSTALLED: no decompressor plugin in scope for '" .. compCap
                          .. "' (archive: " .. util.basename(archive)
                          .. "; add plugins/acquire/http-tar[" .. compress .. "] or plugins/acquire/libarchive)")
                end
            end
            local extractor = nil
            if container then
                local cap = "@container:" .. container
                if s:has(cap) then
                    extractor = s:use(cap)
                elseif scope:has(cap) then
                    extractor = scope:use(cap)
                else
                    error("E_CAPABILITY_NOT_INSTALLED: no extractor plugin in scope for '" .. cap
                          .. "' (archive: " .. util.basename(archive)
                          .. "; add a provider such as plugins/acquire/libarchive or plugins/acquire/7zip-archive)")
                end
            else
                extractor = s:service("extractor") or scope:service("extractor")
            end
            if not extractor or type(extractor.extract) ~= "function" then
                error("E_CAPABILITY_NOT_INSTALLED: no extractor plugin in scope for container '"
                      .. tostring(container or kind or util.basename(archive)) .. "'")
            end
            log.step("extracting " .. util.basename(archive) .. " -> " .. dest)
            extractor.extract(archive, dest, strip == nil and 1 or strip, opts)
            if opts.skip_tree_digest == true then
                return true, nil
            end
            local treeDigest = normalize_and_digest_tree(dest, opts)
            return true, treeDigest
        end

        -- Shared immutable unpacked cache for SHA-256-locked archives with `extract_paths` (Boundary #40):
        -- Unpacks & audits the archive ONCE under an OS lock into `<cache>/unpacked/<sha256>-strip<N>/`,
        -- then copies ONLY the requested `extract_paths` into each atom's isolated `srcDir` in milliseconds!
        local function glob_to_lua_pat(pat)
            local p = tostring(pat or ""):gsub("\\", "/"):gsub("^%./", ""):gsub("^/+", "")
            p = p:gsub("([%^%$%(%)%%%.%[%]%+%-%?])", "%%%1")
            p = p:gsub("%*%*", "\1"):gsub("%*", "[^/]*"):gsub("\1", ".*")
            return "^" .. p .. "$"
        end

        local function copy_extract_paths_from_unpacked(fsApi, unpackDir, srcDir, extractPaths, stripN)
            local copied = 0
            local allFiles = nil
            local fileRels = {}
            local seenRel = {}
            local function queue_file(rel)
                if rel and rel ~= "" and rel ~= ".gcpkg-unpacked-ok" and not seenRel[rel] then
                    seenRel[rel] = true
                    fileRels[#fileRels + 1] = rel
                end
            end
            for _, rawPat in ipairs(extractPaths or {}) do
                local pat = tostring(rawPat or ""):gsub("\\", "/"):gsub("^%./", ""):gsub("^/+", ""):gsub("/+$", "")
                if (tonumber(stripN) or 0) > 0 then
                    for _ = 1, tonumber(stripN) do
                        if pat:sub(1, 2) == "*/" then
                            pat = pat:sub(3)
                        else
                            break
                        end
                    end
                end
                if pat ~= "" and not pat:find("*", 1, true) and not pat:find("?", 1, true) then
                    local cand = util.join(unpackDir, pat)
                    if fsApi.isfile(cand) then
                        queue_file(pat)
                    elseif fsApi.isdir(cand) then
                        local dst = util.join(srcDir, pat)
                        fsApi.copy_tree(cand, dst)
                        copied = copied + 1
                    end
                elseif pat ~= "" then
                    -- Fast directory-scoped glob (e.g. `C/*.h`, `CPP/Common/*.cpp`) avoids full-tree walk!
                    local dirPart, leafPat = pat:match("^([^%*%?]+)/([^/]+)$")
                    if dirPart and leafPat and not dirPart:find("*", 1, true) and not leafPat:find("%*%*") then
                        local subDir = util.join(unpackDir, dirPart)
                        if fsApi.isdir(subDir) then
                            local lp = glob_to_lua_pat(leafPat)
                            for _, fn in ipairs(fsApi.listdir(subDir) or {}) do
                                if fn:match(lp) then
                                    local srcFile = util.join(subDir, fn)
                                    if fsApi.isfile(srcFile) then
                                        queue_file(dirPart .. "/" .. fn)
                                    elseif fsApi.isdir(srcFile) then
                                        fsApi.copy_tree(srcFile, util.join(srcDir, dirPart, fn))
                                        copied = copied + 1
                                    end
                                end
                            end
                        end
                    else
                        -- Scoped recursive glob (e.g. `CPP/**/*.h`): walk ONLY `CPP/` instead of entire archive!
                        local topDir = pat:match("^([^%*%?]+)/%*%*/")
                        if topDir then
                            local scopedRoot = util.join(unpackDir, topDir)
                            if fsApi.isdir(scopedRoot) then
                                local lp = glob_to_lua_pat(pat)
                                for _, subRel in ipairs(fsApi.walk_files(scopedRoot) or {}) do
                                    local fullRel = topDir .. "/" .. subRel
                                    if fullRel:match(lp) then
                                        queue_file(fullRel)
                                    end
                                end
                            end
                        else
                            -- General recursive glob fallback
                            if not allFiles then
                                allFiles = fsApi.walk_files(unpackDir) or {}
                            end
                            local lp = glob_to_lua_pat(pat)
                            for _, rel in ipairs(allFiles) do
                                if rel ~= ".gcpkg-unpacked-ok" and rel:match(lp) then
                                    queue_file(rel)
                                end
                            end
                        end
                    end
                end
            end
            if #fileRels > 0 then
                if type(fsApi.copy_files) == "function" then
                    fsApi.copy_files(unpackDir, srcDir, fileRels)
                else
                    local madeDirs = {}
                    for _, rel in ipairs(fileRels) do
                        local dst = util.join(srcDir, rel)
                        local d = util.dirname(dst)
                        if not madeDirs[d] then
                            madeDirs[d] = true
                            fsApi.mkdirs(d)
                        end
                        fsApi.copy(util.join(unpackDir, rel), dst)
                    end
                end
                copied = copied + #fileRels
            end
            return copied
        end

        local function extract_via_unpacked_cache(fsApi, cacheFile, shaHex, stripN, srcDir, extractPaths, opts)
            -- Red Line 3: ALWAYS verify caller's dependency scope declares required `@container`/`@compress`
            -- even when reusing the shared content-addressed unpacked cache!
            local container, compress = detect_format(cacheFile, opts)
            local s = pick_scope(opts)
            if compress and compress ~= "" and compress ~= "none" then
                local compCap = "@compress:" .. compress
                if not s:has(compCap) and not scope:has(compCap) then
                    error("E_CAPABILITY_NOT_INSTALLED: no decompressor plugin in scope for '" .. compCap
                          .. "' (archive: " .. util.basename(cacheFile) .. ")")
                end
            end
            if container then
                local cap = "@container:" .. container
                if not s:has(cap) and not scope:has(cap) then
                    error("E_CAPABILITY_NOT_INSTALLED: no extractor plugin in scope for '" .. cap
                          .. "' (archive: " .. util.basename(cacheFile) .. ")")
                end
            end
            local cacheDir = util.dirname(cacheFile)
            local unpackRoot = util.join(cacheDir, "unpacked")
            local unpackDir = util.join(unpackRoot, tostring(shaHex):lower() .. "-strip" .. tostring(stripN))
            local okMarker = util.join(unpackDir, ".gcpkg-unpacked-ok")
            fsApi.mkdirs(unpackRoot)
            if not fsApi.isfile(okMarker) then
                with_cache_lock(fsApi, unpackDir .. ".lock", function()
                    if fsApi.isfile(okMarker) then return end
                    local tmpDir = unpackDir .. ".tmp-" .. tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
                    if fsApi.isdir(tmpDir) then fsApi.rm(tmpDir) end
                    fsApi.mkdirs(tmpDir)
                    local okEx, errEx = pcall(extract, cacheFile, tmpDir, stripN, util.merge(opts, {
                        extract_paths = nil,
                        raw = false,
                        skip_tree_digest = true,
                    }))
                    if not okEx then
                        pcall(fsApi.rm, tmpDir)
                        error(errEx, 0)
                    end
                    fsApi.write(util.join(tmpDir, ".gcpkg-unpacked-ok"), tostring(shaHex):lower() .. "\n")
                    if fsApi.isdir(unpackDir) then fsApi.rm(unpackDir) end
                    fsApi.rename(tmpDir, unpackDir)
                end)
            end
            local copied = copy_extract_paths_from_unpacked(fsApi, unpackDir, srcDir, extractPaths, stripN)
            return copied > 0
        end

        local function collect_patch_digests(patches, opts)
            local fsApi = pick_fs(opts)
            local digests = {}
            if type(patches) ~= "table" then return digests end
            for _, p in ipairs(patches) do
                local path = tostring(p)
                if opts.port_dir and not util.isabs(path) then
                    local cand = util.join(opts.port_dir, path)
                    if fsApi.isfile(cand) then path = cand end
                end
                local h = fsApi.isfile(path)
                    and ((type(fsApi.sha256_file) == "function" and fsApi.sha256_file(path)) or sha256(path, opts) or "")
                    or ""
                digests[#digests + 1] = "patch:" .. util.basename(path) .. ":" .. tostring(h)
            end
            return digests
        end

        local function apply_patches(srcDir, patches, opts)
            opts = opts or {}
            local fsApi = pick_fs(opts)
            if type(patches) ~= "table" or #patches == 0 then return end
            local s = pick_scope(opts)
            local patcher = s:use("@patch")
            local marker = util.join(srcDir, ".gcpkg-patches-applied")
            local idParts, resolved = {}, {}
            for _, p in ipairs(patches) do
                local path = tostring(p)
                if opts.port_dir and not util.isabs(path) then
                    local cand = util.join(opts.port_dir, path)
                    if fsApi.isfile(cand) then path = cand end
                end
                if not fsApi.isfile(path) then error("patch file not found: " .. path) end
                resolved[#resolved + 1] = path
                local ph = (type(fsApi.sha256_file) == "function" and fsApi.sha256_file(path)) or sha256(path, opts) or ""
                idParts[#idParts + 1] = path .. ":" .. tostring(ph)
            end
            local sig = table.concat(idParts, "\n")
            if fsApi.isfile(marker) and fsApi.read(marker) == sig then return end
            local patchOpts = util.merge(opts, {
                fs = fsApi,
                strip = opts.patch_strip or 1,
            })
            for _, path in ipairs(resolved) do
                log.step("applying patch " .. util.basename(path))
                patcher.apply(srcDir, path, patchOpts)
            end
            fsApi.write(marker, sig)
        end

        -- Phase B input resolver (`port.lua` Contract 5 / Boundary #16 / P0-03):
        -- Accepts EITHER `(probeCtx)` directly OR `(source, opts)`.
        --   - Locked sha256 / 40-hex VCS commit -> returns `{ locked = true, digests = {...} }` with
        --     ZERO network I/O, enabling `cache_impact: transport` exemption!
        --   - Unlocked floating URL under `--frozen` -> returns `{ locked = false }` so `port.lua`
        --     immediately fails with `E_RECIPE_SOURCE_DRIFT` before any network/build side effects.
        --   - Unlocked URL (non-frozen) -> materializes & hashes actual archive bytes so content drift
        --     always invalidates `DerivationKey`!
        local function resolve_inputs(sourceOrCtx, opts)
            local source = sourceOrCtx
            if opts == nil and type(sourceOrCtx) == "table"
               and (sourceOrCtx.mode_def ~= nil or sourceOrCtx.port_id ~= nil) then
                local pctx = sourceOrCtx
                local mode = pctx.mode or "source"
                if mode ~= "source" and mode ~= "binary" then return nil end
                local md = pctx.mode_def or {}
                source = md.source or (md.raw and md.raw.source)
                if type(source) ~= "table" then return nil end
                opts = {
                    scope = pctx,
                    fs = pctx.fs,
                    cache_dir = pctx.cache_dir,
                    work_dir = pctx.work_dir,
                    port_dir = pctx.port_dir,
                    offline = pctx.offline,
                    frozen = pctx.frozen,
                    version = pctx.version,
                    default_version = pctx.doc and pctx.doc.version,
                    url_template = (pctx.doc and pctx.doc.raw and pctx.doc.raw.url_template)
                        or (pctx.meta and pctx.meta.url_template),
                }
            end
            opts = opts or {}
            if type(source) ~= "table" then return nil end
            source = expand_source_template(source, opts)

            local digests = collect_patch_digests(source.patches, opts)
            if type(source.extract_paths) == "table" and #source.extract_paths > 0 then
                digests[#digests + 1] = "extract_paths:" .. table.concat(source.extract_paths, ",")
            end
            if source.strip ~= nil then
                digests[#digests + 1] = "strip:" .. tostring(source.strip)
            end
            if source.raw == true then
                digests[#digests + 1] = "raw:true"
            end

            -- 1. Locked archive SHA-256 -> pure static identity, ZERO network I/O!
            if type(source.sha256) == "string" and source.sha256 ~= "" then
                digests[#digests + 1] = "archive:sha256:" .. source.sha256:lower()
                return { locked = true, digests = digests }
            end

            -- 2. VCS source
            local vcsKind = source.vcs or (source.git and "git") or nil
            if vcsKind then
                local lockedRev = source.commit or source.rev
                local isLockedRev = type(lockedRev) == "string" and #lockedRev >= 32 and lockedRev:match("^%x+$") ~= nil
                if isLockedRev then
                    digests[#digests + 1] = "vcs:" .. tostring(vcsKind) .. ":" .. lockedRev:lower()
                    if source.subpath then digests[#digests + 1] = "subpath:" .. tostring(source.subpath) end
                    if source.submodules then digests[#digests + 1] = "submodules:true" end
                    return { locked = true, digests = digests }
                end
                return { locked = false, digests = digests }
            end

            -- 3. Local directory source
            if source.dir then
                local fsApi = pick_fs(opts)
                if not opts.frozen and fsApi.isdir(source.dir) then
                    local okT, treeDigest = pcall(normalize_and_digest_tree, source.dir, util.merge(opts, { normalize_perms = false }))
                    if okT and treeDigest and treeDigest ~= "" then
                        digests[#digests + 1] = "dir:tree:" .. treeDigest
                    end
                end
                return { locked = false, digests = digests }
            end

            -- 4. Unlocked HTTP URL
            if source.url then
                if opts.frozen then
                    return { locked = false, digests = digests }
                end
                local s = pick_scope(opts)
                if not opts.offline and not s:has("@http") then
                    return { locked = false, digests = digests }
                end
                local cacheFile = cache_file_for(source, opts, opts.work_dir)
                download(source.url, cacheFile, nil, opts)
                local actualSha = sha256(cacheFile, opts)
                if actualSha and actualSha ~= "" then
                    digests[#digests + 1] = "archive:sha256:" .. actualSha:lower()
                end
                return { locked = false, digests = digests }
            end

            return nil
        end

        local function prepare(source, srcDir, opts)
            opts = opts or {}
            local fsApi = pick_fs(opts)
            if not source then
                fsApi.mkdirs(srcDir)
                return srcDir, { content_locked = true }
            end
            if type(source) ~= "table" then
                error("source-acquire.prepare expects a source table")
            end
            source = expand_source_template(source, opts)

            if source.dir and not source.vcs and not source.git then
                if type(source.patches) == "table" and #source.patches > 0 then
                    apply_patches(source.dir, source.patches, util.merge(opts, {
                        patch_strip = opts.patch_strip or source.patch_strip,
                    }))
                end
                local treeDigest = normalize_and_digest_tree(source.dir, util.merge(opts, { normalize_perms = false }))
                return source.dir, { dir = source.dir, content_locked = false, source_tree_digest = treeDigest }
            end

            local marker = util.join(srcDir, ".gcpkg-source-ready")
            local digestMarker = util.join(srcDir, ".gcpkg-source-tree-digest")
            local vcsKind = source.vcs or (source.git and "git") or nil
            local vcsRepo = source.repo or source.git or source.url
            local patchSigParts = collect_patch_digests(source.patches, opts)
            local identity = table.concat({
                tostring(source.url or ""),
                tostring(vcsKind or ""),
                tostring(vcsRepo or ""),
                tostring(source.sha256 or ""),
                tostring(source.rev or source.commit or source.ref or source.tag or ""),
                tostring(source.strip == nil and 1 or source.strip),
                tostring(source.raw == true),
                tostring(source.subpath or ""),
                tostring(source.submodules == true),
                type(source.extract_paths) == "table" and table.concat(source.extract_paths, ",") or "",
                table.concat(patchSigParts, ";"),
            }, "|")

            local lockedRev = source.commit or source.rev
            local isLockedRev = type(lockedRev) == "string" and #lockedRev >= 32 and lockedRev:match("^%x+$") ~= nil
            local meta = {
                url = source.url,
                vcs = vcsKind,
                repo = vcsRepo,
                sha256 = source.sha256,
                rev = lockedRev,
                content_locked = (type(source.sha256) == "string" and source.sha256 ~= "") or isLockedRev,
                content_digest = source.sha256 or (isLockedRev and lockedRev or nil),
            }

            if meta.content_locked and fsApi.isfile(marker) and fsApi.read(marker) == identity then
                if fsApi.isfile(digestMarker) then
                    meta.source_tree_digest = util.trim(fsApi.read(digestMarker) or "")
                end
                return srcDir, meta
            end
            fsApi.rm(srcDir)
            fsApi.mkdirs(srcDir)

            if vcsKind then
                if opts.offline then
                    error("E_OFFLINE_CACHE_MISS: cannot clone VCS repo under --offline: " .. tostring(vcsRepo))
                end
                local s = pick_scope(opts)
                local vcs = s:use("@vcs:" .. tostring(vcsKind))
                local cloneRes = vcs.clone_source(vcsRepo, source.ref or source.tag or source.branch, srcDir, {
                    commit = source.commit or source.rev,
                    submodules = source.submodules,
                    subpath = source.subpath,
                    log = opts.log,
                })
                -- Record actual checked-out commit SHA into provenance `meta.content_digest`.
                if type(cloneRes) == "table" and type(cloneRes.commit) == "string" and cloneRes.commit ~= "" then
                    meta.content_digest = cloneRes.commit
                elseif type(cloneRes) == "string" and cloneRes:match("^%x+$") and #cloneRes >= 32 then
                    meta.content_digest = cloneRes
                end
            elseif source.url then
                local cacheFile = cache_file_for(source, opts, srcDir)
                download(source.url, cacheFile, source.sha256, opts)
                if not meta.content_digest then
                    meta.content_digest = sha256(cacheFile, opts)
                end
                local stripN = source.strip == nil and 1 or math.floor(tonumber(source.strip) or 0)
                local usedUnpackedCache = false
                if source.sha256 and source.sha256 ~= "" and source.raw ~= true
                   and type(source.extract_paths) == "table" and #source.extract_paths > 0 then
                    usedUnpackedCache = extract_via_unpacked_cache(
                        fsApi, cacheFile, source.sha256, stripN, srcDir, source.extract_paths, opts
                    )
                end
                if not usedUnpackedCache then
                    extract(cacheFile, srcDir, stripN, util.merge(opts, {
                        extract_paths = source.extract_paths,
                        raw = source.raw,
                        skip_tree_digest = true,
                    }))
                end
            else
                error("source-acquire: source must specify url, vcs/git, or dir")
            end

            if type(source.patches) == "table" and #source.patches > 0 then
                apply_patches(srcDir, source.patches, util.merge(opts, {
                    patch_strip = opts.patch_strip or source.patch_strip,
                }))
            end
            local treeDigest = normalize_and_digest_tree(srcDir, opts)
            meta.source_tree_digest = treeDigest
            fsApi.write(digestMarker, treeDigest)
            fsApi.write(marker, identity)
            return srcDir, meta
        end

        local api = {
            detect_format = detect_format,
            sha256 = sha256,
            normalize_and_digest_tree = normalize_and_digest_tree,
            resolve_inputs = resolve_inputs,
            download = download,
            extract = extract,
            apply_patches = apply_patches,
            prepare = prepare,
        }
        return {
            api = api,
            services = {
                source_acquire = { default = { name = "source-acquire", impl = api, priority = 10 } },
            },
        }
    end,
}
