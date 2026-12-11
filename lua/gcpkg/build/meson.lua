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

local function resolve_meson_bin(build)
    -- On WSL DrvFs (/mnt/*), Windows NTFS mtimes can be 10-100ms ahead of WSL's
    -- Linux clock, causing Debian's /usr/bin/meson check_clock_skew (>0.001s) to
    -- abort. Provide a store-local Python shim that relaxes check_clock_skew
    -- without touching host files.
    if build:match("^/mnt/[a-zA-Z]/") then
        local ok, storeRoot = pcall(function() return require("gcpkg.paths").store_root() end)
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
    local mesonBin = resolve_meson_bin(build)

    local configured = fs.isfile(util.join(build, "meson-private", "coredata.dat"))
    local setup = {
        mesonBin, "setup", build, src,
        "--prefix=" .. prefix,
        -- Without an explicit libdir Debian's meson installs into
        -- lib/x86_64-linux-gnu, which would break @LIBDIR@ in exports.
        "--libdir=" .. (o.libdir or "lib"),
        -- System components (systemd, dbus, util-linux, ...) otherwise try to
        -- write config into /etc and /var, which a non-root build cannot do.
        -- gcpkg installs into a self-contained prefix, so keep both there.
        "--sysconfdir=" .. (o.sysconfdir or util.join(prefix, "etc")),
        "--localstatedir=" .. (o.localstatedir or util.join(prefix, "var")),
        "--buildtype=" .. (o.buildtype or "debugoptimized"),
        "--wrap-mode=" .. (o.wrap_mode or "nodownload"),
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

return M
