import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { ArrowDown } from 'lucide-react'
import { clamp, DOWNLOADS, onFrame, useReducedMotion, type Platform } from '../lib/scroll'
import { GlideCursor, OsIcon } from './Icons'
import { Hud, type Mood } from './Hud'

type Pt = { x: number; y: number }
const delay = (ms: number) => ({ '--d': `${ms}ms` }) as CSSProperties
const TRAIL_MS = 650
const EASE_X = 'cubic-bezier(.62,.04,.3,1)'
const EASE_Y = 'cubic-bezier(.3,.55,.25,1)'

export function Hero({ platform }: { platform: Platform }) {
  const reduced = useReducedMotion()
  const hero = useRef<HTMLElement>(null)
  const stage = useRef<HTMLDivElement>(null)
  const canvas = useRef<HTMLCanvasElement>(null)
  const dock = useRef<HTMLDivElement>(null)
  const cx = useRef<HTMLDivElement>(null)
  const cy = useRef<HTMLDivElement>(null)
  const tip = useRef<HTMLSpanElement>(null)
  const sel = useRef<HTMLElement>(null)
  const stars = useRef<{ key: string; list: { x: number; y: number; r: number; p: number; s: number }[] }>({ key: '', list: [] })

  const [running, setRunning] = useState(true)
  const [visible, setVisible] = useState(true)
  const [epoch, setEpoch] = useState(0)
  const [mood, setMood] = useState<Mood>('listening')
  const [text, setText] = useState('Listening')
  const [scan, setScan] = useState(false)
  const [down, setDown] = useState(false)
  const [ring, setRing] = useState(0)
  const [hit, setHit] = useState(false)

  // Fade the hero away as the page scrolls on.
  useEffect(() => onFrame(() => hero.current?.style.setProperty('--hp', String(clamp(window.scrollY / window.innerHeight)))), [])

  // Pause the demo when the hero is off screen; restart it when the layout width changes.
  useEffect(() => {
    const el = hero.current
    if (!el) return
    const io = new IntersectionObserver(([e]) => setVisible(e.intersectionRatio > 0.45), { threshold: [0, 0.45, 1] })
    io.observe(el)
    let w = window.innerWidth
    const onResize = () => {
      if (window.innerWidth !== w) {
        w = window.innerWidth
        setEpoch((n) => n + 1)
      }
    }
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && setRunning(false)
    window.addEventListener('resize', onResize)
    window.addEventListener('keydown', onKey)
    return () => {
      io.disconnect()
      window.removeEventListener('resize', onResize)
      window.removeEventListener('keydown', onKey)
    }
  }, [])

  // The self-driving demo.
  useEffect(() => {
    const st = stage.current
    const a = cx.current
    const b = cy.current
    const hl = sel.current
    const dk = dock.current
    if (!st || !a || !b || !hl || !dk) return

    const point = (q: string, fx: number, fy: number): Pt => {
      const s = st.getBoundingClientRect()
      const el = st.querySelector(q)
      if (!el) return { x: s.width / 2, y: s.height / 2 }
      const r = el.getBoundingClientRect()
      return { x: r.left - s.left + r.width * fx, y: r.top - s.top + r.height * fy }
    }
    // Layout numbers, so the bar's entrance animation does not skew the parking spot.
    const home = (): Pt => ({ x: dk.offsetLeft + dk.offsetWidth * 0.3, y: dk.offsetTop - 54 })
    const place = (p: Pt, ms: number) => {
      a.style.transition = ms ? `transform ${ms}ms ${EASE_X}` : 'none'
      b.style.transition = ms ? `transform ${ms}ms ${EASE_Y}` : 'none'
      a.style.transform = `translate3d(${p.x}px,0,0)`
      b.style.transform = `translate3d(0,${p.y}px,0)`
    }
    const clearSel = () => {
      hl.style.transition = 'none'
      hl.style.transform = 'scaleX(0)'
      hl.style.opacity = '1'
    }

    place(home(), 0)
    clearSel()
    setScan(false)
    setDown(false)
    setHit(false)

    if (!running) {
      setMood('stopped')
      setText('Stopped. Press the mic to play.')
      return
    }
    setMood('listening')
    setText('Listening')
    if (reduced || !visible) return

    let alive = true
    const timers: number[] = []
    const wait = (ms: number) =>
      new Promise<void>((res, rej) => {
        timers.push(window.setTimeout(() => (alive ? res() : rej(new Error('stopped'))), ms))
      })
    const say = async (s: string) => {
      setMood('hearing')
      const words = s.split(' ')
      for (let i = 1; i <= words.length; i++) {
        setText(`“${words.slice(0, i).join(' ')}${i === words.length ? '”' : ''}`)
        await wait(150 + Math.random() * 110)
      }
      await wait(500)
    }
    const go = async (p: Pt, ms: number) => {
      place(p, ms)
      await wait(ms + 80)
    }
    const rest = async (ms: number) => {
      setMood('listening')
      setText('Listening')
      await go(home(), 950)
      await wait(ms)
    }

    const run = async () => {
      await wait(2000)
      for (;;) {
        await say('What’s on my screen?')
        setMood('looking')
        setText('Looking')
        setScan(true)
        await wait(1850)
        setScan(false)
        setMood('done')
        setText('A landing page for Glide.')
        await wait(2500)
        await rest(900)

        await say('Select the headline.')
        setMood('working')
        setText('Working')
        await go(point('[data-glide="headline"]', 0, 0.58), 1050)
        setDown(true)
        await wait(180)
        hl.style.transition = `transform 950ms ${EASE_X}`
        hl.style.transform = 'scaleX(1)'
        await go(point('[data-glide="headline"]', 1, 0.58), 950)
        setDown(false)
        setMood('done')
        setText('Done')
        await wait(1700)
        hl.style.transition = 'opacity .5s'
        hl.style.opacity = '0'
        await rest(700)
        clearSel()

        await say('Find the download.')
        setMood('working')
        setText('Working')
        await go(point('[data-glide="primary"]', 0.5, 0.56), 1250)
        setDown(true)
        setRing((n) => n + 1)
        await wait(170)
        setDown(false)
        setHit(true)
        setMood('done')
        setText('Found it. That click is yours.')
        await wait(2800)
        setHit(false)
        await rest(1600)
      }
    }
    run().catch(() => {})
    return () => {
      alive = false
      timers.forEach(clearTimeout)
    }
  }, [running, visible, reduced, epoch])

  // Stars, and the light trail the cursor leaves behind.
  useEffect(() => {
    const c = canvas.current
    const h = hero.current
    const t = tip.current
    const ctx = c?.getContext('2d')
    if (!c || !h || !t || !ctx) return
    const dpr = Math.min(window.devicePixelRatio || 1, 2)
    const w = h.clientWidth
    const hh = h.clientHeight
    c.width = w * dpr
    c.height = hh * dpr
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
    const key = `${w}x${hh}`
    if (stars.current.key !== key) {
      stars.current = {
        key,
        list: Array.from({ length: Math.round((w * hh) / 9500) }, () => ({
          x: Math.random() * w,
          y: Math.random() * hh,
          r: Math.random() * 1.1 + 0.25,
          p: Math.random() * 6.28,
          s: 0.3 + Math.random() * 1.1,
        })),
      }
    }
    const trail: { x: number; y: number; t: number }[] = []
    let raf = 0
    const draw = (now: number) => {
      ctx.clearRect(0, 0, w, hh)
      ctx.fillStyle = '#cfe2ff'
      for (const s of stars.current.list) {
        ctx.globalAlpha = reduced ? 0.5 : 0.18 + 0.62 * (0.5 + 0.5 * Math.sin((now / 1000) * s.s + s.p))
        ctx.beginPath()
        ctx.arc(s.x, s.y, s.r, 0, 6.283)
        ctx.fill()
      }
      ctx.globalAlpha = 1
      if (reduced || !visible) return
      const hr = h.getBoundingClientRect()
      const tr = t.getBoundingClientRect()
      const x = tr.left - hr.left
      const y = tr.top - hr.top
      const last = trail[trail.length - 1]
      if (last && Math.hypot(x - last.x, y - last.y) > 180) trail.length = 0
      if (!last || Math.hypot(x - last.x, y - last.y) > 1.5) trail.push({ x, y, t: now })
      while (trail.length && now - trail[0].t > TRAIL_MS) trail.shift()
      ctx.lineCap = 'round'
      for (let i = 1; i < trail.length; i++) {
        const k = 1 - (now - trail[i].t) / TRAIL_MS
        ctx.strokeStyle = `rgba(134,214,255,${k * 0.8})`
        ctx.lineWidth = 1 + k * 4.5
        ctx.beginPath()
        ctx.moveTo(trail[i - 1].x, trail[i - 1].y)
        ctx.lineTo(trail[i].x, trail[i].y)
        ctx.stroke()
      }
      raf = requestAnimationFrame(draw)
    }
    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [visible, reduced, epoch])

  const order: Platform[] = platform === 'win' ? ['win', 'mac'] : ['mac', 'win']

  return (
    <section id="top" ref={hero} className="hero" data-scan={scan ? '1' : '0'}>
      <div className="hero-sky" />
      <canvas ref={canvas} className="hero-canvas" aria-hidden="true" />

      <div className="hero-stage" ref={stage}>
        <div className="finder" aria-hidden="true">
          <i />
          <i />
          <i />
          <i />
          <b />
        </div>

        <div className="wrap flex flex-1 flex-col justify-center pt-[clamp(5.5rem,12svh,7rem)] pb-[clamp(7rem,17svh,10rem)]">
          <p className="eyebrow rv" style={delay(150)}>
            Voice and vision computer control
          </p>
          <h1 className="display hero-title lines mt-5 md:mt-6">
            <span className="line">
              <span className="said">Say it.</span>
            </span>
            <span className="line">
              <span style={delay(120)}>
                <span data-glide="headline" className="relative isolate inline-block">
                  Glide does it.
                  <i ref={sel} className="sel" aria-hidden="true" />
                </span>
              </span>
            </span>
          </h1>

          <div className="mt-8 grid items-end gap-8 lg:mt-[clamp(1.5rem,5svh,3rem)] lg:grid-cols-[minmax(0,36rem)_auto] lg:justify-between">
            <p className="lead rv" style={delay(450)}>
              The best open-source alternative to Skydive. Glide hears you, sees your screen, and works your Mac or
              Windows PC in real time. Bring your own Gemini key. No ChatGPT Pro subscription.
            </p>
            <div className="rv flex flex-col gap-3 sm:flex-row" style={delay(600)}>
              {order.map((os, i) => (
                <a
                  key={os}
                  href={DOWNLOADS[os].url}
                  data-glide={i === 0 ? 'primary' : undefined}
                  className={`btn ${i === 0 ? 'btn-primary' : 'btn-ghost'} ${i === 0 && hit ? 'is-hit' : ''}`}
                >
                  <OsIcon os={os} />
                  {DOWNLOADS[os].label}
                </a>
              ))}
            </div>
          </div>
        </div>

        <a href="#how" className="nav-link absolute bottom-9 left-5 hidden items-center gap-2 font-mono text-xs tracking-[0.16em] uppercase xl:flex md:left-10">
          <ArrowDown size={14} /> Scroll to watch it work
        </a>

        <div className="hud-dock" ref={dock}>
          <Hud mood={mood} text={text} onMic={() => setRunning(true)} onStop={() => setRunning(false)} />
        </div>

        <div className="gcur" ref={cx} data-down={down ? '1' : '0'} aria-hidden="true">
          <div className="gcur-y" ref={cy}>
            <i className="gcur-light" />
            <GlideCursor className="gcur-art" />
            <i key={ring} className={ring ? 'ring go' : 'ring'} />
            <span className="gcur-tip" ref={tip} />
          </div>
        </div>
      </div>
    </section>
  )
}
