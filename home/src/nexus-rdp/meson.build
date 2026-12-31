project('nexus-rdp', 'c', version: '0.1.0',
  default_options: ['c_std=gnu17', 'warning_level=2', 'buildtype=debugoptimized'])
add_project_arguments('-Wno-unused-parameter', '-Wno-missing-field-initializers', language: 'c')

cc = meson.get_compiler('c')
wayland_client = dependency('wayland-client')
wayland_scanner = find_program(dependency('wayland-scanner', native: true).get_variable('wayland_scanner'))
wp_dir = dependency('wayland-protocols').get_variable('pkgdatadir')

protos = {
  'ext-image-capture-source-v1': wp_dir / 'staging/ext-image-capture-source/ext-image-capture-source-v1.xml',
  'ext-image-copy-capture-v1': wp_dir / 'staging/ext-image-copy-capture/ext-image-copy-capture-v1.xml',
  'ext-foreign-toplevel-list-v1': wp_dir / 'staging/ext-foreign-toplevel-list/ext-foreign-toplevel-list-v1.xml',
  'linux-dmabuf-v1': wp_dir / 'stable/linux-dmabuf/linux-dmabuf-v1.xml',
  'ext-data-control-v1': wp_dir / 'staging/ext-data-control/ext-data-control-v1.xml',
  'wlr-virtual-pointer-unstable-v1': 'protocols/wlr-virtual-pointer-unstable-v1.xml',
  'virtual-keyboard-unstable-v1': 'protocols/virtual-keyboard-unstable-v1.xml',
  'hyprland-lock-notify-v1': 'protocols/hyprland-lock-notify-v1.xml',
}
proto_src = []
foreach name, xml : protos
  proto_src += custom_target(name + '-code', input: xml, output: name + '-protocol.c',
    command: [wayland_scanner, 'private-code', '@INPUT@', '@OUTPUT@'])
  proto_src += custom_target(name + '-header', input: xml, output: name + '-client-protocol.h',
    command: [wayland_scanner, 'client-header', '@INPUT@', '@OUTPUT@'])
endforeach

deps = [
  wayland_client,
  dependency('freerdp3'), dependency('freerdp-server3'), dependency('winpr3'),
  dependency('xkbcommon'), dependency('gbm'), dependency('libdrm'),
  dependency('libavcodec'), dependency('libavfilter'), dependency('libavutil'), dependency('libswscale'),
  cc.find_library('pam'),
  dependency('libpipewire-0.3'), dependency('xcursor'),
]

executable('nexus-rdpd',
  'src/main.c', 'src/peer.c', 'src/gfx.c', 'src/wl.c', 'src/capture_ext.c',
  'src/input_wl.c', 'src/encoder.c', 'src/outputs_hypr.c', 'src/auth.c',
  'src/gate.c', 'src/session.c', 'src/disp.c', 'src/pointer.c', 'src/channels.c',
  'src/clip.c', 'src/clipboard_wl.c', 'src/audio.c', 'src/camera.c', 'src/camera_proto.c', 'src/camera_pic.c', 'src/touch.c', 'src/mt_uinput.c', 'src/link.c', 'src/cursor_theme.c',
  proto_src,
  dependencies: deps, install: true)

executable('nexus-rdp-passwd', 'tools/nexus-rdp-passwd.c',
  dependencies: [dependency('winpr3')], install: true)

# meson test: need no desktop
test('clipboard', executable('test-clip-conv', 'tests/test_clip_conv.c', 'src/clipboard_wl.c', 'src/session.c',
  'src/gfx.c', 'src/disp.c', 'src/pointer.c', 'src/peer.c', 'src/channels.c', 'src/wl.c',
  'src/capture_ext.c', 'src/input_wl.c', 'src/encoder.c', 'src/outputs_hypr.c', 'src/auth.c',
  'src/audio.c', 'src/camera.c', 'src/camera_proto.c', 'src/camera_pic.c', 'src/touch.c', 'src/mt_uinput.c', 'src/gate.c', 'src/link.c', 'src/cursor_theme.c', proto_src,
  dependencies: deps, include_directories: include_directories('src'), build_by_default: false))
test('clipboard files', executable('test-clip-files', 'tests/test_clip_files.c', 'src/clipboard_wl.c', 'src/session.c',
  'src/gfx.c', 'src/disp.c', 'src/pointer.c', 'src/peer.c', 'src/channels.c', 'src/wl.c',
  'src/capture_ext.c', 'src/input_wl.c', 'src/encoder.c', 'src/outputs_hypr.c', 'src/auth.c',
  'src/audio.c', 'src/camera.c', 'src/camera_proto.c', 'src/camera_pic.c', 'src/touch.c', 'src/mt_uinput.c', 'src/gate.c', 'src/link.c', 'src/cursor_theme.c', proto_src,
  dependencies: deps, include_directories: include_directories('src'), build_by_default: false))
test('cursor shapes', executable('test-cursor-theme', 'tests/test_cursor_theme.c', 'src/cursor_theme.c', dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false))
test('camera', executable('test-camera', 'tests/test_camera.c', 'src/camera_proto.c', 'src/camera_pic.c', dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false))
test('capture', executable('test-capture', 'tests/test_capture.c', 'src/capture_ext.c', 'src/wl.c', proto_src,
  dependencies: deps + [dependency('wayland-server')], include_directories: include_directories('src'), build_by_default: false))
test('screen lock', executable('test-lock', 'tests/test_lock.c', 'src/wl.c', proto_src, dependencies: deps + [dependency('wayland-server')],
  include_directories: include_directories('src'), build_by_default: false))
# tools for measuring and trying out, built by name (ninja -C build send-wheel)
executable('bench-refine', 'tools/bench_refine.c', dependencies: deps, build_by_default: false)
executable('compare-color', 'tools/compare_color.c', 'src/encoder.c', dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false)
executable('bench-enc', 'tools/bench_enc.c', 'src/encoder.c', dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false)
executable('compare-codecs', 'tools/compare_codecs.c', dependencies: deps, build_by_default: false)
executable('send-wheel', 'tools/send_wheel.c', 'src/input_wl.c', 'src/wl.c', proto_src, dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false)
executable('send-keys', 'tools/send_keys.c', 'src/input_wl.c', 'src/wl.c', proto_src, dependencies: deps,
  include_directories: include_directories('src'), build_by_default: false)
