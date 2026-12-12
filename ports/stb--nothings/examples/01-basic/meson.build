project('stb_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('stb'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('stb_01_basic', ['src/main.c'], dependencies: deps, install: true)
