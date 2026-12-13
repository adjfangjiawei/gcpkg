local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
local optionsMod = require("gcpkg.options")
local yaml = require("gcpkg.yaml")
local _ruleDir = _G.GCPKG_RULE_DIR
local _bsMeta = nil
local function bs_meta()
    if _bsMeta then return _bsMeta end
    if _ruleDir then
        local p = util.join(_ruleDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.build_system) == "table" then
                _bsMeta = parsed.build_system
                return _bsMeta
            end
        end
    end
    _bsMeta = {}
    return _bsMeta
end
local M = {}

local function ensure_configure(o)
    local exec = o.exec or gcpkg.exec
    local configurePath = o.configure or util.join(o.src, "configure")
    if fs.isfile(configurePath) then
        return configurePath
    end
    -- Git/GitHub tag archives often ship configure.ac or autogen.sh without a
    -- pre-generated ./configure script. Bootstrap automatically when needed.
    local autogen = util.join(o.src, "autogen.sh")
    if fs.isfile(autogen) then
        exec({ "sh", autogen }, { cwd = o.src, log = o.log, env = util.merge(o.env or {}, { NOCONFIGURE = "1" }) })
    elseif fs.isfile(util.join(o.src, "configure.ac")) or fs.isfile(util.join(o.src, "configure.in")) then
        exec({ "autoreconf", "-fi" }, { cwd = o.src, log = o.log, env = o.env })
    end
    return configurePath
end

function M.configure(o)
    local exec = o.exec or gcpkg.exec
    local cwd = o.cwd or o.src
    local configurePath = ensure_configure(o)
    local raw = { "--prefix=" .. (o.prefix or "/usr/local") }
    for _, a in ipairs(o.args or {}) do
        raw[#raw + 1] = tostring(a)
    end
    for _, a in ipairs(toolchain.autotools_args()) do
        raw[#raw + 1] = a
    end
    local deduped = optionsMod.dedup_configure_args(raw)
    local cmd = { configurePath }
    for _, a in ipairs(deduped) do
        cmd[#cmd + 1] = a
    end
    exec(cmd, { cwd = cwd, log = o.log, env = o.env })
end

-- WSL/Windows mounts can give release-tarball generated files an mtime older
-- than configure.ac / Makefile.am. Without this, `make` tries to regenerate
-- them with a versioned aclocal/automake that is not installed as a system
-- package. Touch only generated files, never their .ac/.am/.m4 sources.
function M.fix_timestamps(o)
    local exec = o.exec or gcpkg.exec
    local fs = require("gcpkg.fs")
    local src = o.src
    if not (fs.isfile(util.join(src, "aclocal.m4")) or
            fs.isfile(util.join(src, "Makefile.in"))) then
        return
    end
    local script = util.join(src, ".gcpkg-autotools-timestamps.sh")
    fs.write(script, [=[
#!/bin/sh
set -e
cd "$1" || exit 1
find . -type f \( -name 'aclocal.m4' -o -name 'configure' \
     -o -name 'config.h.in' -o -name 'config-h.in' -o -name 'config.h.in~' -o -name 'Makefile.in' \
     -o -name 'config.guess' -o -name 'config.sub' -o -name 'ltmain.sh' \
     -o -name 'missing' -o -name 'compile' -o -name 'depcomp' \
     -o -name 'install-sh' -o -name 'test-driver' -o -name 'mkinstalldirs' \
     \) -exec touch {} +
for f in aclocal.m4 configure config.h.in; do
    if [ -f "$f" ]; then
        touch "$f"
    fi
done
find . -name 'Makefile.in' -exec touch {} +
# Keep pre-shipped man pages and info docs newer than configure/Makefile.in so
# GNU autotools tarballs (m4, autoconf, bison, flex, gawk) never invoke host
# help2man or makeinfo to regenerate already-shipped documentation.
find . -type f \( -name '*.1' -o -name '*.3' -o -name '*.info' -o -name '*.info-*' \) -exec touch {} +
# Some autotools release tarballs ship PlantUML documentation sources without
# the generated SVG files, and their doc Makefile has an unconditional all
# target that invokes plantuml. Create the generated placeholders here (after
# configure, before make) rather than taking a Java/system-package dependency.
find . -type f -name '*.puml' -print | while IFS= read -r f; do
    svg=${f%.puml}.svg
    if [ ! -f "$svg" ]; then
        : > "$svg"
    fi
    touch "$svg"
done
]=])
    exec({ "bash", script, src },
         { cwd = src, log = o.log, env = o.env })
end

function M.all(o)
    M.configure(o)
    M.fix_timestamps(o)
    local make = require("gcpkg.build.make")
    local base = util.merge(o, { cwd = o.cwd or o.src })
    make.run(util.merge(base, { targets = o.targets or {} }))
    make.run(util.merge(base, { targets = { o.install_target or "install" } }))
    return {}
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.autotools or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local cfgArgs = type(cfg.args) == "function" and cfg.args(ctx) or cfg.args or {}
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfgArgs), h.feature_args or {}, mopts.override_args or {})
    local lf = (bs_meta().linkage_flags or {})[h.linkage]
    for _, flag in ipairs(lf or {}) do
        rawArgs[#rawArgs + 1] = flag
    end
    if opt.pic == true then
        rawArgs[#rawArgs + 1] = "--with-pic"
    elseif opt.pic == false then
        rawArgs[#rawArgs + 1] = "--without-pic"
    end
    local args = h.options.apply_args(rawArgs, opt)
    args = util.concat(args, require("gcpkg.triplet").autotools_args({
        cc = ctx.env.CC,
        cxx = ctx.env.CXX,
        cpp = ctx.env.CPP,
        lib_facts = cfg.lib_facts,
    }))
    local vars = util.merge(
        mopts.vars or {},
        type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
        mopts.override_vars or {},
        opt.vars or {}
    )
    return M.all {
        src = srcDir,
        configure = cfg.configure and util.join(srcDir, cfg.configure) or nil,
        prefix = ctx.prefix,
        exec = ctx.exec,
        log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = h.with_build_type_env(ctx.env, h.build_type, nil),
        args = args,
        vars = vars,
        targets = opt.targets or cfg.targets,
        install_target = opt.install_target or cfg.install_target or "install",
    }
end

function M.toolchain_args()
    if not toolchain.is_cross() then return {} end
    return { "--host=" .. toolchain.parse_target(toolchain.target()).triple,
             "--build=" .. toolchain.host_triple() }
end

function M.cross_describe()
    local a = M.toolchain_args()
    if #a > 0 then return table.concat(a, " ") end
    return nil
end

function M.dependency_env(ordered, env, h)
    local dirs = {}
    for _, m in ipairs(ordered or {}) do
        if m.prefix then
            local d = util.join(m.prefix, "share", "aclocal")
            if fs.isdir(d) then dirs[#dirs + 1] = d end
        end
    end
    if #dirs > 0 then
        env.ACLOCAL_PATH = h.prepend_path(env.ACLOCAL_PATH or gcpkg.sys.getenv("ACLOCAL_PATH"), dirs)
    end
end

function M.inject_prepare(ictx)
    local f = ictx.flags
    local h = ictx.helpers
    local aclPath = h.colon(util.map(f.prefixes or {}, function(p) return util.join(p, "share", "aclocal") end))
    local envLines = {}
    if aclPath ~= "" then
        envLines[#envLines + 1] = "export ACLOCAL_PATH=" .. h.shquote(aclPath) .. "${ACLOCAL_PATH:+:$ACLOCAL_PATH}"
    end
    return {
        env = { ACLOCAL_PATH = h.appendVar("ACLOCAL_PATH", aclPath, ":") },
        env_lines = envLines,
    }
end

function M.detect_version(srcDir)
    local ac = fs.read(util.join(srcDir, "configure.ac"))
    if ac then
        return ac:match("AC_INIT%s*%([^,]+,%s*%[?([%d%.]+)%]?")
    end
    return nil
end

function M.relocatable_patterns()
    local rp = bs_meta().relocatable_patterns or {}
    return {
        subdirs = util.deepcopy(rp.subdirs or {}),
        extensions = util.deepcopy(rp.extensions or { "%.la$" }),
    }
end

function M.translate_option(def, val, isOverridden, res)
    local handled = false
    if def.enable then
        handled = true
        if def.type == "bool" then
            local flag = (val and "--enable-" or "--disable-") .. def.enable
            res.args[#res.args + 1] = flag
            if isOverridden then res.override_args[#res.override_args + 1] = flag end
        elseif val ~= nil and tostring(val) ~= "" then
            local flag = "--enable-" .. def.enable .. "=" .. tostring(val)
            res.args[#res.args + 1] = flag
            if isOverridden then res.override_args[#res.override_args + 1] = flag end
        end
    end
    if def.with then
        handled = true
        if def.type == "bool" then
            local flag = (val and "--with-" or "--without-") .. def.with
            res.args[#res.args + 1] = flag
            if isOverridden then res.override_args[#res.override_args + 1] = flag end
        elseif val ~= nil and tostring(val) ~= "" then
            local flag = "--with-" .. def.with .. "=" .. tostring(val)
            res.args[#res.args + 1] = flag
            if isOverridden then res.override_args[#res.override_args + 1] = flag end
        end
    end
    return handled
end

function M.describe_option(def)
    if def.enable then return "--enable-" .. tostring(def.enable) end
    if def.with then return "--with-" .. tostring(def.with) end
    return nil
end

function M.dedup_args(args)
    local lastIdx = {}
    local function keyOf(a)
        local s = tostring(a)
        local k = s:match("^%-%-enable%-([^=]+)") or s:match("^%-%-disable%-([^=]+)")
        if k then return "enable:" .. k end
        k = s:match("^%-%-with%-([^=]+)") or s:match("^%-%-without%-([^=]+)")
        if k then return "with:" .. k end
        k = s:match("^%-D([^:=]+)")
        if k then return "define:" .. k end
        return nil
    end
    for i, a in ipairs(args or {}) do
        local k = keyOf(a)
        if k then lastIdx[k] = i end
    end
    local out = {}
    for i, a in ipairs(args or {}) do
        local k = keyOf(a)
        if not k or lastIdx[k] == i then out[#out + 1] = a end
    end
    return out
end

return M
