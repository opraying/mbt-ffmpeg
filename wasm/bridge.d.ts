/**
 * Exact `globalThis.__mbt_ffmpeg_wasm` contract consumed by
 * FfmpegRuntime/runtime_js.mbt and the AvUtil / AvCodec / AvFormat /
 * SwScale / SwResample / AvFilter / AvDevice `*_js.mbt` backends.
 *
 * MoonBit looks up these object methods (never the raw Wasm exports):
 *   ready, allocBytes, readBytes, free, errorMessage, call, callString
 *
 * `call` / `callString` dispatch to C-ABI names listed in WASM_C_EXPORTS
 * (`mbt_wasm_*` in wasm/mbt_ffmpeg_wasm.c). Handles are positive int32
 * table slots; 0 is "no handle"; negative values are AVERROR codes.
 */

export type WasmPtr = number;
export type Handle = number;
export type AvError = number;

export interface MbtFfmpegWasmModule {
  HEAPU8?: Uint8Array;
  HEAP8?: Int8Array;
  memory?: { buffer: ArrayBuffer };
  exports?: Record<string, unknown>;
  UTF8ToString?: (ptr: number) => string;
  _malloc?: (n: number) => number;
  _free?: (ptr: number) => void;
  [name: `_${string}`]: ((...args: number[]) => number) | unknown;
}

export interface MbtFfmpegWasmBridge {
  /** True once the Wasm module is loaded and the bridge is installed. */
  ready: boolean;
  /** Monotonic bridge generation; incremented on init and handlesReset(). */
  readonly generation: number;
  module: MbtFfmpegWasmModule;

  /** Copy `bytes` into Wasm linear memory. Returns 0 on empty/OOM. */
  allocBytes(bytes: Uint8Array | ArrayLike<number>): WasmPtr;
  /** Copy `len` bytes out of Wasm linear memory. */
  readBytes(ptr: WasmPtr, len: number): Uint8Array;
  /** Copy `len` bytes out of Wasm linear memory directly into `dst`. */
  readBytesInto(ptr: WasmPtr, len: number, dst: Uint8Array): void;
  /** Ensure reusable Wasm scratch buffer has at least `len` bytes. */
  scratchAlloc(len: number): WasmPtr;
  /** Copy `bytes` into the reusable Wasm scratch buffer. */
  scratchWrite(bytes: Uint8Array | ArrayLike<number>): WasmPtr;
  /** Free a pointer from allocBytes / _malloc. No-op for 0. */
  free(ptr: WasmPtr): void;
  /** av_strerror(code) as a JS string. */
  errorMessage(code: number): string;
  /** Cached AVERROR_* query with fallback. */
  errorCode(name: string, fallback: number): number;

  /**
   * Invoke C export `_name` with i32 arguments.
   * Returns the i32 result (`| 0`). Throws if the export is missing.
   */
  call(name: string, ...args: number[]): number;
  call0(name: string): number;
  call1(name: string, a0: number): number;
  call2(name: string, a0: number, a1: number): number;
  call3(name: string, a0: number, a1: number, a2: number): number;
  call4(name: string, a0: number, a1: number, a2: number, a3: number): number;
  call5(name: string, a0: number, a1: number, a2: number, a3: number, a4: number): number;
  /**
   * Invoke a `const char *` C export and UTF-8-decode the pointer.
   * Returns "" if missing or NULL.
   */
  callString(name: string, ...args: number[]): string;

  exports: readonly string[];
  stringExports: ReadonlySet<string>;

  lastHandle(): Handle;
  lastI64(): bigint;
  takeBlob(): Uint8Array;
  handlesReset(): number;
  handlesLive(): number;

  openInputBytes(bytes: Uint8Array | ArrayLike<number>, formatHint?: string): Handle | AvError;
  closeInput(handle: Handle): number;
  readPacket(handle: Handle): AvError;
  seekFrame(handle: Handle, streamIndex: number, timestamp: bigint | number, flags: number): AvError;
  openOutputBytes(formatName: string): Handle | AvError;
  addStream(handle: Handle, codecId: number): number;
  writeHeader(handle: Handle): AvError;
  writePacket(handle: Handle, packet: Handle): AvError;
  interleavedWriteFrame(handle: Handle, packet: Handle): AvError;
  writeTrailer(handle: Handle): AvError;
  finalizeOutput(handle: Handle): Uint8Array | AvError;
  closeOutput(handle: Handle): number;
  openInputPath(path: string): Handle | AvError;
  openOutputPath(path: string, formatName?: string): Handle | AvError;
  setTimeoutMs(handle: Handle, timeoutMs: bigint | number): AvError;
  setStreamVideo(
    handle: Handle,
    index: number,
    codecId: number,
    width: number,
    height: number,
    pixFmt: number,
    timeBaseNum: number,
    timeBaseDen: number,
    bitRate?: bigint | number,
  ): AvError;
  bsfExists(name: string): number;
  bsfNew(name: string): Handle | AvError;
  hwdeviceFindTypeByName(name: string): number;
  hwdeviceGetTypeName(deviceType: number): string;
  hwdeviceIterateTypes(prev: number): number;
  hwdeviceCreate(deviceType: number, device?: string): Handle | AvError;
  hwdeviceClose(handle: Handle): number;

  findDecoder(codecId: number): number;
  findEncoder(codecId: number): number;
  allocCodecContext(codecId: number, encoder: boolean): Handle | AvError;
  openCodec(handle: Handle): AvError;
  closeCodec(handle: Handle): number;
  flushBuffers(handle: Handle): AvError;
  sendPacket(ctx: Handle, packet: Handle): AvError;
  receiveFrame(ctx: Handle): AvError;
  sendFrame(ctx: Handle, frame: Handle): AvError;
  receivePacket(ctx: Handle): AvError;

  swsIsSupportedInput(pixFmt: number): number;
  swsIsSupportedOutput(pixFmt: number): number;
  swsIsSupportedEndiannessConversion(pixFmt: number): number;
  swsGetContext(
    srcW: number,
    srcH: number,
    srcFmt: number,
    dstW: number,
    dstH: number,
    dstFmt: number,
    flags: number,
  ): Handle | AvError;
  swsScale(ctx: Handle, src: Handle, dst: Handle): number;
  swsFree(handle: Handle): number;

  swrOpen(
    inLayout: bigint | number,
    inFmt: number,
    inRate: number,
    outLayout: bigint | number,
    outFmt: number,
    outRate: number,
  ): Handle | AvError;
  swrConvert(ctx: Handle, src: Handle): AvError;
  swrFlush(ctx: Handle): AvError;
  swrGetDelay(ctx: Handle, base: bigint | number): bigint;
  swrGetOutSamples(ctx: Handle, inSamples: number): number;
  swrFree(handle: Handle): number;

  avfilterVersion(): number;
  avfilterFindByName(name: string): number;
  avfilterGraphNew(): Handle | AvError;
  avfilterGraphClose(handle: Handle): number;
  avfilterGraphCreateFilter(
    handle: Handle,
    filterName: string,
    instName: string,
    args?: string,
  ): AvError;
  avfilterGraphParsePtr(
    handle: Handle,
    filters: string,
    srcName: string,
    sinkName: string,
  ): AvError;
  avfilterGraphConfig(handle: Handle): AvError;
  avfilterGraphDump(handle: Handle): string;
  avfilterBuffersrcAddFrame(
    handle: Handle,
    name: string,
    frame: Handle,
    flags: number,
  ): AvError;
  avfilterBuffersinkGetFrame(
    handle: Handle,
    name: string,
    frame: Handle,
  ): AvError;

  avdeviceVersion(): number;
  avdeviceConfiguration(): string;
  avdeviceLicense(): string;
  avdeviceRegisterAll(): number;
  avdeviceCount(kind: number): number;
  avdeviceFlags(kind: number, index: number): number;
  avdeviceName(kind: number, index: number): string;
  avdeviceLongName(kind: number, index: number): string;
}

export const WASM_C_EXPORTS: readonly string[];
export const BRIDGE_RUNTIME_KEYS: readonly string[];

export function createMbtFfmpegWasmBridge(
  wasmModule: MbtFfmpegWasmModule,
): MbtFfmpegWasmBridge;

export function initFfmpegWasm(
  moduleFactory: (opts?: object) => Promise<MbtFfmpegWasmModule> | MbtFfmpegWasmModule,
  moduleOptions?: object,
): Promise<MbtFfmpegWasmBridge>;

export function resetFfmpegWasm(): void;

export {};
