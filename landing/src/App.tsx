import { useState } from 'react'
import { detectPlatform, useReveal, type Platform } from './lib/scroll'
import { Nav } from './components/Nav'
import { Hero } from './components/Hero'
import { Demo } from './components/Demo'
import { Phrases, Why } from './components/Why'
import { Setup } from './components/Setup'
import { Closing, Faq } from './components/Closing'

export default function App() {
  const [platform, setPlatform] = useState<Platform>(detectPlatform)
  useReveal()

  return (
    <>
      <a href="#main" className="skip">
        Skip to content
      </a>
      <Nav />
      <main id="main">
        <Hero platform={platform} />
        <Demo />
        <Phrases />
        <Why platform={platform} setPlatform={setPlatform} />
        <Setup />
        <Faq />
        <Closing platform={platform} />
      </main>
    </>
  )
}
