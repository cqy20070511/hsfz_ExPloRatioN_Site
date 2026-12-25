import {frontSign,approach,roomPoint} from './plan.js'
import {foodPoint} from './diningPlan.js'

const dist=(a,b)=>Math.hypot(a.x-b.x,(a.y-b.y)*1.8,a.z-b.z)
const key=(x,y,z)=>[x,y,z].map(v=>Math.round(Math.round(v*1e4)/10)).join('/')
const point=([x,z],y)=>({x,y,z})
const ground=.069
// Distances are walking effort in metres. A flight costs more than a flat
// corridor. The same cumulative distances drive the clock and interpolation.
export function route(points){
  let total=0
  const path=[points[0]],arc=[0]
  for(const b of points.slice(1)){
    const d=dist(path[path.length-1],b)
    if(d<.001)continue
    path.push(b);arc.push(total+=d)
  }
  return {path,arc,total}
}
export function sample(trip,d,back,out){
  d=Math.max(0,Math.min(trip.total,d))
  const {arc,path}=trip
  let lo=0,hi=arc.length-1
  while(hi-lo>1){
    const mid=(lo+hi)>>1
    if(arc[mid]<d)lo=mid
    else hi=mid
  }
  const a=path[lo],b=path[hi],t=(d-arc[lo])/(arc[hi]-arc[lo])
  out.x=a.x+t*(b.x-a.x);out.y=a.y+t*(b.y-a.y);out.z=a.z+t*(b.z-a.z)
  const s=back?-1:1
  out.face=Math.atan2(s*(b.x-a.x),s*(b.z-a.z))
  out.from=back?hi:lo;out.to=back?lo:hi
  // Split long stretches into lanes but converge at doors and tight turns.
  const road=out.y<.2&&(out.x<137&&out.x>52&&out.z>-71||out.z>=72&&Math.abs(out.x)<30)
  const gap=Math.min(1,(d-arc[lo])*1.42,(arc[hi]-d)*1.42)
  out.side=gap*(road?out.roadLane:a.width!==undefined?.03:out.lane)
}
export function schoolRoutes({nodes,classrooms}){
  const byPoint=new Map(nodes.map((p,i)=>[key(p.x,p.y,p.z),i]))
  function find(x,y,z){
    const k=byPoint.get(key(x,y,z))
    if(k===undefined)throw Error('Missing campus junction '+key(x,y,z))
    return k
  }
  const street=(x,z)=>find(x,ground,z)
  // One shortest-path tree per shared door, independent of the number of
  // travellers. Do not connect the isolated running-track loops by proximity.
  const trees=new Map()
  function tree(id){
    if(trees.has(id))return trees.get(id)
    const cost=new Float64Array(nodes.length).fill(Infinity),prev=new Int32Array(nodes.length).fill(-1)
    cost[id]=0
    const queue=[id]
    while(queue.length){
      let k=0
      for(let j=1;j<queue.length;j++)if(cost[queue[j]]<cost[queue[k]])k=j
      const a=queue[k];queue[k]=queue[queue.length-1];queue.pop()
      for(const b of nodes[a].links){
        const v=cost[a]+dist(nodes[a],nodes[b])
        if(cost[b]<=v)continue
        if(cost[b]===Infinity)queue.push(b)
        prev[b]=a;cost[b]=v
      }
    }
    trees.set(id,{cost,prev})
    return {cost,prev}
  }
  function between(start,end){
    const {prev}=tree(start),arr=[]
    for(let j=end;j!==start;j=prev[j]){
      if(j<0)throw Error('Disconnected student route')
      arr.push(nodes[j])
    }
    arr.push(nodes[start])
    return arr.reverse()
  }
  const places=[]
  for(const room of classrooms){
    const {side:s,i,floor:y}=room
    room.ports=[-1,1].map(end=>{
      const [x,z]=approach(s,i,end).at(-1)
      return {u:frontSign(s,i)*end*3.655,id:find(x,y,z)}
    })
    for(const p of room.places)p.room=room
  }
  for(let j=0;j<42;j++)for(const room of classrooms)if(room.places[j])places.push(room.places[j])
  function aisle(p,door){
    const {side:s,i,floor:y}=p.room
    const pt=(u,v)=>point(roomPoint(s,i,u,v),y)
    const v=p.group?-1.84:p.c===5?1.42:-1.975
    const u=p.group?0:p.u
    const first=pt(p.u,p.v)
    first.width=0
    const bend=pt(u,v);bend.width=0
    const end=pt(door.u,v);end.width=0
    return [first,bend,end]
  }
  function fromDesk(p,end,tail=[]){
    const [a,b]=p.room.ports
    const cost=d=>tree(d.id).cost[end]+Math.abs(d.u-p.u)
    const d=cost(a)<cost(b)?a:b
    return route([...aisle(p,d),...between(d.id,end),...tail])
  }
  function recess(p,id){
    const {side:s,floor:y}=p.room
    const d=p.room.ports[Number((p.u>0)===(p.room.ports[1].u>0))]
    const z=nodes[d.id].z, target=id%4===0?38.6:z>13?-15:26
    const j=target===38.6?find(s*34.42,y-.14,target):find(s*34.42,y,target)
    const points=[...aisle(p,d),...between(d.id,j)]
    if(target===38.6)points.push(...between(j,find(8*s,y-.14,38.6)))
    else points.push(...between(j,find(s*34.42,ground,13)))
    return route(points)
  }
  function homeFor(bed){
    if(!bed)return {id:street(0,117),tail:[]}
    const [x,y]=bed.door
    return {id:find(...bed.door),tail:[{x,y,z:bed.z}]}
  }
  function foodFor(m){
    const {side:s,u,v}=m
    const aisle=u>0?u+s*1.8:u+s*1.6
    const x=u>0?[6.36,9.6,13.13,16.67,19.93]:[-22.6,-16.2,-9.8]
    const a=x.reduce((r,n)=>Math.abs(n-aisle)<Math.abs(r-aisle)?n:r)
    const z=u>0?3:v<19?15.08:v<23?18.98:v<27?26.86:30.67
    return {id:street(...foodPoint(a,z)),tail:[point(foodPoint(aisle,z),ground),point(foodPoint(aisle,v+m.dz),ground)]}
  }
  return {places,fromDesk,between,street,homeFor,foodFor,recess}
}
