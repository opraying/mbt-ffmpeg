// port-status: accepted

///|
fn assert_devices_valid(devices : Array[@AvDevice.DeviceInfo]) -> Unit raise {
  for d in devices {
    assert_true(d.name().length() > 0)
    ignore(d.long_name())
    ignore(d.flags())
  }
}

///|
test "AvDevice: version / configuration / license" {
  // libavdevice majors: 60 (FFmpeg 6.1) … 62+ (FFmpeg 8/9).
  assert_true(@AvDevice.version() != 0U)
  assert_true(@AvDevice.version_major() >= 58U)
  assert_eq(@AvDevice.version_major(), (@AvDevice.version() >> 16) & 0xFFU)
  assert_eq(@AvDevice.version_minor(), (@AvDevice.version() >> 8) & 0xFFU)
  assert_eq(@AvDevice.version_micro(), @AvDevice.version() & 0xFFU)
  assert_false(@AvDevice.configuration_string().is_empty())
  assert_false(@AvDevice.license_string().is_empty())
  assert_true(@AvDevice.configuration().length() > 0)
  assert_true(@AvDevice.license().length() > 0)
  assert_false(@AvDevice.error_message(-22).is_empty())
  assert_eq(@AvDevice.FLAG_NOFILE, 1)
}

///|
test "AvDevice: register_all is idempotent" {
  @AvDevice.register_all()
  @AvDevice.register_all()
}

///|
test "AvDevice: input/output device enumeration does not crash" {
  @AvDevice.register_all()
  let in_a = @AvDevice.input_audio_devices()
  let in_v = @AvDevice.input_video_devices()
  let out_a = @AvDevice.output_audio_devices()
  let out_v = @AvDevice.output_video_devices()
  assert_devices_valid(in_a)
  assert_devices_valid(in_v)
  assert_devices_valid(out_a)
  assert_devices_valid(out_v)
  // Headless CI may have 0 devices; a second walk must match the first.
  assert_eq(in_a.length(), @AvDevice.input_audio_devices().length())
  assert_eq(in_v.length(), @AvDevice.input_video_devices().length())
  assert_eq(out_a.length(), @AvDevice.output_audio_devices().length())
  assert_eq(out_v.length(), @AvDevice.output_video_devices().length())
}

///|
test "AvDevice: find_input_device / find_output_device" {
  match @AvDevice.find_input_device("") {
    None => ()
    Some(_) => abort("empty input name must be None")
  }
  match @AvDevice.find_output_device("") {
    None => ()
    Some(_) => abort("empty output name must be None")
  }
  match @AvDevice.find_input_device("this_device_does_not_exist_zz") {
    None => ()
    Some(_) => abort("missing input device must be None")
  }
  match @AvDevice.find_output_device("this_device_does_not_exist_zz") {
    None => ()
    Some(_) => abort("missing output device must be None")
  }
  let in_a = @AvDevice.input_audio_devices()
  if in_a.length() > 0 {
    let first = in_a[0]
    match @AvDevice.find_input_device(first.name()) {
      Some(got) => assert_eq(got.name(), first.name())
      None => abort("find_input_device must return a listed audio device")
    }
  }
  let in_v = @AvDevice.input_video_devices()
  if in_v.length() > 0 {
    let first = in_v[0]
    // Alias match: first comma-separated token.
    let full = first.name()
    let mut end = 0
    while end < full.length() && full[end] != ',' {
      end = end + 1
    }
    let short_name = full[0:end].to_owned()
    match @AvDevice.find_input_device(short_name) {
      Some(got) => assert_true(got.name().length() > 0)
      None => abort("find_input_device must match the first short name")
    }
  }
  let out_a = @AvDevice.output_audio_devices()
  if out_a.length() > 0 {
    let first = out_a[0]
    match @AvDevice.find_output_device(first.name()) {
      Some(got) => assert_eq(got.name(), first.name())
      None => abort("find_output_device must return a listed audio device")
    }
  }
}
