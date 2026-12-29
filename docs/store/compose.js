// App Store 스크린샷. App Store Connect가 기본으로 받는 6.3형(1206×2622)으로 만든다. 실제 앱 화면 위에 한 문장을 얹는다.
// 사용법: node docs/store/compose.js <화면 폴더> <Pretendard woff2> <나갈 폴더>
const { chromium } = require('playwright'), fs = require('fs'), path = require('path')
const [, , src, font, out] = process.argv
const pages = [
  ['play', '#f3ddb3', '움직이다가,<br>딱 멈춘 한 장', 'It moves,<br>then it stops'],
  ['cut', '#8cbfa5', '멈출 순간을<br>골라요', 'Pick the moment<br>to stop'],
  ['focus', '#f0b3a0', '사진이 될 곳을<br>손가락으로', 'Frame the photo<br>with your fingers'],
  ['tone', '#f0c648', '흑백 톤과<br>테두리를 골라요', 'Choose a tone<br>and a border'],
  ['projects', '#b9a8d6', '하던 편집은<br>그대로 있어요', 'Pick up where<br>you left off'],
]
const W = 1206, H = 2622, zoom = W / 1320 // 배치는 1320 폭을 기준으로 적었다
const data = (f, type) => `data:${type};base64,` + fs.readFileSync(f).toString('base64')
;(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 })
  for (const [k, lang] of ['ko', 'en'].entries()) {
    fs.mkdirSync(path.join(out, lang), { recursive: true })
    for (const [i, page] of pages.entries()) {
      await p.setContent(`<html lang=${lang}><style>
        @font-face{font-family:P;src:url(${data(font, 'font/woff2')});font-weight:100 900}
        html{background:${page[1]};overflow:hidden}
        body{margin:0;zoom:${zoom};font-family:P;color:#26201d}
        h1{position:absolute;left:112px;top:150px;margin:0;font-size:132px;line-height:1.18;font-weight:700;letter-spacing:-.03em;word-break:keep-all}
        img{position:absolute;left:150px;top:586px;width:1020px;border-radius:96px;outline:10px solid #26201d}
      </style><h1>${page[2 + k]}</h1><img src="${data(path.join(src, `store-${lang}-${page[0]}.jpg`), 'image/jpeg')}">`)
      await p.evaluate(() => Promise.all([document.fonts.ready, document.querySelector('img').decode()]))
      await p.screenshot({ path: path.join(out, lang, `${i + 1}-${page[0]}.png`) })
    }
  }
  await b.close()
})()
