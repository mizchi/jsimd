import type { PixelGearState } from "./gear.ts";
import type { PixelGearKernel } from "./kernel.ts";

export interface PixelGelCluster {
  readonly id: number;
  /** Local cell centers stored as x/y pairs. Rebuilt only when the cluster fractures. */
  readonly cells: Float32Array;
  /** SoA boundary coordinates consumed directly by the Zig SIMD loop. */
  readonly boundaryX: Float32Array;
  readonly boundaryY: Float32Array;
  centerX: number;
  centerY: number;
  angle: number;
  velocityX: number;
  velocityY: number;
  angularVelocity: number;
  stress: number;
  strength: number;
  fractureCooldown: number;
}

export interface PixelGelStepOptions {
  readonly gravity?: number;
  readonly damping?: number;
  readonly stressDecay?: number;
  readonly minimumFragmentCells?: number;
}

export interface PixelGelStepResult {
  readonly clusters: PixelGelCluster[];
  readonly boundaryChecks: number;
  readonly contacts: number;
  readonly fractures: number;
}

let nextClusterId = 1;

export function createPixelGelBlock(
  centerX: number,
  centerY: number,
  width: number,
  height: number,
  options: { readonly strength?: number } = {},
): PixelGelCluster {
  if (
    !Number.isSafeInteger(width) || !Number.isSafeInteger(height) || width <= 0 || height <= 0 ||
    !Number.isFinite(centerX) || !Number.isFinite(centerY)
  ) throw new RangeError("pixel gel block parameters are invalid");
  const cells = new Float32Array(width * height * 2);
  let cursor = 0;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      cells[cursor++] = x - (width - 1) / 2;
      cells[cursor++] = y - (height - 1) / 2;
    }
  }
  return createCluster(cells, centerX, centerY, options.strength ?? 18);
}

export function createPixelGelBlob(
  centerX: number,
  centerY: number,
  radiusX: number,
  radiusY: number,
  options: { readonly strength?: number } = {},
): PixelGelCluster {
  if (
    !Number.isFinite(centerX) || !Number.isFinite(centerY) ||
    !Number.isFinite(radiusX) || !Number.isFinite(radiusY) || radiusX < 1 || radiusY < 1
  ) throw new RangeError("pixel gel blob parameters are invalid");
  const points: number[] = [];
  for (let y = -Math.ceil(radiusY); y <= Math.ceil(radiusY); y++) {
    for (let x = -Math.ceil(radiusX); x <= Math.ceil(radiusX); x++) {
      if ((x / radiusX) ** 2 + (y / radiusY) ** 2 <= 1) points.push(x, y);
    }
  }
  return createCluster(new Float32Array(points), centerX, centerY, options.strength ?? 18);
}

/**
 * Advances bonded gel aggregates. Normal motion only checks cached boundary
 * cells; the complete cell set is visited only by the fracture path.
 */
export function stepPixelGel(
  kernel: PixelGearKernel,
  clusters: readonly PixelGelCluster[],
  width: number,
  height: number,
  gear: PixelGearState | null,
  options: PixelGelStepOptions = {},
): PixelGelStepResult {
  if (!Number.isSafeInteger(width) || !Number.isSafeInteger(height) || width <= 0 || height <= 0) {
    throw new RangeError("pixel gel world dimensions must be positive safe integers");
  }
  const gravity = finiteOption(options.gravity, 0.075, "gravity");
  const damping = finiteOption(options.damping, 0.992, "damping");
  const stressDecay = finiteOption(options.stressDecay, 0.965, "stress decay");
  const minimumFragmentCells = options.minimumFragmentCells ?? 18;
  if (!Number.isSafeInteger(minimumFragmentCells) || minimumFragmentCells < 1) {
    throw new RangeError("minimum gel fragment size must be a positive safe integer");
  }

  const next: PixelGelCluster[] = [];
  let boundaryChecks = 0;
  let contacts = 0;
  let fractures = 0;
  for (const cluster of clusters) {
    cluster.velocityY += gravity;
    cluster.centerX += cluster.velocityX;
    cluster.centerY += cluster.velocityY;
    cluster.angle += cluster.angularVelocity;
    cluster.velocityX *= damping;
    cluster.velocityY *= damping;
    cluster.angularVelocity *= damping;
    cluster.stress *= stressDecay;
    if (cluster.fractureCooldown > 0) cluster.fractureCooldown--;

    const cosine = Math.cos(cluster.angle);
    const sine = Math.sin(cluster.angle);
    const scan = kernel.scanGelBoundary(
      cluster.boundaryX,
      cluster.boundaryY,
      { centerX: cluster.centerX, centerY: cluster.centerY, cosine, sine },
      gear,
    );
    boundaryChecks += scan.checks;
    contacts += scan.contacts;
    cluster.stress += scan.stressDelta;
    let { contactNormalX, contactNormalY, contactLocalX, contactLocalY } = scan;
    // The gear pushes the cluster out before the walls apply, so the scanned bounds move with it.
    const inverseContacts = 1 / (scan.contacts || 1);
    const correctionX = scan.correctionX * inverseContacts;
    const correctionY = scan.correctionY * inverseContacts;
    const left = 1 - (scan.minimumX + correctionX);
    const right = width - 2 - (scan.maximumX + correctionX);
    const bottom = height - 2 - (scan.maximumY + correctionY);
    const wallX = Math.max(0, left) || Math.min(0, right);
    const wallY = Math.min(0, bottom);
    cluster.centerX += correctionX;
    cluster.centerY += correctionY;

    if (scan.contacts > 0 && gear !== null) {
      const normalLength = Math.max(0.001, Math.hypot(contactNormalX, contactNormalY));
      contactNormalX /= normalLength;
      contactNormalY /= normalLength;
      contactLocalX *= inverseContacts;
      contactLocalY *= inverseContacts;
      // The gear stops whatever moves into it, and that impact strains the bonds.
      const impact = Math.max(
        0,
        -cluster.velocityX * contactNormalX - cluster.velocityY * contactNormalY,
      );
      cluster.stress += impact * 12;
      const push = impact + 0.035;
      const drive = gear.angularVelocity * (gear.radius + gear.toothDepth) * 0.025;
      cluster.velocityX += contactNormalX * push - contactNormalY * drive;
      cluster.velocityY += contactNormalY * push + contactNormalX * drive;
      cluster.angularVelocity += gear.angularVelocity * 0.018;
    }

    cluster.centerX += wallX;
    cluster.centerY += wallY;
    if (wallX !== 0) cluster.velocityX = Math.sign(wallX) * Math.abs(cluster.velocityX) * 0.12;
    if (wallY !== 0) {
      cluster.velocityY = -Math.abs(cluster.velocityY) * 0.08;
      cluster.velocityX *= 0.82;
      cluster.angularVelocity *= 0.82;
    }

    if (
      scan.contacts > 0 && cluster.stress > cluster.strength &&
      cluster.fractureCooldown === 0 &&
      cluster.cells.length / 2 >= minimumFragmentCells * 2
    ) {
      const fragments = fractureCluster(
        kernel,
        cluster,
        contactNormalX,
        contactNormalY,
        contactLocalX,
        contactLocalY,
        minimumFragmentCells,
        [left - wallX, right - wallX, bottom - wallY],
      );
      if (fragments !== null) {
        next.push(...fragments);
        fractures++;
        continue;
      }
    }
    next.push(cluster);
  }
  return { clusters: next, boundaryChecks, contacts, fractures };
}

function fractureCluster(
  kernel: PixelGearKernel,
  cluster: PixelGelCluster,
  worldNormalX: number,
  worldNormalY: number,
  contactLocalX: number,
  contactLocalY: number,
  minimumFragmentCells: number,
  // How far the cluster can still move before it meets a wall. `left` is not positive.
  [left, right, bottom]: readonly [left: number, right: number, bottom: number],
): PixelGelCluster[] | null {
  const cosine = Math.cos(cluster.angle);
  const sine = Math.sin(cluster.angle);
  const localNormalX = worldNormalX * cosine + worldNormalY * sine;
  const localNormalY = -worldNormalX * sine + worldNormalY * cosine;
  const tangentX = -localNormalY;
  const tangentY = localNormalX;
  const contactProjection = contactLocalX * localNormalX + contactLocalY * localNormalY;
  const maximumOffset = Math.sqrt(cluster.cells.length / 2) * 0.22;
  const crackOffset = clamp(contactProjection * 0.28, -maximumOffset, maximumOffset);
  const classification = kernel.classifyGelFracture(cluster.cells, {
    normalX: localNormalX,
    normalY: localNormalY,
    tangentX,
    tangentY,
    offset: crackOffset,
    clusterId: cluster.id,
  });
  const cellCount = cluster.cells.length / 2;
  if (
    classification.negativeCount < minimumFragmentCells ||
    cellCount - classification.negativeCount < minimumFragmentCells
  ) return null;
  const negative: number[] = [];
  const positive: number[] = [];
  for (let index = 0; index < cluster.cells.length; index += 2) {
    const target = classification.sides[index / 2] === 1 ? negative : positive;
    target.push(cluster.cells[index]!, cluster.cells[index + 1]!);
  }
  const [negativeComponents, positiveComponents] = normalizeCrackComponents(negative, positive);
  const fragments: PixelGelCluster[] = [];
  for (const [side, components] of [[-1, negativeComponents], [1, positiveComponents]] as const) {
    // The halves start slightly apart, but no farther than the walls allow.
    const apartX = clamp(worldNormalX * side * 1.35, left, right);
    const apartY = Math.min(worldNormalY * side * 1.35, bottom);
    for (const component of components) {
      fragments.push(createFragment(cluster, component, side, apartX, apartY));
    }
  }
  return fragments.length < 2 ? null : fragments;
}

function normalizeCrackComponents(
  negative: readonly number[],
  positive: readonly number[],
): readonly [Float32Array[], Float32Array[]] {
  const negativeComponents = collectConnectedComponents(negative);
  const positiveComponents = collectConnectedComponents(positive);
  return [
    adoptChips(negativeComponents, positiveComponents),
    adoptChips(positiveComponents, negativeComponents),
  ];
}

/** Joins the solid parts of one side of a crack with the chips that the other side lost. */
function adoptChips(
  side: readonly Float32Array[],
  other: readonly Float32Array[],
): Float32Array[] {
  const minimumChipCells = 4;
  return collectConnectedComponents([
    ...side.filter((part) => part.length / 2 >= minimumChipCells),
    ...other.filter((part) => part.length / 2 < minimumChipCells),
  ].flatMap((part) => [...part]));
}

function collectConnectedComponents(points: readonly number[]): Float32Array[] {
  const remaining = new Map<string, readonly [number, number]>();
  for (let index = 0; index < points.length; index += 2) {
    const point = [points[index]!, points[index + 1]!] as const;
    remaining.set(cellKey(point[0], point[1]), point);
  }
  const components: Float32Array[] = [];
  while (remaining.size > 0) {
    const first = remaining.values().next().value as readonly [number, number];
    const pending = [first];
    const component: number[] = [];
    remaining.delete(cellKey(first[0], first[1]));
    while (pending.length > 0) {
      const point = pending.pop()!;
      component.push(point[0], point[1]);
      for (const key of neighborKeys(point[0], point[1])) {
        const neighbor = remaining.get(key);
        if (neighbor === undefined) continue;
        remaining.delete(key);
        pending.push(neighbor);
      }
    }
    components.push(new Float32Array(component));
  }
  return components;
}

function createFragment(
  parent: PixelGelCluster,
  parentLocalCells: Float32Array,
  side: number,
  apartX: number,
  apartY: number,
): PixelGelCluster {
  let centerLocalX = 0;
  let centerLocalY = 0;
  for (let index = 0; index < parentLocalCells.length; index += 2) {
    centerLocalX += parentLocalCells[index]!;
    centerLocalY += parentLocalCells[index + 1]!;
  }
  const count = parentLocalCells.length / 2;
  centerLocalX /= count;
  centerLocalY /= count;
  const cells = new Float32Array(parentLocalCells.length);
  for (let index = 0; index < parentLocalCells.length; index += 2) {
    cells[index] = parentLocalCells[index]! - centerLocalX;
    cells[index + 1] = parentLocalCells[index + 1]! - centerLocalY;
  }
  const cosine = Math.cos(parent.angle);
  const sine = Math.sin(parent.angle);
  const offsetX = centerLocalX * cosine - centerLocalY * sine;
  const offsetY = centerLocalX * sine + centerLocalY * cosine;
  return {
    ...createCluster(
      cells,
      parent.centerX + offsetX + apartX,
      parent.centerY + offsetY + apartY,
      parent.strength * 2.2,
    ),
    angle: parent.angle,
    velocityX: parent.velocityX - parent.angularVelocity * offsetY,
    velocityY: parent.velocityY + parent.angularVelocity * offsetX,
    angularVelocity: parent.angularVelocity + side * 0.012,
    fractureCooldown: 24,
  };
}

function createCluster(
  cells: Float32Array,
  centerX: number,
  centerY: number,
  strength: number,
): PixelGelCluster {
  if (!Number.isFinite(strength) || strength <= 0) {
    throw new RangeError("pixel gel strength must be positive");
  }
  const [boundaryX, boundaryY] = collectBoundary(cells);
  return {
    id: nextClusterId++,
    cells,
    boundaryX,
    boundaryY,
    centerX,
    centerY,
    angle: 0,
    velocityX: 0,
    velocityY: 0,
    angularVelocity: 0,
    stress: 0,
    strength,
    fractureCooldown: 0,
  };
}

function collectBoundary(cells: Float32Array): readonly [Float32Array, Float32Array] {
  const occupied = new Set<string>();
  for (let index = 0; index < cells.length; index += 2) {
    occupied.add(cellKey(cells[index]!, cells[index + 1]!));
  }
  const boundaryX: number[] = [];
  const boundaryY: number[] = [];
  for (let index = 0; index < cells.length; index += 2) {
    const x = cells[index]!;
    const y = cells[index + 1]!;
    if (!neighborKeys(x, y).every((key) => occupied.has(key))) {
      boundaryX.push(x);
      boundaryY.push(y);
    }
  }
  return [new Float32Array(boundaryX), new Float32Array(boundaryY)];
}

function cellKey(x: number, y: number): string {
  // Fragments are recentered in Float32 storage. Quantization removes the
  // sub-ULP drift while preserving the unit-spaced bonded lattice.
  return `${Math.round(x * 1_024)}:${Math.round(y * 1_024)}`;
}

function neighborKeys(x: number, y: number): readonly string[] {
  return [cellKey(x - 1, y), cellKey(x + 1, y), cellKey(x, y - 1), cellKey(x, y + 1)];
}

function clamp(value: number, minimum: number, maximum: number): number {
  return Math.max(minimum, Math.min(maximum, value));
}

function finiteOption(value: number | undefined, fallback: number, name: string): number {
  const resolved = value ?? fallback;
  if (!Number.isFinite(resolved)) throw new RangeError(`pixel gel ${name} must be finite`);
  return resolved;
}
