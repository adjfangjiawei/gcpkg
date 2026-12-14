-- Tier-3 Ad-Hoc Inline Source Builder (`plugins/adhoc`) (Boundary #2).
-- Architectural guarantee:
--   - Sits strictly ABOVE `plugins/recipe` and `plugins/acquire/source-acquire` (eliminating
--     the legacy `recipe -> channels -> github -> recipe` upward dependency cycle!).
--   - Parses `github:<owner>/<repo>[@<ref>]`, `url:<https://...>`, `git:<repo>[@<ref>]`,
--     and `local:<dir>` specs, enforces strict URL/ref validation (including SSH `git@host:`
--     URLs and `https?://` whitelist), exposes `resolve_inputs` for Phase B / `--frozen`,
--     and builds using ONLY installed `@build-system` plugins in scope.
local util = require("gcpkg.util")

local function is_hex_commit(s)
    return type(s) == "string" and #s >= 40 and s:match("^%x+$") ~= nil
end

local function validate_ref(ref, context)
    if type(ref) ~= "string" or ref == "" then
        error("adhoc: empty ref in '" .. tostring(context) .. "'")
    end
    if ref:find("..", 1, true) or ref:match("[%?%#%s%c]") or ref:sub(1, 1) == "/" or ref:sub(-1) == "/" then
        error("adhoc: invalid ref in '" .. tostring(context) .. "'")
    end
end

local function render_github_url(kind, owner, repo, ref)
    if kind == "branch" then
        return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/refs/heads/" .. ref
    elseif kind == "tag" then
        return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/refs/tags/" .. ref
    elseif kind == "git" then
        return "https://github.com/" .. owner .. "/" .. repo .. ".git"
    end
    return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/" .. ref
end

local function parse_github(spec)
    local pathPart, ref = spec:match("^([^@]+)@(.+)$")
    pathPart = pathPart or spec
    local owner, repo = pathPart:match("^([^/]+)/([^/]+)$")
    if not owner or not repo then
        error("adhoc: github expects 'github:<owner>/<repo>[@<ref>]', got: " .. tostring(spec))
    end
    repo = repo:gsub("%.git$", "")
    if owner == "." or owner == ".." or repo == "" or repo == "." or repo == ".."
        or not owner:match("^[%w%.%-_]+$") or not repo:match("^[%w%.%-_]+$") then
        error("adhoc: invalid owner/repo in 'github:" .. tostring(spec) .. "'")
    end
    if ref ~= nil then
        validate_ref(ref, "github:" .. tostring(spec))
        local b = ref:match("^branch:(.+)$")
        local c = ref:match("^commit:(.+)$")
        local t = ref:match("^tag:(.+)$")
        local rawVer = b or c or t or ref
        validate_ref(rawVer, "github:" .. tostring(spec))
        local ver = rawVer:gsub("[^%w%.%-_]", "_")
        if ver == "" then ver = "ref" end
        local source
        if b then
            source = { url = render_github_url("branch", owner, repo, b), strip = 1 }
        elseif c or is_hex_commit(ref) then
            local sha = c or ref
            if not is_hex_commit(sha) then
                error("adhoc: commit ref must be a full hex SHA (>=40 chars) in 'github:" .. tostring(spec) .. "'")
            end
            source = { url = render_github_url("commit", owner, repo, sha), strip = 1 }
        else
            source = { url = render_github_url("tag", owner, repo, t or ref), strip = 1 }
        end
        return repo, ver, source
    end
    return repo, "head", { vcs = "git", repo = render_github_url("git", owner, repo, "") }
end

-- Split `git:<repo>[@<ref>]` safely without breaking SSH `git@host:org/repo.git` or `https://user@host/repo.git`.
local function split_git_repo_ref(body)
    local authEnd = 0
    local schemeEnd = body:match("^[%a][%w%+%.%-]*://()")
    if schemeEnd then
        authEnd = body:find("/", schemeEnd, true) or #body
    else
        -- SCP-style `user@host:path`
        local colon = body:find(":", 1, true)
        local firstAt = body:find("@", 1, true)
        if colon and firstAt and firstAt < colon then
            authEnd = colon
        end
    end
    local refAt = body:find("@", authEnd + 1, true)
    if refAt then
        return body:sub(1, refAt - 1), body:sub(refAt + 1)
    end
    return body, nil
end

local function parse_spec(rawSpec)
    local s = tostring(rawSpec or "")
    local scheme, body = s:match("^([%a][%w_%-]*):(.+)$")
    if not scheme or not body or body == "" then
        error("adhoc: expected <github|url|git|local>:<spec>, got: " .. s)
    end
    scheme = scheme:lower()
    if scheme == "github" then
        return parse_github(body)
    elseif scheme == "url" then
        if not body:match("^https?://") or body:match("[%s%c]") then
            error("adhoc: url scheme only permits valid http:// or https:// URLs, got: " .. body)
        end
        local name = util.basename(body):gsub("[?#].*$", ""):gsub("%.tar%..+$", ""):gsub("%.zip$", ""):gsub("%.tgz$", "")
        if name == "" then name = "adhoc-url" end
        return name, "adhoc", { url = body, strip = 1 }
    elseif scheme == "git" then
        local repoUrl, ref = split_git_repo_ref(body)
        if repoUrl == "" or repoUrl:match("[%s%c]") then
            error("adhoc: invalid git repository URL in '" .. s .. "'")
        end
        local allowed = repoUrl:match("^https?://") or repoUrl:match("^ssh://")
            or repoUrl:match("^[%w%.%-_]+@[%w%.%-]+:.+")
        if not allowed then
            error("adhoc: git repository must use https://, http://, ssh://, or user@host:path, got: " .. repoUrl)
        end
        local name = util.basename(repoUrl):gsub("%.git$", "")
        if name == "" then name = "adhoc-git" end
        local src = { vcs = "git", repo = repoUrl }
        if ref ~= nil then
            validate_ref(ref, s)
            if is_hex_commit(ref) then
                src.commit = ref
            else
                src.ref = ref
            end
        end
        return name, (ref and ref:gsub("[^%w%.%-_]", "_") or "head"), src
    elseif scheme == "local" then
        local clean = util.trim(body)
        if clean == "" then
            error("adhoc: local path must be non-empty")
        end
        local name = util.basename(clean)
        if name == "" then name = "adhoc-local" end
        return name, "local", { dir = clean }
    end
    error("adhoc: unsupported inline scheme '" .. scheme .. "'")
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local recipe = scope:use("plugins/recipe")
        local acquire = scope:use("plugins/acquire/source-acquire")

        local function build_acquire_opts(ctx, opts)
            return {
                scope = scope,
                cache_dir = ctx.cache_dir,
                store_root = ctx.store_root or (scope.store and scope.store.root),
                work_dir = ctx.build_dir,
                offline = ctx.offline == true or (opts and opts.offline == true),
                frozen = ctx.frozen == true or (opts and opts.frozen == true),
                log = ctx.log,
            }
        end

        local function resolve_inputs(ctx, rawSpec, opts)
            opts = opts or {}
            local _, _, source = parse_spec(rawSpec)
            if opts.sha256 then source.sha256 = opts.sha256 end
            if source.dir and not fs.isdir(source.dir) then
                error("adhoc: local source directory does not exist: " .. tostring(source.dir))
            end
            if type(acquire.resolve_inputs) == "function" then
                return acquire.resolve_inputs(source, build_acquire_opts(ctx, opts))
            end
            return nil
        end

        local function build_inline(ctx, rawSpec, opts)
            opts = opts or {}
            local name, version, source = parse_spec(rawSpec)
            if opts.sha256 then source.sha256 = opts.sha256 end
            if source.dir and not fs.isdir(source.dir) then
                error("adhoc: local source directory does not exist: " .. tostring(source.dir))
            end
            local srcDir, srcMeta = acquire.prepare(source, ctx.src_dir or ctx.build_dir, build_acquire_opts(ctx, opts))
            ctx.src = srcDir
            ctx.source_meta = srcMeta
            local spec = recipe.define({
                name = opts.name or name,
                version = opts.version or version,
                kind = opts.kind or "auto",
                source = source,
                exports = opts.exports,
            })
            return spec.build(ctx)
        end

        local api = {
            parse_spec = parse_spec,
            parse_github = parse_github,
            resolve_inputs = resolve_inputs,
            build_inline = build_inline,
        }
        return {
            api = api,
            services = {
                adhoc = { default = { name = "adhoc", impl = api, priority = 10 } },
            },
        }
    end,
}
