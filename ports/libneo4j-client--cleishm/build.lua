-- libneo4j-client--cleishm 2.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "libneo4j-client--cleishm",
    version = "2.2.0",
    license = "Apache-2.0",
    homepage = "https://github.com/cleishm/libneo4j-client",
    description = "C client library for the Neo4j graph database (Bolt protocol)",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/cleishm/libneo4j-client/tar.gz/refs/tags/v2.2.0",
        strip = 1,
    },
    dependencies = { "openssl" },
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            if fs.isfile(ctx.src .. "/autogen.sh") then
                ctx.exec({ "sh", "autogen.sh" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            else
                ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-werror", "--without-check" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "neo4j-client" },
        binaries = { "@PREFIX@/bin" },
    },
}
