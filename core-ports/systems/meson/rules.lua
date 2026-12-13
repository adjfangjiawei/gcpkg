-- Meson build support.
--
-- Meson is the build system of most Linux plumbing libraries (wayland,
-- libinput, libevdev, libdrm, xorgproto, xorg-server, systemd, ...). It emits
-- its own compile_commands.json, which gcpkg imports into the port manifest
-- alongside the intercept JSONL.
--
-- `options` is a Lua table of -Dkey=value pairs; `args` is a list of raw setup
-- arguments (useful for features.yaml, which can inject "-Dfoo=enabled").
-- A build directory that is already configured is reconfigured in place, so
-- --no-cache / a changed recipe works without deleting anything.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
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

local function dedup_meson_args(cmd)
    local seen, out = {}, {}
    for i = #cmd, 1, -1 do
        local a = tostring(cmd[i])
        local key = a:match("^%-D([^=]+)=")
        if not key then
            local longOpt = a:match("^%-%-([%w_%-]+)=")
            if longOpt then key = "--" .. longOpt end
        end
        if key then
            if not seen[key] then
                seen[key] = true
                table.insert(out, 1, a)
            end
        else
            table.insert(out, 1, a)
        end
    end
    return out
end

local function resolve_meson_bin(build, env)
    -- Prefer a store-managed meson (e.g. meson--mesonbuild 1.12.1, which already
    -- includes the WSL clock-skew patch) before falling back to host meson.
    local ok, storeRoot = pcall(function() return require("gcpkg.paths").store_root() end)
    if ok and storeRoot and storeRoot ~= "" then
        local storePrefix = storeRoot:gsub("/+$", "") .. "/"
        local pathStr = (type(env) == "table" and env.PATH) or gcpkg.sys.getenv("PATH") or ""
        for seg in pathStr:gmatch("[^:]+") do
            if seg:sub(1, #storePrefix) == storePrefix then
                local cand = util.join(seg, "meson")
                if fs.isfile(cand) then return cand end
            end
        end
    end
    -- On WSL DrvFs (/mnt/*), Windows NTFS mtimes can be 10-100ms ahead of WSL's
    -- Linux clock, causing Debian's /usr/bin/meson check_clock_skew (>0.001s) to
    -- abort. Provide a store-local Python shim that relaxes check_clock_skew
    -- without touching host files.
    if build:match("^/mnt/[a-zA-Z]/") then
        if ok and storeRoot and storeRoot ~= "" then
            local shim = util.join(storeRoot, "bin", "gcpkg-meson")
            if not fs.isfile(shim) then
                fs.mkdirs(util.dirname(shim))
                fs.write(shim, table.concat({
                    "#!/usr/bin/env python3",
                    "import os, shutil, sys",
                    "try:",
                    "    from mesonbuild import mesonmain",
                    "    from mesonbuild.backend import backends",
                    "    if hasattr(backends, 'Backend') and hasattr(backends.Backend, 'check_clock_skew'):",
                    "        backends.Backend.check_clock_skew = lambda self, file_list: None",
                    "    sys.exit(mesonmain.main())",
                    "except ImportError:",
                    "    m = shutil.which('meson')",
                    "    os.execv(m, [m] + sys.argv[1:])",
                }, "\n") .. "\n")
                gcpkg.exec({ "chmod", "755", shim }, { check = false })
            end
            return shim
        end
    end
    return "meson"
end

M.resolve_bin = resolve_meson_bin

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local src = o.src or error("meson.all: missing src")
    local build = util.abs(o.build_dir or util.join(src, "build"), src)
    local prefix = o.prefix or "/usr/local"
    local mesonBin = resolve_meson_bin(build, o.env)

    local configured = fs.isfile(util.join(build, "meson-private", "coredata.dat"))
    local bm = bs_meta()
    local setup = {
        mesonBin, "setup", build, src,
        "--prefix=" .. prefix,
        "--libdir=" .. (o.libdir or bm.default_libdir or "lib"),
        "--sysconfdir=" .. (o.sysconfdir or util.join(prefix, "etc")),
        "--localstatedir=" .. (o.localstatedir or util.join(prefix, "var")),
        "--buildtype=" .. (o.buildtype or bm.default_buildtype or "debugoptimized"),
        "--wrap-mode=" .. (o.wrap_mode or bm.default_wrap_mode or "nodownload"),
    }
    if configured then
        setup[#setup + 1] = "--reconfigure"
    end
    for _, k in ipairs(util.keys(o.options or {})) do
        setup[#setup + 1] = "-D" .. tostring(k) .. "=" .. tostring(o.options[k])
    end
    local hasCross = false
    for _, a in ipairs(o.args or {}) do
        setup[#setup + 1] = tostring(a)
        if tostring(a):match("^%-%-cross%-file") then hasCross = true end
    end
    if not hasCross then
        for _, a in ipairs(toolchain.meson_args()) do
            setup[#setup + 1] = tostring(a)
        end
    end

    exec(dedup_meson_args(setup), { cwd = src, log = o.log, env = o.env })
    local compileCmd = { mesonBin, "compile", "-C", build, "-j", tostring(o.jobs or gcpkg.sys.nproc()) }
    for _, a in ipairs(o.build_args or {}) do
        compileCmd[#compileCmd + 1] = tostring(a)
    end
    exec(compileCmd, { cwd = src, log = o.log, env = o.env })
    exec({ mesonBin, "install", "-C", build },
         { cwd = src, log = o.log, env = o.env })
    return { compdb_files = { util.join(build, "compile_commands.json") } }
end

local function mesonBuildType(bt)
    if not bt then return nil end
    local l = tostring(bt):lower()
    return (bs_meta().build_type_map or {})[l] or l
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.meson or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local recipeOptions = type(cfg.options) == "function" and cfg.options(ctx) or cfg.options or {}
    local options = util.merge(mopts.meson_options or {}, recipeOptions, mopts.override_meson_options or {})
    if cfg.auto_features then
        options.auto_features = cfg.auto_features
    end
    if h.linkage == "shared" or h.linkage == "static" or h.linkage == "both" then
        options.default_library = h.linkage
    end
    if opt.pic ~= nil then
        options.b_pic = opt.pic and "true" or "false"
    end
    for _, k in ipairs(opt.remove_options or {}) do
        options[tostring(k)] = nil
    end
    for k, v in pairs(opt.options or {}) do
        if v == false or v == "__unset__" then
            options[tostring(k)] = nil
        else
            options[tostring(k)] = tostring(v)
        end
    end

    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    for _, k in ipairs(util.keys(mopts.override_meson_options or {})) do
        args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(mopts.override_meson_options[k])
    end
    for _, k in ipairs(util.keys(opt.options or {})) do
        local v = opt.options[k]
        if v ~= false and v ~= "__unset__" then
            args[#args + 1] = "-D" .. tostring(k) .. "=" .. tostring(v)
        end
    end

    return M.all {
        src = srcDir,
        build_dir = ctx.build_dir,
        prefix = ctx.prefix,
        exec = ctx.exec,
        log = ctx.log,
        jobs = opt.jobs or cfg.jobs or ctx.jobs,
        env = ctx.env,
        options = options,
        args = args,
        build_args = opt.build_args,
        libdir = cfg.libdir,
        buildtype = mesonBuildType(h.build_type) or cfg.buildtype,
        wrap_mode = cfg.wrap_mode,
    }
end

-- Inner project/workspace build entrypoint: invoked generically by `inner.lua`.
function M.run_inner(ctx, opts, compdb, h)
    local files = ctx.inject.files
    local mesonArgs = { "--native-file=" .. files.meson }
    if toolchain.is_cross() and fs.isfile(files.cross_meson) then
        mesonArgs[#mesonArgs + 1] = "--cross-file=" .. files.cross_meson
    end
    local result = M.all {
        src = ctx.project_dir,
        build_dir = util.abs(opts.build_dir or ctx.build_dir or files.build_dir),
        prefix = files.install_prefix,
        exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
        env = ctx.env, libdir = "lib", wrap_mode = "nodownload",
        args = mesonArgs,
    }
    for _, p in ipairs(result.compdb_files or {}) do compdb[#compdb + 1] = p end
    h.collect_compdb(ctx, opts, compdb)
end

-- Dependency injection plugin hooks: invoked generically by `lua/gcpkg/inject.lua`.
local function mesonQuote(s)
    return "'" .. tostring(s):gsub("\\", "\\\\"):gsub("'", "\\'") .. "'"
end

local function mesonList(list)
    local out = {}
    for _, v in ipairs(util.uniq(list or {})) do out[#out + 1] = mesonQuote(v) end
    return "[" .. table.concat(out, ", ") .. "]"
end

function M.inject_prepare(ictx)
    local dir, h = ictx.dir, ictx.helpers
    local mesonFile = util.join(dir, "gcpkg-meson.ini")
    local crossFile = util.join(dir, "gcpkg-cross.ini")
    local wrapper = util.join(dir, "gcpkg-meson.sh")
    return {
        files = { meson = mesonFile, cross_meson = crossFile, meson_wrapper = wrapper },
        env = {
            GCPKG_MESON_NATIVE_FILE = mesonFile,
            GCPKG_MESON_CROSS_FILE = crossFile,
            MESON_NATIVE_FILE = mesonFile,
            MESON_CROSS_FILE = crossFile,
        },
        env_lines = {
            "export GCPKG_MESON_NATIVE_FILE=" .. h.shquote(mesonFile),
            "export GCPKG_MESON_CROSS_FILE=" .. h.shquote(crossFile),
            "export MESON_NATIVE_FILE=" .. h.shquote(mesonFile),
            "export MESON_CROSS_FILE=" .. h.shquote(crossFile),
        },
        make_vars = {
            GCPKG_MESON_NATIVE_FILE = mesonFile,
        },
    }
end

function M.inject_write(ictx)
    local f, files, h = ictx.flags, ictx.files, ictx.helpers
    local tcFlags = toolchain.flags()
    local cxxAbi = toolchain.cxx_abi_flags()
    local abiLd = toolchain.abi_link_flags()
    local ldFlags = toolchain.linker_flags()
    local cflags = util.uniq(util.concat(f.cflags, tcFlags))
    local cxxflags = util.uniq(util.concat(f.cflags, tcFlags, cxxAbi))
    local cLinkArgs = util.uniq(util.concat(f.link_args, tcFlags, ldFlags))
    local cppLinkArgs = util.uniq(util.concat(f.link_args, tcFlags, abiLd, ldFlags))
    local out = {
        "# Generated by gcpkg (systems/meson plugin) -- Meson native file.",
        "[built-in options]",
        "c_args = " .. mesonList(cflags),
        "cpp_args = " .. mesonList(cxxflags),
        "c_link_args = " .. mesonList(cLinkArgs),
        "cpp_link_args = " .. mesonList(cppLinkArgs),
        "pkg_config_path = " .. mesonList(f.pkgconfig_dirs),
        "cmake_prefix_path = " .. mesonList(f.prefixes),
        "prefix = " .. mesonQuote(files.install_prefix),
    }
    fs.write(files.meson, table.concat(out, "\n") .. "\n")
    if toolchain.is_cross() then
        toolchain.meson_file(files.cross_meson)
    else
        fs.write(files.cross_meson, "# Generated by gcpkg (systems/meson plugin) -- no cross build selected.\n")
    end
    local mesonCross = toolchain.is_cross() and (" --cross-file " .. h.shquote(files.cross_meson)) or ""
    h.write_wrapper(files.meson_wrapper,
        ". " .. h.shquote(files.env) .. "\nexec meson setup --native-file " .. h.shquote(files.meson) ..
        mesonCross .. " --prefix " .. h.shquote(files.install_prefix) .. " \"$@\"\n")
    return { executables = { files.meson_wrapper } }
end

-- Cross-file & args helpers (moved out of microkernel `toolchain.lua`).
function M.toolchain_cross_path()
    if not toolchain.is_cross() then return nil end
    return util.join(toolchain.state_dir(), "meson-" .. toolchain.safe_stem(toolchain.target()) .. ".ini")
end

function M.toolchain_lines()
    if not toolchain.is_cross() then
        return { "# Generated by gcpkg -- no cross build selected." }
    end
    local info = toolchain.parse_target(toolchain.target())
    local flags = toolchain.flags()
    local cList, cxxList, linkList = {}, {}, {}
    for _, flag in ipairs(flags) do
        cList[#cList + 1] = mesonQuote(flag)
        cxxList[#cxxList + 1] = mesonQuote(flag)
        linkList[#linkList + 1] = mesonQuote(flag)
    end
    for _, flag in ipairs(toolchain.cxx_abi_flags()) do cxxList[#cxxList + 1] = mesonQuote(flag) end
    for _, flag in ipairs(toolchain.linker_flags()) do linkList[#linkList + 1] = mesonQuote(flag) end
    for _, flag in ipairs(toolchain.abi_link_flags()) do linkList[#linkList + 1] = mesonQuote(flag) end
    local prefix = toolchain.cross_prefix()
    local pkgcfg = (prefix and prefix ~= "" and toolchain.path_has_program(prefix .. "pkg-config"))
                   and (prefix .. "pkg-config") or "pkg-config"
    return {
        "[binaries]",
        "c = " .. mesonQuote(toolchain.compiler_for_files("cc")),
        "cpp = " .. mesonQuote(toolchain.compiler_for_files("cxx")),
        "ar = " .. mesonQuote(toolchain.bintool("ar")),
        "strip = " .. mesonQuote(toolchain.bintool("strip")),
        "pkgconfig = " .. mesonQuote(pkgcfg),
        "[built-in options]",
        "c_args = [" .. table.concat(cList, ", ") .. "]",
        "cpp_args = [" .. table.concat(cxxList, ", ") .. "]",
        "c_link_args = [" .. table.concat(linkList, ", ") .. "]",
        "cpp_link_args = [" .. table.concat(linkList, ", ") .. "]",
        "[host_machine]",
        "system = " .. mesonQuote(info.system),
        "cpu_family = " .. mesonQuote(info.cpu_family),
        "cpu = " .. mesonQuote(info.cpu),
        "endian = " .. mesonQuote(info.endian),
    }
end

function M.toolchain_file(path)
    fs.mkdirs(util.dirname(path))
    fs.write(path, "# Generated by gcpkg Meson cross file. Do not edit.\n" ..
             table.concat(M.toolchain_lines(), "\n") .. "\n")
    return path
end

function M.toolchain_args(opts)
    if not toolchain.is_cross() then return {} end
    opts = opts or {}
    local path = opts.path or M.toolchain_cross_path()
    M.toolchain_file(path)
    return { "--cross-file=" .. path }
end

function M.toolchain_env(e)
    if toolchain.is_cross() then
        e.GCPKG_MESON_CROSS_FILE = M.toolchain_cross_path()
    end
end

function M.cross_describe()
    if toolchain.is_cross() then
        return M.toolchain_cross_path()
    end
    return nil
end

function M.detect_version(srcDir)
    local mb = fs.read(util.join(srcDir, "meson.build"))
    if mb then
        return mb:match("version%s*:%s*'([%d%.]+)'")
            or mb:match('version%s*:%s*"([%d%.]+)"')
    end
    return nil
end

function M.translate_option(def, val, isOverridden, res)
    if not def.meson then return false end
    local k = tostring(def.meson)
    local v
    if type(val) == "boolean" then
        v = val and tostring(def.on_value or "true") or tostring(def.off_value or "false")
    else
        v = tostring(val)
    end
    res.meson_options = res.meson_options or {}
    res.override_meson_options = res.override_meson_options or {}
    res.meson_options[k] = v
    if isOverridden then res.override_meson_options[k] = v end
    return true
end

function M.describe_option(def)
    if def.meson then return "-D" .. tostring(def.meson) .. "=..." end
    return nil
end

return M
