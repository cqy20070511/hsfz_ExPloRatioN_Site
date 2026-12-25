import {ink} from './schoolPrint.js'

const event='华南师范大学附属中学第44届青春旋律艺术节晚会'
const theme='星炬照青春'
const tau=2*Math.PI
function wash(c,x,y,w,h,color){
  c.save()
  c.translate(x,y)
  c.scale(w,h)
  const g=c.createRadialGradient(0,0,0,0,0,1)
  g.addColorStop(0,color)
  g.addColorStop(1,color.slice(0,7)+'00')
  c.fillStyle=g
  c.fillRect(-1,-1,2,2)
  c.restore()
}
function glint(c,x,y,size){
  wash(c,x,y,1.6*size,1.6*size,'#ffce67a1')
  wash(c,x,y,2.3*size,2,'#fffde5ff')
  wash(c,x,y,2,1.3*size,'#fffde5ff')
  wash(c,x,y,6,6,'#ffffff')
}
export function backdrop(c){
  let seed=44
  const rnd=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
  const bg=c.createLinearGradient(0,0,0,1280)
  for(const [t,k] of [[0,'#500818'],[.31,'#9c091d'],[.56,'#d32c29'],[.77,'#ff8142'],[1,'#8b0810']])bg.addColorStop(t,k)
  c.fillStyle=bg
  c.fillRect(0,0,2048,1280)
  wash(c,638,62,710,510,'#270318bf')
  wash(c,1530,345,640,323,'#630411b0')
  c.globalCompositeOperation='screen'
  c.save()
  c.rotate(-.23)
  for(let i=0;i<5;i++)wash(c,760+i*292,510+i*132,810,56+i*8,'#ff5a312e')
  c.restore()
  wash(c,1030,930,986,384,'#ffb52eff')
  wash(c,1024,924,750,192,'#ffeeb2ff')
  // Thin bundles of light following the folds across the lower part of the LED.
  for(const side of [-1,1]){
    c.save()
    if(side<0){c.translate(2048,0);c.scale(-1,1)}
    for(let i=0;i<145;i++){
      const t=i/144
      c.beginPath()
      c.moveTo(-20,610+220*t+side*32)
      c.bezierCurveTo(454,481+560*t,698,1066-192*t,1180,916+120*t)
      c.bezierCurveTo(1437,869+284*t,1650,690-60*t,2070,616+270*t)
      c.lineWidth=i%14===0?2.8:1.5
      c.strokeStyle=i%14===0?'#ffcb7e8a':'#ffad5521'
      c.stroke()
    }
    c.restore()
  }
  for(let i=0;i<820;i++){
    const x=rnd()*2048,y=545+Math.pow(rnd(),.48)*520
    if(Math.abs(x-1024)<362&&y<778)continue
    wash(c,x,y,1+3*rnd(),1+3*rnd(),'#ffdc8ada')
    if(i%39===0)glint(c,x,y,7+18*rnd())
  }
  c.globalCompositeOperation='source-over'
  c.textAlign='center'
  c.strokeStyle='#deedff'
  for(const r of [59,54,40]){
    c.lineWidth=r===59?4:2
    c.beginPath();c.arc(1024,159,r,0,tau);c.stroke()
  }
  ink(c,990,125,68,70,'#dfedff',true)
  for(let i=0;i<42;i++){
    const a=tau*i/42
    c.fillStyle='#dceeff'
    c.fillRect(1022+47*Math.cos(a),157+47*Math.sin(a),4,4)
  }
  c.shadowColor='#660212'
  c.shadowBlur=10
  c.shadowOffsetY=4
  const gold=c.createLinearGradient(0,250,0,440)
  gold.addColorStop(0,'#ffffff');gold.addColorStop(.64,'#fff7db');gold.addColorStop(1,'#ffcc7e')
  c.font='bold 159px KaiTi, STKaiti, "Kaiti SC", serif'
  c.fillStyle=gold
  Array.from(theme).forEach((char,i)=>{
    c.save();c.translate(1024+(i-2)*163,402+[0,12,-7,7,-5][i])
    c.transform(1,-.062,-.16,i%2?.85:1,0,0)
    c.fillText(char,0,0);c.restore()
  })
  c.fillStyle='#fff4dc'
  c.font='bold 53px "Microsoft YaHei",sans-serif'
  c.fillText(event,1024,523,1700)
  c.font='43px "Microsoft YaHei",sans-serif'
  c.fillText('2025年12月30日',1024,640)
  c.shadowBlur=c.shadowOffsetY=0
  for(const x of [690,1358])wash(c,x,624,120,2.5,'#ffd395ef')
  glint(c,982,394,36)
  glint(c,1402,298,17)
}
export function marquee(c){
  c.fillStyle='#0e0914';c.fillRect(0,0,3072,208)
  c.fillStyle='#ff3c24'
  c.shadowColor='#ff1706';c.shadowBlur=17
  c.font='bold 104px "Microsoft YaHei",sans-serif'
  c.textAlign='center'
  const line=theme+'——'+event
  c.fillText(line,1536,141,2930)
  c.shadowBlur=4
  c.fillText(line,1536,141,2930)
  c.shadowBlur=0
  c.fillStyle='#10051456'
  for(let i=0;i<3072;i+=4)c.fillRect(i,0,1,208)
  for(let i=0;i<208;i+=4)c.fillRect(0,i,3072,1)
}
export function wood(c){
  let seed=915
  const rand=()=>((seed=Math.imul(seed,16807)>>>0)/4294967296)
  for(let j=0;j<91;j++){
    let y=j*9
    for(let x=-90*rand();x<2048;){
      const d=75+107*rand()
      c.fillStyle='hsl('+(17+rand()*7)+' 54% '+(35+rand()*14)+'%)';c.fillRect(x,y,d+.5,9)
      for(let i=0;i<12;i++){c.fillStyle=rand()>.5?'#3c201824':'#ffe4bd25';c.fillRect(x+rand()*d,y+rand()*8,rand()*41,.8)}
      c.fillStyle='#411e284f';c.fillRect(x,y,d,.68);x+=d
    }
  }
  c.fillStyle='#2c04094c';c.fillRect(0,0,2048,816)
  wash(c,1024,664,706,445,'#ff984080')
  c.globalCompositeOperation='screen'
  for(let i=0;i<19;i++){
    const x=590+49*i
    wash(c,x,710,69,254,i%3?'#ffc09251':'#92c2ff62')
    wash(c,x,688,9+rand()*16,216,'#ffdbbb42')
  }
  for(let i=0;i<2500;i++) {
    c.fillStyle=rand()<.3?'#dde9ff30':'#fff7e71c'
    c.fillRect(478+rand()*1020,478+rand()*338,rand()*18,.75)
  }
}