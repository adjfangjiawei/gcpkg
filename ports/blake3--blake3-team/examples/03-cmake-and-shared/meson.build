project('blake3_03_cmake_and_shared', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('blake3', required: false),
]
executable('blake3_03_cmake_and_shared', ['src/main.c'], dependencies: deps, install: true)
