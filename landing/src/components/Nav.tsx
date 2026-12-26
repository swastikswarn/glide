import { useEffect, useRef, useState } from 'react'
import { ArrowDownToLine, Menu, X } from 'lucide-react'
import { onFrame, REPO } from '../lib/scroll'
import { GitHubIcon } from './Icons'

const links = [
  ['How it works', '#how'],
  ['Why Glide', '#why'],
  ['Setup', '#setup'],
  ['FAQ', '#faq'],
]

export function Nav() {
  const [open, setOpen] = useState(false)
  const ref = useRef<HTMLElement>(null)

  useEffect(
    () =>
      onFrame(() => {
        const el = ref.current
        if (!el) return
        const max = document.documentElement.scrollHeight - window.innerHeight
        el.dataset.scrolled = window.scrollY > 24 ? '1' : '0'
        el.style.setProperty('--page', String(max > 0 ? window.scrollY / max : 0))
      }),
    [],
  )

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false)
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [])

  return (
    <header ref={ref} className="nav" data-open={open ? '1' : '0'}>
      <div className="wrap flex h-[4.5rem] items-center justify-between gap-6">
        <a href="#top" className="flex items-center gap-2.5" onClick={() => setOpen(false)}>
          <img src="./icon-256.webp" alt="" width="36" height="36" className="-ml-1 h-9 w-9" />
          <span className="font-display text-[1.6rem] font-semibold tracking-[-0.04em]">Glide</span>
        </a>

        <nav aria-label="Main" className="hidden items-center gap-9 md:flex">
          {links.map(([label, href]) => (
            <a key={href} href={href} className="nav-link">
              {label}
            </a>
          ))}
        </nav>

        <div className="flex items-center gap-2 sm:gap-3">
          <a href={REPO} className="nav-link hidden h-10 w-10 place-items-center sm:grid" aria-label="Glide on GitHub">
            <GitHubIcon />
          </a>
          <a href="#download" className="btn btn-primary btn-sm" onClick={() => setOpen(false)}>
            <ArrowDownToLine size={16} strokeWidth={2.4} />
            Download
          </a>
          <button
            type="button"
            className="grid h-10 w-10 place-items-center rounded-full md:hidden"
            aria-label={open ? 'Close menu' : 'Open menu'}
            aria-expanded={open}
            aria-controls="mobile-menu"
            onClick={() => setOpen(!open)}
          >
            {open ? <X size={22} /> : <Menu size={22} />}
          </button>
        </div>
      </div>

      {open && (
        <nav id="mobile-menu" aria-label="Main" className="wrap flex flex-col pb-6 md:hidden">
          {[...links, ['GitHub', REPO]].map(([label, href]) => (
            <a
              key={href}
              href={href}
              onClick={() => setOpen(false)}
              className="border-t border-line py-4 font-display text-2xl tracking-[-0.03em]"
            >
              {label}
            </a>
          ))}
        </nav>
      )}
      <span className="nav-progress" aria-hidden="true" />
    </header>
  )
}
