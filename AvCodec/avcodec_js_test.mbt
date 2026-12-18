// port-status: smoke

///|
test "AvCodec (js): Packet data round-trip and close" {
  let pkt = @AvCodec.Packet::with_data(b"\x01\x02\x03\x04")
  assert_eq(pkt.size(), 4)
  assert_eq(pkt.data(), b"\x01\x02\x03\x04")
  pkt.unref()
  assert_eq(pkt.size(), 0)
  pkt.close()
  assert_true(pkt.is_closed())
  assert_eq(@AvCodec.codec_name(@AvCodec.AV_CODEC_ID_PCM_S16LE), "pcm_s16le")
}
