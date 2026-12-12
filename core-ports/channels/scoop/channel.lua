-- Install channel plugin: scoop (Windows Scoop install channel plugin)
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local execMod = require("gcpkg.exec")

local M = {
    name = "scoop",
    kind = "os",
    platform = "windows",
    bin = "scoop",
}

local function validate_pkg(pkg)
    if type(pkg) ~= "string" or pkg == "" or pkg:match("^%-") or pkg:match("[%c%s]") then
        error("gcpkg channel '" .. M.name .. "': invalid package name: " .. tostring(pkg))
    end
    return pkg
end

function M.probe()
    local hostOs = gcpkg.sys.os()
    if hostOs ~= "windows" then
        return false, M.name .. " requires windows (host: " .. tostring(hostOs) .. ")"
    end
    if execMod.have(M.bin) then
        return true, M.bin .. " (" .. M.platform .. ")"
    end
    return false, M.bin .. " not found"
end

function M.prefix()
    local scoop = gcpkg.sys.getenv("SCOOP")
    if type(scoop) == "string" and scoop ~= "" then
        return scoop:gsub("\\", "/")
    end
    local home = gcpkg.sys.getenv("USERPROFILE")
    if type(home) == "string" and home ~= "" then
        return util.join(home:gsub("\\", "/"), "scoop")
    end
    return "C:/Users/Public/scoop"
end

function M.install_cmd(pkg)
    return { "scoop", "install", validate_pkg(pkg) }
end

local function layout(pfx, pkg)
    local shims = util.join(pfx, "shims")
    local binaries = fs.isdir(shims) and { shims } or {}
    local includes, libdirs = {}, {}
    local appCurrent = util.join(pfx, "apps", pkg, "current")
    if fs.isdir(util.join(appCurrent, "include")) then
        includes[#includes + 1] = util.join(appCurrent, "include")
    end
    if fs.isdir(util.join(appCurrent, "lib")) then
        libdirs[#libdirs + 1] = util.join(appCurrent, "lib")
    end
    if fs.isdir(util.join(appCurrent, "bin")) then
        binaries[#binaries + 1] = util.join(appCurrent, "bin")
    end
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
    local includes, libdirs, binaries = layout(pfx, pkg)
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
