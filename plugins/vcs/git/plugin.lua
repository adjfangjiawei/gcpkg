-- Git VCS Plugin (Red Line 4, Boundaries #3, #71).
-- Strictly uses `<prefix>/bin/git` from declared `ports/git--git` (ZERO bare `"git"`!),
-- injects proxy via `GIT_CONFIG_*` (credentials never touch argv), and supports
-- shallow commit fetch, submodules, rev_parse, dirty checks, and workspace commits.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local gitDep = scope:dep("ports/git--git")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function git_bin()
            if gitDep and type(gitDep.bin_map) == "table" and gitDep.bin_map.git then
                return gitDep.bin_map.git
            end
            if gitDep and gitDep.prefix then
                for _, name in ipairs({ "git", "git.exe" }) do
                    local cand = util.join(gitDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: git executable missing from installed ports/git--git")
        end

        local function git_proxy_env(p)
            local v = (p and not p.disabled and p.url) and p.url or ""
            return {
                GIT_CONFIG_COUNT = "1",
                GIT_CONFIG_KEY_0 = "http.proxy",
                GIT_CONFIG_VALUE_0 = v,
            }
        end

        local function base_env(extra)
            local p = proxy.active()
            local e = util.merge(proxy.env(nil, scope), git_proxy_env(p), {
                GIT_TERMINAL_PROMPT = "0",
            })
            if type(extra) == "table" then
                for k, v in pairs(extra) do e[k] = v end
            end
            return e
        end

        local function git_argv(args)
            local cmd = { git_bin(), "-c", "protocol.file.allow=always" }
            for _, a in ipairs(args or {}) do cmd[#cmd + 1] = tostring(a) end
            return cmd
        end

        local function capture(repo, args, opts)
            opts = opts or {}
            local out, code = scope:capture(git_argv(args), {
                cwd = repo, env = base_env(opts.env), clean_env = true,
            })
            return (out or ""):gsub("%s+$", ""), code or 1
        end

        local function run(repo, args, opts)
            opts = opts or {}
            return scope:exec(git_argv(args), {
                cwd = repo, env = base_env(opts.env),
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
            local out, code = capture(repo, { "rev-parse", "--verify", tostring(rev) .. "^{commit}" })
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
            if tostring(url or ""):sub(1, 1) == "-" then
                error("vcs/git: invalid repository URL starting with '-': " .. tostring(url))
            end
            fs.mkdirs(util.dirname(dest))
            local commit = opts.commit
            local submodules = opts.submodules
            local e = base_env(opts.env)
            local bin = git_bin()
            if commit and commit ~= "" then
                if tostring(commit):sub(1, 1) == "-" then
                    error("vcs/git: invalid commit starting with '-': " .. tostring(commit))
                end
                fs.mkdirs(dest)
                scope:exec({ bin, "init", dest }, { log = opts.log, env = e, clean_env = true })
                scope:exec({ bin, "-C", dest, "remote", "add", "--", "origin", url },
                           { log = opts.log, env = e, clean_env = true })
                local rc = scope:exec({ bin, "-C", dest, "fetch", "--depth", "1", "origin", commit },
                                      { log = opts.log, env = e, check = false, clean_env = true })
                if rc ~= 0 then
                    scope:exec({ bin, "-C", dest, "fetch", "origin" }, { log = opts.log, env = e, clean_env = true })
                    scope:exec({ bin, "-C", dest, "checkout", commit }, { log = opts.log, env = e, clean_env = true })
                else
                    scope:exec({ bin, "-C", dest, "checkout", "FETCH_HEAD" }, { log = opts.log, env = e, clean_env = true })
                end
                if submodules == true or submodules == "recursive" then
                    scope:exec({ bin, "-C", dest, "submodule", "update", "--init", "--recursive" },
                               { log = opts.log, env = e, clean_env = true })
                end
            else
                local cmd = { bin, "clone", "--depth", "1" }
                if submodules == true or submodules == "recursive" then
                    cmd[#cmd + 1] = "--recurse-submodules"
                end
                if ref and ref ~= "" then
                    cmd[#cmd + 1] = "--branch"
                    cmd[#cmd + 1] = tostring(ref)
                end
                cmd[#cmd + 1] = "--"
                cmd[#cmd + 1] = tostring(url)
                cmd[#cmd + 1] = dest
                scope:exec(cmd, { log = opts.log, env = e, clean_env = true })
            end
        end

        local function clone(url, dest, opts)
            opts = opts or {}
            if is_repo(dest) then return false end
            if tostring(url or ""):sub(1, 1) == "-" then
                error("vcs/git: invalid URL starting with '-': " .. tostring(url))
            end
            fs.mkdirs(util.dirname(dest))
            local cmd = { "clone" }
            if opts.quiet then cmd[#cmd + 1] = "--quiet" end
            cmd[#cmd + 1] = "--"
            cmd[#cmd + 1] = tostring(url)
            cmd[#cmd + 1] = dest
            return run(util.dirname(dest), cmd, opts)
        end

        local function fetch(repo, opts)
            opts = opts or {}
            if not remote(repo) then return false end
            local code = run(repo, { "fetch", "--tags", "--prune", "origin" }, opts)
            if opts.ref and opts.ref ~= "" then
                run(repo, { "fetch", "origin", opts.ref }, util.merge(opts, { check = false }))
            end
            if opts.sha and opts.sha ~= "" then
                run(repo, { "fetch", "origin", opts.sha }, util.merge(opts, { check = false }))
            end
            return code
        end

        local function checkout(repo, rev, opts)
            opts = opts or {}
            if dirty(repo) and not opts.force then
                error("repository has local tracked changes: " .. repo .. " (commit or pass --force)")
            end
            local revStr = tostring(rev or "")
            if revStr == "" or revStr:sub(1, 1) == "-" then
                error("vcs/git: invalid revision: " .. revStr)
            end
            local cmd = { "checkout" }
            if opts.force then cmd[#cmd + 1] = "--force" end
            cmd[#cmd + 1] = "--detach"
            cmd[#cmd + 1] = revStr
            return run(repo, cmd, opts)
        end

        local function resolve_latest(repo, ref)
            local cands = {}
            if ref and ref ~= "" then
                for _, pfx in ipairs(facts.ref_prefixes or { "origin/", "refs/tags/", "" }) do
                    cands[#cands + 1] = tostring(pfx) .. ref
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
            run(repo, { "submodule", "sync", "--recursive" }, opts)
            local cmd = { "submodule", "update", "--init" }
            if mode == "recursive" or mode == "shallow" then cmd[#cmd + 1] = "--recursive" end
            if mode == "shallow" then cmd[#cmd + 1] = "--depth"; cmd[#cmd + 1] = "1" end
            if opts.force then cmd[#cmd + 1] = "--force" end
            return run(repo, cmd, opts)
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
