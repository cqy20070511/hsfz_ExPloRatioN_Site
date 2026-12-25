// The game still runs as a self-contained file. Only a hosted page joins a room.
export function campusParty({T,scene,makeAvatar,lightField,p,avatar,travel,mv,interaction,view,blocked}){
 const online=location.protocol==='https:'||location.protocol==='http:'
 const liveURL='https://juqing-campus.elite-metal.workers.dev/'
 const el=document.createElement('section')
 el.id='party';el.className='glass';el.setAttribute('aria-label','校园同游')
 el.innerHTML=`<button id="partyToggle" aria-expanded="false"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="9" cy="7" r="3.3"/><path d="M2 20v-2a7 6 0 0 1 14 0v2M16 4a3 3 0 0 1 0 6m2 3q4 1 4 6"/></svg><span>同游连接中</span><i></i></button>
 <div id="partyDrawer" hidden>
  <header></header>
  <nav><button id="partyWave">招手</button><button id="partyHi">打招呼</button><button id="partyAsk">约去天文台</button></nav>
  <button id="partyCopy">复制同游链接</button>
  <footer><button id="partyNew">新建小队</button><button id="partyPublic">回公共校园</button><button id="partyLeave">退出同游</button></footer>
 </div>
 <output aria-live="polite"></output>
 <aside hidden><span></span><button id="partyYes">一起去</button><button id="partyNo">暂不</button></aside>`
 document.getElementById('hud').append(el)
 const get=s=>el.querySelector(s),toggle=get('#partyToggle'),drawer=get('#partyDrawer'),panel=get('aside'),notice=get('output')
 if(window.campusSessionEnabled===false){
  get('#partyToggle span').textContent='单人漫游'
  let timeout
  toggle.onclick=()=>{
   notice.textContent='当前网址未启用联机，可继续单人漫游'
   clearTimeout(timeout);timeout=setTimeout(()=>notice.textContent='',3200)
  }
  return {step(){}}
 }
 if(!online){
  get('#partyToggle span').textContent='打开在线同游'
  toggle.onclick=()=>window.open(liveURL,'_blank','noopener,noreferrer')
  return {step(){}}
 }
 const name=id=>'同学 '+String(id).padStart(2,'0')
 const peers=new Map()
 const readRoom=()=>{const value=new URL(location.href).searchParams.get('team');return /^[a-f0-9]{24}$/.test(value||'')?value:'campus'}
 let room=readRoom(),session='',me=0,ready=false,enabled=true,first=true,full=false,closed=false
 let invite=null,myWave=0,noteTimer,inviteTimer,epoch=0,timer,busy=false,failures=0,activeUntil=0,queued=null
 let lastSent='',lastPoll=0
 const drawerOpen=open=>{drawer.hidden=!open;toggle.setAttribute('aria-expanded',String(open))}
 toggle.onclick=()=>drawerOpen(drawer.hidden)
 document.addEventListener('pointerdown',e=>{if(!el.contains(e.target))drawerOpen(false)})
 document.addEventListener('keydown',e=>{if(e.key==='Escape')drawerOpen(false)})
 function hint(s,ms=3300){
  clearTimeout(noteTimer);notice.textContent=s
  noteTimer=setTimeout(()=>notice.textContent='',ms)
 }
 function update(){
  el.toggleAttribute('data-live',ready)
  const label=room==='campus'?'同游':'小队'
  const status=!enabled?'加入同游':full?'房间已满':failures?'同游重连中':'同游连接中'
  get('#partyToggle span').textContent=ready?label+' · '+(peers.size+1)+'/8':status
  get('header').textContent=ready?(room==='campus'?'公共校园':'邀请小队')+'　我 · '+name(me):full?'可新建小队，发链接邀请同学':enabled?'连接期间可以单人漫游':'单人漫游中'
  get('nav').hidden=!ready
  get('#partyCopy').hidden=!ready
  get('#partyPublic').hidden=room==='campus'
  get('#partyLeave').textContent=enabled?'退出同游':'加入同游'
 }
 const clearInvite=()=>{invite=null;panel.hidden=true;clearTimeout(inviteTimer)}
 const slot=()=>[-.82,.82,-2.12,2.12,-3.4,3.4,-4.6,4.6][me-1]
 function meet(){
  if(blocked())return hint('请先退出菜单、俯瞰或电梯')
  travel(26);p.x=slot()*.73;p.z=-44.12;mv.step(0,0);view()
  activeUntil=performance.now()+1800
 }
 function inviteFrom(id,at,left){
  clearInvite();invite={id,at};panel.hidden=false
  get('aside span').textContent=name(id)+' 邀你去天文台'
  inviteTimer=setTimeout(clearInvite,left)
 }
 function tag(r,message=''){
  const g=r.ctx
  g.clearRect(0,0,384,100);g.fillStyle=message?'#ffe5a9':'#11474fed'
  g.beginPath();g.roundRect(12,10,360,80,40);g.fill()
  g.fillStyle=message?'#103c42':'#f3fffe';g.textAlign='center';g.textBaseline='middle'
  g.font='bold 40px Microsoft YaHei, sans-serif'
  g.fillText(message||name(r.id),192,52,335)
  r.tex.needsUpdate=true
 }
 function make(id){
  const a=makeAvatar(lightField)
  a.root.name='同游 · '+name(id);a.root.visible=false
  a.root.traverse(o=>{o.castShadow=false;o.receiveShadow=true})
  scene.add(a.root)
  const c=document.createElement('canvas');c.width=384;c.height=100
  const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace
  const label=new T.Sprite(new T.SpriteMaterial({map:tex,depthWrite:false,toneMapped:false}))
  label.position.y=2.04;label.scale.set(1.27,.331,1);a.root.add(label)
  const r={id,a,ctx:c.getContext('2d'),label,tex,point:new T.Vector3(),angle:0,seat:0,wave:0,until:0,active:false}
  peers.set(id,r);tag(r);return r
 }
 function remove(id){
  const r=peers.get(id)
  if(!r)return
  scene.remove(r.a.root)
  const mats=new Set()
  r.a.root.traverse(o=>{if(o.isMesh)o.geometry.dispose();if(o.material)mats.add(o.material)})
  for(const mat of mats)mat.dispose()
  r.tex.dispose();peers.delete(id)
  if(invite?.id===id)clearInvite()
 }
 function receive(id,pose){
  const r=peers.get(id)||make(id)
  r.point.fromArray(pose);r.angle=pose[3];r.seat=pose[4]
  if(!r.active||r.point.distanceTo(r.a.root.position)>3||r.seat!==r.lastSeat){
   r.a.root.position.copy(r.point);r.a.root.rotation.y=r.angle
  }
  r.lastSeat=r.seat;r.active=true
 }

 function snapshot(data,action){
  const now=performance.now(),joining=action==='join',self=data.players.find(x=>x.id===data.id)
  if(joining){
   me=data.id;session=data.session
   if(first&&Math.abs(p.z-19)<.01&&Math.abs(p.x)<.01){p.x=slot();mv.step(0,0)}
   first=false
  }
  for(const [id,r] of peers){
   if(!data.players.some(v=>v.id===id&&v.entered===r.entered)){remove(id);hint(name(id)+' 离开了')}
  }
  for(const v of data.players){
   if(v.id===me)continue
   const fresh=!peers.has(v.id)
   if(fresh&&!joining)hint(name(v.id)+' 加入同游')
   const r=peers.get(v.id)||make(v.id)
   if(!fresh&&r.point.distanceToSquared(new T.Vector3().fromArray(v.pose))>.00001)activeUntil=now+1250
   receive(v.id,v.pose)
   r.entered=v.entered
   for(const k of ['wave','hello','invitation','accepted']){
    const at=v[k]
    if(!at||at<self.entered||at<=(r[k+'Time']||0))continue
    r[k+'Time']=at
    const age=Math.max(0,data.now-at)
    if(k==='invitation'&&age<20000&&self.accepted<at)inviteFrom(v.id,at,20000-age)
    if(k==='accepted'&&v.host===me&&age<5500)hint(name(v.id)+' 已接受邀请')
    if((k==='wave'||k==='hello')&&age<3300){
     if(k==='wave')r.wave=now+2100-age
     r.until=now+3400;tag(r,k==='wave'?'嗨，你好！':'一起逛校园吧！')
     hint(name(v.id)+(k==='wave'?' 向你招手':' 说「一起逛校园吧！」'))
    }
   }
  }
  if(action==='accept')clearInvite()
  if(!data.ok)hint(action==='accept'?'邀请已失效':'稍等一下再试')
  else if(action==='wave'){myWave=now+2100;hint('你向同学招了招手')}
  else if(action==='hello')hint('你说了「一起逛校园吧！」')
  else if(action==='invite'){meet();hint('已发出邀请，等待同学回应',4700)}
  else if(action==='accept')meet()
  ready=true;full=false;failures=0;update()
 }
 function pose(){
  const a=avatar.root.rotation.y
  return [p.x,p.y,p.z,Math.atan2(Math.sin(a),Math.cos(a)),interaction.seat?1:0].map(x=>Math.round(x*1000)/1000)
 }
 function post(body,leaving=false){
  return fetch('/api/campus',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),
   cache:'no-store',keepalive:leaving,signal:typeof AbortSignal?.timeout==='function'?AbortSignal.timeout(8500):undefined})
 }
 function clear(){
  session='';me=0;ready=false;queued=null;myWave=0;clearInvite()
  for(const id of peers.keys())remove(id)
 }
 function leave(){
  ++epoch;clearTimeout(timer);busy=false;full=false;failures=0
  if(session)post({room,id:me,session,action:'leave'},true).catch(()=>{})
  clear();notice.textContent='';update()
 }
 function setRoom(next){
  leave();enabled=true;room=next
  const u=new URL(location.href)
  if(room==='campus')u.searchParams.delete('team')
  else u.searchParams.set('team',room)
  history.replaceState(null,'',u)
  update();poll()
 }
 function schedule(ms){
  clearTimeout(timer)
  if(enabled&&!closed&&!busy)timer=setTimeout(poll,ms)
 }
 async function poll(){
  if(!enabled||closed||busy)return
  busy=true;clearTimeout(timer)
  const gen=epoch,team=room,begin=performance.now()
  lastPoll=begin
  const job=!session?{action:'join'}:queued||{action:'sync'}
  queued=null
  const current=pose()
  let delay=500
  try{
   const res=await post({room:team,id:me,session,pose:current,...job})
   const data=await res.json()
   if(gen!==epoch){
    if(data.session)post({room:team,id:data.id,session:data.session,action:'leave'},true).catch(()=>{})
    return
   }
   if(res.status===409){full=true;delay=5800;update();return}
   if(res.status===401){clear();delay=250;update();return}
   if(!res.ok||!Array.isArray(data.players))throw Error('sync')
   snapshot(data,job.action)
   lastSent=current.join(',')
   const interval=document.hidden?4000:performance.now()<activeUntil?190:peers.size?480:1300
   delay=Math.max(50,interval-(performance.now()-begin))
  }catch{
   if(gen!==epoch)return
   failures++;ready=false;update()
   if(failures===1)hint('同游暂时断开，可以继续单人漫游')
   if(failures>=3){for(const id of peers.keys())remove(id);clearInvite()}
   delay=Math.min(12000,800*2**Math.min(4,failures))
  }finally{
   if(gen===epoch){busy=false;schedule(queued?0:delay)}
  }
 }
 function act(action){
  if(!ready)return
  if(blocked())return hint('请先退出菜单、俯瞰或电梯')
  if(action==='accept'&&!invite)return
  queued=action==='accept'?{action,host:invite.id,at:invite.at}:{action}
  schedule(0)
 }
 get('#partyWave').onclick=()=>act('wave')
 get('#partyHi').onclick=()=>act('hello')
 get('#partyAsk').onclick=()=>act('invite')
 get('#partyNo').onclick=clearInvite
 get('#partyYes').onclick=()=>act('accept')
 get('#partyLeave').onclick=()=>{
  enabled=!enabled;leave()
  if(enabled)poll()
  else drawerOpen(false)
 }
 get('#partyPublic').onclick=()=>setRoom('campus')
 get('#partyNew').onclick=()=>{
  setRoom(Array.from(crypto.getRandomValues(new Uint8Array(12)),n=>n.toString(16).padStart(2,'0')).join(''))
  hint('已切换到新小队，复制链接邀请同学',5000)
 }
 get('#partyCopy').onclick=async()=>{
  const url=location.origin+'/' + (room==='campus'?'':'?team='+room)
  try{await navigator.clipboard.writeText(url);hint('已复制链接，发给同学即可同游')}
  catch{window.prompt('复制链接，邀请同学一起逛校园',url)}
 }
 function publish(now){
  if(!ready||document.hidden||busy||now-lastPoll<185)return
  if(pose().join(',')!==lastSent){
   activeUntil=now+1400
   poll()
  }
 }
 function wave(a,ms){
  if(ms<=0)return
  const upper=a.root.getObjectByName('Arm.R'),fore=a.root.getObjectByName('Forearm.R')
  if(!upper||!fore)return
  const blend=Math.min(1,ms/245,(2100-ms)/245)
  upper.rotation.z+=(-2.15-upper.rotation.z)*blend
  upper.rotation.x+=(.27-upper.rotation.x)*blend
  fore.rotation.z+=(-.83+.52*Math.sin(ms*.014)-fore.rotation.z)*blend
  fore.rotation.x+=(.28-fore.rotation.x)*blend
 }
 function step(dt,t,now){
  publish(now)
  if(!blocked())wave(avatar,myWave-now)
  for(const r of peers.values()){
   if(!r.active)continue
   const obj=r.a.root,d=r.point.distanceTo(p)
   obj.visible=d<65&&d>.27
   r.label.visible=d<24;r.label.position.y=r.seat?1.58:2.04
   if(r.until&&r.until<now){tag(r);r.until=0}
   const blend=1-Math.exp(-dt*9),speed=Math.min(7.8,obj.position.distanceTo(r.point)*blend/dt)
   obj.position.lerp(r.point,blend)
   const diff=r.angle-obj.rotation.y
   obj.rotation.y+=Math.atan2(Math.sin(diff),Math.cos(diff))*blend
   if(obj.visible){r.a.update(dt,speed<.06?0:speed,t,r.seat?.47:0);wave(r.a,r.wave-now)}
  }
 }

 window.addEventListener('pagehide',()=>{closed=true;leave()})
 window.addEventListener('pageshow',e=>{if(e.persisted){closed=false;schedule(0)}})
 window.addEventListener('online',()=>schedule(0))
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)schedule(0)})
 update();schedule(0)
 return {step}
}
