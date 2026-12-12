project('llvm_project_libc_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-libc', required: false),
]
executable('llvm_project_libc_01_basic', ['src/main.c'], dependencies: deps, install: true)
