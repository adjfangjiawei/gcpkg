-- Compilation database & IDE config plugin (`core-ports/toolchains/llvm-project/compdb.lua`).
--
-- Implements the Clang JSON Compilation Database (`compile_commands.json` / JSONL)
-- format, GCC/Clang compile-command normalization (`-c`, `-E`, `-M`, `-MM`, `-o`),
-- and `.clangd` workspace fragment generation so `lua/gcpkg/compdb.lua` stays a
-- pure format-agnostic microkernel dispatcher.
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local util = require("gcpkg.util")
local log = require("gcpkg.log")
local yaml = require("gcpkg.yaml")

local M = { name = "clang-compdb" }

local _cmeta = {}
if _G.GCPKG_PORT_DIR then
    local fp = util.join(_G.GCPKG_PORT_DIR, "features.yaml")
    if fs.isfile(fp) then
        local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
        if ok and type(parsed) == "table" and type(parsed.toolchain_driver) == "table"
           and type(parsed.toolchain_driver.compdb) == "table" then
            _cmeta = parsed.toolchain_driver.compdb
        end
    end
end

local SOURCE_EXT = {}
for _, ext in ipairs(_cmeta.source_extensions or { "c", "cc", "cpp", "cxx", "C", "m", "mm", "i", "ii", "cu", "cuh" }) do
    SOURCE_EXT[ext] = true
end

local function find_source(args, flagSpec)
    local last
    for i = 2, #args do
        local a = args[i]
        if a:sub(1, 1) ~= "-" and SOURCE_EXT[util.ext(a)] then
            last = a
        end
    end
    if last then return last end
    local compileFlags = (flagSpec and flagSpec.compile_only) or { ["-c"] = true }
    for i = 1, #args - 1 do
        if compileFlags[args[i]] and args[i + 1] and args[i + 1]:sub(1, 1) ~= "-" then
            return args[i + 1]
        end
    end
    return nil
end

local function find_output(args, flagSpec)
    local outFlags = (flagSpec and flagSpec.output) or { ["-o"] = true }
    for i = 1, #args do
        if outFlags[args[i]] and args[i + 1] then
            return args[i + 1]
        elseif args[i]:sub(1, 2) == "-o" and #args[i] > 2 then
            return args[i]:sub(3)
        end
    end
    return nil
end

function M.normalize(entry, flagSpec)
    if type(entry) ~= "table" then return nil end
    local args = entry.arguments
    if not args and entry.command then
        args = util.shellsplit(entry.command)
    end
    if type(args) ~= "table" or #args == 0 then return nil end

    local compileFlags = (flagSpec and flagSpec.compile_only) or { ["-c"] = true }
    local preprocFlags = (flagSpec and flagSpec.preprocess) or { ["-E"] = true, ["-M"] = true, ["-MM"] = true }
    local hasCompile, preprocessOnly = false, false
    for _, a in ipairs(args) do
        if compileFlags[a] then hasCompile = true
        elseif preprocFlags[a] then preprocessOnly = true end
    end
    if preprocessOnly and not hasCompile then return nil end

    local src = entry.file or find_source(args, flagSpec)
    if not src or src == "" then return nil end
    local directory = entry.directory or fs.cwd()
    local file = util.abs(src, directory)
    if not fs.isfile(file) then return nil end

    return {
        directory = directory,
        file = file,
        arguments = args,
        output = entry.output or find_output(args, flagSpec),
        tag = entry.tag,
    }
end

function M.record(path, entry, flagSpec)
    local normalized = M.normalize(entry, flagSpec)
    if normalized then
        fs.append(path, json.encode(normalized) .. "\n")
    end
    return normalized
end

local function read_jsonl(path, flagSpec)
    local out = {}
    for _, line in ipairs(fs.lines(path)) do
        line = util.trim(line)
        if line ~= "" then
            local ok, value = pcall(json.decode, line)
            if ok then
                local n = M.normalize(value, flagSpec)
                if n then out[#out + 1] = n end
            else
                log.warn("skipping malformed compdb line in " .. path)
            end
        end
    end
    return out
end

local function read_json_array(path, flagSpec)
    local text = fs.read(path)
    if not text then return {} end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then
        log.warn("cannot parse compilation database " .. path)
        return {}
    end
    local out = {}
    for _, entry in ipairs(value) do
        local n = M.normalize(entry, flagSpec)
        if n then out[#out + 1] = n end
    end
    return out
end

function M.read(path, kind, flagSpec)
    if not path or not fs.isfile(path) then return {} end
    if kind == "json" or util.endswith(path, ".json") then
        return read_json_array(path, flagSpec)
    end
    return read_jsonl(path, flagSpec)
end

function M.dedup(entries)
    local seen, out = {}, {}
    for _, e in ipairs(entries or {}) do
        local key = tostring(e.directory or "") .. "\0" .. tostring(e.file or "") .. "\0" .. table.concat(e.arguments or {}, "\0")
        if not seen[key] then
            seen[key] = true
            out[#out + 1] = e
        end
    end
    return out
end

function M.clean(entry)
    return {
        directory = entry.directory,
        file = entry.file,
        arguments = entry.arguments,
    }
end

function M.write(entries, path)
    entries = M.dedup(entries)
    local emitted = {}
    for i, entry in ipairs(entries) do
        emitted[i] = M.clean(entry)
    end
    fs.write(path, json.encode(emitted, true) .. "\n")
    return emitted
end

function M.write_ide_config(project_dir, includes, extra_flags)
    local function yamlSingleQuote(s)
        return "'" .. tostring(s):gsub("'", "''") .. "'"
    end
    local items = {}
    for _, dir in ipairs(util.uniq(includes or {})) do
        items[#items + 1] = "    - " .. yamlSingleQuote("-I" .. dir)
    end
    for _, flag in ipairs(extra_flags or {}) do
        items[#items + 1] = "    - " .. yamlSingleQuote(flag)
    end
    local lines = util.deepcopy(_cmeta.ide_config_header or {
        "# Generated by gcpkg -- do not edit by hand.",
        "# Keeps clangd aware of dependency include paths while editing.",
        "CompileFlags:",
    })
    if #items == 0 then
        lines[#lines + 1] = "  Add: []"
    else
        lines[#lines + 1] = "  Add:"
        for _, item in ipairs(items) do lines[#lines + 1] = item end
    end
    local outPath = util.join(project_dir, _cmeta.ide_config_file or ".clangd")
    fs.write(outPath, table.concat(lines, "\n") .. "\n")
    return outPath
end

function M.default_output_path(dir)
    return util.join(dir, _cmeta.default_output_file or "compile_commands.json")
end

function M.candidate_files(project_dir, build_dir, files)
    files = files or {}
    local fname = _cmeta.default_output_file or "compile_commands.json"
    return {
        files.compdb,
        build_dir and util.join(build_dir, fname) or nil,
        project_dir and util.join(project_dir, fname) or nil,
        files.dir and util.join(files.dir, fname) or nil,
    }
end

function M.summary(entries)
    local dirs, dirCount = {}, 0
    for _, e in ipairs(entries or {}) do
        local d = util.dirname(e.file or "")
        if not dirs[d] then
            dirs[d] = true
            dirCount = dirCount + 1
        end
    end
    return #entries .. " compile commands across " .. dirCount .. " source directories"
end

return M
