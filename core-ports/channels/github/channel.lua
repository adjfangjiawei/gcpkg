-- Install channel plugin: github
local backends = require("gcpkg.backends")

local M = { name = "github", kind = "foreign" }

function M.probe()
    return true, "auto-build any GitHub repo (github:owner/repo@ref)"
end

function M.resolve(spec, cfg)
    local pathPart, ref = spec:match("^([^@]+)@(.+)$")
    pathPart = pathPart or spec
    local owner, repo = pathPart:match("^([^/]+)/([^/]+)$")
    if not owner or not repo then
        error("github channel expects 'github:<owner>/<repo>[@<ref>]', got: " .. tostring(spec))
    end
    repo = repo:gsub("%.git$", "")
    local source, version
    if ref and ref ~= "" then
        version = ref
        local b = ref:match("^branch:(.+)$")
        local c = ref:match("^commit:(.+)$")
        local t = ref:match("^tag:(.+)$")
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
