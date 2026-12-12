-- libtasn1 4.20.0 -- gcpkg port definition.
-- ASN.1 parser used by GnuTLS.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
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
