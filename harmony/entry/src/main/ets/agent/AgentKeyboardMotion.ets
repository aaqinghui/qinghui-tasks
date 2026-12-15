export class AgentKeyboardCurve {
  static readonly LINEAR: number = 0;
  static readonly SPRING: number = 1;
  static readonly CUBIC_BEZIER: number = 2;
}

// Evaluates one window keyboard motion outside ArkUI's implicit property
// animation. The viewport advances synchronously to the returned height so the
// List, its bottom anchoring and newly visible rows share one layout pass.
export class AgentKeyboardMotion {
  private static readonly DEFAULT_DURATION_MS: number = 240;
  private static readonly MAX_SPRING_MS: number = 3000;
  private static readonly SPRING_EPSILON: number = 0.0015;
  private static readonly SPRING_PIXEL_EPSILON: number = 0.35;
  private static readonly SAMPLE_STEP_MS: number = 4;
  private static readonly FALLBACK_SPRING: number[] = [0, 1, 342, 37];
  private static readonly OVERSHOOT_TOLERANCE_PX: number = 24;

  private readonly fromPx: number;
  private readonly toPxValue: number;
  private readonly curve: number;
  private readonly startMs: number;
  private durationMs: number = AgentKeyboardMotion.DEFAULT_DURATION_MS;
  private params: number[] = [];
  private velocity: number = 0;
  private omega: number = 1;
  private dampingRatio: number = 1;

  constructor(
    fromPx: number,
    toPx: number,
    curve: number,
    durationMs: number,
    params: number[],
    startMs: number,
  ) {
    this.fromPx = Number.isFinite(fromPx) ? fromPx : 0;
    this.toPxValue = Number.isFinite(toPx) ? toPx : 0;
    this.startMs = Number.isFinite(startMs) ? startMs : 0;
    let resolvedCurve = curve;
    let resolvedParams = params.slice();
    if (resolvedCurve === AgentKeyboardCurve.CUBIC_BEZIER &&
      (resolvedParams.length < 4 || resolvedParams.some((value: number) => !Number.isFinite(value)))) {
      resolvedCurve = AgentKeyboardCurve.LINEAR;
      resolvedParams = [];
    }
    if (resolvedCurve === AgentKeyboardCurve.SPRING &&
      (resolvedParams.length < 4 || resolvedParams.some((value: number) => !Number.isFinite(value)))) {
      resolvedParams = AgentKeyboardMotion.FALLBACK_SPRING.slice();
    }
    this.curve = resolvedCurve;
    if (this.curve === AgentKeyboardCurve.SPRING) {
      let springDuration = this.configureSpring(resolvedParams);
      if (springDuration < 0) {
        const fallbackVelocity = this.toPxValue >= this.fromPx ? 0 : 4;
        springDuration = this.configureSpring([fallbackVelocity, 1, 342, 37]);
      }
      this.durationMs = springDuration > 0 ? springDuration : AgentKeyboardMotion.MAX_SPRING_MS;
    } else {
      this.params = resolvedParams;
      this.durationMs = Math.max(1, Number.isFinite(durationMs) && durationMs > 0
        ? durationMs : AgentKeyboardMotion.DEFAULT_DURATION_MS);
    }
  }

  valueAt(timeMs: number): number {
    const elapsedMs = Math.max(0, timeMs - this.startMs);
    if (elapsedMs >= this.durationMs || this.fromPx === this.toPxValue) {
      return this.toPxValue;
    }
    let progress: number;
    if (this.curve === AgentKeyboardCurve.SPRING) {
      progress = this.springProgress(elapsedMs / 1000);
    } else {
      const fraction = elapsedMs / this.durationMs;
      progress = this.curve === AgentKeyboardCurve.CUBIC_BEZIER
        ? this.cubicBezierProgress(fraction, this.params[0], this.params[1], this.params[2], this.params[3])
        : fraction;
    }
    return this.fromPx + (this.toPxValue - this.fromPx) * progress;
  }

  doneAt(timeMs: number): boolean {
    return timeMs - this.startMs >= this.durationMs;
  }

  targetPx(): number {
    return this.toPxValue;
  }

  startPx(): number {
    return this.fromPx;
  }

  resolveReportedTarget(reportedPx: number): number {
    const target = this.toPxValue;
    if (!Number.isFinite(reportedPx)) {
      return target;
    }
    const high = Math.max(this.fromPx, target) + AgentKeyboardMotion.OVERSHOOT_TOLERANCE_PX;
    // Lower values are in-flight progress (or a stale zero during reopening).
    // Only a report beyond the reachable range can establish a larger endpoint.
    return reportedPx > high ? reportedPx : target;
  }

  private configureSpring(params: number[]): number {
    this.params = params;
    this.velocity = params[0];
    const mass = params[1] > 0 ? params[1] : 1;
    const stiffness = params[2] > 0 ? params[2] : 1;
    const damping = params[3] > 0 ? params[3] : 1;
    this.omega = Math.sqrt(stiffness / mass);
    this.dampingRatio = damping / (2 * Math.sqrt(stiffness * mass));
    return this.springDurationMs();
  }

  private springDurationMs(): number {
    const distance = Math.abs(this.toPxValue - this.fromPx);
    const tolerance = distance > 0
      ? Math.min(AgentKeyboardMotion.SPRING_EPSILON,
        AgentKeyboardMotion.SPRING_PIXEL_EPSILON / distance)
      : AgentKeyboardMotion.SPRING_EPSILON;
    for (let elapsed = AgentKeyboardMotion.MAX_SPRING_MS;
      elapsed >= 0; elapsed -= AgentKeyboardMotion.SAMPLE_STEP_MS) {
      if (Math.abs(this.springProgress(elapsed / 1000) - 1) > tolerance) {
        return elapsed >= AgentKeyboardMotion.MAX_SPRING_MS
          ? -1 : elapsed + AgentKeyboardMotion.SAMPLE_STEP_MS;
      }
    }
    return -1;
  }

  private springProgress(elapsedSeconds: number): number {
    let deviation: number;
    if (Math.abs(this.dampingRatio - 1) < 0.0001) {
      const coefficient = this.velocity - this.omega;
      deviation = (-1 + coefficient * elapsedSeconds) * Math.exp(-this.omega * elapsedSeconds);
    } else if (this.dampingRatio < 1) {
      const dampedOmega = this.omega * Math.sqrt(1 - this.dampingRatio * this.dampingRatio);
      const sineCoefficient = (this.velocity - this.dampingRatio * this.omega) / dampedOmega;
      deviation = Math.exp(-this.dampingRatio * this.omega * elapsedSeconds) *
        (-Math.cos(dampedOmega * elapsedSeconds) + sineCoefficient * Math.sin(dampedOmega * elapsedSeconds));
    } else {
      const rootDelta = this.omega * Math.sqrt(this.dampingRatio * this.dampingRatio - 1);
      const firstRoot = -this.dampingRatio * this.omega + rootDelta;
      const secondRoot = -this.dampingRatio * this.omega - rootDelta;
      const firstCoefficient = (this.velocity + secondRoot) / (firstRoot - secondRoot);
      const secondCoefficient = -1 - firstCoefficient;
      deviation = firstCoefficient * Math.exp(firstRoot * elapsedSeconds) +
        secondCoefficient * Math.exp(secondRoot * elapsedSeconds);
    }
    return 1 + deviation;
  }

  private cubicBezierProgress(
    fraction: number,
    x1: number,
    y1: number,
    x2: number,
    y2: number,
  ): number {
    const target = Math.max(0, Math.min(1, fraction));
    const clampedX1 = Math.max(0, Math.min(1, x1));
    const clampedX2 = Math.max(0, Math.min(1, x2));
    let low = 0;
    let high = 1;
    for (let index = 0; index < 16; index += 1) {
      const mid = (low + high) / 2;
      if (this.cubicCoordinate(mid, clampedX1, clampedX2) < target) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return this.cubicCoordinate((low + high) / 2, y1, y2);
  }

  private cubicCoordinate(parameter: number, first: number, second: number): number {
    const inverse = 1 - parameter;
    return 3 * inverse * inverse * parameter * first +
      3 * inverse * parameter * parameter * second +
      parameter * parameter * parameter;
  }
}
