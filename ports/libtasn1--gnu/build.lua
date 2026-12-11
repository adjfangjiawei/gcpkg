-- libtasn1 4.20.0 -- gcpkg port definition.
-- ASN.1 parser used by GnuTLS.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    name = "libtasn1--gnu",
    version = "4.20.0",
    license = "LGPL-2.1",
    homepage = "https://www.gnu.org/software/libtasn1/",
    description = "GNU ASN.1 parser library (CLI tools in libtasn1-cli)",
    source = {
        url = "https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.20.0.tar.gz",
        sha256 = "92e0e3bd4c02d4aeee76036b2ddd83f0c732ba4cda5cb71d583272b23587a76c",
        strip = 1,
    },
    dependencies = {},
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    post_install = function(ctx)
        -- CLI tools (asn1Coding, asn1Decoding, asn1Parser) are provided by atomic libtasn1-cli.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "tasn1",
      },
      binaries = {},
    },
}
