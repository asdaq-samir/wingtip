// Semgrep's own test of brand.yml (`semgrep --test scripts/ci/semgrep`).
// ruleid: brand-colour-web
const a = "#1a2b3c";
// ruleid: brand-colour-web
const b = "rgba(0, 0, 0, 0.5)";
// ok: brand-colour-web
const c = "rgb(from var(--x) r g b)"; // a link https://example.com/#abc
/* #ffffff in a comment, rgb(1 2 3) */
// ruleid: brand-tailwind-web
const d = "p-[7px] shadow-[0_1px_2px]";
// ruleid: brand-tailwind-web
const e = "text-[13px]";
// ok: brand-tailwind-web
const f = "text-[19px] p-[0px] p-[2.5px] rounded-[3px]";
// ruleid: brand-tailwind-web
const g = "rounded-[10px]";
// ruleid: brand-tailwind-web
const h = "gap-[0.5rem]";
// ruleid: brand-named-text-web
const i = "md:text-sm";
// ok: brand-named-text-web
const j = "text-sm-foo text-(length:--x)";
