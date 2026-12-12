project('ffmpeg_avutil_md5_and_base64', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('ffmpeg-avutil', required: false),
]
executable('ffmpeg_avutil_md5_and_base64', ['src/main.c'], dependencies: deps, install: true)
