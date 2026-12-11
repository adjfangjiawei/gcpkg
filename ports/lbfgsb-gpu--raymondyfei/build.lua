-- lbfgsb-gpu--raymondyfei 0.0.2019-a677708 -- CUDA GPU port (requires 'nvidia' SDK port).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "lbfgsb-gpu--raymondyfei",
    version = "0.0.2019-a677708",
    license = "BSD-3-Clause",
    homepage = "https://github.com/raymondyfei/lbfgsb-gpu",
    description = "GPU-accelerated L-BFGS-B bound-constrained numerical optimization library in CUDA",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/raymondyfei/lbfgsb-gpu/tar.gz/a6777081c545",
        strip = 1,
    },
    dependencies = { "nvidia" },
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(bindir); fs.mkdirs(incdir); fs.mkdirs(libdir)
        if fs.isfile(util.join(ctx.src, "CMakeLists.txt")) then
            local cmake = require("gcpkg.build.auto")
            return cmake.build(ctx)
        elseif fs.isfile(util.join(ctx.src, "Makefile")) or fs.isfile(util.join(ctx.src, "makefile")) then
            ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4) }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        else
            ctx.exec({ "bash", "-c", 'shopt -s nullglob; for f in *.cu src/*.cu; do nvcc -O2 "$f" -o "' .. bindir .. '/$(basename "$f" .cu)"; done' }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        end
        ctx.exec({ "bash", "-c", "find . -maxdepth 2 -type f -executable ! -name '*.sh' -exec cp -a {} " .. bindir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "bash", "-c", "find . -maxdepth 3 \\( -name '*.h' -o -name '*.hpp' -o -name '*.cuh' \\) -exec cp -a {} " .. incdir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "bash", "-c", "find . -maxdepth 3 \\( -name '*.a' -o -name '*.so*' \\) -exec cp -a {} " .. libdir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "lbfgsb_gpu" },
            binaries = { bindir },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lbfgsb_gpu" },
        binaries = { "@PREFIX@/bin" },
    },
}
