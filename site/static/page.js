// What moves in the pages of Manette's site. Every page can be read without it.

const find = (selector, from = document) => from.querySelector(selector)
const all = (selector, from = document) => [...from.querySelectorAll(selector)]

/** Tabs: one panel at a time, and the arrow keys go from one to the next. */
for (const list of all('[role=tablist]')) {
  const tabs = all('[role=tab]', list)
  function choose(chosen) {
    for (const tab of tabs) {
      const on = tab === chosen
      tab.setAttribute('aria-selected', on)
      tab.tabIndex = on ? 0 : -1
      document.getElementById(tab.getAttribute('aria-controls')).hidden = !on
    }
  }
  list.addEventListener('click', event => {
    const tab = event.target.closest('[role=tab]')
    if (tab) choose(tab)
  })
  list.addEventListener('keydown', event => {
    const at = tabs.indexOf(document.activeElement)
    const to = { ArrowRight: at + 1, ArrowLeft: at - 1, Home: 0, End: tabs.length - 1 }[event.key]
    if (at < 0 || to === undefined) return
    event.preventDefault()
    const tab = tabs.at(to % tabs.length)
    choose(tab)
    tab.focus()
  })
}

for (const button of all('.copy')) {
  const label = button.textContent
  const code = find('code', button.parentElement)
  // The note at the end of a line is for the reader, not for the terminal.
  const command = [...code.childNodes].filter(node => node.nodeName !== 'I').map(node => node.textContent).join('').trim()
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(command)
      button.textContent = 'copied'
    } catch {
      getSelection().selectAllChildren(code)
      button.textContent = 'press ⌘C'
    }
    setTimeout(() => { button.textContent = label }, 1600)
  })
}

const scenes = all('canvas[data-scene]')
if (scenes.length) import('./scenes.js').then(({ print }) => scenes.forEach(print))

/** The bars fill when they come into view. */
const seen = new IntersectionObserver(entries => {
  for (const { isIntersecting, target } of entries) {
    if (!isIntersecting) continue
    target.classList.add('seen')
    seen.unobserve(target)
  }
}, { threshold: 0.35 })
all('[data-seen]').forEach(part => seen.observe(part))

/** The app's window, on the first page. */
const frame = find('[data-window]')
if (frame) live(frame)

function live(frame) {
  const HEAVY = 'Quit Video Editor'
  const part = frame.closest('.live')
  const room = frame.parentElement
  const [now, next, end] = ['now', 'next', 'end'].map(name => find(`[data-${name}]`, part))
  const first = [now.textContent, next.textContent]
  const modes = all('[data-dark]', part)
  const dark = () => modes.some(mode => mode.dataset.dark === 'true' && mode.getAttribute('aria-pressed') === 'true')
  let app = null

  /** The words above the window follow what happens in it. */
  function caption() {
    const heavy = app.has(HEAVY)
    end.disabled = !heavy
    const words = heavy ? first : ['that is all there is to it.', 'look around, everything works.']
    now.textContent = words[0]
    next.textContent = words[1]
  }

  async function open() {
    const { openWindow } = await import('./window.js')
    app?.close()
    app = null
    const opened = await openWindow(frame, frame.dataset.window, { onchange: () => app && caption() })
    app = opened
    app.dark(dark())
    frame.classList.add('open')
    caption()
  }

  for (const mode of modes) {
    mode.addEventListener('click', () => {
      modes.forEach(one => one.setAttribute('aria-pressed', one === mode))
      app?.dark(dark())
    })
  }
  find('[data-again]', part).addEventListener('click', open)
  end.addEventListener('click', () => app?.press(HEAVY))

  // On a phone the names come first: the window opens past its own menu.
  if (room.scrollWidth > room.clientWidth) room.scrollLeft = 0.227 * frame.clientWidth - 12

  // The picture of the window stands in until the page has settled.
  const start = () => new IntersectionObserver((entries, watcher) => {
    if (!entries.some(entry => entry.isIntersecting)) return
    watcher.disconnect()
    open().catch(error => {
      console.error(error)
      part.classList.add('still')
    })
  }, { rootMargin: '300px' }).observe(frame)
  if (document.readyState === 'complete') start()
  else addEventListener('load', start, { once: true })
}
