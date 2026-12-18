///|
// port-status: accepted
//
// libswscale (opraying/ffmpeg/SwScale) — native + js shared surface.
//
// - **Overlay**: owning `SwsContext` over `SwsContext*` (GC external
//   object, Class-A finalizer `sws_freeContext`; explicit idempotent
//   `close()`), `SwsContext::new` / `get_cached_context`, colorspace
//   (`set_colorspace_details` + `SWS_CS_*`), Frame-to-Frame `scale_frame`
//   and packed-`Bytes` helpers via AvUtil `copy_plane_from` / `plane_bytes`.
//   Mirrors rust-ffmpeg `software::scaling`.

///|
pub fn version_major() -> UInt32 {
  (swscale_version() >> 16) & 0xFFU
}

///|
pub fn version_minor() -> UInt32 {
  (swscale_version() >> 8) & 0xFFU
}

///|
pub fn version_micro() -> UInt32 {
  swscale_version() & 0xFFU
}

///|
/// `error_message` passthrough (av_strerror lives in libavutil).
pub fn error_message(code : Int32) -> String {
  @FfmpegRuntime.error_message(code)
}

///|
/// `AV_PIX_FMT_NONE` (-1) — sentinel; rejected by `get_context`.
pub const AV_PIX_FMT_NONE : Int32 = -1

///|
/// `AV_PIX_FMT_YUV420P` (0) — planar YUV 4:2:0.
pub const AV_PIX_FMT_YUV420P : Int32 = 0

///|
/// `AV_PIX_FMT_RGB24` (2) — packed RGB 8:8:8.
pub const AV_PIX_FMT_RGB24 : Int32 = 2

///|
/// `AV_PIX_FMT_BGR24` (3) — packed BGR 8:8:8.
pub const AV_PIX_FMT_BGR24 : Int32 = 3

///|
/// `AV_PIX_FMT_YUV422P` (4) — planar YUV 4:2:2.
pub const AV_PIX_FMT_YUV422P : Int32 = 4

///|
/// `AV_PIX_FMT_GRAY8` (8) — 8-bit grayscale.
pub const AV_PIX_FMT_GRAY8 : Int32 = 8

///|
/// `AV_PIX_FMT_NV12` (23) — planar YUV 4:2:0 with interleaved chroma.
pub const AV_PIX_FMT_NV12 : Int32 = 23

///|
/// `AV_PIX_FMT_RGBA` (26) — packed RGBA 8:8:8:8.
pub const AV_PIX_FMT_RGBA : Int32 = 26

///|
/// `AV_PIX_FMT_BGRA` (28) — packed BGRA 8:8:8:8.
pub const AV_PIX_FMT_BGRA : Int32 = 28

///|
/// `SWS_FAST_BILINEAR` (1 << 0).
pub const SWS_FAST_BILINEAR : Int32 = 1

///|
/// `SWS_BILINEAR` (1 << 1) — the usual default scaler.
pub const SWS_BILINEAR : Int32 = 2

///|
/// `SWS_BICUBIC` (1 << 2).
pub const SWS_BICUBIC : Int32 = 4

///|
/// `SWS_X` (1 << 3) — experimental.
pub const SWS_X : Int32 = 8

///|
/// `SWS_POINT` (1 << 4) — nearest neighbour.
pub const SWS_POINT : Int32 = 16

///|
/// `SWS_AREA` (1 << 5) — area averaging (good for downscaling).
pub const SWS_AREA : Int32 = 32

///|
/// `SWS_BICUBLIN` (1 << 6).
pub const SWS_BICUBLIN : Int32 = 64

///|
/// `SWS_GAUSS` (1 << 7).
pub const SWS_GAUSS : Int32 = 128

///|
/// `SWS_SINC` (1 << 8).
pub const SWS_SINC : Int32 = 256

///|
/// `SWS_LANCZOS` (1 << 9).
pub const SWS_LANCZOS : Int32 = 512

///|
/// `SWS_SPLINE` (1 << 10).
pub const SWS_SPLINE : Int32 = 1024

///|
/// `SWS_STRICT` (1 << 11) — error out on underspecified conversions.
pub const SWS_STRICT : Int32 = 2048

///|
/// `SWS_PRINT_INFO` (1 << 12) — verbose libav log of scaling parameters.
pub const SWS_PRINT_INFO : Int32 = 4096

///|
/// `SWS_FULL_CHR_H_INT` (1 << 13).
pub const SWS_FULL_CHR_H_INT : Int32 = 8192

///|
/// `SWS_FULL_CHR_H_INP` (1 << 14).
pub const SWS_FULL_CHR_H_INP : Int32 = 16384

///|
/// `SWS_DIRECT_BGR` (1 << 15).
pub const SWS_DIRECT_BGR : Int32 = 32768

///|
/// `SWS_ACCURATE_RND` (1 << 18) — bit-exact rounding.
pub const SWS_ACCURATE_RND : Int32 = 262144

///|
/// `SWS_BITEXACT` (1 << 19) — force bit-exact output.
pub const SWS_BITEXACT : Int32 = 524288

///|
/// `SWS_UNSTABLE` (1 << 20) — allow experimental code paths (testing only).
pub const SWS_UNSTABLE : Int32 = 1048576

///|
/// `SWS_ERROR_DIFFUSION` (1 << 23).
pub const SWS_ERROR_DIFFUSION : Int32 = 8388608

///|
/// `SWS_CS_ITU709` / BT.709 YUV↔RGB coefficients.
pub const SWS_CS_ITU709 : Int32 = 1

///|
/// Alias of `SWS_CS_ITU709` (BT.709).
pub const SWS_CS_BT709 : Int32 = 1

///|
/// `SWS_CS_FCC`.
pub const SWS_CS_FCC : Int32 = 4

///|
/// `SWS_CS_ITU601` / BT.601 / SMPTE 170M.
pub const SWS_CS_ITU601 : Int32 = 5

///|
/// Alias of `SWS_CS_ITU601` (BT.601).
pub const SWS_CS_BT601 : Int32 = 5

///|
/// `SWS_CS_ITU624` (same table as ITU 601).
pub const SWS_CS_ITU624 : Int32 = 5

///|
/// `SWS_CS_SMPTE170M` (same table as ITU 601).
pub const SWS_CS_SMPTE170M : Int32 = 5

///|
/// `SWS_CS_SMPTE240M`.
pub const SWS_CS_SMPTE240M : Int32 = 7

///|
/// `SWS_CS_DEFAULT` (ITU 601).
pub const SWS_CS_DEFAULT : Int32 = 5

///|
/// `SWS_CS_BT2020`.
pub const SWS_CS_BT2020 : Int32 = 9

///|
/// Identity contrast/saturation in 16.16 fixed point (`1 << 16`).
pub const SWS_CS_IDENTITY : Int32 = 65536

///|
fn check_sws_geometry(
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if src_w <= 0 ||
    src_h <= 0 ||
    dst_w <= 0 ||
    dst_h <= 0 ||
    src_format == AV_PIX_FMT_NONE ||
    dst_format == AV_PIX_FMT_NONE {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
}

///|
/// Bytes-per-pixel for packed single-plane formats the Bytes helpers accept.
fn packed_bytes_per_pixel(fmt : Int32) -> Int32? {
  if fmt == AV_PIX_FMT_RGB24 || fmt == AV_PIX_FMT_BGR24 {
    Some(3)
  } else if fmt == AV_PIX_FMT_RGBA || fmt == AV_PIX_FMT_BGRA {
    Some(4)
  } else if fmt == AV_PIX_FMT_GRAY8 {
    Some(1)
  } else {
    None
  }
}

///|
fn ensure_video_buffer(
  frame : @AvUtil.Frame,
  width : Int32,
  height : Int32,
  format : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  if !frame.has_plane(0) {
    frame.set_width(width)
    frame.set_height(height)
    frame.set_format(format)
    frame.get_buffer(0)
  }
}

///|
/// Copy tightly packed `src` rows into `frame` plane 0, honoring linesize
/// padding via `copy_plane_from`.
fn copy_packed_plane(
  frame : @AvUtil.Frame,
  src : Bytes,
  width_bytes : Int32,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  let stride = frame.plane_linesize(0)
  let h = frame.height()
  if stride <= 0 || h <= 0 || width_bytes <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let row = width_bytes.to_int()
  let expected = row * h.to_int()
  if src.length() < expected {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  if stride == width_bytes {
    frame.copy_plane_from(0, src)
    return
  }
  let st = stride.to_int()
  let hh = h.to_int()
  let padded = Bytes::makei(st * hh, fn(i) {
    let y = i / st
    let x = i % st
    if x < row {
      src[y * row + x]
    } else {
      b'\x00'
    }
  })
  frame.copy_plane_from(0, padded)
}

///|
/// Read plane 0 as tightly packed rows (linesize padding stripped).
fn read_packed_plane(
  frame : @AvUtil.Frame,
  width_bytes : Int32,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  let stride = frame.plane_linesize(0)
  let h = frame.height()
  if stride <= 0 || h <= 0 || width_bytes <= 0 {
    @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
  }
  let total = stride * h
  match frame.plane_bytes(0, total) {
    None => {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      Bytes::make(0, b'\x00')
    }
    Some(padded) =>
      if stride == width_bytes {
        padded
      } else {
        let row = width_bytes.to_int()
        let st = stride.to_int()
        let hh = h.to_int()
        Bytes::makei(row * hh, fn(i) {
          let y = i / row
          let x = i % row
          padded[y * st + x]
        })
      }
  }
}

///|
/// `SwsContext::new` — rust-ffmpeg `Context::get` / `sws_getContext`.
pub fn SwsContext::new(
  src_w : Int32,
  src_h : Int32,
  src_format : Int32,
  dst_w : Int32,
  dst_h : Int32,
  dst_format : Int32,
  flags : Int32,
) -> SwsContext raise @FfmpegRuntime.FFmpegError {
  get_context(src_w, src_h, src_format, dst_w, dst_h, dst_format, flags)
}

///|
/// Apply colorspace tables with identity brightness/contrast/saturation.
pub fn SwsContext::set_colorspace(
  self : SwsContext,
  src_colorspace : Int32,
  src_full_range : Bool,
  dst_colorspace : Int32,
  dst_full_range : Bool,
) -> Unit raise @FfmpegRuntime.FFmpegError {
  self.set_colorspace_details(
    src_colorspace,
    src_full_range,
    dst_colorspace,
    dst_full_range,
    0,
    SWS_CS_IDENTITY,
    SWS_CS_IDENTITY,
  )
}

///|
/// Scale packed-format `src_pixels` (row-major, no padding) into `dst`
/// and return tightly packed destination plane-0 bytes. Both frames are
/// allocated from this context's geometry if they have no plane 0 yet.
/// Only RGB24 / BGR24 / RGBA / BGRA / GRAY8 are accepted.
pub fn SwsContext::scale_packed(
  self : SwsContext,
  src : @AvUtil.Frame,
  src_pixels : Bytes,
  dst : @AvUtil.Frame,
) -> Bytes raise @FfmpegRuntime.FFmpegError {
  match packed_bytes_per_pixel(self.src_format()) {
    None => {
      @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
      Bytes::make(0, b'\x00')
    }
    Some(src_bpp) =>
      match packed_bytes_per_pixel(self.dst_format()) {
        None => {
          @FfmpegRuntime.check(@FfmpegRuntime.averror_einval())
          Bytes::make(0, b'\x00')
        }
        Some(dst_bpp) => {
          ensure_video_buffer(
            src,
            self.src_width(),
            self.src_height(),
            self.src_format(),
          )
          ensure_video_buffer(
            dst,
            self.dst_width(),
            self.dst_height(),
            self.dst_format(),
          )
          copy_packed_plane(src, src_pixels, self.src_width() * src_bpp)
          self.scale_frame(src, dst)
          read_packed_plane(dst, self.dst_width() * dst_bpp)
        }
      }
  }
}
