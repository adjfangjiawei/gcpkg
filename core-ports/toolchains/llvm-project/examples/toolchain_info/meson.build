project('llvm_project_toolchain_info', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project', required: false),
]
executable('llvm_project_toolchain_info', ['main.c'], dependencies: deps, install: true)
