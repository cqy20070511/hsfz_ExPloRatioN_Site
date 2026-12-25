import * as T from 'three'
import {student} from './students.js'

const {sin,cos,abs,PI,max,min,hypot}=Math
const sides=[-1,1], deck=1.195, plan=.79, white=0xf7f4ef, ink=0x232635
const blue=0x2258aa, green=0x0b8a69, denim=0x6685a4
const shirts=[0x222433,0x353745,0x393a40,0x272734,0x161f2e,0x666a79,0x938f95,0xe9e5de,0xefece7,
  0xfff9eb,0xfff7ea,0xd5d8d7,0xa2b8c9,0x748aab,0xb39176,0x65494c,0x9bb5a7,0xf0c5be,0xe7c36d]
const slacks=[0x20202a,0x292b39,0x262733,0x373944,0x524844,0x3b4b65,denim,0x9bb4c5,0xcab9aa]
const skins=[0xe8ae8d,0xf0c1a3,0xf6c8ab,0xdba182,0xeeba99,0xe4aa8a]
const hairs=[0x27232c,0x26232a,0x34282a,0x282331,0x42312f,0x2c2732]
const mix=(a,b,t)=>a+(b-a)*t
const between=(a,b,t)=>[mix(a[0],b[0],t),mix(a[1],b[1],t),mix(a[2],b[2],t)]

// The apron is a scaled architectural plan. Build each person in metres,
// applying the inverse plan scale only after posing them about their hips.
export function festivalAlumni(root){
  let seed=441225
  const random=()=>((seed=Math.imul(seed,1664525)+1013904223|0)>>>0)/4294967296
  const pick=list=>list[Math.floor(random()*list.length)]
  const rand=(a,b)=>mix(a,b,random())
  const positions=[],tints=[],indices=[],motion=[]
  const shadePos=[],shadeCol=[],shadeIdx=[]
  let X=0,Y=0,Z=0,yaw=0,size=1,phase=0,arm=null,head=null
  const first=()=>tints.length
  function point(x,y,z,c){
    if(head){
      const h=head, u=x*h.cos+z*h.sin, v=z*h.cos-x*h.sin
      x=u*h.roll-y*h.lean
      y=y*h.roll+u*h.lean
      z=.013+v*h.nod+y*h.dip
      y=.531+y*h.nod-v*h.dip
    }
    positions.push(X+size*(x*cos(yaw)+z*sin(yaw))/plan,Y+size*y,Z+size*(z*cos(yaw)-x*sin(yaw))/plan)
    tints.push(c)
    motion.push(phase,phase?max(0,y+.04)*size:0,arm?(x-arm[0])*size:0,arm?(y-arm[1])*size:0)
  }
  function link(a,b,n){
    for(let j=0;j<n;j++){
      const k=(j+1)%n
      indices.push(a+j,a+k,b+j,b+j,a+k,b+k)
    }
  }
  function caps(a,b,n){
    for(let j=1;j<n-1;j++)indices.push(a,a+j+1,a+j,b,b+j,b+j+1)
  }
  // Each contour is [height, half-width, half-depth, centre x, centre z, optional colour].
  function loft(c,rows,n=8,shape=null){
    let start=first()
    for(let r=0;r<rows.length;r++){
      const [y,w,d=w,x=0,z=0,tone=c]=rows[r]
      for(let j=0;j<n;j++){
        const a=(j+(n===4?.5:0))*2*PI/n
        const u=sin(a),v=cos(a)
        if(shape)shape(x+w*u,y,z+d*v,tone,u,v,r)
        else point(x+w*u,y,z+d*v,tone)
      }
      if(r)link(start+n*(r-1),start+n*r,n)
    }
    caps(start,first()-n,n)
  }
  function oval(c,x,y,z,w,h,d,n=6){
    loft(c,[[y-h,w*.36,d*.36,x,z],[y,w,d,x,z],[y+h,w*.36,d*.36,x,z]],n)
  }
  function box(c,x,y,z,w,h,d){
    const a=w/Math.SQRT2,b=d/Math.SQRT2
    loft(c,[[y-h/2,a,b,x,z],[y+h/2,a,b,x,z]],4)
  }
  function patch(c,...pts){
    const i=first(),[a,b,d]=pts
    if((b[0]-a[0])*(d[1]-a[1])<(d[0]-a[0])*(b[1]-a[1]))pts.reverse()
    for(const p of pts)point(...p,c)
    for(let j=2;j<pts.length;j++)indices.push(i,i+j-1,i+j)
  }
  // Build a tapered sleeve or limb, with a common tangent at the elbow
  // so that there are no open seams even on the raised arms.
  function tube(c,rows,n=7,pivot=-1){
    const start=first()
    let tx=1,ty=0,tz=0
    for(let r=0;r<rows.length;r++){
      const [x,y,z,radius,tone=c]=rows[r],a=rows[max(0,r-1)],b=rows[min(r+1,rows.length-1)]
      if(r===pivot)arm=rows[r]
      const dx=b[0]-a[0],dy=b[1]-a[1],dz=b[2]-a[2],s=hypot(dx,dy,dz)||1
      const u=dx/s,v=dy/s,w=dz/s
      if(!r&&abs(u)>.9){tx=0;ty=1}
      let q=tx*u+ty*v+tz*w
      tx-=q*u;ty-=q*v;tz-=q*w
      q=hypot(tx,ty,tz)||1
      tx/=q;ty/=q;tz/=q
      const bx=ty*w-tz*v,by=tz*u-tx*w,bz=tx*v-ty*u
      for(let j=0;j<n;j++){
        const theta=2*PI*j/n,l=radius*sin(theta),k=radius*cos(theta)
        point(x+l*tx+k*bx,y+l*ty+k*by,z+l*tz+k*bz,tone)
      }
      if(r)link(start+n*(r-1),start+n*r,n)
    }
    caps(start,first()-n,n)
  }
  function rod(c,a,b,r,t=r,n=5){tube(c,[[...a,r],[...b,t]],n)}
  function shadow(x,y,z,w,d){
    const st=shadePos.length/3
    shadePos.push(x,y+.003,z);shadeCol.push(.013,.007,.011,.65)
    for(let j=0;j<14;j++){
      const t=j*PI/7
      shadePos.push(x+w*sin(t),y+.003,z+d*cos(t));shadeCol.push(.013,.007,.011,0)
      shadeIdx.push(st,st+1+j,st+1+(j+1)%14)
    }
  }

  // Reserve the game's sculpted head meshes and eyelids for the two presenters
  // at the lip. The crowd behind uses smaller profiles with individual styling.
  function presenterFace(model){
    const {p,ix,joint,col}=student(model,false)
    const ids=new Int32Array(joint.length).fill(-1)
    for(let j=0;j<joint.length;j++){
      if(joint[j]!==2&&joint[j]!==19)continue
      ids[j]=first()
      const i=j*3,x=p[i],y=p[i+1]+(joint[j]===19?.104:0),z=p[i+2]
      const smile=.005*min(1,abs(x)*42)*max(0,1-abs(y-.042)*37)*max(0,min(1,(z-.055)*55))
      point(x,y+smile,z,col[i]<<16|col[i+1]<<8|col[i+2])
    }
    for(let j=0;j<ix.length;j+=3){
      const a=ids[ix[j]],b=ids[ix[j+1]],c=ids[ix[j+2]]
      if(a>=0&&b>=0&&c>=0)indices.push(a,b,c)
    }
  }
  function portrait(skin,female){
    const hair=pick(hairs),style=Math.floor(random()*6),fringe=rand(-.028,.028)
    const scale=rand(.95,1.06),jaw=scale*(female?.057:.061)
    loft(skin,[[0,.028,.038,0,.04],[.026,jaw,.071,0,.016],[.075,.077*scale,.091],
      [.118,.078*scale,.092],[.166,.076*scale,.087],[.201,.05,.065]],12)
    const closed=random()<.13,glasses=random()<.31
    for(const s of sides){
      oval(skin,s*.076*scale,.078,-.003,.011,.022,.016,5)
      const x=s*.033
      if(!closed){
        oval(0xf1e0d7,x,.097,.085,.013,.005,.0035,6)
        oval(0x352628,x,.097,.088,.006,.006,.002,5)
      }
      tube(hair,[[s*.02,.099,.091,.001],[x,closed?.103:.101,.089,.002],[s*.048,.098,.076,.0016]],4)
      tube(hair,[[s*.016,.115,.092,.002],[x,.119,.087,.0034],[s*.054,.116,.07,.001]],4)
      if(glasses){
        const loop=[]
        for(let j=0;j<=10;j++){
          const a=j*PI/5,u=x+.027*cos(a)
          loop.push([u,.097+.018*sin(a),.103-u*u*2.8,.0018])
        }
        tube(ink,loop,3)
        rod(ink,[s*.059,.099,.093],[s*.081,.095,.004],.0016,.0016,3)
      }
    }
    if(glasses)rod(ink,[-.008,.102,.103],[.008,.102,.103],.0018,.0018,4)
    loft(skin,[[.057,.01,.009,0,.088],[.067,.009,.011,0,.092],[.1,.005,.003,0,.09]],6)
    const lip=rand(.019,.026)
    tube(0x9c4b4c,[[-lip,.046,.084,.0017],[0,.037,.09,.0038],[lip,.046,.084,.0017]],5)
    if(random()<.44)patch(0xffeee2,[-lip*.77,.045,.087],[0,.039,.092],[lip*.77,.045,.087])
    // Raise the front hairline while retaining full volume at the nape.
    const long=female&&style<3, low=long?-.071:.03, part=female?.154:rand(.127,.16)
    loft(hair,[[low,.086,.107],[.175,.092,.109],[.202,.078,.085],[.226,.051,.053],[.234,.025,.035]],12,
      (x,y,z,c,u,v,r)=>{
        if(!r)y=mix(low,part,min(1,max(0,v+.24)*1.1))+.011*sin(8*u+style)
        if(!r&&v<0)z-=.019
        point(x+fringe*(r/4),y,z-.01,c)
      })
    if(!female||style===1||style===4){
      for(let j=-1;j<=1;j++){
        const x=.036*j
        tube(hair,[[x+fringe,.196,.065,.029],[x,.171,.088,.026],[x-fringe,.123+rand(-.008,.024),.091-.013*abs(j),.004]],5)
      }
    }
    if(female&&style===3)oval(hair,.005,.2,-.104,.058,.054,.062,8)
    if(female&&style===4)tube(hair,[[0,.143,-.103,.041],[.03,.085,-.147,.054],[.045,-.081,-.146,.028]],7)
    if(long)for(const s of sides){
      tube(hair,[[.074*s,.143,.012,.019],[.08*s,.051,.021,.025],[.09*s,-.058,.068,.027],
        [.098*s,style===1?-.102:-.209,.106,.007]],6)
    }
  }


  function legs(pose,hip,cloth,shoe,uniform){
    for(const s of sides){
      const knee=pose==='cross'?[s*.204,.132-hip,.237]:pose==='up'?[s*.117,.354-hip,.282]:
        pose==='kneel'?[s*.095,.076-hip,.157]:[s*.091,.477-hip,.036]
      const foot=pose==='cross'?[-s*.085,.077-hip,.311+s*.037]:pose==='up'?[s*.107,.061-hip,.359]:
        pose==='kneel'?[s*.101,.06-hip,-.202]:[s*rand(.088,.139),.068-hip,rand(-.048,.06)]
      const A=[s*.076,pose==='standing'?-.045:.02,0],K=knee,B=foot
      if(pose==='cross'||pose==='kneel'){
        rod(cloth,A,K,.095,.071,7)
        oval(cloth,...K,.073,.069,.072,7)
        rod(cloth,K,B,.067,.054,7)
      }else{
        tube(cloth,[[...A,.096],[...between(A,K,.66),.078],[...K,.071],[...between(K,B,.22),.071],
          [...between(K,B,.83),.058],[...between(K,B,.92),.062],[...B,.054]],8)
      }
      if(uniform&&pose!=='kneel'){
        const p=between(A,K,.16),q=between(A,K,.69)
        patch(white,[p[0]+s*.045,p[1],p[2]+.078],[p[0]+s*.078,p[1],p[2]+.045],[q[0]+s*.061,q[1],q[2]+.036])
      }
      const [x,y,z]=foot
      if(pose==='cross'){
        oval(shoe,x-s*.054,y,z,.116,.055,.053,7)
        oval(white,x-s*.054,y-.027,z+.022,.115,.031,.053,7)
      }else{
        const d=pose==='kneel'?-.029:.054
        loft(shoe,[[-hip+.003,.054,.124,x,z+d,white],[-hip+.026,.057,.129,x,z+d,white],
          [-hip+.042,.056,.128,x,z+d],[-hip+.073,.052,.111,x,z+d*.73],[-hip+.115,.043,.067,x,z]],8)
      }
    }
  }
  function gown(hip){
    loft(white,[[-hip+.004,.285,.36,0,.147,0xf0ae59],[-hip+.055,.269,.359,0,.147,0xffd583],
      [-hip+.192,.222,.307,0,.12,0xffeac0],[-hip+.267,.204,.236,0,.14],[.177,.14,.097]],22,
      (x,y,z,c,u,v,r)=>{
        let pleat=(1-r*.225)*.021*sin(u*17+v*8)
        point(x+u*pleat,y,z+v*pleat,c)
      })
    loft(0xe7bd7c,[[.143,.15,.107],[.169,.144,.104]],12)
  }
  function coat(type,c,lining,skin,width){
    const uniform=type==='uniform',suit=type==='suit',open=uniform||suit||type==='coat'
    const tee=type==='tee',dress=type==='gown'
    loft(skin,[[.423,.067,.071],[.474,.056,.058],[.522,.047,.046],[.576,.05,.051]],9)
    const loose=dress?.144:max(.174,width)
    loft(c,[[dress?.13:-.047,loose,.111],[.012+(dress?.12:0),loose+.009,.116],
      [.184,loose-.004,.101],[.315,width+.007,.119],[.422,width+.018,.105],[.453,width-.004,.089],
      [.487,.093,.078]],12)
    if(open){
      // A slight crown along the centre keeps the shirt over the chest.
      for(const s of sides){
        const edge=(x,y,z)=>[s*x,y,z]
        const lapel=suit?.03:.061
        if(!suit)patch(lining,[0,.012,.122],edge(lapel,.012,.116),edge(lapel,.185,.108),[0,.185,.114])
        patch(lining,[0,.185,.114],edge(lapel,.185,.108),edge(.071,.316,.116),[0,.316,.127])
        patch(lining,[0,.316,.127],edge(.071,.316,.116),edge(.071,.422,.1),[0,.422,.114])
        patch(lining,[0,.422,.114],edge(.071,.422,.1),edge(.048,.466,.087),[0,.485,.086])
        if(suit){
          patch(0x464957,edge(.065,.471,.088),edge(.118,.395,.093),edge(.092,.375,.109),edge(.051,.404,.115))
          patch(0x444755,edge(.051,.404,.115),edge(.111,.357,.109),edge(.067,.29,.123),edge(.031,.317,.13))
          patch(0x414656,edge(.031,.317,.13),edge(.067,.29,.123),[0,.178,.117])
          patch(white,[0,.465,.097],edge(.051,.484,.09),edge(.047,.404,.119))
        }else{
          tube(0xc2c6cf,[[s*.061,.006,.117,.003],[s*.061,.185,.11,.003],[s*.071,.316,.119,.003],
            [s*.071,.422,.102,.003],[s*.05,.471,.088,.003]],4)
        }
      }
      if(suit){
        patch(0x76344a,[-.016,.461,.102],[.016,.461,.102],[.009,.431,.119],[-.009,.431,.119])
        patch(0x682a45,[-.009,.431,.119],[.009,.431,.119],[.016,.315,.133],[-.016,.315,.133])
        patch(0x642e46,[-.016,.315,.133],[.016,.315,.133],[0,.225,.123])
      }
    }else if(!dress){
      tube(0xe9e5df,[[-.068,.469,.061,.007],[0,.443,.104,.007],[.068,.469,.061,.007]],6)
    }
    if(type==='hood'||type==='host'||uniform){
      const h=type==='host'?0x363745:c
      loft(h,[[.42,.121,.088,0,-.04],[.483,.126,.106,0,-.027],[.514,.086,.081,0,-.02]],11)
      if(!uniform)for(const s of sides)rod(0xddd5ca,[s*.04,.458,.095],[s*.05,.333,.123],.0028,.0034,4)
    }
    if(tee){
      box(lining,0,.313,.118,.078,.031,.007)
      box(c,0,.313,.123,.065,.019,.004)
    }
    if(type==='jersey')for(const s of sides){
      patch(0x355093,[s*.021,.01,.119],[s*.071,.01,.104],[s*.071,.329,.111],[s*.021,.329,.123])
      patch(0x355093,[s*.021,.329,.123],[s*.071,.329,.111],[s*.071,.447,.091],[s*.021,.447,.103])
    }
    if(type==='host'){
      loft(c,[[-.051,.178,.114],[-.019,.18,.115]],12)
      for(const s of sides){
        rod(0xc2c4cc,[s*.055,.329,.123],[s*.055,.314,.123],.0037,.004,5)
        tube(c,[[s*.06,.168,.099,.005],[s*.112,.093,.086,.006],[s*.11,.032,.094,.005]],5)
      }
    }
    if(uniform||suit||type==='host'||type==='jersey'){
      oval(uniform?white:0xd9b773,.098,.341,.101,.016,.018,.004,7)
    }
  }
  function fingers(p,s,peace,skin){
    const [x,y,z]=p
    oval(skin,x,y+.04,z,.039,.054,.022,8)
    rod(skin,[x-s*.02,y+.021,z],[x-s*.055,y+.072,z+.009],.013,.009)
    for(let i=0;i<4;i++){
      const u=i-1.5, h=peace&&i>1?.087:.145-.015*abs(u+.5)
      const dx=peace&&i<2?(i?1:-1)*.035:.026*u
      rod(skin,[x+s*u*.017,y+.064,z],[x+s*dx,y+h,z+.006],.01,.007)
    }
  }
  function sleeve(type,c,skin,A,E,B,lift){
    const tee=type==='tee'||type==='jersey',r=type==='gown'?.048:.062
    const upper=(t,d,tone=c)=>[...between(A,E,t),d,tone]
    const lower=(t,d,tone=c)=>[...between(E,B,t),d,tone]
    if(type==='uniform'){
      tube(c,[upper(-.089,.035,white),upper(.05,.068,white),upper(.239,.07,white),upper(.246,.07,green),
        upper(.444,.069,green),upper(.449,.069),upper(1,.059),lower(.12,.06),lower(.89,.048),lower(.936,.038),lower(1,.034)],7,lift?6:-1)
    }else if(tee){
      tube(c,[upper(-.075,.039),upper(.109,.071),upper(.716,.067),upper(.72,.048,skin),upper(1,.043,skin),lower(.24,.046,skin),lower(1,.032,skin)],7,lift?4:-1)
    }else{
      tube(c,[upper(-.095,r*.61),upper(.07,r*1.1),upper(.89,r),upper(1,r*.94),lower(.16,r),
        lower(.849,r*.78),lower(.929,.037),lower(1,.035)],7,lift?3:-1)
    }
  }
  function arms(type,c,skin,action,side,pose,width){
    const host=action==='speak'||action==='read',phone=action==='phone'
    const h=host?(action==='read'?.358:.293):phone?rand(.34,.668):.274
    const phoneX=rand(-.057,.057)
    if(phone){
      box(0x272b36,phoneX,h,.319,.157,.076,.013)
      box(pick([0xbdb4ad,0x303343,0x728293,0xe5d4cf]),phoneX,h,.328,.153,.073,.007)
      for(let j=0;j<2;j++)oval(0x171b27,phoneX+.063,h+.012+j*.013,.333,.006,.006,.004,5)
    }
    for(const s of sides){
      const A=[s*width,.422,0],lift=s===side&&(action==='wave'||action==='peace')
      let E=[s*.218,.153,.06],B
      if(host){
        E=[s*.222,.184,.074]
        const mic=s===-1
        B=mic?(action==='speak'?[-.068,.426,.222]:[-.178,.268,.296]):[.157,h,.337]
        if(mic){
          const top=action==='speak'?[-.051,.549,.153]:[-.17,.404,.272]
          rod(0x1e1f29,between(B,top,-.79),top,.014,.02,8)
          rod(0xabb0b9,between(B,top,.718),between(B,top,.793),.024,.024,8)
          oval(0x3b3e4d,...top,.033,.039,.033,10)
        }else{
          box(0xffefcf,.081,h+.02,.333,.178,.135,.009)
          box(0x8f3a48,.081,h+.02,.341,.174,.13,.007)
          box(0xe3b372,.081,h+.023,.346,.108,.006,.003)
        }
      }else if(phone){
        E=[s*.21,h-.173,.179]
        B=[phoneX+s*.083,h-.014,.31]
      }else if(lift){
        const high=action==='wave'
        E=[s*(high?.251:.226),high?.465:.334,.236]
        B=[s*(high?.169:.152),high?.735:.598,.179]
      }else if(action==='clasp'){
        B=[s*.027,.076+s*.028,.166]
      }else if(pose==='cross'||pose==='up'||pose==='dress'){
        E=[s*.207,.212,.151]
        B=pose==='up'?[s*.089,.206,.318]:pose==='dress'?[s*.061,.158,.319]:[s*.144,.057,.26]
      }else if(pose==='kneel'){
        B=[s*.106,-.073,.14]
      }else B=[s*.204,-.124,.071]
      sleeve(type,c,skin,A,E,B,lift)
      if(lift){
        fingers(B,s,action==='peace',skin)
        arm=null
      }else{
        const [x,y,z]=B
        if(phone||host){
          loft(skin,[[y-.031,.026,.02,x,z+.011],[y-.013,.033,.031,x,z+.01],[y+.031,.029,.033,x,z+.01],[y+.044,.02,.018,x,z+.01]],8)
          for(let j=-1;j<=2;j++)rod(skin,[x,y+j*.014,z+.04],[x-s*.024,y+j*.014,z+.041],.0084,.0076,5)
          rod(skin,[x+s*.013,y+.022,z+.021],[x-s*.024,y+.035,z+.025],.013,.01,6)
        }else{
          const low=y<0
          oval(skin,x-s*(low?.004:.026),y-(low?.045:.016),z+.015,low?.025:.051,low?.061:.029,.039,7)
        }
      }
    }
  }


  // The outer edges fall away, as in the group photograph. Keep the two
  // kneeling/sitting rows low enough for the first standing row to see out.
  const rows=[
    [22,.719,-24.09,0],[23,.672,-24.75,0],[26,.621,-25.44,0],
    [25,.637,-26.045,.268],[19,.648,-26.65,.536],[17,.644,-27.25,.804]
  ]
  for(const [count,step,z,height] of rows){
    if(!height)continue
    const w=count*step*plan
    box(0x292632,0,deck+height*.5,z*plan,w,height,.604*plan)
    box(0x5d4545,0,deck+height-.024,z*plan,w+.009,.048,.609*plan)
  }
  function person(x,z,row,index,level,host=false){
    const dress=row===0&&[5,6,7].includes(index)
    const pose=row===0?(dress?'dress':pick(['up','cross','cross'])):row===1?'kneel':'standing'
    const female=host?!index:dress||random()<.49
    const type=host?'host':dress?'gown':row===0&&index===11?'jersey':
      row===2&&[1,3,4,19,20,23].includes(index)?'suit':
      row===0&&[1,9,12,14,19].includes(index)?'uniform':
      pick(['tee','hood','hood','coat','coat','shirt','shirt','shirt','uniform','suit'])
    const top=host?(index?0x50535b:0x1f293f):type==='uniform'?blue:type==='gown'?white:
      type==='suit'?pick([0x202333,0x27283b,0x30313f]):type==='jersey'?0xc42c37:pick(shirts)
    const pants=host?(index?0x7798b7:denim):type==='suit'?ink:type==='uniform'?blue:pick(slacks)
    const lining=pick([white,white,white,0xcfc6be,0xe6e4db])
    const shoe=host?(index?0xae4744:white):type==='suit'?0x231f25:pick([white,white,ink,0x474351,0xeee5d8])
    const width=rand(.16,.174)+(female?-.008:.002)
    const skin=host?(index?0xe9b496:0xf1c3a6):pick(skins)
    const action=host?(index?'read':'speak'):dress?'rest':row===0?pick(['rest','rest','rest','peace','phone']):
      pick(['rest','rest','rest','peace','clasp','clasp','wave','phone','phone','phone'])
    const side=pick(sides)
    const hip=row===0?.142:row===1?.489:.907
    size=host?(index?1.068:.995):rand(.974,1.042)+(female?-.018:.018)
    phase=rand(.15,28)
    yaw=host?(index?-.12:.08):-.024*x+rand(-.138,.138)
    X=x;Y=deck+level+hip*size;Z=z
    if(row<=1)shadow(x,deck,z+.127,.424,.574)
    else for(const s of sides)shadow(x+s*.135,deck+level,z+.052,.163,.265)
    if(!dress)legs(pose,hip,pants,shoe,type==='uniform')
    coat(type,top,lining,skin,width)
    if(dress)gown(hip)
    arms(type,top,skin,action,side,pose,width)
    const turn=rand(-.15,.15)-yaw*.38,roll=rand(-.086,.086)
    const nod=host&&index?.25:action==='phone'?.11:rand(.026,.088)
    head={cos:cos(turn),sin:sin(turn),roll:cos(roll),lean:sin(roll),nod:cos(nod),dip:sin(nod)}
    if(host){
      presenterFace(index?3:9)
      if(!index){
        const hair=0x292329
        tube(hair,[[.015,.175,-.078,.038],[.055,.156,-.121,.041],[.092,.05,-.151,.046],
          [.091,-.063,-.159,.035],[.133,-.156,-.12,.009]],9)
        for(const s of sides){
          tube(hair,[[s*.068,.147,.056,.012],[s*.078,.08,.035,.012],[s*.082,.019,.02,.007],
            [s*.073,-.026,.047,.001]],6)
        }
      }
    }
    else portrait(skin,female)
    head=null
  }
  rows.forEach(([count,step,z,height],row)=>{
    for(let i=0;i<count;i++)person((i-(count-1)/2)*step+rand(-.022,.022),z+rand(-.029,.029),row,i,height)
  })
  person(2.65,-22.92,2,0,0,true)
  person(3.73,-22.97,2,1,0,true)

  // Bake the soft amber key, cool fill and rim into a single crowd batch.
  // Stage light is deliberately independent of the exterior sun and clock.
  const geom=new T.BufferGeometry()
  geom.setAttribute('position',new T.Float32BufferAttribute(positions,3))
  geom.setIndex(indices)
  geom.computeVertexNormals()
  const rgb=new Uint8Array(tints.length*3),normal=geom.attributes.normal.array
  const linear=Array.from({length:256},(_,i)=>255*new T.Color(i<<16).r)
  for(let i=0;i<tints.length;i++){
    const j=i*3,x=normal[j],y=normal[j+1],z=normal[j+2],c=tints[i]
    const key=max(0,-.4*x+.65*y+.66*z),fill=max(0,.75*x+.24*y+.59*z),rim=max(0,.29*x+.65*y-.71*z)**4
    const warm=.41+.72*key+.23*fill
    rgb[j]=min(255,Math.round(linear[c>>16]*warm+rim*17))
    rgb[j+1]=min(255,Math.round(linear[(c>>8)&255]*(warm-.016)+rim*22))
    rgb[j+2]=min(255,Math.round(linear[c&255]*(.52+.53*key+.35*fill)+rim*31))
  }
  geom.deleteAttribute('normal')
  geom.setAttribute('color',new T.BufferAttribute(rgb,3,true))
  geom.setAttribute('gesture',new T.Float32BufferAttribute(motion,4))
  geom.computeBoundingSphere()
  geom.boundingSphere.radius+=.2
  const clock={value:0}
  const mat=new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide,toneMapped:false,fog:false})
  mat.onBeforeCompile=shader=>{
    shader.uniforms.photoTime=clock
    shader.vertexShader='uniform float photoTime; attribute vec4 gesture;\n'+shader.vertexShader.replace('#include <begin_vertex>',`
      #include <begin_vertex>
      float t = photoTime * (1.15 + .13 * sin(gesture.x)) + gesture.x;
      transformed.xy += vec2(.018*sin(t), .007*cos(1.53*t)) * gesture.y;
      if (gesture.z != 0. || gesture.w != 0.) {
        float a = .21 * sin(4.7*t) * smoothstep(-.85,.4,sin(.69*t));
        vec2 p = gesture.zw;
        transformed.xy += (mat2(cos(a),sin(a),-sin(a),cos(a))*p-p) * vec2(1.2658228,1.);
      }
    `)
  }
  mat.customProgramCacheKey=()=>'festival-group-photo'
  const crowd=new T.Mesh(geom,mat)
  crowd.name='青春旋律 · 返校合影与主持人'
  const floor=new T.BufferGeometry()
  floor.setAttribute('position',new T.Float32BufferAttribute(shadePos,3))
  floor.setAttribute('color',new T.Float32BufferAttribute(shadeCol,4))
  floor.setIndex(shadeIdx)
  const shadows=new T.Mesh(floor,new T.MeshBasicMaterial({vertexColors:true,transparent:true,depthWrite:false,toneMapped:false,fog:false}))
  shadows.name='返校合影 · 舞台接触阴影'
  for(const data of [positions,tints,indices,motion,shadePos,shadeCol,shadeIdx])data.length=0
  root.add(crowd,shadows)
  return function update(timeSeconds){clock.value=timeSeconds}
}
