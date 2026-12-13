-- Content-Addressable Chunked Delta Sync Plugin (Boundary #74).
-- Avoids transferring 500MB Chromium / 1.5GB LLVM / 2GB CUDA whole tarballs repeatedly
-- by indexing package trees into SHA-256 content-addressed chunks with delta diff & resume!
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local DEFAULT_CHUNK_BYTES = 1024 * 1024 -- 1 MiB fixed chunks

return {
    init = function(scope, _)
        local fs = scope:fs()
        local hasher = scope:use("@hash")

        local function parse_target(raw)
            local s = tostring(raw or "")
            local rest = s:match("^cas://(.+)$")
            if rest then
                return { kind = "cas", scheme = "cas", path = rest:gsub("/+$", ""), raw = s }
            end
            return nil
        end

        local function chunk_path(casRoot, digest)
            return util.join(casRoot, "objects", digest:sub(1, 2), digest)
        end

        -- Pack a directory tree into content-addressed chunks and return its JSON index.
        local function index_tree(srcDir, casRoot, opts)
            opts = opts or {}
            local chunkSize = tonumber(opts.chunk_bytes) or DEFAULT_CHUNK_BYTES
            local files = {}
            local storedNew, reused = 0, 0
            for _, rel in ipairs(fs.walk_files(srcDir) or {}) do
                local abs = util.join(srcDir, rel)
                local fileHash = hasher.sha256(abs)
                local data = fs.read(abs) or ""
                local chunks = {}
                local pos = 1
                while pos <= #data do
                    local slice = data:sub(pos, pos + chunkSize - 1)
                    local tmp = util.join(casRoot, ".tmp-chunk")
                    fs.mkdirs(casRoot)
                    fs.write(tmp, slice)
                    local chHash = hasher.sha256(tmp)
                    local objPath = chunk_path(casRoot, chHash)
                    if fs.isfile(objPath) then
                        fs.rm(tmp)
                        reused = reused + 1
                    else
                        fs.mkdirs(util.dirname(objPath))
                        if not fs.rename(tmp, objPath) then
                            fs.copy(tmp, objPath)
                            fs.rm(tmp)
                        end
                        storedNew = storedNew + 1
                    end
                    chunks[#chunks + 1] = chHash
                    pos = pos + chunkSize
                end
                files[#files + 1] = {
                    rel = rel,
                    size = #data,
                    sha256 = fileHash,
                    chunks = chunks,
                }
            end
            return {
                schema = 1,
                chunk_bytes = chunkSize,
                files = files,
                stats = { stored_new = storedNew, reused = reused },
            }
        end

        -- Compute missing chunk digests between a local index and a remote `haveSet`.
        local function diff_missing(indexDoc, haveSet)
            haveSet = haveSet or {}
            local missing, seen = {}, {}
            for _, f in ipairs(indexDoc.files or {}) do
                for _, ch in ipairs(f.chunks or {}) do
                    if not haveSet[ch] and not seen[ch] then
                        seen[ch] = true
                        missing[#missing + 1] = ch
                    end
                end
            end
            return missing
        end

        -- Reassemble a directory tree from CAS objects and verify every file's SHA-256!
        local function materialize_tree(indexDoc, casRoot, dstDir)
            fs.mkdirs(dstDir)
            for _, f in ipairs(indexDoc.files or {}) do
                local parts = {}
                for _, ch in ipairs(f.chunks or {}) do
                    local p = chunk_path(casRoot, ch)
                    if not fs.isfile(p) then
                        error("E_CAS_MISSING_CHUNK: missing chunk object " .. ch)
                    end
                    parts[#parts + 1] = fs.read(p) or ""
                end
                local outPath = util.join(dstDir, f.rel)
                fs.mkdirs(util.dirname(outPath))
                fs.write(outPath, table.concat(parts))
                if f.sha256 then
                    local got = hasher.sha256(outPath)
                    if got ~= f.sha256 then
                        fs.rm(outPath)
                        error("E_CAS_CORRUPT: SHA-256 mismatch reassembling " .. tostring(f.rel))
                    end
                end
            end
            return true
        end

        local function push(stageDir, dstTarget, opts)
            local casRoot = dstTarget.path
            local idx = index_tree(stageDir, casRoot, opts)
            fs.mkdirs(util.join(casRoot, "refs"))
            local refName = (opts and opts.ref) or ("snapshot-" .. tostring(os.time()))
            fs.write(util.join(casRoot, "refs", refName .. ".json"), json.encode(idx))
            return idx
        end

        local function pull(srcTarget, dstRoot, opts)
            local casRoot = srcTarget.path
            local refName = (opts and opts.ref) or "latest"
            local refPath = util.join(casRoot, "refs", refName .. ".json")
            if not fs.isfile(refPath) then
                error("E_CAS_REF_NOT_FOUND: " .. refPath)
            end
            local idx = json.decode(fs.read(refPath) or "")
            return materialize_tree(idx, casRoot, dstRoot)
        end

        local api = {
            name = "cas",
            scheme = "cas",
            parse_target = parse_target,
            index_tree = index_tree,
            diff_missing = diff_missing,
            materialize_tree = materialize_tree,
            push = push,
            pull = pull,
        }
        return {
            api = api,
            services = {
                store_protocol = { cas = { name = "cas", impl = api, priority = 10 } },
            },
        }
    end,
}
