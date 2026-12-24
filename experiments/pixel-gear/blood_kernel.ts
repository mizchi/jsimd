import { loadKernelBytes, PixelGearKernel, type PixelGearKernelOptions } from "./kernel.ts";

const REGION_BYTES = 4 * 1_024 * 1_024;
const GEAR_FIELDS = 7;
const BOUNDARY_PARAMS = 4 + GEAR_FIELDS;
const BOUNDARY_FIELDS = 10;
const CRACK_FIELDS = 6;

/** Blood passes each slice as a pointer and an element count. */
interface BloodExports extends WebAssembly.Exports {
  readonly memory: WebAssembly.Memory;
  readonly __wasm_call_ctors: () => void;
  /** Returns 0 when the allocation does not fit. */
  readonly blood_alloc: (bytes: number, align: number) => number;
  readonly gear_contains: (gear: number, fields: number, x: number, y: number) => number;
  readonly advance_gear: (
    cells: number,
    count: number,
    width: number,
    height: number,
    gear: number,
    fields: number,
  ) => number;
  readonly step_pixel_world: (
    cells: number,
    count: number,
    width: number,
    height: number,
    phase: number,
  ) => number;
  readonly scan_gel_boundary: (
    ...slices: [
      x: number,
      n: number,
      y: number,
      n: number,
      p: number,
      n: number,
      o: number,
      n: number,
    ]
  ) => number;
  readonly classify_gel_fracture: (
    ...slices: [
      x: number,
      n: number,
      y: number,
      n: number,
      s: number,
      n: number,
      p: number,
      n: number,
    ]
  ) => number;
}

/**
 * Loads the Blood build of the kernels behind the same checked boundary as the Zig one. The module
 * owns its memory, so the host region comes from its allocator instead of a fixed address.
 */
export async function createBloodPixelGearKernel(
  options: PixelGearKernelOptions = {},
): Promise<PixelGearKernel> {
  const bytes = await loadKernelBytes(options, new URL("./blood/kernel.wasm", import.meta.url));
  const { instance } = await WebAssembly.instantiate(bytes);
  const blood = instance.exports as BloodExports;
  blood.__wasm_call_ctors();
  const base = blood.blood_alloc(REGION_BYTES, 16) >>> 0;
  if (base === 0) throw new Error("Blood kernel is out of memory");
  return new PixelGearKernel(
    blood.memory,
    {
      gear_contains: (gear, x, y) => blood.gear_contains(gear, GEAR_FIELDS, x, y),
      advance_gear: (cells, width, height, gear) =>
        blood.advance_gear(cells, width * height, width, height, gear, GEAR_FIELDS),
      step_pixel_world: (cells, width, height, phase) =>
        blood.step_pixel_world(cells, width * height, width, height, phase),
      scan_gel_boundary: (x, y, count, params, result) =>
        blood.scan_gel_boundary(
          x,
          count,
          y,
          count,
          params,
          BOUNDARY_PARAMS,
          result,
          BOUNDARY_FIELDS,
        ),
      classify_gel_fracture: (x, y, sides, count, params) =>
        blood.classify_gel_fracture(x, count, y, count, sides, count, params, CRACK_FIELDS),
    },
    base,
    base + REGION_BYTES,
  );
}
