-- libquickjs 2025-04-26 -- atomic QuickJS embeddable ES2023 C library (no CLI binaries).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.make {
    name = "quickjs--bellard/libquickjs",
    version = "2025-04-26",
    license = "MIT",
    homepage = "https://bellard.org/quickjs/",
    description = "Atomic QuickJS ES2023 JavaScript engine C library (libquickjs.a + headers)",
    source = {
        url = "https://bellard.org/quickjs/quickjs-2025-04-26.tar.xz",
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        local mf = util.join(ctx.src, "Makefile")
        local txt = fs.read(mf)
        if txt and not txt:find("install-lib:", 1, true) then
            local addon = [[

install-lib: libquickjs.a
	mkdir -p "$(PREFIX)/lib/quickjs" "$(PREFIX)/include/quickjs"
	cp -f libquickjs.a "$(PREFIX)/lib/quickjs/libquickjs.a"
	ln -sf quickjs/libquickjs.a "$(PREFIX)/lib/libquickjs.a"
	cp -f quickjs.h quickjs-libc.h "$(PREFIX)/include/quickjs/"
]]
            fs.write(mf, txt .. addon)
        end
    end,
    make = {
        vars = function(ctx)
            return {
                PREFIX = ctx.prefix,
                CONFIG_CLANG = "y",
            }
        end,
        targets = { "libquickjs.a" },
        install_target = "install-lib",
    },
    exports = {
        includes = { "@PREFIX@/include/quickjs", "@PREFIX@/include" },
        libdirs = { "@PREFIX@/lib", "@PREFIX@/lib/quickjs" },
        libs = { "quickjs" },
        link_flags = { "-lm", "-ldl", "-lpthread" },
        binaries = {},
    },
}
