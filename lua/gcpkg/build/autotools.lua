-- Thin microkernel shim delegating to port `autoconf--gnu/build-rules` (`ports/build-systems.yaml`).
return require("gcpkg.build_rules").load("autotools")
