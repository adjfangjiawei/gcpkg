-- Install channel plugin: brew (Homebrew (macOS / Linuxbrew) install channel plugin)
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local execMod = require("gcpkg.exec")

local M = {
    name = "brew",
    kind = "os",
    platform = "macos/linux",
    bin = "brew",
}

local function validate_pkg(pkg)
    if type(pkg) ~= "string" or pkg == "" or pkg:match("^%-") or pkg:match("[%c%s]") then
        error("gcpkg channel '" .. M.name .. "': invalid package name: " .. tostring(pkg))
    end
    return pkg
end

function M.probe()
    local hostOs = gcpkg.sys.os()
    if hostOs == "windows" then
        return false, M.name .. " requires macos or linux (host: windows)"
    end
    if execMod.have(M.bin) then
        return true, M.bin .. " (" .. tostring(hostOs) .. ")"
    end
    return false, M.bin .. " not found"
end

function M.prefix()
    local ok, out, code = pcall(execMod.capture, { "brew", "--prefix" }, { toolchain = false })
    if ok and code == 0 and type(out) == "string" then
        local p = util.trim(out)
        if p ~= "" and fs.isdir(p) then return p end
    end
    for _, cand in ipairs({ "/opt/homebrew", "/home/linuxbrew/.linuxbrew", "/usr/local" }) do
        if fs.isdir(cand) then return cand end
    end
    return "/usr/local"
end

function M.install_cmd(pkg)
    return { "brew", "install", "--", validate_pkg(pkg) }
end

local function layout(pfx)
    local includes = fs.isdir(util.join(pfx, "include")) and { util.join(pfx, "include") } or {}
    local libdirs = fs.isdir(util.join(pfx, "lib")) and { util.join(pfx, "lib") } or {}
    local binaries = fs.isdir(util.join(pfx, "bin")) and { util.join(pfx, "bin") } or {}
    return includes, libdirs, binaries
end

function M.install(pkg, opts)
    opts = opts or {}
    pkg = validate_pkg(pkg)
    local ok, detail = M.probe()
    if not ok then
        error("gcpkg channel '" .. M.name .. "' unavailable on this host (" .. tostring(detail) .. ")")
    end
    local execFn = opts.exec or execMod.run
    if not opts.skip_install then
        execFn(M.install_cmd(pkg), { log = opts.log, env = opts.env, toolchain = false })
    end
    local pfx = M.prefix()
    local includes, libdirs, binaries = layout(pfx)
    return {
        scope = "system",
        system_effects = { M.name .. ":" .. pkg },
        manager = M.name,
        package = pkg,
        prefix = pfx,
        includes = includes,
        libdirs = libdirs,
        binaries = binaries,
    }
end

function M.resolve(pkg, cfg)
    pkg = validate_pkg(pkg)
    local res = M.install(pkg, {
        log = cfg and cfg.log,
        env = cfg and cfg.env,
        exec = cfg and cfg.exec,
        update = cfg and cfg.update,
        skip_install = cfg and cfg.dry_run,
    })
    local pfx = res.prefix or M.prefix()
    return {
        schema = 1,
        external = true,
        name = M.name .. ":" .. pkg,
        key = M.name .. "-" .. pkg:gsub("[^%w%._%-]", "_"),
        version = "system",
        prefix = pfx,
        scope = "system",
        system_effects = res.system_effects,
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = res.includes or {},
        libdirs = res.libdirs or {},
        binaries = res.binaries or {},
        libs = {},
        defines = {},
        link_flags = {},
        deps = {},
        features = {},
        provides = {},
    }
end

return M
