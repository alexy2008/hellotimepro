// 与 Web 共用胶囊码的 FNV-1a 色相与 OKLCH 色阶，输出为原生可解析的 RGB。
function rgb(lightness: number, chroma: number, hue: number, opacity = 1) {
  const angle = hue * Math.PI / 180;
  const a = chroma * Math.cos(angle);
  const b = chroma * Math.sin(angle);
  const l = (lightness + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (lightness - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (lightness - 0.0894841775 * a - 1.2914855480 * b) ** 3;
  const channels = [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
  ].map((x) => {
    const encoded = x <= 0.0031308 ? 12.92 * x : 1.055 * x ** (1 / 2.4) - 0.055;
    return Math.round(Math.min(1, Math.max(0, encoded)) * 255);
  });
  return `rgba(${channels.join(",")},${opacity})`;
}

export function capsuleColors(code?: string) {
  let hash = 0x811c9dc5;
  if (code) for (let i = 0; i < code.length; i++) hash = Math.imul(hash ^ code.charCodeAt(i), 0x01000193);
  const hue = code ? (hash >>> 0) % 360 : 68;
  const companion = code ? (hue + 40 + ((hash >>> 9) % 41)) % 360 : 300;
  return {
    light: rgb(0.84, 0.14, hue),
    deep: rgb(0.63, 0.19, hue),
    accent: rgb(0.78, 0.13, companion),
    glow: rgb(0.72, 0.17, hue, 0.23),
  };
}
