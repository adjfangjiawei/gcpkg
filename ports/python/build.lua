-- CPython 3.12.8 -- tool port: python3, libpython3.12.so (and a PIC
-- libpython3.12.a), and headers.  Shared + PIC is the default so every
-- source-built loadable Python binding can link without a system Python.
-- port.dependency_env() prepends <prefix>/bin to PATH and adds
-- <prefix>/lib/python3/site-packages to PYTHONPATH for every dependent.
-- The Python adapter (gcpkg.build.python / recipe.python) installs packages
-- into exactly that site-packages directory.
local recipe = require("gcpkg.recipe")
return recipe.autotools {
    autotools = {
        args = {},
    },
    -- Isolate pkg-config from a non-PIC static ncurses in another store; with
    -- --enable-shared the interpreter links the system shared runtime libs,
    -- not those static archives.  Embed a store-local rpath so the installed
    -- python3 finds libpythonX.Y.so without any LD_LIBRARY_PATH at runtime.
    pre_build = function(ctx)
        ctx.env.PKG_CONFIG_LIBDIR = "/nonexistent-gcpkg-pkgconfig"
        ctx.env.PKG_CONFIG_PATH = ""
        local function add_flag(key, flag)
            local prev = ctx.env[key]
            if not prev or prev == "" then ctx.env[key] = flag; return end
            for token in prev:gmatch("%S+") do
                if token == flag then return end
            end
            ctx.env[key] = prev .. " " .. flag
        end
        add_flag("LDFLAGS", "-Wl,-rpath," .. ctx.prefix .. "/lib")
    end,
    exports = function(ctx)
        local mm = tostring(ctx.version or "3.12"):match("^(%d+%.%d+)") or "3.12"
        return {
            includes = { ctx.prefix .. "/include/python" .. mm },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "python" .. mm },
            binaries = { ctx.prefix .. "/bin" },
        }
    end,
}
