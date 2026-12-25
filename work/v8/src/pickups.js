import * as T from 'three'

// A loose object only needs a world anchor, a mesh and a name. The optional
// reader is invoked from the bag, never from proximity or the E action list.
const names=['随身笔记本','运动水壶','羽毛球','帆布笔袋','篮球','校徽','数学周练卷']
const icons=[
  'M6 3h13v18H6zM9 3v18M3 7h4m-4 5h4m-4 5h4m5-9h4',
  'M9 3h6v4l2 3v10H7V10l2-3zM9 7h6M7 12h10M7 16h10',
  'M3 4l4-1 4 2 4-1 4 2 2 4-6 8H9L3 4zm4-1 5 15 7-12m-10 12a3 3 0 0 0 6 0',
  'M3 8h17l1 10H3L2 9zM3 11h17m-5 0v4h2v-4',
  'M12 2a10 10 0 1 1 0 20 10 10 0 1 1 0-20M2 12h20M12 2v20M5 5q8 7 0 14M19 5q-8 7 0 14',
  'M12 2l9 4v6q-1 6-9 10-8-4-9-10V6zM7 14l5-7 5 7m-10 2h10',
  'M5 2h9l5 5v15H5zM14 2v5h5M8 11h8M8 15h8M8 18h5'
]
const art=i=>'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+icons[i]+'"/></svg>'
const spots=[
  [0,.76,17.45],[2,-.83,-13.9],[1,6.63,21.87],[5,-7.53,-21.21],
  [3,-.71,44.3],[5,-4.61,99.56],[1,2,104.45],[0,4.65,80.6],
  [2,55.53,12.13],[0,56.7,-34.5],[4,69.87,28.38],[3,88.2,26.09],
  [1,96.49,30.5],[5,107.61,34.16],[0,98.47,-17.25],[3,108.96,-29.69],
  [1,102.7,-69.21],[2,114.5,-58.23],[5,94.04,-44.75],
  [2,-1.53,-44.23],[3,9.56,-43.6],[0,12.24,-46.96,4.05],
  [5,1.13,-43.91,20.25],[4,-72,-30.77],[4,-111.4,96.64],[1,-.7,-106.9],
  [2,16.8,-92.3],[0,-84.6,24.4,2.469],[3,-80.3,41.19,2.229],
  [5,34.55,31.34],[0,-34.47,32.02],[1,32.24,35.53,8.1],
  [3,34.56,3.11,16.34],[2,-34.87,12.2,4.19]
]
function prop(id){
  const g=new T.Group()
  const white=0xfff7e5,gold=0xffba47,navy=0x183649,jade=0x138876
  function add(shape,color,x,y,z){
    const m=new T.Mesh(shape,new T.MeshStandardMaterial({color,roughness:.58}))
    m.receiveShadow=true;m.position.set(x,y,z);g.add(m);return m
  }
  const box=(w,h,d,...a)=>add(new T.BoxGeometry(w,h,d),...a)
  const tube=(r,s,h,c,y)=>add(new T.CylinderGeometry(r,s,h,20),c,0,y,0)
  if(id===0){
    box(.209,.035,.278,white,0,.019,0)
    for(const y of [.004,.039])box(.224,.007,.288,jade,0,y,0)
    box(.018,.042,.288,navy,-.104,.023,0)
    box(.107,.002,.061,white,0,.044,-.064)
    box(.011,.046,.29,gold,.076,.023,0)
    for(let i=0;i<3;i++)box(.076,.003,.004,navy,0,.045,-.078+i*.014)
  }else if(id===1){
    tube(.057,.055,.21,0x368fc6,.108);tube(.035,.057,.037,0x67bacc,.231)
    tube(.039,.039,.033,navy,.262);tube(.058,.058,.048,white,.124)
    tube(.058,.058,.009,gold,.161)
    add(new T.TorusGeometry(.028,.006,6,16),gold,0,.29,0)
  }else if(id===2){
    add(new T.SphereGeometry(.032,14,10),white,0,.033,0)
    tube(.034,.032,.014,0x285db0,.051)
    for(let j=0;j<12;j++){
      const a=j*Math.PI/6,m=box(.027,.102,.005,white,.046*Math.sin(a),.096,.046*Math.cos(a))
      m.rotation.set(.32,a,0,'YXZ')
    }
    tube(.047,.046,.006,0xb3cec7,.092)
  }else if(id===3){
    box(.235,.072,.105,0xd87834,0,.039,0)
    box(.224,.004,.013,navy,0,.077,0)
    box(.031,.007,.016,gold,.073,.081,.005)
    box(.064,.033,.003,white,.048,.044,.054)
    box(.04,.004,.005,navy,.048,.044,.056)
  }else if(id===4){
    add(new T.SphereGeometry(.122,24,18),0xdf7026,0,.123,0)
    for(const [rx,ry] of [[0,0],[1.57,0],[0,1.57],[.64,0],[-.64,0]]){
      add(new T.TorusGeometry(.122,.0023,5,36),navy,0,.123,0).rotation.set(rx,ry,0)
    }
  }else{
    tube(.063,.063,.013,gold,.007);tube(.054,.054,.014,jade,.01)
    for(const s of [-1,1])box(.009,.006,.064,white,.016*s,.019,0).rotation.y=s*.55
    box(.08,.006,.007,white,0,.019,.032)
  }
  return g
}
export function pickups({scene,p,mv,weekly,$,toast,panel,yaw}){
  const templates=names.slice(0,-1).map((_,i)=>prop(i))
  const items=spots.map(([kind,x,z,level=.069],index)=>{
    const mesh=templates[kind].clone()
    const y=mv.height(x,z,level)
    mesh.name='散落物 · '+names[kind]
    mesh.position.set(x,y+.009,z)
    mesh.rotation.y=index*2.39-.42
    scene.add(mesh)
    return {kind,mesh,point:mesh.position.clone(),name:names[kind]}
  })
  items.push({...weekly,kind:6})
  const found=[],inReach=[],v=new T.Vector3(),direction=v.clone(),labels=[]
  const button=$('pickup'),bag=$('bag'),count=$('bagCount')
  const ring=new T.RingGeometry(.154,.169,40).rotateX(-Math.PI/2)
  const glow=new T.MeshBasicMaterial({color:0xffde85,transparent:true,opacity:.96,depthWrite:false,side:T.DoubleSide})
  for(const obj of items){
    const r=new T.Mesh(ring,glow);r.visible=false;r.position.copy(obj.point);r.position.y+=.013
    scene.add(r);obj.ring=r
  }
  function nearby(enabled){
    inReach.length=0
    const angle=yaw()
    for(const item of items){
      if(item.taken)continue
      const pt=item.point,x=pt.x-p.x,z=pt.z-p.z,d=Math.hypot(x,z)
      const close=enabled&&Math.abs(pt.y-p.y)<1.15&&d<3.5
      if(item.kind!==6)item.mesh.visible=d<40
      item.ring.visible=false
      if(!close)continue
      direction.set(x,0,z).normalize()
      if(mv.limit(p.x,p.y+1.26,p.z,direction,d)<d-.055)continue
      item.ring.visible=true;item.distance=d
      item.score=d-.43*(x*Math.sin(angle)-z*Math.cos(angle))/Math.max(d,.01)
      inReach.push(item)
    }
    inReach.sort((a,b)=>a.score-b.score)
    const target=inReach.find(item=>item.distance<1.94)
    button.hidden=!target
    if(target)$('pickName').textContent=target.name
    return target
  }
  function collect(){
    const item=nearby(true)
    if(!item)return
    item.taken=true;item.mesh.visible=item.ring.visible=false
    found.push(item);item.collect?.()
    count.textContent=found.length;count.hidden=false
    toast('已拾取 · '+item.name)
    nearby(true)
  }
  function markers(cam){
    let i=0
    for(const obj of inReach){
      v.copy(obj.point);v.y+=.41;v.project(cam)
      if(v.z<-1||v.z>1||Math.abs(v.x)>.99||v.y>1||v.y< -1.17)continue
      if(innerWidth<=800&&(1-v.y)*innerHeight*.5>innerHeight-304&&v.x>-.14&&obj.distance<1.94)continue
      let el=labels[i]
      if(!el){
        el=document.createElement('span');el.className='lootTag'
        $('lootLabels').append(el);labels.push(el)
      }
      el.hidden=false
      if(el.textContent!==obj.name)el.textContent=obj.name
      el.style.transform='translate('+Math.round((1+v.x)*innerWidth/2)+'px,'+Math.round(Math.min(innerHeight-76,(1-v.y)*innerHeight/2))+'px) translate(-50%,-100%)'
      i++
    }
    for(;i<labels.length;i++)labels[i].hidden=true
  }
  function inventory(){
    $('bagList').replaceChildren()
    $('bagSummary').textContent=found.length?'本次漫游已拾取 '+found.length+' 件物品':'背包还是空的。去状元桥南侧找找笔记本吧。'
    for(const id of [...new Set(found.map(o=>o.kind))].reverse()){
      const group=found.filter(o=>o.kind===id),item=group[0]
      const card=document.createElement(item.read?'button':'div')
      card.className='bagRow'
      card.innerHTML=art(id)+'<strong>'+item.name+'</strong><span>'+(item.read?'阅读 ›':'× '+group.length)+'</span>'
      if(item.read)card.onclick=item.read
      $('bagList').append(card)
    }
  }
  bag.onclick=()=>panel('bag')
  $('bagExit').onclick=()=>panel('')
  $('bagPanel').oncancel=e=>{e.preventDefault();panel('')}
  return {items,found,nearby,collect,markers,inventory}
}