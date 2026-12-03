// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest";
import { drapeSize, mapPixelRatio } from "./softwareGl";

/** A WebGL context whose renderer is `renderer`, refused where `caveat`
 *  is asked and `refused` is set. */
function fakeGl(renderer: string, refused = false) {
  const gl = {
    getExtension: (name: string) => (name === "WEBGL_debug_renderer_info" ? { UNMASKED_RENDERER_WEBGL: 1 } : null),
    getParameter: () => renderer,
  };
  vi.spyOn(HTMLCanvasElement.prototype, "getContext").mockImplementation(((_kind: string, attrs?: WebGLContextAttributes) =>
    refused && attrs?.failIfMajorPerformanceCaveat ? null : gl) as never);
}

async function asked() {
  vi.resetModules();
  return (await import("./softwareGl")).softwareGl();
}

describe("whether WebGL is drawn without a graphics chip", () => {
  afterEach(() => vi.restoreAllMocks());

  it("names Chrome's SwiftShader software, which the caveat lets through", async () => {
    fakeGl("ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (LLVM 10.0.0)), SwiftShader driver)");
    expect(await asked()).toBe(true);
  });

  it("takes a context refused for a major performance caveat as software", async () => {
    fakeGl("ANGLE (Apple, ANGLE Metal Renderer: Apple M4)", true);
    expect(await asked()).toBe(true);
  });

  it("leaves a graphics chip's renderer moving", async () => {
    fakeGl("ANGLE (Apple, ANGLE Metal Renderer: Apple M4)");
    expect(await asked()).toBe(false);
  });
});

/** A map whose terrain is just set, as MapLibre makes it: a mesh of 128,
 *  its drape twice the 512 px tile, drawn at `ratio` pixels a point. */
const raisedMap = (ratio = 0.54) => ({
  terrain: { meshSize: 128, qualityFactor: 2, tileManager: { tileSize: 512 } },
  painter: { renderToTexture: { rttSize: 1024 } },
  getPixelRatio: () => ratio,
});

async function coarsened(renderer: string, ratio?: number) {
  fakeGl(renderer);
  vi.resetModules();
  const { coarseGroundOnSoftware } = await import("./softwareGl");
  const map = raisedMap(ratio);
  // Twice, as a second effect run would: the same drape both times.
  coarseGroundOnSoftware(map as never);
  coarseGroundOnSoftware(map as never);
  return map;
}

const SWIFTSHADER = "ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (LLVM 10.0.0)), SwiftShader driver)";

describe("the 3D ground on a software renderer", () => {
  afterEach(() => vi.restoreAllMocks());

  it("is a coarser mesh draped at the pixels a desktop's window shows of a tile", async () => {
    const map = await coarsened(SWIFTSHADER);
    expect(map.terrain).toMatchObject({ meshSize: 32, qualityFactor: 1 });
    expect(map.painter.renderToTexture.rttSize).toBe(256);
  });

  it("keeps a phone's drape at the tile's own size", async () => {
    expect((await coarsened(SWIFTSHADER, 1)).painter.renderToTexture.rttSize).toBe(512);
  });

  it("is MapLibre's own on a graphics chip", async () => {
    expect(JSON.stringify(await coarsened("ANGLE (Apple, ANGLE Metal Renderer: Apple M4)"))).toBe(JSON.stringify(raisedMap()));
  });
});

describe("the drape's size", () => {
  it("is the nearest power of two to the device pixels of a tile, never above the tile", () => {
    expect(drapeSize(512, 0.54)).toBe(256);
    expect(drapeSize(512, 0.95)).toBe(512);
    expect(drapeSize(512, 2)).toBe(512);
    expect(drapeSize(512, 0.3)).toBe(128);
  });
});

describe("the map's pixel ratio", () => {
  it("is the device's own with a graphics chip", () => {
    expect(mapPixelRatio(1280, 800, 2, false)).toBe(2);
  });

  it("keeps a software renderer's frame to about 300,000 pixels, never above the device's", () => {
    expect(mapPixelRatio(1280, 800, 1, true)).toBeCloseTo(0.54, 2);
    expect(mapPixelRatio(393, 760, 1, true)).toBe(1);
    expect(mapPixelRatio(393, 760, 3, true)).toBeCloseTo(1.0, 1);
    expect(mapPixelRatio(0, 0, 2, true)).toBe(2);
  });
});
