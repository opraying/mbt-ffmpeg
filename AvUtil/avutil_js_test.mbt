// port-status: accepted

///|
test "AvUtil (js): PixelFormat table and AudioFifo planar write/read" {
  match @AvUtil.PixelFormat::from_name("yuv444p") {
    Some(fmt) => {
      assert_eq(fmt.to_int(), @AvUtil.AV_PIX_FMT_YUV444P)
      assert_true(fmt.is_planar())
      assert_eq(fmt.bits_per_pixel(), 24)
    }
    None => abort("yuv444p must resolve on js")
  }
  let fifo = @AvUtil.AudioFifo::new(@AvUtil.AV_SAMPLE_FMT_S16P, 2, 4)
  // planar s16 stereo, 2 samples: L plane then R plane, 4 bytes each
  let data : Bytes = b"\x11\x00\x22\x00\x33\x00\x44\x00"
  fifo.write_bytes(data, 2)
  assert_eq(fifo.size(), 2)
  assert_eq(fifo.peek_bytes(2), data)
  let out = fifo.read_bytes(2)
  assert_eq(out, data)
  fifo.close()
}
