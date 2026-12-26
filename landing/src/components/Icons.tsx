import { useId, type CSSProperties } from 'react'
import type { Platform } from '../lib/scroll'

type P = { className?: string; style?: CSSProperties }

/** The Glide pointer, redrawn from the app icon. Its tip sits at roughly 9% / 8% of the box. */
export function GlideCursor({ className, style }: P) {
  const id = useId()
  return (
    <svg className={className} style={style} viewBox="0 0 110 116" fill="none" aria-hidden="true">
      <defs>
        <linearGradient id={id} x1="12" y1="8" x2="70" y2="104" gradientUnits="userSpaceOnUse">
          <stop stopColor="#7ADCFF" />
          <stop offset="1" stopColor="#3F86FF" />
        </linearGradient>
      </defs>
      <path
        d="M12 25 Q6 6 25 11 L93 40 Q107 48 93 57 L65 69 Q61 71 59 75 L49 101 Q41 115 33 100 Z"
        fill={`url(#${id})`}
        stroke="#fff"
        strokeWidth="8"
        strokeLinejoin="round"
      />
    </svg>
  )
}

export function AppleIcon({ className }: P) {
  return (
    <svg className={className} width="19" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
      <path d="M17.05 12.54c-.03-2.68 2.19-4 2.29-4.06-1.26-1.84-3.22-2.09-3.91-2.12-1.65-.17-3.25.99-4.09.99-.85 0-2.15-.97-3.54-.94-1.79.03-3.46 1.06-4.38 2.68-1.89 3.28-.48 8.1 1.33 10.75.91 1.29 1.97 2.73 3.36 2.68 1.36-.06 1.87-.87 3.5-.87 1.62 0 2.09.87 3.51.84 1.46-.02 2.37-1.3 3.25-2.61 1.04-1.49 1.46-2.96 1.48-3.04-.04-.01-2.77-1.06-2.8-4.3zM14.37 4.61c.74-.92 1.25-2.16 1.11-3.41-1.07.05-2.41.74-3.18 1.64-.68.79-1.29 2.09-1.13 3.29 1.21.09 2.45-.61 3.2-1.52z" />
    </svg>
  )
}

export function WindowsIcon({ className }: P) {
  return (
    <svg className={className} width="16" height="16" viewBox="0 0 19 19" fill="currentColor" aria-hidden="true">
      <path d="M0 0h9v9H0zm10 0h9v9h-9zM0 10h9v9H0zm10 0h9v9h-9z" />
    </svg>
  )
}

export function OsIcon({ os, className }: { os: Platform; className?: string }) {
  return os === 'mac' ? <AppleIcon className={className} /> : <WindowsIcon className={className} />
}

export function GitHubIcon({ className }: P) {
  return (
    <svg className={className} width="18" height="18" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
      <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8Z" />
    </svg>
  )
}
