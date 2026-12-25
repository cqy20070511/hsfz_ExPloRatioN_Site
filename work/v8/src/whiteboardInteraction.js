import {Raycaster,Vector3} from 'three'
import {roomAt,rise} from './plan.js'
import {whiteboardEditor} from './whiteboardEditor.js'
import {storageKey} from './whiteboardDocument.js'

export function whiteboardInteraction({w,model,p,panel,toast,mv}){
  const {art,material,ready}=w.whiteboard403
  // The isolated material has a single quad, already transformed by withRoom.
  const mesh=model.getObjectByProperty('material',material)
  mesh.geometry.computeBoundingSphere()
  const point=mesh.geometry.boundingSphere.center.clone()
  const pin=point.clone()
  pin.y-=.37 // Mark the pen tray rather than covering handwriting.
  const normal=new Vector3().fromBufferAttribute(mesh.geometry.attributes.normal,0)
  const direction=new Vector3(),ray=new Raycaster()
  let editor,dirty=false
  const finish=()=>panel('')
  function init(){
    editor??=whiteboardEditor(art,{finish,changed:()=>dirty=true})
    return editor
  }
  function refresh(){
    if(dirty){material.map.needsUpdate=true;dirty=false}
  }
  ready.then(ok=>{
    if(!ok)return
    try{if(localStorage.getItem(storageKey)){init();refresh()}}catch{}
  })
  function nearby(yaw){
    if(Math.abs(p.y-(3*4.05+rise))>.32||p.x<0)return false
    const dx=point.x-p.x,dz=point.z-p.z,d=Math.hypot(dx,dz)
    if(d>2.5||roomAt(p.x,p.z)!==2||dx*normal.x+dz*normal.z>=-.08)return false
    if(yaw!=null&&(dx*Math.sin(yaw)-dz*Math.cos(yaw))<d*.37)return false
    direction.set(dx,0,dz).normalize()
    return mv.limit(p.x,p.y+1.62,p.z,direction,d)>=d-.2
  }
  function open(){
    if(art.ready)panel('whiteboard')
    else toast('白板照片还没载入，请稍后再试')
  }
  return {
    point,pin,nearby,open,show:()=>init().show(),
    close(){editor.close();refresh()},
    tap(e,cam){
      if(!nearby())return false
      const box=e.currentTarget.getBoundingClientRect()
      ray.setFromCamera({x:2*(e.clientX-box.left)/box.width-1,y:1-2*(e.clientY-box.top)/box.height},cam)
      if(!ray.intersectObject(mesh,false).length)return false
      open()
      return true
    }
  }
}
