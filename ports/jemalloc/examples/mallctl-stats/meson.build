project('jemalloc_mallctl_stats', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('jemalloc', required: false),
]
executable('jemalloc_mallctl_stats', ['src/main.c'], dependencies: deps, install: true)
