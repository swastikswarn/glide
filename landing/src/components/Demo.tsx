import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { Compass, Mail, Music, NotebookPen, Search, Settings, Smile, Wifi } from 'lucide-react'
import { clamp, ease, onFrame, span } from '../lib/scroll'
import { GlideCursor } from './Icons'
import { Hud, type Mood } from './Hud'

const beats = [
  { title: 'Say it.', said: true, body: 'Say the request out loud, or type it when the room is quiet. Glide hears you in real time.' },
  { title: 'Glide looks.', body: 'It sees the screen you are talking about, so “that button” means the one in front of you.' },
  { title: 'Glide does it.', body: 'It opens apps, clicks, types, and scrolls. Press Escape and it stops.' },
]

const REQUEST = 'Open Notes and start a grocery list.'.split(' ')
const NOTE = ['Groceries', 'Milk', 'Eggs', 'Coffee']
const NOTE_LEN = NOTE.reduce((n, s) => n + s.length, 0)

const apps = [
  { Icon: Smile, bg: 'linear-gradient(#49a8ff,#1765e0)', color: '#fff' },
  { Icon: Compass, bg: 'linear-gradient(#f7f9fc,#cdd5e2)', color: '#1a6fe8' },
  { Icon: Mail, bg: 'linear-gradient(#62cdfb,#1e7cf2)', color: '#fff' },
  { Icon: Music, bg: 'linear-gradient(#ff6676,#e0245e)', color: '#fff' },
  { Icon: NotebookPen, bg: 'linear-gradient(#ffe37a,#f5b400)', color: '#4a3600', target: true },
  { Icon: Settings, bg: 'linear-gradient(#a3acbb,#5b6474)', color: '#fff' },
]

export function Demo() {
  const section = useRef<HTMLElement>(null)
  const screen = useRef<HTMLDivElement>(null)
  const notes = useRef<HTMLSpanElement>(null)
  const cursor = useRef<HTMLDivElement>(null)
  const path = useRef<SVGPathElement>(null)

  const [beat, setBeat] = useState(0)
  const [words, setWords] = useState(0)
  const [chars, setChars] = useState(0)
  const [phase, setPhase] = useState<'idle' | 'say' | 'look' | 'work' | 'done'>('idle')

  useEffect(
    () =>
      onFrame(() => {
        const s = section.current
        const sc = screen.current
        const n = notes.current
        const cur = cursor.current
        const pa = path.current
        if (!s || !sc || !n || !cur || !pa) return
        const r = s.getBoundingClientRect()
        const vh = window.innerHeight
        if (r.top > vh * 1.5 || r.bottom < -vh * 0.5) return

        const enter = clamp((vh - r.top) / vh)
        const p = clamp(-r.top / (r.height - vh))
        const say = span(p, 0.04, 0.24)
        const scan = span(p, 0.3, 0.5)
        const move = ease(span(p, 0.54, 0.7))
        const click = span(p, 0.7, 0.76)
        const open = ease(span(p, 0.75, 0.83))
        const type = span(p, 0.84, 0.96)

        s.style.setProperty('--p', p.toFixed(4))
        sc.style.setProperty('--enter', enter.toFixed(4))
        sc.style.setProperty('--scan', scan.toFixed(4))
        sc.style.setProperty('--move', move.toFixed(4))
        sc.style.setProperty('--click', click.toFixed(4))
        sc.style.setProperty('--open', open.toFixed(4))

        // Cursor: a curved glide from where it was resting to the Notes icon, then into the window.
        const sr = sc.getBoundingClientRect()
        const nr = n.getBoundingClientRect()
        const x0 = sr.width * 0.17
        const y0 = sr.height * 0.42
        const x2 = nr.left - sr.left + nr.width * 0.5
        const y2 = nr.top - sr.top + nr.height * 0.5
        const cx = x0 + (x2 - x0) * 0.8
        const cy = y0 - sr.height * 0.14
        const t = move
        const qx = x0 + (cx - x0) * t
        const qy = y0 + (cy - y0) * t
        let x = (1 - t) * (1 - t) * x0 + 2 * (1 - t) * t * cx + t * t * x2
        let y = (1 - t) * (1 - t) * y0 + 2 * (1 - t) * t * cy + t * t * y2
        pa.setAttribute('d', `M${x0.toFixed(1)} ${y0.toFixed(1)} Q${qx.toFixed(1)} ${qy.toFixed(1)} ${x.toFixed(1)} ${y.toFixed(1)}`)
        x += (sr.width * 0.64 - x) * open
        y += (sr.height * 0.6 - y) * open
        cur.style.transform = `translate3d(${x.toFixed(1)}px,${y.toFixed(1)}px,0)`

        setBeat(p < 0.28 ? 0 : p < 0.52 ? 1 : 2)
        setWords(Math.ceil(say * REQUEST.length))
        setChars(Math.round(type * NOTE_LEN))
        setPhase(p < 0.04 ? 'idle' : p < 0.28 ? 'say' : p < 0.52 ? 'look' : p < 0.965 ? 'work' : 'done')
      }),
    [],
  )

  let mood: Mood = 'listening'
  let text = 'Listening'
  if (phase === 'say') {
    mood = words < REQUEST.length ? 'hearing' : 'listening'
    text = `“${REQUEST.slice(0, Math.max(1, words)).join(' ')}${words >= REQUEST.length ? '”' : ''}`
  } else if (phase === 'look') {
    mood = 'looking'
    text = 'Looking at your screen'
  } else if (phase === 'work') {
    mood = 'working'
    text = 'Working'
  } else if (phase === 'done') {
    mood = 'done'
    text = 'Done'
  }

  // Deal the typed characters out across the note's lines.
  let left = chars
  const typed = NOTE.map((line) => {
    const take = Math.min(left, line.length)
    left -= take
    return line.slice(0, take)
  })
  const caretAt = chars >= NOTE_LEN ? NOTE.length - 1 : typed.findIndex((s, i) => s.length < NOTE[i].length)

  return (
    <section id="how" ref={section} className="relative h-[430vh]">
      <div className="sticky top-0 flex h-[100svh] items-center overflow-hidden">
        <div className="wrap grid items-center gap-6 pt-[4.5rem] lg:grid-cols-[minmax(0,4fr)_minmax(0,9fr)] lg:gap-14">
          <div>
            <h2 className="eyebrow">How it works</h2>
            <div className="demo-rail mt-4 mb-6 lg:mb-10" aria-hidden="true">
              <i />
            </div>
            <div className="caps lg:space-y-9">
              {beats.map((b, i) => (
                <div key={b.title} className="cap" data-on={beat === i ? '1' : '0'}>
                  <p className="font-mono text-xs text-dim">0{i + 1}</p>
                  <h3 className={`display mt-1 text-[clamp(2rem,3.6vw,3.25rem)] ${b.said ? 'said' : ''}`}>{b.title}</h3>
                  <p className="mt-2 max-w-[26rem] leading-relaxed text-mist lg:mt-3 lg:text-lg">{b.body}</p>
                </div>
              ))}
            </div>
          </div>

          <div className="screen-box">
            <div ref={screen} className="screen" aria-hidden="true">
              <div className="mbar">
                <span>
                  <b>Finder</b>
                  <span>File</span>
                  <span>Edit</span>
                  <span className="hide-sm">View</span>
                  <span className="hide-sm">Go</span>
                </span>
                <span>
                  <GlideCursor />
                  <Wifi className="hide-sm" />
                  <Search className="hide-sm" />
                  <span>Tue 9:41</span>
                </span>
              </div>

              <div className="mock-hud">
                <Hud mood={mood} text={text} />
              </div>

              <div className="win">
                <div className="win-bar">
                  <i />
                  <i />
                  <i />
                  Notes
                </div>
                <div className="flex min-h-0 flex-1">
                  <div className="win-side">
                    <b>Groceries</b>
                    <span />
                    <span />
                    <span />
                  </div>
                  <div className="note">
                    {typed.map((s, i) =>
                      i === 0 ? (
                        <p key={i} className="note-title">
                          {s}
                          {caretAt === 0 && <span className="caret" />}
                        </p>
                      ) : (
                        <p key={i} className="note-item" style={{ opacity: s || caretAt === i ? 1 : 0 }}>
                          <i />
                          <span>
                            {s}
                            {caretAt === i && <span className="caret" />}
                          </span>
                        </p>
                      ),
                    )}
                  </div>
                </div>
              </div>

              <div className="dock">
                {apps.map(({ Icon, bg, color, target }, i) => (
                  <span
                    key={i}
                    ref={target ? notes : undefined}
                    className={`app ${target ? 'is-target' : ''}`}
                    style={{ background: bg, color, '--at': 0.3 + i * 0.06 } as CSSProperties}
                  >
                    <Icon strokeWidth={1.9} />
                    {target && <em className="tag">Notes</em>}
                  </span>
                ))}
              </div>

              <div className="scanbar" />
              <svg className="trail">
                <path ref={path} />
              </svg>
              <div className="mock-cur" ref={cursor}>
                <i className="mock-ring" />
                <GlideCursor />
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  )
}
