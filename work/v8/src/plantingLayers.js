import * as T from 'three'
import {broadleaf} from './planting.js'

// Build four reusable tree silhouettes with the existing bark and leaf atlas.
// Never advance the campus layout generator here: paths and props depend on it.
function prototype(w,type,distant){
 const kit=Object.create(w)
 Object.assign(kit,{model:new T.Group(),frame:{x:0,z:0,a:0,c:1,s:0},parts:{},levelY:0,
   plan:null,buildingTree:true})
 kit.group(distant?'校界':'乔木')
 const x=13*type,z=7*type
 broadleaf(kit,x,z,5.4,4,type===3,!distant)
 const [g]=kit.finish().children
 return g.children.map(o=>{
   const geo=o.geometry.translate(-x,0,-z)
   if(o.material.name==='canopy'){
     const p=geo.attributes.position,n=geo.attributes.normal
     const radial=new T.Vector3(),v=new T.Vector3()
     for(let i=0;i<p.count;i++){
       radial.fromBufferAttribute(p,i);radial.y=(radial.y-6.64)*.52+.92;radial.normalize()
       v.fromBufferAttribute(n,i).lerp(radial,.64).normalize()
       n.setXYZ(i,v.x,v.y,v.z)
     }
   }
   return [geo,o.material]
 })
}

function blades(){
 const p=[],c=[],ix=[]
 // Bent, tapered blades with a shaded base. Local y weights wind displacement.
 for(let j=0;j<7;j++){
   const a=j*2.4,d=.021*Math.sqrt(j),h=.118-j*.007
   const x=Math.sin(a),z=Math.cos(a),w=.007+j*.0006,i=p.length/3
   for(let [y,b,r,t] of [[0,w,d,.41],[.58*h,w*.76,d+.014,.87],[h,0,d+.045,1.19]]){
     for(let side of y===h?[0]:[-1,1]){
       p.push(x*r+z*b*side,y,z*r-x*b*side)
       c.push(.169*t,.312*t,.043*t)
     }
   }
   ix.push(i,i+1,i+2,i+1,i+3,i+2,i+2,i+3,i+4)
 }
 const g=new T.BufferGeometry()
 g.setAttribute('position',new T.Float32BufferAttribute(p,3))
 g.setAttribute('color',new T.Float32BufferAttribute(c,3))
 g.setIndex(ix);g.computeVertexNormals()
 const n=g.attributes.normal
 for(let i=0;i<n.count;i++)n.setXYZ(i,n.getX(i)*.46,.87,n.getZ(i)*.46)
 return g
}
export function plantingLayers(w,model,touch){
 const group=new T.Group();group.name='校园 · 树木和草地'
 const stats={trees:0,clumps:0,patches:0},patches=[],beds=new Map(),groves=new Map()
 let state=47121
 function rand(){state=(Math.imul(state,1664525)+1013904223)>>>0;return state/4294967296}
 const trunk=new T.Object3D()
 for(const p of w.grove||[]){
   const far=p.far||!p.full
   const type=p.pink?3:Math.floor(rand()*3)
   const key=[type,+far,Math.floor(p.x/82),Math.floor(p.z/82)].join('/')
   if(!groves.has(key))groves.set(key,{type,far,list:[]})
   groves.get(key).list.push(p)
 }
 // Preserve the original plot order so seeded colours, scale and rotation
 // stay stable. Share one batch per prototype across all its plots.
 const templates=new Map(),frustum=new T.Frustum(),vp=new T.Matrix4()
 for(const {type,far,list} of groves.values()){
   const code=type+(far?4:0)
   if(!templates.has(code))templates.set(code,{type,far,trees:[]})
   const {trees}=templates.get(code)
   for(const {x,y,z,H,R} of list){
     trunk.position.set(x,y,z)
     trunk.rotation.y=rand()*6.283
     trunk.scale.set(R*.25,(H+R)/9.4,R*(.217+rand()*.052));trunk.updateMatrix()
     const tint=new T.Color().setHSL(.20+rand()*.078,.07+rand()*.096,.79+rand()*.15,T.LinearSRGBColorSpace)
     const sphere=new T.Sphere(new T.Vector3(x,y+(H+R)*.52,z),H*.56+R*1.65)
     trees.push({matrix:trunk.matrix.clone(),tint,sphere})
     stats.trees++
   }
 }
 for(const entry of templates.values()){
   const {type,far,trees}=entry
   entry.slots=[]
   entry.meshes=prototype(w,type,far).map(([g,m])=>{
     const mesh=new T.InstancedMesh(g,m,trees.length)
     mesh.name='乔木 · '+m.name
     mesh.castShadow=!far;mesh.receiveShadow=true
     // Instance bounds are tested below, including wind displacement.
     mesh.frustumCulled=false;group.add(mesh)
     return mesh
   })
 }
 function treesInView(camera){
   if(camera)frustum.setFromProjectionMatrix(vp.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse))
   for(const {trees,meshes,slots} of templates.values()){
     let count=0,dirty=false
     for(const tree of trees){
       if(camera&&!frustum.intersectsSphere(tree.sphere))continue
       if(slots[count]!==tree){
         slots[count]=tree;dirty=true
         for(const m of meshes){m.setMatrixAt(count,tree.matrix);m.setColorAt(count,tree.tint)}
       }
       count++
     }
     for(const m of meshes){
       m.count=count
       if(dirty){m.instanceMatrix.needsUpdate=true;m.instanceColor.needsUpdate=true}
     }
   }
 }
 treesInView(null)
 const paths=w.turfPaths||[]
 const a=new T.Vector3(),b=a.clone(),c=a.clone(),q=a.clone(),v=a.clone()
 // Scatter only over actual raised planting faces. Do not use the world
 // ground plane, football markings, lettering slopes or paths as seed beds.
 model.updateMatrixWorld(true)
 model.traverse(o=>{
   if(!o.isMesh||o.material.name!=='grass')return
   const west=o.name.includes('西校道'),lawn=o.name.includes('校友园草坪')
   if(!west&&!lawn&&!/东区连廊|东校道|聚清园|首层转角|庭园|进德广场|奥翔楼/.test(o.name))return
   const pos=o.geometry.attributes.position,ii=o.geometry.index?.array
   for(let i=0;i<(ii?.length||pos.count);i+=3){
     a.fromBufferAttribute(pos,ii?ii[i]:i).applyMatrix4(o.matrixWorld)
     b.fromBufferAttribute(pos,ii?ii[i+1]:i+1).applyMatrix4(o.matrixWorld)
     c.fromBufferAttribute(pos,ii?ii[i+2]:i+2).applyMatrix4(o.matrixWorld)
     const n=q.subVectors(b,a).cross(v.subVectors(c,a))
     if(a.y<.018||a.y>.52||n.y<.075||Math.abs(n.x)+Math.abs(n.z)>.0001)continue
     const count=Math.floor(n.y*.5*(touch?5:west?15:9)+rand())
     for(let j=0;j<count;j++){
       let u=rand(),t=rand();if(u+t>1){u=1-u;t=1-t}
       const x=a.x+u*(b.x-a.x)+t*(c.x-a.x),z=a.z+u*(b.z-a.z)+t*(c.z-a.z)
       if(lawn&&paths.some(path=>path.points.some(p=>(p.x-x)**2+(p.z-z)**2<path.radius)))continue
       if(lawn&&a.y<.06&&x>88.55&&x<94.55&&z>33.5&&z<38)continue
       const key=Math.floor(x/14)+'/'+Math.floor(z/14)
       if(!beds.has(key))beds.set(key,[])
       beds.get(key).push([x,a.y-.009,z])
     }
   }
 })
 const geo=blades(),mat=new T.MeshLambertMaterial({name:'turf',side:T.DoubleSide,vertexColors:true})
 for(const pts of beds.values()){
   const batch=new T.InstancedMesh(geo,mat,pts.length)
   batch.name='草簇';batch.receiveShadow=true;batch.userData.noBake=true
   pts.forEach(([x,y,z],i)=>{
     trunk.position.set(x,y,z);trunk.rotation.y=6.28*rand()
     const k=.61+.51*rand();trunk.scale.set(k,k*(.54+.63*rand()),k)
     trunk.updateMatrix();batch.setMatrixAt(i,trunk.matrix)
   })
   batch.computeBoundingSphere();batch.boundingSphere.radius+=.09
   group.add(batch);patches.push(batch);stats.clumps+=pts.length
 }
 stats.patches=patches.length
 model.add(group)
 return {stats,patches,treesInView,visible:0,update(camera,shadowPass){
   treesInView(shadowPass?null:camera)
   let visible=0
   for(const mesh of patches){
     const s=mesh.boundingSphere
     mesh.visible=camera.position.distanceToSquared(s.center)<(s.radius+35)**2
     if(mesh.visible)visible++
   }
   this.visible=visible
 }}
}
