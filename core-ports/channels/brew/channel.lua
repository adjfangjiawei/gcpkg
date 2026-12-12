-- Install channel plugin: brew (Homebrew (macOS / Linuxbrew) install channel plugin)
local util = require("gcpkg.util")

local M = {
    name = "brew",
    kind = "os",
    platform = "macos",
    bin = "brew",
}

local function have(bin)
    if gcpkg and gcpkg.have then return gcpkg.have(bin) end
    local ok, _, code = pcall(gcpkg.capture, { "which", bin })
    return ok and code == 0
end

function M.probe()
    if have(M.bin) then
        return true, M.bin .. " (" .. M.platform .. ")"
    end
    return false, M.bin .. " not found"
end

function M.prefix()
    local fs = require("gcpkg.fs")
        local ok, out = pcall(gcpkg.capture, { "brew", "--prefix" })
        if ok and out then
            local p = out:gsub("%s+$", "")
            if p ~= "" then return p end
        end
        if fs.isdir("/opt/homebrew") then return "/opt/homebrew" end
        return "/usr/local"
end

function M.install_cmd(pkg)
    return { "brew", "install", pkg }
end

function M.install(pkg, opts)
    opts = opts or {}
    local ok, detail = M.probe()
    if not ok then
        error("gcpkg channel '" .. M.name .. "' unavailable on this host (" .. tostring(detail) .. ")")
    end
    local exec = opts.exec or gcpkg.exec
    if opts.update and M.update_cmd then
        exec(M.update_cmd(), { log = opts.log, env = opts.env })
    end
    if not opts.skip_install then
        exec(M.install_cmd(pkg), { log = opts.log, env = opts.env })
    end
    local pfx = M.prefix()
    return {
        scope = "system",
        system_effects = { M.name .. ":" .. tostring(pkg) },
        manager = M.name,
        package = tostring(pkg),
        prefix = pfx,
    }
end

function M.resolve(pkg, cfg)
    local res = M.install(pkg, {
        log = cfg and cfg.log,
        env = cfg and cfg.env,
        skip_install = cfg and cfg.dry_run,
    })
    local pfx = res.prefix or "/usr"
    return {
        schema = 1,
        external = true,
        name = M.name .. ":" .. tostring(pkg),
        key = M.name .. "-" .. tostring(pkg):gsub("[^%w%._%-]", "_"),
        version = "system",
        prefix = pfx,
        scope = "system",
        system_effects = res.system_effects,
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = { util.join(pfx, "include") },
        libdirs = { util.join(pfx, "lib") },
        binaries = { util.join(pfx, "bin") },
        libs = {},
        defines = {},
        link_flags = {},
        deps = {},
        features = {},
        provides = {},
    }
end

return M
