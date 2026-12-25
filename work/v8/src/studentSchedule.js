import {at,secondsPerMinute as S} from './timetable.js'
import {schoolRoutes,route,sample} from './schoolRoutes.js'

const lerp=(a,b,t)=>a+(b-a)*t
// Each person owns one seat, an optional bed and a route back to that seat.
// Positions are functions of the school clock, including when seeking backwards.
export function studentSchedule(day,clips){
  const {actors,nodes,mealsAt,bunks}=day
  const map=schoolRoutes(day)
  let seed=470139
  const rand=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
  function shuffle(arr){
    for(let i=arr.length-1;i>0;i--){
      const j=Math.floor(rand()*(i+1)),t=arr[j];arr[j]=arr[i];arr[i]=t
    }
    return arr
  }
  const beds=[false,true].map(female=>shuffle(bunks.filter(b=>b.female===female)))
  const desks=shuffle(map.places.slice(0,actors.length)),tables=shuffle([...mealsAt])
  const entries=[[56,-34],[56,13],[56,-15],[56,54],[73,-34],[77,13]]
  const plans=actors.map((a,i)=>{
    const desk=desks[i],bed=beds[Number(a.look>=6)].pop()
    const home=map.homeFor(bed)
    const direct=map.fromDesk(desk,home.id,home.tail)
    const outside=bed?entries[i%entries.length]:[[0,54],[18,54],[-18,54],[24,87],[-24,87],[0,73]][i%6]
    const late=route([...map.between(map.street(...outside),home.id),...home.tail])
    let sport=null
    if(['run','shoot','guard','pass','sing','lead','watch'].includes(a.act)||a.x< -80&&a.y===2.93){
      sport={x:a.x,y:a.y,z:a.z,a:a.a,act:a.act,from:a.from,phase:a.phase,rate:a.rate}
    }
    if(sport){
      // Route clubs and runners via their own court/stand, not via a dorm.
      const goal=sport.act==='run'?nodes[sport.from]:sport
      const height=sport.act==='watch'||sport.act==='lead'||sport.act==='sing'?12.15:sport.act==='read'?2.469:.069
      let min=Infinity,end=0
      for(let j=0;j<nodes.length-6*424;j++){
        const q=nodes[j]
        if(Math.abs(q.y-height)>.1)continue
        const d=(q.x-goal.x)**2+(q.z-goal.z)**2
        if(d<min){min=d;end=j}
      }
      sport.trip=map.fromDesk(desk,end)
    }
    const meal=!sport&&i%6===1?tables.pop():null
    let lunch,after
    if(meal){
      const food=map.foodFor(meal)
      lunch=map.fromDesk(desk,food.id,food.tail)
      after=route([...food.tail.slice().reverse(),...map.between(food.id,home.id),...home.tail])
    }
    a.id=i;a.desk=desk;a.bed=bed;a.commuter=!bed
    a.lane=(rand()-.5)*.52;a.roadLane=(rand()-.5)*2.74
    const speed=1.23+rand()*.62
    return {a,i,desk,bed,direct,late,sport,meal,lunch,after,
      recess:map.recess(desk,i),speed,bias:rand(),slack:rand(),phase:rand(),rate:.891+rand()*.197}
  })
  let seek=true,version=0,previous=-1,seatHash=0
  const occupied=new Set()
  function pose(a,act){
    if(a.act===act&&a.clip===clips[act]&&a.scheduled)return
    a.scheduled=true;a.act=act;a.clip=clips[act]
    a.stage=act==='lead'||act==='sing';a.hall=a.stage||act==='watch'
    a.ball=act==='pass'||act==='shoot'||act==='guard'
    a.rad=act==='shoot'?5.3:act==='sleep'?1.55:1.22
    a.range=act==='run'?95:act==='walk'?72:a.hall||a.ball?57:act==='sleep'?23:32
  }
  function rest(plan,pt,act=pt?.act){
    const {a}=plan
    a.returning=false;a.remaining=0;a.to=-1;a.from=-1;a.side=0
    a.hidden=!pt
    if(!pt){a.x=0;a.y=-100;a.z=125;pose(a,'idle');return}
    pose(a,act)
    a.x=pt.x;a.y=pt.y;a.z=pt.z;a.face=a.a=pt.a
    a.phase=(plan.phase+now*plan.rate/a.clip.duration)%1
    if(pt===plan.desk||pt===plan.meal||pt===plan.sport&&!a.ball&&!a.stage&&act!=='run')occupied.add(a)
  }
  function move(plan,trip,d,back,speed){
    const {a}=plan
    a.hidden=false
    sample(trip,d,back,a)
    const run=speed>2.26
    pose(a,run?'run':'walk')
    a.speed=speed;a.speedFactor=1;a.returning=back
    a.remaining=back?d:trip.total-d
    a.phase=((back?trip.total-d:d)/(a.scale*(run?2.43:1.3674))+plan.phase)%1
    a.blinkPhase=(plan.phase+now/3.14)%1
    const r=a.face-a.a
    a.a=seek?a.face:a.a+Math.atan2(Math.sin(r),Math.cos(r))*turn
  }
  function activity(plan){
    const {a,sport}=plan
    if(sport.act!=='run'){
      rest(plan,sport)
      if(a.ball||a.stage)a.phase=(sport.phase+now*sport.rate/a.clip.duration)%1
      return
    }
    const length=424,base=nodes.length-length*6
    const row=base+Math.floor((sport.from-base)/length)*length
    const pos=(sport.from-row+now*(2.97+.13*Math.floor((row-base)/length)))%length
    const first=row+Math.floor(pos),last=row+(Math.floor(pos)+1)%length,u=nodes[first],v=nodes[last]
    a.hidden=false;a.returning=false;a.remaining=0;a.side=0;a.from=first;a.to=last
    pose(a,'run');a.speedFactor=1
    for(const axis of ['x','y','z'])a[axis]=lerp(u[axis],v[axis],pos%1)
    a.a=a.face=Math.atan2(v.x-u.x,v.z-u.z);a.phase=(now*sport.rate/a.clip.duration+sport.phase)%1
  }
  // Allocate the available time to an outward walk, a pause and a return.
  // If a doorway is too far for this break the student stays at their desk.
  function recess(plan,p){
    const {a,desk,speed,i,slack,bias}=plan
    const elapsed=(minute-p.from)*S,left=(p.until-minute)*S,span=elapsed+left
    const delay=.28+((i*11+p.from*3)%23)*Math.min(.68,span*.009)
    const reserve=1.6+slack*Math.min(7,span*.1)
    const capable=desk.group||desk.c>=2&&desk.c!==4||desk.r===0||desk.r===6
    const go=capable&&(i*13+p.from*3)%17<(span>=90?16:12)
    const roomTime=span-delay-reserve
    const far=Math.min(plan.recess.total-.3,(roomTime-1.35)*speed*(.31+.165*bias))
    const chat=(i+p.from)%4===0?'chat':desk.act
    if(!go||elapsed<delay||left<=reserve||far<5.5)return rest(plan,desk,chat)
    const distance=Math.min(far,(elapsed-delay)*speed)
    // At every sample compare remaining seconds with path length via the door.
    const budget=(left-reserve)*speed
    const back=budget<=distance
    move(plan,plan.recess,Math.min(distance,budget),back,speed)
    a.remaining=Math.min(distance,budget)
    if(!back&&distance>=far){
      pose(a,'idle');a.to=-1;a.side=0;a.a=a.face+Math.sin(plan.phase*19)
      a.phase=(plan.phase+now/4.2)%1
    }
  }
  function journey(plan,path,from,until,reverse,source,destination){
    if(now<=from)return rest(plan,source)
    if(now>=until)return rest(plan,destination)
    const v=path.total/(until-from)
    move(plan,path,(reverse?until-now:now-from)*v,reverse,v)
  }
  function locate(plan,p){
    const {a,direct,late,sport,meal,bed,desk,lunch,after,bias,slack,speed}=plan
    if(p.kind==='lesson'||p.kind==='eyes')return rest(plan,desk,p.kind==='eyes'?'read':desk.act)
    if(p.kind==='sleep')return rest(plan,bed)
    if(p.kind==='break')return recess(plan,p)
    if(p.kind==='night'){
      // The 22:00 curfew starts at the exits. Stagger the columns outdoors
      // so nobody waits in a classroom, gallery or staircase after the bell.
      const duration=Math.min(29.6*S,late.total/(speed+.29))
      const until=1320*S+duration*(1-.59*bias)
      return journey(plan,late,until-duration,until,false,null,bed)
    }
    if(p.kind==='back'){
      const until=870*S-1.4-slack*7
      const duration=Math.min(until-850*S,direct.total/speed)
      const depart=bed?Math.max(850*S,until-duration+bias*3):850*S+bias*38
      return journey(plan,direct,depart,until,true,bed,desk)
    }
    if(p.kind==='morning'){
      const until=455*S-2-slack*(meal?9:53)
      if(meal){
        const arrive=430*S+13*bias,leave=arrive+24+slack*7
        if(now<arrive)return journey(plan,after,Math.max(390*S,arrive-after.total/(speed+.19)),arrive,true,bed,meal)
        return journey(plan,lunch,leave,until,true,meal,desk)
      }
      if(sport?.act==='run'&&minute>=410){
        if(minute<430)return activity(plan)
        return journey(plan,sport.trip,430*S,455*S-2-9*slack,true,sport,desk)
      }
      const from=Math.max(390*S+93*bias,until-direct.total/speed+bias*42)
      return journey(plan,direct,from,until,true,bed,desk)
    }
    const start=p.from*S+1+bias*(p.kind==='lunch'?48:78)
    if(p.kind==='lunch'){
      const until=790*S-2-slack*19
      if(meal){
        const arrive=start+(until-start-43)*lunch.total/(lunch.total+after.total)
        if(now<arrive)return journey(plan,lunch,start,arrive,false,desk,meal)
        return journey(plan,after,arrive+43,until,false,meal,bed)
      }
      return journey(plan,direct,start,Math.min(until,start+direct.total/speed),false,desk,bed)
    }
    const until=1140*S-2-slack*31
    if(sport){
      const arrive=start+Math.min(126,sport.trip.total/(speed+.37)),depart=until-Math.min(132,sport.trip.total/(speed+.32))
      if(now<arrive)return journey(plan,sport.trip,start,arrive,false,desk,sport)
      if(now<=depart)return activity(plan)
      return journey(plan,sport.trip,depart,until,true,sport,desk)
    }
    const path=meal?lunch:direct,dest=meal||bed
    const duration=Math.min((until-start)*.411,path.total/speed)
    if(now<start+duration)return journey(plan,path,start,start+duration,false,desk,dest)
    return journey(plan,path,until-duration,until,true,dest,desk)
  }
  let minute=420,now=0,turn=1
  function sync(m,instant=false){
    minute=m;now=minute*S
    const p=at(m),delta=now-previous
    seek=instant||delta<0||delta>.45
    turn=Math.min(1,Math.max(0,delta)*11)
    previous=now
    // No incremental simulation to fast-forward. A direct seek and natural
    // progression at the same time select the same activities and paths.
    let hash=0
    occupied.clear()
    for(const plan of plans){
      const a=plan.a
      if(seek){a.avoidX=a.avoidZ=0;a.blocked=false}
      locate(plan,p)
      if(occupied.has(a))hash=(Math.imul(31,hash)+a.id+1)|0
    }
    if(seek||hash!==seatHash)version++
    seatHash=hash
  }
  sync(420,true)
  return {sync,occupied,get version(){return version}}
}
