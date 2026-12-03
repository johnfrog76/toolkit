// OKLCH, the colour space where a step of lightness looks like a step: the
// conversions the product's accent ramp (accent.ts) and the themes' tonal ramp
// (shell/theme.ts, the surface roles) are both built with, typed once here.
// No import from Fluent, and no colour of its own.

function toLinear(c: number): number {
  return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
}

function fromLinear(c: number): number {
  return c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055;
}

export function hexToRgb(hex: string): [number, number, number] {
  const n = parseInt(hex.slice(1, 7), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

/** sRGB hex to OKLCH: [lightness 0..1, chroma, hue in degrees]. */
export function toOklch(hex: string): [number, number, number] {
  const [r, g, b] = hexToRgb(hex).map((v) => toLinear(v / 255));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return [L, Math.hypot(A, B), (Math.atan2(B, A) * 180) / Math.PI];
}

/** OKLCH to linear sRGB, which may fall outside 0..1. */
function oklchToLinear(L: number, C: number, H: number): [number, number, number] {
  const A = C * Math.cos((H * Math.PI) / 180);
  const B = C * Math.sin((H * Math.PI) / 180);
  const l = (L + 0.3963377774 * A + 0.2158037573 * B) ** 3;
  const m = (L - 0.1055613458 * A - 0.0638541728 * B) ** 3;
  const s = (L - 0.0894841775 * A - 1.291485548 * B) ** 3;
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
}

const fits = (rgb: number[]) => rgb.every((v) => v >= -1e-4 && v <= 1 + 1e-4);

export function oklchToHex(L: number, C: number, H: number): string {
  let chroma = C;
  if (!fits(oklchToLinear(L, chroma, H))) {
    let [lo, hi] = [0, C];
    for (let i = 0; i < 30; i++) {
      const mid = (lo + hi) / 2;
      if (fits(oklchToLinear(L, mid, H))) lo = mid;
      else hi = mid;
    }
    chroma = lo;
  }
  return (
    "#" +
    oklchToLinear(L, chroma, H)
      .map((v) =>
        Math.round(Math.min(1, Math.max(0, fromLinear(v))) * 255)
          .toString(16)
          .padStart(2, "0"),
      )
      .join("")
  );
}
