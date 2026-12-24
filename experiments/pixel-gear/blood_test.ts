import { createBloodPixelGearKernel } from "./blood_kernel.ts";
import { advancePixelGear, type PixelGearState } from "./gear.ts";
import { createPixelGelBlock, stepPixelGel } from "./gel.ts";
import { createPixelGearKernel } from "./kernel.ts";
import { createPixelScenario, stepPixelWorld } from "../ui-core-simd/pixel_sim.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

const wasmBytes = await Deno.readFile(new URL("./blood/kernel.wasm", import.meta.url));
const zigBytes = await Deno.readFile(new URL("./zig/kernel.wasm", import.meta.url));
const blood = await createBloodPixelGearKernel({ wasmBytes });
const zig = await createPixelGearKernel({ wasmBytes: zigBytes });

const gear: PixelGearState = {
  centerX: 20,
  centerY: 20,
  radius: 8,
  toothDepth: 3,
  teeth: 10,
  angle: 0,
  angularVelocity: 0.3,
};

function random(seed: number): () => number {
  return () => {
    seed ^= seed << 13;
    seed ^= seed >>> 17;
    seed ^= seed << 5;
    return (seed >>> 0) / 0x1_0000_0000;
  };
}

Deno.test("Blood Wasm needs no imports and exports the five leaf kernels", () => {
  const module = new WebAssembly.Module(wasmBytes);
  const names = WebAssembly.Module.exports(module).map((entry) => entry.name);

  assertEquals(WebAssembly.Module.imports(module), []);
  for (
    const name of [
      "memory",
      "blood_alloc",
      "advance_gear",
      "classify_gel_fracture",
      "gear_contains",
      "scan_gel_boundary",
      "step_pixel_world",
    ]
  ) assertEquals(names.includes(name), true);
});

Deno.test("Blood world step matches the TypeScript reference at every vector tail", () => {
  for (let width = 1; width <= 19; width++) {
    const height = 13;
    const expected = createPixelScenario(width, height, 0.6, width * 7_919);
    // Unknown materials count as weightless, and the upper bytes tell equal materials apart.
    for (let index = 0; index < expected.length; index++) {
      expected[index] = (expected[index]! & 0xff | index << 8) + (index % 11 === 0 ? 4 : 0);
    }
    const actual = blood.createWorld(expected);
    for (let phase = 0; phase < 16; phase++) {
      const moves = stepPixelWorld(expected, width, height, phase).moves;
      assertEquals(blood.stepWorld(actual, width, height, phase), moves);
      assertEquals([...actual], [...expected]);
    }
  }
});

Deno.test("Blood gear rounds a tooth edge like Zig", () => {
  // The cell lies on the edge itself, where another order of multiplication excludes it.
  const edge = {
    centerX: 0,
    centerY: 0,
    radius: 1.7879873514175415,
    toothDepth: 0.3333333432674408,
    teeth: 3,
    angle: 0.7850648164749146,
    angularVelocity: 0,
  };
  assertEquals(zig.containsGearCell(edge, 1, 1), true);
  assertEquals(blood.containsGearCell(edge, 1, 1), true);
});

Deno.test("Blood gear moves the same cells as Zig in both directions", () => {
  const source = createPixelScenario(96, 64, 0.5, 5);
  for (const angularVelocity of [0.05, -0.12, 0.3]) {
    let state = { ...gear, centerX: 47.3, centerY: 30.8, radius: 12, angularVelocity };
    const actual = blood.createWorld(source);
    const expected = zig.createWorld(source);
    let pushed = 0;
    for (let phase = 0; phase < 60; phase++) {
      blood.stepWorld(actual, 96, 64, phase);
      zig.stepWorld(expected, 96, 64, phase);
      const moved = advancePixelGear(blood, actual, 96, 64, state);
      const reference = advancePixelGear(zig, expected, 96, 64, state);
      assertEquals(moved, reference);
      assertEquals([...actual], [...expected]);
      state = moved.gear;
      pushed += moved.moves;
    }
    assertEquals(pushed > 0, true);
  }
});

Deno.test("Blood gel scan matches Zig with and without a gear", () => {
  const next = random(0x51f1_5e5d);
  let contacts = 0;
  for (let count = 1; count <= 33; count++) {
    const x = Float32Array.from({ length: count }, () => Math.floor(next() * 24) - 11.5);
    const y = Float32Array.from({ length: count }, () => Math.floor(next() * 24) - 11.5);
    const angle = next() * 6;
    const transform = {
      centerX: 26,
      centerY: 18,
      cosine: Math.cos(angle),
      sine: Math.sin(angle),
    };
    for (const wheel of [null, gear, { ...gear, angularVelocity: -0.3 }]) {
      const actual = blood.scanGelBoundary(x, y, transform, wheel);
      assertEquals(actual, zig.scanGelBoundary(x, y, transform, wheel));
      contacts += actual.contacts;
    }
  }
  assertEquals(contacts > 100, true);
});

Deno.test("Blood fracture mask matches Zig for any crack", () => {
  const next = random(0x2545_f491);
  for (let count = 1; count <= 40; count++) {
    const cells = Float32Array.from({ length: count * 2 }, () => Math.floor(next() * 40) - 20);
    const angle = next() * 6;
    const plane = {
      normalX: Math.cos(angle),
      normalY: Math.sin(angle),
      tangentX: -Math.sin(angle),
      tangentY: Math.cos(angle),
      offset: next() * 8 - 4,
      clusterId: count,
    };
    const actual = blood.classifyGelFracture(cells, plane);
    const expected = zig.classifyGelFracture(cells, plane);
    assertEquals(actual.negativeCount, expected.negativeCount);
    assertEquals([...actual.sides], [...expected.sides]);
  }
});

Deno.test("Blood kernel drives the TypeScript gel lifecycle through a fracture", () => {
  const block = createPixelGelBlock(29, 20, 24, 18, { strength: 0.1 });
  let actual = [{ ...block }];
  let expected = [{ ...block }];
  let fractures = 0;
  for (let tick = 0; tick < 24; tick++) {
    const step = stepPixelGel(blood, actual, 64, 48, gear);
    const reference = stepPixelGel(zig, expected, 64, 48, gear);
    actual = step.clusters;
    expected = reference.clusters;
    fractures += step.fractures;
    // Fragments take their ids from one global counter, so the two runs number them differently.
    assertEquals(
      { ...step, clusters: actual.map((cluster) => ({ ...cluster, id: 0 })) },
      { ...reference, clusters: expected.map((cluster) => ({ ...cluster, id: 0 })) },
    );
  }
  assertEquals(fractures, 1);
});
