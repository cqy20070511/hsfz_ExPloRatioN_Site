import * as T from 'three'

// Capture the same local frame and plan scaling as World.add before batching.
export function registerClock(w,x,y,z,large=false){
  const {frame:f,plan}=w
  let X=f.x+f.c*x+f.s*z,Z=f.z-f.s*x+f.c*z
  if(plan){
    X=plan.x+(X-plan.x)*plan.k
    Z=plan.z+(Z-plan.z)*plan.k
  }
  w.clocks??=[]
  w.clocks.push({name:w.name,x:X,y:y+(w.levelY||0),z:Z,angle:f.a,large})
}
export function wallClocks(scene,w){
  const hands=[]
  for(const center of w.clocks){
    const {name,x,y,z,angle,large}=center
    const floors=w.copies.find(g=>g.name===name)?.floors??[1]
    const specs=large?[[.828,.038,.065,0x4994ff],[1.19,.112,.045,0x41e09a],[1.334,.167,.024,0xfd3432]]:
      [[.12,.006,.009,0x202833],[.159,.011,.006,0x202833],[.173,.017,.003,0xc04c36]]
    for(const floor of floors)specs.forEach(([length,depth,r,color],i)=>{
      const anchor=new T.Matrix4().makeRotationY(angle)
      anchor.setPosition(x+Math.sin(angle)*depth,y+(floor-1)*4.05,z+Math.cos(angle)*depth)
      hands.push({anchor,color,length,tail:large?.157:.015,r,i})
    })
  }
  const mesh=new T.InstancedMesh(new T.CylinderGeometry(1,1,1,8),new T.MeshBasicMaterial(),hands.length)
  mesh.name='校园时针 · 格物楼与课室'
  mesh.frustumCulled=false
  hands.forEach(({color},i)=>mesh.setColorAt(i,new T.Color(color)))
  scene.add(mesh)
  const rot=new T.Matrix4(),pos=new T.Matrix4(),size=new T.Matrix4()
  let last=-1
  return minute=>{
    const step=Math.floor(minute*60)
    if(last===step)return
    last=step
    hands.forEach(({anchor,length,tail,r,i},id)=>{
      const a=2*Math.PI*(i===0?minute/720:i===1?minute/60:minute%1)
      rot.makeRotationZ(-a).premultiply(anchor)
      pos.makeTranslation(0,(length-tail)/2,0);size.makeScale(r,length+tail,r)
      mesh.setMatrixAt(id,rot.multiply(pos).multiply(size))
    })
    mesh.instanceMatrix.needsUpdate=true
  }
}