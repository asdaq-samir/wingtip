import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import type { APIRequest, APIRequestContext, APIResponse } from "@playwright/test";
import { DEVELOPER, DEVELOPER_STATE, signInByApi } from "./emailSignIn";

/*
 * One account a worker, put back to the setup's start before each test
 * (docs/CI.md, "The same test, alone and on the Mac"). Every spec ran as
 * developer@example.com on one Postgres, two workers at once on CI and
 * up to nine on the Mac, so a test that set Home, a number or a record
 * on it changed what the next one, on any worker, opened with; and the
 * failure it caused passed when run alone (repro.sh, branch-specs.sh),
 * since alone there was no test before it. Specs fenced the account off
 * one write at a time (oneSearch's ownHomeBase, flight-plan's "whatever
 * the shared developer account kept", auth.setup's blankHomeBase); here
 * no write outlives its test, whether its spec fenced it or not.
 */

/** How many workers have an address of their own: docker-compose.yml's
 *  APP_DEVELOPER_EMAILS lists developer-1 to developer-15 beside the
 *  setup's developer@example.com (worker 0's). A worker past them, or a
 *  stack from before the list, runs as the setup's developer, said once. */
const WORKER_ADDRESSES = 16;

/** The address the worker at `index` (Playwright's parallelIndex, kept
 *  when a worker restarts after a failure) runs as. */
function developerFor(index: number): string {
  return index === 0 ? DEVELOPER : `developer-${index}@example.com`;
}

type Saved = { cookies: unknown[]; origins: { origin: string; localStorage: { name: string; value: string }[] }[] };

async function me(api: APIRequestContext): Promise<{ email?: string; developer?: boolean } | null> {
  const answer = await api.get("/api/me");
  return answer.ok() ? ((await answer.json()) as { email?: string; developer?: boolean }) : null;
}

/** The session file the worker at `index` opens: the setup's for worker
 *  0, else its own address's, signed in once by its emailed link and kept
 *  on the Mac while the gateway still takes it (the 60 links an hour an
 *  address, as auth.setup keeps the developer's). The page's storage is
 *  the setup's, so each starts the same. */
export async function workerSession(request: APIRequest, index: number, baseURL: string): Promise<string> {
  if (index === 0) return DEVELOPER_STATE;
  if (index >= WORKER_ADDRESSES) return shared(`worker ${index} has no address of its own (${WORKER_ADDRESSES} listed)`);
  const address = developerFor(index);
  const file = DEVELOPER_STATE.replace(/\.json$/, `-${index}.json`);
  if (!process.env.GITHUB_ACTIONS && existsSync(file)) {
    const kept = await request.newContext({ baseURL, storageState: file });
    const who = await me(kept).catch(() => null);
    await kept.dispose();
    if (who?.email === address && who.developer) {
      // Its session kept, its page storage the setup's of this run: the
      // kept file's is for the origin of the run that wrote it, and
      // branch-specs.sh serves each run on a port of its own, so its pages
      // started with nothing kept and the first flight's welcome over
      // the map (2 of 8 runs of a spec on worker 1, 2026-12-03).
      const setup = JSON.parse(readFileSync(DEVELOPER_STATE, "utf8")) as Saved;
      const kept = JSON.parse(readFileSync(file, "utf8")) as Saved;
      writeFileSync(file, JSON.stringify({ ...kept, origins: setup.origins }));
      return file;
    }
  }
  // A stack from before the list is not asked again for an hour: each
  // try is a link, of the 200 an hour the gateway takes from this caller.
  const refused = `${file}.refused`;
  const notDeveloper = `${address} is not a developer on this stack (docker-compose.yml's APP_DEVELOPER_EMAILS)`;
  if (!process.env.GITHUB_ACTIONS && existsSync(refused) && Date.now() - statSync(refused).mtimeMs < 3_600_000) return shared(notDeveloper);
  const api = await request.newContext({ baseURL });
  try {
    await signInByApi(api, address);
    const who = await me(api);
    if (!who?.developer) {
      mkdirSync(dirname(file), { recursive: true });
      writeFileSync(refused, "");
      return shared(notDeveloper);
    }
    const setup = JSON.parse(readFileSync(DEVELOPER_STATE, "utf8")) as Saved;
    const state = (await api.storageState()) as Saved;
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, JSON.stringify({ ...state, origins: setup.origins }));
    return file;
  } finally {
    await api.dispose();
  }
}

let said = false;
function shared(why: string): string {
  if (!said) console.warn(`e2e: ${why}; this worker runs as ${DEVELOPER}, shared with worker 0`);
  said = true;
  return DEVELOPER_STATE;
}

/** The session's XSRF-TOKEN, as the app echoes it on a write. */
async function xsrf(api: APIRequestContext): Promise<Record<string, string>> {
  const token = (await api.storageState()).cookies.find((c) => c.name === "XSRF-TOKEN")?.value;
  return token ? { "X-XSRF-TOKEN": decodeURIComponent(token) } : {};
}

/** The records a test can leave on the account, each listed by its GET
 *  and removed by id (the gateway's openapi.json). */
const RECORDS = ["/api/flights", "/api/aircraft", "/api/logbook"];

/**
 * The account in `file` put back as the setup leaves it, a new pilot's:
 * no home base or number, no photo, no flight, airplane or logbook entry.
 * Only what is there is written, so a test after a clean one costs the
 * four reads (about 30 ms on the Mac's stack).
 */
export async function resetAccount(request: APIRequest, file: string, baseURL: string) {
  const api = await request.newContext({ baseURL, storageState: file });
  try {
    const pilot = (await me(api)) as { phone?: string | null; homeBase?: string | null; avatarUrl?: string | null } | null;
    if (!pilot) return;
    const headers = await xsrf(api);
    const writes: Promise<APIResponse>[] = [];
    if (pilot.phone || pilot.homeBase) writes.push(api.put("/api/me/contact", { data: { phone: "", homeBase: "" }, headers }));
    if (pilot.avatarUrl) writes.push(api.delete("/api/me/avatar", { headers }));
    for (const path of RECORDS) {
      const listed = await api.get(path);
      if (!listed.ok()) continue;
      for (const { id } of (await listed.json()) as { id: number }[]) writes.push(api.delete(`${path}/${id}`, { headers }));
    }
    for (const answer of await Promise.all(writes))
      if (answer.status() >= 300) throw new Error(`the account's reset: ${answer.url()} answered ${answer.status()}`);
  } finally {
    await api.dispose();
  }
}
