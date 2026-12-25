import {roaming} from './studentRoam.js'

export function pedestrians(actors,p,mv,nodes){
  const local=[]
  let lastX=Infinity,lastZ=Infinity,lastY=Infinity,destination=null,show=true
  const overlaps=(a,y)=>y<a.head-.07&&y+1.68>a.base+.06
  for(const a of actors){
    a.radius=.275*a.scale
    a.px=a.x;a.pz=a.z
    const sits=a.to<0&&!a.stage&&!a.ball&&a.act!=='idle'
    a.base=a.y-(sits?.44:0)
    a.head=a.y+(a.act==='sleep'?.42:sits?.94:1.72)*a.scale
  }
  const move=roaming(actors,nodes,mv,p)
  function index(on=show,dt=0){
    show=on;local.length=0
    move(dt,show,destination)
    for(const a of actors){
      if(Math.abs(a.px-p.x)>7||Math.abs(a.pz-p.z)>7||Math.abs(a.y-p.y)>5||(show?a.hall||a.atShow:a.stage))continue
      local.push(a)
    }
    lastX=p.x;lastZ=p.z;lastY=p.y
  }
  function refresh(){
    if(Math.abs(p.x-lastX)>2||Math.abs(p.z-lastZ)>2||Math.abs(p.y-lastY)>1.9)index()
  }
  function free(x,y,z,r=.27){
    refresh()
    for(const a of local)if(overlaps(a,y)&&(a.px-x)**2+(a.pz-z)**2<(r+a.radius)**2)return false
    return true
  }
  function resolve(q){
    refresh()
    for(const a of local){
      if(!overlaps(a,q.y))continue
      const dx=q.x-a.px,dz=q.z-a.pz,r=.277+a.radius
      if(dx*dx+dz*dz>=r*r)continue
      const d=Math.hypot(dx,dz)
      if(d<.0001)q.x+=r
      else{q.x+=dx*(r/d-1);q.z+=dz*(r/d-1)}
    }
  }
  index()
  return {index,resolve,free,local,reserve:pt=>destination=pt}
}