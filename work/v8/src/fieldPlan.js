// The campus directory has north up. u points to the stand, v to the gym.
export const fieldAngle=.69,laneWidth=1.22,laneCount=6,kerb=36.57
const c=Math.cos(fieldAngle),s=Math.sin(fieldAngle)
export const campusPoint=(u,v)=>[4+u*c-v*s,-140+u*s+v*c]
export const fieldPoint=(x,z)=>[(x-4)*c+(z+140)*s,(z+140)*c-(x-4)*s]
export const northRoad=[[56,-40],[56,-70],[59.2,-96],[72,-108],[84.5,-128],[87,-141],[87,-160],[84.5,-182],[84,-226.65]]
export const westRoad=[[-56,-40],[-53,-63],[-52.3,-69],[-55.1,-73],[-61,-78],[-68,-84],[-80,-91],[-101.93,-92.22]]
export const scienceWalk=[[-59,-61],[12,-61],[34,-65],[56,-66],[103,-66]]
export const stand={front:51.7,deck:3.15,first:53.75,tread:.74,rise:.31,rows:10,back:63.25,
  half:40,stair:49.5,start:18.4,end:13,landing:10.6,steps:18,aisles:[-14.6,0,14.6],aisleWidth:1.6}
// Continuous from the west sideline, around the bend and along the
// sprint apron to the stand. No pedestrian gates in the field fence.
export const northFence=Array.from({length:32},(_,i)=>{
  const angle=(36-i)*Math.PI/36
  return [46.2*Math.cos(angle),-42-46.2*Math.sin(angle)]
})
const [cornerU,cornerV]=northFence.at(-1)
for(let i=1;i<=3;i++)northFence.push([cornerU+(52.2-cornerU)*i/3,cornerV])
for(let i=1;i<=5;i++)northFence.push([52.2,cornerV-(stand.half+cornerV)*i/5])

// In the stand frame, +v runs towards Gewu. Two switchbacks share the
// same footprint. A near landing connects the covered lanes, intermediate
// floor and upper walkway at three different heights.
const topRow=stand.deck+stand.rows*stand.rise
export const rear={left:stand.back,right:65.57,wall:15.2,start:16.63,end:19.06,tip:20.36,
  steps:9,base:.069,top:topRow}
rear.mid=(rear.left+rear.right)/2
rear.run=(rear.end-rear.start)/rear.steps
rear.rise=(topRow-rear.base)/(4*rear.steps)
export const rearLevel=i=>rear.base+i*rear.steps*rear.rise
export function onRearStair(u,v){
  return u>=rear.left&&u<=rear.right&&v>=rear.wall&&v<=rear.tip
}
function stairFloor(u,v,prev){
  const p=rear
  // Pick the closest reachable flight. Looking down from the upper
  // landing must never select the overlapping stairs one floor below.
  const outward=u<p.mid
  let step=0
  if(v>=p.end)step=p.steps
  else if(v>p.start)step=outward?Math.ceil((v-p.start)/p.run)
    :p.steps+Math.ceil((p.end-v)/p.run)
  const base=p.base+step*p.rise,storey=p.steps*2*p.rise
  return base+storey*Math.max(0,Math.min(step?1:2,Math.round((prev-base)/storey)))
}

export function standHeight(x,z,prev){
  if(z> -65||x<14||x>84)return
  const [u,v]=fieldPoint(x,z),a=Math.abs(v),p=stand
  if(onRearStair(u,a))return stairFloor(u,a,prev)
  if(a>p.half||u<p.stair||u>p.back)return
  if(u<p.front){
    if(a<p.landing||a>p.start)return
    const n=Math.min(p.steps,Math.ceil(p.steps*(p.start-a)/(p.start-p.end)))
    const h=.069+(p.deck-.069)*n/p.steps
    return prev>=h-.36?h:.069
  }
  if(prev<p.deck-.36)return .069
  if(u<p.first)return p.deck
  const sub=p.aisles.some(t=>Math.abs(t-v)<p.aisleWidth/2)?2:1
  return p.deck+p.rise*Math.min(p.rows,(1+Math.floor((u-p.first)*sub/p.tread))/sub)
}
