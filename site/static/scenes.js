// What the processes of macOS do, drawn small in light and in red, then printed in dots: each cell
// of the canvas is one dot, on or off by a threshold that repeats every eight (Bayer's matrix).

const BAYER = (() => {
  let matrix = [[0]]
  while (matrix.length < 8) {
    const n = matrix.length
    matrix = Array.from({ length: 2 * n }, (_, y) => Array.from({ length: 2 * n }, (_, x) =>
      4 * matrix[y % n][x % n] + [[0, 2], [3, 1]][Math.floor(y / n)][Math.floor(x / n)]))
  }
  return Float32Array.from(matrix.flat(), v => (v + 0.5) / 64)
})()

const INK = [243, 240, 238]
const RED = [230, 43, 70]
/** How many pixels of the page a dot takes. */
const DOT = 2

const { PI, sin, cos, min, max, abs } = Math
const TAU = 2 * PI
/** Light, 0 to 1, and red, 0 to 1. Red wins where it is on. */
const light = (v, a = 1) => `rgba(0,${Math.round(255 * v)},0,${a})`
const red = (v, a = 1) => `rgba(${Math.round(255 * v)},0,0,${a})`

function disc(c, x, y, r, paint) {
  c.fillStyle = paint
  c.beginPath()
  c.arc(x, y, r, 0, TAU)
  c.fill()
}

/** A ball lit from the upper left. */
function ball(c, x, y, r, bright = 1, tone = light) {
  const g = c.createRadialGradient(x - r * 0.4, y - r * 0.45, r * 0.05, x, y, r)
  g.addColorStop(0, tone(bright))
  g.addColorStop(0.55, tone(bright * 0.5))
  g.addColorStop(1, tone(bright * 0.1))
  disc(c, x, y, r, g)
}

function plate(c, x, y, w, h, r, from, to) {
  const g = c.createLinearGradient(x, y, x + w * 0.35, y + h)
  g.addColorStop(0, from)
  g.addColorStop(1, to)
  c.fillStyle = g
  c.beginPath()
  c.roundRect(x, y, w, h, r)
  c.fill()
}

function line(c, points, paint, width = 1) {
  c.strokeStyle = paint
  c.lineWidth = width
  c.lineJoin = c.lineCap = 'round'
  c.beginPath()
  points.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)))
  c.stroke()
}

/** A steady number for `i`, between 0 and 1. */
const still = i => abs(sin(i * 127.1 + 11.7) * 43758.5453) % 1

const SCENES = {
  // kernel_task: a chip whose cores are red with heat, and go quiet one after the other.
  chip(c, w, h, t) {
    const s = min(h * 0.74, w * 0.5), x = (w - s) / 2, y = (h - s) / 2
    for (let i = 0; i < 9; i++) {
      const at = s * (0.1 + 0.1 * i)
      for (const [px, py, pw, ph] of [[x - s * 0.13, y + at, s * 0.13, 2], [x + s, y + at, s * 0.13, 2], [x + at, y - s * 0.13, 2, s * 0.13], [x + at, y + s, 2, s * 0.13]]) {
        c.fillStyle = light(0.42)
        c.fillRect(px, py, pw, ph)
      }
      const far = 0.5 + 0.5 * sin(t * 1.7 + i * 2.1)
      line(c, [[x - s * 0.13, y + at], [x - s * (0.2 + 0.7 * still(i)), y + at]], light(0.16 + 0.2 * far))
      line(c, [[x + s * 1.13, y + at], [x + s * (1.2 + 0.7 * still(i + 9)), y + at]], light(0.16 + 0.2 * far))
    }
    plate(c, x, y, s, s, s * 0.05, light(0.85), light(0.2))
    plate(c, x + s * 0.045, y + s * 0.045, s * 0.91, s * 0.91, s * 0.03, light(0), light(0.07))
    for (let i = 0; i < 12; i++) {
      const cx = x + s * (0.115 + 0.2 * (i % 4)), cy = y + s * (0.18 + 0.23 * Math.floor(i / 4)), side = s * 0.17
      const hot = max(0, sin(t * 0.55 - i * 0.42))
      plate(c, cx, cy, side, side * 0.92, s * 0.015, light(0.62), light(0.18))
      const g = c.createRadialGradient(cx + side / 2, cy + side / 2, 1, cx + side / 2, cy + side / 2, side * 0.8)
      g.addColorStop(0, red(1, hot))
      g.addColorStop(1, red(1, 0))
      c.fillStyle = g
      c.fillRect(cx, cy, side, side * 0.92)
    }
  },

  // WindowServer: windows over windows, each drifting on its own.
  windows(c, w, h, t) {
    const ww = min(w * 0.34, h * 0.92), wh = ww * 0.64, count = 6
    const gapX = min(w * 0.115, ww * 0.42), gapY = (h * 0.9 - wh) / (count - 1), left = (w - ww - gapX * (count - 1)) / 2
    for (let i = 0; i < count; i++) {
      const deep = (i + 1) / count, bar = wh * 0.12
      const x = left + gapX * i + sin(t * 0.5 + i * 1.3) * 5, y = h * 0.05 + gapY * i + cos(t * 0.4 + i) * 3
      plate(c, x - 4, y - 4, ww + 8, wh + 8, 9, '#000', '#000')
      plate(c, x, y, ww, wh, 6, light(0.1 + 0.16 * deep), light(0.02))
      c.fillStyle = light(0.3 + 0.7 * deep)
      c.beginPath()
      c.roundRect(x, y, ww, bar, [6, 6, 0, 0])
      c.fill()
      c.strokeStyle = light(0.25 + 0.75 * deep)
      c.lineWidth = 1
      c.beginPath()
      c.roundRect(x + 0.5, y + 0.5, ww - 1, wh - 1, 6)
      c.stroke()
      for (let d = 0; d < 3; d++) disc(c, x + 9 + d * 9, y + bar / 2, 3, d === 0 && i === count - 1 ? red(1) : light(0))
      for (let row = 0; row < 5; row++) {
        c.fillStyle = light((row ? 0.35 : 0.7) * deep + 0.08)
        c.fillRect(x + ww * 0.08, y + wh * (0.27 + 0.13 * row), ww * (0.25 + 0.5 * still(i * 7 + row)), 3)
      }
    }
  },

  // Spotlight: a lens over the pages of a library; under it, the words are red.
  lens(c, w, h, t) {
    const page = (tone, bright) => {
      for (let i = 0; i < 9; i++) {
        const x = w * (0.02 + 0.11 * i), y = h * (0.12 + 0.06 * sin(i * 2.2)), pw = w * 0.092, ph = h * 0.7
        if (tone === light) plate(c, x, y, pw, ph, 2, light(0.32), light(0.08))
        for (let row = 0; row < 13; row++) {
          c.fillStyle = tone(bright)
          c.fillRect(x + pw * 0.12, y + ph * (0.08 + 0.066 * row), pw * (0.25 + 0.5 * still(i * 17 + row)), 2)
        }
      }
    }
    page(light, 0.5)
    const r = h * 0.27, x = w * (0.5 + 0.34 * sin(t * 0.42)), y = h * (0.46 + 0.12 * sin(t * 0.9))
    line(c, [[x + r * 0.74, y + r * 0.74], [x + r * 1.5, y + r * 1.5]], light(0.75), 8)
    c.save()
    c.beginPath()
    c.arc(x, y, r, 0, TAU)
    c.clip()
    disc(c, x, y, r, light(0.03))
    page(red, 1)
    c.restore()
    c.strokeStyle = light(0.95)
    c.lineWidth = 4
    c.beginPath()
    c.arc(x, y, r, 0, TAU)
    c.stroke()
  },

  // backupd: the platter of a disk, its arm, and a red trace of what it writes.
  disk(c, w, h, t) {
    const x = w * 0.46, y = h * 0.5, r = h * 0.43
    ball(c, x, y, r, 0.75)
    for (let i = 0; i < 14; i++) {
      c.strokeStyle = light(i % 2 ? 0.06 : 0.42)
      c.lineWidth = 1
      c.beginPath()
      c.arc(x, y, r * (0.32 + 0.047 * i), 0, TAU)
      c.stroke()
    }
    for (const turn of [0, PI]) {
      const g = c.createConicGradient(t * 0.9 + turn, x, y)
      g.addColorStop(0, light(0.9, 0.55))
      g.addColorStop(0.13, light(0.9, 0))
      g.addColorStop(1, light(0.9, 0))
      disc(c, x, y, r, g)
    }
    const reach = r * (0.62 + 0.2 * sin(t * 0.8))
    c.strokeStyle = red(1)
    c.lineWidth = 3
    c.beginPath()
    c.arc(x, y, reach, -0.35 - 2.2, -0.35)
    c.stroke()
    ball(c, x, y, r * 0.2, 1)
    disc(c, x, y, r * 0.06, light(0))
    const hx = x + reach * cos(-0.35), hy = y + reach * sin(-0.35), ax = x + r * 1.42, ay = y + r * 0.55
    line(c, [[ax, ay], [hx, hy]], light(0.1), 11)
    line(c, [[ax, ay], [hx, hy]], light(0.85), 6)
    ball(c, ax, ay, r * 0.18, 1)
  },

  // Photos: portraits in a row, and the frame that looks for faces.
  faces(c, w, h, t) {
    const pw = h * 0.62, count = Math.floor(w / (pw * 1.12)), left = (w - count * pw * 1.12 + pw * 0.12) / 2
    const at = Math.floor(t / 2.2) % count
    for (let i = 0; i < count; i++) {
      const x = left + i * pw * 1.12, y = h * 0.12, ph = h * 0.76, cx = x + pw * (0.42 + 0.16 * still(i)), cy = y + ph * 0.4, r = pw * (0.19 + 0.05 * still(i + 5))
      plate(c, x, y, pw, ph, 3, light(0.3 + 0.2 * still(i + 3)), light(0.06))
      c.save()
      c.beginPath()
      c.rect(x, y, pw, ph)
      c.clip()
      const hair = still(i + 11) > 0.5
      disc(c, cx, y + ph * 1.06, pw * 0.44, '#000')
      ball(c, cx, y + ph * 1.08, pw * 0.42, 0.85)
      c.fillStyle = light(0.3)
      c.fillRect(cx - r * 0.35, cy + r * 0.7, r * 0.7, r * 0.9)
      disc(c, cx, cy - (hair ? 0 : r * 0.14), r * (hair ? 1.4 : 1.16), '#000')
      if (hair) ball(c, cx, cy - r * 0.05, r * 1.3, 0.3)
      ball(c, cx, cy, r, 1)
      c.restore()
      if (i === at) {
        const b = r * 1.55, k = b * 0.45
        for (const [sx, sy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) line(c, [[cx + sx * b, cy + sy * (b - k)], [cx + sx * b, cy + sy * b], [cx + sx * (b - k), cy + sy * b]], red(1), 4)
      }
    }
  },

  // iCloud: a cloud, what goes up to it and what comes down.
  cloud(c, w, h, t) {
    for (let i = 0; i < 46; i++) {
      const up = i % 3 !== 0, x = w * (0.27 + 0.46 * still(i)), way = (still(i + 50) + t * (0.1 + 0.08 * still(i + 9))) % 1
      const y = h * (up ? 1.02 - 0.5 * way : 0.52 + 0.5 * way)
      line(c, [[x, y], [x, y + (up ? 10 : -10)]], up ? red(1) : light(0.7), 2)
    }
    for (const [x, y, r] of [[0.33, 0.47, 0.15], [0.43, 0.32, 0.22], [0.56, 0.36, 0.2], [0.66, 0.48, 0.15], [0.5, 0.5, 0.17]]) ball(c, w / 2 + (x - 0.5) * h * 2.1, h * (y + 0.012 * sin(t + x * 9)), h * r, 1)
  },

  // coreaudiod: a speaker, and the rings that leave it.
  speaker(c, w, h, t) {
    const x = w / 2, y = h / 2, r = h * 0.4, beat = max(0, sin(t * 3.4)) ** 3
    for (let i = 0; i < 9; i++) {
      const far = r + ((t * 34 + i * h * 0.16) % (h * 1.45)), fade = 1 - (far - r) / (h * 1.45)
      for (const from of [-0.6, PI - 0.6]) {
        c.strokeStyle = i % 4 === 0 ? red(0.95 * fade) : light(0.62 * fade)
        c.lineWidth = 3
        c.beginPath()
        c.arc(x, y, far, from, from + 1.2)
        c.stroke()
      }
    }
    ball(c, x, y, r, 0.6)
    disc(c, x, y, r * 0.88, light(0.05))
    const cone = c.createRadialGradient(x, y, r * 0.2, x, y, r * 0.82)
    cone.addColorStop(0, light(0.08))
    cone.addColorStop(1, light(0.55 + 0.35 * beat))
    disc(c, x, y, r * 0.82, cone)
    for (const k of [0.5, 0.66]) {
      c.strokeStyle = light(0.12)
      c.lineWidth = 1.5
      c.beginPath()
      c.arc(x, y, r * k, 0, TAU)
      c.stroke()
    }
    ball(c, x, y, r * (0.28 + 0.03 * beat), 1)
  },

  // launchd: the first one, and every process it starts.
  root(c, w, h, t) {
    const grow = (x, y, a, len, deep, seed) => {
      const tx = x + cos(a) * len * 1.9, ty = y + sin(a) * len
      const lit = (t * 0.6 + seed) % 4 < 0.9
      line(c, [[x, y], [tx, ty]], lit ? red(1) : light(0.28 + 0.12 * deep), deep > 2 ? 2 : 1)
      if (deep === 0) return ball(c, tx, ty, h * 0.022, 1, lit ? red : light)
      for (const turn of deep === 1 ? [-0.5, 0.5] : [-0.62, 0.02, 0.6]) grow(tx, ty, a + turn + 0.06 * sin(seed * 5), len * 0.78, deep - 1, seed + turn * 1.7 + deep)
      ball(c, tx, ty, h * (0.02 + deep * 0.011), 1)
    }
    for (const a of [0, PI]) grow(w / 2, h / 2, a, h * 0.24, 3, a + 0.7)
    for (const a of [-1.25, -1.9, 1.25, 1.9]) grow(w / 2, h / 2, a, h * 0.2, 1, a + 2)
    ball(c, w / 2, h / 2, h * 0.13, 1, red)
  },

  // The guards of macOS: a shield, and the red line that reads an app through.
  shield(c, w, h, t) {
    const x = w / 2, y = h * 0.08, s = h * 0.84
    for (let i = 0; i < 40; i++) {
      c.fillStyle = light(0.12 + 0.3 * still(i + 60))
      c.fillRect((still(i) * w + t * (6 + 9 * still(i + 4))) % w, h * still(i + 20), 10 + 34 * still(i + 8), 2)
    }
    const shape = k => {
      const half = s * 0.4 * k, top = y + s * 0.5 * (1 - k)
      c.beginPath()
      c.moveTo(x, top)
      c.quadraticCurveTo(x + half * 0.55, top + s * 0.13 * k, x + half, top + s * 0.13 * k)
      c.quadraticCurveTo(x + half, top + s * 0.72 * k, x, top + s * k)
      c.quadraticCurveTo(x - half, top + s * 0.72 * k, x - half, top + s * 0.13 * k)
      c.quadraticCurveTo(x - half * 0.55, top + s * 0.13 * k, x, top)
      c.closePath()
    }
    const g = c.createLinearGradient(x - s * 0.4, y, x + s * 0.4, y + s)
    g.addColorStop(0, light(1))
    g.addColorStop(1, light(0.12))
    shape(1)
    c.fillStyle = g
    c.fill()
    shape(0.84)
    c.fillStyle = light(0.07)
    c.fill()
    shape(0.76)
    const inside = c.createLinearGradient(x + s * 0.3, y, x - s * 0.3, y + s)
    inside.addColorStop(0, light(0.12))
    inside.addColorStop(1, light(0.5))
    c.fillStyle = inside
    c.fill()
    c.save()
    c.clip()
    const at = y + s * (0.5 + 0.34 * sin(t * 1.1))
    const beam = c.createLinearGradient(0, at - h * 0.13, 0, at)
    beam.addColorStop(0, red(1, 0))
    beam.addColorStop(1, red(1, 0.9))
    c.fillStyle = beam
    c.fillRect(0, at - h * 0.13, w, h * 0.13)
    c.restore()
  },

  // logd: lines, and lines, and lines.
  log(c, w, h, t) {
    const step = 14, shift = (t * 22) % step, first = Math.floor((t * 22) / step)
    for (let i = -1; i < h / step + 1; i++) {
      const n = first + i, y = i * step - shift + step, loud = still(n) > 0.86
      const fade = 0.25 + 0.75 * sin(PI * min(1, max(0, y / h)))
      let x = w * 0.07
      for (let word = 0; word < 9; word++) {
        const long = w * (0.02 + 0.11 * still(n * 9 + word))
        c.fillStyle = loud ? red(0.95 * fade) : light((word ? 0.38 : 0.85) * fade)
        c.fillRect(x, y, long, 6)
        x += long + 10
        if (still(n * 3 + word) > 0.86 || x > w * 0.9) break
      }
    }
  },

  // softwareupdated: a box coming down into the Mac, and how much of it is there.
  update(c, w, h, t) {
    const way = (t * 0.16) % 1, s = h * 0.36, x = w / 2, floor = h * 0.8
    const y = floor - s - h * 0.34 * (1 - min(1, way * 1.5)) ** 2
    plate(c, x - h * 0.75, floor, h * 1.5, h * 0.07, 4, light(0.8), light(0.2))
    const face = (points, tone) => {
      c.fillStyle = tone
      c.beginPath()
      points.forEach(([px, py], i) => (i ? c.lineTo(px, py) : c.moveTo(px, py)))
      c.fill()
    }
    const d = s * 0.3
    face([[x - s * 0.8, y + d], [x, y + d * 2], [x, y + s + d * 0.6], [x - s * 0.8, y + s - d * 0.3]], light(0.55))
    face([[x + s * 0.8, y + d], [x, y + d * 2], [x, y + s + d * 0.6], [x + s * 0.8, y + s - d * 0.3]], light(0.2))
    face([[x - s * 0.8, y + d], [x, y], [x + s * 0.8, y + d], [x, y + d * 2]], light(0.95))
    face([[x - s * 0.46, y + d * 1.4], [x + s * 0.34, y + d * 0.42], [x + s * 0.52, y + d * 0.65], [x - s * 0.28, y + d * 1.65]], red(1))
    for (let i = 0; i < 30; i++) {
      c.fillStyle = i / 30 < way ? red(1) : light(0.22)
      c.fillRect(x - h * 0.75 + i * h * 0.05, h * 0.93, h * 0.036, 5)
    }
  },
}

/** Prints `canvas`'s scene, again and again while it shows. */
export function print(canvas) {
  const draw = SCENES[canvas.dataset.scene]
  const small = document.createElement('canvas')
  const c = small.getContext('2d', { willReadFrequently: true })
  const out = canvas.getContext('2d')
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
  let visible = false

  /** Twelve pictures a second: the page rests in between. */
  function play() {
    if (!visible) return
    once()
    if (!calm) setTimeout(() => requestAnimationFrame(play), 80)
  }

  function once() {
    const t = 2 + performance.now() / 1000
    const w = Math.round(canvas.clientWidth / DOT), h = Math.round(canvas.clientHeight / DOT)
    if (!w || !h) return
    if (small.width !== w || small.height !== h) {
      small.width = canvas.width = w
      small.height = canvas.height = h
    }
    c.setTransform(1, 0, 0, 1, 0, 0)
    c.fillStyle = '#000'
    c.fillRect(0, 0, w, h)
    draw(c, w, h, t)
    const from = c.getImageData(0, 0, w, h)
    const { data } = from
    for (let i = 0, at = 0; i < data.length; i += 4, at++) {
      const threshold = BAYER[((Math.floor(at / w) & 7) << 3) | (at % w & 7)]
      const on = data[i] / 255 > threshold ? RED : data[i + 1] / 255 > threshold ? INK : null
      if (on) [data[i], data[i + 1], data[i + 2]] = on
      data[i + 3] = on ? 255 : 0
    }
    out.putImageData(from, 0, 0)
  }

  new IntersectionObserver(entries => {
    const was = visible
    visible = entries.at(-1).isIntersecting
    if (visible && !was) {
      play()
    }
  }).observe(canvas)
  new ResizeObserver(() => { if (visible) once() }).observe(canvas)
}
