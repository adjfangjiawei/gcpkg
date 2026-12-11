-- gcpkg.syspkg -- unified cross-platform OS package manager abstraction
-- (Linux: apt/dnf/pacman/apk/zypper/nix; macOS: brew/macports;
--  Windows: winget/choco/scoop; BSD: pkg).
--
-- Every package installed via syspkg explicitly carries `scope = "system"` and
-- `relocation = { strategy = "reinstall" }` so export/migration knows it must
-- be reinstalled on a new host rather than copied as a store-only binary.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = {}

local function have(bin)
    if gcpkg and gcpkg.have then return gcpkg.have(bin) end
    local ok, _, code = pcall(gcpkg.capture, { "which", bin })
    return ok and code == 0
end

--- Detect host platform category: "windows" | "macos" | "linux" | "freebsd" | "unix".
function M.detect_platform()
    local sep = package.config and package.config:sub(1, 1) or "/"
    if sep == "\\" or (os.getenv("OS") or ""):lower():find("windows", 1, true) then
        return "windows"
    end
    local ok, out = pcall(gcpkg.capture, { "uname", "-s" })
    if ok and out then
        local s = out:lower()
        if s:find("darwin", 1, true) then return "macos" end
        if s:find("linux", 1, true) then return "linux" end
        if s:find("freebsd", 1, true) then return "freebsd" end
    end
    return "unix"
end

M.MANAGERS = {
    apt = {
        platform = "linux",
        bin = "apt-get",
        prefix = function() return "/usr" end,
        install_cmd = function(pkg) return { "apt-get", "install", "-y", pkg } end,
        update_cmd = function() return { "apt-get", "update" } end,
    },
    dnf = {
        platform = "linux",
        bin = "dnf",
        prefix = function() return "/usr" end,
        install_cmd = function(pkg) return { "dnf", "install", "-y", pkg } end,
    },
    pacman = {
        platform = "linux",
        bin = "pacman",
        prefix = function() return "/usr" end,
        install_cmd = function(pkg) return { "pacman", "-S", "--noconfirm", "--needed", pkg } end,
    },
    apk = {
        platform = "linux",
        bin = "apk",
        prefix = function() return "/usr" end,
        install_cmd = function(pkg) return { "apk", "add", "--no-cache", pkg } end,
    },
    zypper = {
        platform = "linux",
        bin = "zypper",
        prefix = function() return "/usr" end,
        install_cmd = function(pkg) return { "zypper", "--non-interactive", "install", pkg } end,
    },
    nix = {
        platform = "unix",
        bin = "nix-env",
        prefix = function() return os.getenv("NIX_PROFILES") or "/nix/var/nix/profiles/default" end,
        install_cmd = function(pkg) return { "nix-env", "-iA", pkg } end,
    },
    brew = {
        platform = "macos",
        bin = "brew",
        prefix = function()
            local ok, out = pcall(gcpkg.capture, { "brew", "--prefix" })
            if ok and out then
                local p = out:gsub("%s+$", "")
                if p ~= "" then return p end
            end
            if fs.isdir("/opt/homebrew") then return "/opt/homebrew" end
            return "/usr/local"
        end,
        install_cmd = function(pkg) return { "brew", "install", pkg } end,
    },
    macports = {
        platform = "macos",
        bin = "port",
        prefix = function() return "/opt/local" end,
        install_cmd = function(pkg) return { "port", "install", pkg } end,
    },
    winget = {
        platform = "windows",
        bin = "winget",
        prefix = function() return os.getenv("ProgramFiles") or "C:/Program Files" end,
        install_cmd = function(pkg)
            return {
                "winget", "install", "--id", pkg, "--exact", "--silent",
                "--accept-package-agreements", "--accept-source-agreements",
            }
        end,
    },
    choco = {
        platform = "windows",
        bin = "choco",
        prefix = function() return os.getenv("ChocolateyInstall") or "C:/ProgramData/chocolatey" end,
        install_cmd = function(pkg) return { "choco", "install", "-y", pkg } end,
    },
    scoop = {
        platform = "windows",
        bin = "scoop",
        prefix = function() return util.join(os.getenv("USERPROFILE") or "", "scoop", "shims") end,
        install_cmd = function(pkg) return { "scoop", "install", pkg } end,
    },
    pkg = {
        platform = "freebsd",
        bin = "pkg",
        prefix = function() return "/usr/local" end,
        install_cmd = function(pkg) return { "pkg", "install", "-y", pkg } end,
    },
}

local DETECT_ORDER = {
    windows = { "winget", "scoop", "choco", "pacman" },
    macos   = { "brew", "macports", "nix" },
    linux   = { "apt", "dnf", "pacman", "apk", "zypper", "nix", "brew" },
    freebsd = { "pkg", "nix" },
    unix    = { "apt", "dnf", "pacman", "brew", "pkg", "nix" },
}

--- Probe whether a named OS package manager is available on the host.
function M.probe(manager)
    local def = M.MANAGERS[manager]
    if not def then return false, "unknown manager: " .. tostring(manager) end
    if have(def.bin) then
        return true, def.bin .. " (" .. def.platform .. ")"
    end
    return false, def.bin .. " not found"
end

--- Auto-detect the best available OS package manager for the current host.
function M.detect_manager()
    local plat = M.detect_platform()
    for _, name in ipairs(DETECT_ORDER[plat] or DETECT_ORDER.unix) do
        if M.probe(name) then return name end
    end
    return nil
end

--- Install a system package via `manager` (or `"auto"`).
-- `pkgSpec` may be a string or a table mapping manager -> package name
-- (e.g. `{ apt = "tar", brew = "gnu-tar", winget = "GnuWin32.Tar" }`).
-- Returns `{ scope = "system", system_effects = {...}, manager = ..., package = ..., prefix = ... }`.
function M.install(manager, pkgSpec, opts)
    opts = opts or {}
    local mgr = (not manager or manager == "auto") and M.detect_manager() or manager
    if not mgr or not M.MANAGERS[mgr] then
        error("gcpkg.syspkg: no supported OS package manager available (requested: " .. tostring(manager) .. ")")
    end
    local def = M.MANAGERS[mgr]
    local ok, detail = M.probe(mgr)
    if not ok then
        error("gcpkg.syspkg: manager '" .. mgr .. "' is unavailable on this host (" .. tostring(detail) .. ")")
    end
    local pkg = type(pkgSpec) == "table" and (pkgSpec[mgr] or pkgSpec.default) or tostring(pkgSpec)
    if not pkg or pkg == "" then
        error("gcpkg.syspkg: no package name defined for manager '" .. mgr .. "'")
    end
    local exec = opts.exec or gcpkg.exec
    if opts.update and def.update_cmd then
        exec(def.update_cmd(), { log = opts.log, env = opts.env })
    end
    if not opts.skip_install then
        exec(def.install_cmd(pkg), { log = opts.log, env = opts.env })
    end
    local prefix = def.prefix()
    return {
        scope = "system",
        system_effects = { mgr .. ":" .. pkg },
        manager = mgr,
        package = pkg,
        prefix = prefix,
    }
end

return M
