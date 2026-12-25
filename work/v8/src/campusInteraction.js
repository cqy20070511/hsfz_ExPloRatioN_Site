import {MeshBasicMaterial,SRGBColorSpace,Texture,Vector3} from 'three'
import {rise,roomAt} from './plan.js'
import {desktops} from './desktopAssets.js'

// This single display is independent of the repeated classroom meshes. Reuse
// the dialog image for its texture instead of uploading four full-size maps.
export function classroomComputer(model,p,$,panel){
  const mesh=model.getObjectByName('东503 · 一体机屏幕')
  const point=mesh.getWorldPosition(new Vector3()),standby=mesh.material
  const dialog=$('desktop503'),screen=$('screen503'),home=$('home503')
  const icons=[...dialog.querySelectorAll('.app503')]
  const texture=new Texture(screen)
  texture.colorSpace=SRGBColorSpace
  const lit=new MeshBasicMaterial({map:texture,toneMapped:false})
  let page=-1
  screen.onload=()=>{
    if(!dialog.open)return
    texture.needsUpdate=true
    mesh.material=lit
  }
  function select(index){
    if(index===page)return
    page=index
    screen.alt=index===0?'Windows 桌面':icons[index-1].getAttribute('aria-label')
    screen.src=desktops[index]
    for(const icon of icons)icon.hidden=index!==0
    home.hidden=index===0
    if(dialog.open)screen.focus({preventScroll:true})
  }
  function powerOff(){panel('')}
  function back(){if(page>0)select(0);else powerOff()}
  icons.forEach((icon,i)=>icon.onclick=()=>select(i+1))
  home.onclick=()=>select(0)
  $('power503').onclick=powerOff
  dialog.oncancel=e=>{e.preventDefault();back()}
  return {
    point,get page(){return page},
    nearby(){
      return Math.abs(p.y-(4*4.05+rise))<.32&&Math.hypot(p.x-point.x,p.z-point.z)<=2.5&&roomAt(p.x,p.z)===2
    },
    open(){panel('desktop')},
    show(){select(0);dialog.showModal()},
    close(){dialog.close();mesh.material=standby;page=-1},
    key(e){
      if(e.code==='Escape'||e.code==='Backspace'){e.preventDefault();if(!e.repeat)back()}
      else if(/^Digit[123]$/.test(e.code))select(+e.code[5])
    }
  }
}


export function campusInteraction({w,p,water,shop,mv,students,doors,school,computer,meeting,whiteboard,office,gym,piano,cats,$,toast,face,getYaw,reset}){
  const pin=$('focusPin'),actions=$('actions'),enter=$('enter'),cycle=$('cycle')
  const direction=new Vector3(),projected=new Vector3()
  // Seated activities keep their seats independently of the sky clock.
  const key=(x,z)=>Math.floor(x/4)*1000+Math.floor(z/4),bins=new Map()
  for(const s of w.seats){
    const id=key(s.x,s.z)
    if(!bins.has(id))bins.set(id,[])
    bins.get(id).push(s)
  }
  function nearbySeats(x,z,visit){
    const center=key(x,z)
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
      const list=bins.get(center+i*1000+j)
      if(list)for(const s of list)visit(s)
    }
  }
  const taken=new Set()
  for(const a of students.actors){
    if(a.to>=0||a.stage||a.ball||a.act==='idle')continue
    nearbySeats(a.x,a.z,s=>{
      if(Math.abs(a.y-s.y)<.16&&(a.x-s.x)**2+(a.z-s.z)**2<.09)taken.add(s)
    })
  }
  let current=null,pinned=null,seat=null,origin=null,enabled=true
  function options(){
    const yaw=getYaw(),out=[]
    function add(type,object,point,text,bonus=0){
      const dx=point.x-p.x,dz=point.z-p.z,d=Math.hypot(dx,dz)
      const alignment=(dx*Math.sin(yaw)-dz*Math.cos(yaw))/Math.max(.001,d)
      if(type==='seat'){
        if(d>2.25||d>1.18&&alignment<.05)return
        // Test the line above desk height so seats across a wall stay inaccessible.
        direction.set(dx,0,dz).normalize()
        if(mv.limit(p.x,p.y+1.61,p.z,direction,d)<d-.045)return
      }
      out.push({type,object,point,text,score:d-alignment*1.19-bonus})
    }
    const balcony=doors.nearby(),door=school.nearby(),entry=gym()
    const tap=water.nearby()
    if(tap)add('water',tap,tap.point,tap.text,3)
    shop.targets(add)
    cats.targets(add)
    office.targets(add)
    if(meeting.nearby())add('computer',meeting,meeting.point,meeting.text,5)
    if(computer.nearby())add('computer',computer,computer.point,'开启一体机',4)
    if(whiteboard.nearby(yaw))add('whiteboard',whiteboard,whiteboard.point,'娱乐白板',4.5)
    if(piano.nearby())add('piano',piano,piano.point,'弹钢琴',4)
    if(balcony)add('balcony',balcony,{...balcony,y:balcony.Y+1.12},balcony.goal?'关阳台门':'开阳台门',3)
    if(door)add('door',door,{x:door.x,y:door.y+1.17,z:door.z},(door.goal?'关':'开')+(door.front?'前门':'后门'),1)
    if(entry)out.push({type:'gym',object:entry,text:entry===1?'前往四楼礼堂':'返回入口广场',score:-4})
    nearbySeats(p.x,p.z,s=>{
      if((w.festivalSeat?.(s)??taken.has(s))||Math.abs(s.y-p.y-.48)>.39||Math.abs(s.x-p.x)>2.25||Math.abs(s.z-p.z)>2.25)return
      add('seat',s,{x:s.x,y:s.y+.12,z:s.z},'坐下 · '+s.kind)
    })
    return out.sort((a,b)=>a.score-b.score)
  }
  function refresh(on=enabled,next=false){
    enabled=on
    if(!on||cats.active){
      actions.hidden=enter.hidden=cycle.hidden=pin.hidden=true
      current=pinned=null
      return
    }
    const items=seat?[shop.seatItem(seat),{type:'stand',object:seat,text:'起身'}].filter(Boolean):options()
    const prev=items.findIndex(i=>i.object===(next?current?.object:pinned))
    current=items[next&&items.length?(prev+1)%items.length:Math.max(0,prev)]
    if(next||prev<0)pinned=next?current?.object:null
    actions.hidden=enter.hidden=!current
    cycle.hidden=items.length<2
    if(current){
      $('tip').style.opacity=0
      if(enter.dataset.text!==current.text){
        enter.dataset.text=current.text
        enter.innerHTML='<kbd>E</kbd>'+current.text
      }
    }
  }
  function end(){
    cats.end()
    water.clear();shop.clear()
    if(seat){p.copy(origin);origin=seat=null;reset()}
    current=pinned=null
    actions.hidden=pin.hidden=enter.hidden=true
  }
  function use(){
    if(!enabled)return true
    if(seat&&current?.type==='shop'){shop.use(current.object);refresh();return true}
    if(seat){end();refresh();return true}
    // Resolve again on input in case the target moved out of range.
    const item=options().find(i=>i.object===current?.object)
    if(!item){refresh();return true}
    const d=item.object
    if(item.type==='cat'){reset();cats.pet(d);refresh();return true}
    if(item.type==='office'){office.use(d);refresh();return true}
    if(item.type==='water')water.use(d)
    if(item.type==='shop')shop.use(d)
    if(item.type==='gym')return false
    if(item.type==='computer'||item.type==='piano'||item.type==='whiteboard'){d.open();return true}
    if(item.type==='door'&&!school.toggle(d))toast('门口有遮挡，请退后一步')
    if(item.type==='balcony')doors.toggle(d)
    if(item.type==='seat'){
      // Changing posture replaces the action list. A cycled stool must
      // not keep the stand-up option selected ahead of a paid snack.
      origin=p.clone();seat=d;pinned=null;reset()
      p.set(d.x,d.y-.47,d.z)
      face(d.yaw,d.kind==='礼堂座'?-.04:.09)
    }
    refresh()
    return true
  }
  function marker(cam){
    const point=current?.type==='whiteboard'?whiteboard.pin:current?.point
    if(!point||!enabled){pin.hidden=true;return}
    projected.copy(point).project(cam)
    pin.hidden=Math.abs(projected.x)>1||Math.abs(projected.y)>1||Math.abs(projected.z)>1
    if(!pin.hidden){
      pin.dataset.cat=String(current.type==='cat')
      pin.style.transform='translate('+((projected.x+1)*innerWidth/2-6)+'px,'+((1-projected.y)*innerHeight/2-6)+'px)'
    }
  }
  cycle.onclick=()=>refresh(enabled,true)
  return {refresh,use,end,marker,next:cycle.onclick,get seat(){return seat||piano.seat},get current(){return current}}
}
