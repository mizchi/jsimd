// Replays the browser demo's opening scene with the TypeScript lifecycle and the Zig kernel, and
// compares it with the CSV on stdin, written by `blood run pixel.main -- TICKS --trace`.
import { advancePixelGear, type PixelGearState } from "../gear.ts";
import { createPixelGelBlob, stepPixelGel } from "../gel.ts";
import { createPixelGearKernel } from "../kernel.ts";
import { createPixelScenario, MATERIAL, paintPixelCircle } from "../../ui-core-simd/pixel_sim.ts";

const WIDTH = 512;
const HEIGHT = 320;
const COUNTS = ["tick", "moves", "pushed", "checks", "contacts", "fractures", "clusters", "cells"];
const SUMS = ["x", "y", "angle"];

const kernel = await createPixelGearKernel({
  wasmBytes: await Deno.readFile(new URL("../zig/kernel.wasm", import.meta.url)),
});
let gear: PixelGearState = {
  centerX: WIDTH * 0.52,
  centerY: HEIGHT * 0.67,
  radius: 44,
  toothDepth: 13,
  teeth: 14,
  angle: 0,
  angularVelocity: 0.032,
};
const source = createPixelScenario(WIDTH, HEIGHT, 0.24, 0x6e61_7267, "quarter");
paintPixelCircle(source, WIDTH, HEIGHT, gear.centerX, gear.centerY, 60, MATERIAL.empty);
const cells = kernel.createWorld(source);
let gel = [createPixelGelBlob(WIDTH * 0.5, HEIGHT * 0.13, 42, 24, { strength: 34 })];
gel[0]!.velocityX = 0.12;

const lines = (await new Response(Deno.stdin.readable).text()).trimEnd().split("\n");
let contacts = 0;
let fractures = 0;
let drift = 0;
for (const [phase, line] of lines.entries()) {
  const moves = kernel.stepWorld(cells, WIDTH, HEIGHT, phase);
  const turned = advancePixelGear(kernel, cells, WIDTH, HEIGHT, gear);
  gear = turned.gear;
  const step = stepPixelGel(kernel, gel, WIDTH, HEIGHT, gear, { minimumFragmentCells: 320 });
  gel = step.clusters;
  contacts += step.contacts;
  fractures += step.fractures;
  const counts = [
    phase + 1,
    moves,
    turned.moves,
    step.boundaryChecks,
    step.contacts,
    step.fractures,
    gel.length,
    hash(cells),
  ];
  const sums = [
    gel.reduce((sum, cluster) => sum + cluster.centerX, 0),
    gel.reduce((sum, cluster) => sum + cluster.centerY, 0),
    gel.reduce((sum, cluster) => sum + cluster.angle, 0),
  ];
  const fields = line.split(",").map(Number);
  for (const [index, name] of COUNTS.entries()) {
    if (fields[index] !== counts[index]) {
      throw new Error(`tick ${phase + 1}: ${name} is ${fields[index]}, expected ${counts[index]}`);
    }
  }
  for (const [index, name] of SUMS.entries()) {
    const difference = Math.abs(fields[COUNTS.length + index]! - sums[index]!);
    if (!(difference <= 1e-9)) {
      throw new Error(`tick ${phase + 1}: ${name} is off by ${difference}`);
    }
    drift = Math.max(drift, difference);
  }
}
console.log(
  `${lines.length} ticks match: ${contacts} contacts, ${fractures} fractures, ` +
    `${gel.length} clusters, largest float difference ${drift}`,
);

function hash(cells: Uint32Array): number {
  let value = 0x811c_9dc5;
  for (const cell of cells) value = Math.imul(value ^ cell, 0x0100_0193);
  return value >>> 0;
}
