project('duktape_eval_js', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('duktape', required: false),
]
executable('duktape_eval_js', ['src/main.c'], dependencies: deps, install: true)
