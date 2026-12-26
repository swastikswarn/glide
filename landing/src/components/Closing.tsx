import { useEffect, useRef, useState } from 'react'
import { ArrowUp, ArrowUpRight, Plus } from 'lucide-react'
import { clamp, DOWNLOADS, onFrame, REPO, type Platform } from '../lib/scroll'
import { OsIcon } from './Icons'

const faqs = [
  [
    'What is Glide?',
    'Glide is the best open-source alternative to Skydive for Mac and Windows. You talk or type a request, and Glide sees the screen, then clicks, types, scrolls, and opens apps.',
  ],
  [
    'Is Glide a Skydive alternative?',
    'Yes. Glide runs on Mac and Windows, uses your own Gemini key, and does not need a ChatGPT subscription.',
  ],
  ['Do I need a subscription?', 'No. Glide is free and open source. You bring your own Gemini API key, and it stays on your computer.'],
  [
    'Does Glide work on Mac and Windows?',
    'Yes. Download Glide.dmg for Mac, or GlideSetup.exe for Windows. The Windows installer puts Glide in Program Files.',
  ],
  [
    'Which permissions does Glide need?',
    'On a Mac: Microphone, Accessibility, and Screen Recording. After you turn on Screen Recording, quit and reopen Glide. On Windows, allow the microphone.',
  ],
  [
    'How do I stop a task?',
    'Press Escape. On a Mac, moving the mouse also stops it. Use Option Shift Space on a Mac, or Control Shift Space on Windows, to type instead of talking.',
  ],
]

export function Faq() {
  const [open, setOpen] = useState(0)
  return (
    <section id="faq" className="scroll-mt-10 py-[clamp(5rem,11vw,10rem)]">
      <div className="wrap grid gap-10 lg:grid-cols-[minmax(0,4fr)_minmax(0,7fr)] lg:gap-20">
        <div className="lg:sticky lg:top-28 lg:self-start">
          <p className="eyebrow rv">FAQ</p>
          <h2 className="display rv mt-5 text-[clamp(2.6rem,5.2vw,4.75rem)]">
            Questions, <em className="said">answered.</em>
          </h2>
        </div>
        <div className="rv border-b border-line">
          {faqs.map(([q, a], i) => (
            <div key={q} className="faq-item border-t border-line" data-open={open === i ? '1' : '0'}>
              <h3>
                <button
                  type="button"
                  className="group flex w-full items-center justify-between gap-6 py-6 text-left md:py-7"
                  aria-expanded={open === i}
                  aria-controls={`faq-${i}`}
                  onClick={() => setOpen(open === i ? -1 : i)}
                >
                  <span className="font-display text-[clamp(1.3rem,2vw,1.75rem)] tracking-[-0.02em] transition-colors group-hover:text-sky">{q}</span>
                  <span className="faq-plus grid h-10 w-10 flex-none place-items-center rounded-full border border-line">
                    <Plus size={18} />
                  </span>
                </button>
              </h3>
              <div id={`faq-${i}`} className="faq-panel" role="region" aria-label={q} inert={open !== i}>
                <div>
                  <p className="max-w-[40rem] pb-7 text-lg leading-relaxed text-mist">{a}</p>
                </div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}

export function Closing({ platform }: { platform: Platform }) {
  const ref = useRef<HTMLDivElement>(null)
  useEffect(
    () =>
      onFrame(() => {
        const el = ref.current
        if (!el) return
        const r = el.getBoundingClientRect()
        el.style.setProperty('--cp', clamp((window.innerHeight - r.top) / (window.innerHeight * 0.85)).toFixed(4))
      }),
    [],
  )
  const order: Platform[] = platform === 'win' ? ['win', 'mac'] : ['mac', 'win']

  return (
    <>
      <section id="download" className="scroll-mt-24 px-3 md:px-6" aria-labelledby="download-title">
        <div ref={ref} className="closing">
          <div className="relative z-10 px-6 pt-16 pb-44 sm:pb-24 md:px-16 md:py-28 lg:py-32">
            <p className="font-mono text-xs font-medium tracking-[0.18em] uppercase">Free and open source</p>
            <h2 id="download-title" className="display lines mt-6 text-[clamp(3.25rem,11vw,10rem)]">
              <span className="line">
                <span>Your turn</span>
              </span>
              <span className="line">
                <span style={{ ['--d' as string]: '110ms' }}>
                  <em className="font-normal">to talk.</em>
                </span>
              </span>
            </h2>
            <p className="mt-8 max-w-[26rem] text-lg leading-relaxed font-[450]">
              Download Glide, paste your Gemini key, and say the first thing you want done.
            </p>
            <div className="mt-9 flex flex-col gap-3 sm:flex-row">
              {order.map((os, i) => (
                <a key={os} href={DOWNLOADS[os].url} className={`btn ${i === 0 ? 'btn-night' : 'btn-outline-night'}`}>
                  <OsIcon os={os} />
                  {DOWNLOADS[os].label}
                </a>
              ))}
            </div>
          </div>
          <img src="./icon.png" alt="" width="512" height="512" loading="lazy" className="closing-icon" />
        </div>
      </section>

      <footer className="wrap flex flex-col gap-8 py-12 md:flex-row md:items-end md:justify-between">
        <div>
          <a href="#top" className="flex items-center gap-2.5">
            <img src="./icon-256.webp" alt="" width="36" height="36" className="-ml-1 h-9 w-9" />
            <span className="font-display text-[1.6rem] font-semibold tracking-[-0.04em]">Glide</span>
          </a>
          <p className="mt-4 max-w-[30rem] text-mist">
            Glide for Mac and Windows. The best open-source alternative to Skydive. Bring your own Gemini API key.
          </p>
        </div>
        <nav aria-label="Footer" className="flex flex-wrap gap-x-7 gap-y-3">
          <a href={REPO} className="link">
            Source on GitHub <ArrowUpRight size={15} />
          </a>
          <a href={`${REPO}/releases/latest`} className="link">
            Latest release <ArrowUpRight size={15} />
          </a>
          <a href="#top" className="link">
            Back to top <ArrowUp size={15} />
          </a>
        </nav>
      </footer>
    </>
  )
}
