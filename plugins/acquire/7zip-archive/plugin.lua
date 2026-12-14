-- 7-Zip Archive Extractor Plugin (Boundaries #6, #57, #69, #71).
-- Strictly invokes `7zz`/`7z` from declared `ports/7zip--ip7zip` (ZERO host fallback!).
-- Security invariants:
--   - Pre-audits archive via `7z l -slt` to reject path traversal (`..`, absolute paths,
--     Windows drive letters) and enforce `max_files` & `max_bytes` zip-bomb quotas BEFORE extraction.
--   - Staging directory lives strictly INSIDE `dest` (`.gcpkg-7z-stage-...`) so it NEVER
--     escapes sandbox `write_roots`!
--   - Preserves symlinks safely during component stripping and post-audits `dest` against symlink escapes.
local util = require("gcpkg.util")

local DEFAULT_MAX_BYTES = 4 * 1024 * 1024 * 1024 -- 4 GiB
local DEFAULT_MAX_FILES = 200000

local function is_safe_relpath(p)
    local norm = tostring(p or ""):gsub("\\", "/")
    if norm == "" or norm:sub(1, 1) == "/" or norm:match("^%a:") then return false end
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
        local dep = scope:dep("ports/7zip--ip7zip")
        local stageSeq = 0

        local function sevenz_bin()
            if dep and type(dep.bin_map) == "table" then
                if dep.bin_map["7zz"] then return dep.bin_map["7zz"] end
                if dep.bin_map["7z"] then return dep.bin_map["7z"] end
                if dep.bin_map["7za"] then return dep.bin_map["7za"] end
            end
            if dep and dep.prefix then
                for _, name in ipairs({ "7zz", "7z", "7za", "7zz.exe", "7z.exe", "7za.exe", "7zz.cmd", "7z.cmd" }) do
                    local cand = util.join(dep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: 7zz/7z missing from installed ports/7zip--ip7zip")
        end

        local function pre_audit_archive(bin, archive, maxFiles, maxBytes)
            local out, code = scope:capture({ bin, "l", "-slt", "-bd", "--", archive }, { clean_env = true })
            if code ~= 0 then
                error("7zip-archive: failed to inspect archive headers before extraction (exit " .. tostring(code) .. ")")
            end
            local inEntries = false
            local fileCount = 0
            local totalBytes = 0
            for line in (tostring(out or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
                if line == "----------" then
                    inEntries = true
                elseif inEntries then
                    local path = line:match("^Path = (.+)$")
                    if path and path ~= "" then
                        if not is_safe_relpath(path) then
                            error("E_SANDBOX_VIOLATION: 7zip extract blocked unsafe archive path '" .. path .. "'")
                        end
                        fileCount = fileCount + 1
                        if fileCount > maxFiles then
                            error("E_SANDBOX_VIOLATION: 7zip extract blocked: archive exceeds max_files quota (" .. tostring(maxFiles) .. ")")
                        end
                    else
                        local sz = line:match("^Size = (%d+)$")
                        if sz then
                            totalBytes = totalBytes + (tonumber(sz) or 0)
                            if totalBytes > maxBytes then
                                error("E_SANDBOX_VIOLATION: 7zip extract blocked: archive exceeds max_bytes quota (" .. tostring(maxBytes) .. ")")
                            end
                        end
                    end
                end
            end
        end

        local function move_tree(src, dst)
            if fs.rename(src, dst) then return end
            if fs.is_symlink(src) then
                local tgt = fs.readlink(src)
                if tgt then fs.symlink(tgt, dst) end
                fs.rm(src)
            elseif fs.isdir(src) then
                fs.mkdirs(dst)
                for _, e in ipairs(fs.listdir(src) or {}) do
                    move_tree(util.join(src, e), util.join(dst, e))
                end
                fs.rm(src)
            else
                fs.copy(src, dst)
                fs.rm(src)
            end
        end

        local function post_audit_tree(dest, maxFiles, maxBytes)
            local rootReal = (fs.realpath(dest) or dest):gsub("\\", "/"):gsub("/+$", "")
            local entries = fs.walk_tree(dest) or {}
            local count, bytes = 0, 0
            for _, e in ipairs(entries) do
                if not e.path:match("^%.gcpkg%-7z%-stage%-") then
                    count = count + 1
                    if count > maxFiles then
                        error("E_SANDBOX_VIOLATION: extracted tree exceeds max_files quota")
                    end
                    local full = util.join(dest, e.path)
                    if e.type == "symlink" then
                        local tgt = e.target or fs.readlink(full) or ""
                        if tgt:sub(1, 1) == "/" or tgt:match("^%a:") then
                            error("E_SANDBOX_VIOLATION: 7zip symlink uses absolute target '" .. tgt .. "' at '" .. e.path .. "'")
                        end
                        local resolved = fs.realpath(full)
                        if resolved and not is_inside_root(resolved, rootReal) then
                            error("E_SANDBOX_VIOLATION: 7zip symlink escapes dest root: '" .. e.path .. "' -> '" .. tgt .. "'")
                        end
                    elseif e.type == "file" then
                        bytes = bytes + (tonumber(e.size) or fs.size(full) or 0)
                        if bytes > maxBytes then
                            error("E_SANDBOX_VIOLATION: extracted tree exceeds max_bytes quota")
                        end
                    end
                end
            end
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            local bin = sevenz_bin()
            local stripN = strip == nil and 1 or math.floor(tonumber(strip) or 0)
            local maxBytes = tonumber(opts.max_bytes) or DEFAULT_MAX_BYTES
            local maxFiles = tonumber(opts.max_files) or DEFAULT_MAX_FILES
            pre_audit_archive(bin, archive, maxFiles, maxBytes)

            fs.mkdirs(dest)
            stageSeq = stageSeq + 1
            local nonce = tostring(os.time()) .. "-" .. tostring(stageSeq) .. "-" .. tostring(math.random(100000, 999999))
            -- Keep staging strictly INSIDE `dest` so it NEVER violates sandbox `write_roots`!
            local stageName = ".gcpkg-7z-stage-" .. nonce
            local target = (stripN > 0) and util.join(dest, stageName) or dest
            if stripN > 0 then fs.rm(target); fs.mkdirs(target) end

            local args = { bin, "x", "-y", "-bd", "-o" .. target, "--", archive }
            for _, pat in ipairs(opts.extract_paths or {}) do
                args[#args + 1] = tostring(pat)
            end
            local okRun, runErr = pcall(function()
                scope:exec(args, { log = opts.log, clean_env = true })
                if stripN > 0 then
                    local function collect_stripped(dir, depth)
                        local entries = fs.listdir(dir) or {}
                        for _, e in ipairs(entries) do
                            local p = util.join(dir, e)
                            if depth < stripN then
                                if fs.isdir(p) and not fs.is_symlink(p) then
                                    collect_stripped(p, depth + 1)
                                end
                            else
                                move_tree(p, util.join(dest, e))
                            end
                        end
                    end
                    collect_stripped(target, 0)
                end
                post_audit_tree(dest, maxFiles, maxBytes)
            end)
            if stripN > 0 then pcall(fs.rm, target) end
            if not okRun then error(runErr, 0) end
            return true
        end

        local api = { name = "7zip-archive", extract = extract }
        return {
            api = api,
            services = {
                container_7z = { ["7zip"] = { name = "7zip", impl = api, priority = 20 } },
                container_zip = { ["7zip"] = { name = "7zip", impl = api, priority = 20 } },
                extractor = { ["7zip"] = { name = "7zip", impl = api, priority = 30 } },
            },
        }
    end,
}
