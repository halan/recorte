const $ = selector => document.querySelector(selector)
const languages = [...document.querySelectorAll('[data-pt]')]
for (const el of languages) el.dataset.en = el.textContent
const buttons = [...document.querySelectorAll('.choices button')]
const demos = [
  ['image-editor', 'Screenshot editor with an arrow pointing to a build count', 'Editor com uma seta indicando o número de builds',
    'Point out a detail with a curved arrow, then copy the edited PNG.', 'Destaque um detalhe com uma seta curva e copie a imagem editada em PNG.'],
  ['ruler', 'Ruler measuring distances around a recording panel', 'Régua medindo as distâncias ao redor do painel de gravação',
    'Check spacing in pixels and points, then capture without the guides.', 'Confira o espaço em pixels e pontos e capture a imagem sem as guias.'],
  ['privacy', 'Local privacy review with five pixelated fields', 'Revisão local de privacidade com cinco campos pixelados',
    'Review detected details and use an opaque mask to fully cover sensitive pixels.', 'Revise os dados detectados e use uma máscara opaca para cobrir informações sensíveis.']
]
let pt = navigator.language.startsWith('pt')
let active = 0
function show(index) {
  active = index
  buttons.forEach((button, i) => button.setAttribute('aria-pressed', i === index))
  const demo = demos[index]
  const src = 'screenshots/' + demo[0] + '.png'
  $('#shot').parentElement.href = src
  $('#shot').src = src
  $('#shot').alt = demo[pt ? 2 : 1]
  $('#caption').textContent = demo[pt ? 4 : 3]
}
function translate() {
  document.documentElement.lang = pt ? 'pt-BR' : 'en'
  document.title = pt ? 'Recorte — Capturas e gravações de tela para Mac' : 'Recorte — Screenshots and screen recording for Mac'
  for (const el of languages) el.textContent = el.dataset[pt ? 'pt' : 'en']
  $('#lang span').textContent = pt ? 'EN' : 'PT'
  $('#lang').setAttribute('aria-label', pt ? 'Switch to English' : 'Mudar para português')
  show(active)
}
buttons.forEach((button, i) => button.onclick = () => show(i))
$('#lang').onclick = () => { pt = !pt; translate() }
translate()
let reset
$('#copy').onclick = async () => {
  const button = $('#copy')
  try {
    await navigator.clipboard.writeText($('code').textContent)
    button.textContent = pt ? 'Copiado!' : 'Copied!'
  } catch {
    window.getSelection().selectAllChildren($('code'))
    button.textContent = '⌘C'
  }
  clearTimeout(reset)
  reset = setTimeout(() => button.textContent = button.dataset[pt ? 'pt' : 'en'], 2400)
}

// Draw a static landscape behind the screenshots. Anchor the horizon to the
// window, so longer translations and narrower screens keep the same framing.
const canvas = $('canvas')
function landscape() {
  const w = canvas.clientWidth, h = canvas.clientHeight
  const scale = Math.min(devicePixelRatio, 2, 3200 / w)
  canvas.width = w * scale
  canvas.height = h * scale
  const c = canvas.getContext('2d')
  c.scale(scale, scale)
  let seed = 417
  const rand = () => (seed = seed * 16807 % 2147483647) / 2147483647
  const top = $('.stage').offsetTop
  const height = $('.stage').clientHeight
  const horizon = top + height * .44
  const sky = c.createLinearGradient(0, 0, 0, horizon)
  sky.addColorStop(0, '#bbdcff')
  sky.addColorStop(.47, '#e2f2ff')
  sky.addColorStop(.78, '#fff6e7')
  sky.addColorStop(1, '#ffbe96')
  c.fillStyle = sky
  c.fillRect(0, 0, w, h)
  const glow = c.createRadialGradient(w*.51,top*.46,0,w*.5,top*.5,w*.59)
  glow.addColorStop(0,'#ffffffa8')
  glow.addColorStop(1,'#ffffff00')
  c.fillStyle = glow
  c.fillRect(0,0,w,h)
  // A few swifts above the ridgeline.
  for (const [x,y,s] of [[.08,.72,9],[.12,.665,13],[.153,.73,7],[.88,.8,8],[.92,.74,11]]) {
    c.save()
    c.translate(x*w,(w < 700 ? y*.55 : y)*top)
    const size = s * Math.min(1,w/740)
    c.scale(size,size)
    c.rotate(rand()*.65-.4)
    c.fillStyle = '#37597a'
    c.beginPath()
    c.moveTo(-1,-.32)
    c.quadraticCurveTo(-.4,-.4,0,0)
    c.quadraticCurveTo(.35,-.5,1,-.5)
    c.quadraticCurveTo(.35,-.25,0,.25)
    c.quadraticCurveTo(-.5,-.22,-1,-.32)
    c.fill()
    c.restore()
  }
  function tree(x,y,size) {
    c.beginPath()
    c.moveTo(x,y-size)
    for(let side of [-1,1]) {
      c.moveTo(x,y-size)
      for(let j=1;j<12;j++) {
        const dx = size*side*j*(.008+rand()*.01)
        c.lineTo(x+dx,y-size+j*size/11)
        c.lineTo(x+dx*.41,y-size+(j-.75)*size/11)
      }
      c.lineTo(x,y+1)
      c.closePath()
    }
    c.fill()
  }
  const layers = [
    ['#c1c5dc',-.055,.2],['#939fca',.06,.18],['#728cb9',.145,.26],
    ['#456ca1',.27,.19],['#284f82',.40,.28],['#193d69',.55,.23],['#10294c',.72,.12]
  ]
  layers.forEach(([color,base,depth],i) => {
    const ridge = x => {
      const u = x/w
      return top + height * (base + Math.sin(Math.PI*u)*depth + .051*Math.sin(13*u+i*3.5)
        + .029*Math.sin(34*u+i*2) + .013*Math.cos(72*u+4*i) + .005*Math.cos(164*u+i))
    }
    c.fillStyle = color
    c.beginPath()
    c.moveTo(0,h)
    for(let x=0;x<=w;x++) c.lineTo(x, ridge(x)+rand()*2)
    c.lineTo(w,h)
    c.fill()
    if (i>=3) {
      for (let x=0;x<w;x+=.6+rand()*(i-2)) {
        tree(x,ridge(x)+4,(.28+rand()*.9)*Math.min(w/1350,1.4)*[0,0,0,13,33,68,119][i])
      }
    }
  })
}
new ResizeObserver(landscape).observe($('.sky'))
