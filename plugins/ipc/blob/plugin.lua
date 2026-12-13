-- Multimodal Content-Addressed Binary Blob Store (`plugins/ipc/blob`) (Boundaries #72, #75).
-- Stores large frames (PNG screenshots, rendered PDF pages, decoded video frames) under
-- `<store>/cache/blobs/<sha256>` with atomic staging and returns compact `blob://<sha256>` URIs.
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local function valid_sha(h)
    return type(h) == "string" and h:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local hasher = scope:use("@hash")

        local function blob_root(opts)
            local base = (opts and opts.root) or (scope.store and util.join(scope.store.cache, "blobs"))
            if not base then error("ipc/blob: no store cache root available") end
            fs.mkdirs(base)
            return base
        end

        local function parse_uri(uri)
            local h = tostring(uri or ""):match("^blob://(%x+)$")
            if not h or not valid_sha(h) then
                error("ipc/blob: invalid blob URI: " .. tostring(uri))
            end
            return h:lower()
        end

        local function put_bytes(bytes, meta, opts)
            local root = blob_root(opts)
            local tmp = util.join(root, ".tmp-" .. tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999)))
            fs.write(tmp, tostring(bytes or ""))
            local digest = hasher.sha256(tmp)
            if not digest or not valid_sha(digest) then
                fs.rm(tmp)
                error("ipc/blob: failed to compute SHA-256 digest")
            end
            digest = digest:lower()
            local dst = util.join(root, digest)
            if fs.isfile(dst) then
                fs.rm(tmp)
            else
                fs.rename(tmp, dst)
            end
            if type(meta) == "table" then
                fs.write(dst .. ".meta.json", json.encode(util.merge({
                    sha256 = digest,
                    size = #(bytes or ""),
                    created_at = os.time(),
                }, meta)))
            end
            return "blob://" .. digest, dst
        end

        local function put_file(srcPath, meta, opts)
            local root = blob_root(opts)
            local digest = hasher.sha256(srcPath)
            if not digest or not valid_sha(digest) then
                error("ipc/blob: failed to hash file " .. tostring(srcPath))
            end
            digest = digest:lower()
            local dst = util.join(root, digest)
            if not fs.isfile(dst) then
                local tmp = util.join(root, ".tmp-" .. digest .. "-" .. tostring(math.random(10000, 99999)))
                fs.copy(srcPath, tmp)
                fs.rename(tmp, dst)
            end
            if type(meta) == "table" then
                fs.write(dst .. ".meta.json", json.encode(util.merge({
                    sha256 = digest,
                    size = fs.size(dst),
                    created_at = os.time(),
                }, meta)))
            end
            return "blob://" .. digest, dst
        end

        local function path_of(uri, opts)
            local h = parse_uri(uri)
            return util.join(blob_root(opts), h)
        end

        local function get_bytes(uri, opts)
            local p = path_of(uri, opts)
            if not fs.isfile(p) then error("ipc/blob: blob not found: " .. tostring(uri)) end
            return fs.read(p)
        end

        local function stat(uri, opts)
            local p = path_of(uri, opts)
            if not fs.isfile(p) then return nil end
            local mp = p .. ".meta.json"
            if fs.isfile(mp) then
                local ok, m = pcall(json.decode, fs.read(mp) or "{}")
                if ok and type(m) == "table" then return m end
            end
            return { sha256 = parse_uri(uri), size = fs.size(p) }
        end

        local function remove(uri, opts)
            local p = path_of(uri, opts)
            if fs.isfile(p) then fs.rm(p) end
            if fs.isfile(p .. ".meta.json") then fs.rm(p .. ".meta.json") end
        end

        local api = {
            put_bytes = put_bytes,
            put_file = put_file,
            path_of = path_of,
            get_bytes = get_bytes,
            stat = stat,
            remove = remove,
        }
        return {
            api = api,
            services = {
                ipc = { blob = { name = "blob", impl = api, priority = 10 } },
            },
        }
    end,
}
