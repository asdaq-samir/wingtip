// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { AirplaneFacts } from "./AirplaneFacts";
import { compactWeight, shortWeight } from "./shortWeight";
import type { AircraftRegistration } from "../../lib/api/types";

afterEach(cleanup);

const record = {
  n_number: "N654FL",
  manufacturer: "Piper",
  model: "PA-28-140",
  // As the planner sends them (the engine's airplane_short_type).
  make_short: "Piper",
  model_short: "PA-28",
  year: 1971,
  seats: 4,
  engines: 1,
  status: "Valid",
  standing: "valid",
  owner: "Jane Q Pilot",
} as AircraftRegistration;

const fact = (id: string) => screen.queryByTestId(`facts-${id}`)?.textContent ?? null;

describe("an airplane card's facts strip", () => {
  it("says the registry's type, year, seats, and engines, each under its name, its registration and owner left to its Registration section", () => {
    render(<AirplaneFacts record={record} testId="facts" />);
    expect(fact("make")).toBe("PiperPA-28"); // its maker the name, its model the value
    expect(fact("year")).toBe("Year1971");
    expect(fact("seats")).toBe("Seats4");
    expect(fact("engines")).toBe("Engines1");
    expect(fact("status")).toBeNull();
    expect(fact("owner")).toBeNull();
  });

  it("takes the FAA's reference model's seats and engines over the record's, and its weight class short", () => {
    render(<AirplaneFacts record={record} model={{ seats: 6, engines: 2, weight_class: "Up to 12,499 lb" } as never} testId="facts" />);
    expect(fact("seats")).toBe("Seats6");
    expect(fact("engines")).toBe("Engines2");
    expect(fact("weight")).toBe("Weight Class≤12.5k lb");
  });

  it("opens what Seats, Engines and Weight mean for flying it, a few words and the rule's section each, the engine's", async () => {
    // A Baron's figures as ACFTREF and ENGINE.txt give them: six seats, two 300 hp pistons, class 1.
    const baron = {
      ...record,
      aircraft_type: "Fixed wing multi engine",
      engine_type: "Reciprocating",
      horsepower: 300,
    } as AircraftRegistration;
    render(<AirplaneFacts record={baron} model={{ seats: 6, engines: 2, weight_class: "Up to 12,499 lb" } as never} testId="facts" />);
    expect(fact("engines")).toBe("Engines2 Piston");
    fireEvent.click(screen.getByTestId("facts-engines-open"));
    const engines = await screen.findByTestId("facts-engines-means");
    expect(engines.textContent).toBe("Multi-engine rating to fly it · §61.31(d)High-performance endorsement · §61.31(f)");
    fireEvent.click(screen.getByTestId("facts-weight-open"));
    const weight = (await screen.findByTestId("facts-weight-means")).textContent;
    expect(weight).toMatch(/^FAA weight class: up to 12,499 lb/);
    expect(weight).toContain("Within BasicMed's 12.5k lb · §61.113(i)");
    fireEvent.click(screen.getByTestId("facts-seats-open"));
    expect((await screen.findByTestId("facts-seats-means")).textContent).toContain("BasicMed allows its seats · §61.113(i)");
  });

  it("gives a fact no tip where its figures decide nothing, as a helicopter's engines", () => {
    render(<AirplaneFacts record={{ ...record, aircraft_type: "Rotorcraft" } as AircraftRegistration} testId="facts" />);
    expect(screen.queryByTestId("facts-engines-open")).toBeNull();
    expect(screen.getByTestId("facts-seats-open")).toBeTruthy();
  });

  it("keeps to five facts, Engines giving way to who flies it, and gives traffic's ICAO address", () => {
    render(
      <AirplaneFacts
        record={null}
        type="Airbus A-350-1000"
        year="2019"
        operator="Qatar Airways"
        traffic={{ address: "06a1e7" }}
        testId="facts"
      />,
    );
    expect(fact("make")).toBe("AirbusA-350-1000");
    expect(fact("operator")).toBe("OperatorQatar Airways");
    expect(fact("engines")).toBeNull();
    expect(fact("address")).toBe("ICAO Address06a1e7");
    expect(screen.getByTestId("facts").children).toHaveLength(4);
  });

  it("writes every weight class short", () => {
    expect(shortWeight("Up to 12,499 lb")).toBe("≤12.5k lb");
    expect(shortWeight("12,500 to 19,999 lb")).toBe("12.5k–20k lb");
    expect(shortWeight("20,000 lb and over")).toBe("≥20k lb");
    expect(shortWeight("UAV up to 55 lb")).toBe("≤55 lb");
    expect(shortWeight(null)).toBeNull();
  });

  it("writes a weight in full under 10,000 lb, in thousands to 199,999 lb and in short tons from 200,000 lb", () => {
    expect(compactWeight(2450)).toBe("2,450 lb");
    expect(compactWeight(9999)).toBe("9,999 lb");
    expect(compactWeight(10_000)).toBe("10k lb");
    expect(compactWeight(12_500)).toBe("12.5k lb");
    expect(compactWeight(199_000)).toBe("199k lb");
    expect(compactWeight(200_000)).toBe("100 tons");
    expect(compactWeight(500_000)).toBe("250 tons");
  });

  it("names a bare type code Model, and draws nothing with nothing to say", () => {
    render(<AirplaneFacts record={null} type="A321" year="2019" testId="facts" />);
    expect(fact("make")).toBe("ModelA321");
    expect(fact("year")).toBe("Year2019");
    expect(fact("owner")).toBeNull();
    cleanup();
    render(<AirplaneFacts record={null} testId="facts" />);
    expect(screen.queryByTestId("facts")).toBeNull();
  });
});
