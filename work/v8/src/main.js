import {plantingLayers} from './plantingLayers.js'
import {campusClock} from './campusClock.js'
import {clockPanel} from './clockPanel.js'
import {describe,stamp} from './campusTime.js'
import {meetingScreen} from './classMeeting.js'
import {gardenFish} from './jujingPond.js'
import {traversal} from './traversal.js'
import {pedestrians} from './pedestrians.js'
import {pickups} from './pickups.js'
import {lobbyPiano} from './piano.js'
import {buildPiano} from './pianoModel.js'
import {officeEvents} from './officeEvents.js'
import {campusWater} from './campusWater.js'
import {campusShop} from './campusShop.js'
import {texturesReady} from './surfaceLibrary.js'
import {daylight} from './daylight.js'
import {studentRenderer} from './studentRenderer.js'
import {duskSky} from './dusk.js'
import {doorSystem} from './terrace.js'
import {schoolDoorSystem} from './schoolDoors.js'
import {campusInteraction,classroomComputer} from './campusInteraction.js'
import {whiteboardInteraction} from './whiteboardInteraction.js'
import {diagram} from './diagram.js'
import {roomPoint,approach,bays,frontSign,lessonYaw,bayT,rise} from './plan.js'
import {setGymShow,tickGymShow} from './auditorium.js'
import {chess} from './chess.js'
import {planeReflections} from './planeReflections.js'
import {campusCulling} from './frustum.js'
import {pipeline} from './shade.js'
import {precipitation} from './weather.js'
import {views,firstCatView,firstMovementView,class504View,photoViews,lunchView,whiteboardView} from './views.js'
import {catLife} from './catLife.js'
import {liftSystem} from './junction.js'
import * as T from 'three'
import {World} from './world.js'
import {academic} from './academic.js'
import {grounds} from './grounds.js'
import {library} from './library.js'
import {eastSquare} from './eastSquare.js'
import {alumniWalk} from './alumniWalk.js'
import {eastGallery} from './eastGallery.js'
import {outer} from './outer.js'
import {makeAvatar} from './avatar.js'
import {campusParty} from './campusParty.js'
import {motion} from './motion.js'
import {sites,place,drawMap} from './map.js'
const $=id=>document.getElementById(id),cn=$('scene'),touch=matchMedia('(pointer:coarse)').matches
const pi=Math.PI,cos=Math.cos,sin=Math.sin,clamp=T.MathUtils.clamp
function start(){
  let renderer=new T.WebGLRenderer({canvas:cn,antialias:true,powerPreference:'high-performance',preserveDrawingBuffer:false})
  const compose=pipeline(renderer)
  let softShadows=true
  const scene=new T.Scene(),cam=new T.PerspectiveCamera(64,1,.13,562)
  const w=new World();w.grove=[]
  grounds(w);academic(w);library(w);outer(w);eastGallery(w);eastSquare(w);alumniWalk(w);const setChess=chess(w)
  buildPiano(w)
  const model=w.finish();w.expand(model);scene.add(model);let show=true;setGymShow(model,show)
  const foliage=plantingLayers(w,model,touch)
  const fish=gardenFish(scene)
  const lightField=daylight(model)
  const students=studentRenderer(scene,model,touch,lightField)
  const dividers=model.getObjectByName('食堂 · 隔板与座号')
  let festival=false
  dividers.visible=false;setChess(false)
  function partitions(on){dividers.visible=on;renderer.shadowMap.needsUpdate=true}
  function chessDay(on){festival=on;setChess(on,p);renderer.shadowMap.needsUpdate=true}
  const skyRain=precipitation(scene),ribbon=model.getObjectByName('毕业季 · 长联')
  const localLight=new T.PointLight(0xfff8e8,1.28,7,1.63);scene.add(localLight)
  function banners(on){ribbon.visible=on;model.getObjectByName('毕业季 · 彩旗').visible=on;renderer.shadowMap.needsUpdate=true}
  function lens(z=1){if(cam.zoom!==z){cam.zoom=z;cam.updateProjectionMatrix()}}
  const avatar=makeAvatar(lightField)
  avatar.root.traverse(o=>{o.castShadow=false;o.receiveShadow=true});scene.add(avatar.root)
  let tex=document.createElement('canvas');tex.width=tex.height=128
  let ctx=tex.getContext('2d'),grad=ctx.createRadialGradient(64,64,0,64,64,64)
  grad.addColorStop(0,'#000a');grad.addColorStop(.65,'#0004');grad.addColorStop(1,'#0000')
  ctx.fillStyle=grad;ctx.fillRect(0,0,128,128)
  let shadow=new T.Mesh(new T.PlaneGeometry(1.12,1.01),new T.MeshBasicMaterial({map:new T.CanvasTexture(tex),depthWrite:false,transparent:true,opacity:.68}))
  shadow.rotation.x=-pi/2;scene.add(shadow)
  const sun=new T.DirectionalLight(0xffedcf,2.11),ambient=new T.HemisphereLight(0xf4f9ff,0xffe5cf,1.68)
  scene.add(ambient,sun,sun.target)
  const sky=new T.Mesh(new T.SphereGeometry(484,40,24),new T.ShaderMaterial({
    side:T.BackSide,depthWrite:false,uniforms:{night:{value:0},rain:{value:0},day:{value:1},light:{value:new T.Vector3()}},
    vertexShader:'varying vec3 v; void main(){v=position; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
    fragmentShader:duskSky}))
  scene.add(sky)
  scene.fog=new T.FogExp2(0xc6e4f3,.00465)
  renderer.shadowMap.enabled=true;renderer.shadowMap.type=T.PCFSoftShadowMap;renderer.shadowMap.autoUpdate=false
  sun.castShadow=true;sun.shadow.mapSize.setScalar(Math.min(renderer.capabilities.maxTextureSize,touch?2048:4096))
  Object.assign(sun.shadow.camera,{left:-90,right:90,top:90,bottom:-90,near:1,far:549});sun.shadow.camera.updateProjectionMatrix()
  sun.shadow.normalBias=.043;sun.shadow.bias=-.00018
  const p=new T.Vector3(0,.069,19),mv=motion(w,p),keys={},vec=new T.Vector3()
  const crowd=pedestrians(students.actors,p,mv,students.nodes)
  const moves=traversal(p,mv,crowd)
  const doors=doorSystem(w,p,renderer)
  const school=schoolDoorSystem(w,model,p,renderer,students.actors)
  let air=false,orbitAngle=.48,elevation=.69,radius=152,focus=new T.Vector3(0,1,-6)
  let yaw=0,pitch=.012,first=false,distance=4.45,zoom=4.45,fx=0,fz=0,t=0,last=performance.now(),tab='',collected=new Set(),look=null,joystick=null,stick=[0,0],active=false,hitMap
  let density=Math.min(devicePixelRatio,touch?1.13:1.5,Math.sqrt(3100000/(innerWidth*innerHeight)))
  function resize(){
    cam.aspect=innerWidth/innerHeight;cam.updateProjectionMatrix()
    renderer.setPixelRatio(density);renderer.setSize(innerWidth,innerHeight,false)
  }
  resize();addEventListener('resize',resize)
  try{collected=new Set(JSON.parse(localStorage.getItem('juqing-v2')||'null')||JSON.parse(localStorage.getItem('juqing-v1')||'[]').filter(i=>i!==18))}catch{}
  const walkingSound=audio(()=>clock.rain<.2)
  let toastID=0
  function toast(s){clearTimeout(toastID);$('toast').textContent=s;$('toast').style.opacity=1;toastID=setTimeout(()=>$('toast').style.opacity=0,2200)}
  const lifts=liftSystem(w,model,p,name=>{
    yaw=p.x>0?-.78:.78;pitch=.18;mode(true);reset();toast(name+'电梯 · 按 1 至 6 选层')
  },toast)
  const computer=classroomComputer(model,p,$,panel),meeting=meetingScreen(model,p,$,panel)
  const whiteboard=whiteboardInteraction({w,model,p,panel,toast,mv})
  scene.add(cam)
  const water=campusWater(scene,p,toast),shop=campusShop(p,cam,toast)
  const office=officeEvents({scene,avatar,p,$,toast,panel})
  const loot=pickups({scene,p,mv,weekly:office.weekly,$,toast,panel,yaw:()=>yaw})
  const piano=lobbyPiano({scene,p,avatar,panel,$})
  const cats=catLife({scene,mv,p,$,sound:walkingSound})
  let savedLens=1
  const interaction=campusInteraction({w,p,water,shop,mv,students,doors,school,computer,meeting,whiteboard,office,gym,piano,cats,$,toast,reset,getYaw:()=>yaw,
    face:(a,b)=>{yaw=a;pitch=b;avatar.root.rotation.y=-a;lens(1);interact()}})
  const clock=campusClock({scene,w,sun,ambient,localLight,sky,renderer,button:$('time'),air:()=>air,
    onSeek:m=>{
      toast(stamp(m)+' · '+describe(m))
    }})
  const dial=clockPanel($,panel,clock)
  function aerial(on){
    if(lifts.riding||moves.state||air===on)return
    interaction.end()
    air=on;lens();reset();interact()
    $('aerial').style.color=air?'#ffd680':'white'
    $('mode').textContent=air?'返回地面':first?'第一人称':'第三人称'
    $('dot').style.display=first&&!air?'block':'none'
    cam.near=air?1.16:.13;cam.far=air?1200:562;sky.scale.setScalar(air?2.31:1);cam.updateProjectionMatrix()
    if(air){
      toast(touch?'拖动环绕 · 摇杆平移 · 点击图层图标返回':'拖动环绕 · 滚轮缩放 · WASD 平移 · G 返回')
      focus.set(clamp(p.x,-95,95),0,clamp(p.z,-125,60));radius=155;orbitAngle=.47;elevation=.755
      scene.fog.density=.00235
    }else scene.fog.density=.00465+clock.rain*.0046
    updateArea()
  }
  function mode(s){if(air){aerial(false);return}first=s;lens();$('mode').textContent=s?'第一人称':'第三人称';$('dot').style.display=s?'block':'none'}
  function reset(){for(const k in keys)keys[k]=false;stick=[0,0];look=null;joystick=null;fx=fz=0;$('knob').style.transform=''}
  function interact(){active=true;$('tip').style.opacity=0}
  function travel(id,fl=2){
    if(lifts.riding)return
    moves.cancel();interaction.end()
    aerial(false);panel('')
    if(id===13)partitions(false)
    if(id===12){show=true;setGymShow(model,show)}
    const [, ,x,z,ang,upper]=sites[id]
    p.set(x,id===6?2.469:(id===24||id===25)?2.229:(id===18||id===20||id===23)?.429:upper>1?(upper-1)*4.05:upper?(fl-1)*4.05+rise:.069,z)
    lifts.update(0);yaw=ang;pitch=id===26?-.32:id===12?-.097:id===14?.22:upper?.06:.012;avatar.root.rotation.y=-yaw
    mode(!!upper||id>=18||[5,6,9,10,13,17,19].includes(id));distance=zoom;interact();updateArea()
  }
  function visit(index){
    if(lifts.riding)return
    moves.cancel();interaction.end()
    aerial(false);panel('');mode(true);interact()
    const [title,ref,...normal]=views[index]
    const bowl=title==='奥翔楼 · 花坛边的猫'
    const nearby=bowl&&cats.actors.slice(0,3).some(a=>Math.hypot(a.x-normal[0],a.z-normal[2])<1.9)
    const nearCat=index>=firstCatView&&index<firstMovementView?cats.visit(index-firstCatView):
      bowl&&!nearby?cats.visit(cats.closestHomeCat()):null
    const [x,y,z,angle,angleV,focal,,flag]=nearCat||normal
    p.set(x,y,z);lifts.update(0)
    if(title.includes('食堂'))partitions(index===35)
    if(title.includes('棋艺社')||festival)chessDay(title.includes('棋艺社'))
    if(index===10||index===16||title.startsWith('舞台')||title.startsWith('体育馆 · ')||title.startsWith('礼堂 · ')){show=index!==16;setGymShow(model,show)}
    if(typeof flag==='boolean')banners(flag)
    if(index>=104&&index!==whiteboardView){
      const here=doors.nearby()
      if(here&&here.goal===0)doors.toggle(here)
    }
    yaw=angle;pitch=angleV;avatar.root.rotation.y=-yaw
    if(index===firstMovementView){mode(false);distance=zoom}
    if(/^(体育馆四楼礼堂|上场前的礼堂|舞台 · |体育馆 · 手机星海|礼堂 · )/.test(title))lens(focal*Math.min(1,Math.max(.38,cam.aspect*.85)))
    else if(bowl&&!nearCat)lens(Math.min(1.43,Math.max(.45,cam.aspect*.92)))
    else if(index===whiteboardView)lens(Math.min(focal,cam.aspect*1.29,innerHeight<=510?1:focal))
    else if(index===lunchView)lens(focal*Math.min(1,Math.max(.225,cam.aspect*.606)))
    else if(index>=photoViews)lens(focal*Math.min(1,Math.max(.389,cam.aspect*.91)))
    else if(index===class504View)lens(Math.min(focal,cam.aspect*(cam.aspect<1?1.15:.975)))
    else lens(title==='格物楼 · 钢琴'?Math.min(focal,Math.max(.63,cam.aspect*1.08)):focal)
    updateArea()
    toast(ref==='翻越练习'?title+'  ·  '+(touch?'点翻越':'按 Z 翻越'):nearCat?'校园猫 · '+cats.focus.name:title+'  ·  '+ref)
  }
  views.map((_,i)=>i).sort((a,b)=>Number(a<188)-Number(b<188)||Number(a<180)-Number(b<180)||Number(a<160)-Number(b<160)||Number(a<104)-Number(b<104)).forEach(index=>{
    let [name,ref]=views[index]
    let b=document.createElement('button')
    b.innerHTML='<i>'+String(index+1).padStart(2,'0')+'</i><b>'+name+'</b><span>'+ref+'</span>'
    b.onclick=()=>visit(index);$('visits').append(b)
  })
  function filterViews(){
    const q=$('findView').value.trim().toLowerCase().replace(/\s+/g,'')
    let n=0
    for(const b of $('visits').children){
      const number=b.querySelector('i').textContent
      b.hidden=!!q&&!((q.length<=2||Number(q)<=views.length)&&/^\d+$/.test(q)?Number(q)===Number(number):b.textContent.toLowerCase().replace(/\s+/g,'').includes(q))
      if(!b.hidden)n++
    }
    $('found').textContent=n?n+' / '+views.length:'没有匹配机位'
  }
  $('findView').oninput=filterViews
  function gym(){
    if(air||lifts.riding)return 0
    if(p.y<1){
      const x=p.x+84,z=p.z+42,X=.942755*x+.333487*z,Z=-.333487*x+.942755*z
      if(X>21&&X<26.24&&Math.abs(Z)<9.56)return 1
    }
    if(p.y>10&&Math.hypot(p.x-sites[12][2],p.z-sites[12][3])<3.55)return 2
    return 0
  }
  function portal(){
    if(air||tab||lifts.riding||moves.state)return
    if(lifts.onboard){lookAtDoor();return}
    if(interaction.use()){updateArea();return}
    const near=gym()
    if(near===1){travel(12);toast('体育馆 · 四楼礼堂')}
    if(near===2){
      panel('');mode(true);interact();p.set(-62.788,.069,-34.496)
      yaw=1.911;pitch=.026;avatar.root.rotation.y=-yaw;updateArea();toast('体育馆 · 入口广场')
    }
  }
  $('enter').onclick=portal;$('views').onclick=()=>panel('views')
  let shownFloor=2,wingHit=()=>null
  const showFloor=fl=>{
    shownFloor=fl
    for(let [j,b] of [...$('chooseFloor').children].entries())b.setAttribute('aria-pressed',String(fl===j+1))
    wingHit=diagram($('wingCanvas'),fl,p,yaw)
    $('sub').textContent=fl===1?'一层 · 北端斜梯与南端电梯厅。选择 2F 至 6F 查看教室。':'点击教室进入。北侧斜切角的粉色半圆是小阳台，05 靠聚清园。'
  }
  for(let f=1;f<=6;f++){
    let b=document.createElement('button');b.textContent=f+'F';b.onclick=()=>showFloor(f);$('chooseFloor').append(b)
  }
  function goRoom(s,i,fl){
    if(lifts.riding||fl<2||fl>6||i<0||i>4)return
    moves.cancel();interaction.end()
    aerial(false);panel('');interact();mode(true);lens(1)
    const [x,z]=roomPoint(s,i,-frontSign(s,i)*3.68,-1.95)
    p.set(x,(fl-1)*4.05+rise,z);lifts.update(0)
    yaw=lessonYaw(s,i);pitch=.065
    avatar.root.rotation.y=-yaw;updateArea()
  }
  $('wingCanvas').onclick=e=>{
    const r=$('wingCanvas').getBoundingClientRect(),b=wingHit((e.clientX-r.left)*1300/r.width,(e.clientY-r.top)*890/r.height)
    if(b)goRoom(b.s,b.i,shownFloor)
  }
  $('wingPlan').onclick=()=>panel('plan')
  function panel(next){
    if(lifts.riding)return
    if(next===tab)next=''
    if(tab==='clock')dial.close()
    if(tab==='meeting')meeting.close()
    if(tab==='desktop')computer.close()
    if(tab==='whiteboard')whiteboard.close()
    if(tab==='piano'){piano.close();lens(savedLens)}
    if(tab==='radio'||tab==='paper')office.close()
    if(next)cats.stop()
    if(tab==='bag')$('bagPanel').close()
    tab=next;reset()
    if(document.pointerLockElement)document.exitPointerLock()
    if(tab==='radio'||tab==='paper'){interact();office.show(tab);return}
    if(tab==='clock'){interact();$('modal').hidden=true;dial.open();return}
    if(tab==='meeting'){interact();meeting.show();return}
    if(tab==='desktop'){interact();computer.show();return}
    if(tab==='whiteboard'){interact();whiteboard.show();return}
    if(tab==='bag'){interact();loot.inventory();$('bagPanel').showModal();return}
    if(tab==='piano'){interact();savedLens=cam.zoom;lens(1);piano.show();return}
    $('viewFilter').hidden=tab!=='views'
    if(tab==='views'){$('findView').value='';filterViews()}
    else if(document.activeElement===$('findView'))$('findView').blur()
    $('modal').hidden=!tab;if(!tab)return
    const map=tab==='map'
    $('heading').textContent=map?'校园地图':'漫游操作'
    $('sub').textContent=map?'点击编号或地点前往  ·  已收集 '+collected.size+' / '+sites.length+' 枚足迹':'聚清漫游   /   华师附中 · 石牌校区'
    $('wingPage').hidden=tab!=='plan'
    if(tab==='plan'){
      $('heading').textContent='教学区楼层图'
      showFloor(p.y>3.65?clamp(Math.round(p.y/4.05)+1,2,6):Math.abs(p.x)>26&&p.z>-33&&p.z<40?1:2)
    }
    $('book').hidden=!map;$('help').hidden=tab!=='help';$('visits').hidden=tab!=='views'
    document.querySelector('.sheet').scrollTop=0
    if(tab==='views'){
      $('heading').textContent='实景机位'
      $('sub').textContent='输入「东403」看娱乐白板，209–213 试翻越，201–208 找猫，200 弹钢琴，190 去天文台。'
    }
    if(map){
      hitMap=drawMap($('atlas'),p,yaw,collected,true)
      $('list').innerHTML=''
      sites.forEach(([name,hint],i)=>{
        let b=document.createElement('button')
        b.className=collected.has(i)?'done':''
        b.innerHTML='<span class="number">'+(i+1)+'</span><b>'+name+'</b><em>'+hint+'  ›</em>'
        b.onclick=()=>travel(i);$('list').append(b)
      })
    }
  }
  const full=()=>document.fullscreenElement?document.exitFullscreen():document.documentElement.requestFullscreen().catch(()=>toast('请用浏览器的全屏功能'))
  $('time').onclick=()=>panel('clock');$('map').onclick=$('mapButton').onclick=()=>panel('map')
  $('how').onclick=()=>panel('help');$('close').onclick=()=>panel('')
  $('aerial').onclick=()=>aerial(!air);$('fullscreen').onclick=full;$('view').onclick=()=>mode(!first)
  $('modal').onclick=e=>{if(e.target===$('modal'))panel('')}
  $('atlas').onclick=e=>{let r=$('atlas').getBoundingClientRect(),i=hitMap((e.clientX-r.left)*1280/r.width,(e.clientY-r.top)*1130/r.height);if(i>=0)travel(i)}
  const rows=[['W A S D  /  左下摇杆','行走'],['Shift  /  奔跑键','按住奔跑'],['鼠标拖动  /  方向键','转动视角'],['单击画面  /  Esc','锁定或释放鼠标'],['V  /  滚轮','切换视角或调节距离'],['M  /  L','校园地图或教学区楼层图'],['数字 1–6','电梯内选择楼层'],['P  /  C','实景机位或切换毕业长联和彩旗'],['J','体育馆演出与校景切换'],['空格  /  跳跃','原地起跳或在行走、奔跑中起跳，可在空中调整方向'],['Z  /  翻越','靠近并面向矮墙、栏杆、闸机或打开的窗格。金色亮起时可以翻越。'],['F  /  拾取','靠近标有名称的物品后拾取，按 I 查看背包'],['I  /  背包','查看随身物品。数学周练卷在东南角五楼办公室，拾取后可从背包阅读。'],['E  /  点按提示','开关门、落座和起身、操作广播、摸猫、弹琴等'],['X  /  换目标','切换附近的互动目标'],['东 503 · 一体机','靠近前黑板按 E，点图标或按 1–3 打开应用页，Esc 返回桌面或关机'],['东 504 · 一体机','靠近讲台按 E 查看班会课件，可放大、关机和重新播放'],['K  /  N','切换食堂隔板或修业楼棋艺社摊位'],['G  /  滚轮','俯瞰校园或缩放模型'],['T  /  右上角时间','拖动表盘或输入时间。每 5 秒过 1 分钟，调时只改变光照和天气'],['B','开关环境音'],['Q','切换接触阴影，低性能设备可关闭'],['U  /  H','全屏或隐藏界面'],['R  /  ?','返回聚清园或查看帮助']]
  rows.splice(9,0,['格物楼 · 一楼钢琴','机位 200。靠近按 E 弹琴，Z、Q、I 对应 C3、中央 C、C5。按住空格延音，Esc 离开。'])
  rows.splice(9,0,['东 403 · 娱乐白板','高三 13 班后黑板右侧。靠近按 E 或点白板，滚轮或双指缩放，可写字、擦除和恢复原板。修改保存在当前浏览器。'])
  rows.splice(9,0,['校园猫 · 201–208','奥翔楼一楼和门口有 3 只，东楼以东有 5 只。靠近按 E 或点提示摸摸它，按 X 换一只。开启环境音可听到呼噜声。'])
  $('keys').innerHTML=rows.map(([a,b])=>'<div class="row"><b>'+a+'</b><span>'+b+'</span></div>').join('')
  const credit=document.createElement('p')
  credit.innerHTML='钢琴采样来自 <a href="https://github.com/Tonejs/audio/tree/master/salamander" target="_blank" rel="noopener">Salamander Grand Piano</a> · Alexander Holm · <a href="https://creativecommons.org/licenses/by/3.0/" target="_blank" rel="noopener">CC BY 3.0</a>。选用九个录音，播放时按半音移调。'
  $('help').append(credit)
  $('tip').innerHTML=touch?'左侧摇杆移动 · 右侧滑动转向':'<span>W A S D</span> 移动　·　拖动环视　·　<span>I</span> 背包'
  let level=document.createElement('div');level.className='glass';level.style.cssText='display:none;gap:6px;top:105px;left:var(--g);padding:6px';$('hud').append(level)
  function change(fl){
    if(!air&&lifts.onboard&&!lifts.riding){reset();mode(true);lifts.go(fl)}
  }
  for(let i=1;i<=6;i++){
    let b=document.createElement('button');b.textContent=i+'F';b.style.cssText='font-size:13px;font-weight:bold;border-radius:50%;width:31px;height:31px;'
    b.onclick=()=>change(i);level.append(b)
  }
  const faceDoor=document.createElement('button')
  faceDoor.textContent='转向厅门'
  faceDoor.style.cssText='font-size:12px;color:#fff;white-space:nowrap;padding:0 9px;background:#1b5c59;border-radius:15px;'
  function lookAtDoor(){mode(true);yaw=p.x>0?pi/2:-pi/2;pitch=.015;reset();lens(1)}
  faceDoor.onclick=lookAtDoor;level.append(faceDoor)
  function canMove(){
    return !air&&!tab&&!lifts.riding&&!lifts.onboard&&!interaction.seat&&!cats.active
  }
  function action(type){
    if(!canMove()||moves.state)return
    interact()
    if(type==='pickup')loot.collect()
    else if(type==='jump')moves.jump()
    else if(!moves.vault(yaw))toast('靠近并面向低处障碍，留出落脚空间')
    else avatar.root.rotation.y=-moves.path.yaw
    updateArea()
  }
  for(const id of ['jump','vault','pickup']){
    const button=$(id)
    button.onpointerdown=e=>{if(e.button===0){e.preventDefault();action(id)}}
    button.onclick=e=>{if(e.detail===0)action(id)}
  }
  function updateArea(){
    const ready=canMove()
    if(ready&&!moves.state)office.checkEntry()
    interaction.refresh(!air&&!lifts.riding&&!lifts.onboard&&!moves.state)
    $('movement').hidden=!ready
    $('hud').toggleAttribute('data-moving',!!moves.state)
    $('vault').classList.toggle('ready',!!(ready&&moves.find(yaw)))
    loot.nearby(ready&&!moves.state)
    let [name,id]=place(p)
    $('name').textContent=air?'校园鸟瞰':name;level.style.display=lifts.onboard&&!air?'flex':'none'
    Array.from(level.children).slice(0,6).forEach((b,i)=>{b.style.background=Math.round(p.y/4.05)===i?'#c37934':'transparent'})
    if(id>=0&&!collected.has(id)){
      collected.add(id);if(active)toast(collected.size===sites.length?'校园足迹已集齐！':'收集足迹 · '+sites[id][0])
      try{localStorage.setItem('juqing-v2',JSON.stringify([...collected]))}catch{}
    }
    $('score').textContent=collected.size+' / '+sites.length
    drawMap($('mini'),p,yaw,collected)
  }
  addEventListener('keydown',e=>{
    if(e.ctrlKey||e.metaKey||e.altKey)return
    let k=e.code
    if(tab==='clock'){dial.key(e);return}
    if(tab==='piano'){piano.key(e);return}
    if(tab==='bag'){
      if(k==='KeyI'||k==='Escape'){e.preventDefault();if(!e.repeat)panel('')}
      return
    }
    if(tab==='radio'||tab==='paper'){office.key(e);return}
    if(tab==='meeting'){meeting.key(e);return}
    if(tab==='desktop'){computer.key(e);return}
    if(tab==='whiteboard')return
    if(tab==='views'&&e.target!==$('findView')&&/^[0-9]$/.test(e.key)){
      e.preventDefault();$('findView').focus();$('findView').value=e.key;filterViews();return
    }
    if(e.target===$('findView')&&tab==='views'){
      if(e.isComposing)return
      if(k==='Escape'){e.preventDefault();panel('')}
      if(k==='Enter'){e.preventDefault();$('visits').querySelector('button:not([hidden])')?.click()}
      return
    }
    if(k.startsWith('Arrow')||k==='Space')e.preventDefault()
    if(e.repeat)return
    if(!tab&&cats.active){
      if(k==='Escape'||k==='KeyE'){e.preventDefault();cats.stop();updateArea();return}
      if(['KeyW','KeyA','KeyS','KeyD','KeyV'].includes(k))cats.stop()
    }
    if(!tab&&k==='Escape'&&interaction.seat){interaction.end();updateArea();return}
    if(k==='Escape'){panel('');$('hud').hidden=false;return}
    if(k==='KeyE'&&lifts.onboard){lookAtDoor();return}
    if(k==='KeyL'){panel('plan');return}if(k==='KeyP'){panel('views');return}if(k==='KeyM'){panel('map');return}if(k==='Slash'){panel('help');return}
    if(tab)return
    keys[k]=true
    if(/^Digit[1-6]$/.test(k))change(+k[5])
    if(k==='KeyI'){panel('bag');return}
    if(k==='Space'){action('jump');return}
    if(k==='KeyZ'){action('vault');return}
    if(k==='KeyF'){action('pickup');return}
    if(k==='KeyE'){e.preventDefault();portal()}
    if(k==='KeyX')interaction.next()
    if(k==='KeyC'){banners(!ribbon.visible);toast(ribbon.visible?'展示毕业长联':'日常外观')}
    if(k==='KeyN'){chessDay(!festival);toast(festival?'修业楼 · 棋艺社开放日':'修业楼 · 日常架空层')}
    if(k==='KeyK'){partitions(!dividers.visible);toast(dividers.visible?'食堂 · 隔板与座号':'食堂 · 开敞长桌')}
    if(k==='KeyJ'){
      if(interaction.seat?.kind==='礼堂座')interaction.end()
      show=!show
      setGymShow(model,show,p)
      toast(show?'体育馆 · 青春旋律艺术节':'体育馆 · 校景大屏')
    }
    if(k==='KeyG')aerial(!air)
    if(k==='KeyV')mode(!first)
    if(k==='KeyT')panel('clock')
    if(k==='KeyQ'){softShadows=!softShadows;toast(softShadows?'接触阴影已开启':'接触阴影已关闭')}
    if(k==='KeyU')full()
    if(k==='KeyB')$('sound').click()
    if(k==='KeyH')$('hud').hidden=!$('hud').hidden
    if(k==='KeyR')travel(0)
    if(['KeyA','KeyD','KeyS','KeyW'].includes(k))interact()
  })
  addEventListener('keyup',e=>keys[e.code]=false)
  addEventListener('blur',reset)
  function orbit(dx,dy){
    if(cats.active&&(Math.abs(dx)+Math.abs(dy)>.001))cats.stop()
    if(air){orbitAngle+=dx;elevation=clamp(elevation+dy,.25,1.54);return}
    yaw+=dx;pitch=clamp(pitch+dy,-1.17,1.24)
  }
  cn.oncontextmenu=e=>e.preventDefault()
  cn.onpointerdown=e=>{
    if(tab||document.pointerLockElement)return
    cn.setPointerCapture(e.pointerId)
    look={x:e.clientX,y:e.clientY,dist:0,id:e.pointerId}
    interact()
  }
  cn.onpointermove=e=>{
    if(look&&look.id===e.pointerId&&!document.pointerLockElement){
      let x=e.clientX-look.x,y=e.clientY-look.y
      look.x=e.clientX;look.y=e.clientY;look.dist+=Math.abs(x)+Math.abs(y)
      orbit(x*.005,y*.004)
    }
  }
  cn.onpointerup=e=>{
    if(!look||look.id!==e.pointerId)return
    if(e.button===0&&look.dist<(e.pointerType==='mouse'?4:12)&&canMove()&&!moves.state&&whiteboard.tap(e,cam)){
      look=null;return
    }
    if(e.pointerType==='mouse'&&look.dist<4&&e.button===0&&cn.requestPointerLock){
      try{cn.requestPointerLock()?.catch(()=>toast('按住鼠标拖动环视'))}catch{}
    }
    look=null
  }
  document.addEventListener('mousemove',e=>{if(document.pointerLockElement&&!tab)orbit(e.movementX*.0024,e.movementY*.0023)})
  document.addEventListener('pointerlockchange',()=>{reset();if(document.pointerLockElement)toast('按 Esc 释放鼠标')})
  cn.onwheel=e=>{if(air){radius=clamp(radius*Math.exp(e.deltaY*.0011),54,350);return}if(first){lens(clamp(cam.zoom*Math.exp(-e.deltaY*.0012),1,4));return}zoom=clamp(zoom+e.deltaY*.004,1.7,6.4)}
  $('pad').onpointerdown=e=>{$('pad').setPointerCapture(e.pointerId);joystick=e.pointerId;interact()}
  $('pad').onpointermove=e=>{
    if(joystick!==e.pointerId)return
    let r=$('pad').getBoundingClientRect(),x=e.clientX-r.left-r.width/2,y=e.clientY-r.top-r.height/2,k=Math.max(30,Math.hypot(x,y))
    stick=[x/k,-y/k];$('knob').style.transform='translate('+30*x/k+'px,'+30*y/k+'px)'
  }
  $('pad').onpointerup=$('pad').onpointercancel=()=>{joystick=null;stick=[0,0];$('knob').style.transform=''}
  $('run').onpointerdown=e=>{$('run').setPointerCapture(e.pointerId);keys.ShiftLeft=true}
  $('run').onpointerup=$('run').onpointercancel=()=>keys.ShiftLeft=false
  const key=k=>keys[k]?1:0
  const culling=campusCulling(model)
  const planar=planeReflections(renderer,scene,model,sky,avatar,culling,lightField.planar,touch,students.pool)
  let areaTime=0,stepTime=0,frames=0
  const party=campusParty({T,scene,makeAvatar,lightField,p,avatar,travel,mv,interaction,
    blocked:()=>!!(tab||air||lifts.riding||lifts.onboard||cats.active||moves.state),
    view:()=>{mode(false);pitch=-.085;if(innerWidth<innerHeight)zoom=5.9;distance=zoom}})
  function frame(now){
    // Leave frame time for drawing on mobile while keeping party updates live.
    if(tab==='whiteboard'&&now-last<125){requestAnimationFrame(frame);return}
    let dt=Math.max(.0001,Math.min(.08,(now-last)/1000));last=now;t+=dt
    w.gardenReaders(p)
    clock.tick(now,tab==='clock'||!$('cover').hidden)
    const night=clock.night>.59
    crowd.index(show,tab==='clock'?0:dt)
    if(cats.active&&Math.hypot(...stick)>.04)cats.stop()
    cats.step(dt,cam)
    if(!tab){
      if(!moves.state)lifts.update(dt)
      if(moves.state!=='vault'){doors.update(dt);school.update(dt)}
    }
    if(air&&!tab){
      const dx=key('KeyD')-key('KeyA')+stick[0],dz=key('KeyW')-key('KeyS')+stick[1]
      focus.x=clamp(focus.x+dt*radius*.38*(dx*cos(orbitAngle)+dz*sin(orbitAngle)),-139,160)
      focus.z=clamp(focus.z+dt*radius*.38*(dx*sin(orbitAngle)-dz*cos(orbitAngle)),-185,116)
      orbit((key('ArrowRight')-key('ArrowLeft'))*dt*1.35,(key('ArrowDown')-key('ArrowUp'))*dt)
    }
    if(!tab&&!lifts.riding&&!air){
      orbit((key('ArrowRight')-key('ArrowLeft'))*dt*2.02,(key('ArrowDown')-key('ArrowUp'))*dt*1.52)
      let X=key('KeyD')-key('KeyA')+stick[0],Z=key('KeyW')-key('KeyS')+stick[1]
      const spd=(keys.ShiftLeft||keys.ShiftRight?7.8:3.3)/Math.max(1,Math.hypot(X,Z)),k=1-Math.exp(-dt*(moves.state==='jump'?(X||Z?5.8:1.55):21))
      fx+=((sin(yaw)*Z+cos(yaw)*X)*spd-fx)*k;fz+=((sin(yaw)*X-cos(yaw)*Z)*spd-fz)*k
      const x=p.x,z=p.z,prior=moves.state
      if(!interaction.seat&&!cats.active)moves.move(dt,fx,fz)
      if(prior&&!moves.state){walkingSound.step();stepTime=0}
      let speed=Math.hypot(p.x-x,p.z-z)/dt
      if(speed>.01&&prior!=='vault'){
        if(first&&cam.zoom!==1)lens(cam.zoom+clamp(1-cam.zoom,-dt*5.4,dt*5.4))
        const r=avatar.root.rotation.y,d=Math.atan2(-fx,-fz)-r
        avatar.root.rotation.y+=Math.atan2(sin(d),cos(d))*(1-Math.exp(-dt*19))
        if(!moves.state)stepTime+=speed*dt
        if(stepTime>(speed>4?1.92:1.21)){stepTime=0;walkingSound.step()}
      }
      avatar.update(dt,speed,t,interaction.seat ? .47 : 0,moves.pose)
      if(t-areaTime>.08||!frames){updateArea();areaTime=t}
    }
    if(lifts.riding&&t-areaTime>.09){updateArea();areaTime=t}
    avatar.root.position.copy(p)
    shadow.position.set(p.x,moves.floor+.037,p.z)
    shadow.material.opacity=.68/(1+Math.max(0,p.y-moves.floor)*1.7)
    cam.position.copy(p);cam.position.y+=interaction.seat?1.18:first?1.573:1.57
    cam.position.y-=moves.pose.dip
    if(first&&!air&&!cats.focus&&p.y<.15&&cam.zoom!==1)cam.position.y-=.942*clamp((.94-Math.hypot(p.x-92.35,p.z-25.18))/.8,0,1)
    // Standing at the low parapet, lean forward for a view of the pool.
    // Fade the offset on approach and when turning back toward the corridor.
    if(first&&!air&&p.y>3.96&&pitch>.25&&Math.abs(p.x)>32.9&&Math.abs(p.x)<33.68&&Math.abs(p.z)<6.8){
      const s=Math.sign(p.x)
      const lean=clamp((pitch-.25)*3.75,0,1)*clamp((33.65-Math.abs(p.x))*1.85,0,1)
        *clamp((-s*sin(yaw)-.8)*6,0,1)*clamp((6.8-Math.abs(p.z))*.87,0,1)
      cam.position.x-=s*.47*lean
      cam.position.y+=.105*lean
    }
    // Guide the head over the locker top only while looking straight down at a well.
    // Feet remain on the walkway. Keep all other collision and camera limits unchanged.
    if(first&&!air&&p.y>3.96&&pitch>.24&&Math.abs(p.x)>32&&Math.abs(p.x)<35.3){
      const V=38-Math.abs(p.x)
      for(const bay of bays){
        const {base,q}=bay,t=bayT(bay,p.z-3), edge=(V-base)*q, fwd=Math.sign(p.x)*q*sin(yaw)
        const lean=clamp((pitch-.24)*1.8,0,1)*clamp((3.99-edge)*1.44,0,1)*clamp((fwd-.57)*3.4,0,1)*clamp(Math.min(t-3.2,8.10-t)*1.76,0,1)
        if(lean>0&&edge>=2.9){
          cam.position.x+=Math.sign(p.x)*q*1.022*lean
          cam.position.y+=.183*lean
        }
      }
    }
    cam.rotation.set(-pitch,-yaw,0,'YXZ')
    if(!first){
      vec.set(-sin(yaw)*cos(pitch),sin(pitch)+.184,cos(yaw)*cos(pitch)).normalize()
      let d=mv.limit(cam.position.x,cam.position.y,cam.position.z,vec,zoom)
      distance=Math.min(d,distance+dt*8)
      if(distance>.69)cam.position.addScaledVector(vec,distance)
    }
    shadow.visible=avatar.root.visible=!first&&distance>.69
    if(air){
      shadow.visible=avatar.root.visible=true
      cam.position.set(-radius*sin(orbitAngle)*cos(elevation),Math.max(29,radius*sin(elevation)),radius*cos(orbitAngle)*cos(elevation)).add(focus)
      cam.lookAt(focus)
    }
    const ordinaryZoom=cam.zoom
    const petBlend=cats.frame(cam,first&&!air&&!tab)
    if(petBlend!=null){
      avatar.root.visible=shadow.visible=false
      lens(ordinaryZoom+((cam.aspect<.7?1.23:1.42)-ordinaryZoom)*petBlend)
    }
    if(tab==='piano'){
      avatar.root.visible=shadow.visible=false
      piano.frame(cam)
    }
    party.step(dt,t,now)
    sky.position.copy(cam.position)
    if(Math.hypot(p.x-sun.target.position.x,p.z-sun.target.position.z)>45){
      sun.position.x+=p.x-sun.target.position.x;sun.position.z+=p.z-sun.target.position.z
      sun.target.position.set(p.x,0,p.z);renderer.shadowMap.needsUpdate=true
    }
    const bulletin=Math.floor(t/5)%4
    w.materials['校园视窗'].map.offset.set((bulletin%2)*.5,(bulletin>>1)*.5)
    localLight.position.copy(cam.position);localLight.position.y+=.46
    tickGymShow(model,cam,t,renderer)
    students.tick(dt,cam,night,show)
    water.tick(dt);shop.tick(dt)
    interaction.marker(cam)
    loot.markers(cam)
    office.tick(dt,cam,!air&&!tab,interaction.seat||moves.state)
    fish(t,cam,night)
    lightField(clock.night,clock.rain,clock.dusk,t,clock.minute)
    skyRain(dt,cam,clock.rain>.12,clock.night)
    cam.updateMatrixWorld()
    foliage.update(cam,renderer.shadowMap.needsUpdate)
    planar.update(cam)
    if(!renderer.shadowMap.needsUpdate)culling.clip(cam)
    compose(scene,cam,softShadows)
    if(petBlend!=null)lens(ordinaryZoom)
    culling.reset()
    frames++
    if(texturesReady&&!$('cover').hidden)$('cover').hidden=true
    requestAnimationFrame(frame)
  }
  if(location.hash==='#test')window.dev={planar,sky,foliage,crowd,moves,loot,action,cats,lightField,water,shop,students,doors,school,interaction,computer,avatar,compose,localLight,T,bays,goRoom,showFloor,roomPoint,approach,p,w,mv,lifts,scene,cam,travel,visit,views,lens,portal,gym,renderer,change,place,model,mode,clock,face:(a,b=.012)=>{yaw=a;pitch=b;distance=zoom;avatar.root.rotation.y=-a},pos:(x,y,z)=>{moves.cancel();interaction.end();p.set(x,y,z);reset();updateArea()},hide:()=>$('hud').hidden=true}
  const goToView=()=>{
    if(location.hash==='#board=E403'||(!location.hash&&location.pathname.endsWith(encodeURIComponent('·东403娱乐白板.html'))))return visit(whiteboardView)
    if(!location.hash&&location.pathname.endsWith(encodeURIComponent('·校友廊与看台后梯.html'))){
      const gate=views.findIndex(v=>v[0]==='校友廊 · 田径场闸门')
      if(gate>=0)return visit(gate)
    }
    if(!location.hash&&location.pathname.endsWith(encodeURIComponent('·小卖部与露天餐区.html'))){
      const store=views.findIndex(v=>v[0]==='食堂 · 小卖部正面')
      if(store>=0)return visit(store)
    }
    if(!location.hash&&location.pathname.endsWith(encodeURIComponent('·食堂与文艺小广场.html'))){
      const square=views.findIndex(v=>v[0]==='文艺小广场 · 音乐角')
      if(square>=0)return visit(square)
    }
    if(!location.hash&&location.pathname.endsWith(encodeURIComponent('·青春旋律艺术节.html'))){
      const stage=views.findIndex(v=>v[0]==='礼堂 · 青春旋律艺术节')
      if(stage>=0)return visit(stage)
    }
    if(location.hash==='#office=E5')return travel(14)
    const room=location.hash.match(/^#room=([EW])([2-6])0([1-5])$/)
    if(room)return goRoom(room[1]==='E'?1:-1,Number(room[3])-1,Number(room[2]))
    const id=Number(location.hash.match(/^#p=([0-9]+)$/)?.[1])
    if(id>=1&&id<=views.length)visit(id-1)
  }
  goToView();addEventListener('hashchange',goToView)
  frame(performance.now())
}
function audio(birds){
  let ac,on=false
  const button=$('sound')
  const update=()=>button.innerHTML='<svg viewBox="0 0 24 24"><path d="M3 9h4l5-4v14l-5-4H3z"/><path d="'+(on?'M16 8q4 4 0 8m3-11q7 7 0 14':'M16 10l5 5m0-5l-5 5')+'"/></svg>'
  function tone(a,b,length,volume){
    if(!on||document.hidden)return
    const t=ac.currentTime,s=ac.createOscillator(),g=ac.createGain()
    s.frequency.value=a;s.frequency.exponentialRampToValueAtTime(b,t+length)
    g.gain.value=.00001;g.gain.linearRampToValueAtTime(volume,t+.013);g.gain.exponentialRampToValueAtTime(.00001,t+length)
    s.connect(g);g.connect(ac.destination);s.start(t);s.stop(t+length)
  }
  button.onclick=()=>{ac??=new AudioContext();ac.resume();on=!on;update();tone(1140,1710,.25,.022)}
  setInterval(()=>{if(on&&birds()&&Math.random()>.25){tone(1840,2750,.19,.015);setTimeout(()=>tone(2490,1720,.27,.011),138)}},4100)
  function purr(){
    if(!on||document.hidden)return
    ac.resume()
    const t=ac.currentTime,off=t+2.43,g=ac.createGain(),s=ac.createOscillator()
    const hum=ac.createOscillator(),depth=ac.createGain(),filter=ac.createBiquadFilter()
    s.type='triangle';s.frequency.setValueAtTime(91,t);s.frequency.linearRampToValueAtTime(76,off)
    hum.frequency.setValueAtTime(24,t);hum.frequency.linearRampToValueAtTime(27,off)
    depth.gain.value=.033;g.gain.value=.046
    hum.connect(depth).connect(g.gain);s.connect(g)
    filter.type='lowpass';filter.frequency.value=385
    const fade=ac.createGain()
    fade.gain.setValueAtTime(0,t);fade.gain.linearRampToValueAtTime(1,t+.44)
    fade.gain.linearRampToValueAtTime(.55,t+1.2);fade.gain.linearRampToValueAtTime(1,t+1.62);fade.gain.linearRampToValueAtTime(0,off)
    g.connect(filter).connect(fade).connect(ac.destination)
    for(const wave of [s,hum]){wave.start(t);wave.stop(off)}
  }
  update();return {step:()=>tone(128+Math.random()*25,48,.134,.08),purr}
}
try{start()}catch(e){$('status').textContent='校园加载失败，请使用已启用 WebGL 2 的浏览器。'+e.message;console.error(e)}
