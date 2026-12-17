// port-status: smoke

///|
test "AvCodec: version is linked and sane" {
  assert_true(@AvCodec.version_major() >= 58U)
  assert_true(@AvCodec.version_major() != 0U)
  assert_false(@AvCodec.error_message(-2).is_empty())
}

///|
test "AvCodec: codec_name resolves well-known ids" {
  // AV_CODEC_ID_AAC == 86018, AV_CODEC_ID_NONE == 0 in current headers;
  // assert via names only to avoid hardcoding enum values across versions.
  let name = @AvCodec.codec_name(86018)
  assert_eq(name, "aac")
  assert_false(@AvCodec.codec_name(0).is_empty())
}

///|
test "AvCodec: decoder_exists distinguishes absent names" {
  assert_true(@AvCodec.decoder_exists(@utf8.encode("aac")))
  assert_false(
    @AvCodec.decoder_exists(@utf8.encode("definitely-not-a-codec-xyz")),
  )
}
