-- Install channel plugin: github
local backends = require("gcpkg.backends")
local execMod = require("gcpkg.exec")

local M = { name = "github", kind = "foreign" }

function M.probe()
    local caps = (type(gcpkg) == "table" and type(gcpkg.sys) == "table" and type(gcpkg.sys.builtin_capabilities) == "function")
        and gcpkg.sys.builtin_capabilities() or {}
    if caps.http or execMod.have("curl") or execMod.have("git") then
        return true, "auto-build any GitHub repo (github:owner/repo@ref)"
    end
    return false, "neither builtin HTTP, curl, nor git is available"
end

function M.parse_repo_url(url)
    url = tostring(url or "")
    local owner, repo = url:match("^https?://codeload%.github%.com/([^/]+)/([^/]+)/")
    if owner and repo then return owner, repo end
    owner, repo = url:match("^https?://github%.com/([^/]+)/([^/]+)/")
    if owner and repo then
        repo = repo:gsub("%.git$", "")
        return owner, repo
    end
    return nil, nil
end

function M.derive_ref_url(baseUrl, refKind, refVal)
    local owner, repo = M.parse_repo_url(baseUrl)
    if not owner or not repo then return nil end
    if refKind == "branch" then
        return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/refs/heads/" .. refVal
    elseif refKind == "tag" then
        return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/refs/tags/" .. refVal
    end
    return "https://codeload.github.com/" .. owner .. "/" .. repo .. "/tar.gz/" .. refVal
end

function M.resolve(spec, cfg)
    if type(spec) ~= "string" or spec == "" then
        error("github channel expects 'github:<owner>/<repo>[@<ref>]', got: " .. tostring(spec))
    end
    local pathPart, ref = spec:match("^([^@]+)@(.+)$")
    pathPart = pathPart or spec
    local owner, repo = pathPart:match("^([^/]+)/([^/]+)$")
    if not owner or not repo then
        error("github channel expects 'github:<owner>/<repo>[@<ref>]', got: " .. spec)
    end
    repo = repo:gsub("%.git$", "")
    if owner == "." or owner == ".." or repo == "" or repo == "." or repo == ".." or
       not owner:match("^[%w%.%-_]+$") or not repo:match("^[%w%.%-_]+$") then
        error("github channel: invalid owner/repo in '" .. spec .. "'")
    end
    local source, version
    if ref and ref ~= "" then
        if ref:find("..", 1, true) or ref:match("[%?%#%s%c]") then
            error("github channel: invalid ref in '" .. spec .. "'")
        end
        local b = ref:match("^branch:(.+)$")
        local c = ref:match("^commit:(.+)$")
        local t = ref:match("^tag:(.+)$")
        local rawVer = b or c or t or ref
        version = rawVer:gsub("[^%w%.%-_]", "_")
        if version == "" then version = "ref" end
        if b then
            source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                             "/tar.gz/refs/heads/" .. b, strip = 1 }
        elseif c or ref:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then
            source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                             "/tar.gz/" .. (c or ref), strip = 1 }
        else
            source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                             "/tar.gz/refs/tags/" .. (t or ref), strip = 1 }
        end
    else
        version = "head"
        source = { git = "https://github.com/" .. owner .. "/" .. repo .. ".git" }
    end
    return backends.install_inline(repo, version, source, cfg)
end

return M
