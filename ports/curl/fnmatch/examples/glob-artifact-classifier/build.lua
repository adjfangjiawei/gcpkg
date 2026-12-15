-- Independent gcpkg workspace build script for glob-artifact-classifier
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "glob-artifact-classifier",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/fnmatch"),
      ctx.dep("ports/xxhash--cyan4973/xxh64"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
      ctx.dep("ports/tabulate--p-ranav"),
    },
    output = "bin/glob-artifact-classifier",
  })
end
