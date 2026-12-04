import { readFileSync, writeFileSync } from 'node:fs';
const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'));
const { base, skins } = read('../../../spec/tokens/skins.json');
const { avatars } = read('../../../spec/avatars/v2/catalog.json');
const target = new URL('../app/lib/theme/tokens.dart', import.meta.url);
const aliases = {
  surface0:'bg', surface1:'surface', surface2:'surface-hover', surface3:'field',
  borderDefault:'border-strong', borderSubtle:'border', borderStrong:'border-strong',
  textPrimary:'text', textSecondary:'text-2', textMuted:'text-3', textDisabled:'text-3', textLink:'info',
  signalPrimary:'accent-text', signalSubtle:'accent-soft', signalOn:'on-primary',
  brandPrimary:'accent', brandSubtle:'accent-soft', brandOn:'on-accent', accentPrimary:'highlight',
  successFg:'success', successBg:'success-soft', dangerFg:'danger', dangerBg:'danger-soft',
  dangerSolid:'danger', capsuleSealedAccent:'sealed', capsuleOpenedAccent:'opened',
  favoriteActive:'favorite', favoriteInactive:'text-3',
};
const hex = (component) => component.toString(16).padStart(2, '0');
function color(value) {
  if (value.startsWith('#')) {
    const digits = value.slice(1);
    return `Color(0xFF${digits.length === 3 ? [...digits].map((digit) => digit.repeat(2)).join('') : digits})`;
  }
  const rgba = value.match(/^rgba\((\d+),\s*(\d+),\s*(\d+),\s*([\d.]+)\)$/);
  if (!rgba) throw Error(`未知色值 ${value}`);
  return `Color(0x${hex(Math.round(Number(rgba[4]) * 255))}${rgba.slice(1, 4).map((v) => hex(Number(v))).join('')})`;
}
const fields = Object.keys(aliases);
const fontSizes = {fsXs:'text-xs', fsSm:'text-sm', fsBase:'text-base', fsLg:'text-md', fsXl:'text-lg', fs2xl:'text-xl', fs3xl:'text-2xl', fs4xl:'text-3xl'};
const content = `// 由 scripts/gen-tokens.mjs 根据 2.0 语义令牌与 v2 头像目录生成。
import 'package:flutter/material.dart';

abstract final class AppSize {
${Object.entries(fontSizes).map(([key, source]) => {
  const raw = base[source].replace('clamp(', '');
  return `  static const double ${key} = ${parseFloat(raw)};`;
}).join('\n')}
}

abstract final class AppFont {
  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semibold = FontWeight.w600;
  static const bold = FontWeight.w700;
  static const display = ['Songti SC', 'Noto Serif CJK SC', 'serif'];
  static const mono = ['SF Mono', 'monospace'];
}

class SemanticColors {
  const SemanticColors({
${fields.map((field) => `    required this.${field},`).join('\n')}
    required this.gradientBrandHero,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
  });

${fields.map((field) => `  final Color ${field};`).join('\n')}
  final LinearGradient gradientBrandHero;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
}

${Object.entries(skins).flatMap(([skin, modes])=>['light','dark'].map(mode=>{
  const values = modes[mode];
  const stops = values['bg-primary'].match(/#[a-f0-9]+/gi);
  if (stops.length === 1) stops.push(stops[0]);
  return `const ${skin}${mode === 'dark' ? 'Dark' : 'Light'} = SemanticColors(
${Object.entries(aliases).map(([key, source])=>`  ${key}: ${color(values['color-'+source])},`).join('\n')}
  gradientBrandHero: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [${stops.map(color).join(', ')}],
  ),
  radiusSm: ${parseFloat(values['radius-sm'])},
  radiusMd: ${parseFloat(values['radius-md'])},
  radiusLg: ${parseFloat(values['radius-lg'])},
);`;
})).join('\n\n')}

const avatarColors = {
${avatars.map(({id,primaryColor})=>`  '${id}': ${color(primaryColor)},`).join('\n')}
};
`;
let current;
try { current = readFileSync(target, 'utf8'); } catch (e) { if (e.code !== 'ENOENT') throw e; }
if (current !== content) {
  if (process.argv.includes('--check')) throw Error('Flutter 的设计令牌须重新生成');
  writeFileSync(target, content);
}
