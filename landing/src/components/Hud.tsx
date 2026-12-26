import { Keyboard, Mic } from 'lucide-react'

export type Mood = 'listening' | 'hearing' | 'looking' | 'working' | 'done' | 'stopped'

type Props = {
  mood: Mood
  text: string
  /** Pass handlers to make the mic and Stop buttons real controls. Without them the bar is a picture. */
  onMic?: () => void
  onStop?: () => void
}

/** Glide's listening bar: status dot, status or transcript, mic, keyboard, Stop. */
export function Hud({ mood, text, onMic, onStop }: Props) {
  const live = Boolean(onMic && onStop)
  return (
    <div className="hud" data-mood={mood} role={live ? 'group' : undefined} aria-label={live ? 'Demo controls' : undefined}>
      <span className="hud-dot" />
      <span className="hud-text" aria-hidden={live || undefined}>
        {text}
      </span>
      {live ? (
        <button type="button" className="hud-btn hud-mic" data-glide="mic" onClick={onMic} aria-label="Play the demo">
          <Mic strokeWidth={2.4} />
        </button>
      ) : (
        <span className="hud-btn hud-mic">
          <Mic strokeWidth={2.4} />
        </span>
      )}
      <span className="hud-btn hud-kbd">
        <Keyboard strokeWidth={2} />
      </span>
      {live ? (
        <button type="button" className="hud-btn hud-stop" onClick={onStop} aria-label="Stop the demo">
          Stop
        </button>
      ) : (
        <span className="hud-btn hud-stop">Stop</span>
      )}
    </div>
  )
}
