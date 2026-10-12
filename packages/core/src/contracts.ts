import Ajv2020 from "ajv/dist/2020";
import addFormats from "ajv-formats";
import analysisSchema from "../../../contract/schema/analysis-result.schema.json";
import matchSchema from "../../../contract/scoring/match.schema.json";
const ajv = new Ajv2020({ allErrors: true, strict: false });
addFormats(ajv);
const analysis = ajv.compile(analysisSchema);
const match = ajv.compile(matchSchema);
export type ValidationResult =
  { valid: true } | { valid: false; errors: readonly string[] };
export function validateContract(
  kind: "analysis" | "match",
  value: unknown,
): ValidationResult {
  const check = kind === "analysis" ? analysis : match;
  return check(value)
    ? { valid: true }
    : {
        valid: false,
        errors: (check.errors ?? []).map(
          (e) => `${e.instancePath || "/"} ${e.message}`,
        ),
      };
}
