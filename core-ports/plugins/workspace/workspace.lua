-- Project workspace: pnpm-style `new` / `add` / `remove` / `list`.
--
-- Three scopes, searched in this order (first match wins):
--   1. project  : <project>/gcpkg-ports/<name>/   (private to ONE project)
--   2. user     : $GCPKG_HOME/ports/<name>/       (your own shared libraries)
--   3. public   : --ports / GCPKG_PORTS / engine share/ports / cwd/ports
--
-- Dependencies themselves also come in two scopes:
--   * project  : <project>/gcpkg.yaml `dependencies` (per-project, the default)
--   * global   : $GCPKG_HOME/gcpkg.yaml `dependencies`; a project only sees
--                them when it opts in with `inherit_global: true`.
-- This keeps different projects on different libraries AND different versions.
-- `gcpkg.lock` records what was actually resolved for each project.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")
local features = require("gcpkg.features")
local port = require("gcpkg.port")
local optionsMod = require("gcpkg.options")
local versionMod = require("gcpkg.version")

local M = {}

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local TMPL = yaml.parse_file(util.join(PORT_DIR, "templates.yaml")) or {}

M.DEP_START = TMPL.dep_start or "# --- gcpkg managed dependencies ---"
M.DEP_END = TMPL.dep_end or "# --- end gcpkg managed dependencies ---"

local LOCAL_PORTS_DIR = TMPL.local_ports_dir or "gcpkg-ports"
local PORT_TEMPLATE = TMPL.port_build_lua or ""
local PORT_FEATURES_TEMPLATE = TMPL.port_features_yaml or ""
local PROJECT_LUA_TEMPLATE = TMPL.project_gcpkg_lua or ""
local MAIN_C_TEMPLATE = TMPL.project_main_c or ""
local LOCAL_PORTS_README = TMPL.local_ports_readme or ""
local PROJECT_GITIGNORE = TMPL.project_gitignore or ""

--------------------------------------------------------------------------------
-- paths / roots

function M.home()
    return gcpkg.sys.getenv("GCPKG_HOME") or
           util.join(gcpkg.sys.getenv("HOME") or fs.cwd(), ".gcpkg")
end

function M.user_ports_root()
    return util.join(M.home(), "ports")
end

function M.global_yaml_path(storeRoot)
    return util.join(storeRoot or M.home(), "gcpkg.yaml")
end

-- Walk upwards looking for gcpkg.yaml, like pnpm looking for package.json.
function M.find_root(startDir)
    local dir = util.abs(startDir or fs.cwd())
    for _ = 1, 10 do
        if fs.isfile(util.join(dir, "gcpkg.yaml")) then
            return dir
        end
        local parent = util.dirname(dir)
        if parent == dir then
            break
        end
        dir = parent
    end
    return nil
end

function M.read_yaml(path)
    local text = fs.read(path)
    if not text then
        return nil
    end
    local ok, value = pcall(yaml.parse, text)
    if ok and type(value) == "table" then
        return value
    end
    return {}
end

-- Ordered port search roots. `base` comes from the CLI (--ports / defaults).
function M.roots(projectDir, base, y)
    local out = {}
    if projectDir then
        local listed = (y or {}).ports or { LOCAL_PORTS_DIR }
        if type(listed) == "string" then
            listed = { listed }
        end
        for _, p in ipairs(listed or {}) do
            local d = util.abs(tostring(p), projectDir)
            if fs.isdir(d) then
                out[#out + 1] = d
            end
        end
        -- Auto-detect the conventional directory even if `ports:` is absent.
        local auto = util.join(projectDir, LOCAL_PORTS_DIR)
        if fs.isdir(auto) and not util.contains(out, auto) then
            out[#out + 1] = auto
        end
    end
    out[#out + 1] = M.user_ports_root()
    for _, r in ipairs(base or {}) do
        out[#out + 1] = r
    end
    return port.expand_roots(out)
end

function M.scope_of(dir, projectDir)
    if not dir then
        return "missing"
    end
    if projectDir and util.startswith(dir, util.join(projectDir, LOCAL_PORTS_DIR) .. "/") then
        return "project"
    end
    if util.startswith(dir, M.user_ports_root() .. "/") then
        return "user"
    end
    return "public"
end

--------------------------------------------------------------------------------
-- dependency specs: "name", "name@version", {name=,version=}, map {name=version}

function M.dep_name(spec)
    if type(spec) == "table" then
        local raw = tostring(spec.name or spec[1] or "")
        if raw:find(":") then return raw end
        return (raw:gsub("%[.-%]", ""):gsub("@.*$", ""))
    end
    local s = tostring(spec)
    if s:find(":") then return s end
    return (s:gsub("%[.-%]", ""):gsub("@.*$", ""))
end

function M.dep_version(spec)
    if type(spec) == "table" then
        if spec.version then return tostring(spec.version) end
        local raw = tostring(spec.name or spec[1] or "")
        if not raw:find(":") then
            return (raw:gsub("%[.-%]", "")):match("^[^@]+@(.+)$")
        end
        return nil
    end
    local s = tostring(spec)
    if s:find(":") then return nil end
    return (s:gsub("%[.-%]", "")):match("^[^@]+@(.+)$")
end

function M.dep_string(spec)
    local v = M.dep_version(spec)
    local n = M.dep_name(spec)
    if n:find(":") then return n end
    return v and (n .. "@" .. v) or n
end

function M.dependencies(y)
    local d = (y or {}).dependencies
    local out = {}
    if type(d) == "table" then
        if d[1] ~= nil then
            for _, item in ipairs(d) do
                out[#out + 1] = M.dep_string(item)
            end
        else
            -- map form: { zlib = "1.2.13" } -> zlib@1.2.13
            for _, name in ipairs(util.keys(d)) do
                local v = d[name]
                if v == nil or v == true then
                    out[#out + 1] = name
                elseif type(v) == "table" then
                    out[#out + 1] = M.dep_string(util.merge({ name = name }, v))
                else
                    out[#out + 1] = name .. "@" .. tostring(v)
                end
            end
        end
    elseif type(d) == "string" then
        out[1] = d
    end
    return out
end

function M.global_dependencies(storeRoot, inherit)
    if inherit ~= true then
        return {}
    end
    return M.dependencies(M.read_yaml(M.global_yaml_path(storeRoot)))
end

--------------------------------------------------------------------------------
-- minimal YAML writer (enough for gcpkg.yaml; the managed block is text)

local function scalar(v)
    if type(v) == "boolean" then
        return v and "true" or "false"
    end
    if type(v) == "number" then
        return tostring(v)
    end
    if v == nil then
        return "null"
    end
    local s = tostring(v)
    if s == "" then
        return '""'
    end
    if s:match("^[%w_./@%+%-:]+$") and not s:match("^%d+$") and
       s ~= "true" and s ~= "false" and s ~= "null" then
        return s
    end
    return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
end

local function inline_list(t)
    local parts = {}
    for _, v in ipairs(t or {}) do
        if type(v) == "table" then
            parts[#parts + 1] = "{}"
        else
            parts[#parts + 1] = scalar(v)
        end
    end
    return "[" .. table.concat(parts, ", ") .. "]"
end

local function dump_table(t, indent, out)
    out = out or {}
    local pad = string.rep(" ", indent)
    for _, k in ipairs(util.keys(t)) do
        local v = t[k]
        if type(v) == "table" then
            if v[1] ~= nil then
                local scalars = true
                for _, x in ipairs(v) do
                    if type(x) == "table" then
                        scalars = false
                    end
                end
                if scalars then
                    out[#out + 1] = pad .. tostring(k) .. ": " .. inline_list(v)
                else
                    out[#out + 1] = pad .. tostring(k) .. ":"
                    for _, x in ipairs(v) do
                        local sub = dump_table(x, indent + 4, {})
                        for si, sline in ipairs(sub) do
                            if si == 1 then
                                out[#out + 1] = pad .. "  - " .. sline:gsub("^%s+", "")
                            else
                                out[#out + 1] = sline
                            end
                        end
                    end
                end
            elseif next(v) == nil then
                out[#out + 1] = pad .. tostring(k) .. ": {}"
            else
                out[#out + 1] = pad .. tostring(k) .. ":"
                dump_table(v, indent + 2, out)
            end
        else
            out[#out + 1] = pad .. tostring(k) .. ": " .. scalar(v)
        end
    end
    return out
end

local function dependencies_block(deps)
    local out = { M.DEP_START }
    if #deps == 0 then
        out[#out + 1] = "dependencies: []"
    else
        out[#out + 1] = "dependencies:"
        for _, d in ipairs(deps) do
            out[#out + 1] = "  - " .. scalar(d)
        end
    end
    out[#out + 1] = M.DEP_END
    return out
end

local function render_list(v)
    if type(v) == "table" then
        if v[1] ~= nil then return v end
        return util.keys(v)
    end
    local out = {}
    for part in tostring(v or ""):gmatch("[^,%s]+") do out[#out + 1] = part end
    return out
end

local function render(y, fallbackName)
    local roots = y.ports or { LOCAL_PORTS_DIR }
    if type(roots) == "string" then
        roots = { roots }
    end
    local out = {
        "schema: 1",
        "project: " .. scalar(y.project or fallbackName or "project"),
        "version: " .. scalar(y.version or "0.1.0"),
        "inherit_global: " .. (y.inherit_global == true and "true" or "false"),
        "",
        "# Port search roots. Project-local ports take precedence over public ones.",
        "ports: " .. inline_list(roots),
        "",
    }
    local block = dependencies_block(M.dependencies(y))
    for _, line in ipairs(block) do
        out[#out + 1] = line
    end
    out[#out + 1] = ""
    out[#out + 1] = "# Project-level feature selection (see `gcpkg features PORT`)."
    local f = y.features
    if type(f) ~= "table" or next(f) == nil then
        out[#out + 1] = "features: {}"
    elseif f[1] ~= nil then
        -- list form: features: [openssl:shared, -openssl:no-tests]
        out[#out + 1] = "features: " .. inline_list(f)
    else
        out[#out + 1] = "features:"
        dump_table(f, 2, out)
    end
    out[#out + 1] = ""
    out[#out + 1] = "# Per-package options & overrides (defines, options, args, shared/static, version, url/git, ...)."
    for _, key in ipairs({ "options", "packages", "overrides" }) do
        local tbl = y[key]
        if type(tbl) == "table" and next(tbl) ~= nil then
            out[#out + 1] = key .. ":"
            dump_table(tbl, 2, out)
        end
    end
    if y.strict_versions == true then
        out[#out + 1] = "strict_versions: true"
    end
    if y.frozen_lockfile == true then
        out[#out + 1] = "frozen_lockfile: true"
    end
    if type(y.triplet) == "string" and y.triplet ~= "" then
        out[#out + 1] = "triplet: " .. scalar(y.triplet)
    end
    for _, key in ipairs({ "abi", "toolchain", "compiler", "providers" }) do
        local tbl = y[key]
        if type(tbl) == "table" and next(tbl) ~= nil then
            out[#out + 1] = key .. ":"
            dump_table(tbl, 2, out)
        end
    end
    if type(y.proxy) == "string" and y.proxy ~= "" then
        out[#out + 1] = "proxy: " .. scalar(y.proxy)
    end
    if y.no_proxy ~= nil then
        out[#out + 1] = "no_proxy: " .. (type(y.no_proxy) == "table" and inline_list(y.no_proxy) or scalar(y.no_proxy))
    end
    -- managed workspace: preserve the OUTER/INNER split. `gcpkg add/remove` rewrites the
    -- managed dependency block without dropping inner build-system declarations.
    out[#out + 1] = ""
    out[#out + 1] = "# Inner build systems managed by gcpkg (auto or any registered plugin from `gcpkg systems`)."
    if y.system ~= nil then
        out[#out + 1] = "system: " .. (type(y.system) == "table" and json.encode(y.system) or scalar(y.system))
    end
    if y.systems ~= nil then out[#out + 1] = "systems: " .. json.encode(render_list(y.systems)) end
    if y.install_prefix ~= nil then out[#out + 1] = "install_prefix: " .. scalar(y.install_prefix) end
    if y.build_dir ~= nil then out[#out + 1] = "build_dir: " .. scalar(y.build_dir) end
    if type(y.commands) == "table" then
        out[#out + 1] = "commands: " .. json.encode(y.commands)
    end
    if type(y.projects) == "table" then
        out[#out + 1] = "projects: " .. json.encode(y.projects)
    end
    return table.concat(out, "\n") .. "\n"
end

-- Replace ONLY the managed block when present; otherwise normalise the file
-- (keeps project/version/features, drops comments -- `gcpkg add` tells you).
function M.set_dependencies(path, deps, fallbackName)
    local text = fs.read(path)
    local normalized = false
    -- util.lines() drops blank lines; split() preserves them so editing the
    -- managed block does not silently compact the rest of gcpkg.yaml.
    local lines = text and util.split(text, "\n") or {}
    local s, e
    for i, line in ipairs(lines) do
        if util.trim(line) == M.DEP_START then
            s = i
        elseif util.trim(line) == M.DEP_END then
            e = i
        end
    end
    local result
    if s and e and e > s then
        local block = dependencies_block(deps)
        result = {}
        for i = 1, s - 1 do
            result[#result + 1] = lines[i]
        end
        for _, line in ipairs(block) do
            result[#result + 1] = line
        end
        for i = e + 1, #lines do
            result[#result + 1] = lines[i]
        end
    else
        local y = text and M.read_yaml(path) or {}
        y.dependencies = deps
        result = util.split(render(y, fallbackName), "\n")
        normalized = true
    end
    while #result > 0 and result[#result] == "" do
        table.remove(result)
    end
    fs.mkdirs(util.dirname(path))
    fs.write(path, table.concat(result, "\n") .. "\n")
    return normalized
end

function M.set_global_dependencies(storeRoot, deps)
    local path = M.global_yaml_path(storeRoot)
    if not fs.isfile(path) then
        local head = {
            "schema: 1",
            "# Global (public) dependencies: `gcpkg add -g NAME`. A project only",
            "# inherits these when its gcpkg.yaml sets inherit_global: true.",
        }
        for _, line in ipairs(dependencies_block({})) do
            head[#head + 1] = line
        end
        fs.mkdirs(util.dirname(path))
        fs.write(path, table.concat(head, "\n") .. "\n")
    end
    return M.set_dependencies(path, deps, "global")
end

--------------------------------------------------------------------------------
-- port scaffolding (also used by `gcpkg port new`)

function M.scaffold_port(dir, name, sourceDir)
    fs.mkdirs(dir)
    if sourceDir and fs.isfile(util.join(sourceDir, "build.lua")) then
        fs.copy(util.join(sourceDir, "build.lua"), util.join(dir, "build.lua"))
        if fs.isfile(util.join(sourceDir, "features.yaml")) then
            fs.copy(util.join(sourceDir, "features.yaml"), util.join(dir, "features.yaml"))
        else
            fs.write(util.join(dir, "features.yaml"),
                     string.format(PORT_FEATURES_TEMPLATE, name, name, name, name))
        end
        return "copied from " .. sourceDir
    end
    fs.write(util.join(dir, "build.lua"),
             string.format(PORT_TEMPLATE, name, name))
    fs.write(util.join(dir, "features.yaml"),
             string.format(PORT_FEATURES_TEMPLATE, name, name, name, name))
    return "new private port (edit source url/sha256 in features.yaml)"
end

--------------------------------------------------------------------------------
-- versions

function M.available_versions(dir)
    local ok, spec = pcall(port.load, dir)
    if not ok or type(spec) ~= "table" then
        return {}, nil
    end
    local fspec = port.features_file(dir) or {}
    local default = spec.version and tostring(spec.version) or nil
    local out = {}
    if default then
        out[default] = {
            version = default, default = true, origin = "build.lua",
            source = spec.source,
        }
    end
    for v, def in pairs(fspec.versions or {}) do
        local key = tostring(v)
        local src = type(spec.source) == "table" and util.deepcopy(spec.source) or {}
        if type(def) == "table" then
            if type(def.source) == "table" then
                src = util.merge(src, def.source)
            elseif def.url or def.sha256 then
                src = util.merge(src, { url = def.url, sha256 = def.sha256 })
            end
        end
        out[key] = {
            version = key, default = (key == default), origin = "features.yaml",
            source = src, dependencies = type(def) == "table" and def.dependencies or nil,
        }
    end
    return out, default
end

function M.validate_version(name, wanted, roots, opts)
    opts = opts or {}
    if not wanted then
        return
    end
    if tostring(name):find(":") then
        return
    end
    local dir = port.find(name, roots)
    if not dir then
        if opts.url or opts.git or opts.path then
            return
        end
        error("port '" .. name .. "' not found; use `gcpkg add --local " .. name ..
              "` to scaffold a project-private port, or pass --url=/--git= for an inline package")
    end
    local ok, spec = pcall(port.load, dir)
    if not ok or type(spec) ~= "table" then
        return
    end
    local fspec = port.features_file(dir) or {}
    local portOpts = {}
    if opts.url or opts.git or opts.path then
        portOpts.source = { url = opts.url, git = opts.git, ref = opts.ref, dir = opts.path }
    end
    local res = versionMod.resolve(name, spec, fspec, wanted, portOpts, {
        strict_versions = opts.strict_versions,
    })
    return res
end

function M.describe_versions(name, roots)
    local dir = port.find(name, roots)
    if not dir then
        error("port '" .. name .. "' not found")
    end
    local available, default = M.available_versions(dir)
    local ok, spec = pcall(port.load, dir)
    local fspec = port.features_file(dir) or {}
    local log = require("gcpkg.log")
    log.step("versions of " .. name .. " (port: " .. dir .. "):")
    for _, v in ipairs(util.keys(available)) do
        local e = available[v]
        local src = type(e.source) == "table" and (e.source.url or e.source.git or e.source.dir) or "-"
        log.info(string.format("  %s %-10s %-14s %s",
            (v == default) and "*" or " ", v, "[" .. e.origin .. "]", tostring(src)))
    end
    if next(available) == nil then
        log.info("  (no version declared)")
    end
    if ok and type(spec) == "table" then
        local tmpl, kind = versionMod.template_info(spec, fspec)
        if tmpl then
            log.info("  dynamic   : ANY version supported [" .. kind .. "] -> " .. tmpl)
            log.info("              example: gcpkg add " .. name .. "@<VERSION>")
        else
            log.info("  dynamic   : pass custom `url:` or `git:` in gcpkg.yaml `options:`")
        end
    end
    return available
end

--------------------------------------------------------------------------------
-- new / add / remove / list

function M.new_project(dir, name)
    dir = util.abs(dir)
    name = name or util.basename(dir)
    if fs.isfile(util.join(dir, "gcpkg.yaml")) then
        error("project already exists: " .. dir)
    end
    if not name:match("^[%w_%-%.]+$") then
        error("invalid project name: " .. name)
    end
    fs.mkdirs(dir)
    fs.mkdirs(util.join(dir, "src"))
    fs.mkdirs(util.join(dir, LOCAL_PORTS_DIR))
    fs.write(util.join(dir, "gcpkg.lua"),
             string.format(PROJECT_LUA_TEMPLATE, name, name))
    fs.write(util.join(dir, "gcpkg.yaml"), render({}, name))
    fs.write(util.join(dir, "src", "main.c"), string.format(MAIN_C_TEMPLATE, name))
    fs.write(util.join(dir, LOCAL_PORTS_DIR, "README.md"), LOCAL_PORTS_README)
    fs.write(util.join(dir, ".gitignore"), PROJECT_GITIGNORE)
    return dir
end

-- Effective dependency list for a project: gcpkg.lua + gcpkg.yaml + opted-in
-- global dependencies. Duplicates (same name) keep the FIRST, project wins.
function M.effective_dependencies(projectDir, y, storeRoot, luaSpec)
    local out, seen = {}, {}
    local function push(spec)
        local name = M.dep_name(spec)
        if not seen[name] then
            seen[name] = true
            out[#out + 1] = M.dep_string(spec)
        end
    end
    for _, d in ipairs((luaSpec or {}).dependencies or {}) do
        push(d)
    end
    for _, d in ipairs(M.dependencies(y)) do
        push(d)
    end
    for _, d in ipairs(M.global_dependencies(storeRoot, y.inherit_global)) do
        push(d)
    end
    return out
end

function M.add(projectDir, specs, opts)
    opts = opts or {}
    local roots = opts.roots or {}
    local target, fallback
    if opts.global then
        target = M.global_yaml_path(opts.storeRoot)
        fallback = "global"
        projectDir = nil
    else
        if not projectDir then
            error("not inside a gcpkg project (no gcpkg.yaml found); run `gcpkg new DIR` first")
        end
        target = util.join(projectDir, "gcpkg.yaml")
        fallback = util.basename(projectDir)
    end
    local y = M.read_yaml(target) or {}
    local deps = M.dependencies(y)
    local log = require("gcpkg.log")
    for _, raw in ipairs(specs) do
        local name, wanted = M.dep_name(raw), M.dep_version(raw)
        -- A brand-new private port has no declared versions yet; the user fills
        -- in build.lua/features.yaml. Public ports validate or derive version URLs.
        local vres = nil
        if not opts.local_port then
            vres = M.validate_version(name, wanted, roots, opts)
        end
        local dep = M.dep_string(raw)
        local replaced = false
        for i, old in ipairs(deps) do
            if M.dep_name(old) == name then
                deps[i] = dep
                replaced = true
                break
            end
        end
        if not replaced then
            deps[#deps + 1] = dep
        end
        local scope
        if opts.local_port then
            scope = "project (private port)"
        elseif name:find(":") then
            scope = "backend"
        elseif opts.url or opts.git or opts.path then
            scope = "inline"
        else
            scope = M.scope_of(port.find(name, roots), projectDir)
        end
        if opts.local_port and not opts.global then
            local dst = util.join(projectDir, LOCAL_PORTS_DIR, name)
            local src = port.find(name, roots)
            if fs.isfile(util.join(dst, "build.lua")) then
                log.info("private port already exists: " .. dst)
            else
                local how = M.scaffold_port(dst, name, src)
                log.step("created project-private port " .. dst .. " (" .. how .. ")")
            end
            if wanted then
                log.warn("private port " .. name .. ": declare " .. wanted ..
                         " in " .. util.join(dst, "features.yaml") .. " `versions:`")
            end
        end
        local extraNote = replaced and " (replaced previous version)" or ""
        if vres and vres.derived and type(vres.source) == "table" and vres.source.url then
            extraNote = extraNote .. " [derived: " .. vres.source.url .. "]"
        end
        log.info(string.format("added %-24s scope=%s%s", dep, scope, extraNote))
    end
    -- If --url / --git / --path / --ref were supplied on `gcpkg add`, persist
    -- them in `options:<name>` in gcpkg.yaml so builds are self-contained.
    if not opts.global and (opts.url or opts.git or opts.path or opts.ref) and #specs == 1 then
        local name = M.dep_name(specs[1])
        local cur = M.read_yaml(target) or {}
        cur.dependencies = deps
        cur.options = type(cur.options) == "table" and cur.options or {}
        local entry = type(cur.options[name]) == "table" and cur.options[name] or {}
        if opts.url then entry.url = opts.url end
        if opts.git then entry.git = opts.git end
        if opts.ref then entry.ref = opts.ref end
        if opts.path then entry.dir = opts.path end
        cur.options[name] = entry
        fs.write(target, render(cur, fallback))
        M.write_lock_from_yaml(projectDir, target, M.read_yaml(target), opts)
        return deps
    end
    local normalized
    if opts.global then
        normalized = M.set_global_dependencies(opts.storeRoot, deps)
    else
        normalized = M.set_dependencies(target, deps, fallback)
    end
    if normalized then
        log.warn("normalised " .. target .. " (comments outside the managed block were dropped)")
    end
    M.write_lock_from_yaml(projectDir, target, M.read_yaml(target), opts)
    return deps
end

function M.remove(projectDir, specs, opts)
    opts = opts or {}
    local target, fallback
    if opts.global then
        target = M.global_yaml_path(opts.storeRoot)
        fallback = "global"
        projectDir = nil
    else
        if not projectDir then
            error("not inside a gcpkg project (no gcpkg.yaml found)")
        end
        target = util.join(projectDir, "gcpkg.yaml")
        fallback = util.basename(projectDir)
    end
    local y = M.read_yaml(target) or {}
    local deps = M.dependencies(y)
    local log = require("gcpkg.log")
    for _, raw in ipairs(specs) do
        local name = M.dep_name(raw)
        local kept = {}
        for _, d in ipairs(deps) do
            if M.dep_name(d) ~= name then
                kept[#kept + 1] = d
            else
                log.info("removed " .. d)
            end
        end
        deps = kept
    end
    if opts.global then
        M.set_global_dependencies(opts.storeRoot, deps)
    else
        M.set_dependencies(target, deps, fallback)
    end
    M.write_lock_from_yaml(projectDir, target, M.read_yaml(target), opts)
    return deps
end

function M.list(projectDir, opts)
    opts = opts or {}
    local log = require("gcpkg.log")
    local target = util.join(projectDir, "gcpkg.yaml")
    local y = M.read_yaml(target) or {}
    local deps = M.dependencies(y)
    local global = M.dependencies(M.read_yaml(M.global_yaml_path(opts.storeRoot)))
    local roots = opts.roots or {}
    log.step("project " .. tostring(y.project or util.basename(projectDir)) ..
             " (" .. projectDir .. ")")
    log.info("  inherit_global : " .. tostring(y.inherit_global == true))
    log.info("  port roots     : " .. tostring(#roots))
    log.info("  dependencies   : " .. #deps .. " (project-specific)")
    local projOpts = optionsMod.from_project(y, M.load_lua_spec(projectDir), nil)
    for _, d in ipairs(deps) do
        local name = M.dep_name(d)
        local dir = not name:find(":") and port.find(name, roots) or nil
        local avail, default = {}, nil
        local spec, fspec = nil, {}
        if dir then
            avail, default = M.available_versions(dir)
            local ok, s = pcall(port.load, dir)
            if ok and type(s) == "table" then spec = s end
            fspec = port.features_file(dir) or {}
        end
        local po = optionsMod.for_port(projOpts, name)
        local v = po.version or M.dep_version(d)
        local resolved = v or default or "?"
        local scope
        if name:find(":") then
            scope = "backend"
        elseif dir then
            scope = M.scope_of(dir, projectDir)
        elseif po.source and (po.source.url or po.source.git or po.source.dir) then
            scope = "inline"
        else
            scope = "missing"
        end
        log.info(string.format("    - %-24s version=%-10s %-8s port=%s", d,
            tostring(resolved), "[" .. scope .. "]",
            tostring(dir or (scope == "inline" and "(inline)" or (scope == "backend" and "(backend)" or "NOT FOUND")))))
        if v and dir and not avail[v] and v ~= default then
            local okRes, vres = pcall(versionMod.resolve, name, spec, fspec, v, po, {})
            if okRes and vres and type(vres.source) == "table" and (vres.source.url or vres.source.git) then
                log.info("      source (" .. vres.origin .. "): " .. tostring(vres.source.url or vres.source.git))
            else
                log.warn("      requested version " .. v .. " cannot be resolved automatically (supply url:/git: in options:)")
            end
        end
        if optionsMod.has_build_overrides(po) then
            log.info("      options: " .. json.encode(optionsMod.build_subset(po)))
        end
    end
    log.info("  global deps    : " .. #global ..
             (y.inherit_global == true and " (inherited)" or " (not inherited)"))
    for _, d in ipairs(global) do
        log.info("    - " .. d)
    end
    local locked = M.read_lock(projectDir)
    if locked then
        log.info("  lock           : " .. M.lock_path(projectDir) ..
                 " (" .. #(locked.resolved or {}) .. " resolved libraries)")
        for _, r in ipairs(locked.resolved or {}) do
            log.info(string.format("    = %-24s %-8s compdb=%s", r.key or "?",
                "[" .. (r.scope or "?") .. "]", tostring(r.compdb_entries or 0)))
        end
    else
        log.info("  lock           : (none yet; build or install the project)")
    end
end

--------------------------------------------------------------------------------
-- lock file

function M.lock_path(projectDir)
    return util.join(projectDir, "gcpkg.lock")
end

-- json.encode() emits {} for an empty Lua table; a lock's `resolved` field
-- is conceptually a list, so keep it as [] for readers and diff tools.
local function encode_lock(value)
    local text = json.encode(value, true)
    if #(value.resolved or {}) == 0 then
        text = text:gsub('"resolved": {}', '"resolved": []')
    end
    return text .. "\n"
end

function M.read_lock(projectDir)
    local text = fs.read(M.lock_path(projectDir))
    if not text then
        return nil
    end
    local ok, value = pcall(json.decode, text)
    if ok and type(value) == "table" then
        return value
    end
    return nil
end

-- Locks are meant to be committed, so keep machine-local paths portable:
-- inside the project -> ./..., under $HOME -> ~/...
local function portable(p, projectDir)
    if type(p) ~= "string" then
        return p
    end
    if projectDir and util.startswith(p, projectDir .. "/") then
        return "./" .. p:sub(#projectDir + 2)
    end
    local home = gcpkg.sys.getenv("HOME")
    if home and util.startswith(p, home .. "/") then
        return "~/" .. p:sub(#home + 2)
    end
    return p
end

-- Persist one or more `-o PORT:KEY=VAL` options into `<project>/gcpkg.yaml`.
function M.set_options(projectDir, specs, opts)
    opts = opts or {}
    if not projectDir then
        error("not inside a gcpkg project (no gcpkg.yaml found); run `gcpkg new DIR` first")
    end
    local target = util.join(projectDir, "gcpkg.yaml")
    local y = M.read_yaml(target) or {} or {}
    y.options = type(y.options) == "table" and y.options or {}
    local patch = {}
    for _, s in ipairs(specs or {}) do
        optionsMod.add_cli(patch, s)
    end
    for portName, def in pairs(patch) do
        local merged = optionsMod.merge_port(
            optionsMod.normalize_port(y.options[portName]),
            def
        )
        if type(merged.custom) == "table" then
            for ck, cv in pairs(merged.custom) do
                merged[ck] = cv
            end
            merged.custom = nil
        end
        y.options[portName] = merged
    end
    fs.write(target, render(y, util.basename(projectDir)))
    M.write_lock_from_yaml(projectDir, target, M.read_yaml(target), opts)
    return y.options
end

local function describe_manifests(ordered, roots, projectDir)
    local out = {}
    for _, m in ipairs(ordered or {}) do
        local dir = port.find(m.name, roots)
        out[#out + 1] = {
            name = m.name, version = m.version, key = m.key,
            variant = m.variant,
            abi_tag = m.abi_tag,
            abi_surface = m.abi_surface,
            compat_ring = m.compat_ring,
            abi = m.abi,
            deps = m.deps,
            fingerprint = m.fingerprint,
            scope = dir and M.scope_of(dir, projectDir) or (m.external and "backend" or "inline"),
            port_dir = portable(dir, projectDir),
            source = m.source,
            options = m.options,
            compdb_entries = m.compdb_entries or 0,
            prefix = portable(m.prefix, projectDir),
        }
    end
    return out
end

--- Verify that the current resolved dependency closure matches an existing
--- committed `gcpkg.lock` (deterministic `--frozen-lockfile` hash check).
function M.verify_lock(projectDir, ordered, abiProfile)
    local locked = M.read_lock(projectDir)
    if not locked or locked.pending == true then
        error("gcpkg: --frozen-lockfile requested, but no finalized gcpkg.lock exists in " .. tostring(projectDir), 0)
    end
    local lockedByName = {}
    for _, r in ipairs(locked.resolved or {}) do
        lockedByName[tostring(r.name)] = r
    end
    local resolvedByName = {}
    local diffs = {}
    if type(abiProfile) == "table" and type(locked.abi_profile) == "table" then
        for _, k in ipairs({ "os", "arch", "libc", "cxx_stdlib", "cxx11_abi", "isa" }) do
            if locked.abi_profile[k] ~= nil and abiProfile[k] ~= nil and
               tostring(locked.abi_profile[k]) ~= tostring(abiProfile[k]) then
                diffs[#diffs + 1] = string.format("  ~ abi.%s drift: locked=%s != active=%s",
                    k, tostring(locked.abi_profile[k]), tostring(abiProfile[k]))
            end
        end
    end
    for _, m in ipairs(ordered or {}) do
        local nm = tostring(m.name)
        resolvedByName[nm] = true
        local exp = lockedByName[nm]
        if not exp then
            diffs[#diffs + 1] = "  + unexpected dependency '" .. nm .. "' (key=" .. tostring(m.key) .. ")"
        elseif exp.key ~= m.key then
            diffs[#diffs + 1] = string.format("  ~ '%s' slot drift: locked=%s != resolved=%s",
                nm, tostring(exp.key), tostring(m.key))
        elseif exp.fingerprint and m.fingerprint and exp.fingerprint ~= m.fingerprint then
            diffs[#diffs + 1] = string.format("  ~ '%s' fingerprint drift (build recipe/options/ABI changed)", nm)
        end
    end
    for _, nm in ipairs(util.keys(lockedByName)) do
        if not resolvedByName[nm] then
            diffs[#diffs + 1] = "  - missing locked dependency '" .. nm .. "' (key=" .. tostring(lockedByName[nm].key) .. ")"
        end
    end
    if #diffs > 0 then
        error("gcpkg: --frozen-lockfile verification failed against " .. M.lock_path(projectDir)
              .. ":\n" .. table.concat(diffs, "\n")
              .. "\n  fix: run `gcpkg install` (without --frozen-lockfile) to refresh gcpkg.lock", 0)
    end
    return true
end

function M.write_lock(projectDir, y, cfg, ordered, luaSpec)
    if not projectDir then
        return
    end
    local deps = M.effective_dependencies(projectDir, y,
        cfg.store and cfg.store.root, luaSpec)
    local roots = cfg.ports or port.get_roots()
    local tc = require("gcpkg.toolchain")
    local hfMod = require("gcpkg.host_facts")
    local hf = hfMod.collect({ skip_gpu = true })
    local activeAbi = tc.abi_profile(hf)
    local slotKeys = {}
    for _, m in ipairs(ordered or {}) do
        slotKeys[#slotKeys + 1] = tostring(m.key or "")
    end
    local storeMod = require("gcpkg.store")
    local value = {
        schema = 2,
        project = y.project or util.basename(projectDir),
        abi_profile = activeAbi,
        host_profile = hfMod.compact(hf),
        dependencies = deps,
        inherit_global = y.inherit_global == true,
        ports = util.map(cfg.ports or {}, function(r)
            return portable(r, projectDir)
        end),
        store = portable(cfg.store and cfg.store.root, projectDir),
        resolved = describe_manifests(ordered, roots, projectDir),
        closure_hash = optionsMod.short_hash(storeMod.fingerprint(slotKeys)),
        fingerprint = storeMod.fingerprint(util.concat(deps, slotKeys)),
    }
    fs.write(M.lock_path(projectDir), encode_lock(value))
    return value
end

-- `add` / `remove` invalidate the lock: keep the desired dependency list,
-- drop the resolved set until the next build/install.
function M.write_lock_from_yaml(projectDir, target, y, opts)
    if not projectDir then
        return
    end
    local value = {
        schema = 2,
        project = y.project or util.basename(projectDir),
        dependencies = M.effective_dependencies(projectDir, y, opts.storeRoot),
        inherit_global = y.inherit_global == true,
        ports = util.map(opts.roots or {}, function(r)
            return portable(r, projectDir)
        end),
        resolved = {},
        pending = true,
    }
    fs.write(M.lock_path(projectDir), encode_lock(value))
    return value
end

-- Load gcpkg.lua of a project without requiring gcpkg.project (no cycle).
function M.load_lua_spec(projectDir)
    local path = util.join(projectDir, "gcpkg.lua")
    if not fs.isfile(path) then
        return {}
    end
    local ok, spec = pcall(gcpkg.sys.loadchunk, path)
    if ok and type(spec) == "table" then
        return spec
    end
    return {}
end

-- `gcpkg install` with no argument: install a project's declared libraries
-- only (no project sources), then refresh its lock file.
function M.install_project(projectDir, cfg)
    local y = M.read_yaml(util.join(projectDir, "gcpkg.yaml")) or {}
    local luaSpec = M.load_lua_spec(projectDir)
    local tc = require("gcpkg.toolchain")
    local prevTc = tc.with_project_abi(y.abi, y.toolchain)
    local okRun, resOrErr = pcall(function()
        -- Precedence: gcpkg.yaml features first, CLI `-f` requests last (CLI wins).
        local requests = {}
        local fromYaml = features.from_yaml(y)
        for _, portName in ipairs(util.keys(fromYaml)) do
            local entry = fromYaml[portName]
            for _, f in ipairs(entry.enable or {}) do
                features.add_request(requests, portName .. ":" .. f)
            end
            for _, f in ipairs(entry.disable or {}) do
                features.add_request(requests, "-" .. portName .. ":" .. f)
            end
        end
        for _, portName in ipairs(util.keys(cfg.requests or {})) do
            local entry = cfg.requests[portName]
            local prefix = (portName == "*") and "" or (portName .. ":")
            for _, f in ipairs(entry.enable or {}) do
                features.add_request(requests, prefix .. f)
            end
            for _, f in ipairs(entry.disable or {}) do
                features.add_request(requests, "-" .. prefix .. f)
            end
        end
        local roots = M.roots(projectDir, cfg.ports or port.get_roots(), y)
        local mergedOpts = optionsMod.from_project(y, luaSpec, cfg.options)
        local sub = util.merge(cfg, {
            requests = requests,
            ports = roots,
            options = mergedOpts,
            project_dir = projectDir,
            strict_versions = cfg.strict_versions or y.strict_versions == true,
        })
        local deps = M.effective_dependencies(projectDir, y,
            cfg.store and cfg.store.root, luaSpec)
        local log = require("gcpkg.log")
        local manifests = {}
        for _, d in ipairs(deps) do
            manifests[#manifests + 1] = port.install_or_backend(d, sub)
        end
        local ordered = port.transitive(manifests, cfg.store)
        local hf = require("gcpkg.host_facts").collect({ skip_gpu = true })
        local activeAbi = tc.abi_profile(hf)
        local compatMod = require("gcpkg.compat")
        local check = compatMod.check_graph(ordered, activeAbi, hf, {
            project_name = y.project or util.basename(projectDir),
        })
        if not check.ok then
            error(compatMod.format_report(check, "dependency compatibility check failed for " .. tostring(y.project or projectDir)), 0)
        end
        if cfg.frozen_lockfile or y.frozen_lockfile == true then
            M.verify_lock(projectDir, ordered, activeAbi)
        end
        M.write_lock(projectDir, y, sub, ordered, luaSpec)
        log.step(#deps .. " project dependencies installed; " ..
                 "lock written to " .. M.lock_path(projectDir))
        return ordered
    end)
    tc.restore(prevTc)
    if not okRun then
        error(resOrErr, 0)
    end
    return resOrErr
end

return M
