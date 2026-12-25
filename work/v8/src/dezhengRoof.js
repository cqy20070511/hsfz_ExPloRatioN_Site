import * as T from 'three'
const {sin,cos,PI}=Math
const silver='#c9cdd1'
export function dezhengRoof(w){
  // Local +Z points towards the school entrance. Carry the shallow bow of
  // the vestibule upwards into the curtain wall and its white tiled fascia.
  const radius=24.2,arc=15.6
  for(let j=0;j<24;j++){
    const angle=(j-11.5)*arc/(24*radius)
    w.at(radius*sin(angle),.82+radius*(cos(angle)-cos(arc/2/radius)),angle,()=>{
      w.box(0,22.61,0,.663,1.39,.326,'#fafafb',0,'ceramic')
      w.box(0,23.275,0,.67,.109,.369,'#f9faf9',0,'paint')
      w.box(0,14.912,0,.66,14.014,.15,j%5===3?'#244e91':'#2865ae',0,'glass')
      if(j%2)w.box(.322,14.912,.082,.025,14.014,.024,'#627c9e')
      for(let k=0;k<9;k++)w.box(0,21.51-1.586*k,.081,.663,.027,.027,'#728699')
      for(const y of [23.568,24.493,25.378])
        w.box(0,y,-.094,.68,.061,.064,silver,0,'steel')
      if(j%2===0){
        w.box(0,24.286,-.094,.064,2.234,.077,silver,0,'steel')
        w.beam(0,23.22,-.816,0,25.277,-.106,.037,silver,6,'metal')
      }
    })
  }
  // Individual letters follow the frame rather than a flat background sign.
  Array.from('托起明天的太阳').forEach((ch,i)=>{
    const a=(i-3)*1.89/radius
    w.at(radius*sin(a),.82+radius*(cos(a)-cos(arc/2/radius)),a,()=>{
      w.sign(ch,.023,24.476,.067,1.913,2.71,'#f2e2c8')
      w.sign(ch,0,24.51,.101,1.897,2.697,'#ac2421')
    })
  })
  for(const x of [6.12,6.82])w.cyl(x,24.777,-.091,.017,.028,3.044,silver,6,'metal')
}

// A sparse crown of pink flower sprays on long irregular limbs. The petal
// clusters use the same alpha-tested atlas as the rest of the campus.
export function dezhengBlossoms(w){
  const plane=new T.PlaneGeometry(),uv={x:.5,y:.25,w:.25,h:.25}
  const branch=(p,q,r)=>w.beam(...p,...q,r,'#574438',7)
  w.at(5.95,12.6,0,()=>{
    const stem=[[0,0,0],[.12,4.4,-.14],[-.39,7.43,.05],[-.21,9.814,-.34],[.24,11.066,.19]]
    for(let j=1;j<stem.length;j++)branch(stem[j-1],stem[j],.285-j*.05)
    w.hit(0,2,0,.517,4,.517)
    for(let i=0;i<12;i++){
      const a=2.4*i,p=stem[2+i%3],L=2.44+1.25*sin(i*1.8)
      const q=[p[0]+L*cos(a)*.68,p[1]+1.18,p[2]+L*sin(a)*.84]
      branch(p,q,.078)
      for(let j=-2;j<=2;j++){
        const b=a+j*.46
        const tip=[q[0]+(1.44+.233*j)*cos(b),q[1]+1.97+.78*cos(i+j),q[2]+1.422*sin(b)]
        branch(q,tip,.036)
        for(let k=0;k<6;k++){
          const ang=k*2.398+i,t=.37+k*.125
          const base=q.map((v,l)=>v+t*(tip[l]-v))
          const end=[base[0]+cos(ang)*.45,base[1]+.21+.152*sin(k),base[2]+sin(ang)*.396]
          branch(base,end,.013)
          for(let m=0;m<2;m++){
            const rot=new T.Quaternion().setFromEuler(new T.Euler(.54+m*1.13,0,k*.612+j))
            w.add(plane,...end,.53,.524,.58,k%3?'#ff82b5':'#ffc2d7',ang,'canopy',rot,uv)
          }
        }
      }
    }
  })
}
