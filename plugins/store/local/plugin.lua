-- Local Filesystem Store Transport Plugin (Boundaries #1, #27).
-- Pure local copy/atomic commit transport; ZERO relocate coupling.
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local abi = require("gcpkg.abi")

return {
    init = function(scope, _)
        local fs = scope:fs()

        local function parse_target(raw)
            local s = tostring(raw or "")
            if s:match("^file://") then
                s = s:gsub("^file://", "")
            end
            -- Single-letter Windows drive (`C:\...` or `F:/...`) is ALWAYS local (Boundary #27).
            if s:match("^[A-Za-z]:[/\\]") or not s:match("^[a-z][a-z0-9+.-]+://") then
                return { kind = "local", scheme = "local", path = s:gsub("[/\\]+$", ""), raw = raw }
            end
            return nil
        end

        local function probe_host(_, opts)
            return abi.probe_host(scope, opts)
        end

        local function inspect_manifest(target, pkgSpec)
            local manDir = util.join(target.path, "manifest")
            if not fs.isdir(manDir) then return nil end
            local direct = util.join(manDir, tostring(pkgSpec) .. ".json")
            if fs.isfile(direct) then
                local ok, doc = pcall(json.decode, fs.read(direct) or "")
                if ok and type(doc) == "table" then return doc end
            end
            for _, fn in ipairs(fs.listdir(manDir) or {}) do
                if fn:match("%.json$") then
                    local ok, doc = pcall(json.decode, fs.read(util.join(manDir, fn)) or "")
                    if ok and type(doc) == "table" and (doc.name == pkgSpec or doc.rel_id == pkgSpec or doc.key == pkgSpec) then
                        return doc
                    end
                end
            end
            return nil
        end

        local function norm_path(p)
            return tostring(p or ""):gsub("\\", "/"):gsub("/+$", "")
        end

        local function push(stageDir, dstTarget, _)
            local dstRoot = dstTarget.path
            -- Guard against same-store self-push destroying dstRoot/pkg/<key>!
            if norm_path(stageDir) == norm_path(dstRoot) then return true end
            fs.mkdirs(util.join(dstRoot, "pkg"))
            fs.mkdirs(util.join(dstRoot, "manifest"))
            local srcPkg = util.join(stageDir, "pkg")
            if fs.isdir(srcPkg) then
                for _, key in ipairs(fs.listdir(srcPkg) or {}) do
                    local d = util.join(dstRoot, "pkg", key)
                    local tmpD = d .. ".tmp-" .. tostring(os.time())
                    fs.rm(tmpD)
                    fs.copy_tree(util.join(srcPkg, key), tmpD)
                    fs.rm(d)
                    if not fs.rename(tmpD, d) then
                        fs.copy_tree(tmpD, d)
                        fs.rm(tmpD)
                    end
                end
            end
            local srcMan = util.join(stageDir, "manifest")
            if fs.isdir(srcMan) then
                for _, fn in ipairs(fs.listdir(srcMan) or {}) do
                    if fn:match("%.json$") then
                        local dstM = util.join(dstRoot, "manifest", fn)
                        local tmpM = dstM .. ".tmp-" .. tostring(os.time())
                        fs.copy(util.join(srcMan, fn), tmpM)
                        if not fs.rename(tmpM, dstM) then
                            fs.copy(tmpM, dstM)
                            pcall(fs.rm, tmpM)
                        end
                    end
                end
            end
            return true
        end

        local function pull(srcTarget, dstRoot, _)
            return push(srcTarget.path, { path = dstRoot })
        end

        local api = {
            name = "local",
            scheme = "local",
            parse_target = parse_target,
            probe_host = probe_host,
            inspect_manifest = inspect_manifest,
            push = push,
            pull = pull,
        }
        return {
            api = api,
            services = {
                store_protocol = {
                    local_fs = { name = "local", impl = api, priority = 10 },
                    file = { name = "file", impl = api, priority = 10 },
                },
            },
        }
    end,
}
