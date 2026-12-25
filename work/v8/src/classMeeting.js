import * as T from 'three'
import {roomPoint,rise,scale,yawDelta,roomAt} from './plan.js'

// Re-typeset the projected slide, without the students standing in front of it.
// The close-up and in-room screen share a single 16:9 canvas.
const rows=[
  ['进入国家集训队',4],['保送北大、清华',4],['北大清华复旦一本优惠',8],['北大校长实名推荐',4],
  ['清华领军计划',2],['清华拔尖计划',4],['中科大一本优惠',13],['中科大降分优惠',4],
  ['复旦腾飞计划',2],['复旦望道计划',2],['上交大志远计划',1],['清华大学校荐名单',6],
  ['北京大学校荐名单',7],['中科大校荐名单',6],['上交大校荐名单',14],['浙大校荐名单',25],['南京大学校荐名单',6]
]
function paint(canvas){
  const c=canvas.getContext('2d')
  c.fillStyle='#f3f6ff';c.fillRect(0,0,1600,900)
  c.strokeStyle='#1b253a';c.lineWidth=2
  c.fillStyle='#162033';c.font='32px SimSun,serif';c.textBaseline='middle'
  function column(x,start,heights){
    let y=26
    for(let i=0;i<heights.length;i++){
      const h=heights[i],n=i+start
      const [label,num]=n?rows[n-1]:['名称','人数']
      c.strokeRect(x,y,527,h)
      for(const v of [112,416])c.fillRect(x+v,y,2,h)
      c.textAlign='center'
      c.fillText(n||'序号',x+56,y+h/2)
      c.fillText(num,x+472,y+h/2)
      c.textAlign='left'
      if(n===3){c.fillText(label.slice(0,-2),x+126,y+h/2-18);c.fillText('优惠',x+126,y+h/2+18)}
      else c.fillText(label,x+126,y+h/2,276)
      y+=h
    }
  }
  column(94,0,[56,57,91,90,148,97,54,199,56])
  column(709,9,[50,50,53,78,87,82,148,226,74])
  c.textAlign='center';c.fillStyle='#ae3446';c.font='66px KaiTi,serif'
  for(const [j,text] of ['今日我以学校为荣','明日学校以我为荣'].entries())
    Array.from(text).forEach((letter,k)=>c.fillText(letter,1378+86*j,140+k*84))
}

export function mountMeetingScreen(model){
  const canvas=document.createElement('canvas')
  canvas.width=1600;canvas.height=900;paint(canvas)
  const map=new T.CanvasTexture(canvas)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=8
  const width=2.66*scale
  const screen=new T.Mesh(new T.PlaneGeometry(width,width*9/16),new T.MeshBasicMaterial({map,toneMapped:false}))
  const [x,z]=roomPoint(1,3,4.87-.303,-1.84)
  screen.name='东504 · 一体机屏幕'
  screen.position.set(x,4.05*4+rise+1.89,z)
  screen.rotation.y=Math.PI-yawDelta(1,3)
  model.add(screen)
}
export function meetingScreen(model,p,$,panel){
  const screen=model.getObjectByName('东504 · 一体机屏幕'),lit=screen.material
  const off=new T.MeshBasicMaterial({color:0x14191d})
  const dialog=$('meeting504'),canvas=lit.map.image
  dialog.querySelector('section').appendChild(canvas)
  let zoom=false
  function toggle(value){
    zoom=value
    dialog.classList.toggle('zoomed',zoom)
    $('zoom504').textContent=zoom?'全页':'放大'
    if(!zoom)canvas.parentNode.scrollTo(0,0)
  }
  $('zoom504').onclick=()=>toggle(!zoom)
  $('exit504').onclick=()=>panel('')
  $('off504').onclick=()=>{screen.material=off;panel('')}
  dialog.oncancel=e=>{e.preventDefault();panel('')}
  return {
    point:screen.position,
    get text(){return screen.material===lit?'查看班会课件':'播放班会课件'},
    nearby(){return p.x>0&&Math.abs(p.y-4*4.05-rise)<.32&&roomAt(p.x,p.z)===3&&
      Math.hypot(p.x-screen.position.x,p.z-screen.position.z)<3.15},
    open(){panel('meeting')},
    show(){screen.material=lit;toggle(false);dialog.showModal()},
    close(){dialog.close()},
    key(e){if(e.code==='Escape'||e.code==='Backspace'){e.preventDefault();if(!e.repeat)panel('')}}
  }
}
