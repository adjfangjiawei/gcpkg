-- Flexible multi-version resolution for any port.
--
-- Any library can be built at any version purely from the project config:
--   1. Explicit project source (`url:` / `git:` / `dir:` / `ref:` / `commit:` in gcpkg.yaml)
--   2. Declared `versions:` entry in `ports/<name>/features.yaml` (pinned URL + sha256)
--   3. Default version in `ports/<name>/build.lua`
--   4. Explicit `url_template` (in project options, features.yaml, or build.lua)
--   5. Automatic URL / GitHub ref derivation from the port's default `version` + `source.url`
--
-- Derived URLs switch the real upstream download URL (never a fake cache-key
-- rename) and clear the pinned sha256 unless the project provides one.
local util = require("gcpkg.util")
local M = {}

local function escape_pat(s)
    return (tostring(s):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function parse_semver(ver)
    local bare = tostring(ver):gsub("^[vV]", "")
    local maj, min, pat = bare:match("^(%d+)%.(%d+)%.(%d+)")
    if not maj then
        maj, min = bare:match("^(%d+)%.(%d+)")
    end
    if not maj then
        maj = bare:match("^(%d+)")
    end
    return bare, maj or "", min or "", pat or ""
end

-- Expand `{version}`, `{version_bare}`, `{version_v}`, `{version_underscore}`,
-- `{version_dash}`, `{version_nodot}`, `{major}`, `{minor}`, `{patch}`,
-- `{major_minor}` (and `@VERSION@` / `${version}`).
function M.expand_template(tmpl, ver)
    ver = tostring(ver)
    local bare, maj, min, pat = parse_semver(ver)
    local vpref = ver:match("^[vV]") and ver or ("v" .. ver)
    local under = bare:gsub("%.", "_")
    local dash = bare:gsub("%.", "-")
    local nodot = bare:gsub("%.", "")
    local majMin = (maj ~= "" and min ~= "") and (maj .. "." .. min) or maj
    local map = {
        version = ver,
        version_bare = bare,
        version_v = vpref,
        version_underscore = under,
        version_dash = dash,
        version_nodot = nodot,
        major = maj,
        minor = min,
        patch = pat,
        major_minor = majMin,
    }
    local safeVer = ver:gsub("%%", "%%%%")
    local out = tostring(tmpl):gsub("@VERSION@", safeVer)
    out = out:gsub("%${([%w_]+)}", function(k) return map[k] or ("${" .. k .. "}") end)
    out = out:gsub("{([%w_]+)}", function(k) return map[k] or ("{" .. k .. "}") end)
    return out
end

-- Extract GitHub owner/repo from common GitHub archive/release/codeload URLs.
function M.github_repo_from_url(url)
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

-- Derive a URL template from a port's default version and source URL.
-- Returns template string, or nil if the URL has no recognizable version pattern.
function M.derive_template(defaultVer, url)
    if not defaultVer or not url then return nil end
    local v = tostring(defaultVer)
    local u = tostring(url)
    if v == "" or v == "system" or v == "stable" or v == "0" then
        return nil
    end

    local bare = v:gsub("^[vV]", "")
    local under = bare:gsub("%.", "_")
    local dash = bare:gsub("%.", "-")

    -- Check if URL contains v-prefixed version, bare version, underscore or dash version.
    local tmpl = u
    local matched = false

    -- Replace v<bare> BEFORE bare so we never end up with `vv1.2.3`.
    if bare ~= "" and tmpl:find("v" .. bare, 1, true) then
        tmpl = tmpl:gsub("v" .. escape_pat(bare), "{version_v}")
        matched = true
    end
    if bare ~= "" and tmpl:find("V" .. bare, 1, true) then
        tmpl = tmpl:gsub("V" .. escape_pat(bare), "V{version_bare}")
        matched = true
    end
    if bare ~= "" and tmpl:find(bare, 1, true) then
        tmpl = tmpl:gsub(escape_pat(bare), "{version_bare}")
        matched = true
    end
    if under ~= bare and under ~= "" and tmpl:find(under, 1, true) then
        tmpl = tmpl:gsub(escape_pat(under), "{version_underscore}")
        matched = true
    end
    if dash ~= bare and dash ~= "" and tmpl:find(dash, 1, true) then
        tmpl = tmpl:gsub(escape_pat(dash), "{version_dash}")
        matched = true
    end

    -- Also handle version strings whose prefix is embedded in `defaultVer`
    -- (e.g. defaultVer = "asio-1-34-2", URL has "asio-1-34-2").
    if not matched and tmpl:find(v, 1, true) then
        tmpl = tmpl:gsub(escape_pat(v), "{version}")
        matched = true
    end

    -- Also handle GitHub tag URLs where the default version had a tag prefix or
    -- different shape (e.g. `refs/tags/release-3.4.20` or `refs/tags/n9.0.2`
    -- already matched above; fallback for commit-hash URLs on GitHub).
    if matched then
        return tmpl
    end
    return nil
end

local function normalize_git_source(base, override)
    local src = util.merge(base or {}, override or {})
    if src.tag and not src.ref then src.ref = src.tag end
    if src.branch and not src.ref then src.ref = src.branch end
    return src
end

-- Check if a requested version is a git ref specifier (commit:<sha>, branch:<name>,
-- tag:<name>, or a 40-char hex SHA).
local function parse_ref_version(wanted)
    wanted = tostring(wanted or "")
    local kind, val = wanted:match("^(commit):(.+)$")
    if kind then return kind, val end
    kind, val = wanted:match("^(branch):(.+)$")
    if kind then return kind, val end
    kind, val = wanted:match("^(tag):(.+)$")
    if kind then return kind, val end
    if wanted:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then
        return "commit", wanted
    end
    return nil, nil
end

local function merge_source_override(base, over)
    local src = util.deepcopy(base or {})
    if type(over) ~= "table" then return src end
    if over.git or over.dir then
        -- Switching to git or local dir drops old tarball url/sha256.
        src.url = nil
        src.sha256 = nil
        if over.dir then
            src.git, src.ref, src.tag, src.branch, src.commit = nil, nil, nil, nil, nil
        else
            src.dir = nil
        end
    elseif over.url then
        -- Switching to url drops old git/dir transport fields and stale sha256.
        src.git, src.ref, src.tag, src.branch, src.commit, src.dir = nil, nil, nil, nil, nil, nil
        if base and base.url ~= over.url and not over.sha256 then
            src.sha256 = nil
        end
    end
    for k, v in pairs(over) do
        src[k] = v
    end
    if src.git then
        if src.tag and not src.ref then src.ref = src.tag end
        if src.branch and not src.ref then src.ref = src.branch end
    end
    return src
end

-- Resolve version + source for a port.
-- Returns:
--   {
--     version = string,
--     source = table|function|nil,
--     origin = "project"|"features.yaml"|"build.lua"|"template"|"derived",
--     dependencies = table|nil,
--     options = table|nil,
--     derived = boolean,
--   }
function M.resolve(name, spec, fspec, wanted, portOpts, cfg)
    spec = spec or {}
    fspec = fspec or {}
    portOpts = portOpts or {}
    cfg = cfg or {}

    local baseSource = type(spec.source) == "table" and util.deepcopy(spec.source) or nil
    local defaultVer = spec.version and tostring(spec.version) or nil
    local targetVer = wanted or portOpts.version or defaultVer or "0"
    local optSrc = type(portOpts.source) == "table" and portOpts.source or nil

    -- 1. Explicit project source override (`url` / `git` / `dir`) ALWAYS wins.
    if optSrc and (optSrc.url or optSrc.git or optSrc.dir) then
        local merged = merge_source_override(baseSource, optSrc)
        if merged.url and (merged.url:find("{", 1, true) or merged.url:find("@VERSION@", 1, true)) then
            merged.url = M.expand_template(merged.url, targetVer)
        end
        return {
            version = targetVer,
            source = merged,
            origin = "project",
            derived = false,
        }
    end

    -- Meta / umbrella ports have no source archive; accept version overrides directly.
    if spec._is_meta or spec._recipe_kind == "meta" then
        return {
            version = targetVer,
            source = nil,
            origin = wanted and "meta" or "build.lua",
            derived = false,
        }
    end

    -- 2. If requesting default version (or no specific version requested)
    if not wanted and not portOpts.version then
        local src = baseSource or spec.source
        if type(src) == "table" and optSrc then
            src = merge_source_override(src, optSrc)
        end
        return {
            version = targetVer,
            source = src,
            origin = "build.lua",
            derived = false,
        }
    end

    -- 3. Declared `versions:` entry in features.yaml
    local entry = (fspec.versions or {})[targetVer]
    if entry then
        if type(entry) == "table" then
            local over = nil
            if type(entry.source) == "table" then
                over = entry.source
            elseif entry.url or entry.sha256 or entry.git or entry.ref or entry.tag or entry.branch or entry.commit or entry.dir then
                over = {
                    url = entry.url, sha256 = entry.sha256,
                    git = entry.git, ref = entry.ref, tag = entry.tag, branch = entry.branch,
                    commit = entry.commit, dir = entry.dir, strip = entry.strip,
                }
            end
            local src = over and merge_source_override(baseSource, over) or util.deepcopy(baseSource or {})
            if optSrc then src = merge_source_override(src, optSrc) end
            return {
                version = targetVer,
                source = src,
                origin = "features.yaml",
                dependencies = entry.dependencies,
                options = entry.options,
                derived = false,
            }
        end
    end

    -- 4. Matches default version in build.lua
    if defaultVer and targetVer == defaultVer then
        local src = baseSource or spec.source
        if type(src) == "table" and optSrc then
            src = merge_source_override(src, optSrc)
        end
        return {
            version = targetVer,
            source = src,
            origin = "build.lua",
            derived = false,
        }
    end

    -- Check strict mode: if strict_versions is explicitly enabled (CLI/project/port),
    -- reject undeclared versions.
    local strict = cfg.strict_versions == true or portOpts.strict_versions == true
                   or fspec.strict_versions == true

    -- 5. Explicit `url_template` (project option -> features.yaml -> build.lua)
    local explicitTmpl = (optSrc and optSrc.url_template)
                         or fspec.url_template
                         or spec.url_template
                         or (baseSource and baseSource.url_template)
    if explicitTmpl and not strict then
        local src = util.deepcopy(baseSource or {})
        src.url = M.expand_template(explicitTmpl, targetVer)
        src.sha256 = optSrc and optSrc.sha256 or nil
        if optSrc then src = util.merge(src, optSrc, { url = src.url, sha256 = src.sha256 }) end
        return {
            version = targetVer,
            source = src,
            origin = "template",
            derived = true,
        }
    end

    -- 6. Git source port: switch ref/tag/commit directly
    if baseSource and baseSource.git and not strict then
        local refKind, refVal = parse_ref_version(targetVer)
        local src = util.deepcopy(baseSource)
        if refKind == "commit" then
            src.commit = refVal
            src.ref = nil
        else
            src.commit = nil
            src.ref = refVal or targetVer
        end
        if optSrc then src = util.merge(src, optSrc) end
        return {
            version = targetVer,
            source = src,
            origin = "derived",
            derived = true,
        }
    end

    -- 7. Automatic URL derivation from default version + source.url (or GitHub commit/branch/tag)
    if baseSource and baseSource.url and not strict then
        local refKind, refVal = parse_ref_version(targetVer)
        if refKind then
            local owner, repo = M.github_repo_from_url(baseSource.url)
            if owner and repo then
                local src = util.deepcopy(baseSource)
                if refKind == "branch" then
                    src.url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                              "/tar.gz/refs/heads/" .. refVal
                elseif refKind == "tag" then
                    src.url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                              "/tar.gz/refs/tags/" .. refVal
                else
                    src.url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                              "/tar.gz/" .. refVal
                end
                src.sha256 = optSrc and optSrc.sha256 or nil
                if optSrc then src = util.merge(src, optSrc, { url = src.url, sha256 = src.sha256 }) end
                return {
                    version = targetVer,
                    source = src,
                    origin = "derived",
                    derived = true,
                }
            end
        end

        local derivedTmpl = M.derive_template(defaultVer, baseSource.url)
        if derivedTmpl then
            local newUrl = M.expand_template(derivedTmpl, targetVer)
            if newUrl ~= baseSource.url then
                local src = util.deepcopy(baseSource)
                src.url = newUrl
                src.sha256 = optSrc and optSrc.sha256 or nil
                if optSrc then src = util.merge(src, optSrc, { url = src.url, sha256 = src.sha256 }) end
                return {
                    version = targetVer,
                    source = src,
                    origin = "derived",
                    derived = true,
                }
            end
        end
    end

    -- 8. Cannot derive a real upstream source -> fail cleanly with actionable guidance.
    local avail = util.keys(fspec.versions or {})
    if defaultVer then
        avail[#avail + 1] = defaultVer .. " (default)"
    end
    error("port '" .. tostring(name) .. "' has no version '" .. tostring(targetVer) ..
          "'. Available: " .. (#avail > 0 and table.concat(avail, ", ") or "none declared") ..
          ". You can also specify `url:` or `git:` for '" .. tostring(name) ..
          "' directly in gcpkg.yaml.")
end

-- Describe template capability for `gcpkg versions PORT` / `gcpkg info PORT`.
function M.template_info(spec, fspec)
    spec = spec or {}
    fspec = fspec or {}
    local explicit = fspec.url_template or spec.url_template
                     or (type(spec.source) == "table" and spec.source.url_template)
    if explicit then
        return explicit, "declared"
    end
    if type(spec.source) == "table" and spec.source.url then
        local derived = M.derive_template(spec.version, spec.source.url)
        if derived then
            return derived, "auto"
        end
    end
    if type(spec.source) == "table" and spec.source.git then
        return spec.source.git .. " @ {version}", "git"
    end
    return nil, nil
end

return M
