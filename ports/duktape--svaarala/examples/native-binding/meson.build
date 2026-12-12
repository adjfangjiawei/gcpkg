project('duktape_native_binding', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('duktape', required: false),
]
executable('duktape_native_binding', ['src/main.c'], dependencies: deps, install: true)
