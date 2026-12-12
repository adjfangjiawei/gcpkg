project('llvm_project_compiler_rt_sanitizer_common_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-compiler-rt-sanitizer-common', required: false),
]
executable('llvm_project_compiler_rt_sanitizer_common_01_basic', ['src/main.c'], dependencies: deps, install: true)
