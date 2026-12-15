-- GNU tar Container Plugin (Red Line 4, Boundaries #6, #57, #69, #71).
-- Strictly resolves `tar` from declared `ports/tar--gnu` (ZERO implicit host fallback!).
-- Security & determinism invariants:
--   - Pre-audits archive paths via `tar -tf` to block path traversal (`..`, absolute paths,
--     Windows drive letters) and enforce `max_files` zip-bomb quota BEFORE extraction.
--   - Post-audits extracted tree via `walk_tree`: blocks absolute/escaping symlinks, enforces
--     `max_bytes`, and normalizes POSIX regular file permissions (`0755` / `0644`).
--   - Produces deterministic tarballs in `create()` when GNU tar is active.
local util = require("gcpkg.util")

local DEFAULT_MAX_BYTES = 4 * 1024 * 1024 * 1024 -- 4 GiB
local DEFAULT_MAX_FILES = 200000

local function is_safe_relpath(p)
    local norm = tostring(p or ""):gsub("\\", "/")
    norm = norm:gsub("^%./", "")
    if norm == "" or norm == "." then return true end
    if norm:sub(1, 1) == "/" or norm:match("^%a:") then return false end
    for seg in norm:gmatch("[^/]+") do
        if seg == ".." then return false end
    end
    return true
end

local function is_inside_root(candidate, rootNorm)
    local c = tostring(candidate or ""):gsub("\\", "/"):gsub("/+$", "")
    if c == rootNorm then return true end
    return c:sub(1, #rootNorm + 1) == rootNorm .. "/"
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local tarDep = scope:dep("ports/tar--gnu")

        local function tar_bin()
            if tarDep and type(tarDep.bin_map) == "table" and tarDep.bin_map.tar then
                return tarDep.bin_map.tar
            end
            if tarDep and tarDep.prefix then
                for _, name in ipairs({ "tar", "gtar", "tar.exe" }) do
                    local cand = util.join(tarDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: tar executable missing from installed ports/tar--gnu")
        end

        local gnuCache = {}
        local function is_gnu_tar(bin)
            if gnuCache[bin] ~= nil then return gnuCache[bin] end
            local out, code = scope:capture({ bin, "--version" }, { clean_env = true })
            local res = (code == 0 and tostring(out or ""):find("GNU tar", 1, true) ~= nil)
            gnuCache[bin] = res
            return res
        end

        local function tar_exec_env()
            local dirs = {}
            local seen = {}
            local function add_dir(d)
                if d and d ~= "" and not seen[d] then
                    seen[d] = true
                    dirs[#dirs + 1] = d
                end
            end
            if tarDep and tarDep.prefix then add_dir(util.join(tarDep.prefix, "bin")) end
            local scopePath = scope:path_env()
            if scopePath and scopePath ~= "" then
                for _, d in ipairs(util.split_path_list(scopePath)) do add_dir(d) end
            end
            if #dirs == 0 then return nil end
            return { PATH = table.concat(dirs, util.path_sep()) }
        end

        local function pre_audit_archive(bin, archive, envTbl, maxFiles)
            local out, code, errOut = scope:capture({ bin, "-tf", archive }, { clean_env = true, env = envTbl })
            if code ~= 0 then
                error("gnu-tar: failed to inspect archive headers before extraction (exit "
                      .. tostring(code) .. "): " .. tostring(errOut or out or ""))
            end
            local count = 0
            for line in (tostring(out or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
                if line ~= "" then
                    if not is_safe_relpath(line) then
                        error("E_SANDBOX_VIOLATION: gnu-tar blocked unsafe archive path '" .. line .. "'")
                    end
                    count = count + 1
                    if count > maxFiles then
                        error("E_SANDBOX_VIOLATION: gnu-tar blocked archive exceeding max_files quota ("
                              .. tostring(maxFiles) .. ")")
                    end
                end
            end
        end

        local function post_audit_and_normalize(dest, maxFiles, maxBytes)
            local rootReal = (fs.realpath(dest) or dest):gsub("\\", "/"):gsub("/+$", "")
            local entries = fs.walk_tree(dest) or {}
            local count, bytes = 0, 0
            local isPosix = (util.path_sep() == ":")
            local chmodEffective = isPosix
            local chmodProbed = false
            for _, e in ipairs(entries) do
                count = count + 1
                if count > maxFiles then
                    error("E_SANDBOX_VIOLATION: gnu-tar extracted tree exceeds max_files quota")
                end
                if e.type == "symlink" then
                    local full = util.join(dest, e.path)
                    local tgt = e.target or fs.readlink(full) or ""
                    if tgt:sub(1, 1) == "/" or tgt:match("^%a:") then
                        error("E_SANDBOX_VIOLATION: gnu-tar symlink uses absolute target '"
                              .. tgt .. "' at '" .. e.path .. "'")
                    end
                    local resolved = fs.realpath(full)
                    if resolved and not is_inside_root(resolved, rootReal) then
                        error("E_SANDBOX_VIOLATION: gnu-tar symlink escapes dest root: '"
                              .. e.path .. "' -> '" .. tgt .. "'")
                    end
                elseif e.type == "file" then
                    bytes = bytes + (tonumber(e.size) or 0)
                    if bytes > maxBytes then
                        error("E_SANDBOX_VIOLATION: gnu-tar extracted tree exceeds max_bytes quota")
                    end
                    if chmodEffective then
                        local full = util.join(dest, e.path)
                        local execBit = (e.executable ~= nil) and (e.executable == true) or fs.is_executable(full)
                        local wantMode = execBit and 493 or 420 -- 0755 or 0644
                        pcall(fs.chmod, full, wantMode)
                        if not chmodProbed then
                            chmodProbed = true
                            local okSt, st = pcall(fs.lstat, full)
                            if okSt and type(st) == "table" and tonumber(st.mode)
                               and ((tonumber(st.mode) & 511) ~= wantMode) then
                                -- Filesystem mount ignores POSIX mode bits (e.g. DrvFs/NTFS/FAT): skip no-op chmods.
                                chmodEffective = false
                            end
                        end
                    end
                end
            end
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            local bin = tar_bin()
            local envTbl = tar_exec_env()
            local maxBytes = tonumber(opts.max_bytes) or DEFAULT_MAX_BYTES
            local maxFiles = tonumber(opts.max_files) or DEFAULT_MAX_FILES
            pre_audit_archive(bin, archive, envTbl, maxFiles)

            fs.mkdirs(dest)
            local gnu = is_gnu_tar(bin)
            local stripN = (strip == nil) and 1 or math.floor(tonumber(strip) or 0)
            local args = {
                bin, "-xf", archive, "-C", dest,
                "--strip-components=" .. tostring(stripN),
                "-m", "--no-same-owner",
            }
            if gnu then
                args[#args + 1] = "--warning=no-unknown-keyword"
            end
            if type(opts.extract_paths) == "table" and #opts.extract_paths > 0 then
                if gnu then args[#args + 1] = "--wildcards" end
                for _, pat in ipairs(opts.extract_paths) do
                    local s = tostring(pat):gsub("%*%*", "*")
                    if stripN >= 1 and not util.startswith(s, "*") and not util.startswith(s, "/") then
                        s = "*/" .. s
                    end
                    args[#args + 1] = s
                end
            end
            scope:exec(args, { log = opts.log, clean_env = true, env = envTbl })
            post_audit_and_normalize(dest, maxFiles, maxBytes)
            return true
        end

        local function create(srcDir, entries, outTar, opts)
            opts = opts or {}
            local bin = tar_bin()
            local envTbl = tar_exec_env()
            fs.mkdirs(util.dirname(outTar))
            local args = { bin, "-cf", outTar }
            if opts.deterministic ~= false and is_gnu_tar(bin) then
                args[#args + 1] = "--sort=name"
                args[#args + 1] = "--mtime=@0"
                args[#args + 1] = "--owner=0"
                args[#args + 1] = "--group=0"
                args[#args + 1] = "--numeric-owner"
            end
            args[#args + 1] = "-C"
            args[#args + 1] = srcDir
            for _, rel in ipairs(entries or { "." }) do
                args[#args + 1] = tostring(rel)
            end
            scope:exec(args, { log = opts.log, clean_env = true, env = envTbl })
            return outTar
        end

        local api = {
            name = "gnu-tar",
            tar_bin = tar_bin,
            extract = extract,
            create = create,
        }
        return {
            api = api,
            services = {
                container_tar = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                extractor = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                compress_gz = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                compress_bz2 = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                compress_xz = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                compress_zstd = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
            },
        }
    end,
}
