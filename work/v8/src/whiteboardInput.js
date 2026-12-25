import {W,H} from './whiteboardArt.js'

const clamp=(n,min,max)=>Math.min(max,Math.max(min,n))

// Pointer positions are always converted through the displayed canvas, so a
// saved stroke stays in register after a pinch, rotation or desktop resize.
export function boardInput(root,art,doc,settings,editText){
  const stage=root.querySelector('.wbStage'),frame=stage.querySelector('.wbFrame')
  const cursor=stage.querySelector('.wbCursor')
  const button=key=>root.querySelector('[data-action="'+key+'"]')
  const fingers=new Map()
  let zoom=1,dx=0,dy=0,drag=null,pinch=null
  function layout(){
    if(!root.open)return
    const a=stage.clientWidth,b=stage.clientHeight
    const scale=Math.max(.01,Math.min((a-30)/W,(b-30)/H))*zoom
    const w=W*scale,h=H*scale
    const limitX=Math.max(0,(w-a+30)/2),limitY=Math.max(0,(h-b+30)/2)
    dx=clamp(dx,-limitX,limitX);dy=clamp(dy,-limitY,limitY)
    frame.style.width=w+'px';frame.style.height=h+'px'
    frame.style.transform='translate('+((a-w)/2+dx)+'px,'+((b-h)/2+dy)+'px)'
    button('fit').textContent=Math.round(zoom*100)+'%'
    button('out').disabled=zoom<=1
    button('in').disabled=zoom>=6
    cursor.hidden=true
  }
  const resize=new ResizeObserver(layout)
  resize.observe(stage)
  function center(x,y){
    const r=stage.getBoundingClientRect()
    return {x:x-r.left-r.width/2,y:y-r.top-r.height/2}
  }
  function change(factor,anchor={x:0,y:0},next=anchor){
    const old=zoom
    zoom=clamp(zoom*factor,1,6)
    dx=next.x+(dx-anchor.x)*zoom/old
    dy=next.y+(dy-anchor.y)*zoom/old
    layout()
  }
  function fit(){dx=dy=0;zoom=1;layout()}
  button('fit').onclick=fit
  button('in').onclick=()=>change(1.5)
  button('out').onclick=()=>change(1/1.5)
  stage.onwheel=e=>{
    e.preventDefault()
    if(!drag)change(Math.exp(-clamp(e.deltaY,-200,200)*.0028),center(e.clientX,e.clientY))
  }
  function pixel(e){
    const r=art.canvas.getBoundingClientRect()
    const x=Math.round((e.clientX-r.left)*W/r.width),y=Math.round((e.clientY-r.top)*H/r.height)
    return {x:clamp(x,0,W),y:clamp(y,0,H),inside:x>=0&&y>=0&&x<=W&&y<=H}
  }
  function showCursor(e){
    const {tool,sizes}=settings
    cursor.hidden=e.pointerType==='touch'||fingers.size>1||!['pen','erase'].includes(tool)||!pixel(e).inside
    if(cursor.hidden)return
    const size=sizes[tool]*art.canvas.getBoundingClientRect().width/W,r=stage.getBoundingClientRect()
    cursor.style.width=cursor.style.height=size+'px'
    cursor.style.transform='translate('+(e.clientX-r.left-size/2)+'px,'+(e.clientY-r.top-size/2)+'px)'
  }
  stage.onpointerleave=()=>cursor.hidden=true
  stage.oncontextmenu=e=>e.preventDefault()
  function twoFingers(){
    const [a,b]=fingers.values()
    return {distance:Math.max(1,Math.hypot(a.x-b.x,a.y-b.y)),x:(a.x+b.x)/2,y:(a.y+b.y)/2}
  }
  function abortDrag(){
    if(drag?.op||drag?.moving)art.replay(doc.ops)
    drag=null;cursor.hidden=true
  }
  function cancel(){abortDrag();pinch=null;fingers.clear()}
  stage.onpointerdown=e=>{
    if(e.button!==0||!art.ready||fingers.size>=2)return
    e.preventDefault()
    stage.setPointerCapture(e.pointerId)
    const pos=center(e.clientX,e.clientY)
    fingers.set(e.pointerId,pos)
    if(fingers.size===2){
      abortDrag();pinch=twoFingers();return
    }
    const p=pixel(e),{tool,color,sizes}=settings
    drag={tool:p.inside?tool:'hand',start:p,pos,dx,dy}
    if(drag.tool==='text'){
      drag.index=art.hitText(doc.ops,p.x,p.y)
      if(drag.index>=0)drag.box=art.box(doc.ops[drag.index])
    }
    if(drag.tool==='pen'||drag.tool==='erase'){
      drag.op={kind:tool,size:sizes[tool],points:[p.x,p.y]}
      if(tool==='pen')drag.op.color=color
      art.ink(drag.op)
    }
    showCursor(e)
  }
  function addPoint(e){
    const {op}=drag,{x,y}=pixel(e),points=op.points,n=points.length
    if(x===points[n-2]&&y===points[n-1])return
    points.push(x,y)
    art.ink(op,n-2)
  }
  function move(e){
    showCursor(e)
    if(!fingers.has(e.pointerId))return
    const pos=center(e.clientX,e.clientY)
    fingers.set(e.pointerId,pos)
    if(pinch&&fingers.size===2){
      const next=twoFingers()
      change(next.distance/pinch.distance,pinch,next);pinch=next
    }else if(drag){
      const x=pos.x-drag.pos.x,y=pos.y-drag.pos.y
      if(drag.tool==='hand'){
        dx=drag.dx+x;dy=drag.dy+y;layout()
      }else if(drag.tool==='text'){
        if(!drag.box||(!drag.moving&&Math.hypot(x,y)<4))return
        const pt=pixel(e),{box,start,index}=drag
        const label={...doc.ops[index],x:clamp(Math.round(box.x+pt.x-start.x),0,W),
          y:clamp(Math.round(box.y+pt.y-start.y),0,H)}
        drag.moving=doc.ops.slice()
        drag.moving[index]=label
        art.replay(drag.moving)
      }else{
        for(const sample of e.getCoalescedEvents?.()||[])addPoint(sample)
        addPoint(e)
      }
    }
  }
  stage.onpointermove=move
  stage.onpointerup=e=>{
    if(!fingers.has(e.pointerId))return
    move(e);fingers.delete(e.pointerId)
    if(pinch){
      // Do not drop a dot when either finger lifts after zooming.
      pinch=null
      if(fingers.size)drag={tool:'hand',pos:fingers.values().next().value,dx,dy}
      return
    }
    const action=drag
    drag=null
    if(action?.op)doc.commit([...doc.ops,action.op])
    if(action?.moving)doc.commit(action.moving)
    else if(action?.tool==='text')editText(action.start,action.index)
  }
  stage.onlostpointercapture=stage.onpointercancel=e=>{if(fingers.has(e.pointerId))cancel()}
  return {cancel,fit,change,get busy(){return !!fingers.size}}
}
