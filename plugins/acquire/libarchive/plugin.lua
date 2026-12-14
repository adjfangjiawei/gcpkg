-- Native libarchive Extractor Plugin (Boundaries #6, #56, #57, #69, #71, #75).
-- Replaces C++ microkernel `BuiltinIO.cpp` libarchive coupling with an independent,
-- swappable native `.so` plugin providing composite `@container:*` & `@compress:*`.
return {
    init = function(scope, manifest)
        local native = nil
        local function get_native()
            if not native then native = scope:plugin(manifest.key) end
            return native
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            return get_native().extract(archive, dest, strip == nil and 1 or strip, {
                extract_paths = opts.extract_paths,
                max_bytes = opts.max_bytes,
                max_files = opts.max_files,
            })
        end

        local function capabilities()
            local n = get_native()
            if type(n.capabilities) == "function" then
                return n.capabilities()
            end
            return {}
        end

        local verifiedSet = nil
        if manifest and type(manifest.verified_provides) == "table" then
            verifiedSet = {}
            for _, cap in ipairs(manifest.verified_provides) do
                verifiedSet[tostring(cap)] = true
            end
        end
        local function has_verified(cap)
            return (verifiedSet == nil) or (verifiedSet[cap] == true)
        end

        local api = { name = "libarchive", extract = extract, capabilities = capabilities }
        local services = {
            extractor = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
            container_tar = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
            container_zip = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
            container_7z = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
        }
        if has_verified("@compress:gz") then
            services.compress_gz = { libarchive = { name = "libarchive", impl = api, priority = 10 } }
        end
        if has_verified("@compress:bz2") then
            services.compress_bz2 = { libarchive = { name = "libarchive", impl = api, priority = 10 } }
        end
        if has_verified("@compress:xz") then
            services.compress_xz = { libarchive = { name = "libarchive", impl = api, priority = 10 } }
        end
        if has_verified("@compress:zstd") then
            services.compress_zstd = { libarchive = { name = "libarchive", impl = api, priority = 10 } }
        end
        return {
            api = api,
            services = services,
        }
    end,
}
