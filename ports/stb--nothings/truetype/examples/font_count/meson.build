project('stb_truetype_font_count', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('stb-truetype'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('stb_truetype_font_count', ['src/main.c'], dependencies: deps, install: true)
