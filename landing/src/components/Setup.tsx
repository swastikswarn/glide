import { useEffect, useRef, useState, type ReactNode } from 'react'
import { ArrowUpRight } from 'lucide-react'
import { clamp, DOWNLOADS, onFrame, type Platform } from '../lib/scroll'
import { GlideCursor, OsIcon } from './Icons'

const steps: { title: string; body: string }[] = [
  {
    title: 'Download Glide.',
    body: 'On a Mac, open the disk image and drag Glide into Applications. On Windows, run GlideSetup.exe. The installer puts Glide in Program Files.',
  },
  {
    title: 'Open Meet Glide.',
    body: 'The first window asks for your own Gemini API key. Paste it and press Continue. The key stays on this computer.',
  },
  {
    title: 'Create your key.',
    body: 'The key belongs to you. Glide uses it to reach Gemini, and stores it only on this computer.',
  },
  {
    title: 'Allow the permissions.',
    body: 'On a Mac, each Allow button opens the matching privacy setting. Screen Recording needs a relaunch after you turn it on. On Windows, allow the microphone if Windows asks.',
  },
  {
    title: 'Start talking.',
    body: 'When the bar says Listening, say what you want. Escape stops the task. On a Mac the menu bar icon opens settings. On Windows the tray icon does the same.',
  },
]

const keySteps = [
  ['Open AI Studio', 'Sign in and create an API key.'],
  ['Copy the key', 'Keep it private. Do not paste it into a chat.'],
  ['Paste it into Glide', 'Press Continue. If it is rejected, make a new key.'],
]

const shots = [
  { src: './dmg.webp', alt: 'The Glide disk image, showing the app next to the Applications folder', w: 1400, h: 880 },
  { src: './meet-glide.webp', alt: 'The Meet Glide window asking for a Gemini API key', w: 932, h: 866 },
  { src: './meet-glide.webp', alt: 'Close view of the field where the Gemini API key is pasted', w: 932, h: 866 },
  { src: './permissions.webp', alt: 'Glide asking for Microphone, Accessibility, and Screen Recording', w: 932, h: 1322 },
]

function Shot({ i, focus, decorative }: { i: number; focus?: boolean; decorative?: boolean }) {
  const s = shots[i]
  return (
    <div className={`shot ${focus ? 'is-focus' : ''}`} style={{ ['--ar' as string]: s.w / s.h }}>
      <img src={s.src} alt={decorative ? '' : s.alt} width={s.w} height={s.h} loading="lazy" />
      <i className="focus" aria-hidden="true" />
    </div>
  )
}

function TalkScene() {
  return (
    <div className="flex w-[84%] flex-col items-center gap-7 text-center">
      <p className="display said text-[clamp(1.9rem,3.4vw,3rem)]">“What is on my screen?”</p>
      <img src="./hud.png" alt="The Glide bar showing Listening" width="840" height="104" loading="lazy" className="w-full max-w-[32rem]" />
    </div>
  )
}

function Extra({ i }: { i: number }): ReactNode {
  if (i === 0)
    return (
      <div className="mt-6 flex flex-wrap gap-2.5">
        {(['mac', 'win'] as Platform[]).map((os) => (
          <a key={os} href={DOWNLOADS[os].url} className="btn btn-ghost btn-sm">
            <OsIcon os={os} className="h-4 w-4" />
            {DOWNLOADS[os].file}
          </a>
        ))}
      </div>
    )
  if (i === 2)
    return (
      <>
        <ol className="mt-6 space-y-3">
          {keySteps.map(([t, d], n) => (
            <li key={t} className="flex gap-4">
              <span className="mt-0.5 font-mono text-xs text-sky">{String.fromCharCode(97 + n)}</span>
              <p className="text-mist">
                <strong className="font-medium text-ink">{t}.</strong> {d}
              </p>
            </li>
          ))}
        </ol>
        <a href="https://aistudio.google.com/apikey" target="_blank" rel="noreferrer" className="btn btn-primary btn-sm mt-7 self-start">
          Create a Gemini key <ArrowUpRight size={16} />
        </a>
      </>
    )
  if (i === 4)
    return (
      <ul className="mt-6 space-y-2 font-display text-xl text-ink italic">
        <li>“Open Safari.” or “Open Chrome.”</li>
        <li>“What is on my screen?”</li>
      </ul>
    )
  return null
}

export function Setup() {
  const list = useRef<HTMLOListElement>(null)
  const [active, setActive] = useState(0)

  useEffect(
    () =>
      onFrame(() => {
        const el = list.current
        if (!el) return
        const mid = window.innerHeight * 0.5
        const r = el.getBoundingClientRect()
        el.style.setProperty('--sp', clamp((mid - r.top) / r.height).toFixed(4))
        let best = 0
        let dist = Infinity
        el.querySelectorAll(':scope > li').forEach((li, i) => {
          const b = li.getBoundingClientRect()
          const d = Math.abs(b.top + b.height / 2 - mid)
          if (d < dist) {
            dist = d
            best = i
          }
        })
        setActive(best)
      }),
    [],
  )

  return (
    <section id="setup" className="scroll-mt-24 border-t border-line pt-[clamp(5rem,11vw,10rem)]">
      <div className="wrap">
        <p className="eyebrow rv">Setup</p>
        <h2 className="display rv mt-5 max-w-[14ch] text-[clamp(2.6rem,6.4vw,5.75rem)]">Five steps to your first command.</h2>

        <div className="mt-12 grid gap-x-16 lg:mt-0 lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
          <ol ref={list} className="relative pl-7 md:pl-12">
            {steps.map((s, i) => (
              <li key={s.title} className="step flex flex-col justify-center py-9 lg:min-h-[72vh] lg:py-0 lg:first:min-h-[58vh]" data-on={active === i ? '1' : '0'}>
                <p className="font-mono text-xs text-dim">
                  <span className="text-sky">0{i + 1}</span> / 05
                </p>
                <h3 className="display mt-3 text-[clamp(1.9rem,3.2vw,2.9rem)]">{s.title}</h3>
                <p className="mt-4 max-w-[30rem] text-lg leading-relaxed text-mist">{s.body}</p>
                <Extra i={i} />
                <div className={`stage mt-8 lg:hidden ${i === 3 ? 'aspect-[4/5]' : 'aspect-[4/3]'}`}>
                  <div className="layer" data-on="1">
                    {i < 4 ? <Shot i={i} focus={i === 2} /> : <TalkScene />}
                  </div>
                </div>
              </li>
            ))}
            <span className="step-rail" aria-hidden="true">
              <i />
              <GlideCursor />
            </span>
          </ol>

          <div className="hidden lg:block" aria-hidden="true">
            <div className="sticky top-0 flex h-screen items-center">
              <div className="stage h-[min(41rem,78svh)] w-full">
                <div className="layer" data-on={active === 0 ? '1' : '0'}>
                  <Shot i={0} decorative />
                </div>
                <div className="layer" data-on={active === 1 || active === 2 ? '1' : '0'}>
                  <Shot i={1} focus={active === 2} decorative />
                </div>
                <div className="layer" data-on={active === 3 ? '1' : '0'}>
                  <Shot i={3} decorative />
                </div>
                <div className="layer" data-on={active === 4 ? '1' : '0'}>
                  <TalkScene />
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  )
}
