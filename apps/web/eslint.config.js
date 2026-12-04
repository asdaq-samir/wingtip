import js from "@eslint/js";
import reactHooks from "eslint-plugin-react-hooks";
import reactRefresh from "eslint-plugin-react-refresh";
// The maintained fork of eslint-plugin-jsx-a11y (the same rules, as
// jsx-a11y-x/...), which runs on ESLint 10; the original stops at 9.
import jsxA11y from "eslint-plugin-jsx-a11y-x";
import vitest from "@vitest/eslint-plugin";
import playwright from "eslint-plugin-playwright";
import testingLibrary from "eslint-plugin-testing-library";
import { defineConfig } from "eslint/config";
import globals from "globals";
import tseslint from "typescript-eslint";

// The bans, each saying which stock part to use.
const STOCK_BANS = [
  {
    selector: "JSXOpeningElement[name.name='button']",
    message: "A raw <button>: use components/ui's Button (stock, with its own states and focus; decision 0016).",
  },
  {
    selector: "JSXOpeningElement[name.name='details']",
    message: "A raw <details>: use components/ui's Collapsible or Accordion (decision 0016).",
  },
  {
    selector: "JSXAttribute[name.name='role'][value.value='alert']",
    message: 'A hand-set role="alert": show the problem where it happens with lib/problems and components/ui\'s Alert.',
  },
];
// The engine's geodesic rules are reached through a Geo (lib/geo), which
// useGeo() gives as null until the engine's .wasm is there: so a part that
// draws before then is a type error, not a throw on the phone (five such
// callers were found at run time, e385bb20f and f13ad6cb4). These keep the
// null from being asserted away, and the rules from being asked past it.
const GEO_BANS = [
  {
    selector: "TSNonNullExpression > CallExpression[callee.name='useGeo']",
    message: "useGeo() is null until the engine is loaded: draw without the figure until then, never `useGeo()!` (lib/geo).",
  },
  {
    selector: "TSAsExpression > CallExpression[callee.name='useGeo']",
    message: "useGeo() is null until the engine is loaded: draw without the figure until then, never cast it (lib/geo).",
  },
  {
    selector: "CallExpression[callee.name='callEngine'][arguments.0.value=/^(distance_nm|bearing_deg|great_circles|destination)$/]",
    message: "A geodesic rule asked past lib/geo: use its Geo (useGeo, geoLoaded), which exists only once the engine is loaded.",
  },
];
// The hand-built parts the simplicity audit of 2026-11-12 kept, each where
// no stock part does the job: the route box (RouteBox.tsx, an editable row
// of route pills with inline arrows no combobox draws), the map's control
// group (MapControls.tsx, one glass group of ghost buttons over the map,
// Apple Maps' own), the listening pill (RadioLayer.tsx, the mic that widens
// into live words, the owner's pick of 2026-11-09) and the scale bar
// (ZoomBanner.tsx, drawn to the map's zoom).
const HAND_BUILT_KEPT = [
  "src/features/route/RouteBox.tsx",
  "src/components/MapControls.tsx",
  "src/components/RadioLayer.tsx",
  "src/components/ZoomBanner.tsx",
];
// A sleep made by hand: `await new Promise(...setTimeout...)`, or a promise
// that is only a timer. A cap on a wait, raced beside it in Promise.race's
// list, is not one. Each sleep is found once: the first misses what the
// second finds.
const HAND_SLEEPS = [
  "AwaitExpression > NewExpression[callee.name='Promise'] :not(ArrowFunctionExpression) > CallExpression:matches([callee.name='setTimeout'], [callee.property.name='setTimeout'])",
  "NewExpression[callee.name='Promise']:not(ArrayExpression > *) > ArrowFunctionExpression > CallExpression:matches([callee.name='setTimeout'], [callee.property.name='setTimeout'])",
];

// The patterns that made the browser specs flaky, kept out for good (CI audit
// 2026-11-23; docs/CI.md, "Flaky tests"): a wait whose failure is swallowed
// passes on a page that never came, and polls nested in polls or a screenshot
// taken in a poll multiply their own timeouts.
const FLAKY_BANS = [
  {
    selector:
      "CallExpression[callee.property.name='catch'][callee.object.callee.name=/^wait/], CallExpression[callee.property.name='catch'][callee.object.callee.property.name=/^wait/]",
    message:
      "A wait's failure swallowed (`.catch(() => {})` on a wait*): it passes on a page that never came. Assert the state, or let the wait fail.",
  },
  {
    selector: "CallExpression[callee.property.name='toPass'] CallExpression[callee.object.name='expect'][callee.property.name='poll']",
    message: "expect.poll inside toPass: two retry loops in one, each with its own timeout. Use one of them.",
  },
  {
    selector: "CallExpression[callee.object.name='expect'][callee.property.name='poll'] CallExpression[callee.property.name='screenshot']",
    message: "A screenshot inside expect.poll: a picture per retry, slow and never the same twice. Use toHaveScreenshot, or settle first.",
  },
];

export default defineConfig(
  // No warnings (the owner's rule): a disable comment that disables
  // nothing is an error, and the lint runs with --max-warnings 0, so a
  // rule a plugin's preset sets to "warn" fails it too.
  { linterOptions: { reportUnusedDisableDirectives: "error" } },
  { ignores: ["dist", "node_modules", "playwright-report", "test-results", "src/lib/api/schema.d.ts", "src/lib/engine/contract.ts"] },
  {
    files: ["**/*.{ts,tsx}"],
    extends: [
      js.configs.recommended,
      ...tseslint.configs.recommended,
      reactHooks.configs.flat["recommended-latest"],
      jsxA11y.configs.recommended,
    ],
    languageOptions: { ecmaVersion: 2022, globals: globals.browser },
    plugins: { "react-refresh": reactRefresh },
    rules: {
      "react-refresh/only-export-components": ["error", { allowConstantExport: true }],
      // Test/setup files intentionally export non-component helpers
      // alongside components; the rule above is for app source only.

      // Matches this codebase's existing convention (Button.tsx,
      // usePlanState.ts) of destructuring a field out just to discard
      // it, prefixed with `_` to say so on purpose -- rather than
      // rewriting that pattern to please the linter.
      "@typescript-eslint/no-unused-vars": ["error", { argsIgnorePattern: "^_", varsIgnorePattern: "^_" }],
    },
  },
  // The layers (lib/ and hooks/ under components/, under the features, a
  // feature reached only through its index.ts) are dependency-cruiser's,
  // .dependency-cruiser.cjs.
  //
  // Stock components over hand-rolled ones (decision 0016; CLAUDE.md,
  // "Simplicity rules"): a control is components/ui's Button, a disclosure
  // its Collapsible or Accordion, a problem lib/problems' Alert, each with
  // the platform's own states, focus and announcements. Today's hand-built
  // ones are held in eslint-suppressions.json (ESLint's bulk suppressions:
  // an unused one fails the lint, so the list only shrinks;
  // `npx eslint --prune-suppressions` drops them). Never add to it to pass.
  {
    files: ["src/**/*.tsx"],
    ignores: ["src/components/ui/**", "src/**/*.test.tsx", ...HAND_BUILT_KEPT],
    rules: { "no-restricted-syntax": ["error", ...STOCK_BANS, ...GEO_BANS] },
  },
  // The kept hand-built parts above are out of the stock-component bans but
  // not the map-maths ones: they are held to GEO_BANS like every other file.
  { files: HAND_BUILT_KEPT, ignores: ["src/**/*.test.tsx"], rules: { "no-restricted-syntax": ["error", ...GEO_BANS] } },
  { files: ["src/**/*.ts"], ignores: ["src/lib/geo.ts", "src/**/*.test.ts"], rules: { "no-restricted-syntax": ["error", ...GEO_BANS] } },
  // The map's camera has one owner (lib/map/gl/camera, the flicker audit's
  // cause D): every mover asks it with an intent, none moves the map itself
  // (each holds it as `map`).
  // Kept out: the 3D view's tilt and the cockpit's and the replay's cameras,
  // which hold the map whole while they run (terrain/, replay/), and the
  // airport diagram's own map.
  {
    files: ["src/**/*.{ts,tsx}"],
    ignores: [
      "src/lib/map/gl/camera.ts",
      "src/features/plan-map/terrain/**",
      "src/features/replay/**",
      "src/components/ChartPages.tsx",
      "src/**/*.test.{ts,tsx}",
    ],
    rules: {
      "no-restricted-properties": [
        "error",
        ...["easeTo", "flyTo", "jumpTo", "fitBounds"].map((property) => ({
          object: "map",
          property,
          message:
            "Move the map through lib/map/gl/camera (pick, fit, follow, room), so a pick or a fit lands before a follow or the sheet moves it.",
        })),
      ],
    },
  },

  { files: ["e2e/**/*.ts", "**/*.test.ts", "**/*.test.tsx"], languageOptions: { globals: globals.node } },
  // The usual causes of a flaky test, caught as it is written (docs/CI.md,
  // "Flaky tests"). Vitest's own plugin (@vitest/eslint-plugin, which
  // replaced eslint-plugin-vitest) on the unit tests: its recommended
  // rules, and a test.only or describe.only fails the lint rather than
  // quietly running one test of the suite.
  {
    files: ["src/**/*.test.ts", "src/**/*.test.tsx"],
    plugins: { vitest },
    rules: {
      ...vitest.configs.recommended.rules,
      "vitest/no-focused-tests": "error",
      // expect(value, "what it is") is vitest's own way to name a check.
      "vitest/valid-expect": ["error", { maxArgs: 2 }],
      // A fixture's cases branch on their expected answer (null, or the
      // figures), and each branch asserts: not the skipped check this
      // rule is after.
      "vitest/no-conditional-expect": "off",
    },
  },
  // No sleep in a unit test either (the owner, 2026-11-30): a time slept
  // is short on a loaded runner and long everywhere else. Today's are held
  // in eslint-suppressions.json, which only shrinks (simplicity_ratchet.py's
  // web_test_sleeps).
  {
    files: ["src/**/*.test.ts", "src/**/*.test.tsx"],
    rules: {
      "no-restricted-syntax": [
        "error",
        ...HAND_SLEEPS.map((selector) => ({
          selector,
          message:
            "No sleep in a test: wait for the state (vi.waitFor, findBy…, expect.poll) or move time yourself (vi.useFakeTimers, vi.advanceTimersByTimeAsync), never a time slept.",
        })),
      ],
    },
  },
  // Testing Library's own rules for the files that render React: async
  // queries and events awaited, no side effects in waitFor, no real
  // waits for what findBy and waitFor wait on.
  {
    files: ["src/**/*.test.tsx"],
    ...testingLibrary.configs["flat/react"],
    rules: {
      ...testingLibrary.configs["flat/react"].rules,
      // A file that unstubs globals in its afterEach unmounts first, by
      // hand, since the setup's cleanup runs after the file's own hooks;
      // and a test that renders three ways unmounts between them.
      "testing-library/no-manual-cleanup": "off",
      // Style, not flakiness: which object a query is read from, how a
      // render's result is named, a node reached directly, an act() more
      // than needed. Each works the same in any order.
      "testing-library/prefer-screen-queries": "off",
      "testing-library/render-result-naming-convention": "off",
      "testing-library/no-node-access": "off",
      "testing-library/no-unnecessary-act": "off",
    },
  },
  // Playwright's own rules for the browser specs (eslint-plugin-playwright's
  // recommended set, and the ones that name a flake's usual cause as errors).
  // No-raw-locators and no-nth-methods stay off: the specs reach the map and
  // its canvas by structure. Today's hits are held in eslint-suppressions.json,
  // which only shrinks (never add to it to pass).
  {
    ...playwright.configs["flat/recommended"],
    files: ["e2e/**/*.ts"],
    languageOptions: {
      ...playwright.configs["flat/recommended"].languageOptions,
      parserOptions: { project: ["./tsconfig.e2e.json"], tsconfigRootDir: import.meta.dirname },
    },
    rules: {
      ...playwright.configs["flat/recommended"].rules,
      ...Object.fromEntries(
        [
          "prefer-web-first-assertions",
          "prefer-to-have-count",
          "prefer-to-have-length",
          "no-wait-for-timeout",
          "no-wait-for-selector",
          "no-networkidle",
          "no-force-option",
          "no-element-handle",
          "no-eval",
          "missing-playwright-await",
          "no-useless-await",
          "no-unsafe-references",
          "valid-expect-in-promise",
          "require-to-pass-timeout",
          "no-slowed-test",
          "prefer-native-locators",
        ].map((rule) => [`playwright/${rule}`, "error"]),
      ),
      // The preset's warnings, which --max-warnings 0 would fail: the three
      // small ones that name a real fault are errors (held below), the rest are
      // style or deliberate here (a spec skips itself by viewport, branches on
      // it and asserts in each branch; docs/CI.md) and stay off.
      "playwright/expect-expect": "error",
      "playwright/no-identical-title": "error",
      "playwright/prefer-locator": "error",
      "playwright/no-conditional-in-test": "off",
      "playwright/no-conditional-expect": "off",
      "playwright/no-skipped-test": "off",
      "playwright/no-duplicate-hooks": "off",
      "playwright/consistent-spacing-between-blocks": "off",
      "playwright/no-raw-locators": "off",
      "playwright/no-nth-methods": "off",
      "@typescript-eslint/no-floating-promises": "error",
    },
  },
  // And no .only in the browser specs (Playwright's forbidOnly catches it
  // in CI too; this catches it before the push).
  {
    files: ["e2e/**/*.ts"],
    rules: {
      "no-restricted-properties": [
        "error",
        { object: "test", property: "only", message: "A focused test runs alone: remove .only before committing." },
      ],
      "no-restricted-syntax": [
        "error",
        {
          selector: "MemberExpression[object.object.name='test'][object.property.name='describe'][property.name='only']",
          message: "A focused test runs alone: remove .only before committing.",
        },
        ...FLAKY_BANS,
        // A glob's "**" spans a slash only as a whole segment: "**/api/x**"
        // reads its tail as [^/]*, so a stub of /api/x lets /api/x/y through
        // to the real server, and the test fails without saying its mock was
        // passed by (checkride.spec, 2026-10-04; CI audit 2026-11-23, L4).
        ...["Literal", "TemplateElement[tail=true]"].map((node) => ({
          selector: `${node}[${node === "Literal" ? "value" : "value.raw"}=/[A-Za-z0-9]\\*\\*$/]`,
          message: 'A glob\'s "**" after a word is [^/]*: match with a URL predicate, (url) => url.pathname.startsWith("/api/x").',
        })),
        // A time slept before a measure is short on a loaded runner and
        // long everywhere else (CI audit 2026-11-23, M5): e2e/pacing.ts
        // keeps the sleeps that are the claim (hold, watchFor).
        {
          selector: "CallExpression[callee.property.name='waitForTimeout']",
          message:
            "Wait on what the page says (a web-first assertion, expect.poll, toPass, settled(), pacing's steady), not a time; time as input or as the claim is pacing's hold or watchFor.",
        },
        // And the same sleep made by hand, in the spec or in the page or a
        // route's handler (the calm wave, 2026-11-29).
        ...HAND_SLEEPS.map((selector) => ({
          selector,
          message:
            "No sleep in a spec: wait on the page's state (a web-first assertion, a data- mark, expect.poll), hold a route's answer with pacing's heldAnswer, or pace input by frames (requestAnimationFrame).",
        })),
      ],
    },
  },
  { files: ["e2e/pacing.ts"], rules: { "no-restricted-syntax": "off" } },
  {
    // shadcn's generated primitives export their cva variants
    // (buttonVariants, badgeVariants) beside the component, which is
    // how the registry ships them and how other components compose
    // them -- kept stock rather than split to please Fast Refresh.
    files: ["src/components/ui/**"],
    rules: { "react-refresh/only-export-components": "off" },
  },
);
