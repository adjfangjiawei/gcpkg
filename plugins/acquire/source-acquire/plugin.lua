-- Source Acquisition Orchestrator Plugin (Boundaries #6, #16, #40, #71, #75).
-- Strictly scope-bound: uses ONLY `@http`, `@container:*`, `@hash`, `@vcs:*`, `@patch`
-- present in the caller's or its own dependency scope (ZERO global `providers` pool!).
-- Performs pure Lua magic-byte archive detection and content-deduplicated `<store>/cache/`
-- storage (shared across all atomic subports & multi-variant builds!).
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

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function pick_scope(opts)
            return (opts and opts.scope) or scope
        end

        local function detect_format(archivePath)
            local head = fs.read_head(archivePath, 16) or ""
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
            local tarHead = fs.read_head(archivePath, 265) or ""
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

        local function download(url, dest, expectedSha, opts)
            opts = opts or {}
            local safeUrl = proxy.redact(url)
            fs.mkdirs(util.dirname(dest))
            if fs.isfile(dest) then
                if not expectedSha or expectedSha == "" then
                    return dest
                end
                local got = sha256(dest, opts)
                if got and got:lower() == expectedSha:lower() then
                    log.info("cached " .. util.basename(dest))
                    return dest
                end
                log.warn("checksum mismatch, re-downloading " .. safeUrl)
                fs.rm(dest)
            end
            if opts.offline then
                error("E_OFFLINE_CACHE_MISS: source not found in local cache under --offline: " .. safeUrl)
            end
            local proxyOverride = (opts.proxy or opts.no_proxy or opts.no_proxy_list)
                and proxy.resolve(opts) or nil
            local okProxy, reason = proxy.check(proxyOverride, pick_scope(opts))
            if not okProxy then
                error("cannot download " .. safeUrl .. ": " .. tostring(reason))
            end
            log.step("downloading " .. safeUrl)
            local s = pick_scope(opts)
            local http = s:has("@http") and s:use("@http") or scope:use("@http")
            http.download(url, dest, opts)
            if expectedSha and expectedSha ~= "" then
                local got = sha256(dest, opts)
                if not got or got:lower() ~= expectedSha:lower() then
                    fs.rm(dest)
                    error("sha256 mismatch for " .. safeUrl .. "\n  expected: " .. expectedSha
                          .. "\n  got:      " .. tostring(got))
                end
            end
            return dest
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            fs.mkdirs(dest)
            if opts.raw == true then
                local clean = util.basename(archive):gsub("^sha256%-%x+%-", ""):gsub("^url%-%x+%-", "")
                fs.copy(archive, util.join(dest, clean))
                return true
            end
            local container, _, kind = detect_format(archive)
            local s = pick_scope(opts)
            local extractor = nil
            if container then
                local cap = "@container:" .. container
                if s:has(cap) then
                    extractor = s:use(cap)
                elseif scope:has(cap) then
                    extractor = scope:use(cap)
                else
                    error("E_CAPABILITY_NOT_INSTALLED: no extractor plugin in scope for '" .. cap
                          .. "' (archive: " .. util.basename(archive) .. "; add a provider such as plugins/acquire/libarchive or plugins/acquire/7zip-archive)")
                end
            else
                extractor = s:service("extractor") or scope:service("extractor")
            end
            if not extractor or type(extractor.extract) ~= "function" then
                error("E_CAPABILITY_NOT_INSTALLED: no extractor plugin in scope for container '"
                      .. tostring(container or kind or util.basename(archive)) .. "'")
            end
            log.step("extracting " .. util.basename(archive) .. " -> " .. dest)
            return extractor.extract(archive, dest, strip == nil and 1 or strip, opts)
        end

        local function apply_patches(srcDir, patches, opts)
            opts = opts or {}
            if type(patches) ~= "table" or #patches == 0 then return end
            local s = pick_scope(opts)
            local patcher = s:use("@patch")
            local marker = util.join(srcDir, ".gcpkg-patches-applied")
            local idParts, resolved = {}, {}
            for _, p in ipairs(patches) do
                local path = tostring(p)
                if opts.port_dir and not util.isabs(path) then
                    local cand = util.join(opts.port_dir, path)
                    if fs.isfile(cand) then path = cand end
                end
                if not fs.isfile(path) then error("patch file not found: " .. path) end
                resolved[#resolved + 1] = path
                idParts[#idParts + 1] = path .. ":" .. tostring(sha256(path, opts) or "")
            end
            local sig = table.concat(idParts, "\n")
            if fs.isfile(marker) and fs.read(marker) == sig then return end
            local patchOpts = util.merge(opts, {
                strip = opts.patch_strip or 1,
            })
            for _, path in ipairs(resolved) do
                log.step("applying patch " .. util.basename(path))
                patcher.apply(srcDir, path, patchOpts)
            end
            fs.write(marker, sig)
        end

        local function prepare(source, srcDir, opts)
            opts = opts or {}
            if not source then
                fs.mkdirs(srcDir)
                return srcDir, { content_locked = true }
            end
            if type(source) ~= "table" then
                error("source-acquire.prepare expects a source table")
            end
            -- Expand versioned `url_template` inside the domain plugin (kept strictly out of microkernel `graph.lua`!).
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
                source = util.deepcopy(source)
                source.url = expanded
                if not opts.explicit_version_sha256 then
                    source.sha256 = nil
                end
            end
            if source.dir and not source.vcs and not source.git then
                if type(source.patches) == "table" and #source.patches > 0 then
                    apply_patches(source.dir, source.patches, util.merge(opts, {
                        patch_strip = opts.patch_strip or source.patch_strip,
                    }))
                end
                return source.dir, { dir = source.dir, content_locked = false }
            end

            local marker = util.join(srcDir, ".gcpkg-source-ready")
            local vcsKind = source.vcs or (source.git and "git") or nil
            local vcsRepo = source.repo or source.git or source.url
            local patchSigParts = {}
            if type(source.patches) == "table" and #source.patches > 0 then
                for _, p in ipairs(source.patches) do
                    local pPath = tostring(p)
                    if opts.port_dir and not util.isabs(pPath) then
                        local cand = util.join(opts.port_dir, pPath)
                        if fs.isfile(cand) then pPath = cand end
                    end
                    patchSigParts[#patchSigParts + 1] = pPath .. ":" .. tostring(fs.isfile(pPath) and sha256(pPath, opts) or "")
                end
            end
            local identity = table.concat({
                tostring(source.url or ""),
                tostring(vcsKind or ""),
                tostring(vcsRepo or ""),
                tostring(source.sha256 or ""),
                tostring(source.rev or source.commit or source.ref or source.tag or ""),
                tostring(source.strip == nil and 1 or source.strip),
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

            if fs.isfile(marker) and fs.read(marker) == identity then
                return srcDir, meta
            end
            fs.rm(srcDir)
            fs.mkdirs(srcDir)

            if vcsKind then
                if opts.offline then
                    error("E_OFFLINE_CACHE_MISS: cannot clone VCS repo under --offline: " .. tostring(vcsRepo))
                end
                local s = pick_scope(opts)
                local vcs = s:use("@vcs:" .. tostring(vcsKind))
                vcs.clone_source(vcsRepo, source.ref or source.tag or source.branch, srcDir, {
                    commit = source.commit or source.rev,
                    submodules = source.submodules,
                    log = opts.log,
                })
            elseif source.url then
                local name = util.basename(source.url):gsub("[?#].*$", "")
                local cacheDir = opts.cache_dir
                    or (scope.store and scope.store.cache)
                    or util.join(util.dirname(util.dirname(srcDir)), "cache")
                -- Boundary #40: content-addressable cache dedup across atomic subports & variants!
                local cacheFile
                if source.sha256 and source.sha256 ~= "" then
                    cacheFile = util.join(cacheDir, "sha256-" .. tostring(source.sha256):lower() .. "-" .. name)
                else
                    cacheFile = util.join(cacheDir, "url-" .. fnv1a_hex(source.url) .. "-" .. name)
                end
                download(source.url, cacheFile, source.sha256, opts)
                if not meta.content_digest then
                    meta.content_digest = sha256(cacheFile, opts)
                end
                extract(cacheFile, srcDir, source.strip == nil and 1 or source.strip, util.merge(opts, {
                    extract_paths = source.extract_paths,
                    raw = source.raw,
                }))
            else
                error("source-acquire: source must specify url, vcs/git, or dir")
            end

            if type(source.patches) == "table" and #source.patches > 0 then
                apply_patches(srcDir, source.patches, util.merge(opts, {
                    patch_strip = opts.patch_strip or source.patch_strip,
                }))
            end
            fs.write(marker, identity)
            return srcDir, meta
        end

        local api = {
            detect_format = detect_format,
            sha256 = sha256,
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
