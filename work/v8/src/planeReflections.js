import * as T from 'three'

// A single camera and a single, lazily allocated target. The pond and the
// washroom mirrors are mutually exclusive. Sample in linear scene space.
export function planeReflections(renderer,scene,model,sky,avatar,culling,uniforms,touch,people){
 const mirror=new T.PerspectiveCamera(),view=new T.Frustum(),vp=new T.Matrix4()
 const pond=new T.Box3(new T.Vector3(-14.54,.074,-14.54),new T.Vector3(14.54,.096,14.54))
 const panel=new T.Box3(),origin=new T.Vector3(),normal=new T.Vector3()
 const dest=new T.Vector3(),savedSky=new T.Vector3(),size=new T.Vector2()
 const plane=new T.Plane(),clip=new T.Vector4(),corner=new T.Vector4()
 const surfaces=[],hidden=[]
 model.traverse(o=>{if(o.isMesh&&['washMirror','water'].includes(o.material.name))surfaces.push(o)})
 // The four wings screen the pool from the rest of the campus. In the
 // secondary view draw their exteriors, not thousands of desks behind them.
 // Mirrors are enclosed by the tiled walls of their respective washrooms.
 const skipPond=model.children.filter(g=>g.userData.row||
   !/^(场地|聚清园|毕业季|天际线|进德楼|格物楼|致知楼|修业楼|[东西][南北])/.test(g.name)||
   /锦鲤|小办公室/.test(g.name))
 const skipEast=model.children.filter(g=>!g.name.startsWith('东北 · 走廊与卫生间'))
 const skipWest=model.children.filter(g=>!g.name.startsWith('西北 · 走廊与卫生间'))
 const lastView=new T.Matrix4(),lastProjection=new T.Matrix4()
 let lastFrame=-Infinity
 const {uPlanarMap:map,uProjection:projection,uPlane:mode}=uniforms
 let target
 function visible(cam){
   const {x,y,z}=cam.position,ax=Math.abs(x)
   const floor=Math.floor(y/4.05)
   const wash=ax>25.3&&ax<32.6&&z> -30.95&&z< -22.37&&floor>=0&&floor<6
   if(!wash&&(touch||y<.15||y>27||ax>32||Math.abs(z)>35||x*x+z*z>35*35))return 0
   view.setFromProjectionMatrix(vp.multiplyMatrices(cam.projectionMatrix,cam.matrixWorldInverse))
   if(wash){
     const a=(floor?26.7:28.8)*Math.sign(x),b=31.79*Math.sign(x)
     panel.min.set(Math.min(a,b),floor*4.05+1.18,-22.33)
     panel.max.set(Math.max(a,b),floor*4.05+2.62,-22.3)
     return view.intersectsBox(panel)?2:0
   }
   return view.intersectsBox(pond)?1:0
 }
 function reflect(cam,id){
   if(id===1){normal.set(0,1,0);origin.set(0,.085,0)}
   else {normal.set(0,0,-1);origin.set(0,0,-22.3285)}
   mirror.position.copy(cam.position).sub(origin).reflect(normal).add(origin)
   mirror.up.set(0,1,0).applyQuaternion(cam.quaternion).reflect(normal)
   mirror.lookAt(cam.getWorldDirection(dest).reflect(normal).add(mirror.position))
   mirror.updateMatrixWorld()
   mirror.near=cam.near;mirror.far=cam.far
   mirror.projectionMatrix.copy(cam.projectionMatrix)
   projection.value.multiplyMatrices(mirror.projectionMatrix,mirror.matrixWorldInverse)
   // Replace the near plane with the reflecting surface so the wall behind
   // the mirror and geometry under the water cannot occlude their images.
   plane.setFromNormalAndCoplanarPoint(normal,origin).applyMatrix4(mirror.matrixWorldInverse)
   clip.set(plane.normal.x,plane.normal.y,plane.normal.z,plane.constant)
   corner.set(Math.sign(clip.x)||1,Math.sign(clip.y)||1,1,1).applyMatrix4(cam.projectionMatrixInverse)
   const den=clip.dot(corner)
   if(den<.00001)return false
   clip.multiplyScalar(2/den)
   const p=mirror.projectionMatrix.elements
   p[2]=clip.x;p[6]=clip.y;p[10]=clip.z+1;p[14]=clip.w
   mirror.projectionMatrixInverse.copy(mirror.projectionMatrix).invert()
   return true
 }
 return {status:'off',update(cam){
   const id=visible(cam)
   // At rest the surface still ripples every frame. Reuse just the reflected
   // scene for up to 66 ms. Reproject immediately on motion, turning and zoom.
   const now=performance.now()
   if(id===1&&mode.value===1&&now-lastFrame<66&&cam.matrixWorld.equals(lastView)&&
      cam.projectionMatrix.equals(lastProjection))return
   mode.value=0;map.value=null;this.status='off'
   if(!id||!reflect(cam,id))return
   renderer.getDrawingBufferSize(size)
   const scale=Math.min(1,(touch?480:id===2?1024:640)/Math.max(size.x,size.y))
   const w=Math.max(2,Math.round(size.x*scale)),h=Math.max(2,Math.round(size.y*scale))
   if(!target)target=new T.WebGLRenderTarget(w,h,{
     type:!touch&&renderer.extensions.has('EXT_color_buffer_float')?T.HalfFloatType:T.UnsignedByteType
   })
   target.setSize(w,h)
   const previous=renderer.getRenderTarget(),shadows=renderer.shadowMap.needsUpdate,body=avatar.root.visible
   savedSky.copy(sky.position)
   try{
     const skip=id===1?skipPond:cam.position.x>0?skipEast:skipWest
     for(const g of skip)if(g.visible){hidden.push(g);g.visible=false}
     for(const s of surfaces)if(s.visible){hidden.push(s);s.visible=false}
     sky.position.copy(mirror.position)
     if(id===2)avatar.root.visible=true
     renderer.shadowMap.needsUpdate=false
     // The student renderer already selects walkers for the main camera.
     // Do not redraw the entire crowd through a single washroom or pond.
     for(const person of people){
       if(!person.visible)continue
       const {x,y,z}=person.position
       const inside=id===1?x*x+z*z<28*28:
         Math.abs(x-cam.position.x)<6&&Math.abs(y+1-cam.position.y)<2.4&&z< -22&&z> -33
       if(!inside){hidden.push(person);person.visible=false}
     }
     culling.clip(mirror)
     renderer.setRenderTarget(target)
     renderer.render(scene,mirror)
   }finally{
     renderer.setRenderTarget(previous)
     culling.reset()
     for(const s of hidden)s.visible=true
     hidden.length=0
     sky.position.copy(savedSky);avatar.root.visible=body
     renderer.shadowMap.needsUpdate=shadows
   }
   lastFrame=now;lastView.copy(cam.matrixWorld);lastProjection.copy(cam.projectionMatrix)
   map.value=target.texture;mode.value=id
   this.status=id===1?'pond':'mirror'
 }}
}
