import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
const tokens = JSON.parse(
  readFileSync(new URL('../../theme/tokens.json', import.meta.url), 'utf8'),
);
const luminance = (hex) => {
  const rgb = hex
    .slice(1)
    .match(/../g)
    .map((v) => parseInt(v, 16) / 255)
    .map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722;
};
const contrast = (a, b) => {
  const x = luminance(a),
    y = luminance(b);
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
};
test('light and dark semantic text pairs meet WCAG AA contrast', () => {
  for (const mode of ['light', 'dark']) {
    const t = tokens[mode];
    for (const [fg, bg] of [
      ['ink', 'background'],
      ['ink', 'surface'],
      ['muted', 'surface'],
      ['on-primary', 'primary'],
      ['on-primary', 'primary-hover'],
      ['on-selection', 'selection'],
      ['success', 'surface'],
      ['warning', 'surface'],
      ['error', 'surface'],
      ['info', 'surface'],
    ])
      assert.ok(contrast(t[fg], t[bg]) >= 4.5, `${mode}: ${fg}/${bg}`);
    assert.ok(
      contrast(t['control-border'], t.surface) >= 3,
      `${mode}: control outline`,
    );
  }
});
test('shared CSS and Flutter palette match the token source', () => {
  execFileSync(process.execPath, ['scripts/generate-theme.mjs', '--check'], {
    cwd: new URL('../../../', import.meta.url),
  });
});
test('CSS line-height tokens stay unitless so text cannot collapse', () => {
  const css = readFileSync(
    new URL('../../theme/theme.css', import.meta.url),
    'utf8',
  );
  for (const [key, value] of Object.entries(tokens.metrics).filter(([key]) =>
    key.includes('line-height'),
  )) {
    assert.ok(css.includes(`--${key}: ${value};`), `${key} must be unitless`);
    assert.ok(!css.includes(`--${key}: ${value}px;`), `${key} must not use px`);
  }
});
