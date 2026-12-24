import {
  createPixelGelBlob,
  createPixelGelBlock,
  type PixelGelCluster,
  stepPixelGel,
} from "./gel.ts";
import type { PixelGearState } from "./gear.ts";
import { createPixelGearKernel } from "./kernel.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

function cellCount(clusters: readonly PixelGelCluster[]): number {
  return clusters.reduce((sum, cluster) => sum + cluster.cells.length / 2, 0);
}

function isFourConnected(cluster: PixelGelCluster): boolean {
  const remaining = new Set<string>();
  for (let index = 0; index < cluster.cells.length; index += 2) {
    remaining.add(
      `${Math.round(cluster.cells[index]! * 1_024)}:${
        Math.round(cluster.cells[index + 1]! * 1_024)
      }`,
    );
  }
  const first = remaining.values().next().value as string | undefined;
  if (first === undefined) return false;
  const pending = [first];
  remaining.delete(first);
  while (pending.length > 0) {
    const [x, y] = pending.pop()!.split(":").map(Number) as [number, number];
    for (const [offsetX, offsetY] of [[1_024, 0], [-1_024, 0], [0, 1_024], [0, -1_024]]) {
      const neighbor = `${x + offsetX}:${y + offsetY}`;
      if (remaining.delete(neighbor)) pending.push(neighbor);
    }
  }
  return remaining.size === 0;
}

const gear: PixelGearState = {
  centerX: 20,
  centerY: 20,
  radius: 8,
  toothDepth: 3,
  teeth: 10,
  angle: 0,
  angularVelocity: 0.3,
};

const wasmBytes = await Deno.readFile(new URL("./zig/kernel.wasm", import.meta.url));
const kernelPromise = createPixelGearKernel({ wasmBytes });

Deno.test("a gel block precomputes only its boundary for steady-state collision work", async () => {
  const kernel = await kernelPromise;
  const gel = createPixelGelBlock(20, 10, 8, 6, { strength: 10 });

  assertEquals(gel.cells.length / 2, 48);
  assertEquals(gel.boundaryX.length, 24);
  assertEquals(gel.boundaryY.length, 24);

  const result = stepPixelGel(kernel, [gel], 64, 48, null, { gravity: 0 });

  assertEquals(result.boundaryChecks, 24);
  assertEquals(result.fractures, 0);
});

Deno.test("a cohesive blob stores fewer boundary cells than bonded cells", () => {
  const gel = createPixelGelBlob(20, 10, 9, 6);

  assertEquals(gel.cells.length / 2 > gel.boundaryX.length, true);
  assertEquals(gel.cells.length / 2 > 100, true);
});

Deno.test("a gear cannot push a gel past a wall or the floor", async () => {
  const kernel = await kernelPromise;
  for (
    const [x, y, gearX, gearY] of [
      [1.5, 20, 2.5, 20],
      [61.5, 20, 60.5, 20],
      [30, 45.5, 30, 44.5],
    ] as const
  ) {
    const gel = createPixelGelBlock(x, y, 2, 2, { strength: 10_000 });
    const pusher = { ...gear, centerX: gearX, centerY: gearY, radius: 2, toothDepth: 0 };

    const result = stepPixelGel(kernel, [gel], 64, 48, pusher, { gravity: 0 });

    assertEquals(result.contacts > 0, true);
    const edges = [gel.centerX - 0.5, gel.centerX + 0.5, gel.centerY + 0.5];
    assertEquals([edges[0]! >= 1, edges[1]! <= 62, edges[2]! <= 46], [true, true, true]);
  }
});

Deno.test("fragments of a gel that breaks at a wall start inside the world", async () => {
  const kernel = await kernelPromise;
  for (
    const [x, y, gearX, gearY] of [
      [5.5, 20, 17, 20],
      [57.5, 20, 46, 20],
      [30, 42.5, 30, 32],
    ] as const
  ) {
    const gel = createPixelGelBlock(x, y, 10, 8, { strength: 0.1 });
    const pusher = { ...gear, centerX: gearX, centerY: gearY, toothDepth: 0 };

    const result = stepPixelGel(kernel, [gel], 64, 48, pusher, { gravity: 0 });

    assertEquals(result.fractures, 1);
    for (const { cells, centerX, centerY } of result.clusters) {
      for (let index = 0; index < cells.length; index += 2) {
        const cellX = centerX + cells[index]!;
        const cellY = centerY + cells[index + 1]!;
        assertEquals([cellX > 0.999, cellX < 62.001, cellY < 46.001], [true, true, true]);
      }
    }
  }
});

Deno.test("a fast gel stops at a gear instead of passing through it", async () => {
  const kernel = await kernelPromise;
  for (const angularVelocity of [0, 0.03, -0.03]) {
    for (const speed of [1, 3, 9]) {
      let turning = { ...gear, centerX: 60, centerY: 60, radius: 24, angularVelocity };
      const gel = createPixelGelBlock(60, 60 - 27 - speed - 10, 14, 20, { strength: 10_000 });
      gel.velocityY = speed;
      let contacts = 0;
      let nearest = Infinity;
      for (let tick = 0; tick < 60; tick++) {
        turning = { ...turning, angle: turning.angle + angularVelocity };
        contacts += stepPixelGel(kernel, [gel], 120, 120, turning).contacts;
        nearest = Math.min(nearest, Math.hypot(gel.centerX - 60, gel.centerY - 60));
      }
      assertEquals(contacts > 0, true);
      assertEquals(nearest > turning.radius, true);
    }
  }
});

Deno.test("a hard impact breaks a gel that survives a soft one", async () => {
  const kernel = await kernelPromise;
  const fractures = [1, 4].map((speed) => {
    const gel = createPixelGelBlock(20, 9.5 - speed, 12, 8, { strength: 34 });
    gel.velocityY = speed;
    return stepPixelGel(kernel, [gel], 64, 48, gear, { gravity: 0 }).fractures;
  });

  assertEquals(fractures, [0, 1]);
});

Deno.test("a weak bonded gel fractures locally under a rotating gear", async () => {
  const kernel = await kernelPromise;
  const gel = createPixelGelBlock(29, 20, 10, 8, { strength: 0.1 });
  const initialCells = cellCount([gel]);

  const result = stepPixelGel(kernel, [gel], 64, 48, gear, { gravity: 0 });

  assertEquals(result.contacts > 0, true);
  assertEquals(result.fractures, 1);
  assertEquals(result.clusters.length, 2);
  assertEquals(cellCount(result.clusters), initialCells);
  assertEquals(
    result.clusters.reduce((sum, cluster) => sum + cluster.boundaryX.length, 0) < initialCells,
    true,
  );
});

Deno.test("a strong bonded gel absorbs the same gear impulse without fracturing", async () => {
  const kernel = await kernelPromise;
  const gel = createPixelGelBlock(29, 20, 10, 8, { strength: 10_000 });

  const result = stepPixelGel(kernel, [gel], 64, 48, gear, { gravity: 0 });

  assertEquals(result.contacts > 0, true);
  assertEquals(result.fractures, 0);
  assertEquals(result.clusters.length, 1);
  assertEquals(cellCount(result.clusters), 80);
});

Deno.test("repeated fractures retain compact boundary caches after Float32 recentering", async () => {
  const kernel = await kernelPromise;
  let clusters = [createPixelGelBlob(29, 20, 18, 12, { strength: 0.1 })];
  const initialCells = cellCount(clusters);
  for (let round = 0; round < 2; round++) {
    for (const cluster of clusters) {
      cluster.centerX = 29;
      cluster.centerY = 20;
      cluster.strength = 0.1;
      cluster.stress = 10;
      cluster.fractureCooldown = 0;
    }
    clusters = stepPixelGel(kernel, clusters, 64, 48, gear, {
      gravity: 0,
      minimumFragmentCells: 20,
    }).clusters;
  }

  const boundaryCells = clusters.reduce(
    (sum, cluster) => sum + cluster.boundaryX.length,
    0,
  );
  assertEquals(cellCount(clusters), initialCells);
  assertEquals(boundaryCells < initialCells / 2, true);
  assertEquals(clusters.every(isFourConnected), true);
  assertEquals(clusters.every((cluster) => cluster.cells.length / 2 >= 4), true);
});

Deno.test("fracture follows a ragged lattice crack instead of a straight center cut", async () => {
  const kernel = await kernelPromise;
  const gel = createPixelGelBlock(29, 20, 24, 18, { strength: 0.1 });

  const result = stepPixelGel(kernel, [gel], 64, 48, gear, { gravity: 0 });

  assertEquals(result.fractures, 1);
  const left = result.clusters.toSorted((a, b) => a.centerX - b.centerX)[0]!;
  const cutByRow = new Map<number, number>();
  for (let index = 0; index < left.cells.length; index += 2) {
    const worldX = left.centerX + left.cells[index]!;
    const worldY = Math.round(left.centerY + left.cells[index + 1]!);
    cutByRow.set(worldY, Math.max(cutByRow.get(worldY) ?? -Infinity, worldX));
  }
  const cutColumns = [...cutByRow.entries()].toSorted((a, b) => a[0] - b[0]).map((entry) =>
    entry[1]
  );
  const deltas = cutColumns.slice(1).map((value, index) => value - cutColumns[index]!);
  assertEquals(deltas.some((delta) => delta > 0.5), true);
  assertEquals(deltas.some((delta) => delta < -0.5), true);
});
