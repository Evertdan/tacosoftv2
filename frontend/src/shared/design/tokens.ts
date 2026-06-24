// §16 brand design tokens as typed TS constants.
// Mirrors tailwind.config.ts so non-Tailwind consumers (charts, canvas,
// inline styles) can read the same palette programmatically.

export const brand = {
  'brand-orange': '#FF741F',
  'brand-black': '#1A1A1A',
  'brand-white': '#FFFFFF',
  orange: {
    50: '#FFF3EB',
    300: '#FFA866',
    500: '#FF741F',
    600: '#E8631A',
    700: '#C44E12',
  },
  bg: '#FAF7F4',
  surface: '#FFFFFF',
  'surface-2': '#F2EEE9',
  border: '#E3DCD3',
  text: '#1A1A1A',
  'text-muted': '#6B6259',
  state: {
    success: '#2E9E5B',
    warning: '#E0A82E',
    danger: '#D64545',
    info: '#2E73C4',
  },
} as const;

export const radius = {
  md: '14px',
  lg: '22px',
  pill: '999px',
} as const;

export const shadow = {
  '1': '0 1px 3px rgba(196,78,18,.08)',
  '2': '0 6px 16px rgba(196,78,18,.14)',
} as const;

export type Brand = typeof brand;
