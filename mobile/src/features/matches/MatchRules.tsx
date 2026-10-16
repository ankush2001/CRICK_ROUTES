import { View } from "react-native";
import { Body, Choices, Field, NumberField, Toggle } from "../../components/ui";
import type { HouseRules } from "@crick-routes/core/src/scoring/types";
export interface RuleSettings {
  ballsPerOver: string;
  maxOversPerBowler: string;
  wideRuns: string;
  noBallRuns: string;
  venue: string;
  houseRules: HouseRules;
  retireAt: string;
}
export const defaultRules: RuleSettings = {
  ballsPerOver: "6",
  maxOversPerBowler: "",
  wideRuns: "1",
  noBallRuns: "1",
  venue: "",
  retireAt: "",
  houseRules: {
    lastManStanding: false,
    rebowlNoBalls: true,
    freeHit: true,
    retiredCanReturn: true,
  },
};
export function MatchRules({
  value,
  onChange,
  house,
}: {
  value: RuleSettings;
  onChange: (next: RuleSettings) => void;
  house: boolean;
}) {
  const set = (key: keyof RuleSettings, v: string) =>
    onChange({ ...value, [key]: v });
  const rules = (patch: Partial<HouseRules>) =>
    onChange({ ...value, houseRules: { ...value.houseRules, ...patch } });
  return (
    <View style={{ gap: 12 }}>
      <Field
        label="Venue (optional)"
        value={value.venue}
        onChangeText={(v) => set("venue", v)}
      />
      {(
        ["ballsPerOver", "maxOversPerBowler", "wideRuns", "noBallRuns"] as const
      ).map((key, i) => (
        <NumberField
          key={key}
          label={
            [
              "Balls per over",
              "Maximum overs per bowler (blank = unlimited)",
              "Wide penalty runs",
              "No-ball penalty runs",
            ][i]
          }
          value={value[key]}
          onChangeText={(v) => set(key, v)}
        />
      ))}
      {house && (
        <>
          <Body tone="primary" size="headline">
            Custom house rules
          </Body>
          {(
            [
              "lastManStanding",
              "rebowlNoBalls",
              "freeHit",
              "retiredCanReturn",
            ] as const
          ).map((key, i) => (
            <Toggle
              key={key}
              label={
                [
                  "Last batter stands alone",
                  "Re-bowl no balls",
                  "Free hit after a no-ball",
                  "Retired batters may return",
                ][i]
              }
              value={!!value.houseRules[key]}
              onValueChange={(on) => rules({ [key]: on })}
            />
          ))}
          <NumberField
            label="Retire at runs (blank = no limit)"
            value={value.retireAt}
            onChangeText={(v) => set("retireAt", v)}
          />
          {(["sideWall", "backWall", "roof"] as const).map((key, i) => (
            <Choices
              key={key}
              label={["Side wall", "Back wall", "Roof"][i]}
              values={["none", "out", "0", "1", "2", "3", "4", "6"].map(
                (id) => ({
                  id,
                  name:
                    id === "none"
                      ? "Not used"
                      : id === "out"
                        ? "Out"
                        : `${id} runs`,
                }),
              )}
              selected={
                value.houseRules[key]?.out
                  ? "out"
                  : value.houseRules[key]
                    ? String(value.houseRules[key]?.runs ?? 0)
                    : "none"
              }
              onSelect={(v) =>
                rules({
                  [key]:
                    v === "none"
                      ? null
                      : v === "out"
                        ? { out: true }
                        : { runs: Number(v) },
                })
              }
            />
          ))}
        </>
      )}
    </View>
  );
}
