import { describe, expect, it } from "vitest";
import { geoLoaded } from "../../lib/geo";
import { sketchSays } from "./sketchSays";

describe("sketchSays", () => {
  // 0.1 degree of latitude is 6 nm.
  const path = (degrees: number) => [0, 0.25, 0.5, 0.75, 1].map((f) => ({ lat: 36 + f * degrees, lon: -88 }));

  it("draws a way with an end known, however short", async () => {
    const geo = await geoLoaded;
    expect(sketchSays(geo, path(0.05), { ident: "KMKL" }, null)).toBe(true);
    expect(sketchSays(geo, path(0.05), null, { ident: "KSEA" })).toBe(true);
  });

  it("leaves out a few minutes caught with no end known, and keeps a way that goes somewhere", async () => {
    const geo = await geoLoaded;
    // N237AK's four minutes heard at FL373: about 15 nm, under 20.
    expect(sketchSays(geo, path(0.25), null, null)).toBe(false);
    expect(sketchSays(geo, path(0.4), null, null)).toBe(true);
    expect(sketchSays(geo, path(1).slice(0, 1), { ident: "KMKL" }, null)).toBe(false);
    expect(sketchSays(null, path(1), null, null)).toBe(false);
  });
});
