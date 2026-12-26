import { useEffect, useState } from 'react'

type Sub = () => void
const subs = new Set<Sub>()
let queued = false

function flush() {
  queued = false
  subs.forEach((fn) => fn())
}
function request() {
  if (queued) return
  queued = true
  requestAnimationFrame(flush)
}
if (typeof window !== 'undefined') {
  window.addEventListener('scroll', request, { passive: true })
  window.addEventListener('resize', request)
  window.addEventListener('load', request)
}

/** Run `fn` once now and again on every scroll or resize frame. Returns an unsubscribe. */
export function onFrame(fn: Sub) {
  subs.add(fn)
  fn()
  return () => {
    subs.delete(fn)
  }
}

export const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v))
/** Progress of `p` between `a` and `b`, clamped to 0..1 */
export const span = (p: number, a: number, b: number) => clamp((p - a) / (b - a))
export const ease = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2)

/** 0 when the element's top reaches the viewport top, 1 when its bottom reaches the viewport bottom. */
export function pinProgress(el: HTMLElement) {
  const r = el.getBoundingClientRect()
  const total = r.height - window.innerHeight
  return total <= 0 ? 0 : clamp(-r.top / total)
}
/** 0 when the element enters at the bottom of the viewport, 1 when it has left at the top. */
export function viewProgress(el: HTMLElement) {
  const r = el.getBoundingClientRect()
  return clamp((window.innerHeight - r.top) / (window.innerHeight + r.height))
}

export function useReducedMotion() {
  const [reduced, set] = useState(() => window.matchMedia('(prefers-reduced-motion: reduce)').matches)
  useEffect(() => {
    const m = window.matchMedia('(prefers-reduced-motion: reduce)')
    const f = () => set(m.matches)
    m.addEventListener('change', f)
    return () => m.removeEventListener('change', f)
  }, [])
  return reduced
}

/** Adds `.in` to `.rv` and `.lines` elements the first time they scroll into view. */
export function useReveal() {
  useEffect(() => {
    const io = new IntersectionObserver(
      (entries) =>
        entries.forEach((e) => {
          if (e.isIntersecting) {
            e.target.classList.add('in')
            io.unobserve(e.target)
          }
        }),
      { rootMargin: '0px 0px -8% 0px', threshold: 0.05 },
    )
    document.querySelectorAll('.rv, .lines').forEach((el) => io.observe(el))
    return () => io.disconnect()
  }, [])
}

export type Platform = 'mac' | 'win'
export function detectPlatform(): Platform {
  const s = `${navigator.platform} ${navigator.userAgent}`
  return /Win/i.test(s) ? 'win' : 'mac'
}

export const REPO = 'https://github.com/swastikswarn/glide'
export const DOWNLOADS = {
  mac: { url: `${REPO}/releases/latest/download/Glide.dmg`, file: 'Glide.dmg', label: 'Download for Mac', os: 'Mac' },
  win: { url: `${REPO}/releases/latest/download/GlideSetup.exe`, file: 'GlideSetup.exe', label: 'Download for Windows', os: 'Windows' },
} as const
