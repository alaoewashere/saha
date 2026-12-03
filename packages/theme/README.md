# SAHA theme tokens

`tokens.json` records the approved light/dark brand colors and semantic mappings. Both web apps import generated `theme.css`; Flutter uses generated `lib/theme/palette.dart` through `SahaTheme`.

After editing the source, run `node scripts/generate-theme.mjs`. Check generated files with `node scripts/generate-theme.mjs --check`. The workspace tests enforce WCAG AA contrast for normal text pairs and 3:1 control outlines. Auxiliary status colors and the stronger control borders are accessibility mappings; they do not change business states.

System is the default. Web preferences persist per origin in `saha-theme` and are restored before first paint; Flutter persists the theme name in existing shared preferences. Language selection and market selection remain independent of appearance.
