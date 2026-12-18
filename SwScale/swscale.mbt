///|
// port-status: smoke
//
// libswscale (opraying/ffmpeg/SwScale) — native + js shared surface.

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
/// `SWS_ACCURATE_RND` (1 << 18) — bit-exact rounding.
pub const SWS_ACCURATE_RND : Int32 = 262144

///|
/// `SWS_BITEXACT` (1 << 19) — force bit-exact output.
pub const SWS_BITEXACT : Int32 = 524288

///|
/// `SWS_UNSTABLE` (1 << 20) — allow experimental code paths (testing only).
pub const SWS_UNSTABLE : Int32 = 1048576

// ---------------------------------------------------------------------
// Common pixel formats (`enum AVPixelFormat` in libavutil/pixfmt.h).
// The full enum crosses as Int32; these are the formats scaling
// callers reach for most. Values are ABI-stable.
// ---------------------------------------------------------------------

///|
/// `AV_PIX_FMT_NONE` (-1) — sentinel; rejected by `get_context`.
