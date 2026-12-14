local util = require("gcpkg.util")
return { activate = function(ctx, env, m) if not m or not m.prefix then return end; local sep = util.path_sep(); local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib"); env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir end }
