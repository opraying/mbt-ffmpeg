/*
 * mbt_ffmpeg_wasm.c: Emscripten C-ABI bridge for opraying/ffmpeg (--target js).
 *
 * Compiled with scripts/build-ffmpeg.sh wasm against LGPL libav*.a to produce
 * vendor/wasm/mbt_ffmpeg.mjs + vendor/wasm/mbt_ffmpeg.wasm.
 *
 * Loaded at runtime by wasm/bridge.mjs, which registers globalThis.__mbt_ffmpeg_wasm
 * consumed by FfmpegRuntime/runtime_js.mbt and each package's *_js.mbt backend.
 */

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef __EMSCRIPTEN__
#include <emscripten/emscripten.h>
#else
#define EMSCRIPTEN_KEEPALIVE
#endif

#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavformat/avio.h>
#include <libavutil/avutil.h>
#include <libavutil/error.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>

EMSCRIPTEN_KEEPALIVE
void *mbt_wasm_malloc(int32_t n) {
  return n > 0 ? malloc((size_t)n) : NULL;
}

EMSCRIPTEN_KEEPALIVE
void mbt_wasm_free(void *p) {
  if (p != NULL) {
    free(p);
  }
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_error_message(int32_t errnum, char *buf, int32_t cap) {
  if (buf == NULL || cap <= 0) {
    return AVERROR(EINVAL);
  }
  buf[0] = '\0';
  return av_strerror(errnum, buf, (size_t)cap);
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avutil_version(void) {
  return avutil_version();
}

EMSCRIPTEN_KEEPALIVE
const char *mbt_wasm_avutil_configuration(void) {
  return avutil_configuration();
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avcodec_version(void) {
  return avcodec_version();
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_decoder(int32_t codec_id) {
  return avcodec_find_decoder((enum AVCodecID)codec_id) != NULL ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_avcodec_find_decoder_by_name(const char *name, int32_t len) {
  if (name == NULL || len <= 0 || len >= 128) {
    return 0;
  }
  char tmp[128];
  memcpy(tmp, name, (size_t)len);
  tmp[len] = '\0';
  const AVCodec *c = avcodec_find_decoder_by_name(tmp);
  return c != NULL ? (int32_t)c->id : 0;
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_avformat_version(void) {
  return avformat_version();
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_swscale_version(void) {
  return swscale_version();
}

EMSCRIPTEN_KEEPALIVE
uint32_t mbt_wasm_swresample_version(void) {
  return swresample_version();
}

/* Memory-backed AVIOContext probe helper for browser ArrayBuffer/Uint8Array input. */
typedef struct {
  const uint8_t *data;
  int64_t size;
  int64_t pos;
} mbt_mem_avio_t;

static int mbt_mem_read(void *opaque, uint8_t *buf, int buf_size) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  int64_t rem = m->size - m->pos;
  if (rem <= 0) {
    return AVERROR_EOF;
  }
  int n = buf_size < rem ? buf_size : (int)rem;
  memcpy(buf, m->data + m->pos, (size_t)n);
  m->pos += n;
  return n;
}

static int64_t mbt_mem_seek(void *opaque, int64_t offset, int whence) {
  mbt_mem_avio_t *m = (mbt_mem_avio_t *)opaque;
  if (whence == AVSEEK_SIZE) {
    return m->size;
  }
  int64_t next = m->pos;
  if (whence == SEEK_SET) next = offset;
  else if (whence == SEEK_CUR) next = m->pos + offset;
  else if (whence == SEEK_END) next = m->size + offset;
  else return AVERROR(EINVAL);
  if (next < 0 || next > m->size) {
    return AVERROR(EINVAL);
  }
  m->pos = next;
  return m->pos;
}

/* Returns number of streams (>= 0) on success, or negative AVERROR on failure. */
EMSCRIPTEN_KEEPALIVE
int32_t mbt_wasm_probe_buffer(const uint8_t *data, int32_t len) {
  if (data == NULL || len <= 0) {
    return AVERROR(EINVAL);
  }
  mbt_mem_avio_t mem = { data, (int64_t)len, 0 };
  unsigned char *avio_buf = (unsigned char *)av_malloc(4096);
  if (avio_buf == NULL) {
    return AVERROR(ENOMEM);
  }
  AVIOContext *avio = avio_alloc_context(
      avio_buf, 4096, 0, &mem, mbt_mem_read, NULL, mbt_mem_seek);
  if (avio == NULL) {
    av_free(avio_buf);
    return AVERROR(ENOMEM);
  }
  AVFormatContext *fmt = avformat_alloc_context();
  if (fmt == NULL) {
    avio_context_free(&avio);
    return AVERROR(ENOMEM);
  }
  fmt->pb = avio;
  fmt->flags |= AVFMT_FLAG_CUSTOM_IO;
  int rc = avformat_open_input(&fmt, NULL, NULL, NULL);
  if (rc < 0) {
    avformat_free_context(fmt);
    avio_context_free(&avio);
    return rc;
  }
  rc = avformat_find_stream_info(fmt, NULL);
  int32_t streams = rc < 0 ? rc : (int32_t)fmt->nb_streams;
  avformat_close_input(&fmt);
  avio_context_free(&avio);
  return streams;
}
