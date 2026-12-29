// App Store 스크린샷에 넣을 장면. 사진을 얹기 전의 움직임만 담는다.
// 사용법: node docs/store/clips.js  (Playwright와 ffmpeg가 필요하다)
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { spawn } = require('child_process')
;(async () => {
  const b = await chromium.launch(), p = await b.newPage()
  await p.setContent('<canvas id=c width=1080 height=1920></canvas>')
  await p.addScriptTag({ content: fs.readFileSync(path.join(__dirname, '../demo/cartoon.js'), 'utf8') + `
    const ctx = c.getContext('2d'); ctx.scale(1.5, 1.5)
    window.frame = (i, f) => { drawScene(ctx, i, f); return c.toDataURL('image/png').slice(22) }` })
  const info = await p.evaluate(() => scenes.map(s => ({ frames: s.frames, focus: [s.focus[0] / W, s.focus[1] / H, s.focus[2] / W] })))
  console.log(JSON.stringify(info))
  for (let i = 0; i < 3; i++) {
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', '30', '-c:v', 'png', '-i', '-', '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p', '-c:v', 'libx264', '-crf', '16', '-preset', 'slow', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-movflags', '+faststart', path.join(__dirname, 'clips', `${i}.mp4`)], { stdio: ['pipe', 'inherit', 'inherit'] })
    for (let f = 0; f < info[i].frames; f++) { const d = Buffer.from(await p.evaluate(([i, f]) => frame(i, f), [i, f]), 'base64'); if (!ff.stdin.write(d)) await new Promise(r => ff.stdin.once('drain', r)) }
    ff.stdin.end(); await new Promise(r => ff.on('close', r))
  }
  await b.close()
})()
