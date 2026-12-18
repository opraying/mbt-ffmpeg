///|
// port-status: accepted
//
// libavcodec (opraying/ffmpeg/AvCodec) — native + js shared surface.
// Decoder + encoder overlays, CodecParameters, Packet ergonomics.

///|
pub fn version_major() -> UInt32 {
  (avcodec_version() >> 16) & 0xFFU
}

///|
pub fn version_minor() -> UInt32 {
  (avcodec_version() >> 8) & 0xFFU
}

///|
pub fn version_micro() -> UInt32 {
  avcodec_version() & 0xFFU
}

///|
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
pub const AV_CODEC_ID_NONE : Int32 = 0

///|
pub const AV_CODEC_ID_MPEG4 : Int32 = 12

///|
pub const AV_CODEC_ID_RAWVIDEO : Int32 = 13

///|
pub const AV_CODEC_ID_H264 : Int32 = 27

///|
pub const AV_CODEC_ID_AAC : Int32 = 86018

///|
pub const AV_CODEC_ID_PCM_S16LE : Int32 = 65536

///|
/// `AVMEDIA_TYPE_UNKNOWN`.
pub const AVMEDIA_TYPE_UNKNOWN : Int32 = -1

///|
/// `AVMEDIA_TYPE_VIDEO`.
pub const AVMEDIA_TYPE_VIDEO : Int32 = 0

///|
/// `AVMEDIA_TYPE_AUDIO`.
pub const AVMEDIA_TYPE_AUDIO : Int32 = 1

///|
/// `AVMEDIA_TYPE_DATA`.
pub const AVMEDIA_TYPE_DATA : Int32 = 2

///|
/// `AVMEDIA_TYPE_SUBTITLE`.
pub const AVMEDIA_TYPE_SUBTITLE : Int32 = 3

///|
/// `AV_SAMPLE_FMT_NONE`.
pub const SAMPLE_FMT_NONE : Int32 = -1

///|
/// `AV_SAMPLE_FMT_U8`.
pub const SAMPLE_FMT_U8 : Int32 = 0

///|
/// `AV_SAMPLE_FMT_S16`.
pub const SAMPLE_FMT_S16 : Int32 = 1

///|
/// `AV_SAMPLE_FMT_S32`.
pub const SAMPLE_FMT_S32 : Int32 = 2

///|
/// `AV_SAMPLE_FMT_FLT`.
pub const SAMPLE_FMT_FLT : Int32 = 3

///|
/// `AV_SAMPLE_FMT_FLTP`.
pub const SAMPLE_FMT_FLTP : Int32 = 8

///|
/// `AV_CH_LAYOUT_MONO` (`AV_CH_FRONT_CENTER`).
pub const CHANNEL_LAYOUT_MONO : UInt64 = 4UL

///|
/// `AV_CH_LAYOUT_STEREO` (`AV_CH_FRONT_LEFT|AV_CH_FRONT_RIGHT`).
pub const CHANNEL_LAYOUT_STEREO : UInt64 = 3UL

///|
/// `AV_NOPTS_VALUE` (`INT64_MIN`): unset packet/frame timestamp.
pub const AV_NOPTS_VALUE : Int64 = -9223372036854775808L

///|
/// `AV_PKT_FLAG_KEY`: packet contains a keyframe.
pub const AV_PKT_FLAG_KEY : Int32 = 1

///|
/// Outcome of one `avcodec_receive_frame` attempt. Eagain and Eof are
/// VALUES, not errors; real decode failures raise FFmpegError.
pub(all) enum ReceiveOutcome {
  Frame(@AvUtil.Frame)
  Eagain
  Eof
}

///|
/// Outcome of one `avcodec_receive_packet` attempt. Eagain and Eof are
/// VALUES, not errors; real encode failures raise FFmpegError.
pub(all) enum ReceivePacketOutcome {
  Packet(Packet)
  Eagain
  Eof
}

///|
/// `avcodec_find_encoder(codec_id)` as an associated function.
pub fn Codec::find_encoder(codec_id : Int32) -> Codec? {
  find_encoder(codec_id)
}

///|
/// `avcodec_find_encoder_by_name(name)` as an associated function.
pub fn Codec::find_encoder_by_name(name : Bytes) -> Codec? {
  find_encoder_by_name(name)
}

///|
/// `avcodec_find_decoder(codec_id)` as an associated function.
pub fn Codec::find_decoder(codec_id : Int32) -> Codec? {
  find_decoder(codec_id)
}

///|
/// `avcodec_find_decoder_by_name(name)` as an associated function.
pub fn Codec::find_decoder_by_name(name : Bytes) -> Codec? {
  find_decoder_by_name(name)
}

///|
/// Packet payload alias of `Packet::data`.
pub fn Packet::data_bytes(self : Packet) -> Bytes {
  self.data()
}

///|
/// Allocate a packet pre-filled with a copy of `data` (alias of
/// `Packet::with_data`).
pub fn Packet::from_bytes(
  data : Bytes,
) -> Packet raise @FfmpegRuntime.FFmpegError {
  Packet::with_data(data)
}

///|
/// Open `ctx` as an encoder (`avcodec_open2`). Alias of `CodecContext::open`.
pub fn open_encoder(
  ctx : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  ctx.open(codec)
}

///|
/// Method alias for `open_encoder`.
pub fn CodecContext::open_encoder(
  self : CodecContext,
  codec : Codec,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.open(codec)
}

///|
/// Channel count alias of `CodecContext::channels`.
pub fn CodecContext::nb_channels(self : CodecContext) -> Int32 {
  self.channels()
}

///|
/// Channel count alias of `CodecParameters::channels`.
pub fn CodecParameters::nb_channels(self : CodecParameters) -> Int32 {
  self.channels()
}

///|
/// `avcodec_parameters_from_context` as a CodecContext method.
pub fn CodecContext::parameters_from_context(
  self : CodecContext,
) -> CodecParameters raise @FfmpegRuntime.FFmpegError {
  parameters_from_context(self)
}

///|
/// Method alias for `set_channels`.
pub fn CodecContext::set_nb_channels(
  self : CodecContext,
  channels : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.set_channels(channels)
}

///|
/// Decode/encode more than one frame at once (FF_THREAD_FRAME).
pub const FF_THREAD_FRAME : Int32 = 1

///|
/// Decode/encode more than one part of a single frame at once (FF_THREAD_SLICE).
pub const FF_THREAD_SLICE : Int32 = 2

///|
/// AV_PKT_DATA_PALETTE (0).
pub const AV_PKT_DATA_PALETTE : Int32 = 0

///|
/// AV_PKT_DATA_NEW_EXTRADATA (1).
pub const AV_PKT_DATA_NEW_EXTRADATA : Int32 = 1

///|
/// AV_PKT_DATA_DISPLAYMATRIX (5).
pub const AV_PKT_DATA_DISPLAYMATRIX : Int32 = 5

///|
/// AV_PKT_DATA_MASTERING_DISPLAY_METADATA (20).
pub const AV_PKT_DATA_MASTERING_DISPLAY_METADATA : Int32 = 20

///|
/// AV_PKT_DATA_CONTENT_LIGHT_LEVEL (22).
pub const AV_PKT_DATA_CONTENT_LIGHT_LEVEL : Int32 = 22

///|
/// AVSubtitleType constants.
pub const SUBTITLE_NONE : Int32 = 0

///|
pub const SUBTITLE_BITMAP : Int32 = 1

///|
pub const SUBTITLE_TEXT : Int32 = 2

///|
pub const SUBTITLE_ASS : Int32 = 3

///|
/// Subtitle codec IDs.
pub const AV_CODEC_ID_SRT : Int32 = 94216

///|
pub const AV_CODEC_ID_SUBRIP : Int32 = 94225

///|
pub const AV_CODEC_ID_ASS : Int32 = 94230

///|
/// One decoded or to-be-encoded subtitle rectangle (AVSubtitleRect).
pub(all) struct SubtitleRect {
  rect_type : Int32
  text : String
  ass : String
  x : Int32
  y : Int32
  w : Int32
  h : Int32
}

///|
/// Decoded or to-be-encoded subtitle frame (AVSubtitle).
pub(all) struct Subtitle {
  format : Int32
  start_display_time : UInt32
  end_display_time : UInt32
  pts : Int64
  rects : Array[SubtitleRect]
}

///|
fn sub_push_i32_le(buf : Array[Byte], v : Int32) -> Unit {
  buf.push((v & 0xFF).to_byte())
  buf.push(((v >> 8) & 0xFF).to_byte())
  buf.push(((v >> 16) & 0xFF).to_byte())
  buf.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn sub_push_i64_le(buf : Array[Byte], v : Int64) -> Unit {
  let lo = (v & 0xFFFFFFFFL).to_int()
  let hi = ((v >> 32) & 0xFFFFFFFFL).to_int()
  sub_push_i32_le(buf, lo)
  sub_push_i32_le(buf, hi)
}

///|
fn sub_read_i32_le(b : Bytes, off : Int) -> Int32 {
  let b0 = b[off].to_int()
  let b1 = b[off + 1].to_int()
  let b2 = b[off + 2].to_int()
  let b3 = b[off + 3].to_int()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn sub_read_i64_le(b : Bytes, off : Int) -> Int64 {
  let lo = sub_read_i32_le(b, off).to_int64() & 0xFFFFFFFFL
  let hi = sub_read_i32_le(b, off + 4).to_int64()
  (hi << 32) | lo
}

///|
fn sub_slice_bytes(b : Bytes, off : Int, len : Int) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < len; i = i + 1 {
    out.push(b[off + i])
  }
  Bytes::from_array(out)
}

///|
fn serialize_subtitle(sub : Subtitle) -> Bytes {
  let buf : Array[Byte] = []
  sub_push_i32_le(buf, sub.format)
  sub_push_i32_le(buf, sub.start_display_time.reinterpret_as_int())
  sub_push_i32_le(buf, sub.end_display_time.reinterpret_as_int())
  sub_push_i64_le(buf, sub.pts)
  sub_push_i32_le(buf, sub.rects.length())
  for r in sub.rects {
    sub_push_i32_le(buf, r.rect_type)
    sub_push_i32_le(buf, r.x)
    sub_push_i32_le(buf, r.y)
    sub_push_i32_le(buf, r.w)
    sub_push_i32_le(buf, r.h)
    let tb = @utf8.encode(r.text)
    sub_push_i32_le(buf, tb.length())
    for i = 0; i < tb.length(); i = i + 1 {
      buf.push(tb[i])
    }
    let ab = @utf8.encode(r.ass)
    sub_push_i32_le(buf, ab.length())
    for i = 0; i < ab.length(); i = i + 1 {
      buf.push(ab[i])
    }
  }
  Bytes::from_array(buf)
}

///|
fn deserialize_subtitle(b : Bytes) -> Subtitle? {
  if b.length() < 24 {
    return None
  }
  let format = sub_read_i32_le(b, 0)
  let start_display_time = sub_read_i32_le(b, 4).reinterpret_as_uint()
  let end_display_time = sub_read_i32_le(b, 8).reinterpret_as_uint()
  let pts = sub_read_i64_le(b, 12)
  let nrects = sub_read_i32_le(b, 20)
  let rects : Array[SubtitleRect] = []
  let mut off = 24
  for i = 0; i < nrects; i = i + 1 {
    if off + 24 > b.length() {
      break
    }
    let rect_type = sub_read_i32_le(b, off)
    let x = sub_read_i32_le(b, off + 4)
    let y = sub_read_i32_le(b, off + 8)
    let w = sub_read_i32_le(b, off + 12)
    let h = sub_read_i32_le(b, off + 16)
    let tlen = sub_read_i32_le(b, off + 20)
    off = off + 24
    if tlen < 0 || off + tlen + 4 > b.length() {
      break
    }
    let text = @utf8.decode_lossy(sub_slice_bytes(b, off, tlen))
    off = off + tlen
    let alen = sub_read_i32_le(b, off)
    off = off + 4
    if alen < 0 || off + alen > b.length() {
      break
    }
    let ass = @utf8.decode_lossy(sub_slice_bytes(b, off, alen))
    off = off + alen
    rects.push({ rect_type, text, ass, x, y, w, h })
  }
  Some({ format, start_display_time, end_display_time, pts, rects })
}
