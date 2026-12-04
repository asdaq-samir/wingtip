// The browser specs that run with no stack (E2E_NO_STACK, e2e/noStack.ts;
// docs/CI.md, "No-stack specs"), worked out from the specs themselves, never
// a list kept by hand: a spec whose top-level test.beforeEach asks the
// planner fixture (`planner.routes()` and its kind), or answered from its
// HARs (`test.use({ har: true })`), is on recordings, unless
// it signs a pilot in by the emailed link (the stack's inbox), and its tests
// not tagged @e2e run with no stack; its @e2e journeys and every other spec
// stay on the stack.
//
//   node scripts/recorded-specs.mjs [e2e/a.spec.ts[:line] ...]  those of these (or all) on recordings
//   node scripts/recorded-specs.mjs --stack-grep           Playwright's --grep-invert for the stack's
//                                                           run: the no-stack tests, left to e2e-recorded
// Run from apps/web.
import { readdirSync, readFileSync } from "node:fs";

/** A top-level beforeEach, to the end of its statement, that asks the planner fixture. */
const ON_RECORDINGS = /^test\.beforeEach\((?:(?!^\S)[\s\S])*?\bplanner\.[a-zA-Z]+\(/m;

const all = readdirSync("e2e")
  .filter((f) => f.endsWith(".spec.ts"))
  .map((f) => `e2e/${f}`)
  .sort();
/** A spec answered from its own HARs (e2e/test.ts's `har`; docs/CI.md, "HAR specs"). */
const ON_HAR = /^test\.use\(\{[^}]*\bhar: true\b/m;
/** A spec that signs a pilot in by the emailed link needs the stack's inbox. */
const BY_EMAIL = /\b(signInByEmail|signInByApi|openLinkFor)\(/;
const recorded = all.filter((f) => {
  const spec = readFileSync(f, "utf8");
  return (ON_RECORDINGS.test(spec) || ON_HAR.test(spec)) && !BY_EMAIL.test(spec);
});

const args = process.argv.slice(2);
if (args[0] === "--stack-grep") {
  // A test's grep title is its project, its file (from e2e/), its describes,
  // its title and its tags, joined by spaces.
  const names = recorded.map((f) => f.slice("e2e/".length).replace(/[.]/g, "\\."));
  console.log(`(?:^|[ /])(?:${names.join("|")})(?= )(?!.*@e2e)`);
} else {
  // Each spec asked as it was asked (a line kept: e2e/tabs.spec.ts:25), from apps/web.
  const on = new Set(recorded);
  const asked = args.map((a) => a.replace(/^apps\/web\//, "")).map((a) => (a.startsWith("e2e/") ? a : `e2e/${a}`));
  console.log((args.length ? asked.filter((a) => on.has(a.replace(/(:\d+)+$/, ""))) : recorded).join("\n"));
}
