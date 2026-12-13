-- GNU tar Container Plugin (Red Line 4, Boundaries #6, #71).
-- Strictly resolves `tar` from declared `ports/tar--gnu` (ZERO implicit host fallback!).
-- Also provides `pack_to_file` / `tar_bin` for streaming store transfers (`plugins/store/ssh`).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local tarDep = scope:dep("ports/tar--gnu")

        local function tar_bin()
            if tarDep and type(tarDep.bin_map) == "table" and tarDep.bin_map.tar then
                return tarDep.bin_map.tar
            end
            if tarDep and tarDep.prefix then
                for _, name in ipairs({ "tar", "gtar", "tar.exe", "tar.cmd" }) do
                    local cand = util.join(tarDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: tar executable missing from installed ports/tar--gnu")
        end

        local gnuCache = {}
        local function is_gnu_tar(bin)
            if gnuCache[bin] ~= nil then return gnuCache[bin] end
            local out, code = scope:capture({ bin, "--version" }, { clean_env = true })
            local res = (code == 0 and tostring(out or ""):find("GNU tar", 1, true) ~= nil)
            gnuCache[bin] = res
            return res
        end

        local function tar_exec_env()
            local dirs = {}
            if tarDep and tarDep.prefix then dirs[#dirs + 1] = util.join(tarDep.prefix, "bin") end
            local scopePath = scope:path_env()
            if scopePath and scopePath ~= "" then dirs[#dirs + 1] = scopePath end
            if #dirs == 0 then return nil end
            return { PATH = table.concat(dirs, util.path_sep()) }
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            local bin = tar_bin()
            fs.mkdirs(dest)
            local gnu = is_gnu_tar(bin)
            local stripN = (strip == nil) and 1 or math.floor(tonumber(strip) or 0)
            local args = {
                bin, "-xf", archive, "-C", dest,
                "--strip-components=" .. tostring(stripN),
                "-m", "--no-same-owner", "--no-same-permissions",
            }
            if gnu then
                args[#args + 1] = "--warning=no-unknown-keyword"
            end
            if type(opts.extract_paths) == "table" and #opts.extract_paths > 0 then
                if gnu then args[#args + 1] = "--wildcards" end
                for _, pat in ipairs(opts.extract_paths) do
                    local s = tostring(pat):gsub("%*%*", "*")
                    if stripN >= 1 and not util.startswith(s, "*") and not util.startswith(s, "/") then
                        s = "*/" .. s
                    end
                    args[#args + 1] = s
                end
            end
            scope:exec(args, { log = opts.log, clean_env = true, env = tar_exec_env() })
            return true
        end

        local function create(srcDir, entries, outTar, opts)
            opts = opts or {}
            local bin = tar_bin()
            fs.mkdirs(util.dirname(outTar))
            local args = { bin, "-cf", outTar, "-C", srcDir }
            for _, rel in ipairs(entries or { "." }) do
                args[#args + 1] = tostring(rel)
            end
            scope:exec(args, { log = opts.log, clean_env = true, env = tar_exec_env() })
            return outTar
        end

        local api = {
            name = "gnu-tar",
            tar_bin = tar_bin,
            extract = extract,
            create = create,
        }
        return {
            api = api,
            services = {
                container_tar = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
                extractor = { ["gnu-tar"] = { name = "gnu-tar", impl = api, priority = 20 } },
            },
        }
    end,
}
