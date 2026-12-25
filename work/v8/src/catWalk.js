// Ground-level routes follow the pavements, paths and stair clearances used
// by campusPaths. Coordinates are in metres and +Z is south.
const outAndBack=path=>path.concat(path.slice(1,-1).reverse())
const homes=[
  [93.79,24.38],[94.045,25.13],[93.99,25.84]
]
function foyer(i){
  const lane=(i-1)*.52
  const route=[homes[i],[92.78+i*.46,24.38+i*.75],[92.78+i*.46,27.28],
    [93.54,29.15+lane],[96.71,29.15+lane],[99.4,29.51+lane],[101.8,29.51+lane],
    [103.72+lane,29.51+lane],[103.72+lane,34.18+lane]]
  // The three cats return by different sides of the open entrance.
  if(i!==2)route.push([108.18,34.14+i*.35],[i?119.35:112.3,34.14+i*.35])
  if(i===1)route.push([119.35,31.97],[117.05,30.1],[114.41,31.35],[114.27,35.96])
  if(i===0)route.push([112.3,36.05])
  return route.concat([[103.06+lane,36+lane],[102.52+lane,34.41],
    [102.54+lane,30.53+lane*.84],[99.75,30.53+lane*.84],[96.45,30.94+lane],
    [93.18,30.94+lane],[91.88+i*.42,28.53],[91.98+i*.36,26.87],
    [92.37+i*.48,24.38+i*.745]])
}
const paths=[
  foyer(0),foyer(1),foyer(2),
  outAndBack([[55.13,-35.1],[55.1,-18],[55.34,-8],[55.1,3],[55.36,13.63],[55.1,28.6],[55.25,43],[55.21,53.82]]),
  [[57.01,12.28],[69.1,12.3],[84,12.51],[93.16,12.28],[93.14,-2],[93.18,-18],
   [93.19,-33.31],[75,-33.21],[57,-33.3],[56.96,-18],[56.88,1]],
  outAndBack([[94.29,-16.9],[100.35,-16.9],[109.14,-16.95],[118.7,-12.35],[129.44,-15.05],[140,-17],[148,-17.08],[158,-16.95]]),
  [[56.84,-35.15],[56.65,-50.52],[52.72,-65.38],[66.72,-65.36],[73,-65.41],[83.43,-69.25],
   [83.45,-55.73],[93.21,-44.84],[93.25,-34.72],[72,-34.85]],
  [[64,30.85],[67.63,27.6],[71.8,26.92],[78,26.32],[83,23.7],[88.1,25.38],[90.91,29.7],
   [88.56,30.73],[79,31.16],[76.94,34.65],[76.5,38.9],[70.85,38.34],[67,34]]
]
export const catNames=['橘子','墨点','三花','银杏','芝麻','奶黄','桃酥','栗子']
export const catAreas=['奥翔楼','奥翔楼','奥翔楼','东校道','东楼外环','自华园','食堂西侧','校友园']
const starts=[0,0,0,4,2,1,4,3]
export const catStarts=paths.map((r,i)=>r[starts[i]])
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x))
const angle=(a,b)=>Math.atan2(Math.sin(a-b),Math.cos(a-b))
const follow=(x,to,rate,dt)=>x+(to-x)*(1-Math.exp(-rate*dt))
const turn=(x,to,speed,dt)=>x+clamp(angle(to,x),-speed*dt,speed*dt)
const homeYaw=[-1.23,-2.29,-2.05]
export function createCats(mv){
  return paths.map((path,i)=>{
    const j=starts[i],[x,z]=path[j],[X,Z]=path[(j+1)%path.length]
    const yaw=i<3?homeYaw[i]:Math.atan2(X-x,Z-z)
    const wait=[1.4,6.8,13,0,0,1.6,0,0][i]
    return {id:i,name:catNames[i],x,y:mv.height(x,z,0),z,yaw,path,j,wait,
      size:[1.07,.99,1.02,1.04,.92,1.05,.96,1.01][i],
      seed:2953+i*13591,speed:.58+.046*(i%5),stride:.16*i,pace:0,look:0,
      lying:i===2,rest:i===2?1:0,nibble:i===1?1:0,attention:0,curious:0,
      roaming:0,nap:16+3*i,pet:0,tilt:0,seen:false}
  })
}
function random(a){
  a.seed=(Math.imul(a.seed,1664525)+1013904223)>>>0
  return a.seed/4294967296
}
export function advanceCats(actors,mv,p,dt,t,active,canSee){
  for(const a of actors){
    const dx=p.x-a.x,dz=p.z-a.z,dist=Math.hypot(dx,dz)
    const close=dist<1.92&&Math.abs(p.y-a.y)<.44&&canSee(a)
    if(close&&!a.seen){a.curious=2.9+random(a)*1.9;a.seen=true}
    if(dist>2.62||Math.abs(p.y-a.y)>.55){a.seen=false;a.curious=0}
    a.curious=Math.max(0,a.curious-dt)
    const petting=active===a
    const watching=petting||close&&(a.curious>0||dist<.54)
    const feeding=a.id<3&&a.j===0&&a.wait>0
    const [tx,tz]=a.path[(a.j+1)%a.path.length]
    const dir=Math.atan2(tx-a.x,tz-a.z),remain=Math.hypot(tx-a.x,tz-a.z)
    const glance=Math.atan2(dx,dz)
    if(!petting){
      a.wait=Math.max(0,a.wait-dt)
      if(!a.wait)a.lying=false
    }
    const rest=a.lying&&a.wait>.64
    a.rest=follow(a.rest,+rest,5.4,dt)
    a.pet=follow(a.pet,+petting,7,dt)
    a.attention=follow(a.attention,+watching,5,dt)
    a.nibble=follow(a.nibble,feeding&&a.id===1&&!watching?.96+.04*Math.sin(t*6):0,5,dt)
    const yaw=watching&&dist>.1?glance:feeding?homeYaw[a.id]:a.wait?a.yaw:dir
    if(!rest||petting)a.yaw=turn(a.yaw,yaw,petting?6:3.85,dt)
    const headYaw=watching?clamp(angle(glance,a.yaw),-.83,.83):.22*Math.sin(1.67*t+a.id)*(1-a.rest)
    a.look=follow(a.look,headYaw,7,dt)
    const towards=dx*Math.sin(dir)+dz*Math.cos(dir)
    let walking=!watching&&!a.wait&&a.rest<.055&&Math.abs(angle(dir,a.yaw))<.62&&!(dist<.59&&towards>0&&close)
    if(walking){
      // Yield briefly at crossings. Give the lower numbered walker priority.
      for(const other of actors){
        if(a===other||other.id>a.id)continue
        const u=other.x-a.x,v=other.z-a.z
        if(u*u+v*v<.58&&u*Math.sin(dir)+v*Math.cos(dir)>.18&&other.pace>.08&&Math.cos(other.yaw-dir)>-.8){
          walking=false;break
        }
      }
    }
    a.pace=follow(a.pace,+walking,9,dt)
    if(walking){
      const step=Math.min(remain,dt*a.speed*a.pace)
      a.x+=Math.sin(dir)*step;a.z+=Math.cos(dir)*step
      a.stride=(a.stride+step/(.363*a.size))%1
      a.roaming+=step
      if(remain-step<.012){
        a.x=tx;a.z=tz
        a.j=(a.j+1)%a.path.length
        a.speed=.53+.32*random(a)
        const home=a.id<3&&a.j===0
        const nap=a.roaming>=a.nap||home&&a.id!==1
        a.wait=home?8+10*random(a):nap?5+8*random(a):random(a)<.32?.8+2.2*random(a):0
        if(nap){
          a.lying=!home||a.id!==1
          a.roaming=0;a.nap=a.id<3?12+random(a)*10:30+random(a)*26
        }
      }
    }
    // Smooth the three 12 cm entrance risers and pitch the back while
    // the front and rear paws occupy different steps.
    const stairs=a.x>=94.55&&a.x<=95.97&&Math.abs(a.z-30)<3.45
    const y=mv.height(a.x,a.z,0)
    if(stairs){
      const u=clamp((a.x-94.93)/.38,-.5,2.5),k=Math.round(u)
      const f=clamp((u-k+.32)/.64,0,1)
      a.y=.069+.12*(k+f*f*(3-2*f))
    }else a.y=y
    a.tilt=follow(a.tilt,stairs?-.31*Math.sin(a.yaw):0,12,dt)
  }
}
