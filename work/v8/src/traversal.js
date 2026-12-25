const clamp=(x,a,b)=>Math.max(a,Math.min(x,b))
const smooth=t=>{t=clamp(t,0,1);return t*t*(3-2*t)}
const gravity=17.6,impulse=4.84

// Sample an expanded capsule along the facing direction. Every obstacle in
// the swept strip participates, including adjacent posts and moving doors.
// No action depends on an object's name or on a list of interaction points.
export function traversal(p,mv,crowd){
  let state=null,base=0,vy=0,landing=0,perched=false,cast=null
  const old=p.clone(),q=p.clone()
  const pose={lift:0,tuck:0,brace:0,land:0,dip:0}
  const floor=mv.height
  function fallTo(ground){
    base=ground;state='fall';perched=false
    vy=Math.min(0,vy);landing=0
    crowd.reserve({x:p.x,y:ground,z:p.z})
  }
  function plan(yaw){
    if(state||perched)return null
    const vx=Math.sin(yaw),vz=-Math.cos(yaw),start=p.y
    let first=-1,last=0,top=start,rail=false,ceiling=Infinity
    for(let i=0;i<69;i++){
      const d=i*.05,x=p.x+d*vx,z=p.z+d*vz
      if(first<0&&d>1.01)return null
      const ground=floor(x,z,start)
      if(!crowd.free(x,start,z,.215))return null
      let contact=false
      for(const b of mv.near(x,z)){
        if(!mv.touches(b,x,z,.265)||b.hi<=start+.18)continue
        if(b.lo>=start+1.72){
          ceiling=Math.min(ceiling,b.lo)
          continue
        }
        if(b.handrail){
          rail=true;top=Math.max(top,start+1.05)
        }else{
          if(b.hi>start+1.46||b.movable||b.noVault)return null
          top=Math.max(top,b.hi)
        }
        contact=true
      }
      if(contact){
        if(first<0)first=d
        if(d-first>2.51)return null
        last=d
        continue
      }
      if(first<0)continue
      if(top-start<.33||ground>start+.68)return null
      if(rail){
        if(Math.abs(ground-start)>.68)return null
        top=Math.max(top,ground+1.05)
      }
      // Keep enough space beyond the trailing edge for both feet. A drop
      // needs a wider margin to clear the projecting lip of the lower floors.
      const drop=start-ground>1.1
      if(d-last<(drop?.41:.15))continue
      if(top+.99>ceiling||top>start+1.67)return null
      if(!mv.fits(x,ground,z,.295)||!crowd.free(x,ground,z,.3))continue
      if(drop&&!mv.fits(x,ground,z,.29,top+1.05-ground))continue
      if(!crowd.free(x,start,z,.3))continue
      const duration=.62+.125*d+.09*(top-start)
      return {from:p.clone(),x,y:ground,z,top,drop,duration,yaw,time:0,first,last,d}
    }
    return null
  }
  function find(yaw){
    for(const delta of [0,.115,-.115,.225,-.225]){
      const a=plan(yaw+delta)
      if(a)return a
    }
    return null
  }
  function vault(yaw){
    const path=find(yaw)
    if(!path)return false
    state='vault';cast=path;landing=0
    crowd.reserve(path)
    return true
  }
  function jump(){
    if(state)return false
    if(!perched)base=p.y
    vy=impulse;state='jump';landing=0;perched=false
    return true
  }
  function cancel(){
    crowd.reserve(null)
    state=cast=null;vy=landing=0;perched=false
    for(const k of Object.keys(pose))pose[k]=0
  }
  function touchDown(ground){
    state=cast=null;landing=.23;vy=0;perched=ground>base+.18
    crowd.reserve(null)
  }
  function climb(dt){
    const a=cast
    a.time+=dt
    const t=Math.min(1,a.time/a.duration)
    const up=smooth(t/.36),down=smooth((t-.66)/.34)
    // Take off before reaching the leading edge and stay tucked until the
    // trailing knee clears it, including long obstacles such as readers.
    const entry=a.first/a.d,exit=a.last/a.d
    const forward=entry*smooth(t/.32)+(exit-entry)*smooth((t-.24)/.51)+(1-exit)*smooth((t-.68)/.32)
    const end=a.drop?a.from.y:a.y
    p.set(a.from.x+(a.x-a.from.x)*forward,
      a.from.y+(a.top-a.from.y-.22)*up+(end-a.top+.22)*down+.095*Math.sin(Math.PI*t),
      a.from.z+(a.z-a.from.z)*forward)
    pose.brace=smooth(t/.33)*(1-smooth((t-.51)/.32))
    pose.tuck=smooth((t-.08)/.32)*(1-smooth((t-.62)/.34))
    pose.dip=.63*pose.tuck
    if(t<1)return
    if(a.drop){vy=-1.7;fallTo(a.y)}
    else {base=a.y;touchDown(a.y)}
  }
  function airborne(dt,dx,dz){
    // Keep the navigation floor separate from the feet while airborne.
    // Otherwise a stair, mezzanine or lift could snap to the storey above.
    const falling=state==='fall'
    const x=p.x+dx,z=p.z+dz
    const nextY=p.y+vy*dt-.5*gravity*dt*dt
    vy-=gravity*dt
    q.set(x,p.y,z)
    if(!falling){
      for(let j=0;j<2;j++){crowd.resolve(q);mv.slide(q)}
      if(!crowd.free(q.x,q.y,q.z,.268)){q.x=p.x;q.z=p.z}
      const h=floor(q.x,q.z,base)
      if(h>base+.37||h>Math.max(nextY,p.y)+.17){q.x=p.x;q.z=p.z}
      else if(h<base-.36){p.x=q.x;p.z=q.z;fallTo(h)}
      else base=h
    }
    let support=base,cap=Infinity
    for(const b of mv.near(q.x,q.z)){
      if(!mv.touches(b,q.x,q.z,state==='fall'?.025:.275))continue
      if(b.lo>=p.y+1.727)cap=Math.min(cap,b.lo-1.73)
      if(b.hi>base+.18&&b.hi<=p.y+(state==='fall'?.001:.18))support=Math.max(support,b.hi)
    }
    if(nextY>cap)vy=Math.min(0,vy)
    p.set(q.x,Math.max(support,Math.min(cap,nextY)),q.z)
    if(p.y<=support+.0001&&vy<=0){
      if(state)touchDown(support)
      else vy=0
    }
  }
  function move(dt,vx,vz){
    landing=Math.max(0,landing-dt)
    pose.land=Math.sin(Math.PI*landing/.23)
    pose.dip=pose.brace=pose.tuck=pose.lift=0
    if(state==='vault'){climb(dt);return}
    // Recheck support even with no input (e.g. the last frame of a vault,
    // or landing at a photo location). Never pin the player to an old level.
    if(!state&&!perched){
      const ground=floor(p.x,p.z,p.y)
      if(p.y-ground>=.36)fallTo(ground)
      else if(Math.abs(vx)+Math.abs(vz)<.005&&crowd.free(p.x,p.y,p.z,.261))return
    }
    const n=Math.max(1,Math.ceil(dt*Math.max(85,Math.hypot(vx,vz)/.077)))
    const dx=vx*dt/n,dz=vz*dt/n
    for(let i=0;i<n;i++){
      if(state||perched){
        airborne(dt/n,state==='fall'?0:dx,state==='fall'?0:dz)
        if(perched&&p.y>base+.18&&!state){
          let held=false
          for(const b of mv.near(p.x,p.z))if(Math.abs(b.hi-p.y)<.002&&mv.touches(b,p.x,p.z,.275))held=true
          if(!held){perched=false;state='jump'}
        }
      }else if(i===0||Math.abs(dx)+Math.abs(dz)>.00005){
        old.copy(p)
        const ground=mv.step(dx,dz,crowd)
        if(Math.hypot(p.x-old.x,p.z-old.z)>.85)p.copy(old)
        else if(ground!=null)fallTo(ground)
      }
    }
    if(state==='jump'||state==='fall'){
      pose.lift=smooth((p.y-base)/.36)
      pose.tuck=pose.lift*(.46+.16*clamp(vy/impulse,-1,1))
    }
    pose.dip=.105*pose.tuck+.093*pose.land
  }
  return {find,jump,vault,move,cancel,pose,get state(){return state},get path(){return cast},
    get floor(){return state==='vault'?cast.from.y:state?base:p.y}}
}