// Stylelint over the web's own CSS (guards; mise run guards:stylelint): no
// raw colour outside the design tokens (CLAUDE.md, "The app on the phone";
// design/tokens.json is the one source, written into src/styles/tokens.css
// by scripts/build/design-tokens.sh). Only these rules: the layout is
// Prettier's, and a Tailwind class's raw value is Semgrep's
// (scripts/ci/semgrep/brand.yml). A value needed as it is says why in a
// stylelint-disable comment, which must name its rule and give a reason.
export default {
  plugins: ["stylelint-declaration-strict-value"],
  ignoreFiles: ["src/styles/tokens.css", "dist/**", "node_modules/**"],
  reportNeedlessDisables: true,
  reportInvalidScopeDisables: true,
  reportDescriptionlessDisables: true,
  rules: {
    "color-no-hex": true,
    "color-named": "never",
    "function-disallowed-list": ["rgb", "rgba", "hsl", "hsla", "oklch", "oklab", "hwb"],
    "scale-unlimited/declaration-strict-value": [
      ["/color$/", "fill", "stroke"],
      { ignoreValues: ["currentColor", "currentcolor", "transparent", "inherit", "initial", "unset", "none"] },
    ],
  },
};
