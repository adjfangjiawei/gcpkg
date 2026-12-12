project('mimalloc_alloc_and_stats', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('mimalloc', required: false),
]
executable('mimalloc_alloc_and_stats', ['main.c'], dependencies: deps, install: true)
