import { describe, expect, it } from "vitest";
import { lastHeardWords, triesAgain } from "./pastFlightFormat";

describe("lastHeardWords", () => {
  const today = new Date(2026, 10, 28, 15, 0);
  const at = (h: number, m: number) => new Date(2026, 10, 28, h, m).getTime() / 1000;

  it("says when, how high and where by the field nearest it", () => {
    const near = { ident: "KMKL", distance_nm: 12.4 };
    expect(lastHeardWords({ t: at(2, 43), lat: 35.9, lon: -88.0, alt_ft: 37349, near }, today)).toBe(
      "Last heard 02:43 today · 37,300 ft · 12 nm from KMKL",
    );
    expect(lastHeardWords({ t: at(14, 5), lat: 35.9, lon: -88.0, alt_ft: 1200, near: { ...near, distance_nm: 1.2 } }, today)).toBe(
      "Last heard 14:05 today · 1,200 ft · near KMKL",
    );
    expect(lastHeardWords({ t: at(14, 5), lat: 0, lon: 0, alt_ft: null, near: null }, today)).toBe(
      "Last heard 14:05 today · on the ground",
    );
  });
});

describe("triesAgain", () => {
  const today = new Date(2026, 10, 28, 15, 0);

  it("says the time today, and the day where it is not today", () => {
    expect(triesAgain(new Date(2026, 10, 28, 15, 2).getTime() / 1000, today)).toBe("Tries again at 15:02");
    expect(triesAgain(new Date(2026, 10, 29, 0, 0).getTime() / 1000, today)).toMatch(/^Tries again at 00:00 Sun 29/);
  });
});
