-- Thin microkernel shim delegating to port `cc/build-rules` (`ports/build-systems.yaml`).
return require("gcpkg.build_rules").load("cc")
