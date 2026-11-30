import { readFileSync } from "node:fs";
import type { BrowserContext, Request } from "@playwright/test";

/*
 * A failed CI test's network, answered again with no stack behind it
 * (scripts/dev/repro.sh; docs/CI.md, "Reproducing a failure"). Playwright's
 * routeFromHAR answers only a request whose URL it recorded exactly, and a
 * map asks by where it is looking and when: the tiles of a view a frame
 * off, the airports in a box a pixel wider, the airspace ahead of an
 * airplane a second further on. The first replay of terrain.spec:82 (run
 * 46429885702) missed 101 of 612 requests so, and the page took another
 * path than CI's. So here a request is answered, in order of likeness, by
 * the same URL (its recorded answers in turn, as the page had them over
 * time, and a range by the same range), else the same path with any
 * query, else the same shape (each run of digits in the path any
 * number: a tile of the same layer and zoom's neighbours). Only what no
 * recording resembles fails, as a network error.
 */

type Entry = {
  request: { method: string; url: string; headers: { name: string; value: string }[] };
  response: {
    status: number;
    headers: { name: string; value: string }[];
    content: { text?: string; encoding?: string; mimeType?: string };
  };
};

const shape = (path: string) => path.replace(/\d+/g, "#");
const header = (headers: { name: string; value: string }[], name: string) =>
  headers.find((h) => h.name.toLowerCase() === name)?.value ?? "";

/** The recorded answers, looked up by URL, then path, then shape. */
function index(entries: Entry[]) {
  const by = { url: new Map<string, Entry[]>(), path: new Map<string, Entry[]>(), shape: new Map<string, Entry[]>() };
  const add = (map: Map<string, Entry[]>, key: string, e: Entry) => map.set(key, [...(map.get(key) ?? []), e]);
  for (const e of entries) {
    if (e.response.status <= 0) continue; // aborted on CI too: nothing to answer with
    const url = new URL(e.request.url);
    add(by.url, `${e.request.method} ${url.href}`, e);
    add(by.path, `${e.request.method} ${url.origin}${url.pathname}`, e);
    add(by.shape, `${e.request.method} ${url.origin}${shape(url.pathname)}`, e);
  }
  return by;
}

/** Every request but the page's own (`skip`) answered from the HAR at `path`. */
export async function replayHar(context: BrowserContext, path: string, skip: RegExp) {
  const by = index((JSON.parse(readFileSync(path, "utf8")) as { log: { entries: Entry[] } }).log.entries);
  const turn = new Map<string, number>();
  const pick = (request: Request): Entry | undefined => {
    const url = new URL(request.url());
    const method = request.method();
    const exact = by.url.get(`${method} ${url.href}`);
    if (exact) {
      const range = request.headers()["range"] ?? "";
      const ranged = exact.filter((e) => header(e.request.headers, "range") === range);
      const list = ranged.length ? ranged : exact;
      const key = `${method} ${url.href} ${range}`;
      const n = turn.get(key) ?? 0;
      turn.set(key, n + 1);
      return list[Math.min(n, list.length - 1)];
    }
    return (
      by.path.get(`${method} ${url.origin}${url.pathname}`)?.at(-1) ?? by.shape.get(`${method} ${url.origin}${shape(url.pathname)}`)?.[0]
    );
  };
  await context.route(skip, async (route) => {
    const e = pick(route.request());
    if (!e) return route.abort("internetdisconnected");
    const { text = "", encoding } = e.response.content;
    const headers = Object.fromEntries(
      e.response.headers
        .filter((h) => !/^(content-length|content-encoding|transfer-encoding)$/i.test(h.name))
        .map((h) => [h.name, h.value]),
    );
    await route.fulfill({ status: e.response.status, headers, body: Buffer.from(text, encoding === "base64" ? "base64" : "utf8") });
  });
}
