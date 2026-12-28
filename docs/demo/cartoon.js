// Still 첫 화면의 예시 카툰. 외부 그림이나 영상을 쓰지 않고 이 코드로만 그린다.
const W = 720, H = 1280, INK = '#26201d'
let g, pose = 0, id = 0
const hash = n => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s) }
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v))
const ease = t => { t = clamp(t); return t * t * (3 - 2 * t) }
const mix = (a, b, t) => a + (b - a) * t
const seg = (t, a, b) => ease((t - a) / (b - a))

/** 점을 부드럽게 이어 칠하고 먹선을 긋는다. 선은 자세마다 조금씩 떨린다. */
function shape(pts, { fill, line = INK, w = 7, open = false, sharp = false, shake = 1.6 } = {}) {
  id++
  const p = pts.map(([x, y], i) => [x + (hash(id * 31 + i * 7 + pose * 13) - 0.5) * shake * 2, y + (hash(id * 17 + i * 11 + pose * 19) - 0.5) * shake * 2])
  const path = () => {
    g.beginPath(); g.moveTo(...p[0])
    const n = p.length, at = i => open ? p[clamp(i, 0, n - 1)] : p[(i + n) % n]
    for (let i = 0; i < (open ? n - 1 : n); i++) {
      const [a, b, c, d] = [at(i - 1), at(i), at(i + 1), at(i + 2)]
      if (sharp) g.lineTo(...c)
      else g.bezierCurveTo(b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, ...c)
    }
    if (!open) g.closePath()
  }
  // 색은 선과 살짝 어긋나게 찍힌 인쇄물처럼 둔다.
  if (fill) { g.save(); g.translate(4, 3); path(); g.fillStyle = fill; g.fill(); g.restore() }
  if (line) { path(); g.strokeStyle = line; g.lineWidth = w; g.lineJoin = g.lineCap = 'round'; g.stroke() }
}
const oval = (x, y, rx, ry, o) => shape([...Array(10)].map((_, i) => [x + rx * Math.cos(i * Math.PI / 5), y + ry * Math.sin(i * Math.PI / 5)]), o)
const at = (x, y, r, f, s = 1) => { g.save(); g.translate(x, y); g.rotate(r); g.scale(s, s); f(); g.restore() }
const flat = (color, f) => { g.fillStyle = color; g.beginPath(); f(); g.fill() }

function eye(x, y, lx, ly, wide, closed) {
  if (closed) return shape([[x - 17, y], [x, y + 8], [x + 17, y]], { open: true, w: 7 })
  if (wide) oval(x, y, 24, 28, { fill: '#fffaf0', w: 6, shake: 1 })
  flat(INK, () => g.ellipse(x + lx, y + ly, wide ? 9 : 10, wide ? 10 : 14, 0, 0, 7))
}

// 1. 바람에 모자가 날아간다
function hat(t) {
  const fly = clamp((t - 0.52) / 0.48), e = fly * (2 - fly)
  const x = 352 + 112 * e, y = 452 - 196 * e + Math.sin(t * 38) * 4 * (1 - fly), r = -0.05 + 0.62 * e
  at(x, y, r, () => {
    shape([[-96, 6], [-88, -84], [-30, -122], [40, -120], [90, -78], [98, 6]], { fill: '#f0c765' })
    shape([[-98, 4], [-94, -28], [0, -20], [96, -28], [100, 4], [0, 16]], { fill: '#d6492f', w: 6 })
    shape([[-205, 16], [-120, -4], [0, 14], [120, -4], [205, 14], [130, 44], [0, 54], [-130, 46]], { fill: '#f0c765' })
    const f = Math.sin(t * 30) * 12
    shape([[88, -12], [140, -34 + f], [196, -18 - f], [188, 6 - f], [138, -6 + f], [92, 6]], { fill: '#d6492f', w: 6 })
  })
}
function wind(t) {
  flat('#f6dfb4', () => g.rect(0, 0, W, H))
  flat('#fff3d9', () => { const x = 60 + t * 60; g.ellipse(x + 90, 210, 120, 34, 0, 0, 7); g.ellipse(x + 150, 180, 80, 40, 0, 0, 7) })
  flat('#fff3d9', () => g.ellipse(620 + t * 40, 470, 130, 26, 0, 0, 7))
  flat('#4f9aa0', () => g.rect(0, 700, W, 580))
  flat('#66adb0', () => g.rect(0, 700, W, 46))
  for (let i = 0; i < 9; i++) { const x = (i * 171 + t * 120) % 860 - 70, y = 772 + (i * 67) % 300; shape([[x, y], [x + 26, y - 9], [x + 52, y], [x + 78, y - 9]], { open: true, w: 5, line: '#d9efe6' }) }
  at(560 - t * 40, 690, Math.sin(t * 6) * 0.03, () => { shape([[-62, 0], [62, 0], [40, 32], [-42, 32]], { fill: '#fffaf0', w: 5, sharp: true }); shape([[-4, -10], [-4, -120], [54, -14]], { fill: '#e98a5b', w: 5, sharp: true }) })
  const gone = seg(t, 0.52, 0.72), sway = Math.sin(t * 9) * 6, up = seg(t, 0.6, 0.94)
  const blow = i => Math.sin(t * 26 - i * 1.3) * 13
  // 뒷머리
  shape([[230, 470], [212, 590], [232, 730], [330, 790], [450, 780], [556 + blow(2), 776 + blow(3)], [640 + blow(4), 730 + blow(4)], [560, 706], [650 + blow(5), 650 + blow(5)], [558, 632], [616 + blow(6), 566 + blow(5)], [510, 520], [470, 430], [340, 396]], { fill: '#3a2a2a' })
  // 몸
  shape([[310, 760], [306, 880], [420, 880], [412, 760]], { fill: '#eeb48e' })
  shape([[70, 1330], [104, 1060], [170, 930], [296, 862], [362, 900], [430, 862], [556, 930], [622, 1060], [660, 1330]], { fill: '#d6492f' })
  for (const y of [1010, 1090, 1170, 1250]) shape([[118 - (y - 1010) * 0.12, y], [360, y + 26], [606 + (y - 1010) * 0.12, y]], { open: true, w: 20, line: '#fff0d6' })
  shape([[292, 862], [362, 912], [434, 862]], { open: true, w: 16, line: INK })
  at(360, 720, 0.03 * Math.sin(t * 7) + 0.11 * gone, () => {
    g.translate(-360, -720)
    oval(222, 610, 26, 34, { fill: '#eeb48e' })
    shape([[232, 520], [238, 660], [290, 742], [360, 768], [432, 742], [484, 660], [490, 520], [440, 440], [360, 420], [280, 440]], { fill: '#f6c6a1' })
    flat('#ec8f78', () => { g.ellipse(276, 668, 28, 17, 0, 0, 7); g.ellipse(456, 668, 28, 17, 0, 0, 7) })
    const blink = t > 0.2 && t < 0.27
    eye(308, 606, 8 * gone, -13 * gone, gone > 0.5, blink); eye(420, 606, 8 * gone, -13 * gone, gone > 0.5, blink)
    shape([[284, 560 - 18 * gone], [308, 548 - 22 * gone], [332, 556 - 18 * gone]], { open: true, w: 8 }); shape([[396, 556 - 18 * gone], [420, 548 - 22 * gone], [446, 560 - 18 * gone]], { open: true, w: 8 })
    shape([[364, 622], [376, 650], [358, 656]], { open: true, w: 6 })
    if (gone > 0.5) { shape([[326, 690], [366, 682], [406, 690], [396, 730], [366, 742], [336, 730]], { fill: '#8d2f2a', w: 6 }) } else shape([[334, 698], [364, 712], [398, 696]], { open: true, w: 7 })
    // 앞머리
    shape([[226, 560], [232, 450], [330, 396], [450, 410], [500, 500], [494, 560], [462, 500], [430 + sway, 520], [410, 486], [360 + sway, 530], [336, 490], [286 + sway, 536], [270, 508]], { fill: '#3a2a2a' })
  })
  // 모자를 잡으려는 손
  if (up > 0) at(0, mix(420, 0, up), 0, () => {
    shape([[560, 1000], [600, 840], [586, 640], [618, 520], [676, 526], [690, 700], [700, 880], [680, 1060]], { fill: '#d6492f' })
    shape([[612, 520], [592, 470], [560, 448], [566, 426], [606, 436], [604, 380], [622, 372], [636, 424], [648, 366], [667, 368], [664, 426], [690, 386], [705, 396], [688, 456], [680, 522]], { fill: '#f6c6a1' })
    shape([[606, 540], [644, 530], [686, 542]], { open: true, w: 18, line: '#fff0d6' })
  })
  hat(t)
  for (let i = 0; i < 4; i++) { const x = ((t * 1500 + i * 260) % 1100) - 200, y = 300 + i * 118; if (t > 0.35) shape([[x, y], [x + 60, y - 9], [x + 130, y]], { open: true, w: 5, line: '#fffaf0' }) }
}

// 2. 할머니가 풍선껌을 터질 만큼 크게 분다
function bubble(t) {
  flat('#8fc1a9', () => g.rect(0, 0, W, H))
  // 꽃무늬 벽지
  for (let r = 0; r < 8; r++) for (let c = 0; c < 5; c++) {
    const x = c * 170 + (r % 2) * 85 - 10, y = r * 150 + 60
    flat('#a9d3bd', () => { for (let k = 0; k < 5; k++) { const a = k * Math.PI * 0.4; g.moveTo(x, y); g.ellipse(x + 17 * Math.cos(a), y + 17 * Math.sin(a), 13, 13, 0, 0, 7) } })
    flat('#f2d58a', () => g.ellipse(x, y, 8, 8, 0, 0, 7))
  }
  // 세 번에 나누어 분다. 사이마다 숨을 들이쉬며 조금 줄어든다.
  const puff = t < 0.12 ? 0 : 0.3 * seg(t, 0.12, 0.3) - 0.05 * seg(t, 0.3, 0.38) + 0.34 * seg(t, 0.38, 0.58) - 0.06 * seg(t, 0.58, 0.68) + 0.47 * seg(t, 0.68, 1)
  const cheek = Math.max(seg(t, 0.1, 0.2) - seg(t, 0.28, 0.34), seg(t, 0.38, 0.46) - seg(t, 0.56, 0.62), seg(t, 0.66, 0.78)), big = seg(t, 0.62, 0.86)
  shape([[296, 730], [292, 880], [428, 880], [424, 730]], { fill: '#e3a985' })
  shape([[60, 1330], [84, 1080], [150, 950], [290, 868], [360, 900], [430, 868], [570, 950], [636, 1080], [660, 1330]], { fill: '#6b4e8e' })
  shape([[262, 880], [360, 1130], [458, 880], [430, 862], [360, 900], [290, 862]], { fill: '#fffaf0' })
  shape([[360, 1130], [360, 1330]], { open: true, w: 7 })
  for (const y of [1180, 1262]) oval(388, y, 13, 13, { fill: '#f2c94c', w: 5 })
  shape([[150, 1330], [170, 1200], [150, 1080]], { open: true }); shape([[570, 1330], [550, 1200], [570, 1080]], { open: true })
  for (let k = 0; k < 9; k++) { const a = Math.PI * (0.12 + k * 0.095); oval(360 + 98 * Math.cos(a), 846 + 74 * Math.sin(a), 14, 14, { fill: '#fffaf0', w: 5, shake: 1 }) }
  at(360, 740, Math.sin(t * 8) * 0.025 * (1 - big), () => {
    g.translate(-360, -740 - 12 * big)
    // 틀어 올린 머리
    oval(360, 296, 82, 70, { fill: '#d9d4d6' }); shape([[312, 296], [350, 262], [398, 282], [380, 322], [346, 312]], { open: true, w: 5 })
    shape([[196, 610], [184, 480], [240, 384], [360, 346], [480, 384], [536, 480], [524, 610]], { fill: '#d9d4d6' })
    oval(206, 612, 26, 36, { fill: '#e3a985' }); oval(514, 612, 26, 36, { fill: '#e3a985' })
    const ring = Math.sin(t * 16) * 5
    oval(202 + ring, 672, 17, 22, { fill: '#d6492f', w: 5 }); oval(518 + ring, 672, 17, 22, { fill: '#d6492f', w: 5 })
    const p = 20 * cheek
    shape([[218, 520], [216, 610], [212 - p, 690], [270, 758], [360, 780], [450, 758], [508 + p, 690], [504, 610], [502, 520], [440, 444], [360, 428], [280, 444]], { fill: '#f4c3a0' })
    flat('#ee9a86', () => { g.ellipse(258 - p / 2, 678, 34 + p / 3, 24 + p / 3, 0, 0, 7); g.ellipse(462 + p / 2, 678, 34 + p / 3, 24 + p / 3, 0, 0, 7) })
    // 가르마를 탄 앞머리
    shape([[206, 560], [216, 440], [300, 380], [352, 372], [330, 440], [270, 486], [226, 520]], { fill: '#d9d4d6' })
    shape([[514, 560], [504, 440], [420, 380], [352, 372], [396, 440], [450, 486], [494, 520]], { fill: '#d9d4d6' })
    shape([[236, 462], [280, 436], [316, 404]], { open: true, w: 5 }); shape([[484, 462], [440, 436], [404, 404]], { open: true, w: 5 })
    const blink = t > 0.31 && t < 0.37
    eye(300, 594, 9 * big, 11 * big, big > 0.5, blink); eye(420, 594, -9 * big, 11 * big, big > 0.5, blink)
    shape([[270, 540 - 20 * big], [300, 528 - 24 * big], [330, 542 - 16 * big]], { open: true, w: 9, line: '#8d8589' }); shape([[390, 542 - 16 * big], [420, 528 - 24 * big], [450, 540 - 20 * big]], { open: true, w: 9, line: '#8d8589' })
    for (const m of [-1, 1]) { shape([[360 + m * 100, 584], [360 + m * 118, 578]], { open: true, w: 4 }); shape([[360 + m * 100, 600], [360 + m * 120, 604]], { open: true, w: 4 }) }
    shape([[350, 604], [340, 640], [364, 650], [380, 640]], { open: true, w: 6 })
    if (puff < 0.02) { const c = Math.sin(t * 60) * 5; shape([[322, 704 + c], [360, 718 - c], [400, 702 + c]], { open: true, w: 7 }) }
    else {
      const r = 22 + 142 * puff, y = 706 + r * 0.72, q = big * Math.sin(t * 70) * 2
      oval(360, 706, 26, 16, { fill: '#8d2f2a', w: 6 })
      oval(360, y, r + q, r * 0.97 - q, { fill: '#f48fb1' })
      shape([[360 - r * 0.62, y - r * 0.12], [360 - r * 0.5, y - r * 0.46], [360 - r * 0.2, y - r * 0.68]], { open: true, w: 4 + r * 0.07, line: '#fffaf0' })
      flat('#fffaf0', () => g.ellipse(360 - r * 0.6, y + r * 0.16, r * 0.05, r * 0.05, 0, 0, 7))
    }
  })
}

// 3. 아이스크림이 떨어진다
function icecream(t) {
  flat('#f3b7a4', () => g.rect(0, 0, W, H))
  for (let r = 0; r < 14; r++) for (let c = 0; c < 6; c++) if ((r * 7 + c * 3) % 5 === 0) flat('#eba68f', () => g.roundRect(c * 150 - (r % 2) * 75, 320 + r * 72, 136, 58, 6))
  for (let i = 0; i < 8; i++) shape([[i * 96 - 20, -10], [i * 96 - 20, 200], [i * 96 + 28, 238], [i * 96 + 76, 200], [i * 96 + 76, -10]], { fill: i % 2 ? '#fffaf0' : '#3f7f7a', w: 6 })
  const lick = Math.sin(clamp(t / 0.42) * Math.PI), tip = seg(t, 0.42, 0.66), drop = clamp((t - 0.66) / 0.34), shock = seg(t, 0.6, 0.74)
  g.translate(-48, 0)
  // 몸
  shape([[232, 770], [230, 880], [350, 880], [348, 770]], { fill: '#8f5b3d' })
  shape([[-10, 1330], [30, 1050], [96, 930], [222, 860], [290, 890], [358, 860], [484, 930], [548, 1050], [590, 1330]], { fill: '#f2c94c' })
  shape([[214, 862], [290, 910], [366, 862]], { open: true, w: 16 })
  shape([[170, 1330], [176, 1090], [404, 1090], [410, 1330]], { fill: '#3f6f9a' }); shape([[176, 1096], [150, 910]], { open: true, w: 34, line: '#3f6f9a' }); shape([[404, 1096], [430, 910]], { open: true, w: 34, line: '#3f6f9a' })
  oval(188, 1112, 12, 12, { fill: '#fffaf0', w: 5 }); oval(392, 1112, 12, 12, { fill: '#fffaf0', w: 5 })
  at(290, 730, 0.12 * lick - 0.07 * shock, () => {
    g.translate(-290 + 16 * lick, -730)
    // 곱슬머리
    for (const [x, y, r] of [[160, 520, 62], [140, 600, 48], [190, 440, 66], [270, 398, 72], [360, 410, 66], [420, 480, 60], [440, 570, 46]]) oval(x, y, r, r, { fill: '#2e211e' })
    oval(150, 622, 26, 34, { fill: '#8f5b3d' }); oval(432, 622, 26, 34, { fill: '#8f5b3d' })
    shape([[158, 540], [166, 680], [220, 764], [290, 786], [362, 764], [416, 680], [424, 540], [370, 462], [290, 446], [212, 462]], { fill: '#a86c49' })
    for (const [x, y, r] of [[214, 470, 44], [286, 446, 50], [362, 468, 44]]) flat('#2e211e', () => g.ellipse(x, y, r, r * 0.8, 0, 0, 7))
    flat('#c9704f', () => { g.ellipse(212, 684, 28, 16, 0, 0, 7); g.ellipse(376, 684, 28, 16, 0, 0, 7) })
    const wide = shock > 0.5, closed = t > 0.1 && t < 0.36
    eye(242, 616, 10, wide ? 13 : 0, wide, closed); eye(350, 616, 10, wide ? 13 : 0, wide, closed)
    oval(242, 616, 46, 44, { w: 7 }); oval(350, 616, 46, 44, { w: 7 }); shape([[286, 612], [296, 606], [306, 612]], { open: true })
    shape([[210, 556 - 14 * shock], [240, 544 - 16 * shock], [268, 552 - 6 * shock]], { open: true, w: 9 }); shape([[326, 552 - 6 * shock], [352, 544 - 16 * shock], [384, 556 - 14 * shock]], { open: true, w: 9 })
    shape([[298, 650], [312, 674], [292, 680]], { open: true, w: 6 })
    if (wide) shape([[258, 712], [298, 702], [340, 714], [336, 752], [298, 764], [262, 750]], { fill: '#6d2320', w: 6 })
    else if (lick > 0.3) { shape([[270, 710], [310, 700], [350, 706], [330, 740], [288, 738]], { fill: '#6d2320', w: 6 }); shape([[318, 708], [360, 700], [384, 712], [366, 730], [322, 730]], { fill: '#ef8a80', w: 5 }) }
    else shape([[256, 712], [298, 734], [342, 710]], { open: true, w: 7 })
  })
  // 콘과 손
  const lean = 0.05 + 0.36 * tip, cx = 556 - 18 * lick, cy = 830
  at(cx, cy, lean, () => {
    shape([[-58, -76], [58, -76], [4, 116]], { fill: '#e2a35c', sharp: true })
    for (const k of [-26, 6, 38]) { shape([[k - 26, -72], [k * 0.4 + 10, 20]], { open: true, w: 4, line: '#a8652f' }); shape([[k + 14, -72], [k * 0.4 - 12, 20]], { open: true, w: 4, line: '#a8652f' }) }
    shape([[-64, -92], [64, -92], [58, -66], [-58, -66]], { fill: '#e2a35c' })
  })
  shape([[430, 1330], [520, 1100], [506, 930], [600, 920], [640, 1100], [650, 1330]], { fill: '#f2c94c' })
  shape([[502, 940], [488, 890], [506, 850], [560, 836], [612, 846], [622, 890], [604, 942]], { fill: '#a86c49' })
  for (const y of [868, 892, 914]) shape([[500, y], [536, y - 6], [562, y + 2]], { open: true, w: 5 })
  // 떨어지는 한 덩이. 처음에는 콘 위에 얹혀 함께 기운다.
  const tx = cx + Math.sin(lean) * 128, ty = cy - Math.cos(lean) * 128
  at(tx + 18 * drop, ty + 150 * drop * drop - 14 * drop, lean + 0.9 * drop, () => {
    shape([[-72, 22], [-70, -36], [-30, -82], [30, -82], [70, -36], [74, 22], [48, 40], [24, 22], [0, 46], [-26, 24], [-48, 42]], { fill: '#f7d9e0' })
    shape([[-40, -30], [-24, -54], [4, -62]], { open: true, w: 7, line: '#fffaf0' })
    oval(6, -96, 20, 20, { fill: '#d6492f', w: 6 }); shape([[8, -114], [20, -138], [36, -142]], { open: true, w: 5 })
  })
  if (drop > 0.2) for (const [x, y] of [[624, 640], [668, 690], [600, 590]]) shape([[x, y], [x + 14, y - 26]], { open: true, w: 6 })
}

const scenes = [
  { draw: wind, frames: 72, focus: [372, 452, 636] },
  { draw: bubble, frames: 78, focus: [360, 632, 624] },
  { draw: icecream, frames: 72, focus: [386, 650, 612] },
]
const HOLD = 30
/** 장면 하나를 그린다. 카툰답게 1초에 10장만 새로 그리고 나머지는 이어 보여 준다. */
function drawScene(ctx, i, f) {
  g = ctx; id = 0; pose = Math.floor(f / 3) + i * 100
  const s = scenes[i], last = s.frames - 1
  g.save(); g.clearRect(0, 0, W, H); s.draw(Math.min(1, Math.floor(f / 3) * 3 / (last - last % 3))); g.restore()
}
