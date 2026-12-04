import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { join } from "node:path";
import type { APIResponse, Request, Route } from "@playwright/test";
import { answering, asRecorded, HAR_DIR, HAR_UPDATE, type Content, type Entry } from "./har";

/* A `har` spec's route.fetch() (e2e/har.ts; docs/CI.md, "HAR specs"), beside
 * har.ts for its size: the spec's own "change part of it" code as it was,
 * on an answer recorded with the rest of its HAR. */

const contextOf = (request: Request) => {
  try {
    return request.frame().page().context();
  } catch {
    return undefined; // a service worker's ask: no page of a spec's
  }
};
const bodyOf = (content: Content & { text?: string; encoding?: string }) =>
  content._file
    ? readFileSync(join(HAR_DIR, content._file))
    : Buffer.from(content.text ?? "", content.encoding === "base64" ? "base64" : "utf8");

/**
 * route.fetch() for a spec that changes part of an answer on its way to the
 * page, whose own fetch goes from Node to the network, past every route and
 * so past the HAR. Recording (HAR_UPDATE), it is route.fetch of the ask as
 * the HARs key it, its answer kept in the test's HAR as Playwright keeps
 * one of Node's (an `_apiRequest` entry, its body in the store), beside the
 * page's changed copy. Replaying, it is that answer, found as the HAR
 * fixture finds the page's: the ask as recorded (asRecorded), then its
 * method, URL and, for a POST, body; a page's unchanged answer to the same
 * ask does as well. One no HAR holds fails the test, named. Outside a `har`
 * spec it is route.fetch.
 */
export async function harFetch(route: Route, options: { url?: string } = {}): Promise<APIResponse> {
  const request = route.request();
  const context = contextOf(request);
  const kept = context && answering.get(context);
  if (!kept) return route.fetch(options);
  const method = request.method();
  const url = asRecorded(options.url ?? request.url(), method, kept.har);
  if (HAR_UPDATE) {
    const answer = await route.fetch({ url });
    kept.fetched.push(await entryOf(request, method, url, answer, kept.folder));
    return answer;
  }
  const posted = request.postDataBuffer();
  const samePost = (e: Entry) => method !== "POST" || !posted || !e.request.postData || bodyOf(e.request.postData).equals(posted);
  const found = kept.har.entries
    .filter((e) => e.request.method === method && e.request.url === url && !e._wasFulfilled && samePost(e))
    .sort((a, b) => Number(!!b._apiRequest) - Number(!!a._apiRequest))[0];
  if (!found) {
    kept.unrecorded.push(`${method} ${url} (route.fetch)`);
    throw new Error(`Not in its HARs: ${method} ${url}, asked by the spec's harFetch`);
  }
  return route.fetch({ url: await served(found.response), maxRedirects: 0 });
}

/** The ask and its answer as a HAR entry, as Playwright's recorder writes
 *  one (its body a file by its SHA-1, which scrub moves into the store). */
async function entryOf(request: Request, method: string, url: string, answer: APIResponse, folder: string): Promise<Entry> {
  mkdirSync(folder, { recursive: true });
  const keep = (body: Buffer | null, type = "") => {
    if (!body?.length) return {};
    const name = `${createHash("sha1").update(body).digest("hex")}.${type.includes("json") ? "json" : "dat"}`;
    writeFileSync(join(folder, name), body);
    return { _file: name };
  };
  const asked = request.headers()["content-type"];
  const posted = request.postDataBuffer();
  const type = answer.headers()["content-type"] ?? "";
  return {
    _apiRequest: true,
    request: {
      method,
      url,
      headers: asked ? [{ name: "content-type", value: asked }] : [],
      ...(posted && { postData: { mimeType: asked ?? "", ...keep(posted, asked) } }),
    },
    response: { status: answer.status(), headers: answer.headersArray(), content: { mimeType: type, ...keep(await answer.body(), type) } },
  };
}

/* The recorded answer handed back as Playwright's own APIResponse, from a
 * server of this worker's, each answer once: route.fulfill({ response })
 * reads the status, headers and body only from a real one, and no stock way
 * makes one from a HAR (routeFromHAR answers only the browser's asks; an
 * APIRequestContext has no HAR). */
const held = new Map<string, Entry["response"]>();
let server: Promise<string> | undefined;
function served(response: Entry["response"]) {
  server ??= new Promise((resolve) => {
    const answers = createServer((ask, reply) => {
      const { status, headers, content } = held.get(ask.url!)!;
      held.delete(ask.url!);
      // The body as stored, whole and unpacked.
      const kept = headers.filter((h) => !/^(content-length|content-encoding|transfer-encoding)$/i.test(h.name));
      reply
        .writeHead(
          status,
          kept.flatMap((h) => [h.name, h.value]),
        )
        .end(bodyOf(content));
    }).unref();
    answers.listen(0, "127.0.0.1", () => resolve(`http://127.0.0.1:${(answers.address() as AddressInfo).port}`));
  });
  const id = `/${held.size}-${Date.now()}-${Math.random().toString(36).slice(2)}`;
  held.set(id, response);
  return server.then((at) => at + id);
}
