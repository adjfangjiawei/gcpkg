project('flatbuffers_flatc_version_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('flatbuffers-flatc', required: false),
]
executable('flatbuffers_flatc_version_check', ['src/main.c'], dependencies: deps, install: true)
