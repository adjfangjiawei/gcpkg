project('luajit_jit_eval', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('luajit', required: false),
]
executable('luajit_jit_eval', ['main.c'], dependencies: deps, install: true)
