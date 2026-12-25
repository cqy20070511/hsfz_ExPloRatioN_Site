import {describe,wrap,stamp} from './campusTime.js'
const pi=Math.PI,tau=2*pi
const angle=m=>m*pi/720-pi/2
const stops=[[355,'拂晓'],[420,'清晨'],[570,'上午'],[720,'正午'],[900,'午后'],[1050,'傍晚'],[1125,'黄昏'],[1200,'夜晚'],[0,'深夜']]

function dial(canvas,m,now,wet){
  const c=canvas.getContext('2d'),gold='#ffdf93',white='#fff9e8'
  c.setTransform(2,0,0,2,420,420);c.clearRect(-210,-210,420,420)
  function circle(x,y,r,color,b=0){
    c.beginPath();c.arc(x,y,r,0,tau)
    if(b){c.strokeStyle=color;c.lineWidth=b;c.stroke()}
    else{c.fillStyle=color;c.fill()}
  }
  function line(x,y,X,Y,color,b){
    c.beginPath();c.moveTo(x,y);c.lineTo(X,Y);c.strokeStyle=color;c.lineWidth=b;c.stroke()
  }
  function text(s,x,y,px,col=white,w=500){
    c.fillStyle=col;c.font=w+' '+px+'px system-ui,"Microsoft YaHei",sans-serif'
    c.textAlign='center';c.textBaseline='middle';c.fillText(s,x,y)
  }
  function tick(t,start,end,col,w){
    const a=angle(t)
    line(start*Math.cos(a),start*Math.sin(a),end*Math.cos(a),end*Math.sin(a),col,w)
  }
  circle(0,0,194,'#102c39')
  const g=c.createConicGradient(-pi/2,0,0)
  for(const [t,col] of [[0,'#192e55'],[.208,'#344767'],[.26,'#ed9f84'],[.31,'#fed098'],[.415,'#69b8ca'],[.5,'#499ec1'],[.65,'#70b3cd'],[.738,'#f8be74'],[.78,'#ca7e87'],[.84,'#464c80'],[1,'#192e55']])g.addColorStop(t,col)
  circle(0,0,188,g);circle(0,0,174,'#102c39')
  circle(0,0,194,'#dcedd559',1)
  for(let i=0;i<144;i++)tick(i*10,i%6?169:164,174,i%6?'#bbd3d880':white,i%6?1:2)
  for(let i=0;i<24;i++){
    const a=angle(i*60)
    text(('0'+i).slice(-2),151*Math.cos(a),151*Math.sin(a),i%3?12:16,i%3?'#c1d8df':white,600)
  }
  tick(now,175,188,white,3)
  const dark=m<360||m>=1140,warm=!dark&&(m<472||m>1010)
  c.save()
  c.beginPath();c.arc(0,0,129,0,tau);c.clip()
  const sky=c.createLinearGradient(0,-129,0,123)
  sky.addColorStop(0,wet?'#263e51':dark?'#112543':warm?'#474768':'#145168')
  sky.addColorStop(.73,wet?'#627b81':dark?'#355171':warm?'#c2786c':'#498b9a')
  sky.addColorStop(1,dark?'#5f7386':warm?'#ffc475':'#ebcd97')
  c.fillStyle=sky;c.fillRect(-130,-130,260,260)
  if(wet){
    for(let i=0;i<60;i++){
      const x=i*53%253-127,y=i*121%251-125
      line(x,y,x-3,y+9,'#a2cbd44a',1.3)
    }
    for(const [x,y,r] of [[0,-80,12],[12,-76,8],[-11,-74,7],[1,-74,7]])circle(x,y,r,'#dce5e2')
    for(let j=-1;j<=1;j++)line(j*8,-64,j*8-2,-58,white,2)
  }else if(dark){
    for(let i=0;i<46;i++)circle(i*53%253-127,i*143%121-125,i%3?.7:1.35,'#d5e9f6bf')
    c.fillStyle=gold;c.beginPath();c.arc(0,-74,16,-.35,4.4);c.arc(6,-81,14,3.69,1.02,true);c.fill()
  }else{
    circle(0,-74,10,gold)
    for(let i=0;i<12;i++){
      const a=i*pi/6,x=Math.cos(a),y=Math.sin(a)
      line(14*x,-74+14*y,19*x,-74+19*y,gold,2)
    }
  }
  // A silhouette of the two classroom wings with the stepped central roof.
  for(const s of [-1,1])for(let i=0;i<3;i++){
    const x=s*(56+i*28)-14,y=61-i*8
    c.fillStyle=['#315161','#294758','#213e50'][i];c.fillRect(x,y,29,96)
    for(let k=0;k<3;k++)for(let j=0;j<5;j++){
      c.fillStyle=dark&&(j+k+i)%3?'#f6d298':'#7299a480';c.fillRect(x+3+8*k,y+5+j*10,5,4)
    }
  }
  c.fillStyle='#203c4d';c.fillRect(-45,72,90,65);c.fillRect(-32,64,64,14)
  for(let j=-3;j<=3;j++)line(j*11,80,j*11,108,'#98b9b985',5)
  circle(0,72,8,'#efe3b7');line(0,72,3,68,'#224152',1.5);line(0,72,-4,72,'#224152',1.5)
  c.fillStyle='#142f3e';c.fillRect(-120,106,240,30)
  text(stamp(m),0,-15,52,white,650)
  text(describe(m),0,28,16,'#fff3ce',600)
  c.restore()
  circle(0,0,129,'#fce3ae73',1)
  const a=angle(m)
  c.save();c.rotate(a)
  c.fillStyle=gold;c.beginPath();c.moveTo(128,0);c.lineTo(184,7);c.lineTo(184,-7);c.fill()
  circle(185,0,13,gold);circle(185,0,8,'#153e49');circle(185,0,5,white);c.restore()
}
export function clockPanel($,panel,clock){
  const modal=$('clockPanel'),canvas=$('clockFace'),edit=$('clockEdit'),buttons=[...$('clockWeather').children]
  let current,value,mode,drag=null
  const shortcuts=stops.map(([m,text])=>{
    const b=document.createElement('button')
    b.innerHTML=text+'<span>'+stamp(m)+'</span>'
    b.onclick=()=>set(m);$('clockStops').append(b)
    return b
  })
  function set(m,typing=false){
    value=wrap(Math.round(m))
    const wet=clock.rainAt(value,mode)>.2
    if(!typing)edit.value=stamp(value)
    canvas.setAttribute('aria-valuenow',value);canvas.setAttribute('aria-valuetext',stamp(value)+' '+describe(value))
    $('clockPhase').textContent=describe(value)+' · '+(wet?'阵雨':value<360||value>=1140?'晴夜':'晴朗')
    $('clockNext').textContent='调时只改变光照和天气，同学继续自由漫游。'
    shortcuts.forEach((b,i)=>b.setAttribute('aria-pressed',stops[i][0]===value))
    buttons.forEach((b,i)=>b.setAttribute('aria-pressed',i===mode))
    dial(canvas,value,current,wet)
  }
  function pick(e){
    const r=canvas.getBoundingClientRect(),x=e.clientX-r.x-r.width/2,y=e.clientY-r.y-r.height/2
    if(Math.hypot(x,y)>r.width*.115)set(Math.atan2(x,-y)*720/pi)
  }
  canvas.onpointerdown=e=>{
    if(e.button!==0||drag!==null)return
    drag=e.pointerId;canvas.setPointerCapture(drag);pick(e)
  }
  canvas.onpointermove=e=>{if(e.pointerId===drag)pick(e)}
  canvas.onlostpointercapture=canvas.onpointercancel=()=>{drag=null}
  canvas.onkeydown=e=>{
    const step={ArrowLeft:-1,ArrowRight:1,ArrowDown:-5,ArrowUp:5,PageUp:60,PageDown:-60}[e.code]
    if(step){e.preventDefault();set(value+step)}
  }
  edit.oninput=()=>{if(edit.value)set(edit.valueAsNumber/60000,true)}
  $('clockMinus').onclick=()=>set(value-1);$('clockPlus').onclick=()=>set(value+1)
  buttons.forEach((b,i)=>b.onclick=()=>{mode=i;set(value)})
  function confirm(){
    if(!edit.reportValidity())return
    clock.seek(value,mode);panel('')
  }
  $('clockGo').onclick=confirm
  $('clockCancel').onclick=$('clockClose').onclick=()=>panel('')
  modal.oncancel=e=>{e.preventDefault();panel('')}
  return {
    open(){
      drag=null;current=Math.floor(clock.minute);mode=clock.mode
      $('clockNow').textContent='当前 '+stamp(current)+' · '+describe(current)
      set(current);modal.showModal();modal.scrollTop=0
    },
    close(){modal.close()},
    key(e){
      if(e.repeat)return
      if(e.code==='Escape'||e.code==='KeyT'){e.preventDefault();panel('')}
      if(e.code==='Enter'&&e.target.tagName!=='BUTTON'){e.preventDefault();confirm()}
    }
  }
}