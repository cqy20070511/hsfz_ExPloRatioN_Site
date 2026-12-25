import * as T from 'three'
import {tree,palm,bench} from './grounds.js'
import {plantBed} from './planting.js'
import {plazaStage,stageX,stageZ} from './plazaStage.js'

const pi=Math.PI,H=pi/2,white='#fff4df',red='#b84f30',edge='#b2afa6'
function strip(w,x,z,a,d,color='#c4beb2',high=.055,mat='stone'){
  w.box(x,high-.036,z,a,.072,d,color,0,mat)
}
function hedge(w,x,z,len,turn=0,flowers=false){
  w.at(x,z,turn,()=>{
    const n=Math.ceil(len/.49)
    w.box(0,.129,0,len,.23,.88,flowers?'#975e50':edge,0,'granite')
    w.hit(0,.297,0,len,.495,.82,0,false)
    w.box(0,.237,0,len-.13,.045,.745,'#564738')
    for(let i=0;i<n;i++){
      const u=len*((i+.5)/n-.5),h=.19+w.rand()*.08
      w.bush(u,.36,0,.43,h,.39,i%3?'#668244':'#4f7038')
      if(flowers)for(let j=-1;j<=1;j++)w.bush(u+j*.158,.514+w.rand()*.093,w.rand()*.41-.207,
        .119,.092,.109,w.pick(['#d55277','#db4484','#ed96ab','#be315a']))
    }
  })
}
function garden(w){
  // Keep the dormitory cross path and the northward branch to the dining hall open.
  strip(w,75.46,-34,32.02,3.72,'#c5b7a6')
  strip(w,68.46,-38.6,2.26,5.62)
  strip(w,87.77,-38.65,2.18,5.75)
  strip(w,70,-27.21,2.02,10.02)
  strip(w,75.4,-30.2,32.11,1.81)
  strip(w,56,-37.22,6.6,6.16,'#8b8c89',.038)
  // Terrace, white posts and the hip roof of the pavilion behind the stage.
  w.at(70,-29.14,0,()=>{
    strip(w,0,0,5.19,5.19,'#afa493',.059)
    strip(w,0,0,4.99,4.99,'#e9dcc6',.067)
    for(const s of [-1,1])for(const t of [-1,1]){
      w.cyl(s*1.956,1.559,t*1.956,.145,.164,2.984,white,16,'tiles')
      w.hit(s*1.956,1.5,t*1.956,.32,3,.32)
      for(const y of [.18,2.776])w.cyl(s*1.956,y,t*1.956,.203,.216,.21,white,16)
    }
    w.box(0,3.005,0,5.35,.182,5.35,white)
    w.box(0,3.126,0,5.53,.086,5.53,white)
    for(let j=0;j<4;j++)w.at(0,0,j*H,()=>{
      w.box(0,2.884,1.956,4.81,.148,.277,white)
      for(let i=-6;i<=6;i++)w.box(.404*i,2.969,2.368,.104,.118,.493,white)
      for(let s of [-1,1])w.beam(1.957*s,2.365,1.957,1.373*s,2.94,1.957,.061,white)
      const g=new T.BufferGeometry()
      g.setAttribute('position',new T.Float32BufferAttribute([-2.748,3.17,2.748,2.748,3.17,2.748,0,4.43,0],3))
      g.computeVertexNormals()
      w.add(g,0,0,0,1,1,1,red)
      for(let k=-15;k<=15;k++){
        const x=k*.172
        w.beam(x,3.176,2.76,x,4.43-.457*Math.abs(x),Math.abs(x),.053,k%3?'#d57349':'#c05c39',7)
      }
      w.beam(-2.785,3.221,2.785,0,4.484,0,.097,'#db8253',9)
    })
    w.cyl(0,4.521,0,.042,.157,.19,red)
    w.cyl(0,2.885,0,.221,.216,.094,'#ffe5ad',16,'light')
    w.lamps.push([70,-29.14,2.81])
  })
  // The vine-clad trunk stands behind the offset between the two stone leaves.
  tree(w,stageX+.42,stageZ+1.46,5.46,false,true)
  for(let k=0;k<61;k++){
    const a=k*2.41
    w.bush(stageX+.42+.383*Math.sin(a),.65+k*.111,stageZ+1.46+.393*Math.cos(a),.267,.426,.282,
      ['#487032','#416f43','#708f41','#547e36'][k%4])
  }
  for(const [x,z,h] of [[75.54,-38.63,11.3],[73.75,-37.22,12.55],[77.3,-37.72,10.88],[84.42,-38.03,12.21],[85.65,-29.1,11.39],[63.62,-37.11,10.4]])palm(w,x,z,h)
  for(const [x,z,r] of [[64,-27,4.6],[74.64,-26.57,3.51],[80.64,-26.8,4.93],[89.35,-39,3.04],[61.32,-39.51,3.12]])tree(w,x,z,r,false,false)
  hedge(w,64.14,-36.71,5.1,0,true)
  hedge(w,78.47,-36.87,6.6)
  hedge(w,86.53,-38.57,4.17,H)
  hedge(w,80.7,-28.94,7.2,0,true)
  bench(w,78.5,-31.88,0)
  for(let x of [65,82])plantBed(w,x,.028,-38.6,1.44,1.18,76,8)
}
function paths(w){
  // West to east view: stair entrance, the asphalt crossing, tree forecourt,
  // granite dance floor, then the sheltered walk by the dormitory.
  strip(w,51.09,-51.9,3.17,20.8,'#cdc1ac',.034)
  strip(w,61.15,-51.77,3.72,22.55)
  strip(w,75.18,-61.83,32.58,2.35,'#c2b5a5',.058)
  strip(w,65.5,-51.48,5,3.9,'#d9cab5')
  strip(w,86.33,-67.55,10.46,9.54,'#bfbab1',.051)
  // Return the kerb into the forecourt at both exposed corners.
  for(let s of [-1,1]){
    w.box(91.45,.065,-70+s*2.35,9.16,.007,.09,'#8e8983',0,'granite')
    w.box(86.88,.065,-70+s*3.8,.095,.007,2.91,'#8e8983',0,'granite')
  }
  strip(w,84.77,-85.86,7.34,27.08,'#c3bdb0',.052)
  for(const x of [51.97,59.85]){
    for(let z=-61;z< -42;z+=1.1){
      w.box(x,.047,z,.143,.028,1.082,edge,0,'granite')
    }
  }
  // Link the booth to the edge of the square, with the long side left open.
  strip(w,67.01,-55.52,1.43,2.13,'#cec1ad',.059)
  for(const [x,z,r] of [[64.18,-60.49,4.02],[61.98,-55,3.47],[61.96,-45.75,4.6],[51.07,-57.26,3.6],
    [50.85,-47.7,4.09],[63.6,-70.5,4.01],[69.73,-70.51,4.51],[76.33,-70.68,4.39],[82.49,-95.38,3.39]]){
    const ground=z<-68?.048:.059
    strip(w,x,z,1.65,1.65,edge,ground+.003,'granite')
    strip(w,x,z,1.43,1.43,'#665542',ground+.009,'stone')
    tree(w,x,z,r,false,true)
    plantBed(w,x,ground+.022,z,.71,.71,22)
  }
  for(const x of [63.6,69.73,76.33]){
    // Low masonry ledge facing the dance floor. Keep both corners open.
    w.box(x,.237,-69.61,5.32,.426,.581,'#856356',0,'tiles')
    w.box(x,.46,-69.61,5.4,.063,.64,'#aa8974',0,'granite')
    w.hit(x,.26,-69.61,5.38,.46,.622)
    for(let k=-2;k<=2;k++)w.seat(x+k*.961,.491,-69.53,0,'树下石凳')
  }
  for(const [x,z,len] of [[62.68,-47.69,6.06],[62.68,-57.01,4.98],[90.85,-56.99,6.01],[90.85,-39.41,4.78]])hedge(w,x,z,len,H)
  for(const [x,z] of [[62,-43],[69.73,-67.23],[76,-44.77],[87,-59]])plantBed(w,x,.075,z,2.02,1.32,17,9)
  for(const s of [-1,1])w.box(75.59,.046,-66+s*2.954,31.67,.008,.13,'#847d78',0,'granite')
  w.box(81.36,.057,-85.23,.16,.016,25.66,'#484649')
  for(let i=0;i<128;i++)w.box(81.36,.068,-72.53-i*.199,.154,.011,.041,'#807d73',0,'metal')
}
function gardenEast(w){
  // Jufang garden, between the corridor and the outdoor tables.
  strip(w,106.7,-54.22,20.45,2.84)
  strip(w,105,-49.81,3.26,20.25)
  strip(w,106.66,-45.63,20.58,3.78,'#ddcebd')
  strip(w,111.13,-56.01,11.57,1.58)
  strip(w,106.67,-41.48,20.57,4.57)
  for(const [x,z,dx,dz] of [[100,-49.2,6.57,5.22],[111.23,-49.41,8.9,5.62],[100,-59.26,6.32,6.83]]){
    strip(w,x,z,dx,dz,edge,.111)
    strip(w,x,z,dx-.24,dz-.24,'#8cac56',.122,'grass')
    tree(w,x,z,3.49,false,false)
    hedge(w,x,z-dz*.5+.53,dx-.44,0,true)
    for(let s of [-1,1])w.bush(x+s*(dx*.5-.87),.44,z+.79,.832,.69,.861,'#5e7a3c')
    plantBed(w,x,.135,z+1.75,dx*.45,.34,60)
  }
  bench(w,101.02,-52.36,pi)
  bench(w,111.27,-52.64,pi)
}
export function eastSquare(w){
  const seed=w.seed
  w.seed=7317284
  plazaStage(w)
  w.group('文艺小广场 · 树下与亭廊')
  garden(w);paths(w)
  w.group('师生食堂 · 聚芳园')
  gardenEast(w)
  w.seed=seed
}
