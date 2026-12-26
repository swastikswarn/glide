import { useEffect, useRef, useState, type ReactNode } from 'react'
import { ArrowBigUp, ArrowUpRight, Check, ChevronUp, Copy, KeyRound, Lock, Option, Space } from 'lucide-react'
import { DOWNLOADS, onFrame, REPO, viewProgress, type Platform } from '../lib/scroll'
import { GitHubIcon, GlideCursor, OsIcon } from './Icons'

const rowA = ['“Open Safari.”', '“What is on my screen?”', '“Scroll down.”', '“Open Chrome.”', '“Close this window.”']
const rowB = ['“Click the blue button.”', '“Type my address.”', '“Open Settings.”', '“Go back.”', '“Scroll to the top.”']

/** Two rows of spoken requests that drift in opposite directions as the page scrolls. */
export function Phrases() {
  const ref = useRef<HTMLElement>(null)
  useEffect(
    () =>
      onFrame(() => {
        const el = ref.current
        if (el) el.style.setProperty('--x', viewProgress(el).toFixed(4))
      }),
    [],
  )
  return (
    <section ref={ref} className="overflow-hidden py-[clamp(5rem,10vw,9rem)]" aria-labelledby="say-title">
      <div className="wrap">
        <h2 id="say-title" className="eyebrow rv">
          Things you can say
        </h2>
      </div>
      <p className="sr-only">{[...rowA, ...rowB].join(' ')}</p>
      <div aria-hidden="true" className="mt-8 space-y-2 md:mt-12">
        <div className="phrase-row" style={{ transform: 'translate3d(calc(4vw - var(--x, 0) * 38%), 0, 0)' }}>
          {rowA.map((s, i) => (
            <Phrase key={s} text={s} hot={i === 1} />
          ))}
        </div>
        <div className="phrase-row is-outline" style={{ transform: 'translate3d(calc(-42% + var(--x, 0) * 38%), 0, 0)' }}>
          {rowB.map((s) => (
            <Phrase key={s} text={s} />
          ))}
        </div>
      </div>
    </section>
  )
}

function Phrase({ text, hot }: { text: string; hot?: boolean }) {
  return (
    <>
      <span className={hot ? 'text-sky' : ''}>{text}</span>
      <GlideCursor />
    </>
  )
}

function Tile({ className = '', children, d = 0 }: { className?: string; children: ReactNode; d?: number }) {
  return (
    <div
      className={`tile rv ${className}`}
      style={{ ['--d' as string]: `${d}ms` }}
      onPointerMove={(e) => {
        const r = e.currentTarget.getBoundingClientRect()
        e.currentTarget.style.setProperty('--mx', `${e.clientX - r.left}px`)
        e.currentTarget.style.setProperty('--my', `${e.clientY - r.top}px`)
      }}
    >
      {children}
    </div>
  )
}

const keyName = (e: KeyboardEvent) =>
  e.key === 'Alt' ? 'alt' : e.key === 'Shift' ? 'shift' : e.key === 'Control' ? 'ctrl' : e.code === 'Space' ? 'space' : e.key === 'Escape' ? 'esc' : null

function Shortcut({ platform, setPlatform }: { platform: Platform; setPlatform: (p: Platform) => void }) {
  const [down, setDown] = useState<Set<string>>(new Set())
  const [fired, setFired] = useState(false)
  const mod = platform === 'mac' ? 'alt' : 'ctrl'

  useEffect(() => {
    const kd = (e: KeyboardEvent) => {
      const k = keyName(e)
      if (!k) return
      if (k === 'space' && e.shiftKey && (e.altKey || e.ctrlKey)) e.preventDefault()
      setDown((s) => (s.has(k) ? s : new Set(s).add(k)))
    }
    const ku = (e: KeyboardEvent) => {
      const k = keyName(e)
      if (k)
        setDown((s) => {
          const n = new Set(s)
          n.delete(k)
          return n
        })
    }
    const clear = () => setDown(new Set())
    window.addEventListener('keydown', kd)
    window.addEventListener('keyup', ku)
    window.addEventListener('blur', clear)
    return () => {
      window.removeEventListener('keydown', kd)
      window.removeEventListener('keyup', ku)
      window.removeEventListener('blur', clear)
    }
  }, [])

  const combo = down.has(mod) && down.has('shift') && down.has('space')
  useEffect(() => {
    if (!combo) return
    setFired(true)
    const t = window.setTimeout(() => setFired(false), 3200)
    return () => clearTimeout(t)
  }, [combo])

  const keys =
    platform === 'mac'
      ? [
          { id: 'alt', icon: <Option size={18} />, label: 'option' },
          { id: 'shift', icon: <ArrowBigUp size={19} />, label: 'shift' },
          { id: 'space', icon: <Space size={18} />, label: 'space', wide: true },
        ]
      : [
          { id: 'ctrl', icon: <ChevronUp size={18} />, label: 'ctrl' },
          { id: 'shift', icon: <ArrowBigUp size={19} />, label: 'shift' },
          { id: 'space', icon: <Space size={18} />, label: 'space', wide: true },
        ]

  return (
    <>
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div className="max-w-md">
          <h3>Talk, or type.</h3>
          <p className="mt-3">Say the request, or press the shortcut and type it instead. Escape stops whatever Glide is doing.</p>
        </div>
        <div className="seg" role="group" aria-label="Show shortcuts for">
          {(['mac', 'win'] as Platform[]).map((p) => (
            <button key={p} type="button" aria-pressed={platform === p} onClick={() => setPlatform(p)}>
              {DOWNLOADS[p].os}
            </button>
          ))}
        </div>
      </div>

      <div className="mt-10 flex flex-wrap items-end gap-x-8 gap-y-6 md:mt-14">
        <div>
          <p className="mb-3 font-mono text-xs text-dim">type instead</p>
          <div className="flex gap-2.5">
            {keys.map((k) => (
              <kbd key={k.id} className={`key ${k.wide ? 'key-wide' : ''}`} data-on={down.has(k.id) ? '1' : '0'}>
                <span>{k.icon}</span>
                <span>{k.label}</span>
              </kbd>
            ))}
          </div>
        </div>
        <div>
          <p className="mb-3 font-mono text-xs text-dim">stop the task</p>
          <kbd className="key" data-on={down.has('esc') ? '1' : '0'}>
            <span className="!text-[0.72rem]">esc</span>
            <span>&nbsp;</span>
          </kbd>
        </div>
      </div>
      <p className="mt-7 min-h-6 font-mono text-xs text-dim" aria-live="polite">
        {fired ? (
          <span className="text-sky">That’s the one. In Glide, you would now type instead of talking.</span>
        ) : (
          <span className="hidden [@media(hover:hover)]:inline">These keys follow your keyboard. Try the shortcut.</span>
        )}
      </p>
    </>
  )
}

function CloneCommand() {
  const [copied, setCopied] = useState(false)
  const cmd = `git clone ${REPO}.git`
  return (
    <div className="term">
      <span className="text-sky">$</span>
      <code>{cmd}</code>
      <button
        type="button"
        className="grid h-8 w-8 flex-none place-items-center rounded-lg text-mist transition-colors hover:bg-white/10 hover:text-white"
        aria-label={copied ? 'Copied' : 'Copy the clone command'}
        onClick={() => {
          navigator.clipboard?.writeText(cmd).then(() => {
            setCopied(true)
            window.setTimeout(() => setCopied(false), 1800)
          })
        }}
      >
        {copied ? <Check size={15} className="text-live" /> : <Copy size={15} />}
      </button>
    </div>
  )
}

export function Why({ platform, setPlatform }: { platform: Platform; setPlatform: (p: Platform) => void }) {
  return (
    <section id="why" className="scroll-mt-10 pb-[clamp(5rem,11vw,10rem)]">
      <div className="wrap">
        <div className="grid items-end gap-6 lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)] lg:gap-16">
          <h2 className="display rv text-[clamp(2.6rem,6.4vw,5.75rem)]">
            No subscription.
            <br />
            No middleman.
          </h2>
          <p className="lead rv" style={{ ['--d' as string]: '120ms' }}>
            Glide is free and open source. It reaches Gemini with a key you create, and stores that key only on your computer.
          </p>
        </div>

        <div className="mt-12 grid gap-4 md:mt-16 lg:grid-cols-12">
          <Tile className="lg:col-span-7">
            <Shortcut platform={platform} setPlatform={setPlatform} />
          </Tile>

          <Tile className="flex flex-col justify-between lg:col-span-5" d={100}>
            <p className="font-display text-[clamp(6rem,13vw,10.5rem)] leading-[0.8] font-medium tracking-[-0.06em] text-sky">$0</p>
            <div className="mt-10">
              <h3>Free to use.</h3>
              <p className="mt-3">No ChatGPT Pro subscription. You bring your own Gemini API key, and that is all Glide needs.</p>
            </div>
          </Tile>

          <Tile className="lg:col-span-5">
            <div className="flex items-center gap-3 rounded-2xl border border-line bg-night px-4 py-4">
              <KeyRound size={18} className="flex-none text-dim" />
              <span className="min-w-0 flex-1 truncate font-mono text-sm tracking-wider text-mist">AIza••••••••••••••••••••</span>
              <Lock size={16} className="flex-none text-live" />
            </div>
            <div className="mt-3 flex flex-wrap gap-2">
              <span className="chip">
                <OsIcon os="mac" className="h-3.5 w-3.5" /> Keychain
              </span>
              <span className="chip">
                <OsIcon os="win" className="h-3 w-3" /> Protected for your Windows user
              </span>
            </div>
            <h3 className="mt-9">Your key stays yours.</h3>
            <p className="mt-3">The Gemini key is kept on your computer. Glide uses it to reach Gemini and nothing else.</p>
          </Tile>

          <Tile className="flex flex-col lg:col-span-4" d={100}>
            <GitHubIcon className="h-9 w-9 text-ink" />
            <h3 className="mt-7">Open source.</h3>
            <p className="mt-3 mb-7">Read how it listens, sees, and clicks. Change what you do not like.</p>
            <div className="mt-auto space-y-4">
              <CloneCommand />
              <a href={REPO} className="link">
                swastikswarn/glide <ArrowUpRight size={16} />
              </a>
            </div>
          </Tile>

          <Tile className="flex flex-col lg:col-span-3" d={200}>
            <h3>Mac and Windows.</h3>
            <p className="mt-3 mb-7">One app, both desks.</p>
            <div className="mt-auto space-y-2.5">
              {(['mac', 'win'] as Platform[]).map((os) => (
                <a key={os} href={DOWNLOADS[os].url} className="file" aria-label={`Download ${DOWNLOADS[os].file} for ${DOWNLOADS[os].os}`}>
                  <OsIcon os={os} />
                  <span className="font-mono text-sm">{DOWNLOADS[os].file}</span>
                </a>
              ))}
            </div>
          </Tile>
        </div>
      </div>
    </section>
  )
}
