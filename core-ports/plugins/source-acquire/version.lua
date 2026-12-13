-- Flexible multi-version resolution for any port.
--
-- Microkernel contract:
--   ZERO forge-specific URL formats (no hardcoded code-hosting domains or
--   archive URL layouts). Forge-specific ref URL derivation is dispatched to
--   registered channel plugins (`derive_ref_url(baseUrl, refKind, refVal)`).
local util = require("gcpkg.util")
local M = {}

local function escape_pat(s)
    return (tostring(s):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function parse_semver(ver)
    local bare = tostring(ver):gsub("^[vV]", "")
    local maj, min, pat = bare:match("^(%d+)%.(%d+)%.(%d+)")
    if not maj then maj, min = bare:match("^(%d+)%.(%d+)") end
    if not maj then maj = bare:match("^(%d+)") end
    return bare, maj or "", min or "", pat or ""
end

function M.expand_template(tmpl, ver)
    ver = tostring(ver)
    local bare, maj, min, pat = parse_semver(ver)
    local vpref = ver:match("^[vV]") and ver or ("v" .. ver)
    local under = bare:gsub("%.", "_")
    local dash = bare:gsub("%.", "-")
    local nodot = bare:gsub("%.", "")
    local majMin = (maj ~= "" and min ~= "") and (maj .. "." .. min) or maj
    local map = {
        version = ver, version_bare = bare, version_v = vpref,
        version_underscore = under, version_dash = dash, version_nodot = nodot,
        major = maj, minor = min, patch = pat, major_minor = majMin,
    }
    local safeVer = ver:gsub("%%", "%%%%")
    local out = tostring(tmpl):gsub("@VERSION@", safeVer)
    out = out:gsub("%${([%w_]+)}", function(k) return map[k] or ("${" .. k .. "}") end)
    out = out:gsub("{([%w_]+)}", function(k) return map[k] or ("{" .. k .. "}") end)
    return out
end

-- Dispatch forge ref-URL derivation to registered channel plugins.
function M.derive_forge_ref_url(baseUrl, refKind, refVal, roots)
    local okCh, chMod = pcall(require, "gcpkg.channels")
    if not (okCh and chMod and type(chMod.loaded_plugins) == "function") then
        return nil
    end
    for _, item in ipairs(chMod.loaded_plugins(roots)) do
        if type(item.mod.derive_ref_url) == "function" then
            local okD, url = pcall(item.mod.derive_ref_url, baseUrl, refKind, refVal)
            if okD and type(url) == "string" and url ~= "" then
                return url
            end
        end
    end
    return nil
end

function M.derive_template(defaultVer, url)
    if not defaultVer or not url then return nil end
    local v = tostring(defaultVer)
    local u = tostring(url)
    if v == "" or v == "system" or v == "stable" or v == "0" then return nil end
    local bare = v:gsub("^[vV]", "")
    local under = bare:gsub("%.", "_")
    local dash = bare:gsub("%.", "-")
    local tmpl, matched = u, false
    if bare ~= "" and tmpl:find("v" .. bare, 1, true) then
        tmpl = tmpl:gsub("v" .. escape_pat(bare), "{version_v}"); matched = true
    end
    if bare ~= "" and tmpl:find("V" .. bare, 1, true) then
        tmpl = tmpl:gsub("V" .. escape_pat(bare), "V{version_bare}"); matched = true
    end
    if bare ~= "" and tmpl:find(bare, 1, true) then
        tmpl = tmpl:gsub(escape_pat(bare), "{version_bare}"); matched = true
    end
    if under ~= bare and under ~= "" and tmpl:find(under, 1, true) then
        tmpl = tmpl:gsub(escape_pat(under), "{version_underscore}"); matched = true
    end
    if dash ~= bare and dash ~= "" and tmpl:find(dash, 1, true) then
        tmpl = tmpl:gsub(escape_pat(dash), "{version_dash}"); matched = true
    end
    if not matched and tmpl:find(v, 1, true) then
        tmpl = tmpl:gsub(escape_pat(v), "{version}"); matched = true
    end
    return matched and tmpl or nil
end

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
    if over.vcs or over.git or over.dir then
        src.url = nil
        src.sha256 = nil
        if over.dir then
            src.vcs, src.git, src.ref, src.tag, src.branch, src.commit = nil, nil, nil, nil, nil, nil
        else
            src.dir = nil
        end
    elseif over.url then
        src.vcs, src.git, src.ref, src.tag, src.branch, src.commit, src.dir = nil, nil, nil, nil, nil, nil, nil
        if base and base.url ~= over.url and not over.sha256 then
            src.sha256 = nil
        end
    end
    for k, v in pairs(over) do src[k] = v end
    if src.vcs or src.git then
        if src.tag and not src.ref then src.ref = src.tag end
        if src.branch and not src.ref then src.ref = src.branch end
    end
    return src
end

function M.resolve(name, spec, fspec, wanted, portOpts, cfg)
    spec = spec or {}
    fspec = fspec or {}
    portOpts = portOpts or {}
    cfg = cfg or {}

    local baseSource = type(spec.source) == "table" and util.deepcopy(spec.source) or nil
    local defaultVer = spec.version and tostring(spec.version) or nil
    local targetVer = wanted or portOpts.version or defaultVer or "0"
    local optSrc = type(portOpts.source) == "table" and portOpts.source or nil

    if optSrc and (optSrc.url or optSrc.vcs or optSrc.git or optSrc.dir) then
        local merged = merge_source_override(baseSource, optSrc)
        if merged.url and (merged.url:find("{", 1, true) or merged.url:find("@VERSION@", 1, true)) then
            merged.url = M.expand_template(merged.url, targetVer)
        end
        return { version = targetVer, source = merged, origin = "project", derived = false }
    end

    if spec._is_meta or spec._recipe_kind == "meta" then
        return { version = targetVer, source = nil, origin = wanted and "meta" or "build.lua", derived = false }
    end

    if not wanted and not portOpts.version then
        local src = baseSource or spec.source
        if type(src) == "table" and optSrc then src = merge_source_override(src, optSrc) end
        return { version = targetVer, source = src, origin = "build.lua", derived = false }
    end

    local entry = (fspec.versions or {})[targetVer]
    if type(entry) == "table" then
        local over = nil
        if type(entry.source) == "table" then
            over = entry.source
        elseif entry.url or entry.sha256 or entry.vcs or entry.git or entry.ref or entry.tag or entry.branch or entry.commit or entry.dir then
            over = {
                url = entry.url, sha256 = entry.sha256,
                vcs = entry.vcs, git = entry.git, ref = entry.ref, tag = entry.tag,
                branch = entry.branch, commit = entry.commit, dir = entry.dir, strip = entry.strip,
            }
        end
        local src = over and merge_source_override(baseSource, over) or util.deepcopy(baseSource or {})
        if optSrc then src = merge_source_override(src, optSrc) end
        return {
            version = targetVer, source = src, origin = "features.yaml",
            dependencies = entry.dependencies, options = entry.options, derived = false,
        }
    end

    if defaultVer and targetVer == defaultVer then
        local src = baseSource or spec.source
        if type(src) == "table" and optSrc then src = merge_source_override(src, optSrc) end
        return { version = targetVer, source = src, origin = "build.lua", derived = false }
    end

    local strict = cfg.strict_versions == true or portOpts.strict_versions == true or fspec.strict_versions == true

    local explicitTmpl = (optSrc and optSrc.url_template)
                         or fspec.url_template or spec.url_template
                         or (baseSource and baseSource.url_template)
    if explicitTmpl and not strict then
        local src = util.deepcopy(baseSource or {})
        src.url = M.expand_template(explicitTmpl, targetVer)
        src.sha256 = optSrc and optSrc.sha256 or nil
        if optSrc then src = util.merge(src, optSrc, { url = src.url, sha256 = src.sha256 }) end
        return { version = targetVer, source = src, origin = "template", derived = true }
    end

    if baseSource and (baseSource.vcs or baseSource.git) and not strict then
        local refKind, refVal = parse_ref_version(targetVer)
        local src = util.deepcopy(baseSource)
        if refKind == "commit" then src.commit = refVal; src.ref = nil
        else src.commit = nil; src.ref = refVal or targetVer end
        if optSrc then src = util.merge(src, optSrc) end
        return { version = targetVer, source = src, origin = "derived", derived = true }
    end

    if baseSource and baseSource.url and not strict then
        local refKind, refVal = parse_ref_version(targetVer)
        if refKind then
            local forgeUrl = M.derive_forge_ref_url(baseSource.url, refKind, refVal, cfg.ports)
            if forgeUrl then
                local src = util.deepcopy(baseSource)
                src.url = forgeUrl
                src.sha256 = optSrc and optSrc.sha256 or nil
                if optSrc then src = util.merge(src, optSrc, { url = src.url, sha256 = src.sha256 }) end
                return { version = targetVer, source = src, origin = "derived", derived = true }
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
                return { version = targetVer, source = src, origin = "derived", derived = true }
            end
        end
    end

    local avail = util.keys(fspec.versions or {})
    if defaultVer then avail[#avail + 1] = defaultVer .. " (default)" end
    error("port '" .. tostring(name) .. "' has no version '" .. tostring(targetVer) ..
          "'. Available: " .. (#avail > 0 and table.concat(avail, ", ") or "none declared") ..
          ". You can also specify `url:` or `vcs:` for '" .. tostring(name) .. "' directly in gcpkg.yaml.")
end

function M.template_info(spec, fspec)
    spec = spec or {}
    fspec = fspec or {}
    local explicit = fspec.url_template or spec.url_template
                     or (type(spec.source) == "table" and spec.source.url_template)
    if explicit then return explicit, "declared" end
    if type(spec.source) == "table" and spec.source.url then
        local derived = M.derive_template(spec.version, spec.source.url)
        if derived then return derived, "auto" end
    end
    if type(spec.source) == "table" and (spec.source.vcs or spec.source.git) then
        return tostring(spec.source.vcs or spec.source.git) .. " @ {version}", "vcs"
    end
    return nil, nil
end

return M
