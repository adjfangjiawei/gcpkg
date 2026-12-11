-- pdfium-fxcodec -- atomic pdfium component port (//core/fxcodec:fxcodec).
return {
    name = "pdfium/fxcodec",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic JBIG2/JPEG2000/Flate/CCITT image decoders",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "pdfium/fxcrt", "zlib--madler", "libjpeg-turbo" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxcodec:fxcodec",
            header_dirs = { "core/fxcodec" },
            lib_names = { "fxcodec" },
        })
    end,
}
