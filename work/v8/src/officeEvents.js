import * as T from 'three'
import {eastOffice} from './office.js'
import {sheet} from './surfaceLibrary.js'
import {roomAt,rise,balconyAt} from './plan.js'

// The table stack, the copy in hand and the full-page reader use one scan.
function papers(scene,avatar,map){
  const stack=new T.Group()
  stack.name='五楼 · 数学周练卷'
  stack.position.fromArray(eastOffice.paper)
  stack.rotation.y=-Math.PI/2
  scene.add(stack)
  const print=new T.MeshStandardMaterial({map,roughness:.86,side:T.DoubleSide})
  const edges=new T.MeshStandardMaterial({color:0xf3efe2,roughness:.86})
  const width=.245,height=width*896/628
  const pad=new T.BoxGeometry(width,.008,height)
  const flat=new T.PlaneGeometry(width,height).rotateX(-Math.PI/2)
  for(const [i,[x,z,r]] of [[.077,-.031,-.14],[.049,-.018,-.04],[-.014,.014,.038],[-.047,.021,.17]].entries()){
    const sheaf=new T.Mesh(pad,edges),page=new T.Mesh(flat,print)
    sheaf.receiveShadow=page.receiveShadow=true
    sheaf.position.set(x,.004+i*.008,z)
    sheaf.rotation.y=r
    page.position.y=.0043
    sheaf.add(page);stack.add(sheaf)
  }
  // The loose copy is lifted near its lower corner.
  const pageMesh=new T.PlaneGeometry(width,height,8,12)
  const pos=pageMesh.attributes.position
  for(let i=0;i<pos.count;i++){
    const curl=Math.max(0,-pos.getY(i)/height+pos.getX(i)/width-.62)
    pos.setZ(i,.126*curl*curl)
  }
  pageMesh.computeVertexNormals()
  const top=new T.Mesh(pageMesh,print)
  top.position.set(-.118,.034,.039)
  top.rotation.set(-Math.PI/2,-.074,0,'YXZ')
  top.receiveShadow=true;stack.add(top)
  const hand=new T.Mesh(pageMesh,print)
  hand.name='随身 · 数学周练卷'
  hand.position.set(-.022,-.444,-.030)
  hand.rotation.set(.12,-.96,-.115,'YXZ')
  hand.visible=false
  avatar.root.getObjectByName('Forearm.R').add(hand)
  return {top,hand}
}

export function officeEvents({scene,avatar,p,$,toast,panel}){
  const scan=sheet('mathWeekly')
  scan.wrapS=scan.wrapT=T.ClampToEdgeWrapping
  const {top,hand}=papers(scene,avatar,scan)
  const paper=new T.Vector3(...eastOffice.paper),radio=new T.Vector3(...eastOffice.radio)
  paper.y+=.056
  const radioPanel=$('radioPanel'),reader=$('paperReader')
  const text=$('radioText'),send=$('sendRadio'),notice=$('notice')
  let pending='',remaining=0,hasPaper=false
  const weekly={name:'数学周练卷',point:paper,mesh:top,read,collect:()=>{hasPaper=true}}

  function targets(add){
    if(Math.abs(p.y-16.2)>.21||p.x<36.92||p.z<36.91)return
    if(Math.hypot(p.x-radio.x,p.z-radio.z)<1.62)
      add('office',radio,radio,pending?'修改年级广播':'使用年级广播',4)
  }
  function use(target){
    if(target===radio){panel('radio');return}
  }

  function validate(){
    $('radioCount').textContent=text.value.length+' / '+text.maxLength
    send.disabled=!text.value.trim()||text.value.length>text.maxLength
  }
  text.oninput=validate
  $('radioForm').onsubmit=e=>{
    e.preventDefault()
    validate()
    if(send.disabled||!radioPanel.open)return
    pending=text.value.trim()
    panel('')
    toast('广播已发送 · 进教室时播出')
  }
  function read(){if(hasPaper)panel('paper')}
  for(const modal of [radioPanel,reader]){
    modal.querySelector('.dismiss').onclick=()=>panel('')
    modal.oncancel=e=>{e.preventDefault();panel('')}
    modal.onclick=e=>{if(e.target===modal)panel('')}
  }
  function show(tab){
    if(tab==='radio'){
      text.value=pending;validate()
      send.textContent=pending?'更新广播':'发送广播'
      $('radioHint').textContent=pending?'更新后将替换尚未播出的内容。':'下次进入四至六楼的教室时播出。'
      radioPanel.showModal()
      text.focus({preventScroll:true})
      text.setSelectionRange(text.value.length,text.value.length)
    }else{
      $('paperScan').src=scan.image.src
      reader.showModal()
      $('paperScroll').scrollTop=0
      $('paperScroll').focus({preventScroll:true})
    }
  }
  function close(){
    if(radioPanel.open){radioPanel.close();text.value=''}
    if(reader.open)reader.close()
  }
  function key(e){
    if(e.isComposing||e.keyCode===229)return
    if(e.code==='KeyE'&&e.repeat&&radioPanel.open){e.preventDefault();return}
    if(e.code==='Escape'||reader.open&&e.code==='KeyI'){
      e.preventDefault();if(!e.repeat)panel('')
    }else if(radioPanel.open&&e.target===text&&e.key==='Enter'&&!e.shiftKey){
      e.preventDefault();if(!e.repeat)$('radioForm').requestSubmit()
    }
  }
  function dismiss(){
    remaining=0;notice.hidden=true;$('noticeText').textContent=''
  }
  $('closeNotice').onclick=dismiss

  function checkEntry(){
    if(!pending)return
    const level=Math.round(p.y/4.05)
    if(level<1||level>5||Math.abs(p.y-level*4.05-rise)>.24)return
    const i=roomAt(p.x,p.z,.19)
    if(i<0||balconyAt(p.x,p.z))return
    if(pending&&level>=3){
      // User text is displayed locally and is never interpreted as markup.
      $('noticeText').textContent=pending
      remaining=8+pending.length*.14
      pending='';notice.hidden=false
    }
  }
  function tick(dt,cam,playing,seated){
    hand.visible=hasPaper&&!seated
    if(remaining&&playing){
      remaining-=dt
      if(remaining<=0)dismiss()
    }
  }
  return {weekly,targets,use,read,show,close,key,checkEntry,tick}
}
