-- Tier-3 Ad-Hoc Inline Source Builder (`plugins/adhoc`) (Boundary #2).
-- Architectural guarantee:
--   - Sits strictly ABOVE `plugins/recipe` and `plugins/acquire/source-acquire` (eliminating
--     the legacy `recipe -> channels -> github -> recipe` upward dependency cycle!).
--   - Parses `github:<owner>/<repo>[@<ref>]`, `url:<https://...>`, `git:<repo>[@<ref>]`,
--     and `local:<dir>` specs, validates owner/repo/ref against traversal, acquires source
--     via `source-acquire`, and builds using ONLY installed `@build-system` plugins in scope.
local util = require("gcpkg.util")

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
    if ref and ref ~= "" then
        if ref:find("..", 1, true) or ref:match("[%?%#%s%c]") then
            error("adhoc: invalid ref in 'github:" .. tostring(spec) .. "'")
        end
        local b = ref:match("^branch:(.+)$")
        local c = ref:match("^commit:(.+)$")
        local t = ref:match("^tag:(.+)$")
        local rawVer = b or c or t or ref
        local ver = rawVer:gsub("[^%w%.%-_]", "_")
        if ver == "" then ver = "ref" end
        local source
        if b then
            source = { url = render_github_url("branch", owner, repo, b), strip = 1 }
        elseif c or ref:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then
            source = { url = render_github_url("commit", owner, repo, c or ref), strip = 1 }
        else
            source = { url = render_github_url("tag", owner, repo, t or ref), strip = 1 }
        end
        return repo, ver, source
    end
    return repo, "head", { vcs = "git", repo = render_github_url("git", owner, repo, "") }
end

local function parse_spec(rawSpec)
    local s = tostring(rawSpec or "")
    local scheme, body = s:match("^([%a][%w_%-]*):(.+)$")
    if not scheme or not body then
        error("adhoc: expected <github|url|git|local>:<spec>, got: " .. s)
    end
    scheme = scheme:lower()
    if scheme == "github" then
        return parse_github(body)
    elseif scheme == "url" then
        local name = util.basename(body):gsub("[?#].*$", ""):gsub("%.tar%..+$", ""):gsub("%.zip$", ""):gsub("%.tgz$", "")
        if name == "" then name = "adhoc-url" end
        return name, "adhoc", { url = body, strip = 1 }
    elseif scheme == "git" then
        local repoUrl, ref = body:match("^([^@]+)@(.+)$")
        repoUrl = repoUrl or body
        local name = util.basename(repoUrl):gsub("%.git$", "")
        if name == "" then name = "adhoc-git" end
        local src = { vcs = "git", repo = repoUrl }
        if ref and ref ~= "" then src.ref = ref end
        return name, (ref and ref:gsub("[^%w%.%-_]", "_") or "head"), src
    elseif scheme == "local" then
        local name = util.basename(body)
        if name == "" then name = "adhoc-local" end
        return name, "local", { dir = body }
    end
    error("adhoc: unsupported inline scheme '" .. scheme .. "'")
end

return {
    init = function(scope, _)
        local recipe = scope:use("plugins/recipe")
        local acquire = scope:use("plugins/acquire/source-acquire")

        local function build_inline(ctx, rawSpec, opts)
            opts = opts or {}
            local name, version, source = parse_spec(rawSpec)
            if opts.sha256 then source.sha256 = opts.sha256 end
            local srcDir = acquire.prepare(source, ctx.src_dir or ctx.build_dir, {
                scope = scope,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            ctx.src = srcDir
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
