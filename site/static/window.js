// Manette's window, live in the page. The app's own code, compiled to WebAssembly, lays out every
// frame; this file paints it on a canvas and hands it the pointer, the keys and the time.
//
// The layout of what it reads is Blood's (pkg/ui/web, © 2026 Anomaly, MIT License).
// The icons are Lucide's (ISC License): SF Symbols stay on the Mac.

const EVENT = { tick: 0, resize: 2, move: 3, down: 4, up: 5, scroll: 6, key: 7, blur: 12, access: 17 }
const PRESS = 1
const FOCUS = 2
const OVERLAY = 4
const NO_CLIP = 0xffffffff

/** Bytes of one item of each plane of a frame. */
const PLANES = { quads: 80, tris: 64, strokes: 64, icons: 48, runs: 64, clips: 32, text: 1, controls: 64, names: 1, asked: 1 }

/** The styles of the app's text (blood/look.blood): how heavy, and its size. */
const WEIGHTS = [400, 500, 600]
const STYLES = [[0, 13], [1, 13], [2, 13], [0, 12], [1, 12], [2, 12], [2, 11], [2, 15], [2, 24]]
const LETTERS = Array.from({ length: 95 }, (_, i) => String.fromCharCode(32 + i)).concat('—', '…', '·', '’', '⌘')
const fontOf = (face, size) => `${WEIGHTS[face] ?? 400} ${size}px system-ui,-apple-system,sans-serif`
/** Where the letters stand in their line, as in site/demo/letters.blood. */
const BASE = 0.952
const LINE = 1.2

const circle = (x, y, r) => `M${x - r} ${y}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0`
const box = (x, y, w, h, r) => `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${2 * r - w}a${r} ${r} 0 0 1 ${-r} ${-r}v${2 * r - h}a${r} ${r} 0 0 1 ${r} ${-r}z`

/** The app's icons, on a grid of 24. */
const ICONS = {
  'square.grid.2x2': box(3, 3, 7, 7, 1) + box(14, 3, 7, 7, 1) + box(14, 14, 7, 7, 1) + box(3, 14, 7, 7, 1),
  'waveform.path.ecg': 'M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2',
  'info.circle': circle(12, 12, 10) + 'M12 16v-4M12 8h.01',
  'checkmark.circle': circle(12, 12, 10) + 'M9 12l2 2 4-4',
  'exclamationmark.circle': circle(12, 12, 10) + 'M12 8v4M12 16h.01',
  magnifyingglass: circle(11, 11, 8) + 'M21 21l-4.34-4.34',
  'arrow.down': 'M12 5v14M19 12l-7 7-7-7',
  'chevron.down': 'M6 9l6 6 6-6',
  'chevron.right': 'M9 18l6-6-6-6',
  gearshape: circle(12, 12, 8) + circle(12, 12, 2) + 'M12 2v2M12 22v-2M17 20.66l-1-1.73M11 10.27 7 3.34M20.66 17l-1.73-1M3.34 7l1.73 1M14 12h8M2 12h2M20.66 7l-1.73 1M3.34 17l1.73-1M17 3.34l-1 1.73M11 13.73l-4 6.93',
  ellipsis: circle(12, 12, 1) + circle(19, 12, 1) + circle(5, 12, 1),
  cpu: box(4, 4, 16, 16, 2) + box(8, 8, 8, 8, 1) + 'M12 20v2M12 2v2M17 20v2M17 2v2M2 12h2M2 17h2M2 7h2M20 12h2M20 17h2M20 7h2M7 20v2M7 2v2',
  memorychip: 'M6 19v-3M10 19v-3M14 19v-3M18 19v-3M8 11V9M16 11V9M12 11V9M2 15h20M2 7a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v1.1a2 2 0 0 0 0 3.837V17a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-5.1a2 2 0 0 0 0-3.837Z',
  bolt: 'M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z',
  internaldrive: 'M22 12H2M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11zM6 16h.01M10 16h.01',
  wifi: 'M12 20h.01M2 8.82a15 15 0 0 1 20 0M5 12.859a10 10 0 0 1 14 0M8.5 16.429a5 5 0 0 1 7 0',
  cube: 'M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16ZM3.3 7l8.7 5 8.7-5M12 22V12',
}

/** The invented apps: the colour of their tile, top to bottom, and what is drawn on it. */
const APPS = {
  'Video Editor': ['#8b5cf6', '#6d28d9', 'M20.2 6 3 11l-.9-2.4c-.3-1.1.3-2.2 1.3-2.5l13.5-4c1.1-.3 2.2.3 2.5 1.3ZM6.2 5.3l3.1 3.9M12.4 3.4l3.1 4M3 11h18v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z'],
  Browser: ['#38bdf8', '#0369a1', circle(12, 12, 10) + 'M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20M2 12h20'],
  'Video Call': ['#34d399', '#047857', box(2, 6, 14, 12, 2) + 'M16 13l5.223 3.482a.5.5 0 0 0 .777-.416V7.87a.5.5 0 0 0-.752-.432L16 10.5'],
  Music: ['#fb7185', '#be123c', 'M9 18V5l12-2v13' + circle(6, 18, 3) + circle(18, 16, 3)],
  Mail: ['#60a5fa', '#1d4ed8', box(2, 4, 20, 16, 2) + 'M22 7l-8.991 5.727a2 2 0 0 1-2.009 0L2 7'],
  Photos: ['#fdba74', '#ea580c', box(3, 3, 18, 18, 2) + circle(9, 9, 2) + 'M21 15l-3.086-3.086a2 2 0 0 0-2.828 0L6 21'],
  Notes: ['#fde047', '#ca8a04', 'M13.4 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7.4M2 6h4M2 10h4M2 14h4M2 18h4M21.378 5.626a1 1 0 1 0-3.004-3.004l-5.01 5.012a2 2 0 0 0-.506.854l-.837 2.87a.5.5 0 0 0 .62.62l2.87-.837a2 2 0 0 0 .854-.506z'],
}

const decoder = new TextDecoder()
const encoder = new TextEncoder()
const paths = new Map()

function pathOf(shape) {
  if (!paths.has(shape)) paths.set(shape, new Path2D(shape))
  return paths.get(shape)
}

function half(data, at) {
  const word = data.getUint16(at, true)
  const exponent = (word >> 10) & 31
  const fraction = word & 1023
  const size = exponent === 0 ? fraction * 2 ** -24 : (1024 + fraction) * 2 ** (exponent - 25)
  return word & 0x8000 ? -size : size
}

/** A colour of a frame, linear and multiplied by its alpha, as a canvas takes it. `null`: none. */
function ink(data, at) {
  const alpha = Math.min(1, half(data, at + 6))
  if (!(alpha > 0)) return null
  const channel = i => {
    const c = Math.min(1, Math.max(0, half(data, at + 2 * i) / alpha))
    return Math.round(255 * (c < 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055))
  }
  return `rgba(${channel(0)},${channel(1)},${channel(2)},${alpha})`
}

const floats = (data, at, count) => Array.from({ length: count }, (_, i) => data.getFloat32(at + 4 * i, true))
const halves = (data, at, count) => Array.from({ length: count }, (_, i) => half(data, at + 2 * i))

/** Every style's letters, as wide as this browser draws them. */
function measure(ctx) {
  return new Float32Array(STYLES.flatMap(([face, size]) => {
    ctx.font = fontOf(face, size)
    return [face, size, ...LETTERS.map(letter => ctx.measureText(letter).width)]
  }))
}

/** The app in its WebAssembly memory: `step` hands it an event and gives back the frame that follows. */
async function openApp(source, width, height, calm, letters) {
  const response = await fetch(source)
  if (!response.ok) throw Error(`${source}: HTTP ${response.status}`)
  const { instance: { exports: wasm } } = await WebAssembly.instantiate(await response.arrayBuffer(), {})
  wasm.__wasm_call_ctors()
  const buffers = {}

  /** Hands bytes over for the time of a call. */
  function lend(bytes, call) {
    const size = Math.max(1, bytes.byteLength)
    const at = wasm.blood_alloc(size, 16)
    new Uint8Array(wasm.memory.buffer, at, bytes.byteLength).set(new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength))
    const result = call(at)
    wasm.blood_free(at, size)
    return result
  }

  const handle = lend(letters, at => wasm.open_window(width, height, calm ? 1 : 0, at, letters.length))

  /** Copies a plane out of the app, in a place that grows with it. */
  function pull(name) {
    const read = wasm[`read_${name}`]
    const held = buffers[name] ??= { at: 0, room: 0 }
    const count = read(handle, held.at, held.room)
    if (count > held.room) {
      if (held.at) wasm.blood_free(held.at, held.room * PLANES[name])
      held.room = 2 * count
      held.at = wasm.blood_alloc(held.room * PLANES[name], 16)
      read(handle, held.at, held.room)
    }
    return { at: held.at, count }
  }

  return {
    step(now, kind = EVENT.tick, a = 0, b = 0, mods = 0) {
      const next = wasm.step_window(handle, BigInt(Math.max(0, Math.round(now * 1e6))), kind, mods, a, b)
      const frame = { next: next < 0 ? Infinity : next }
      for (const name in PLANES) frame[name] = pull(name)
      frame.data = new DataView(wasm.memory.buffer)
      return frame
    },
    search(typed) {
      const bytes = encoder.encode(typed)
      lend(bytes, at => wasm.search_for(handle, at, bytes.length))
    },
    read: () => wasm.next_reading(handle),
    dark: on => wasm.show_dark(handle, on ? 1 : 0),
    close: () => wasm.close_window(handle),
  }
}

/** What a frame is made of, bottom to top: under the overlays, by band, then shapes, icons, text. */
function layersOf(frame) {
  const { data } = frame
  const items = []
  const add = (plane, order, stride, draw, levelOf) => {
    for (let i = 0; i < frame[plane].count; i++) {
      const at = frame[plane].at + i * stride
      items.push([levelOf(at) * 8 + order, draw, at])
    }
  }
  const level = flags => (flags & OVERLAY ? 256 : 0) + ((flags >>> 8) & 255)
  add('quads', 0, 80, drawQuad, at => level(data.getUint32(at + 36, true)))
  add('tris', 1, 64, drawTriangle, at => level(data.getUint32(at + 52, true)))
  add('strokes', 2, 64, drawStroke, at => level(data.getUint32(at + 56, true)))
  add('icons', 3, 48, drawIcon, at => {
    const kind = data.getUint8(at + 42)
    return (kind & 128 ? 256 : 0) + (((kind >> 2) & 15) | (data.getUint8(at + 43) & 0xf0))
  })
  add('runs', 4, 64, drawText, at => {
    const align = data.getUint8(at + 43)
    return (align & 128 ? 256 : 0) + ((align & 72) === 72 ? data.getUint32(at + 20, true) & 255 : 0)
  })
  return items.sort((one, other) => one[0] - other[0])
}

/** Keeps what follows inside a clip of the frame, or inside the one written at `at`. */
function clip(ctx, frame, indexed, slot, at) {
  const { data, clips } = frame
  if (indexed && slot === NO_CLIP) return
  const from = indexed ? clips.at + slot * 32 : at
  const [x, y, w, h] = floats(data, from, 4)
  if (!x && !y && !w && !h) return
  ctx.beginPath()
  if (indexed) ctx.roundRect(x, y, w, h, floats(data, from + 16, 4))
  else ctx.rect(x, y, w, h)
  ctx.clip()
}

function drawQuad(ctx, frame, at) {
  const { data } = frame
  const [x, y, w, h] = floats(data, at, 4)
  const flags = data.getUint32(at + 36, true)
  clip(ctx, frame, flags & 32, flags >>> 16, at + 16)
  const radii = halves(data, at + 40, 4)
  const border = half(data, at + 48)
  const fill = ink(data, at + 56)
  const [blur, down, , shade] = halves(data, at + 72, 4)
  ctx.beginPath()
  ctx.roundRect(x, y, w, h, radii)
  if (blur > 0 && shade > 0 && fill) {
    ctx.shadowColor = `rgba(0,0,0,${shade})`
    ctx.shadowBlur = blur * ctx.getTransform().a
    ctx.shadowOffsetY = down * ctx.getTransform().a
  }
  if (fill) {
    ctx.fillStyle = fill
    ctx.fill()
  }
  ctx.shadowColor = 'transparent'
  const edge = border > 0 && ink(data, at + 64)
  if (edge) {
    ctx.clip()
    ctx.lineWidth = 2 * border
    ctx.strokeStyle = edge
    ctx.stroke()
  }
}

/** Triangles of one colour that follow each other are one shape: no line shows between them. */
function drawTriangle(ctx, frame, at, group) {
  const { data } = frame
  clip(ctx, frame, true, data.getUint32(at + 48, true))
  ctx.beginPath()
  for (const one of group) {
    const [ax, ay, bx, by, cx, cy] = floats(data, one, 6)
    const turns = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay) > 0
    ctx.moveTo(ax, ay)
    ctx.lineTo(turns ? bx : cx, turns ? by : cy)
    ctx.lineTo(turns ? cx : bx, turns ? cy : by)
    ctx.closePath()
  }
  ctx.fillStyle = ink(data, at + 24) ?? 'transparent'
  ctx.fill()
}

/** The lines of a graph, end to end in one colour, are one line. */
function drawStroke(ctx, frame, at, group) {
  const { data } = frame
  clip(ctx, frame, true, data.getUint32(at + 48, true))
  ctx.beginPath()
  let last = null
  for (const one of group) {
    const [x, y] = floats(data, one, 2)
    const [toX, toY] = floats(data, one + 16, 2)
    if (!last || last[0] !== x || last[1] !== y) ctx.moveTo(x, y)
    ctx.lineTo(toX, toY)
    last = [toX, toY]
  }
  ctx.lineWidth = 2 * data.getFloat32(at + 24, true)
  ctx.lineCap = ctx.lineJoin = 'round'
  ctx.strokeStyle = ink(data, at + 40) ?? 'transparent'
  ctx.stroke()
}

function drawIcon(ctx, frame, at) {
  const { data, text } = frame
  const [x, y, w, h] = floats(data, at, 4)
  const kind = data.getUint8(at + 42)
  clip(ctx, frame, kind & 64, data.getUint32(at + 16, true), at + 16)
  const name = decoder.decode(new Uint8Array(data.buffer, text.at + data.getUint32(at + 32, true), data.getUint32(at + 36, true)))
  ctx.lineCap = ctx.lineJoin = 'round'
  const app = (kind & 3) === 1 && APPS[name]
  const side = Math.min(w, h)
  if (app) {
    const paint = ctx.createLinearGradient(0, y, 0, y + h)
    paint.addColorStop(0, app[0])
    paint.addColorStop(1, app[1])
    ctx.fillStyle = paint
    ctx.beginPath()
    ctx.roundRect(x + 1, y + 1, w - 2, h - 2, 0.24 * w)
    ctx.fill()
    ctx.translate(x + 0.22 * w, y + 0.22 * h)
    ctx.scale((0.56 * side) / 24, (0.56 * side) / 24)
    ctx.lineWidth = 2.6
    ctx.strokeStyle = '#fff'
    ctx.stroke(pathOf(app[2]))
    return
  }
  const shape = ICONS[name]
  if (!shape) return
  const [red, green, blue, alpha] = new Uint8Array(data.buffer, at + 44, 4)
  ctx.translate(x + (w - side) / 2, y + (h - side) / 2)
  ctx.scale(side / 24, side / 24)
  ctx.lineWidth = 2
  ctx.strokeStyle = `rgba(${red},${green},${blue},${alpha / 255})`
  ctx.stroke(pathOf(shape))
}

function drawText(ctx, frame, at) {
  const { data, text } = frame
  const [x, y, w, h] = floats(data, at, 4)
  const length = data.getUint32(at + 36, true)
  if (!length) return
  const align = data.getUint8(at + 43)
  clip(ctx, frame, align & 64, data.getUint32(at + 16, true), at + 16)
  const [red, green, blue, alpha] = new Uint8Array(data.buffer, at + 44, 4)
  const size = data.getUint16(at + 40, true) / 16
  ctx.font = fontOf(data.getUint8(at + 42), size)
  ctx.fillStyle = `rgba(${red},${green},${blue},${alpha / 255})`
  const words = decoder.decode(new Uint8Array(data.buffer, text.at + data.getUint32(at + 32, true), length))
  const scale = ctx.getTransform().a
  const lines = h > 2 * LINE * size - 1 ? linesOf(ctx, words, w) : [words]
  const top = y + (h - lines.length * LINE * size) / 2
  lines.forEach((line, i) => {
    const base = top + (LINE * i + BASE) * size
    ctx.fillText(line, x, Math.round(base * scale) / scale)
  })
}

/** Words go to the next line whole, as the app counted them. */
function linesOf(ctx, text, width) {
  const lines = []
  for (const word of text.split(' ')) {
    const longer = lines.length ? `${lines.at(-1)} ${word}` : word
    if (lines.length && ctx.measureText(longer).width <= width + 0.01) lines[lines.length - 1] = longer
    else lines.push(word)
  }
  return lines
}

function paint(ctx, frame, scale) {
  ctx.setTransform(scale, 0, 0, scale, 0, 0)
  ctx.clearRect(0, 0, ctx.canvas.width, ctx.canvas.height)
  ctx.fontKerning = 'none'
  const items = layersOf(frame)
  for (let i = 0; i < items.length; i++) {
    const [level, draw, at] = items[i]
    const group = [at]
    if (draw === drawTriangle || draw === drawStroke) {
      while (items[i + 1]?.[0] === level && joins(frame.data, at, items[i + 1][2], draw === drawStroke ? 40 : 24)) group.push(items[++i][2])
    }
    ctx.save()
    draw(ctx, frame, at, group)
    ctx.restore()
  }
}

/** Whether two shapes have the same colour, the same clip and the same width. */
function joins(data, one, other, inkAt) {
  return data.getBigUint64(one + inkAt, true) === data.getBigUint64(other + inkAt, true)
    && data.getUint32(one + 48, true) === data.getUint32(other + 48, true)
    && (inkAt !== 40 || data.getFloat32(one + 24, true) === data.getFloat32(other + 24, true))
}

/** What can be used without a pointer, from the app's own description of its window. */
function controlsOf(frame) {
  const { data, controls, names } = frame
  const said = (at, length) => decoder.decode(new Uint8Array(data.buffer, names.at + at, length))
  return Array.from({ length: controls.count }, (_, i) => {
    const at = controls.at + 64 * i
    return {
      id: data.getBigUint64(at, true),
      box: floats(data, at + 16, 4),
      name: said(data.getUint32(at + 32, true), data.getUint32(at + 36, true)),
      value: said(data.getUint32(at + 40, true), data.getUint32(at + 44, true)),
      field: data.getUint8(at + 56) === 8,
      open: (data.getUint8(at + 57) & 2) !== 0,
      button: data.getUint8(at + 56) === 7 || (data.getUint8(at + 57) & 16) !== 0,
    }
  }).filter(control => control.field || control.button || control.value)
}

/**
 * Opens the window in `frame`, which holds a canvas and an empty element for its controls.
 * `least`: the narrowest the app's window goes; in less room it is drawn smaller.
 * `onchange`: called when controls came or went, which is when the window shows something else.
 */
export async function openWindow(frame, source, { least = 880, ratio = 0.63, onchange } = {}) {
  const canvas = frame.querySelector('canvas')
  const access = frame.querySelector('[data-controls]')
  const ctx = canvas.getContext('2d')
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
  const sizeOf = () => {
    const wide = Math.max(least, frame.clientWidth)
    return { wide, high: Math.round(wide * ratio), shown: frame.clientWidth / wide }
  }
  let size = sizeOf()
  ctx.fontKerning = 'none'
  const app = await openApp(source, size.wide, size.high, calm, measure(ctx))
  let last = null
  let raf = 0
  let timer = 0
  let used = false
  let visible = true
  let closed = false
  const nodes = new Map()

  function send(kind, a, b, mods) {
    if (closed) return
    last = app.step(performance.now(), kind, a, b, mods)
    paint(ctx, last, canvas.width / size.wide)
    mirror()
    const asked = decoder.decode(new Uint8Array(last.data.buffer, last.asked.at, last.asked.count))
    if (asked) location.assign(`/process/${asked}/`)
    cancelAnimationFrame(raf)
    clearTimeout(timer)
    if (last.next === 0) raf = requestAnimationFrame(() => send())
    else if (last.next !== Infinity) timer = setTimeout(() => send(), Math.max(0, last.next - performance.now()))
  }

  const act = (what, id) => send(EVENT.access, Number(id & 0xffffffffn) | 0, Number(id >> 32n) | 0, what)

  /** What the app describes without calling it a button answers to the pointer alone. */
  function clickOn(node) {
    const at = [16 * (node.offsetLeft + node.offsetWidth / 2), 16 * (node.offsetTop + node.offsetHeight / 2)].map(Math.round)
    send(EVENT.move, ...at)
    send(EVENT.down, ...at)
    send(EVENT.up, ...at)
    send(EVENT.move, -16, -16)
  }

  function button(control) {
    const node = document.createElement('button')
    node.type = 'button'
    node.addEventListener('click', () => {
      if (control.button) act(PRESS, control.id)
      else clickOn(node)
    })
    node.addEventListener('focus', () => act(FOCUS, control.id))
    node.addEventListener('blur', () => act(FOCUS, 0n))
    return node
  }

  /** The browser's own field, whose text is painted by the app. */
  function field(control) {
    const node = document.createElement('input')
    node.value = control.value
    node.autocomplete = 'off'
    node.spellcheck = false
    node.addEventListener('input', () => {
      app.search(node.value)
      send()
    })
    return node
  }

  /** Real HTML controls over the painted ones, for the keyboard and for screen readers. */
  function mirror() {
    const live = new Set()
    let changed = false
    for (const control of controlsOf(last)) {
      live.add(control.id)
      let node = nodes.get(control.id)
      if (!node) {
        node = control.field ? field(control) : button(control)
        nodes.set(control.id, node)
        changed = true
        access.append(node)
      }
      node.setAttribute('aria-label', control.name || control.value)
      node.ariaExpanded = control.open ? 'true' : null
      const [x, y, w, h] = control.box
      node.style.cssText = `left:${x}px;top:${y}px;width:${w}px;height:${h}px`
    }
    for (const [id, node] of nodes) {
      if (live.has(id)) continue
      nodes.delete(id)
      node.remove()
      changed = true
    }
    if (changed) onchange?.()
  }

  function resize() {
    size = sizeOf()
    const scale = Math.min(3, devicePixelRatio || 1) * size.shown
    canvas.width = Math.round(size.wide * scale)
    canvas.height = Math.round(size.high * scale)
    frame.style.setProperty('--shown', size.shown)
    send(EVENT.resize, size.wide * 16, size.high * 16)
  }

  const place = event => {
    const box = canvas.getBoundingClientRect()
    return [Math.round((16 * (event.clientX - box.left) * size.wide) / box.width), Math.round((16 * (event.clientY - box.top) * size.high) / box.height)]
  }
  const stop = new AbortController()
  const on = (target, type, act, options) => target.addEventListener(type, act, { signal: stop.signal, ...options })
  on(canvas, 'pointermove', event => send(EVENT.move, ...place(event)))
  on(canvas, 'pointerleave', () => send(EVENT.move, -16, -16))
  on(canvas, 'pointercancel', () => send(EVENT.blur))
  // A finger that starts to scroll the page has not pressed anything: the press waits for the click.
  on(canvas, 'pointerdown', event => {
    if (event.pointerType !== 'mouse' || event.button) return
    canvas.setPointerCapture(event.pointerId)
    used = true
    send(EVENT.down, ...place(event))
  })
  on(canvas, 'pointerup', event => {
    if (event.pointerType === 'mouse' && !event.button) send(EVENT.up, ...place(event))
  })
  on(canvas, 'click', event => {
    if (event.pointerType === 'mouse') return
    used = true
    send(EVENT.down, ...place(event))
    send(EVENT.up, ...place(event))
    send(EVENT.move, -16, -16)
  })
  // The page keeps its scrolling until the window has been clicked.
  on(canvas, 'wheel', event => {
    if (!used || event.ctrlKey) return
    event.preventDefault()
    send(EVENT.move, ...place(event))
    send(EVENT.scroll, Math.round(-16 * event.deltaX), Math.round(-16 * event.deltaY))
  }, { passive: false })
  on(document, 'pointerdown', event => { used = used && frame.contains(event.target) })
  on(frame, 'keydown', event => {
    if (event.key !== 'Escape') return
    document.activeElement?.blur()
    send(EVENT.key, 27)
  })

  const watcher = new IntersectionObserver(([entry]) => { visible = entry.isIntersecting })
  watcher.observe(frame)
  const sizes = new ResizeObserver(() => { if (frame.clientWidth) resize() })
  sizes.observe(frame)
  // A reading every two seconds, as the app takes them, while somebody looks.
  const readings = setInterval(() => {
    if (visible && !document.hidden) {
      app.read()
      send()
    }
  }, 2000)
  resize()

  return {
    dark(on) {
      app.dark(on)
      send()
    },
    /** Whether the window has a button of that name. */
    has: name => controlsOf(last).some(control => control.name === name),
    press(name) {
      const control = controlsOf(last).find(one => one.name === name)
      if (control) act(PRESS, control.id)
    },
    close() {
      closed = true
      stop.abort()
      watcher.disconnect()
      sizes.disconnect()
      clearInterval(readings)
      clearTimeout(timer)
      cancelAnimationFrame(raf)
      access.replaceChildren()
      app.close()
    },
  }
}
