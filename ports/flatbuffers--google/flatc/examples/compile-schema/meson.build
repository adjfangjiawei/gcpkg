project('flatbuffers_flatc_compile_schema', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('flatbuffers-flatc', required: false),
]
executable('flatbuffers_flatc_compile_schema', ['src/main.c'], dependencies: deps, install: true)
