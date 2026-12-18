// port-status: accepted

///|
extern "js" fn js_install_avdevice_mock() -> Unit =
  #| () => {
  #|   const calls = [];
  #|   const catalog = {
  #|     0: [ // input audio
  #|       { name: "pulse", long_name: "Pulse audio input", flags: 1 },
  #|       { name: "alsa", long_name: "ALSA audio input", flags: 1 },
  #|     ],
  #|     1: [ // input video
  #|       { name: "x11grab", long_name: "X11 screen capture, using XCB", flags: 1 },
  #|       { name: "video4linux2,v4l2", long_name: "Video4Linux2 device grab", flags: 1 },
  #|     ],
  #|     2: [ // output audio
  #|       { name: "pulse", long_name: "Pulse audio output", flags: 1 },
  #|     ],
  #|     3: [ // output video
  #|       { name: "xv", long_name: "XV (XVideo) output device", flags: 1 },
  #|     ],
  #|   };
  #|   globalThis.__mbt_ffmpeg_wasm = {
  #|     ready: true,
  #|     calls,
  #|     allocBytes: (bytes) => {
  #|       const buf = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || []);
  #|       const id = calls.length + 1;
  #|       globalThis.__mbt_ffmpeg_wasm._bufs = globalThis.__mbt_ffmpeg_wasm._bufs || {};
  #|       globalThis.__mbt_ffmpeg_wasm._bufs[id] = buf;
  #|       return id;
  #|     },
  #|     readBytes: (ptr, len) => {
  #|       const buf = (globalThis.__mbt_ffmpeg_wasm._bufs || {})[ptr | 0];
  #|       if (!buf) return new Uint8Array(0);
  #|       return buf.slice(0, len | 0);
  #|     },
  #|     free: (ptr) => {
  #|       if (globalThis.__mbt_ffmpeg_wasm._bufs) {
  #|         delete globalThis.__mbt_ffmpeg_wasm._bufs[ptr | 0];
  #|       }
  #|     },
  #|     errorMessage: (code) => "mock error " + (code | 0),
  #|     call: (name, ...args) => {
  #|       calls.push([name, ...args]);
  #|       if (name === "mbt_wasm_avdevice_version") {
  #|         return (60 << 16) | (3 << 8) | 100;
  #|       }
  #|       if (name === "mbt_wasm_avdevice_register_all") return 0;
  #|       if (name === "mbt_wasm_avdevice_count") {
  #|         const list = catalog[args[0] | 0] || [];
  #|         return list.length;
  #|       }
  #|       if (name === "mbt_wasm_avdevice_flags") {
  #|         const list = catalog[args[0] | 0] || [];
  #|         const d = list[args[1] | 0];
  #|         return d ? (d.flags | 0) : 0;
  #|       }
  #|       return 0;
  #|     },
  #|     callString: (name, ...args) => {
  #|       calls.push([name, ...args]);
  #|       if (name === "mbt_wasm_avdevice_configuration") {
  #|         return "--enable-avdevice (mock)";
  #|       }
  #|       if (name === "mbt_wasm_avdevice_license") {
  #|         return "LGPL version 2.1 or later";
  #|       }
  #|       if (name === "mbt_wasm_avdevice_name") {
  #|         const list = catalog[args[0] | 0] || [];
  #|         const d = list[args[1] | 0];
  #|         return d ? d.name : "";
  #|       }
  #|       if (name === "mbt_wasm_avdevice_long_name") {
  #|         const list = catalog[args[0] | 0] || [];
  #|         const d = list[args[1] | 0];
  #|         return d ? d.long_name : "";
  #|       }
  #|       return "";
  #|     },
  #|   };
  #| }

///|
extern "js" fn js_clear_avdevice_mock() -> Unit =
  #| () => { globalThis.__mbt_ffmpeg_wasm = undefined; }

///|
extern "js" fn js_avdevice_mock_call_count() -> Int32 =
  #| () => {
  #|   const b = globalThis.__mbt_ffmpeg_wasm;
  #|   return (b && Array.isArray(b.calls)) ? (b.calls.length | 0) : 0;
  #| }

///|
test "AvDevice (js): version/config/license fallbacks without Wasm" {
  js_clear_avdevice_mock()
  assert_eq(@AvDevice.version(), 0U)
  assert_eq(@AvDevice.version_major(), 0U)
  assert_eq(@AvDevice.version_minor(), 0U)
  assert_eq(@AvDevice.version_micro(), 0U)
  assert_eq(@AvDevice.configuration_string(), "js-wasm (uninitialized)")
  assert_eq(@AvDevice.license_string(), "js-wasm (uninitialized)")
  assert_eq(@AvDevice.FLAG_NOFILE, 1)
  assert_false(@AvDevice.error_message(-22).is_empty())
}

///|
test "AvDevice (js): register_all and empty lists without Wasm" {
  js_clear_avdevice_mock()
  @AvDevice.register_all()
  @AvDevice.register_all()
  assert_eq(@AvDevice.input_audio_devices().length(), 0)
  assert_eq(@AvDevice.input_video_devices().length(), 0)
  assert_eq(@AvDevice.output_audio_devices().length(), 0)
  assert_eq(@AvDevice.output_video_devices().length(), 0)
  match @AvDevice.find_input_device("pulse") {
    None => ()
    Some(_) => abort("uninitialized Wasm must yield empty input lists")
  }
  match @AvDevice.find_output_device("xv") {
    None => ()
    Some(_) => abort("uninitialized Wasm must yield empty output lists")
  }
  match @AvDevice.find_input_device("") {
    None => ()
    Some(_) => abort("empty name must be None")
  }
}

///|
test "AvDevice (js): mock Wasm dispatch for version / register / listing" {
  js_install_avdevice_mock()
  assert_eq(@AvDevice.version_major(), 60U)
  assert_eq(@AvDevice.version_minor(), 3U)
  assert_eq(@AvDevice.version_micro(), 100U)
  assert_eq(@AvDevice.configuration_string(), "--enable-avdevice (mock)")
  assert_eq(@AvDevice.license_string(), "LGPL version 2.1 or later")
  @AvDevice.register_all()
  let in_a = @AvDevice.input_audio_devices()
  assert_eq(in_a.length(), 2)
  assert_eq(in_a[0].name(), "pulse")
  assert_eq(in_a[0].long_name(), "Pulse audio input")
  assert_eq(in_a[0].flags(), @AvDevice.FLAG_NOFILE)
  assert_eq(in_a[1].name(), "alsa")
  let in_v = @AvDevice.input_video_devices()
  assert_eq(in_v.length(), 2)
  assert_eq(in_v[0].name(), "x11grab")
  assert_eq(in_v[1].name(), "video4linux2,v4l2")
  let out_a = @AvDevice.output_audio_devices()
  assert_eq(out_a.length(), 1)
  assert_eq(out_a[0].name(), "pulse")
  let out_v = @AvDevice.output_video_devices()
  assert_eq(out_v.length(), 1)
  assert_eq(out_v[0].name(), "xv")
  match @AvDevice.find_input_device("pulse") {
    Some(d) => assert_eq(d.long_name(), "Pulse audio input")
    None => abort("mock find pulse")
  }
  match @AvDevice.find_input_device("v4l2") {
    Some(d) => assert_eq(d.name(), "video4linux2,v4l2")
    None => abort("mock find v4l2 alias")
  }
  match @AvDevice.find_output_device("xv") {
    Some(d) => assert_eq(d.flags(), 1)
    None => abort("mock find xv")
  }
  match @AvDevice.find_input_device("this_device_does_not_exist_zz") {
    None => ()
    Some(_) => abort("mock must report unknown devices as None")
  }
  assert_true(js_avdevice_mock_call_count() > 0)
  js_clear_avdevice_mock()
}
