-- 7-Zip Archive Extractor Plugin (Boundaries #6, #57, #69, #71).
-- All static configuration (backing port ID, binary names, quotas, flags, priorities)
-- is externalized to `facts.yaml` (ZERO static values hardcoded in Lua!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function is_safe_relpath(p, maxDepth)
    local norm = tostring(p or ""):gsub("\\", "/")
    if norm == "" or norm:sub(1, 1) == "/" or norm:match("^%a:") then return false end
    if norm:find("[%z\1-\31]") then return false end
    local depth = 0
    for seg in norm:gmatch("[^/]+") do
        if seg == ".." then return false end
        depth = depth + 1
        if maxDepth and depth > maxDepth then return false end
    end
    return true
end

local function is_safe_link_target(entryPath, target)
    local t = tostring(target or ""):gsub("\\", "/")
    if t == "" or t:sub(1, 1) == "/" or t:match("^%a:") then return false end
    local depth = 0
    local normEntry = tostring(entryPath or ""):gsub("\\", "/"):gsub("/+$", "")
    local parent = normEntry:match("^(.+)/[^/]+$") or ""
    for seg in parent:gmatch("[^/]+") do
        if seg ~= "." and seg ~= "" then depth = depth + 1 end
    end
    for seg in t:gmatch("[^/]+") do
        if seg == ".." then
            depth = depth - 1
            if depth < 0 then return false end
        elseif seg ~= "." and seg ~= "" then
            depth = depth + 1
        end
    end
    return true
end

local function is_inside_root(candidate, rootNorm)
    local c = tostring(candidate or ""):gsub("\\", "/"):gsub("/+$", "")
    if c == rootNorm then return true end
    return c:sub(1, #rootNorm + 1) == rootNorm .. "/"
end

local function escape_lua_pat(s)
    return tostring(s or ""):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local factsPath = util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")
        local facts = yaml.parse(fs.read(factsPath) or "")
        if type(facts) ~= "table" or not facts.backing_port then
            error("E_PLUGIN_INVALID_FACTS: missing or invalid facts.yaml at " .. tostring(factsPath))
        end

        local dep = scope:dep(facts.backing_port)
        local stageSeq = 0
        local stagePrefix = tostring(facts.stage_dir_prefix)
        local stagePrefixPat = "^" .. escape_lua_pat(stagePrefix)
        local defaultMaxBytes = tonumber(facts.default_max_bytes)
        local defaultMaxFiles = tonumber(facts.default_max_files)
        local defaultMaxDepth = tonumber(facts.default_max_depth)
        local listSep = tostring(facts.list_separator)

        local function sevenz_bin()
            if dep and type(dep.bin_map) == "table" then
                for _, name in ipairs(facts.binary_names or {}) do
                    if dep.bin_map[name] then return dep.bin_map[name] end
                end
            end
            if dep and dep.prefix then
                for _, name in ipairs(facts.binary_candidates or {}) do
                    local cand = util.join(dep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: backing binary missing from installed " .. tostring(facts.backing_port))
        end

        local function pre_audit_archive(bin, archive, maxFiles, maxBytes, maxDepth)
            local cmd = { bin }
            for _, a in ipairs(facts.list_args or {}) do cmd[#cmd + 1] = tostring(a) end
            cmd[#cmd + 1] = archive
            local out, code = scope:capture(cmd, { clean_env = true })
            if code ~= 0 then
                error(tostring(facts.service_name) .. ": failed to inspect archive headers before extraction (exit " .. tostring(code) .. ")")
            end
            local inEntries = false
            local fileCount = 0
            local totalBytes = 0
            local curPath = ""
            for line in (tostring(out or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
                if line == listSep then
                    inEntries = true
                elseif inEntries then
                    local path = line:match("^Path = (.+)$")
                    if path and path ~= "" then
                        if not is_safe_relpath(path, maxDepth) then
                            error("E_SANDBOX_VIOLATION: 7zip extract blocked unsafe archive path '" .. path .. "'")
                        end
                        curPath = path
                        fileCount = fileCount + 1
                        if fileCount > maxFiles then
                            error("E_SANDBOX_VIOLATION: 7zip extract blocked: archive exceeds max_files quota (" .. tostring(maxFiles) .. ")")
                        end
                    else
                        local linkTgt = line:match("^Symbolic Link = (.+)$")
                            or line:match("^Hard Link = (.+)$")
                            or line:match("^Link = (.+)$")
                        if linkTgt and linkTgt ~= "" then
                            if not is_safe_link_target(curPath, linkTgt) then
                                error("E_SANDBOX_VIOLATION: 7zip extract blocked unsafe link '" .. curPath .. "' -> '" .. linkTgt .. "'")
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
                if not e.path:match(stagePrefixPat) then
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
            if type(strip) == "table" and opts == nil then
                opts = strip
                strip = opts.strip
            end
            opts = opts or {}
            local bin = sevenz_bin()
            local stripN = strip == nil and 1 or math.floor(tonumber(strip) or 0)
            local maxBytes = tonumber(opts.max_bytes) or defaultMaxBytes
            local maxFiles = tonumber(opts.max_files) or defaultMaxFiles
            local maxDepth = tonumber(opts.max_depth) or defaultMaxDepth
            pre_audit_archive(bin, archive, maxFiles, maxBytes, maxDepth)

            fs.mkdirs(dest)
            stageSeq = stageSeq + 1
            local nonce = tostring(os.time()) .. "-" .. tostring(stageSeq) .. "-" .. tostring(math.random(100000, 999999))
            local stageName = stagePrefix .. nonce
            local target = (stripN > 0) and util.join(dest, stageName) or dest
            if stripN > 0 then fs.rm(target); fs.mkdirs(target) end

            local args = { bin }
            for _, a in ipairs(facts.extract_args or {}) do args[#args + 1] = tostring(a) end
            args[#args + 1] = tostring(facts.output_dir_flag) .. target
            args[#args + 1] = "--"
            args[#args + 1] = archive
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

        local api = { name = facts.service_name, extract = extract, backing_port = facts.backing_port }
        local prio = facts.service_priorities or {}
        local skey = tostring(facts.service_key)
        local services = {}
        for cat, p in pairs(prio) do
            services[cat] = { [skey] = { name = skey, impl = api, priority = tonumber(p) } }
        end
        return {
            api = api,
            services = services,
        }
    end,
}
