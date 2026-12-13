-- gcpkg.compdb -- Pure microkernel compilation-database & IDE-config dispatcher.
--
-- Microkernel contract:
--   Knows ONLY the abstract concept of a compilation database and IDE config.
--   Knows NOTHING about file formats, compiler flags, source extensions, or
--   specific LSP/IDE tools. All concrete implementation is supplied by
--   registered provider plugins (e.g. `core-ports/toolchains/llvm-project/compdb.lua`).
local M = { _provider = nil }

function M.register_provider(provider)
    M._provider = provider
end

local function provider()
    if M._provider then return M._provider end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.compdb_provider) == "function" then
        local p = tc.compdb_provider()
        if type(p) == "table" then return p end
    end
    return nil
end

local function flag_spec()
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.compile_flag_spec) == "function" then
        return tc.compile_flag_spec()
    end
    return nil
end

function M.normalize(entry)
    local p = provider()
    if p and type(p.normalize) == "function" then
        return p.normalize(entry, flag_spec())
    end
    return entry
end

function M.record(path, entry)
    local p = provider()
    if p and type(p.record) == "function" then
        return p.record(path, entry, flag_spec())
    end
    return nil
end

function M.read(path, kind)
    local p = provider()
    if p and type(p.read) == "function" then
        return p.read(path, kind, flag_spec())
    end
    return {}
end

function M.dedup(entries)
    local p = provider()
    if p and type(p.dedup) == "function" then
        return p.dedup(entries)
    end
    return entries or {}
end

function M.clean(entry)
    local p = provider()
    if p and type(p.clean) == "function" then
        return p.clean(entry)
    end
    return entry
end

function M.write(entries, path)
    local p = provider()
    if p and type(p.write) == "function" then
        return p.write(entries, path)
    end
    return {}
end

function M.write_ide_config(project_dir, includes, extra_flags)
    local p = provider()
    if p and type(p.write_ide_config) == "function" then
        return p.write_ide_config(project_dir, includes, extra_flags)
    end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.write_ide_config) == "function" then
        return tc.write_ide_config(project_dir, includes, extra_flags)
    end
    return nil
end

function M.default_output_path(dir)
    local p = provider()
    if p and type(p.default_output_path) == "function" then
        return p.default_output_path(dir)
    end
    return nil
end

function M.candidate_files(project_dir, build_dir, files)
    local p = provider()
    if p and type(p.candidate_files) == "function" then
        return p.candidate_files(project_dir, build_dir, files)
    end
    return files and files.compdb and { files.compdb } or {}
end

function M.summary(entries)
    local p = provider()
    if p and type(p.summary) == "function" then
        return p.summary(entries)
    end
    return tostring(#(entries or {})) .. " compile commands"
end

return M
