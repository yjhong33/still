// 사용법: node docs/demo/make.js Still/demo.mp4  (Playwright와 ffmpeg가 필요하다)
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn } = require('child_process')
const out = process.argv[2], only = process.argv[3] // only: 각 장면을 미리 볼 PNG 폴더
;(async () => {
  const b = await chromium.launch(), p = await b.newPage()
  await p.setContent('<canvas id=c width=720 height=1280></canvas>')
  await p.addScriptTag({ content: fs.readFileSync(path.join(__dirname, 'cartoon.js'), 'utf8') + `
    const ctx = c.getContext('2d'), snap = document.createElement('canvas'); snap.width = W; snap.height = H
    // 멈춘 장면 위에 흑백 사진을 얹는다. 앱과 같이 92%로 조금 줄이고 얇은 테두리와 그림자를 둔다.
    function print(i) {
      snap.getContext('2d').drawImage(c, 0, 0)
      const [x, y, w] = scenes[i].focus, l = x - w / 2, t = y - w / 2, k = 0.92, e = w * 0.012
      ctx.save(); ctx.shadowColor = 'rgba(0,0,0,.42)'; ctx.shadowBlur = 20; ctx.shadowOffsetY = 6; ctx.fillStyle = '#0c0b0b'; ctx.fillRect(l - e, t - e, w + 2 * e, w + 2 * e); ctx.restore()
      const n = w / k; let sx = x - n / 2, sy = y - n / 2; sx = clamp(sx, 0, W - n); sy = clamp(sy, 0, H - n)
      ctx.save(); ctx.filter = 'grayscale(1) contrast(1.12)'; ctx.drawImage(snap, sx, sy, n, n, l, t, w, w); ctx.restore()
    }
    const jpg = () => c.toDataURL('image/png').slice(22)
    window.frame = (i, f) => { drawScene(ctx, i, Math.min(f, scenes[i].frames - 1)); if (f >= scenes[i].frames) print(i); return jpg() }` })
  const n = await p.evaluate(() => scenes.map(s => s.frames))
  const get = async (i, f) => Buffer.from(await p.evaluate(([i, f]) => frame(i, f), [i, f]), 'base64')
  if (only) { for (let i = 0; i < 3; i++) for (const q of [0, 0.3, 0.6, 0.8, 1.2]) fs.writeFileSync(path.join(only, `${i}-${q}.png`), await get(i, Math.round(q * (n[i] - 1)))); return b.close() }
  const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', '30', '-c:v', 'png', '-i', '-', '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p', '-c:v', 'libx264', '-crf', '20', '-preset', 'slow', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] })
  for (let i = 0; i < 3; i++) for (let f = 0; f < n[i] + 30; f++) { const d = await get(i, f); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)) }
  ff.stdin.end(); await new Promise(r => ff.on('close', r)); await b.close()
})()
