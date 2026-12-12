project('gperf_keyword_hash', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gperf', required: false),
]
executable('gperf_keyword_hash', ['src/main.c'], dependencies: deps, install: true)
