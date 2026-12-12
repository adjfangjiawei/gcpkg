project('wasmtime_c_engine_init', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('wasmtime-c', required: false),
]
executable('wasmtime_c_engine_init', ['main.c'], dependencies: deps, install: true)
