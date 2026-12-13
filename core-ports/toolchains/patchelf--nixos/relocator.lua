-- ELF binary relocator capability provider (`core-ports/toolchains/patchelf--nixos/relocator.lua`).
-- Owns patchelf RPATH/PT_INTERP surgical rewriting and `ldd` runtime dependency bundling
-- so `lua/gcpkg/relocate.lua` contains ZERO hardcoded ELF/patchelf/ldd/core-libc rules.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cxxRules = require("gcpkg.cxx_abi_rules")
local exec = require("gcpkg.exec")
local elf = require("gcpkg.elf")
local yaml = require("gcpkg.yaml")

local _rmeta = {}
if _G.GCPKG_PORT_DIR then
    local fp = util.join(_G.GCPKG_PORT_DIR, "features.yaml")
    if fs.isfile(fp) then
        local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
        if ok and type(parsed) == "table" and type(parsed.relocate) == "table" then
            _rmeta = parsed.relocate
        end
    end
end

local M = { name = _rmeta.name or "patchelf", priority = tonumber(_rmeta.priority) or 100 }

local function find_patchelf(st)
    if st and st.root and fs.isdir(st.pkg) then
        for _, entry in ipairs(fs.listdir(st.pkg) or {}) do
            if entry:match("^patchelf") or entry:match("__patchelf") then
                local cand = util.join(st.pkg, entry, "bin", "patchelf")
                if fs.isfile(cand) then return cand end
            end
        end
    end
    local pathEnv = gcpkg.sys.getenv("PATH") or ""
    for dir in pathEnv:gmatch("[^:]+") do
        local cand = util.join(dir, "patchelf")
        if fs.isfile(cand) then return cand end
    end
    return nil
end

function M.available(opts)
    return find_patchelf(opts and opts.store) ~= nil
end

local function rewrite_rpath(rpath, old_store, new_store)
    if not rpath or rpath == "" then return rpath, false end
    local parts, changed = {}, false
    for seg in rpath:gmatch("[^:]+") do
        if old_store ~= "" and seg:sub(1, #old_store) == old_store then
            seg = new_store .. seg:sub(#old_store + 1)
            changed = true
        end
        parts[#parts + 1] = seg
    end
    return table.concat(parts, ":"), changed
end

function M.relocate_prefix(prefix, old_store, new_store, opts, report)
    opts = opts or {}
    local targets = {}
    local function pushBin(f)
        if elf.is_binary(f) then targets[#targets + 1] = f end
    end
    local function walk(dir, depth)
        if depth > 2 or not fs.isdir(dir) then return end
        for _, name in ipairs(fs.listdir(dir) or {}) do
            local p = util.join(dir, name)
            if fs.isdir(p) then walk(p, depth + 1)
            elseif fs.isfile(p) then pushBin(p) end
        end
    end
    for _, sub in ipairs(_rmeta.bin_subdirs or { "bin", "sbin" }) do walk(util.join(prefix, sub), 0) end
    local sharedPat = _rmeta.shared_pattern or "%.so"
    for _, sub in ipairs(_rmeta.lib_subdirs or { "lib", "lib64" }) do
        local d = util.join(prefix, sub)
        if fs.isdir(d) then
            for _, name in ipairs(fs.listdir(d) or {}) do
                if name:match(sharedPat) then pushBin(util.join(d, name)) end
            end
        end
    end
    if #targets == 0 then return 0 end

    local patchelf = find_patchelf(opts.tool_store or opts.store)
    if not patchelf then
        if report and report.warnings then
            report.warnings[#report.warnings + 1] = tostring(opts.key or prefix) .. ": " .. #targets ..
                " binary file(s) need patchelf, but patchelf is not installed (run: gcpkg install patchelf)"
        end
        return 0
    end

    local patched = 0
    local targetHost = opts.target_host
    for _, ef in ipairs(targets) do
        local didPatch = false
        local okR, rpath, rcR = pcall(exec.capture, { patchelf, "--print-rpath", ef }, { toolchain = false })
        if okR and rcR == 0 and type(rpath) == "string" then
            rpath = util.trim(rpath)
            local newRpath, changed = rewrite_rpath(rpath, old_store, new_store)
            if changed then
                if not opts.dry_run then
                    local okSet = pcall(exec.run, { patchelf, "--set-rpath", newRpath, ef }, { toolchain = false })
                    if not okSet and report and report.warnings then
                        report.warnings[#report.warnings + 1] = tostring(opts.key or "") .. ": patchelf --set-rpath failed on " .. ef
                    else
                        didPatch = true
                    end
                else
                    didPatch = true
                end
            end
        end
        if targetHost and type(targetHost.interp) == "string" and targetHost.interp ~= "" then
            local okI, curInterp, rcI = pcall(exec.capture, { patchelf, "--print-interpreter", ef }, { toolchain = false })
            if okI and rcI == 0 and type(curInterp) == "string" then
                curInterp = util.trim(curInterp)
                if curInterp ~= "" and curInterp ~= targetHost.interp then
                    if not opts.dry_run then
                        local okSet = pcall(exec.run, { patchelf, "--set-interpreter", targetHost.interp, ef }, { toolchain = false })
                        if not okSet and report and report.warnings then
                            report.warnings[#report.warnings + 1] = tostring(opts.key or "") .. ": patchelf --set-interpreter failed on " .. ef
                        else
                            didPatch = true
                        end
                    else
                        didPatch = true
                    end
                end
            end
        end
        if didPatch then patched = patched + 1 end
    end
    return patched
end

-- Bundle non-Ring-1 shared library dependencies of `exe` into `libDir` and set `$ORIGIN` RPATH.
function M.bundle_runtime_libs(exe, dstExe, libDir, opts)
    local patchelf = find_patchelf(opts and (opts.tool_store or opts.store))
    if not patchelf then return end
    local vdsoPat = _rmeta.vdso_pattern or "^linux%-vdso"
    local ok, lddOut = pcall(exec.capture, { "ldd", exe }, { toolchain = false })
    if ok and type(lddOut) == "string" then
        for line in lddOut:gmatch("[^\r\n]+") do
            local soName, soPath = line:match("^%s*(%S+)%s*=>%s*(/%S+)")
            if soName and soPath and fs.isfile(soPath) then
                local ring = cxxRules.classify_soname(soName)
                local isKernelVdso = soName:match(vdsoPat) ~= nil
                if ring ~= cxxRules.RING.LIBC and not isKernelVdso then
                    fs.mkdirs(libDir)
                    fs.copy(soPath, util.join(libDir, soName))
                end
            end
        end
    end
    pcall(exec.run, { patchelf, "--force-rpath", "--set-rpath", _rmeta.bundle_rpath or "$ORIGIN/../lib/gcpkg", dstExe }, { toolchain = false })
end

return M
