-- Meson Build System Tool Port (`ports/meson--mesonbuild`) (Boundary #7).
-- Pure Lua install (`ctx.fs.copy`/`copy_tree`/`chmod` — ZERO bare `cp`/`sed`/`chmod`!),
-- strictly resolves Python from explicit `runtime_dependencies: ["ports/python"]`!
local util = require("gcpkg.util")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end

        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local pyDep = assert(ctx.dep("ports/python"), "ports/meson--mesonbuild requires explicit dep ports/python")
        local pyBinDir = util.join(pyDep.prefix, "bin")
        local isWin = (util.path_sep() == ";")
        local pyBin = nil
        for _, candName in ipairs(isWin and { "python.exe", "python3.exe", "python.cmd", "python3.cmd" } or { "python3", "python" }) do
            local p = util.join(pyBinDir, candName)
            if fs.isfile(p) then pyBin = p; break end
        end
        if not pyBin and fs.isdir(pyBinDir) then
            for _, entry in ipairs(fs.listdir(pyBinDir) or {}) do
                if entry:match("^python3%.%d+$") then
                    pyBin = util.join(pyBinDir, entry)
                    break
                end
            end
        end
        assert(pyBin, "ports/meson--mesonbuild: python3 executable missing under " .. pyBinDir)

        local libDir = util.join(ctx.prefix, "lib", "meson")
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(libDir)
        fs.mkdirs(binDir)
        fs.copy(util.join(srcDir, "meson.py"), util.join(libDir, "meson.py"))
        fs.copy_tree(util.join(srcDir, "mesonbuild"), util.join(libDir, "mesonbuild"))

        -- Relax WSL DrvFs mtime skew tolerance purely in Lua (ZERO bare `sed`!)
        if not ctx.features or ctx.features.wsl_clock_skew_patch ~= false then
            local backends = util.join(libDir, "mesonbuild", "backend", "backends.py")
            if fs.isfile(backends) then
                local txt = fs.read(backends)
                if txt then
                    fs.write(backends, (txt:gsub("delta > 0%.001:", "delta > 30.0:")))
                end
            end
        end

        local finalMesonPy = util.join(ctx.final_prefix or ctx.prefix, "lib", "meson", "meson.py")
        if isWin then
            local wrapper = util.join(binDir, "meson.cmd")
            fs.write(wrapper, "@echo off\r\n\"" .. pyBin:gsub("/", "\\") .. "\" \"" .. finalMesonPy:gsub("/", "\\") .. "\" %*\r\n")
        else
            local wrapper = util.join(binDir, "meson")
            fs.write(wrapper, "#!/bin/sh\nexec " .. shquote(pyBin) .. " " .. shquote(finalMesonPy) .. " \"$@\"\n")
            pcall(fs.chmod, wrapper, 493) -- 0755
        end
        return { binaries = { binDir } }
    end,
}
