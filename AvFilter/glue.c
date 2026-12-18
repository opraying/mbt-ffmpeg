/*
 * AvFilter glue (port-status: accepted) — graph lifecycle + buffersrc/sink.
 *
 * `AVFilterGraph*` ownership follows the AvFormat/glue.c law: the
 * MoonBit value is a `moonbit_make_external_object` payload holding the
 * raw pointer; its finalizer calls avfilter_graph_free (Class A: direct,
 * non-blocking, no GIL release, no MoonBit upcall). Filter instances
 * (`AVFilterContext*`) are owned by the graph and looked up by name;
 * they are never wrapped as independently-freed GC objects.
 *
 * FFmpeg 6.1–9.x compatibility:
 *  - `avfilter_filter_pad_count` (FFmpeg 5.1+); never the removed
 *    `avfilter_pad_count`.
 *  - `avfilter_graph_alloc_filter` + `avfilter_init_str` instead of
 *    `avfilter_graph_create_filter` (deprecated on some 8.x/9.x trees).
 *  - Channel count via `av_buffersink_get_ch_layout` (portable across
 *    6.1–9.x; `av_buffersink_get_channels` is a thin wrapper on 6.1).
 *  - `av_buffersrc_close` for EOF (FFmpeg 4.4+).
 *  - `AVChannelLayout` / `av_channel_layout_from_mask` (FFmpeg 5.1+).
 *
 * Frames cross through the AvUtil contract (`mbt_avutil_frame_ptr`).
 * Error channel: FixedArray[Int32] `errbuf` where an out-code is needed;
 * otherwise the function returns the AVERROR int32.
 */

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavfilter/buffersrc.h>
#include <libavutil/channel_layout.h>
#include <libavutil/error.h>
#include <libavutil/frame.h>
#include <libavutil/mem.h>
#include <libavutil/rational.h>
#include <libavutil/samplefmt.h>
#include <stdio.h>
#include <moonbit.h>

typedef void *moonbit_value_t;

extern moonbit_bytes_t mbt_ffmpeg_copy_cstring(const char *s);
extern char *mbt_ffmpeg_path_to_cstr(moonbit_bytes_t b, char *stack_buf,
                                     size_t stack_cap, int *heap_flag,
                                     int32_t *errnum);
extern void mbt_ffmpeg_free_cstr(char *p, int heap_flag);
extern void *mbt_avutil_frame_ptr(moonbit_value_t handle);

/* ------------------------------------------------------------------ */
/* FilterGraph external-object handle                                  */
/* ------------------------------------------------------------------ */

typedef struct {
  AVFilterGraph *graph;
} mbt_filter_graph_t;

static void mbt_filter_graph_finalize(void *p) {
  mbt_filter_graph_t *h = (mbt_filter_graph_t *)p;
  if (h != NULL && h->graph != NULL) {
    avfilter_graph_free(&h->graph);
    h->graph = NULL;
  }
}

static moonbit_value_t mbt_wrap_filter_graph(AVFilterGraph *graph) {
  mbt_filter_graph_t *h = (mbt_filter_graph_t *)moonbit_make_external_object(
      mbt_filter_graph_finalize, sizeof(mbt_filter_graph_t));
  h->graph = graph;
  return (moonbit_value_t)h;
}

static AVFilterGraph *mbt_unwrap_graph(moonbit_value_t obj) {
  if (obj == NULL) {
    return NULL;
  }
  return ((mbt_filter_graph_t *)obj)->graph;
}

static int32_t *mbt_err_slot(void *errbuf) {
  if (errbuf != NULL && Moonbit_array_length(errbuf) > 0) {
    return (int32_t *)errbuf;
  }
  return NULL;
}

static void mbt_set_err(void *errbuf, int32_t code) {
  int32_t *slot = mbt_err_slot(errbuf);
  if (slot != NULL) {
    *slot = code;
  }
}

/*
 * Borrowed NUL-terminated view of a MoonBit Bytes path/name. Stack
 * buffer is used when it fits; otherwise heap (caller must
 * mbt_ffmpeg_free_cstr). Returns NULL on interior-NUL / OOM.
 */
static char *mbt_bytes_cstr(moonbit_bytes_t b, char *stack, size_t stack_cap,
                            int *heap_flag, int32_t *err) {
  *heap_flag = 0;
  if (b == NULL) {
    *err = AVERROR(EINVAL);
    return NULL;
  }
  return mbt_ffmpeg_path_to_cstr(b, stack, stack_cap, heap_flag, err);
}

static AVFilterContext *mbt_lookup_ctx(AVFilterGraph *graph, moonbit_bytes_t name,
                                       int32_t *err) {
  if (graph == NULL) {
    *err = AVERROR(EINVAL);
    return NULL;
  }
  char stack[256];
  int heap = 0;
  int32_t errnum = 0;
  char *s = mbt_bytes_cstr(name, stack, sizeof(stack), &heap, &errnum);
  if (s == NULL) {
    *err = errnum != 0 ? errnum : AVERROR(EINVAL);
    return NULL;
  }
  AVFilterContext *ctx = avfilter_graph_get_filter(graph, s);
  mbt_ffmpeg_free_cstr(s, heap);
  if (ctx == NULL) {
    *err = AVERROR(ENOENT);
    return NULL;
  }
  return ctx;
}

/* ------------------------------------------------------------------ */
/* Version / configuration / license                                   */
/* ------------------------------------------------------------------ */

moonbit_bytes_t mbt_avfilter_configuration_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avfilter_configuration());
}

moonbit_bytes_t mbt_avfilter_license_bytes(void) {
  return mbt_ffmpeg_copy_cstring(avfilter_license());
}

/*
 * Lookup `avfilter_get_by_name`. metabuf[0] = found (1/0), [1] =
 * num_inputs, [2] = num_outputs, [3] = flags. Returns description
 * bytes (empty when not found).
 */
moonbit_bytes_t mbt_avfilter_find_by_name(moonbit_bytes_t name, void *metabuf) {
  int32_t *meta = mbt_err_slot(metabuf);
  if (meta != NULL) {
    meta[0] = 0;
    if (Moonbit_array_length(metabuf) > 1) {
      meta[1] = 0;
    }
    if (Moonbit_array_length(metabuf) > 2) {
      meta[2] = 0;
    }
    if (Moonbit_array_length(metabuf) > 3) {
      meta[3] = 0;
    }
  }
  char stack[256];
  int heap = 0;
  int32_t errnum = 0;
  char *s = mbt_bytes_cstr(name, stack, sizeof(stack), &heap, &errnum);
  if (s == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  const AVFilter *f = avfilter_get_by_name(s);
  mbt_ffmpeg_free_cstr(s, heap);
  if (f == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  if (meta != NULL) {
    meta[0] = 1;
    if (Moonbit_array_length(metabuf) > 1) {
      meta[1] = (int32_t)avfilter_filter_pad_count(f, 0);
    }
    if (Moonbit_array_length(metabuf) > 2) {
      meta[2] = (int32_t)avfilter_filter_pad_count(f, 1);
    }
    if (Moonbit_array_length(metabuf) > 3) {
      meta[3] = (int32_t)f->flags;
    }
  }
  return mbt_ffmpeg_copy_cstring(f->description);
}

/* ------------------------------------------------------------------ */
/* Graph lifecycle                                                     */
/* ------------------------------------------------------------------ */

void *mbt_avfilter_graph_new(void *errbuf) {
  AVFilterGraph *g = avfilter_graph_alloc();
  if (g == NULL) {
    mbt_set_err(errbuf, AVERROR(ENOMEM));
    return NULL;
  }
  return mbt_wrap_filter_graph(g);
}

void mbt_avfilter_graph_close(moonbit_value_t obj) {
  mbt_filter_graph_t *h = (mbt_filter_graph_t *)obj;
  if (h != NULL && h->graph != NULL) {
    avfilter_graph_free(&h->graph);
    h->graph = NULL;
  }
}

int32_t mbt_avfilter_graph_is_null(void *p) { return p == NULL ? 1 : 0; }

moonbit_value_t mbt_avfilter_graph_assume(void *p) { return (moonbit_value_t)p; }

int32_t mbt_avfilter_graph_create_filter(moonbit_value_t graph_obj,
                                         moonbit_bytes_t filter_name,
                                         moonbit_bytes_t inst_name,
                                         moonbit_bytes_t args) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  char fstack[256];
  char nstack[256];
  char astack[1024];
  int fheap = 0, nheap = 0, aheap = 0;
  int32_t errnum = 0;
  char *fname = mbt_bytes_cstr(filter_name, fstack, sizeof(fstack), &fheap,
                               &errnum);
  if (fname == NULL) {
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  char *iname =
      mbt_bytes_cstr(inst_name, nstack, sizeof(nstack), &nheap, &errnum);
  if (iname == NULL) {
    mbt_ffmpeg_free_cstr(fname, fheap);
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  char *astr = NULL;
  if (args != NULL && Moonbit_array_length(args) > 0) {
    astr = mbt_bytes_cstr(args, astack, sizeof(astack), &aheap, &errnum);
    if (astr == NULL) {
      mbt_ffmpeg_free_cstr(fname, fheap);
      mbt_ffmpeg_free_cstr(iname, nheap);
      return errnum != 0 ? errnum : AVERROR(EINVAL);
    }
  }
  const AVFilter *filt = avfilter_get_by_name(fname);
  if (filt == NULL) {
    mbt_ffmpeg_free_cstr(fname, fheap);
    mbt_ffmpeg_free_cstr(iname, nheap);
    mbt_ffmpeg_free_cstr(astr, aheap);
    return AVERROR(ENOENT);
  }
  AVFilterContext *ctx = avfilter_graph_alloc_filter(graph, filt, iname);
  mbt_ffmpeg_free_cstr(fname, fheap);
  mbt_ffmpeg_free_cstr(iname, nheap);
  if (ctx == NULL) {
    mbt_ffmpeg_free_cstr(astr, aheap);
    return AVERROR(ENOMEM);
  }
  int ret = avfilter_init_str(ctx, astr);
  mbt_ffmpeg_free_cstr(astr, aheap);
  if (ret < 0) {
    avfilter_free(ctx);
    return (int32_t)ret;
  }
  return 0;
}

/*
 * Create an `abuffer` instance. Tries `ch_layout` (FFmpeg 7+) then
 * `channel_layout` (FFmpeg 6.1) so the same glue works on 6.1–9.x.
 */
int32_t mbt_avfilter_graph_create_abuffer(moonbit_value_t graph_obj,
                                          moonbit_bytes_t inst_name,
                                          int32_t sample_rate,
                                          int32_t sample_fmt,
                                          uint64_t layout_mask,
                                          int32_t tb_num, int32_t tb_den) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL || sample_rate <= 0 || sample_fmt < 0 || layout_mask == 0 ||
      tb_den == 0) {
    return AVERROR(EINVAL);
  }
  char nstack[256];
  int nheap = 0;
  int32_t errnum = 0;
  char *iname =
      mbt_bytes_cstr(inst_name, nstack, sizeof(nstack), &nheap, &errnum);
  if (iname == NULL) {
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  const AVFilter *filt = avfilter_get_by_name("abuffer");
  if (filt == NULL) {
    mbt_ffmpeg_free_cstr(iname, nheap);
    return AVERROR(ENOENT);
  }
  AVChannelLayout ch;
  memset(&ch, 0, sizeof(ch));
  int ret = av_channel_layout_from_mask(&ch, layout_mask);
  if (ret < 0) {
    mbt_ffmpeg_free_cstr(iname, nheap);
    return (int32_t)ret;
  }
  char layout[64];
  ret = av_channel_layout_describe(&ch, layout, sizeof(layout));
  int nch = ch.nb_channels;
  av_channel_layout_uninit(&ch);
  if (ret < 0) {
    mbt_ffmpeg_free_cstr(iname, nheap);
    return (int32_t)ret;
  }
  const char *fmt_name = av_get_sample_fmt_name((enum AVSampleFormat)sample_fmt);
  if (fmt_name == NULL) {
    mbt_ffmpeg_free_cstr(iname, nheap);
    return AVERROR(EINVAL);
  }
  char args_new[256];
  char args_old[256];
  snprintf(args_new, sizeof(args_new),
           "time_base=%d/%d:sample_rate=%d:sample_fmt=%s:ch_layout=%s",
           (int)tb_num, (int)tb_den, (int)sample_rate, fmt_name, layout);
  snprintf(args_old, sizeof(args_old),
           "time_base=%d/%d:sample_rate=%d:sample_fmt=%s:channel_layout=%s:"
           "channels=%d",
           (int)tb_num, (int)tb_den, (int)sample_rate, fmt_name, layout, nch);
  /* 6.1 accepts `channel_layout` and ignores unknown `ch_layout`,
   * leaving the source unconfigured; try the 6.1 spelling first. */
  const char *attempts[2] = { args_old, args_new };
  int last = AVERROR(EINVAL);
  for (int i = 0; i < 2; i++) {
    AVFilterContext *ctx = avfilter_graph_alloc_filter(graph, filt, iname);
    if (ctx == NULL) {
      last = AVERROR(ENOMEM);
      break;
    }
    last = avfilter_init_str(ctx, attempts[i]);
    if (last >= 0) {
      mbt_ffmpeg_free_cstr(iname, nheap);
      return 0;
    }
    avfilter_free(ctx);
  }
  mbt_ffmpeg_free_cstr(iname, nheap);
  return (int32_t)last;
}

int32_t mbt_avfilter_graph_has_filter(moonbit_value_t graph_obj,
                                      moonbit_bytes_t name) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(graph, name, &err);
  return ctx != NULL ? 1 : 0;
}

int32_t mbt_avfilter_graph_parse_ptr(moonbit_value_t graph_obj,
                                     moonbit_bytes_t filters,
                                     moonbit_bytes_t src_name,
                                     moonbit_bytes_t sink_name) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  int32_t err = 0;
  AVFilterContext *src = mbt_lookup_ctx(graph, src_name, &err);
  if (src == NULL) {
    return err;
  }
  AVFilterContext *sink = mbt_lookup_ctx(graph, sink_name, &err);
  if (sink == NULL) {
    return err;
  }
  char fstack[2048];
  int fheap = 0;
  int32_t errnum = 0;
  char *desc =
      mbt_bytes_cstr(filters, fstack, sizeof(fstack), &fheap, &errnum);
  if (desc == NULL) {
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  AVFilterInOut *outputs = avfilter_inout_alloc();
  AVFilterInOut *inputs = avfilter_inout_alloc();
  if (outputs == NULL || inputs == NULL) {
    avfilter_inout_free(&outputs);
    avfilter_inout_free(&inputs);
    mbt_ffmpeg_free_cstr(desc, fheap);
    return AVERROR(ENOMEM);
  }
  outputs->name = av_strdup(src->name);
  outputs->filter_ctx = src;
  outputs->pad_idx = 0;
  outputs->next = NULL;
  inputs->name = av_strdup(sink->name);
  inputs->filter_ctx = sink;
  inputs->pad_idx = 0;
  inputs->next = NULL;
  if (outputs->name == NULL || inputs->name == NULL) {
    avfilter_inout_free(&inputs);
    avfilter_inout_free(&outputs);
    mbt_ffmpeg_free_cstr(desc, fheap);
    return AVERROR(ENOMEM);
  }
  int ret = avfilter_graph_parse_ptr(graph, desc, &inputs, &outputs, NULL);
  avfilter_inout_free(&inputs);
  avfilter_inout_free(&outputs);
  mbt_ffmpeg_free_cstr(desc, fheap);
  return (int32_t)ret;
}

int32_t mbt_avfilter_graph_parse_ptr_complete(moonbit_value_t graph_obj,
                                              moonbit_bytes_t filters) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  char fstack[2048];
  int fheap = 0;
  int32_t errnum = 0;
  char *desc =
      mbt_bytes_cstr(filters, fstack, sizeof(fstack), &fheap, &errnum);
  if (desc == NULL) {
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  int ret = avfilter_graph_parse_ptr(graph, desc, NULL, NULL, NULL);
  mbt_ffmpeg_free_cstr(desc, fheap);
  return (int32_t)ret;
}

int32_t mbt_avfilter_graph_parse2(moonbit_value_t graph_obj,
                                  moonbit_bytes_t filters) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  char fstack[2048];
  int fheap = 0;
  int32_t errnum = 0;
  char *desc =
      mbt_bytes_cstr(filters, fstack, sizeof(fstack), &fheap, &errnum);
  if (desc == NULL) {
    return errnum != 0 ? errnum : AVERROR(EINVAL);
  }
  AVFilterInOut *inputs = NULL;
  AVFilterInOut *outputs = NULL;
  int ret = avfilter_graph_parse2(graph, desc, &inputs, &outputs);
  avfilter_inout_free(&inputs);
  avfilter_inout_free(&outputs);
  mbt_ffmpeg_free_cstr(desc, fheap);
  return (int32_t)ret;
}

int32_t mbt_avfilter_graph_config(moonbit_value_t graph_obj) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)avfilter_graph_config(graph, NULL);
}

moonbit_bytes_t mbt_avfilter_graph_dump(moonbit_value_t graph_obj) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return mbt_ffmpeg_copy_cstring("");
  }
  char *s = avfilter_graph_dump(graph, NULL);
  moonbit_bytes_t out = mbt_ffmpeg_copy_cstring(s);
  av_free(s);
  return out;
}

int32_t mbt_avfilter_graph_nb_filters(moonbit_value_t graph_obj) {
  AVFilterGraph *graph = mbt_unwrap_graph(graph_obj);
  if (graph == NULL) {
    return 0;
  }
  return (int32_t)graph->nb_filters;
}

int32_t mbt_avfilter_link(moonbit_value_t src_graph_obj, moonbit_bytes_t src_name,
                          int32_t src_pad, moonbit_value_t dst_graph_obj,
                          moonbit_bytes_t dst_name, int32_t dst_pad) {
  AVFilterGraph *sg = mbt_unwrap_graph(src_graph_obj);
  AVFilterGraph *dg = mbt_unwrap_graph(dst_graph_obj);
  if (sg == NULL || dg == NULL || sg != dg) {
    return AVERROR(EINVAL);
  }
  if (src_pad < 0 || dst_pad < 0) {
    return AVERROR(EINVAL);
  }
  int32_t err = 0;
  AVFilterContext *src = mbt_lookup_ctx(sg, src_name, &err);
  if (src == NULL) {
    return err;
  }
  AVFilterContext *dst = mbt_lookup_ctx(dg, dst_name, &err);
  if (dst == NULL) {
    return err;
  }
  return (int32_t)avfilter_link(src, (unsigned)src_pad, dst, (unsigned)dst_pad);
}

/* ------------------------------------------------------------------ */
/* buffersrc / buffersink                                              */
/* ------------------------------------------------------------------ */

int32_t mbt_avfilter_buffersrc_add_frame(moonbit_value_t graph_obj,
                                         moonbit_bytes_t name,
                                         moonbit_value_t frame_obj,
                                         int32_t flags) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return err;
  }
  AVFrame *frame =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (frame == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)av_buffersrc_add_frame_flags(ctx, frame, (int)flags);
}

int32_t mbt_avfilter_buffersrc_close(moonbit_value_t graph_obj,
                                     moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return err;
  }
  return (int32_t)av_buffersrc_close(ctx, AV_NOPTS_VALUE, 0);
}

int32_t mbt_avfilter_buffersink_get_frame(moonbit_value_t graph_obj,
                                          moonbit_bytes_t name,
                                          moonbit_value_t frame_obj) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return err;
  }
  AVFrame *frame =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (frame == NULL) {
    return AVERROR(EINVAL);
  }
  return (int32_t)av_buffersink_get_frame(ctx, frame);
}

int32_t mbt_avfilter_buffersink_set_frame_size(moonbit_value_t graph_obj,
                                               moonbit_bytes_t name,
                                               int32_t size) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return err;
  }
  if (size <= 0) {
    return AVERROR(EINVAL);
  }
  av_buffersink_set_frame_size(ctx, (unsigned)size);
  return 0;
}

int32_t mbt_avfilter_buffersink_time_base(moonbit_value_t graph_obj,
                                          moonbit_bytes_t name, void *num_den) {
  int32_t *slot = mbt_err_slot(num_den);
  if (slot != NULL) {
    slot[0] = 0;
    if (Moonbit_array_length(num_den) > 1) {
      slot[1] = 1;
    }
  }
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return err;
  }
  AVRational tb = av_buffersink_get_time_base(ctx);
  if (slot != NULL) {
    slot[0] = (int32_t)tb.num;
    if (Moonbit_array_length(num_den) > 1) {
      slot[1] = (int32_t)tb.den;
    }
  }
  return 0;
}

int32_t mbt_avfilter_buffersink_w(moonbit_value_t graph_obj,
                                  moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_w(ctx);
}

int32_t mbt_avfilter_buffersink_h(moonbit_value_t graph_obj,
                                  moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_h(ctx);
}

int32_t mbt_avfilter_buffersink_format(moonbit_value_t graph_obj,
                                       moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return -1;
  }
  return (int32_t)av_buffersink_get_format(ctx);
}

int32_t mbt_avfilter_buffersink_sample_rate(moonbit_value_t graph_obj,
                                            moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return 0;
  }
  return (int32_t)av_buffersink_get_sample_rate(ctx);
}

int32_t mbt_avfilter_buffersink_channels(moonbit_value_t graph_obj,
                                         moonbit_bytes_t name) {
  int32_t err = 0;
  AVFilterContext *ctx = mbt_lookup_ctx(mbt_unwrap_graph(graph_obj), name, &err);
  if (ctx == NULL) {
    return 0;
  }
  /* `av_buffersink_get_channels` exists on 6.1–8.x. Fall back to
   * `av_buffersink_get_ch_layout` when building against a tree that
   * dropped the int helper. */
#if LIBAVFILTER_VERSION_INT < AV_VERSION_INT(12, 0, 0)
  {
    int32_t nch = (int32_t)av_buffersink_get_channels(ctx);
    AVChannelLayout ch;
    memset(&ch, 0, sizeof(ch));
    if (av_buffersink_get_ch_layout(ctx, &ch) >= 0) {
      nch = (int32_t)ch.nb_channels;
      av_channel_layout_uninit(&ch);
    }
    return nch;
  }
#else
  {
    AVChannelLayout ch;
    memset(&ch, 0, sizeof(ch));
    if (av_buffersink_get_ch_layout(ctx, &ch) < 0) {
      return 0;
    }
    int32_t n = (int32_t)ch.nb_channels;
    av_channel_layout_uninit(&ch);
    return n;
  }
#endif
}

int32_t mbt_avfilter_prepare_audio_frame(moonbit_value_t frame_obj,
                                         uint64_t layout_mask) {
  AVFrame *f =
      frame_obj != NULL ? (AVFrame *)mbt_avutil_frame_ptr(frame_obj) : NULL;
  if (f == NULL) {
    return AVERROR(EINVAL);
  }
  if (layout_mask == 0) {
    return AVERROR(EINVAL);
  }
  if (f->buf[0] != NULL) {
    av_frame_unref(f);
  }
  av_channel_layout_uninit(&f->ch_layout);
  int ret = av_channel_layout_from_mask(&f->ch_layout, layout_mask);
  if (ret < 0) {
    return (int32_t)ret;
  }
  ret = av_frame_get_buffer(f, 0);
  if (ret < 0) {
    return (int32_t)ret;
  }
  if (f->nb_samples > 0) {
    av_samples_set_silence(f->data, 0, f->nb_samples, f->ch_layout.nb_channels,
                           (enum AVSampleFormat)f->format);
  }
  return 0;
}
