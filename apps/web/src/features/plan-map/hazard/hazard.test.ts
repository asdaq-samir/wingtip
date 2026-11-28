import { describe, expect, test } from "vitest";
import { M_PER_FT } from "../../../lib/geo";
import { hazardColours, hazardView } from "./hazard";

// The colours the map is given from the engine's hazard_view, whose
// shared cases the facade's hazard_view test holds.
describe("hazard colouring", () => {
  test("a GPS fix in flight is asked for its height, the plan's cruise on the ground", () => {
    expect(hazardView("on", { speedKt: 110, altitudeFt: 8500 }, 9500, null).source).toBe("gps");
    expect(hazardView("on", { speedKt: 0, altitudeFt: 700 }, 9500, null).altitude_ft).toBe(9500);
  });

  test("the ground is clear under the amber line, amber to the red, red over it", () => {
    // After ["interpolate", ["linear"], ["elevation"]]: height, colour, ...
    const stops = hazardColours({ warning_from_ft: 4500, caution_from_ft: 3500 }).slice(3);
    expect(stops[2]).toBeCloseTo(3500 * M_PER_FT - 1);
    expect(stops[3]).toBe("transparent");
    expect(stops[4]).toBeCloseTo(3500 * M_PER_FT);
    expect(stops[8]).toBeCloseTo(4500 * M_PER_FT + 1);
  });
});
