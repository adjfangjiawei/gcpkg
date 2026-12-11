-- activemq-cpp--apache 3.9.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "activemq-cpp--apache",
    version = "3.9.5",
    license = "Apache-2.0",
    homepage = "https://github.com/apache/activemq-cpp",
    description = "Apache ActiveMQ C++ CMS messaging client library",

    source = {
        url = "https://codeload.github.com/apache/activemq-cpp/tar.gz/refs/tags/activemq-cpp-3.9.5",
        strip = 1,
    },
    dependencies = { "apr--apache", "openssl", "zlib--madler" },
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
        configure_args = { "--disable-dependency-tracking", "--disable-doxygen-doc" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "activemq-cpp" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
