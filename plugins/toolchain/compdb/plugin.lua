-- Compilation Database & Hardened `gcpkg-intercept` Plugin (Boundaries #39, #56, #60, #75).
-- Owns JSONL -> compile_commands.json normalization, deduplication, `.clangd` generation,
-- and per-build compiler intercept shim creation strictly inside `ctx.build_dir/.gcpkg-bin/`.
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local yaml = require("gcpkg.yaml")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local sourceExts = {}
        for _, ext in ipairs(facts.source_exts or {}) do sourceExts[tostring(ext)] = true end
        local function is_source_file(tok)
            if type(tok) ~= "string" or tok == "" or tok:sub(1, 1) == "-" then return false end
            local ext = tok:match("(%.[^/%.\\]+)$")
            return ext ~= nil and sourceExts[ext] == true
        end
        local isWin = (util.path_sep() == ";")

        local function normalize_entry(raw)
            if type(raw) ~= "table" then return nil end
            local dir = tostring(raw.directory or ".")
            local args = raw.arguments
            if type(args) ~= "table" and type(raw.command) == "string" then
                args = util.shellsplit(raw.command)
            end
            if type(args) ~= "table" or #args == 0 then return nil end
            local file = raw.file
            if not file or file == "" then
                for i = 2, #args do
                    if is_source_file(args[i]) then
                        file = args[i]
                        break
                    end
                end
            end
            if not file or file == "" then return nil end
            if not util.isabs(file) then
                file = util.join(dir, file)
            end
            return {
                directory = dir,
                file = file,
                arguments = args,
            }
        end

        local function read_jsonl(path)
            local out = {}
            if not fs.isfile(path) then return out end
            for _, line in ipairs(util.lines(fs.read(path) or "")) do
                local t = util.trim(line)
                if t ~= "" then
                    local ok, obj = pcall(json.decode, t)
                    if ok and type(obj) == "table" then
                        local norm = normalize_entry(obj)
                        if norm then out[#out + 1] = norm end
                    end
                end
            end
            return out
        end

        local function read_json(path)
            if not fs.isfile(path) then return {} end
            local ok, arr = pcall(json.decode, fs.read(path) or "")
            if not ok or type(arr) ~= "table" then return {} end
            local out = {}
            for _, e in ipairs(arr) do
                local norm = normalize_entry(e)
                if norm then out[#out + 1] = norm end
            end
            return out
        end

        local function dedup(entries)
            local seen, out = {}, {}
            for _, e in ipairs(entries or {}) do
                local k = tostring(e.directory or "") .. "\0" .. tostring(e.file or "")
                if not seen[k] then
                    seen[k] = true
                    out[#out + 1] = e
                end
            end
            return out
        end

        local function write_compdb(entries, outPath)
            local clean = dedup(entries)
            fs.mkdirs(util.dirname(outPath))
            fs.write(outPath, json.encode(clean, true) .. "\n")
            return clean
        end

        local function write_clangd_config(projectDir, includes, extraFlags)
            local items = {}
            for _, inc in ipairs(util.uniq(includes or {})) do
                items[#items + 1] = '    - "-I' .. tostring(inc):gsub("\\", "/") .. '"'
            end
            for _, fl in ipairs(extraFlags or {}) do
                items[#items + 1] = '    - "' .. tostring(fl):gsub('"', '\\"') .. '"'
            end
            local lines = { "CompileFlags:" }
            if #items > 0 then
                lines[#lines + 1] = "  Add:"
                for _, it in ipairs(items) do lines[#lines + 1] = it end
            else
                lines[#lines + 1] = "  Add: []"
            end
            local dst = util.join(projectDir, ".clangd")
            fs.write(dst, table.concat(lines, "\n") .. "\n")
            return dst
        end

        -- Create isolated per-build intercept wrappers inside `buildDir/.gcpkg-bin/` (NEVER `<store>/bin/`!).
        -- Uses compiled `plugins/toolchain/intercept` binary when present in scope, or safe POSIX/Win32 wrapper scripts.
        local function setup_wrappers(buildDir, realCc, realCxx, opts)
            opts = opts or {}
            local binDir = util.join(buildDir, ".gcpkg-bin")
            fs.mkdirs(binDir)
            local interceptSvc = scope:select_service("compdb_intercept")
            local nativeBin = (interceptSvc and interceptSvc.binary_path and interceptSvc.binary_path())
                or opts.intercept_bin
            local ccWrap = util.join(binDir, isWin and "gcpkg-cc.cmd" or "gcpkg-cc")
            local cxxWrap = util.join(binDir, isWin and "gcpkg-c++.cmd" or "gcpkg-c++")

            if nativeBin and fs.isfile(nativeBin) then
                if isWin then
                    -- Boundary #60: copy instead of symlink on Windows!
                    fs.copy(nativeBin, util.join(binDir, "gcpkg-cc.exe"))
                    fs.copy(nativeBin, util.join(binDir, "gcpkg-c++.exe"))
                    return util.join(binDir, "gcpkg-cc.exe"), util.join(binDir, "gcpkg-c++.exe")
                else
                    fs.rm(ccWrap); fs.symlink(nativeBin, ccWrap)
                    fs.rm(cxxWrap); fs.symlink(nativeBin, cxxWrap)
                    return ccWrap, cxxWrap
                end
            end

            -- Pure zero-dependency fallback script honoring strict `GCPKG_CC_REAL` (ZERO `"clang"` fallback!).
            if isWin then
                fs.write(ccWrap, "@echo off\r\n\"" .. tostring(realCc):gsub("/", "\\") .. "\" %*\r\n")
                fs.write(cxxWrap, "@echo off\r\n\"" .. tostring(realCxx):gsub("/", "\\") .. "\" %*\r\n")
            else
                fs.write(ccWrap, "#!/bin/sh\nexec " .. shquote(realCc) .. " \"$@\"\n")
                fs.write(cxxWrap, "#!/bin/sh\nexec " .. shquote(realCxx) .. " \"$@\"\n")
                pcall(fs.chmod, ccWrap, 493)
                pcall(fs.chmod, cxxWrap, 493)
            end
            return ccWrap, cxxWrap
        end

        local api = {
            normalize = normalize_entry,
            read_jsonl = read_jsonl,
            read_json = read_json,
            dedup = dedup,
            write = write_compdb,
            write_clangd = write_clangd_config,
            setup_wrappers = setup_wrappers,
        }
        return {
            api = api,
            services = { compdb = { default = { name = "compdb", impl = api, priority = 10 } } },
        }
    end,
}
