import * as T from 'three'

// Build both the fixed bowls and the articulated actors from the same
// millimetre-scale contours. The animals keep their individual coat colours.
export function catShapes(w,rig,palette=['#dc853f','#9d4725','#303039','#fff5df','#a6bb72']){
  const floor=.069,tau=2*Math.PI,V=T.Vector3
  const [ginger,stripe,jet,cream,iris]=palette,ink='#201f25'
  const fur=[ginger,jet,cream]
  const tints=new Map()
  let frame=new T.Matrix4()
  function local(x,y,z,yaw,tilt,roll,draw){
    const parent=frame
    frame=parent.clone().multiply(new T.Matrix4().makeRotationFromEuler(
      new T.Euler(tilt,yaw,roll,'YXZ')).setPosition(x,y,z))
    draw()
    frame=parent
  }
  function emit(points,triangles,paint){
    const shape=new T.BufferGeometry()
    shape.setAttribute('position',new T.Float32BufferAttribute(points,3))
    shape.setIndex(triangles)
    shape.applyMatrix4(frame)
    shape.computeVertexNormals()
    const out=rig?[]:w.batch('plain').c, start=out.length
    if(!rig)w.add(shape,0,floor,0,.001,.001,.001,'#ffffff')
    for(let i=0;i<points.length;i+=3){
      const tone=typeof paint==='function'?paint(points[i],points[i+1],points[i+2],i/3):paint
      if(!tints.has(tone))tints.set(tone,new T.Color(tone))
      const c=tints.get(tone),y=shape.attributes.position.getY(i/3)
      const k=rig?255:255*(.68+.32*Math.min(1,y/53))
      out[start+i]=Math.round(c.r*k)
      out[start+i+1]=Math.round(c.g*k)
      out[start+i+2]=Math.round(c.b*k)
    }
    if(rig)rig.add(shape,out)
    shape.dispose()
  }
  // Horizontal contours describe a section through the haunch, shoulder,
  // cheek or rim. The same topology works along a leg or a curved tail.
  function rings(n,count,point,paint){
    const p=[],t=[]
    for(let j=0;j<count;j++)for(let i=0;i<n;i++){
      const a=i*tau/n
      p.push(...point(j,Math.cos(a),Math.sin(a)))
      if(j){
        const u=j*n+i,v=j*n+(i+1)%n
        t.push(u-n,u,v,v,v-n,u-n)
      }
    }
    const last=(count-1)*n
    for(let i=1;i<n-1;i++)t.push(0,i,i+1,last,last+i+1,last+i)
    emit(p,t,paint)
  }
  function profile(rows,paint,n=12){
    rings(n,rows.length,(j,c,s)=>{
      const [y,z,dx,dz,x=0]=rows[j]
      return [x+c*dx,y,z+s*dz]
    },paint)
  }
  function oval(x,y,z,dx,dy,dz,color,n=8){
    profile([[-.99,.12],[-.64,.77],[0,1],[.64,.77],[.99,.12]].map(
      ([height,r])=>[y+height*dy,z,dx*r,dz*r,x]),color,n)
  }
  function cord(rows,paint,n=6){
    const pos=rows.map(([x,y,z])=>new V(x,y,z))
    let u=new V(1,0,0)
    const axes=pos.map((p,j)=>{
      const d=pos[Math.min(pos.length-1,j+1)].clone().sub(pos[Math.max(0,j-1)]).normalize()
      if(Math.abs(d.dot(u))>.95)u.set(0,1,0)
      const v=u.clone().cross(d).normalize()
      u=d.clone().cross(v).normalize()
      return [u,v]
    })
    rings(n,rows.length,(j,c,s)=>{
      const [x,y,z,r]=rows[j],[a,b]=axes[j]
      return [x+r*(a.x*c+b.x*s),y+r*(a.y*c+b.y*s),z+r*(a.z*c+b.z*s)]
    },paint)
  }
  function face(k){
    const cap=(x,y,z)=>{
      if(y< -24||z>34&&Math.abs(x)<(k===1?13:6)-y*.37)return cream
      if(k===2)return x>2?jet:y>12||x< -24?ginger:cream
      if(k===1)return jet
      if(y>18&&z>0&&Math.abs(x)<8||y>22&&Math.abs(Math.abs(x)-23)<6)return stripe
      return y<0?'#edaa62':ginger
    }
    profile([[-45,6,19,22],[-34,6,48,41],[-18,1,65,53],[1,0,67,58],
      [18,-2,62,56],[33,-4,57,49],[43,-6,42,37],[51,-9,18,19]],cap,20)
    for(const s of [-1,1]){
      const coat=k===2?(s<0?ginger:jet):fur[k]
      // Curved, cupped ears. The inset is bounded by a narrow fur edge.
      rig.ear(s,()=>{
        profile([[-10,0,26,20],[12,-2,24,14],[39,-6,12,8],[56,-9,3,2]],coat,8)
        profile([[7,12,14,3],[17,10,15,4],[42,1,4,2],[48,-2,1,1]],'#dc9386',6)
      })
      rig.eye(s,()=>{
        oval(0,0,0,13.5,10.8,4.8,'#10161c',12)
        oval(0,-.3,2,11.8,9.3,4.4,iris,12)
        oval(0,0,5,4.8,9,2.3,'#0f1419',9)
        oval(-2.4,3.4,7.5,2.3,2.1,.9,'#ffffff',7)
        oval(2.9,-2.2,7.1,.95,.87,.4,'#f9f8df',6)
      })
      rig.lid(()=>cord([[-12,1,1,1],[-6,3.4,2,1.75],[1,4,2.6,1.9],[7,3,2,1.7],[12,1,1,.8]],'#281d20',6))
      oval(12*s,-19,51,19,15,16,cream)
      for(let j=-1;j<=1;j++)cord([
        [s*20,-19+j*4,64,1],[s*49,-19+j*8,68,.72],[s*(79+5*j),-24+j*16,64,.28]
      ],'#eee0cf',4)
      cord([[0,-24,66,1.1],[s*5,-27,64,1],[s*13,-26,62,.6]],'#6b473e',4)
      if(!k)for(const y of [-11,-2])
        cord([[s*61,y+3,21,3.6],[s*53,y,34,2.7],[s*45,y-2,42,.5]],stripe,4)
    }
    profile([[-20,68,2,2],[-12,66,9,5],[-9,64,7,3]],'#b76863',6)
    cord([[0,-19,67,1],[0,-25,65,1]],'#67403a',4)
  }
  function paw(x,z){
    oval(x,15,z,24,15,32,cream)
    for(let i of [-1,1])cord([[x+i*7,17,z+31,.6],[x+i*7,24,z+23,.8]],'#bfa78e',4)
  }
  return {local,profile,oval,cord,rings,face,paw}
}
export function campusCats(w){
  const {profile,local,cord}=catShapes(w)
  const cream='#fff5df'
  function bowl(food){
    const glaze=food?'#53908c':'#4388a8'
    profile([[1,0,79,79],[6,0,88,88],[19,0,94,94],[44,0,99,99],[50,0,100,100],
      [55,0,96,96],[52,0,90,90],[40,0,86,86],[16,0,73,73],[12,0,57,57]],
      (x,y,z,i)=>i>=5*20?cream:y===19?'#f2be74':glaze,20)
    if(food){
      profile([[12,0,69,69],[36,0,83,83],[48,0,55,55]],'#85502c',16)
      for(let j=0;j<82;j++){
        const a=2.4*j,r=Math.sqrt(j)*8.55
        local(r*Math.cos(a),49-r*.16+2*Math.sin(j),r*Math.sin(a),a,0,j*.67,()=>{
          profile([[-4,0,4,5],[0,0,8,7],[5,0,5,4]],['#c08546','#7c4627','#a46233','#d8a359'][j%4],4)
        })
      }
    }else{
      profile([[16,0,71,71],[40,0,85,85]],'#79bfc7',20)
      cord([[-49,41,44,1],[-26,41,59,2],[-9,41,61,1]],'#ecffff',4)
      cord([[41,41,-51,1],[57,41,-32,2],[64,41,-14,1]],'#d7f5fc',4)
    }
  }
  local(-145,0,115,0,0,0,()=>bowl(true))
  local(202,0,189,0,0,0,()=>bowl(false))
  for(const [x,z] of [[-214,194],[-130,254],[-193,210],[-56,209],[-73,203],[-40,156]])
    profile([[1,z,6,5,x],[5,z,8,6,x],[9,z,5,4,x]],'#9a5a2b',5)
}
