-- Independent gcpkg workspace build script for jwt-pem-envelope-inspector
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "jwt-pem-envelope-inspector",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/base64"),
      ctx.dep("ports/curl/crypto-hmac"),
      ctx.dep("ports/curl/crypto-sha256"),
      ctx.dep("ports/openssl/crypto"),
      ctx.dep("ports/file--file"),
      ctx.dep("ports/libsodium--jedisct1"),
      ctx.dep("ports/yaml-cpp--jbeder"),
      ctx.dep("ports/abseil/strings"),
      ctx.dep("ports/abseil/time"),
      ctx.dep("ports/re2--google"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
      ctx.dep("ports/tabulate--p-ranav"),
    },
    output = "bin/jwt-pem-envelope-inspector",
  })
end
