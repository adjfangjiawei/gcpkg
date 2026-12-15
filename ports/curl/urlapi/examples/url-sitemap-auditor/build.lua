-- Independent gcpkg workspace build script for url-sitemap-auditor
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "url-sitemap-auditor",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/urlapi"),
      ctx.dep("ports/curl/noproxy"),
      ctx.dep("ports/pugixml--zeux"),
      ctx.dep("ports/libpsl--rockdaboot"),
      ctx.dep("ports/boost--boostorg/graph"),
      ctx.dep("ports/robotstxt--google"),
      ctx.dep("ports/abseil/strings"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
      ctx.dep("ports/tabulate--p-ranav"),
    },
    output = "bin/url-sitemap-auditor",
  })
end
