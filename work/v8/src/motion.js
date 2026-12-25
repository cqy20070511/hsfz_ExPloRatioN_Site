import {alumniHeight} from './alumniWalk.js'
import {plazaHeight} from './plazaStage.js'
import {standHeight} from './fieldPlan.js'
import {onGallery} from './panoramic.js'
import {westHeight} from './westPlan.js'
import {jindeHeight,inWell,rise,stepZ,outerFloor} from './plan.js'
import {scienceHeight} from './lab.js'
import {hfiHeight} from './hfi.js'
import {dormHeight} from './dorm.js'
import {gymHeight} from './auditorium.js'
import {stairHeight} from './stairwell.js'
import {bridgeY} from './grounds.js'
export function motion(w,p){
  const grid=new Map(),key=(i,j)=>i*1000+j, R=.277
  for(const b of w.obstacles){
    const u=b.movable?1.84:Math.abs(b.w*b.c)+Math.abs(b.d*b.s)+.45,v=b.movable?1.84:Math.abs(b.d*b.c)+Math.abs(b.w*b.s)+.45
    for(let i=Math.floor((b.x-u)/8);i<=Math.floor((b.x+u)/8);i++)for(let j=Math.floor((b.z-v)/8);j<=Math.floor((b.z+v)/8);j++){
      const k=key(i,j);if(!grid.has(k))grid.set(k,[])
      grid.get(k).push(b)
    }
  }
  const near=(x,z)=>grid.get(key(Math.floor(x/8),Math.floor(z/8)))||[]
  const height=(x,z,prev)=>{
    if(prev<1&&z>=37.146&&z<=40.64&&Math.abs(x)<25.76)return jindeHeight(x,z)
    if(x>38&&x<86&&z< -40&&z> -84){
      const floor=x<53?alumniHeight(x,z,prev):plazaHeight(x,z)
      if(floor!=null)return floor
    }
    const stand=standHeight(x,z,prev);if(stand!=null)return stand
    const west=westHeight(x,z,prev);if(west!=null)return west
    if(Math.abs(x)<1.67&&Math.abs(z)<11.92)return bridgeY(z)
    if(z>0&&z<14.6&&Math.abs(x)<14.6){
      const r=Math.hypot(x,z)
      if(r>=7.5&&r<14.55)return r<8.64?.105:r<9.49?.161:r<10.35?.219:r<11.24?.281:.1
    }
    const dorm=dormHeight(x,z,prev);if(dorm!=null)return dorm
    const hi=hfiHeight(x,z,prev);if(hi!=null)return hi
    const gy=gymHeight(x,z,prev);if(gy!=null)return gy
    const sy=scienceHeight(x,z,prev);if(sy!=null)return sy
    const stairs=stairHeight(x,z,prev)
    if(stairs!=null)return stairs
    const a=Math.abs(x)
    if(prev>3.6){
      const level=4.05*Math.round(prev/4.05)
      if(a<32&&z>=37.32&&z<=48.6)return level
      if(a<=36.66&&z<=-21.92&&((a>=25.5&&z>=-31.01)||(a>=32.28&&z>=-34.03)))return level+rise
      if(a>=36.6&&a<=43&&z>=-22.03&&z< -22)return level+rise // north stair threshold
      if(z>=-22&&z<stepZ&&a>18.6&&outerFloor(x,z)&&!inWell(x,z))return level+rise
      if((a>=26.1&&a<=36.68&&z>=stepZ&&z<41.14&&onGallery(a,z))||(a>=36.52&&a<=42.35&&z>=36.56&&z<42.63)||(z>=37.32&&z<=39.84&&a<26.59))return level
    }
    return .069
  }
  function touches(b,x,z,r=R){
    return !b.disabled&&Math.abs((x-b.x)*b.c-(z-b.z)*b.s)<b.w+r-.00001&&
      Math.abs((x-b.x)*b.s+(z-b.z)*b.c)<b.d+r-.00001&&(!b.contains||b.contains(x,z))
  }
  function fits(x,y,z,r=R,h=1.73){
    for(const b of near(x,z))if(y+.18<b.hi&&y+h>b.lo&&touches(b,x,z,r))return false
    return true
  }
  function slide(q){
    let {x,y,z}=q
    for(const b of near(x,z)){
      if(b.disabled||y+.18>=b.hi||y+1.73<=b.lo)continue
      const X=(x-b.x)*b.c-(z-b.z)*b.s,Z=(x-b.x)*b.s+(z-b.z)*b.c
      const a=b.w+R-Math.abs(X),d=b.d+R-Math.abs(Z)
      if(a<=0||d<=0||b.contains&&!b.contains(x,z))continue
      if(a<d){const k=(X<0?-1:1)*a;x+=k*b.c;z-=k*b.s}
      else {const k=(Z<0?-1:1)*d;x+=k*b.s;z+=k*b.c}
    }
    q.x=x;q.z=z
  }
  const q=p.clone()
  function step(dx,dz,crowd=null){
    const next=height(p.x+dx,p.z+dz,p.y)
    // Resolve railings at the level we are leaving, before looking below
    // the edge. Otherwise walking toward an exterior wall skips its collision.
    q.set(p.x+dx,next<p.y-.36?p.y:next,p.z+dz)
    for(let pass=0;pass<2;pass++){
      crowd?.resolve(q)
      slide(q)
    }
    const {x,z}=q,y=height(x,z,p.y)
    if(crowd&&!crowd.free(x,y,z,.269)&&crowd.free(p.x,p.y,p.z,.269))return
    if(Math.abs(p.y-y)<.36){p.x=x;p.z=z;p.y=y}
    else if(crowd&&p.y-y>=.36&&fits(x,p.y,z)){
      // Probes (without a crowd) must not relocate the real player.
      p.x=x;p.z=z
      return y
    }
  }
  function limit(x,y,z,dir,dist){
    let min=dist
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)for(let b of near(x+8*i,z+8*j)){
      if(b.disabled||!b.cam||b.hi<y-4||b.lo>y+5)continue
      let X=(x-b.x)*b.c-(z-b.z)*b.s,Z=(x-b.x)*b.s+(z-b.z)*b.c
      let ux=dir.x*b.c-dir.z*b.s||.000001,uz=dir.x*b.s+dir.z*b.c||.000001,uy=dir.y||.000001
      let x1=(-b.w-.137-X)/ux,x2=(b.w+.137-X)/ux,z1=(-b.d-.137-Z)/uz,z2=(b.d+.137-Z)/uz,y1=(b.lo-.15-y)/uy,y2=(b.hi+.15-y)/uy
      const a=Math.max(Math.min(x1,x2),Math.min(z1,z2),Math.min(y1,y2)),d=Math.min(Math.max(x1,x2),Math.max(z1,z2),Math.max(y1,y2))
      if(d>0&&a<d&&a<min)min=Math.max(0,a-.05)
    }
    if(dir.y<0)min=Math.min(min,(y-p.y-.21)/-dir.y)
    return min
  }
  return {step,limit,height,near,slide,touches,fits}
}
