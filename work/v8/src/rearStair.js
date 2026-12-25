import {rear as p,rearLevel,stand} from './fieldPlan.js'

// Paired returns behind the commentary box. Both ends of the stairs are
// accessible at ground level. The inner landing joins the top concourse.
export function rearStair(world,side){
  // Mirror in v without reversing normals or changing the sign of the
  // elevation. Every flight, rail and collider comes from the same plan.
  const w=side>0?world:{
    obstacles:world.obstacles,
    box:(x,y,z,a,h,d,c,yaw,m)=>world.box(x,y,-z,a,h,d,c,-yaw,m),
    cyl:(x,y,z,...args)=>world.cyl(x,y,-z,...args),
    beam:(x,y,z,X,Y,Z,...args)=>world.beam(x,y,-z,X,Y,-Z,...args),
    tilt:(x,y,z,a,h,d,c,pitch,roll,m)=>world.tilt(x,y,-z,a,h,d,c,-pitch,roll,m),
    hit:(x,y,z,...args)=>world.hit(x,y,-z,...args)
  }
  const {left:L,mid:M,right:R,wall:A,start:B,end:C,tip:D,steps,run,rise}=p
  const shell='#e1ded2',white='#f3efe4',stone='#aaa69c',trim='#878980'
  const metal='#b9c0bf',shadow='#747a78'
  const box=(x,y,z,a,h,b,c=shell,m='mosaic')=>w.box(x,y,z,a,h,b,c,0,m)
  const solid=(x,y,z,a,h,b,cam=true)=>{
    w.hit(x,y,z,a,h,b,0,cam)
    w.obstacles.at(-1).noVault=true
  }
  const tube=(a,b,r=.029,col=metal)=>w.beam(...a,...b,r,col,10,'metal')
  const post=(x,y,z,from=.52,to=.977)=>{
    w.cyl(x,y+(from+to)/2,z,.026,.026,to-from,metal,10,'metal')
    w.cyl(x,y+from,z,.044,.044,.029,shadow,10,'brushed')
  }
  function rail(x,z,X,Z,y,Y=y,base=.555){
    const n=Math.ceil(Math.hypot(X-x,Z-z)/.96)
    for(const h of [.753,.987])tube([x,y+h,z],[X,Y+h,Z],h>.9?.036:.02)
    for(let i=0;i<=n;i++)post(x+(X-x)*i/n,y+(Y-y)*i/n,z+(Z-z)*i/n,base)
  }
  // Curved returns at the two stacked, projecting half-landings.
  function parapet(x,z,X,Z,h,round=false){
    const n=Math.hypot(X-x,Z-z)
    w.box((X+x)/2,h+.273,(Z+z)/2,n+.006,.546,.111,white,-Math.atan2(Z-z,X-x),'mosaic')
    w.box((X+x)/2,h+.552,(Z+z)/2,n+.008,.033,.126,stone,-Math.atan2(Z-z,X-x),'granite')
    if(round)for(const y of [.753,.987])tube([x,h+y,z],[X,h+y,Z],y>.9?.036:.02)
    else rail(x,z,X,Z,h)
  }
  const radius=.312
  function outerLanding(y){
    const z=D-radius
    box(M,y-.133,(C+z)/2,R-L,.266,z-C)
    box(M,y-.133,z+radius/2,R-L-radius*2,.266,radius)
    for(const s of [-1,1]){
      const x=M+s*((R-L)/2-radius)
      w.cyl(x,y-.133,z,radius,radius,.266,shell,24,'mosaic')
      parapet(x+s*radius,C,x+s*radius,z,y)
      let a=x+s*radius,b=z
      for(let i=1;i<=7;i++){
        const t=i*Math.PI/14,u=x+s*radius*Math.cos(t),v=z+radius*Math.sin(t)
        parapet(a,b,u,v,y,true)
        a=u;b=v
      }
    }
    parapet(L+radius,D,R-radius,D,y)
    box(M,y-.014,(C+D)/2,R-L-.166,.028,D-C-.161,'#b1ada3','granite')
    box(M,y-.01,C+.056,R-L-.152,.022,.114,stone,'granite')
    solid(M,y-.13,(C+D)/2,R-L,.26,D-C-.102)
  }
  // The mid-storey landing has barred openings towards the sprint lanes;
  // the bottom is a through passage and the highest landing opens to the seats.
  for(const i of [0,2,4]){
    const y=rearLevel(i),left=i===4?stand.back:L
    box((left+R)/2,y-.114,(A+B)/2,R-left,.223,B-A)
    box((left+R)/2,y-.019,(A+B)/2,R-left,.038,B-A,stone,'granite')
    if(i)solid((left+R)/2,y-.142,(A+B)/2,R-left,.284,B-A-.083)
    if(i===2){
      parapet(L,A,L,B,y)
      for(let j=0;j<=11;j++){
        const z=A+.049+(B-A-.098)*j/11
        box(L,y+1.699,z,.032,2.298,.023,metal,'metal')
      }
      solid(L,y+1.358,(A+B)/2,.09,2.748,B-A)
    }
    if(i){
      parapet(R,A,R,B,y)
      solid(R,y+.421,(A+B)/2,.12,.986,B-A)
    }
    if(i!==4){
      box(M,y+1.312,A,R-L,2.701,.163)
      box(M,y+.071,A+.084,R-L,.153,.023,trim,'granite')
      for(let x of [L+.232,R-.232]){
        box(x,y+2.459,A+.093,.182,.147,.118,shadow,'metal')
        box(x,y+2.443,A+.165,.151,.073,.047,'#fff3d6','light')
      }
    }
  }
  // Stop the unused half of the bottom and top openings, leaving only
  // the flight that actually meets the floor available for the turn.
  parapet(L,B,M,B,p.top)
  solid((L+M)/2,p.top+.486,B,M-L,.993,.097)
  box((M+R)/2,.544,B,R-M,.951,.093,white)
  solid((M+R)/2,.551,B,R-M,.991,.106)
  for(let j=0;j<10;j++)box(M+.063+j*(R-M-.126)/9,1.917,B,.024,1.826,.031,metal,'metal')
  // Four flights: the first and third climb towards Gewu, the other
  // two return towards the booth, on the outer side of the stairwell.
  for(let j=0;j<4;j++){
    const dir=j%2?-1:1,x=dir>0?(L+M)/2:(R+M)/2,side=dir>0?L:R
    const z=dir>0?B:C,Y=rearLevel(j),end=rearLevel(j+1),width=M-L
    if(dir>0)outerLanding(end)
    for(let i=0;i<steps;i++){
      const h=Y+(i+1)*rise,v=z+dir*(i+.5)*run
      box(x,h-.128,v,width-.024,.255,run+.001,white)
      box(x,h-.024,v,width-.048,.048,run+.006,stone,'granite')
      for(let k of [0,1])box(x,h-.001,v-dir*(run/2-.03-k*.022),width-.165,.004,.013,'#62635d','metal')
      if(!i||i===steps-1)box(x,h-.001,v+dir*.012,width-.173,.004,.043,'#e3bb64','paint')
      // Inset the overhead proxies so the player radius cannot snag
      // the second riser before the feet have reached the first.
      solid(x,h-.152,v,width-.05,.304,run-.112)
    }
    const angle=dir*Math.atan2(end-Y,C-B),len=Math.hypot(C-B,end-Y)
    w.tilt(x,(Y+end)/2-.178,(B+C)/2,width-.007,.27,len,shell,-angle,0,'mosaic')
    const h0=Y+rise*.55,h1=end+rise*.55
    w.tilt(side,(h0+h1)/2+.067,(B+C)/2,.129,.77,len+.08,white,-angle,0,'mosaic')
    w.tilt(side,(h0+h1)/2+.459,(B+C)/2,.146,.043,len+.08,stone,-angle,0,'granite')
    rail(side,z,side,z+dir*(C-B),Y,end,.486)
    rail(M-dir*.059,z,M-dir*.059,z+dir*(C-B),Y,end,.029)
  }
  // The half-landings and side guards must keep a player from stepping
  // across storeys. There is no solid hit box through the flights.
  for(const x of [L,R])solid(x,3.68,(B+D)/2,.113,7.36,D-B)
  solid(M,3.425,(B+C)/2,.102,6.85,C-B)
  solid(M,3.34,D,.12+(R-L),6.68,.118)
  solid(M,3.65,A,R-L,7.31,.143)
  for(const z of [B,C]){
    w.cyl(M,3.218,z,.047,.047,5.983,metal,10,'metal')
    for(let j=0;j<2;j++){
      const y=rearLevel(z===B?2*j:2*j+1)
      tube([M-.063,y+.981,z],[M+.063,y+.981,z],.044)
    }
  }
  // Piers, drip moulding and a set of bars folded back against the wall.
  for(const x of [L,R]){
    box(x,3.1,A+.031,.147,6.197,.183)
    for(let j=0;j<6;j++)box(x+.044*j*(x===L?1:-1),1.223,A+.174,.024,2.226,.023,metal,'metal')
    for(const h of [.171,.979,2.308])box(x+(x===L?.12:-.12),h,A+.174,.295,.034,.049,metal,'metal')
  }
  for(const i of [1,3]){
    const y=rearLevel(i)
    box(M,y-.297,D-.32,R-L-.28,.069,.083,'#969582','granite')
  }
}
