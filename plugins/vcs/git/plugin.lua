-- Git VCS Plugin (Red Line 4, Boundaries #3, #71).
-- Strictly uses `<prefix>/bin/git` from declared `ports/git--git` (ZERO bare `"git"`!),
-- injects proxy via `GIT_CONFIG_*` (credentials never touch argv; honors `no_proxy` bypass),
-- restricts `protocol.file.allow` against CVE-2022-39253 submodule local-file exfiltration,
-- validates all URLs/refs/commits/subpaths, redacts credentials in error messages, and returns
-- checked-out commit SHAs from `clone_source` for provenance & `--frozen`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function is_local_url(url)
    local s = tostring(url or "")
    if s == "" then return false end
    if s:match("^file://") then return true end
    if s:match("^[%a][%w%+%.%-]*://") then return false end
    -- SCP-style `user@host:path` is remote, whereas Windows `C:\...` or POSIX `/...` or `./...` is local.
    if s:match("^[^/\\:]+@[^/\\:]+:") then return false end
    return true
end

local function is_hex_sha(s)
    return type(s) == "string" and #s >= 40 and s:match("^%x+$") ~= nil
end

local function validate_subpath(subpath)
    local p = tostring(subpath or ""):gsub("\\", "/"):gsub("^/+", ""):gsub("/+$", "")
    if p == "" then return nil end
    for _, seg in ipairs(util.split(p, "/")) do
        if seg == "" or seg == "." or seg == ".." then
            error("vcs/git: unsafe subpath '" .. tostring(subpath) .. "'")
        end
    end
    return p
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local gitDep = scope:dep("ports/git--git")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function redact_url(u)
            if type(proxy.redact) == "function" then
                return proxy.redact(tostring(u or ""))
            end
            return tostring(u or "")
        end

        local function validate_url(url)
            local s = tostring(url or "")
            if s == "" or s:sub(1, 1) == "-" or s:match("[%c]") then
                error("vcs/git: invalid repository URL: " .. redact_url(s))
            end
            return s
        end

        local function validate_ref(ref, label)
            local s = tostring(ref or "")
            if s == "" or s:sub(1, 1) == "-" or s:match("[%s%c]") then
                error("vcs/git: invalid " .. tostring(label or "ref") .. ": " .. s)
            end
            return s
        end

        local function git_bin()
            if gitDep and type(gitDep.bin_map) == "table" and gitDep.bin_map.git then
                return gitDep.bin_map.git
            end
            local searchDirs = {}
            if gitDep and gitDep.prefix then
                searchDirs[#searchDirs + 1] = util.join(gitDep.prefix, "bin")
            end
            if gitDep and type(gitDep.binaries) == "table" then
                for _, d in ipairs(gitDep.binaries) do
                    if type(d) == "string" and d ~= "" then
                        searchDirs[#searchDirs + 1] = d
                    end
                end
            end
            for _, dir in ipairs(searchDirs) do
                for _, name in ipairs({ "git", "git.exe", "git.cmd" }) do
                    local cand = util.join(dir, name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: git executable missing from installed ports/git--git")
        end

        local function git_proxy_env(p, targetUrl)
            local v = ""
            if p and not p.disabled and p.url then
                local bypassed = targetUrl and type(proxy.bypass) == "function"
                    and proxy.bypass(targetUrl, p.no_proxy) or false
                if not bypassed then
                    v = p.url
                end
            end
            return {
                GIT_CONFIG_COUNT = "1",
                GIT_CONFIG_KEY_0 = "http.proxy",
                GIT_CONFIG_VALUE_0 = v,
            }
        end

        local function base_env(extra, targetUrl)
            local p = proxy.active()
            local e = util.merge(proxy.env(nil, scope), git_proxy_env(p, targetUrl), {
                GIT_TERMINAL_PROMPT = "0",
                GIT_CONFIG_NOSYSTEM = "1",
            })
            -- Source-built relocatable Git needs GIT_EXEC_PATH pointing to its libexec/git-core
            -- so `git-remote-http` / `git-remote-https` are always found under `clean_env = true`.
            if gitDep and gitDep.prefix then
                local execDir = util.join(gitDep.prefix, "libexec", "git-core")
                if fs.isdir(execDir) then
                    e.GIT_EXEC_PATH = execDir
                end
            end
            if type(extra) == "table" then
                for k, v in pairs(extra) do e[k] = v end
            end
            return e
        end

        -- Enforce CVE-2022-39253 submodule protocol isolation:
        --   - Never enable `protocol.file.allow=always` globally!
        --   - Remote `clone_source` enforces `protocol.file.allow=never` so untrusted `.gitmodules`
        --     cannot exfiltrate local filesystem paths via `file://` submodules.
        --   - Explicit local repo operations pass `allow_file_protocol = true`.
        local function git_argv(args, opts)
            local policy = "user"
            if opts and opts.allow_file_protocol == true then
                policy = "always"
            elseif opts and opts.forbid_file_protocol == true then
                policy = "never"
            end
            local cmd = { git_bin(), "-c", "protocol.file.allow=" .. policy }
            for _, a in ipairs(args or {}) do cmd[#cmd + 1] = tostring(a) end
            return cmd
        end

        local function capture(repo, args, opts)
            opts = opts or {}
            local out, code = scope:capture(git_argv(args, opts), {
                cwd = repo, env = base_env(opts.env, opts.target_url), clean_env = true,
            })
            return (out or ""):gsub("%s+$", ""), code or 1
        end

        local function run(repo, args, opts)
            opts = opts or {}
            return scope:exec(git_argv(args, opts), {
                cwd = repo, env = base_env(opts.env, opts.target_url),
                log = opts.log, quiet = opts.quiet, check = opts.check, clean_env = true,
            })
        end

        local function is_repo(repo)
            return fs.isdir(util.join(repo, ".git")) or fs.isfile(util.join(repo, ".git"))
        end

        local function remote(repo)
            local out, code = capture(repo, { "remote", "get-url", "origin" })
            if code ~= 0 or out == "" then return nil end
            return out
        end

        local function rev_parse(repo, rev)
            local revStr = validate_ref(rev, "revision")
            local out, code = capture(repo, { "rev-parse", "--verify", revStr .. "^{commit}" })
            if code ~= 0 then return nil end
            return out:match("^([0-9a-fA-F]+)")
        end

        local function head(repo) return rev_parse(repo, "HEAD") end

        local function branch(repo)
            local out, code = capture(repo, { "rev-parse", "--abbrev-ref", "HEAD" })
            return code == 0 and out or "unknown"
        end

        local function dirty(repo)
            local out, code = capture(repo, {
                "status", "--porcelain", "--untracked-files=no", "--ignore-submodules=all",
            })
            if code ~= 0 then return true end
            return out ~= ""
        end

        local function clone_source(url, ref, dest, opts)
            opts = opts or {}
            local safeUrl = validate_url(url)
            local isLocal = is_local_url(safeUrl)
            if opts.offline and not isLocal then
                error("E_OFFLINE_CACHE_MISS: cannot clone remote git repo under --offline: " .. redact_url(safeUrl))
            end
            local subpath = opts.subpath and validate_subpath(opts.subpath) or nil
            local cloneDest = subpath and (dest .. ".__gcpkg_subpath_stage") or dest
            if subpath then
                fs.rm(cloneDest)
            end
            fs.mkdirs(util.dirname(cloneDest))

            local commit = opts.commit
            local submodules = opts.submodules
            local protoOpts = {
                allow_file_protocol = (opts.allow_file_protocol == true) or isLocal,
                forbid_file_protocol = not isLocal and opts.allow_file_protocol ~= true,
            }
            local e = base_env(opts.env, safeUrl)

            if commit and commit ~= "" then
                local safeCommit = validate_ref(commit, "commit")
                fs.mkdirs(cloneDest)
                scope:exec(git_argv({ "init", cloneDest }, protoOpts), { log = opts.log, env = e, clean_env = true })
                scope:exec(git_argv({ "-C", cloneDest, "remote", "add", "--", "origin", safeUrl }, protoOpts),
                           { log = opts.log, env = e, clean_env = true })
                local rc = scope:exec(git_argv({ "-C", cloneDest, "fetch", "--depth", "1", "origin", safeCommit }, protoOpts),
                                      { log = opts.log, env = e, check = false, clean_env = true })
                if rc ~= 0 then
                    scope:exec(git_argv({ "-C", cloneDest, "fetch", "origin" }, protoOpts),
                               { log = opts.log, env = e, clean_env = true })
                    scope:exec(git_argv({ "-C", cloneDest, "checkout", "--detach", safeCommit }, protoOpts),
                               { log = opts.log, env = e, clean_env = true })
                else
                    scope:exec(git_argv({ "-C", cloneDest, "checkout", "--detach", "FETCH_HEAD" }, protoOpts),
                               { log = opts.log, env = e, clean_env = true })
                end
                if submodules == true or submodules == "recursive" then
                    scope:exec(git_argv({ "-C", cloneDest, "submodule", "update", "--init", "--recursive" }, protoOpts),
                               { log = opts.log, env = e, clean_env = true })
                end
            else
                local cmdArgs = { "clone", "--depth", "1" }
                if submodules == true or submodules == "recursive" then
                    cmdArgs[#cmdArgs + 1] = "--recurse-submodules"
                end
                if ref and ref ~= "" then
                    cmdArgs[#cmdArgs + 1] = "--branch"
                    cmdArgs[#cmdArgs + 1] = validate_ref(ref, "branch/tag ref")
                end
                cmdArgs[#cmdArgs + 1] = "--"
                cmdArgs[#cmdArgs + 1] = safeUrl
                cmdArgs[#cmdArgs + 1] = cloneDest
                scope:exec(git_argv(cmdArgs, protoOpts), { log = opts.log, env = e, clean_env = true })
            end

            local checkedOutSha = head(cloneDest)
            if subpath then
                local subSrc = util.join(cloneDest, subpath)
                if not fs.isdir(subSrc) then
                    fs.rm(cloneDest)
                    error("vcs/git: subpath '" .. subpath .. "' does not exist in " .. redact_url(safeUrl))
                end
                fs.rm(dest)
                fs.mkdirs(util.dirname(dest))
                if type(fs.rename) == "function" then
                    local ok = pcall(fs.rename, subSrc, dest)
                    if not ok then
                        fs.copy_tree(subSrc, dest)
                    end
                else
                    fs.copy_tree(subSrc, dest)
                end
                fs.rm(cloneDest)
            end
            return {
                commit = checkedOutSha,
                url = redact_url(safeUrl),
                ref = ref,
                subpath = subpath,
            }
        end

        local function clone(url, dest, opts)
            opts = opts or {}
            if is_repo(dest) then return false end
            local safeUrl = validate_url(url)
            local isLocal = is_local_url(safeUrl)
            if opts.offline and not isLocal then
                error("E_OFFLINE_CACHE_MISS: cannot clone remote git repo under --offline: " .. redact_url(safeUrl))
            end
            fs.mkdirs(util.dirname(dest))
            local cmd = { "clone" }
            if opts.quiet then cmd[#cmd + 1] = "--quiet" end
            cmd[#cmd + 1] = "--"
            cmd[#cmd + 1] = safeUrl
            cmd[#cmd + 1] = dest
            return run(util.dirname(dest), cmd, util.merge(opts, {
                target_url = safeUrl,
                allow_file_protocol = (opts.allow_file_protocol == true) or isLocal,
                forbid_file_protocol = not isLocal and opts.allow_file_protocol ~= true,
            }))
        end

        local function fetch(repo, opts)
            opts = opts or {}
            local rurl = remote(repo)
            if not rurl then return false end
            local isLocal = is_local_url(rurl)
            if opts.offline and not isLocal then
                error("E_OFFLINE_CACHE_MISS: cannot fetch remote git repo under --offline: " .. redact_url(rurl))
            end
            local runOpts = util.merge(opts, {
                target_url = rurl,
                allow_file_protocol = (opts.allow_file_protocol == true) or isLocal,
                forbid_file_protocol = not isLocal and opts.allow_file_protocol ~= true,
            })
            local code = run(repo, { "fetch", "--tags", "--prune", "origin" }, runOpts)
            if opts.ref and opts.ref ~= "" then
                run(repo, { "fetch", "origin", validate_ref(opts.ref, "ref") }, util.merge(runOpts, { check = false }))
            end
            if opts.sha and opts.sha ~= "" then
                run(repo, { "fetch", "origin", validate_ref(opts.sha, "sha") }, util.merge(runOpts, { check = false }))
            end
            return code
        end

        local function checkout(repo, rev, opts)
            opts = opts or {}
            if dirty(repo) and not opts.force then
                error("repository has local tracked changes: " .. repo .. " (commit or pass --force)")
            end
            local revStr = validate_ref(rev, "revision")
            local cmd = { "checkout" }
            if opts.force then cmd[#cmd + 1] = "--force" end
            cmd[#cmd + 1] = "--detach"
            cmd[#cmd + 1] = revStr
            return run(repo, cmd, opts)
        end

        local function resolve_latest(repo, ref)
            local cands = {}
            if ref and ref ~= "" then
                local safeRef = validate_ref(ref, "ref")
                for _, pfx in ipairs(facts.ref_prefixes or { "origin/", "refs/tags/", "" }) do
                    cands[#cands + 1] = tostring(pfx) .. safeRef
                end
            end
            for _, fb in ipairs(facts.fallback_refs or { "origin/HEAD", "FETCH_HEAD", "HEAD" }) do
                cands[#cands + 1] = fb
            end
            for _, c in ipairs(cands) do
                local sha = rev_parse(repo, c)
                if sha then return sha end
            end
            return nil
        end

        local function fetch_and_reset(repo, rev, opts)
            opts = opts or {}
            if dirty(repo) and not opts.force then
                error("repository has local tracked changes: " .. repo .. " (commit or pass --force)")
            end
            local fetchOpts = {
                offline = opts.offline,
                log = opts.log,
                quiet = opts.quiet,
                env = opts.env,
                ref = (rev and rev ~= "" and not is_hex_sha(rev)) and rev or nil,
                sha = is_hex_sha(rev) and rev or nil,
            }
            fetch(repo, fetchOpts)
            local target = resolve_latest(repo, rev)
            if not target then
                error("vcs/git: failed to resolve revision '" .. tostring(rev or "HEAD") .. "' in " .. tostring(repo))
            end
            checkout(repo, target, opts)
            return target
        end

        local function submodule_pins(repo)
            local out, code = capture(repo, { "submodule", "status", "--recursive" })
            local pins = {}
            if code ~= 0 then return pins end
            for _, line in ipairs(util.lines(out)) do
                local mark, sha, path = line:match("^%s*([%-+ U])([0-9a-fA-F]+)%s+([^%s]+)")
                if sha and path then
                    pins[#pins + 1] = {
                        path = path,
                        commit = sha,
                        initialized = mark ~= "-",
                        status = (mark == " " and "clean" or mark),
                    }
                end
            end
            table.sort(pins, function(a, b) return a.path < b.path end)
            return pins
        end

        local function submodule_update(repo, mode, opts)
            opts = opts or {}
            local rurl = remote(repo)
            local isLocal = rurl and is_local_url(rurl) or false
            local subOpts = util.merge(opts, {
                target_url = rurl,
                allow_file_protocol = (opts.allow_file_protocol == true) or isLocal,
                forbid_file_protocol = not isLocal and opts.allow_file_protocol ~= true,
            })
            run(repo, { "submodule", "sync", "--recursive" }, subOpts)
            local cmd = { "submodule", "update", "--init" }
            if mode == "recursive" or mode == "shallow" then cmd[#cmd + 1] = "--recursive" end
            if mode == "shallow" then cmd[#cmd + 1] = "--depth"; cmd[#cmd + 1] = "1" end
            if opts.force then cmd[#cmd + 1] = "--force" end
            return run(repo, cmd, subOpts)
        end

        local function status(repo)
            local ok = is_repo(repo)
            return {
                path = repo,
                repo = ok,
                head = ok and head(repo) or "untracked",
                branch = ok and branch(repo) or "-",
                dirty = ok and dirty(repo) or false,
                remote = ok and remote(repo) or nil,
                submodules = ok and submodule_pins(repo) or {},
            }
        end

        local api = {
            name = "git",
            git_bin = git_bin,
            capture = capture,
            run = run,
            is_repo = is_repo,
            remote = remote,
            rev_parse = rev_parse,
            head = head,
            branch = branch,
            dirty = dirty,
            clone = clone,
            clone_source = clone_source,
            fetch = fetch,
            fetch_and_reset = fetch_and_reset,
            checkout = checkout,
            resolve_latest = resolve_latest,
            submodule_pins = submodule_pins,
            submodule_update = submodule_update,
            status = status,
        }
        return {
            api = api,
            hooks = { proxy_env = { fn = git_proxy_env, priority = 20 } },
            services = { vcs = { git = { name = "git", impl = api, priority = 10 } } },
        }
    end,
}
