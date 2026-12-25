// Route progress lives on the original network. Body positions (px,pz) are
// continuous across turns, including when two paths have different widths.
export function roaming(actors,nodes,mv,player){
  const mobile=actors.filter(a=>a.to>=0)
  // During the concert the seated crowd replaces walkers in the hall. The
  // stairs and side corridor stay open. Resume those routes when the show ends.
  const auditorium=nodes.map(n=>{
    if(Math.abs(n.y-12.15)>.01)return false
    const dx=n.x+84,dz=n.z+42,u=.942755*dx+.333487*dz,v=.942755*dz-.333487*dx
    return Math.abs(u)<11.8&&Math.abs(v)<=20.1
  })
  let performanceOn=true
  const loads=new Int16Array(nodes.length)
  // Count both directions of each edge. Where possible, choose a different
  // corridor at the junction instead of joining an oncoming stream.
  const traffic=nodes.map(n=>new Int16Array(n.links.length))
  const heads=new Array(32768),around=[]
  const cell=(x,z)=>Math.floor(x/2.4)*181+Math.floor(z/2.4)
  const clamp=(x,lo,hi)=>Math.min(hi,Math.max(lo,x))
  function route(a,i,j){
    if(a.edgeSlot!=null){
      loads[a.to]--
      traffic[a.from][a.edgeSlot]--
    }
    a.edgeSlot=nodes[i].links.indexOf(j)
    traffic[i][a.edgeSlot]++
    a.from=i;a.to=j;loads[j]++
    a.atShow=auditorium[i]||auditorium[j]
    const u=nodes[i],v=nodes[j]
    a.face=Math.atan2(v.x-u.x,v.z-u.z)
    a.sx=Math.sin(a.face);a.cz=Math.cos(a.face)
    const w=u.offset[a.edgeSlot]
    a.lane=a.act==='run'?0:w===.26?.335:w
  }
  for(const a of mobile){
    route(a,a.from,a.to)
    a.stall=a.yielded=0
  }
  function branch(a){
    const n=nodes[a.to],opts=n.links
    let choice=opts.length===1?opts[0]:a.from,best=Infinity
    if(opts.length>1)for(const j of opts){
      if(j===a.from||performanceOn&&auditorium[j])continue
      const dest=nodes[j],l=Math.hypot(n.x-dest.x,n.z-dest.z)
      const pressure=loads[j]*Math.min(1,5/(l+1))
      const other=dest.links.indexOf(a.to)
      const oncoming=other<0?0:traffic[j][other]
      // At the end of a short classroom aisle a second person would
      // have to back out. Let the first one leave before entering.
      if(other===0&&dest.links.length===1&&l<4&&(oncoming||loads[j]))continue
      const score=pressure+oncoming*1.8+Math.random()
      if(score<best){choice=j;best=score}
    }
    route(a,a.to,choice)
  }
  function gather(a,reserve){
    around.length=0
    const key=cell(a.px,a.pz)
    for(let k=key-181;k<=key+181;k+=181)for(let i=k-1;i<=k+1;i++){
      for(let b=heads[i&32767];b;b=b.nextBody){
        if(b===a||b.base>a.y+1.52||b.head<a.y+.12)continue
        if(Math.abs(b.px-a.px)<2.3&&Math.abs(b.pz-a.pz)<2.3)around.push(b)
      }
    }
    for(const p of [player,reserve]){
      if(p&&Math.abs(a.y-p.y)<1.65&&Math.abs(a.px-p.x)<2.3&&Math.abs(a.pz-p.z)<2.3)around.push(p)
    }
  }
  function advance(a,dt,reserve){
    gather(a,reserve)
    const u=nodes[a.from],v=nodes[a.to],dx=v.x-a.x,dz=v.z-a.z,dy=v.y-a.y
    const d=Math.sqrt(dx*dx+dy*dy+dz*dz),past=Math.hypot(a.x-u.x,a.z-u.z)
    const s=a.sx,c=a.cz,run=a.act==='run'
    const lane=a.lane*Math.min(1,1.38*d,1.38*past)
    let speed=1,steer=lane
    const side=-(a.px-a.x)*c+(a.pz-a.z)*s
    // Match the leader's pace. Anticipate another stream before committing
    // to an intersection. The first body to enter retains right of way.
    for(const b of around){
      const x=(b.px??b.x)-a.x,z=(b.pz??b.z)-a.z
      const f=x*s+z*c,w=-x*c+z*s,dist=Math.abs(w-side)
      if(f<-.32||f>1.84||dist>1.05)continue
      const parallel=b.to>=0?s*b.sx+c*b.cz:0
      if(parallel>.82&&dist<.56&&f>0&&b.to===a.to&&b.from===a.from){
        speed=Math.min(speed,clamp((f-.78)*1.54,0,1))
      }else if(Math.abs(w-lane)<.72){
        if(parallel<-.55)steer=Math.max(steer,w+.74)
        else if(b.to==null||b.to<0||a.stall>.26)
          steer=w+(w>side?-.78:.78)
        else if(f>.63&&a.id>b.id&&dist<.8)speed=Math.min(speed,.58)
      }
    }
    const slope=Math.abs(dy)>.035
    const passing=run&&(a.stall>.2||around.includes(player)||around.includes(reserve))
    const margin=slope?.47:run?(passing?.97:.41):1.02
    steer=clamp(steer,-margin,margin)
    const stride=a.speed*dt
    let moved=0
    // A candidate must clear everyone at their *committed* positions, even
    // when approaching from another edge. Never push a blocked body through
    // a neighbour. Only auxiliary lanes need a new wall/floor probe.
    function attempt(t,pace){
      const f=d>1e-7?Math.min(1,stride*pace/d):1
      const X=a.x+dx*f,Y=a.y+dy*f,Z=a.z+dz*f
      // Decompose the error. A lateral dodge must not absorb the
      // forward motion, especially at a corner with a stationary player.
      const drift=(a.px-a.x)*s+(a.pz-a.z)*c
      const forward=pace===0?0:f*(dx*s+dz*c)-clamp(drift,-stride*.37,stride*pace*.48)
      const lateral=clamp(t-side,-stride*.88,stride*.88)
      let ox=s*forward-c*lateral,oz=c*forward+s*lateral
      const gap=Math.hypot(ox,oz),cap=stride*1.35
      if(gap>cap){ox*=cap/gap;oz*=cap/gap}
      const x=a.px+ox,z=a.pz+oz
      for(const b of around){
        const bx=b.px??b.x,bz=b.pz??b.z
        const r=b.to==null?.65:a.radius+b.radius+.078
        const dd=(x-bx)**2+(z-bz)**2
        if(dd<r*r&&dd<=(a.px-bx)**2+(a.pz-bz)**2+1e-10)return false
      }
      const drift2=(x-X)**2+(z-Z)**2
      const towardsLine=drift2<(a.px-a.x)**2+(a.pz-a.z)**2
      if(drift2>.258**2||Math.abs(t)>Math.min(.26,lane)){
        // An actor already displaced at a corner may always return towards
        // the measured centreline. Otherwise a single invalid offset traps
        // it at the transition between the two edges.
        if(!(t===0&&towardsLine)&&(!mv.fits(x,Y,z,.232)||Math.abs(mv.height(x,z,Y)-Y)>.18))return false
      }
      a.px=x;a.pz=z;a.x=X;a.y=Y;a.z=Z
      a.side=(X-x)*c+(z-Z)*s
      moved=f*d
      if(f===1)branch(a)
      return true
    }
    let ok=a.yielded>1.55&&(attempt(side,1)||attempt(0,1))
    if(!ok)ok=attempt(steer,speed)
    if(!ok&&steer!==lane)ok=attempt(lane,speed)
    if(!ok)ok=attempt(side,speed)
    if(!ok)ok=attempt(0,speed)
    if(!ok||speed===0&&a.stall>.65){
      for(const t of [margin,-margin,.5*margin,-.5*margin,0]){
        if(attempt(t,.42)||Math.abs(t-side)>.036&&attempt(t,0)){ok=true;break}
      }
    }
    a.stall=moved>stride*.1?0:a.stall+dt
    a.yielded=Math.max(0,a.yielded-dt)
    // In a genuinely single-file passage, stagger the turnarounds so the
    // two ends cannot keep waiting for each other or reverse in lockstep.
    const yieldNow=a.stall>1.05+(a.id%11)*.087&&!a.yielded
    if(!run&&yieldNow){
      route(a,a.to,a.from);a.stall=0;a.yielded=2.4
    }
    a.speedFactor+=(Math.min(1,moved/stride)-a.speedFactor)*Math.min(1,10*dt)
    a.phase=(a.phase+moved/(a.scale*(run?2.43:1.3674)*Math.max(.33,Math.sqrt(a.speedFactor))))%1
    a.restPhase=(a.restPhase+dt/4.2)%1
    a.blinkPhase=(a.blinkPhase+dt/(3.04+.185*a.look))%1
    const r=a.face-a.a
    a.a+=Math.atan2(Math.sin(r),Math.cos(r))*Math.min(1,dt*(run?16:8))
    a.base=a.y;a.head=a.y+1.72*a.scale
  }
  return function move(dt,show,reserve){
    performanceOn=show
    if(!(dt>0))return
    heads.fill(null)
    for(const a of actors){
      if(show?a.hall||a.atShow:a.stage)continue
      if(a.to<0)a.phase=(a.phase+dt*a.rate/a.clip.duration)%1
      const k=cell(a.px,a.pz)&32767
      a.nextBody=heads[k];heads[k]=a
    }
    for(const a of mobile)if(!show||!a.atShow)advance(a,dt,reserve)
  }
}
