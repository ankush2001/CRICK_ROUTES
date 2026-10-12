import metricsJSON from "../../../../contract/config/metrics.v1.json";
import patternsJSON from "../../../../contract/config/patterns.v1.json";
import drillsJSON from "../../../../contract/config/drills.v1.json";
export interface Scope {
  length?: string[];
  line?: string[];
  intent?: string[];
  bowlerTypes?: string[];
}
export interface MetricDefinition {
  id: string;
  title: string;
  category: string;
  kind: string;
  minSamples?: number;
  minConfidence?: number;
  drillIds: string[];
  params: {
    lengthMovements?: { lengths: string[]; movements: string[] }[];
    measure?: string;
    threshold?: number;
    intents?: string[];
    successQualities?: string[];
    successTimings?: string[];
    leaveScope?: Scope;
    playScope?: Scope;
    straightHalfWidthDeg?: number;
    concentratedShare?: number;
    includeLabelledRuns?: boolean;
  };
  copy: {
    howCalculated: string;
    observation: Partial<Record<string, string>>;
    evidence: string;
    parts?: Record<string, string>;
    runsNote?: string;
    runsMissingNote?: string;
  };
}
export interface PatternDefinition {
  id: string;
  kind: string;
  title: string;
  scope: Scope;
  signal: {
    contactTiming?: string[];
    contactQuality?: string[];
    initialMovement?: string[];
    shotIntent?: string[];
    headStabilityBelow?: number;
    balanceBelow?: number;
  };
  minSamples: number;
  minRate: number;
  minLiftOverBaseline: number;
  minConfidence: number;
  copy: {
    observation: string;
    interpretation: string;
    impact: string;
    recommendation: string;
  };
  drillId: string;
}
export const metricsConfig = metricsJSON as Omit<
  typeof metricsJSON,
  "metrics"
> & { metrics: MetricDefinition[] };
export const patternsConfig = patternsJSON as Omit<
  typeof patternsJSON,
  "rules"
> & { rules: PatternDefinition[] };
export const drills = drillsJSON.drills;
export const confidenceLevel = (n: number, c: number) =>
  n >= 20 && c >= 0.8 ? "HIGH" : n >= 10 && c >= 0.65 ? "MEDIUM" : "LOW";
export const fill = (
  template: string,
  values: Record<string, string | number>,
) =>
  template.replace(/\{(\w+)\}/g, (whole, key) =>
    values[key] === undefined ? whole : String(values[key]),
  );
export function intent(shot: string | undefined) {
  return !shot || ["UNKNOWN", "OTHER"].includes(shot)
    ? null
    : shot === "LEAVE"
      ? "LEAVE"
      : ["FORWARD_DEFENCE", "BACK_DEFENCE"].includes(shot)
        ? "DEFEND"
        : "ATTACK";
}
