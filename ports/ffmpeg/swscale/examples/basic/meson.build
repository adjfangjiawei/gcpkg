project('ffmpeg_swscale_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('ffmpeg-swscale', required: false),
]
executable('ffmpeg_swscale_basic', ['main.c'], dependencies: deps, install: true)
