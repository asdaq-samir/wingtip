import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import { dirname } from "node:path";
import { test as setup } from "@playwright/test";
import { DEVELOPER, DEVELOPER_STATE, blankHomeBase, signInByApi } from "./emailSignIn";
import { NO_STACK_SESSION } from "./fixtures/gateway";
import { noTips } from "./helpers";
import { NO_STACK } from "./noStack";

/** What `fill` leaves in a page's localStorage, run against an empty one:
 *  the suite's starting storage written by the same helpers a spec runs in
 *  its page, so there is one home for each key. */
function storageAfter(fill: () => void): { name: string; value: string }[] {
  const kept = new Map<string, string>();
  const storage = { getItem: (k: string) => kept.get(k) ?? null, setItem: (k: string, v: string) => void kept.set(k, String(v)) };
  const had = Object.getOwnPropertyDescriptor(globalThis, "localStorage");
  Object.defineProperty(globalThis, "localStorage", { value: storage, configurable: true });
  try {
    fill();
  } finally {
    if (had) Object.defineProperty(globalThis, "localStorage", had);
    else delete (globalThis as { localStorage?: unknown }).localStorage;
  }
  return [...kept].map(([name, value]) => ({ name, value }));
}

/**
 * The session the rest of the suite runs as (playwright.config.ts's
 * "setup" project): developer@example.com signed in by its emailed link,
 * by API, with no page. Signed in from the page it waited on the map and
 * the console's sheet to settle, which on a loaded runner ran out and
 * held every project of its shard (CI audit 2026-11-23, M6); the sign-in
 * as a pilot makes it, and the developer's landing in dev mode, are
 * signin.spec's.
 */
setup("the developer's session, signed in by its emailed link", async ({ request, baseURL, playwright, browser }) => {
  // On the Mac a session still good from the last run is kept: each run
  // asked a new link, and a day's runs met the gateway's 60 links an hour
  // (429s, 2026-11-30). CI's stack is new each run, so it always signs in.
  // A replay (scripts/dev/repro.sh) has no gateway to sign in to: the
  // HAR answers as the signed-in developer, so only the page's storage is
  // set.
  // With no stack (e2e/noStack.ts) the recorded gateway signs in whoever
  // carries its session cookie: written here, nothing asked.
  const replay = !!process.env.E2E_REPLAY || NO_STACK;
  const kept =
    replay || process.env.GITHUB_ACTIONS || !existsSync(DEVELOPER_STATE)
      ? null
      : await playwright.request.newContext({ baseURL, storageState: DEVELOPER_STATE });
  const me = kept && (await kept.get("/api/me"));
  const api = me && me.ok() && ((await me.json()) as { email?: string }).email === DEVELOPER ? kept! : request;
  if (api === request && !replay) await signInByApi(request, DEVELOPER);
  // No home airport, as a new account has none. The developer's account
  // lives on in the stack's Postgres from run to run, and a spec of old
  // set Home on it (KMSN), which the page then brought to every spec's
  // device (lib/homeAirport). A spec that wants Home keeps its own to its
  // page (oneSearch's ownHomeBase).
  if (!replay) await blankHomeBase(api);
  const host = new URL(baseURL!).hostname;
  const signedIn = { ...NO_STACK_SESSION, domain: host, path: "/", expires: -1, httpOnly: true, secure: false, sameSite: "Lax" as const };
  const state = NO_STACK ? { cookies: [signedIn] } : replay ? { cookies: [] } : await api.storageState();
  const localStorage = storageAfter(() => {
    // The first flight's welcome and FPL tip (lib/firstRunTips) seen: over
    // the map they take the click a spec meant for it. first-flight.spec
    // offers them afresh.
    noTips();
    // With no stack, the session's mark the page turns into its cookie
    // (e2e/noStack.ts): WebKit drops a stored cookie for "localhost".
    if (NO_STACK) globalThis.localStorage.setItem(NO_STACK_SESSION.name, NO_STACK_SESSION.value);
    // FPL's fields opened at first (ProceduresRoute's fieldsOpenAtFirst):
    // the specs work on their runways and procedures; route-fields.spec
    // folds them as a pilot sees them.
    globalThis.localStorage.setItem("wingtip.fieldsOpen", "1");
  });
  // No airplane picked, as a pilot starts (the owner, 2026-11-09: nothing
  // assumes one): a spec that reads an airplane's times, fuel or figures
  // picks it itself (helpers' pickAirplane).
  mkdirSync(dirname(DEVELOPER_STATE), { recursive: true });
  writeFileSync(DEVELOPER_STATE, JSON.stringify({ ...state, origins: [{ origin: new URL(baseURL!).origin, localStorage }] }));
  // What draws the run's WebGL, and on how many cores, in its log: a map
  // or 3D spec's pace is SwiftShader's on CI's runner and in the Mac's
  // containers alike, its cores what differ (scripts/dev/branch-specs.sh's
  // --cpu-gl; docs/LOCAL-DEV.md, "Browser specs like CI's").
  const blank = await browser.newPage();
  const gl = await blank.evaluate(() => {
    const context = document.createElement("canvas").getContext("webgl");
    const info = context?.getExtension("WEBGL_debug_renderer_info");
    return info ? String(context!.getParameter(info.UNMASKED_RENDERER_WEBGL)) : "no WebGL";
  });
  await blank.close();
  console.log(`e2e: WebGL by ${gl}, on ${availableParallelism()} cores`);
});
