-- Source acquisition. Deliberately implemented with ordinary command-line
-- tools (curl / tar / git) instead of libcurl+libarchive bindings: any exotic
-- source type can be added by a port as a plain Lua function.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local proxy = require("gcpkg.proxy")
local tools = require("gcpkg.tools")
local exec = require("gcpkg.exec")
local log = require("gcpkg.log")
local M = {}

local function env_truthy(name)
    local v = gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv(name)
    return v ~= nil and v ~= "" and v ~= "0" and v ~= "false"
end

local function first_nonempty(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" and v ~= "" then return v end
    end
    return ""
end

local function now()
    if gcpkg.sys.now then
        return gcpkg.sys.now()
    end
    return os.time()
end

local function fileSize(path)
    if gcpkg.sys.size then
        return gcpkg.sys.size(path) or 0
    end
    local out, code = exec.capture({ "stat", "-c", "%s", path }, { toolchain = false })
    return code == 0 and tonumber(out) or 0
end

local function humanBytes(n)
    n = tonumber(n) or 0
    if n >= 1024 * 1024 then
        return string.format("%.1f MiB", n / (1024 * 1024))
    elseif n >= 1024 then
        return string.format("%.1f KiB", n / 1024)
    end
    return tostring(n) .. " B"
end

local function humanDuration(seconds)
    seconds = math.max(tonumber(seconds) or 0, 0)
    if seconds < 1 then
        return "<1s"
    elseif seconds < 60 then
        return string.format("%.1fs", seconds)
    end
    return string.format("%dm %.0fs", math.floor(seconds / 60), seconds % 60)
end

-- Print a phase on the terminal AND append it to the per-port build log.
-- gcpkg.log goes to stdout; child curl/tar output is redirected to opts.log
-- by gcpkg.exec, so without this the build log has no phase markers either.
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

function M.sha256(path)
    if gcpkg.sys and gcpkg.sys.builtin_sha256 then
        local caps = gcpkg.sys.builtin_capabilities and gcpkg.sys.builtin_capabilities() or {}
        if caps.sha256 then
            local hex = gcpkg.sys.builtin_sha256(path)
            if hex then return hex end
        end
    end
    local real = "/usr/bin/sha256sum"
    if not fs.isfile(real) then real = "sha256sum" end
    local out, code = exec.capture({ real, path }, { toolchain = false })
    if code ~= 0 then
        return nil
    end
    return out:match("^(%x+)")
end

-- Port recipe hashes are immutable within one gcpkg invocation. A transitive
-- DAG used to hash the same build.lua / features.yaml dozens of times, each
-- with its own sha256sum process. Project builds may edit ports between
-- commands, so the cache is explicitly cleared by main.lua at startup.
function M.sha256_cached(path)
    if hashCache[path] ~= nil then return hashCache[path] end
    local h = M.sha256(path)
    hashCache[path] = h
    return h
end

function M.download(url, dest, expected, opts)
    opts = opts or {}
    local safeUrl = exec.redact(url)
    fs.mkdirs(util.dirname(dest))
    if fs.isfile(dest) then
        local got = expected and M.sha256(dest) or nil
        if not expected or (got and got:lower() == expected:lower()) then
            phase(opts, "info", "cached " .. util.basename(dest) ..
                  " (" .. humanBytes(fileSize(dest)) .. ")")
            return dest
        end
        phase(opts, "warn", "checksum mismatch, re-downloading " .. safeUrl)
        fs.rm(dest)
    end
    -- A configured but unreachable proxy must not turn into a silent direct
    -- download or a 20-second connect stall. The probe uses host:port only.
    proxy.assert_reachable("download " .. safeUrl)
    phase(opts, "step", "downloading " .. safeUrl)
    local started = now()
    -- Proxy credentials stay in a private 0600 curl config, never in argv.
    -- -q ignores any inherited .curlrc; -K then forces THIS resolved proxy.
    local env = tools.env(opts.store_root, proxy.env())
    local curlBin, curlSrc = tools.resolve("curl", opts.store_root)
    local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
    -- Priority: (1) gcpkg store-managed curl port -> (2) builtin C++ bootstrap libcurl -> (3) host fallback.
    local useBuiltinHttp = (curlSrc == "host") and caps.http and gcpkg.sys.builtin_download
                           and not env_truthy("GCPKG_USE_EXTERNAL_CURL")
    if useBuiltinHttp then
        local exePath = gcpkg.exe or "gcpkg"
        if opts.log then
            fs.append(opts.log, string.format(
                "[gcpkg:tool] download source=builtin:libcurl path=%s url=%s dest=%s\n",
                exePath, safeUrl, dest))
        end
        local proxyUrl = first_nonempty(env.HTTPS_PROXY, env.https_proxy, env.HTTP_PROXY, env.http_proxy, env.ALL_PROXY, env.all_proxy)
        local noProxy = first_nonempty(env.NO_PROXY, env.no_proxy)
        local ok, detail = gcpkg.sys.builtin_download(url, dest, {
            proxy = proxyUrl,
            noproxy = noProxy,
            connect_timeout = 20,
            retries = 8,
            sha256 = expected,
        })
        if not ok then
            error("builtin download failed (" .. tostring(detail) .. "): " .. safeUrl)
        end
    else
        if opts.log then
            fs.append(opts.log, string.format(
                "[gcpkg:tool] download source=%s path=%s\n", curlSrc, curlBin))
        end
        local partDest = dest .. ".part." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
        local cmd = { curlBin }
        if env.GCPKG_CURL_CONFIG then
            cmd[#cmd + 1] = "-q"
            cmd[#cmd + 1] = "-K"
            cmd[#cmd + 1] = env.GCPKG_CURL_CONFIG
        end
        for _, a in ipairs({ "-fL", "--retry", "3", "--connect-timeout", "20",
                             "-o", partDest, url }) do
            cmd[#cmd + 1] = a
        end
        -- A proxy can drop a codeload response mid-stream (curl exit 18). Curl's
        -- own --retry does not cover every partial-transfer case, so retry the
        -- whole download from a clean temp destination and atomically rename.
        local attempts, code = 8, nil
        for attempt = 1, attempts do
            fs.rm(partDest)
            code = exec.run(cmd, { log = opts.log, env = env, check = false, toolchain = false })
            if code == 0 then
                break
            end
            fs.rm(partDest)
            if attempt < attempts then
                phase(opts, "warn", "download failed (exit " .. tostring(code) ..
                      "), retrying " .. attempt .. "/" .. attempts .. " " .. safeUrl)
            end
        end
        if code ~= 0 then
            error("download failed after " .. attempts .. " attempts (exit " ..
                  tostring(code) .. "): " .. safeUrl)
        end
        if not fs.rename(partDest, dest) then
            if not fs.copy(partDest, dest) then
                fs.rm(partDest)
                error("failed to finalize download to " .. dest)
            end
            fs.rm(partDest)
        end
    end
    local elapsed = math.max(now() - started, 0)
    local size = fileSize(dest)
    local rate = ""
    if elapsed >= 0.1 then
        rate = string.format(" (%.1f MiB/s)",
              size / (1024 * 1024) / elapsed)
    end
    phase(opts, "info", string.format("downloaded %s in %s%s -> %s",
          humanBytes(size), humanDuration(elapsed), rate, dest))
    if expected then
        local got = M.sha256(dest)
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

local function has_archive_ext(path)
    local p = path:lower()
    for _, ext in ipairs({ ".tar.gz", ".tar.xz", ".tar.bz2", ".tar.zst", ".tgz", ".txz", ".tbz2", ".tar", ".zip" }) do
        if util.endswith(p, ext) then return true end
    end
    return false
end

local function detect_magic(path)
    if has_archive_ext(path) then return nil end
    local ok, data = pcall(function() return fs.read_head(path, 8) end)
    if not ok or type(data) ~= "string" or #data < 4 then return nil end
    local b1, b2, b3, b4 = data:byte(1, 4)
    if b1 == 0x7f and b2 == 0x45 and b3 == 0x4c and b4 == 0x46 then return "elf" end
    if b1 == 0x4d and b2 == 0x5a then return "pe" end
    if b1 == 0x23 and b2 == 0x21 then return "script" end
    if b1 == 0x50 and b2 == 0x4b and b3 == 0x03 and b4 == 0x04 then return "zip" end
    if (b1 == 0xcf and b2 == 0xfa and b3 == 0xed and b4 == 0xfe) or
       (b1 == 0xfe and b2 == 0xed and b3 == 0xfa and b4 == 0xcf) then return "macho" end
    return nil
end

function M.extract(archive, dest, strip, opts)
    opts = opts or {}
    fs.mkdirs(dest)
    local started = now()
    local base = util.basename(archive)
    local size = fileSize(archive)
    local magic = detect_magic(archive)
    if opts.raw == true or magic == "elf" or magic == "pe" or magic == "macho" or magic == "script" then
        local cleanName = base:gsub("^url%-%x+%-", "")
        phase(opts, "step", "staging raw file " .. cleanName .. " (" .. humanBytes(size) .. ") -> " .. dest)
        if not fs.copy(archive, util.join(dest, cleanName)) then
            error("failed to copy raw file " .. archive .. " -> " .. dest)
        end
        return
    end
    phase(opts, "step", "extracting " .. base .. " (" .. humanBytes(size) ..
          ") -> " .. dest)
    phase(opts, "info", "  expanding source tree: progress is printed while tar runs")

    local isZip = util.endswith(archive:lower(), ".zip") or magic == "zip"
    local toolEnv = tools.env(opts.store_root)
    local storeToolBin, storeToolSrc = tools.resolve(isZip and "unzip" or "tar", opts.store_root)
    local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
    -- Priority: (1) gcpkg store-managed tar/unzip port -> (2) builtin C++ bootstrap libarchive -> (3) host fallback.
    local builtinDone = false
    if storeToolSrc == "host" and caps.archive and gcpkg.sys.builtin_extract and not env_truthy("GCPKG_USE_EXTERNAL_TAR") then
        local stripCount = strip == nil and 1 or math.floor(tonumber(strip) or 0)
        if opts.log then
            fs.append(opts.log, string.format(
                "[gcpkg:tool] extract source=builtin:libarchive path=%s archive=%s dest=%s strip=%d\n",
                gcpkg.exe or "gcpkg", archive, dest, stripCount))
        end
        local ok, countOrErr = gcpkg.sys.builtin_extract(archive, dest, stripCount, opts.extract_paths)
        if ok then
            builtinDone = true
        else
            local errMsg = tostring(countOrErr or "")
            -- Never fall back to external tar/unzip on security rejections!
            if errMsg:match("^unsafe archive") then
                fs.rm(dest)
                error("extract blocked (" .. errMsg .. "): " .. archive)
            end
            fs.rm(dest)
            fs.mkdirs(dest)
            phase(opts, "warn", "builtin libarchive extract fallback (" .. errMsg .. "); trying fallback tool")
        end
    end
    if builtinDone then
        -- Extracted purely in-process via minimal builtin libarchive during bootstrap.
    elseif isZip then
        if opts.log then
            fs.append(opts.log, string.format(
                "[gcpkg:tool] extract source=%s path=%s format=zip\n", storeToolSrc, storeToolBin))
        end
        local unzipBin = storeToolBin
        local stripCount = strip == nil and 1 or math.floor(tonumber(strip) or 0)
        if stripCount > 0 then
            local tmp = dest .. ".zip-extract"
            fs.rm(tmp)
            fs.mkdirs(tmp)
            exec.run({ unzipBin, "-q", "-o", archive, "-d", tmp }, { log = opts.log, env = toolEnv, toolchain = false })
            local cur = tmp
            for _ = 1, stripCount do
                local entries = fs.listdir(cur) or {}
                if #entries == 1 and fs.isdir(util.join(cur, entries[1])) then
                    cur = util.join(cur, entries[1])
                else
                    break
                end
            end
            for _, entry in ipairs(fs.listdir(cur) or {}) do
                local srcItem = util.join(cur, entry)
                local dstItem = util.join(dest, entry)
                if not fs.rename(srcItem, dstItem) then
                    exec.run({ "mv", srcItem, dest }, { log = opts.log, env = toolEnv, toolchain = false })
                end
            end
            fs.rm(tmp)
        else
            local cmd = { unzipBin, "-q", "-o", archive, "-d", dest }
            exec.run(cmd, { log = opts.log, env = toolEnv, toolchain = false })
        end
    else
        local tarBin = storeToolBin
        if opts.log then
            fs.append(opts.log, string.format(
                "[gcpkg:tool] extract source=%s path=%s format=tar\n", storeToolSrc, tarBin))
        end
        local verOut, verCode = exec.capture({ tarBin, "--version" }, { env = toolEnv, toolchain = false })
        local isGnuTar = (verCode == 0 and tostring(verOut):find("GNU tar", 1, true) ~= nil)
        local tarArgs = {
            tarBin, "-xf", archive, "-C", dest,
            "--strip-components=" .. tostring(strip == nil and 1 or math.floor(tonumber(strip) or 0)),
            "-m", "--no-same-owner", "--no-same-permissions",
        }
        if isGnuTar then
            tarArgs[#tarArgs + 1] = "--no-acls"
            tarArgs[#tarArgs + 1] = "--no-selinux"
            tarArgs[#tarArgs + 1] = "--no-xattrs"
            tarArgs[#tarArgs + 1] = "--checkpoint=4000"
            tarArgs[#tarArgs + 1] = "--checkpoint-action=echo=  expanding source tree: %T"
        end
        if opts.extract_paths and #opts.extract_paths > 0 then
            if isGnuTar then tarArgs[#tarArgs + 1] = "--wildcards" end
            for _, pat in ipairs(opts.extract_paths) do
                tarArgs[#tarArgs + 1] = pat
            end
        end
        exec.run(tarArgs, { log = opts.log, env = toolEnv, toolchain = false })
    end
    phase(opts, "info", string.format("extracted %s in %s",
          base, humanDuration(math.max(now() - started, 0))))
end

function M.git_clone(url, ref, dest, opts)
    opts = opts or {}
    if tostring(url or ""):sub(1, 1) == "-" then
        error("git_clone: invalid repository URL starting with '-': " .. tostring(url))
    end
    local safeUrl = exec.redact(url)
    fs.mkdirs(util.dirname(dest))
    local commit = opts.commit
    local submodules = opts.submodules
    proxy.assert_reachable("clone " .. safeUrl)
    phase(opts, "step", "cloning " .. safeUrl ..
          (commit and (" @" .. commit) or (ref and ref ~= "" and (" @" .. ref) or "")))
    local started = now()
    -- proxy.env() also carries GIT_CONFIG_COUNT/KEY_0/VALUE_0, which forces
    -- git's http.proxy without putting a credentialed URL on the command line.
    local env = proxy.env()
    if commit and commit ~= "" then
        if tostring(commit):sub(1, 1) == "-" then
            error("git_clone: invalid commit starting with '-': " .. tostring(commit))
        end
        fs.mkdirs(dest)
        exec.run({ "git", "init", dest }, { log = opts.log, env = env, toolchain = false })
        exec.run({ "git", "-C", dest, "remote", "add", "--", "origin", url },
                 { log = opts.log, env = env, toolchain = false })
        local rc = exec.run({ "git", "-C", dest, "fetch", "--depth", "1", "origin", commit },
                            { log = opts.log, env = env, check = false, toolchain = false })
        if rc ~= 0 then
            exec.run({ "git", "-C", dest, "fetch", "origin" }, { log = opts.log, env = env, toolchain = false })
            exec.run({ "git", "-C", dest, "checkout", commit }, { log = opts.log, env = env, toolchain = false })
        else
            exec.run({ "git", "-C", dest, "checkout", "FETCH_HEAD" }, { log = opts.log, env = env, toolchain = false })
        end
        if submodules == true or submodules == "recursive" then
            exec.run({ "git", "-C", dest, "submodule", "update", "--init", "--recursive" },
                     { log = opts.log, env = env, toolchain = false })
        end
    else
        local cmd = { "git", "clone", "--depth", "1" }
        if submodules == true or submodules == "recursive" then
            cmd[#cmd + 1] = "--recurse-submodules"
        end
        if ref and ref ~= "" then
            cmd[#cmd + 1] = "--branch"
            cmd[#cmd + 1] = ref
        end
        cmd[#cmd + 1] = "--"
        cmd[#cmd + 1] = url
        cmd[#cmd + 1] = dest
        exec.run(cmd, { log = opts.log, env = env, toolchain = false })
    end
    phase(opts, "info", string.format("cloned %s in %s", safeUrl,
          humanDuration(math.max(now() - started, 0))))
end

-- Apply project-supplied patch files cleanly (idempotent via marker).
function M.apply_patches(srcDir, patches, opts)
    opts = opts or {}
    if type(patches) ~= "table" or #patches == 0 then
        return
    end
    local marker = util.join(srcDir, ".gcpkg-patches-applied")
    local idParts = {}
    local resolvedPatches = {}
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
        idParts[#idParts + 1] = patchPath .. ":" .. tostring(M.sha256(patchPath) or "")
    end
    local id = table.concat(idParts, "\n")
    if fs.isfile(marker) and fs.read(marker) == id then
        return
    end
    local patchBin = tools.resolve("patch", opts.store_root)
    local patchEnv = tools.env(opts.store_root)
    for _, patchPath in ipairs(resolvedPatches) do
        phase(opts, "step", "applying patch " .. util.basename(patchPath))
        local rc = exec.run({ patchBin, "-p1", "--forward", "--batch", "-i", patchPath },
                            { cwd = srcDir, env = patchEnv, log = opts.log, check = false, toolchain = false })
        if rc ~= 0 then
            error("failed to apply patch " .. patchPath .. " in " .. srcDir)
        end
    end
    fs.write(marker, id)
end

-- prepare(source, srcDir, opts) -> srcDir, resolvedMeta
-- source can be declarative (url / git / dir) or a function for anything else.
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

    local resolvedMeta = {
        url = source.url,
        git = source.git,
        ref = source.ref or source.tag or source.branch,
        commit = source.commit,
        dir = source.dir,
        sha256 = source.sha256,
    }

    -- The marker records the exact source identity: a port may legitimately
    -- change its URL or checksum while keeping name/version (e.g. after a
    -- dead upstream tag). Without this check the old unpacked tree would be
    -- reused and the build would silently use the wrong sources.
    local marker = util.join(srcDir, ".gcpkg-source-ready")
    local identity = source.url or source.git or source.dir or "custom"
    if source.sha256 then
        identity = identity .. "|" .. source.sha256
    end
    if source.git and (source.ref or source.tag or source.branch) then
        identity = identity .. "|" .. tostring(source.ref or source.tag or source.branch)
    end
    if source.git and source.commit then
        identity = identity .. "|commit:" .. tostring(source.commit)
    end
    if source.submodules then
        identity = identity .. "|submodules:" .. tostring(source.submodules)
    end
    if type(source.extract_paths) == "table" and #source.extract_paths > 0 then
        identity = identity .. "|extract:" .. table.concat(source.extract_paths, ",")
    end
    if source.strip ~= nil then
        identity = identity .. "|strip:" .. tostring(source.strip)
    end
    if source.raw == true then
        identity = identity .. "|raw:true"
    end
    if source.dir and not source.git then
        -- A local/vendor directory: used as-is (no copy, no empty srcDir created).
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

    if source.git then
        local tmp = srcDir .. ".git-checkout"
        fs.rm(tmp)
        M.git_clone(source.git, source.ref or source.tag or source.branch, tmp, {
            log = opts.log,
            commit = source.commit,
            submodules = source.submodules,
        })
        -- move contents into the stable srcDir (strip the extra directory level)
        for _, entry in ipairs(fs.listdir(tmp) or {}) do
            local srcItem = util.join(tmp, entry)
            local dstItem = util.join(srcDir, entry)
            if not fs.rename(srcItem, dstItem) then
                exec.run({ "mv", srcItem, srcDir }, { log = opts.log, toolchain = false })
            end
        end
        fs.rm(tmp)
    elseif source.url then
        local name = util.basename(source.url):gsub("[?#].*$", "")
        -- Key the download cache by URL hash + basename: different repos with
        -- the same tag basename (e.g. boostorg/mp11 vs boostorg/describe) never
        -- collide, AND atomic sub-ports carved from the same upstream monorepo
        -- tarball (llvm-*, qt-*, opencv-*, ffmpeg-*, absl-*, etc.) download
        -- the archive once and share it instantaneously!
        local cacheDir = opts.cache_dir or util.join(util.dirname(util.dirname(srcDir)), "cache")
        local cache = util.join(cacheDir, "url-" .. fnv1a_hex(source.url) .. "-" .. name)
        M.download(source.url, cache, source.sha256, opts)
        if not resolvedMeta.sha256 then
            resolvedMeta.sha256 = M.sha256(cache)
        end
        local extractOpts = util.merge(opts, { extract_paths = source.extract_paths, raw = source.raw })
        M.extract(cache, srcDir, source.strip == nil and 1 or source.strip, extractOpts)
    else
        error("port.source needs url, git or dir")
    end
    fs.write(marker, identity)
    return srcDir, resolvedMeta
end

return M
