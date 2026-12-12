project('giflib_lib_encode_decode', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('giflib-lib', required: false),
]
executable('giflib_lib_encode_decode', ['src/main.c'], dependencies: deps, install: true)
