import {fieldAngle} from './fieldPlan.js'

// South approach. The opening is on the lane from the alumni walk, well
// away from the continuous fence along the north bend of the track.
const metal='#343f43',ink='#1c272a',silver='#bec6c4',chrome='#909c9b'
function gate(w){
  // The actual leaf is obscured in the available views. Use the dark
  // scissor sections seen elsewhere on campus, parked on the building side.
  w.at(27.724,-61.043,.076,()=>{
    const b=(x,y,z,a,h,d,c)=>w.box(x,y,z,a,h,d,c,0,'metal')
    const rod=(x,y,z,X,Y,Z,r,c=silver)=>w.beam(x,y,z,X,Y,Z,r,c,9,'brushed')
    const screw=(s,y,z,r=.024,x=.262)=>rod(s*x,y,z,s*(x+.019),y,z,r)
    const frame=(v,width,h)=>{
      w.box(0,.173,v,width+.072,.219,.371,'#8f887a',0,'granite')
      w.wall(0,h/2+.093,v,width,h,.299,'#d6cebd',0,'mosaic')
      w.obstacles.at(-1).noVault=true
      w.box(0,h+.116,v,width+.06,.073,.37,'#a59c8b',0,'granite')
      b(0,h-.011,v,width+.01,.028,.318,chrome)
    }
    frame(-.24,.55,1.814)
    frame(-7.94,.435,1.648)
    for(const s of [-1,1]){
      b(s*.226,.856,-7.941,.042,.438,.101,metal)
      b(s*.251,.933,-7.941,.009,.095,.063,'#c7b894')
    }
    // Wheel tracks are flush with the pavers across the clear gap.
    for(const s of [-1,1]){
      b(s*.197,.073,-4.05,.038,.006,7.613,chrome)
      b(s*.197,.077,-4.05,.011,.002,7.608,ink)
    }
    const n=11,pitch=.267,start=-.439,end=start-pitch*n
    for(let j=0;j<=n;j++){
      const z=start-j*pitch
      // U-shaped cross frames, caps, rollers and axle hardware.
      b(0,.257,z,.486,.074,.077,metal)
      for(const s of [-1,1]){
        const x=s*.216
        b(x,.888,z,.071,1.369,.072,ink)
        b(x+s*.034,.896,z,.011,1.231,.047,metal)
        w.cyl(x,1.562,z,.045,.047,.048,ink,12)
        w.cyl(x,1.593,z,.036,.045,.018,chrome,12,'brushed')
        b(x,.216,z,.087,.135,.089,metal)
        if(j%2===0){
          rod(x-s*.048,.153,z,x+s*.048,.153,z,.084,ink)
          screw(s,.153,z,.035,.266)
        }
        if(j===n)continue
        // A pressed diagonal in front, another on the inside of the pivot.
        for(let d of [-1,1]){
          const angle=d*Math.atan2(pitch,.786)
          w.tilt(x+s*d*.041,.845,z-pitch*.5,.028,.921,.056,d>0?'#4d5b5e':metal,angle,0,'metal')
        }
        screw(s,.843,z-pitch/2,.025,.277)
        for(const y of [.452,1.238])screw(s,y,z,.019,.277)
      }
      for(let i=0;i<6;i++){
        const x=(i-3)*.072,arch=u=>1.448+.061*(1-u*u/.046656)
        rod(x,arch(x),z,x+.072,arch(x+.072),z,.025,chrome)
      }
      if(j<n)for(let y of [.32,1.326])b(0,y,z-pitch/2,.044,.03,pitch+.012,metal)
    }
    const head=end-.204
    b(0,.921,head,.594,1.471,.369,ink)
    b(0,1.658,head,.58,.046,.36,chrome)
    b(0,1.699,head,.558,.046,.325,metal)
    b(0,.863,head-.191,.519,1.138,.034,metal)
    b(0,1.263,head-.217,.367,.089,.028,ink)
    for(const s of [-1,1]){
      b(.298*s,.916,head,.028,1.312,.306,'#586464')
      b(.318*s,1.413,head,.015,.214,.232,ink)
      b(.33*s,1.417,head,.012,.046,.161,'#bb5547')
      b(.319*s,.924,head,.015,.583,.221,'#333f41')
      for(let i=0;i<7;i++)b(.327*s,.397+i*.022,head,.008,.012,.199,ink)
      for(let z of [head+.104,head-.104]){
        rod(.242*s,.153,z,.301*s,.153,z,.086,ink)
        screw(s,.153,z,.033,.303)
      }
      for(const y of [.622,1.143])screw(s,y,head-.05,.013,.331)
      b(.243*s,.841,head-.219,.038,1.184,.02,chrome)
    }
    const depth=Math.abs(head)+.217
    w.hit(0,.875,-depth*.5,.654,1.62,depth)
    w.obstacles.at(-1).noVault=true
  })
}

// The alley necks down between the rear landings and the circular ramp.
// Make a continuous strip with a broken bond, following the actual bend.
function alley(w,section){
  const tone=['#c0b7a5','#c9bfad','#cbbfab','#bbb5a6','#c5baa6']
  for(let i=1;i<section.length;i++){
    const [x,z]=section[i-1],[X,Z]=section[i],len=Math.hypot(X-x,Z-z)
    const width=section[i][2],n=Math.ceil(len/.556),d=len/n
    w.at((X+x)/2,(Z+z)/2,Math.atan2(X-x,Z-z),()=>{
      const y=.061+i*.00055
      w.box(0,y-.037,0,width,.067,len+.021,'#8f8779',0,'stone')
      for(let j=0;j<n;j++){
        const a=width*(j%2?.589:.411),b=width-a,v=-len*.5+(j+.5)*d
        w.box(-b*.5,y-.012,v,a-.008,.024,d-.008,tone[(j*7+i)%5],0,'granite')
        w.box(a*.5,y-.012,v,b-.008,.024,d-.008,tone[(j*3+1)%5],0,'granite')
      }
      for(let s of [-1,1])w.box(s*(width/2-.045),y-.005,0,.086,.012,len,'#868577',0,'stone')
    })
  }
}

function approach(w){
  // Floor bands align with the threshold and the existing east steps.
  const z=-65.903
  w.box(30.25,.031,z,22.5,.052,5.88,'#8e897d',0,'stone')
  for(let j=0;j<12;j++){
    const v=z+(j-5.5)*.49,n=j%2?26:25,d=22.5/25
    for(let i=0;i<n;i++){
      const l=19+Math.max(0,i-(j%2)*.5)*d,r=19+Math.min(25,i+1-(j%2)*.5)*d
      const col=['#ccc3b1','#d3cab8','#c9bfac','#d4c9b4','#cec5b5'][(i*5+j*7+i*j*3)%5]
      w.box((l+r)*.5,.042,v,r-l-.009,.043,.481,col,0,'granite')
    }
  }
  for(const s of [-1,1]){
    const v=z+s*2.928
    w.box(30.25,.063,v,22.5,.011,.109,'#918a7e',0,'stone')
    for(let k=0;k<25;k++)w.box(19.45+k*.9,.064,v-s*.127,.889,.012,.121,'#b4a997',0,'granite')
  }
  for(const x of [25.94,31.47,38.81]){
    w.box(x,.071,-63.197,.691,.012,.266,ink,0,'metal')
    for(let j=-8;j<=8;j++)w.box(x+j*.039,.08,-63.197,.016,.009,.251,chrome,0,'metal')
  }
  for(const [x,v] of [[16,-62.44],[22.68,-62.78]]){
    w.cyl(x,.102,v,.683,.691,.139,'#938a7a',20,'stone')
    w.cyl(x,.173,v,.598,.602,.024,'#69503b',20)
  }
  // A line of planting against the building ends before the side door.
  for(const [x,d] of [[24.175,6.257],[30.109,3.933]]){
    w.wall(x,.19,-61.969,d,.281,.937,'#b6ac9c',0,'granite')
    w.box(x,.329,-61.969,d+.05,.046,.966,'#c8bda7',0,'stone')
    w.box(x,.352,-61.969,d-.163,.023,.784,'#5b4935')
    const n=Math.ceil(d/.321)
    for(let i=0;i<n;i++)for(let s of [-1,1]){
      w.bush(x+(i+.5-n/2)*d/n,.481,-61.948+s*.175,.254,.202+w.rand()*.13,.234,
        w.pick(['#58733d','#647e43','#77904d','#596a32']))
    }
  }
  gate(w)
}

export function trackWalk(w){
  const name=w.name,seed=w.seed
  w.group('校友廊 · 田径场小路')
  approach(w)
  w.at(4,-140,-fieldAngle,()=>{
    alley(w,[[64.55,41.14],[64.86,34.51,2.95],[65.034,29,2.64],[64.943,22,1.867],
      [65.64,20.71,1.281],[66.666,19,1.162],[66.837,16.016,1.787],[69.34,11.96,2.11],[70.19,6.42,2.71],[71.14,3.14,2.45]])
    for(const s of [-1,1]){
      w.box(66.78,.029,15.9*s,2.61,.072,1.679,'#bdb4a2',0,'granite')
      w.box(63.06,.037,15.894*s,.569,.062,1.49,'#bbb3a6',0,'granite')
    }
    alley(w,[[66.16,-16],[68.38,-16,2.41],[71,-16.56,2.311],[74,-16.5,2.119]])
  })
  w.seed=seed
  w.group(name)
}
