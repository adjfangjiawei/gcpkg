project('gcc_libssp_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gcc-libssp', required: false),
]
executable('gcc_libssp_01_basic', ['src/main.c'], dependencies: deps, install: true)
