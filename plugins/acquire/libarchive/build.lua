return {
    build = function(ctx)
        local util = require("gcpkg.util")
        local laDep = ctx.dep("ports/libarchive/lib")
        local includes, libdirs, libs, rpaths = {}, {}, {}, {}
        local seenInc, seenLd, seenRp = {}, {}, {}

        local function add_dep_artifacts(m)
            if not m then return end
            for _, d in ipairs(m.includes or {}) do
                if d ~= "" and not seenInc[d] then seenInc[d] = true; includes[#includes + 1] = d end
            end
            for _, d in ipairs(m.libdirs or {}) do
                if d ~= "" and not seenLd[d] then seenLd[d] = true; libdirs[#libdirs + 1] = d end
            end
            for _, l in ipairs(m.libs or {}) do
                if l ~= "" then libs[#libs + 1] = l end
            end
            if m.scope == "store" and m.key and m.key ~= "" and #(m.libdirs or {}) > 0 then
                local base = (ctx.target_facts and ctx.target_facts.os == "macos") and "@loader_path" or "$ORIGIN"
                local rp = base .. "/../../../" .. tostring(m.key) .. "/lib"
                if not seenRp[rp] then seenRp[rp] = true; rpaths[#rpaths + 1] = rp end
            end
        end

        -- Collect transitive runtime link dependencies in reverse topological order
        -- so both static (`libarchive.a`) and shared (`libarchive.so`) builds link cleanly.
        add_dep_artifacts(laDep)
        local allDeps = ctx.deps() or {}
        for i = #allDeps, 1, -1 do
            local m = allDeps[i]
            if m and (not laDep or m.key ~= laDep.key) and m.exports_link_artifacts ~= false then
                add_dep_artifacts(m)
            end
        end
        if #libs == 0 then libs = { "archive" } end
        if not (ctx.target_facts and ctx.target_facts.os == "windows") then
            libs[#libs + 1] = "pthread"
            if not (ctx.target_facts and ctx.target_facts.os == "macos") then
                libs[#libs + 1] = "dl"
            end
        end

        ctx.compile_native_plugin({
            name = "gcpkg_libarchive",
            sources = { util.join(ctx.port_dir, "src", "libarchive_plugin.cpp") },
            includes = includes,
            libdirs = libdirs,
            libs = libs,
            rpaths = rpaths,
            std = "c++17",
            abi_mode = "gcpkg_vtable",
            symbol = "gcpkg_plugin_entry",
            thread_safe = true,
            isolation = "subprocess",
        })
        -- Record VerifiedProvides (§7.2 #5) based on actual backing `ports/libarchive/lib` feature set.
        local verifiedProvides = { "@container:tar", "@container:zip", "@container:7z" }
        local lf = (laDep and type(laDep.features) == "table") and laDep.features or nil
        if not lf or lf.zlib ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:gz" end
        if not lf or lf.bzip2 ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:bz2" end
        if not lf or lf.lzma ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:xz" end
        if not lf or lf.zstd ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:zstd" end
        ctx.set_manifest_field("verified_provides", verifiedProvides)

        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
    end,

    formal_install = function(ctx)
        local laDep = ctx.dep("ports/libarchive/lib")
        local verifiedProvides = { "@container:tar", "@container:zip", "@container:7z" }
        local lf = (laDep and type(laDep.features) == "table") and laDep.features or nil
        if not lf or lf.zlib ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:gz" end
        if not lf or lf.bzip2 ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:bz2" end
        if not lf or lf.lzma ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:xz" end
        if not lf or lf.zstd ~= false then verifiedProvides[#verifiedProvides + 1] = "@compress:zstd" end
        if ctx.intent and ctx.intent.record then
            ctx.intent.record("compile_native_plugin", {
                name = "gcpkg_libarchive",
                source = "src/libarchive_plugin.cpp",
                abi_mode = "gcpkg_vtable",
                isolation = "subprocess",
                verified_provides = verifiedProvides,
            })
        end
        return {
            plugin_entry = "share/gcpkg/plugin.lua",
            verified_provides = verifiedProvides,
        }
    end,
}
