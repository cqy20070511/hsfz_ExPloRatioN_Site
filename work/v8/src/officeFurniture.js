import {panel} from './rounded.js'

const H=Math.PI/2,ink='#283139',slate='#42515a',steel='#c2cacf',cream='#f4f2e8',paper='#fffdf5'
const folders=['#387d96','#eece94','#a3b3cd','#ad5354','#718b76','#d7bb97']

// Room coordinates as seen from the doorway. X increases to the right,
// negative Z goes into the room. The walls and swinging leaf live in office.js.
export function eastFurnishings(w,table,desk){
  const b=(x,y,z,W,h,d,c,m='plain')=>w.box(x,y,z,W,h,d,c,0,m)
  const bar=(x,y,z,X,Y,Z,r,c=steel,m='metal')=>w.beam(x,y,z,X,Y,Z,r,c,8,m)

  // Two banks of three individual school tables. Keep the weekly paper's
  // old world anchor on the near half of the first table.
  for(const side of [-1,1])for(let i=0;i<3;i++){
    const x=.326+.85*i,z=-3.07+side*.374
    w.at(x,z,0,()=>{
      panel(w,0,table-.032,0,.846,.064,.743,'#fffdf4',.048,'paint')
      for(const a of [-1,1])for(const d of [-1,1]){
        b(a*.366,.398,d*.315,.051,.746,.051,cream,'paint')
        b(a*.366,.031,d*.315,.054,.032,.054,slate)
      }
      w.hit(0,table/2,0,.844,table,.738)
      b(0,table-.096,0,.763,.07,.623,'#e2dfd6')
      if(i===1&&side<0)w.elevate(table,()=>{
        w.at(-.037,.014,-.18,()=>{
          for(let j=0;j<6;j++)w.box(0,.005+j*.005,0,.217,.005,.294,paper,.032*j)
          for(let j=0;j<11;j++)w.box(.021,.031,-.092+.017*j,.143-.046*(j%3),.001,.003,slate,.148)
        })
      })
      if(i===2||i===1&&side===1)w.elevate(table,()=>w.at(.06,.032,i*.12,()=>files(w,i+1,3+i)))
      if(i===0&&side<0){
        w.cyl(.17,table+.066,-.132,.046,.036,.132,'#fff5ce',12)
        w.sign('茶',.17,table+.075,-.083,.056,.063,'#4d3529')
        bar(-.228,table+.01,-.085,-.079,table+.01,.024,.008,ink)
      }
    })
    w.at(x+(i===1?-.081:i===0?.087:-.05),-3.07+side*(1.056+.058*i),(side>0?2*H:0)+(i-1)*.09,()=>{
      if(side<0&&i!==1){
        b(0,.45,0,.437,.049,.415,'#b8804e','oak')
        for(const a of [-1,1])for(const d of [-1,1])b(a*.179,d>0?.232:.472,d*.165,.036,d>0?.442:.91,.039,'#996541','oak')
        b(0,.833,-.176,.423,.197,.035,'#bc834a','oak')
        w.hit(0,.49,0,.455,.945,.445,0,false);w.seat(0,.476,0,0,'木椅')
      }else chair(w,false,i===1?'#284a8a':'#b33648')
    })
  }
  // The console and first two computers stay on the left-hand worktop.
  for(let i=0;i<3;i++)w.at(-1.67,i===0?-1.494:-1.194-i*1.642,H,()=>{
    const length=i===0?1.038:1.638
    panel(w,0,desk-.025,0,length,.05,.692,paper,.027,'paint')
    w.hit(0,desk/2,0,length,desk,.692)
    b(0,.471,-.276,length-.069,.452,.039,'#becdce')
    for(const end of [-1,1])b(end*(length/2-.06),.385,0,.041,.734,.611,'#b3c1c4','paint')
    w.elevate(desk,()=>{
      if(i<2){
        w.at(.071,-.042,0,()=>computer(w,i===1))
        if(!i)stationery(w,-.366,-.113)
        if(i)w.at(-.534,.128,.12,()=>files(w,2+i,i))
      }else w.at(-.644,.023,.05,()=>files(w,4,1))
    })
  })
  w.at(-1.034,-1.388,-H,()=>chair(w,true))
  w.at(-1.04,-2.099,-1.49,()=>chair(w,false,'#215fbd'))
  // Stand-mounted black teaching display, caster wheels, cable and lower shelf.
  w.at(-.079,-4.965,0,()=>{
    b(0,1.625,0,2.086,1.244,.109,ink,'paint')
    b(0,1.631,.06,1.99,1.123,.022,'#18212a','paint')
    b(.878,1.037,.067,.017,.008,.008,'#ef4144','light')
    w.sign('seewo',0,1.038,.064,.137,.038,'#b8c1c5')
    for(const s of [-1,1]){
      b(.55*s,.639,0,.061,.995,.063,ink)
      for(const d of [-1,1]){
        bar(.55*s,.873,0,.59*s,.122,.282*d,.028,ink)
        bar(.59*s-.023,.063,.26*d,.59*s+.023,.063,.26*d,.057,slate)
      }
    }
    for(const y of [.132,.869])b(0,y,0,1.277,.046,y<.3?.635:.367,ink)
    const lead=[[.884,1.03],[.917,.695],[.837,.476],[1.034,.186],[1.375,.047]]
    for(let j=1;j<lead.length;j++)bar(...lead[j-1],.071,...lead[j],.071,.008,ink)
    w.hit(0,1.15,0,2.086,2.19,.48,0,false)
  })
  b(-.278,2.101,-5.402,3.506,2.114,.024,'#f8f6ef','plaster')
  // White supply cupboard just inside the door with two tissue packs on top.
  w.wall(-1.72,1.065,-.59,.548,2.089,.731,paper,0,'paint')
  for(const j of [-1,1]){
    b(-1.439,1.064,-.59+j*.177,.019,2.003,.348,cream)
    bar(-1.411,.927,-.59+j*.053,-1.411,1.096,-.59+j*.053,.012,steel)
    const y=2.218+.124*j
    b(-1.71,y+.087,-.62,.315,.223,.438,'#f4f7e3')
    b(-1.707,y+.081,-.62,.323,.086,.446,'#86b75b')
  }
  w.tilt(-1.72,2.575,-.634,.128,.104,.192,paper,-.51,.19)

  b(-2.026,2.103,-2.82,.022,2.114,5.1,'#f9f8f4','plaster')
  b(-1.945,2.712,-1.98,.152,.359,.21,ink)
  // Blue gathered curtain in the back corner.
  for(let i=0;i<34;i++)b(1.319+i*.066,2.035,-5.309+.039*Math.sin(i*1.78),.084,2.217,.102,
    ['#9bb2cb','#a8bed0','#87a1ba','#87a1ba'][i%4],'fabric')
  b(2.012,desk-.025,-4.97,1.526,.052,.761,paper,'paint')
  w.hit(2.012,desk*.5,-4.97,1.526,desk,.761)
  for(const s of [-1,1]){
    b(2.012+s*.509,.383,-4.97,.422,.758,.646,'#a9c5bf')
    for(let j=0;j<3;j++){
      b(2.012+s*.509,.169+j*.226,-4.636,.409,.211,.034,'#bfd8d3')
      b(2.012+s*.509,.209+j*.226,-4.61,.146,.03,.023,cream)
    }
  }
  w.elevate(desk,()=>{
    w.at(1.708,-4.97,-.33,()=>computer(w,false))
    w.at(2.418,-4.933,0,()=>files(w,3,2))
    panel(w,2.15,.128,-4.781,.312,.256,.176,'#9b8167',.05,'fabric')
    for(const s of [-1,1]){
      const z=-4.781+s*.065
      bar(2.081,.234,z,2.112,.349,z,.009,ink)
      bar(2.112,.349,z,2.211,.349,z,.009,ink)
      bar(2.211,.349,z,2.239,.232,z,.009,ink)
    }
  })
  // Glass-fronted archives, document cases, cardboard boxes and two globes.
  w.at(3.205,-2.954,-H,()=>{
    for(let i=-1;i<=1;i++){
      const x=i*1.066
      w.wall(x,.904,0,1.061,1.754,.5,'#dedfd8',0,'paint')
      b(x,1.152,.254,.993,1.156,.013,'#53626a')
      for(let j=0;j<3;j++){
        const y=.616+.367*j
        b(x,y,.297,1,.019,.105,steel)
        for(let k=0;k<8;k++)b(x-.404+.115*k,y+.162,.287,.096,.294-.014*(k%4),.045,folders[(j+k+1)%6])
      }
      for(const s of [-1,1]){
        b(x+.254*s,1.146,.339,.448,1.069,.01,'#93b4c4','glazing')
        for(const u of [.017,.496])b(x+s*u,1.146,.346,.033,1.127,.036,steel)
        bar(x+s*.076,.933,.391,x+s*.076,1.105,.391,.014,steel)
      }
      for(let j=0;j<(i===0?4:2);j++){
        const y=1.907+.258*j
        b(x,y,0,.832,.247,.484,i===1?'#bd9262':'#b4bfc8',i===1?'plain':'paint')
        b(x,y,.251,.211,.079,.011,i===1?'#e5ce98':slate)
        b(x,y,.263,.153,.022,.019,cream)
      }
      if(i) {
        w.ball(x,2.508,0,.211,.211,.211,i===1?'#4e9fc7':'#938564','paint')
        for(let k=0;k<8;k++)w.ball(x+.164*Math.cos(k*2.4),2.508+.086*Math.sin(k*3),.16*Math.sin(k*2.4),.067,.071,.063,i===1?'#a9bd73':'#695e3d')
        b(x,2.305,0,.243,.039,.224,ink)
      }
    }
    for(let j=0;j<4;j++){
      b(1.86,.329+j*.583,0,.477,.575,.491,'#cfa573')
      b(1.86,.329+j*.583,.251,.093,.571,.009,'#af8555')
    }
    w.hit(1.86,1.18,0,.477,2.36,.49)
  })
  // Ceiling cassette and recessed light strips.
  for(const x of [-1.186,.62,2.386])for(const z of [-3.966,-1.046]){
    b(x,3.148,z,.364,.055,1.047,'#c3c6c2')
    b(x,3.117,z,.326,.019,1.005,'#fffffd','light')
  }
  b(1.565,3.115,-2.39,1.073,.107,1.063,cream)
  for(let i=-12;i<=12;i++)b(1.565+i*.026,3.055,-2.39,.014,.024,.64,'#8b918c')
  for(const s of [-1,1]){
    b(1.565+s*.414,3.054,-2.39,.056,.021,.735,slate)
    b(1.565,3.054,-2.39+s*.414,.735,.021,.056,slate)
  }
}

// All seats look along local +Z, matching the player seating convention.
function chair(w,swivel,color='#b83248'){
  const bar=(x,y,z,X,Y,Z,r,c=swivel?ink:steel)=>w.beam(x,y,z,X,Y,Z,r,c,8,'paint')
  panel(w,0,.45,0,.468,.074,.435,color==='#215fbd'?color:ink,.072,'fabric')
  panel(w,0,.404,0,.46,.027,.423,ink,.056,'paint')
  w.at(0,-.21,H,()=>{
    panel(w,0,.768,0,.393,.057,.47,ink,.072,'paint',true)
    panel(w,0,.768,0,.32,.077,.402,color,.064,'fabric',true)
  })
  for(const d of [-1,1]){
    bar(d*.191,.393,-.142,d*.191,.728,-.215,.017)
    if(!swivel){
      bar(d*.191,.409,-.15,d*.208,.035,-.191,.019)
      bar(d*.191,.409,.15,d*.208,.035,.188,.019)
      bar(d*.208,.036,-.191,d*.208,.036,.188,.018)
    }
  }
  if(swivel){
    bar(0,.108,0,0,.406,0,.04)
    for(let j=0;j<5;j++)w.at(0,0,j*Math.PI*.4,()=>{
      bar(0,.152,0,0,.082,.238,.024)
      bar(-.023,.058,.238,.023,.058,.238,.04,slate)
    })
  }
  w.hit(0,.49,0,swivel?.54:.477,.95,.474,0,false)
  w.seat(0,.487,0,0,swivel?'办公椅':'会议椅')
}

function files(w,count,style){
  for(let i=0;i<count;i++){
    const c=folders[(i+style)%folders.length]
    const d=.31+(i%2)*.018
    w.at(.011*Math.sin(i*2),.008*Math.cos(i),.054*Math.sin(i*4),()=>{
      w.box(0,.019+i*.038,0,.235,.038,d,c)
      w.box(.004,.019+i*.038,.003,.232,.03,d,paper)
      w.box(.034,.019+i*.038,d*.5+.005,.054,.018,.01,c)
    })
  }
}

function stationery(w,x,z){
  w.cyl(x,.057,z,.048,.042,.114,'#42656b',12,'paint')
  w.cyl(x,.115,z,.042,.042,.004,ink,12)
  for(let j=-2;j<=2;j++)w.beam(x,.045,z,x+j*.025,.181+.019*Math.cos(j*3),z+.031*Math.sin(j),.006,[ink,'#ae3835',cream,'#315278',ink][j+2],8)
}

function computer(w,on){
  panel(w,0,.012,-.127,.254,.024,.187,slate,.033,'paint')
  w.box(0,.124,-.14,.061,.218,.047,ink)
  w.box(0,.321,-.105,.579,.359,.044,ink)
  w.box(0,.327,-.08,.551,.314,.011,on?'#295170':'#202931',0,'glass')
  w.box(.233,.156,-.081,.019,.005,.006,on?'#8effbe':'#ff9d60',0,'light')
  if(on){
    w.box(-.016,.334,-.071,.38,.256,.009,'#dbe9ee',0,'light')
    w.box(-.016,.45,-.065,.38,.024,.006,'#4c8f99')
    for(let j=0;j<6;j++)w.box(-.083,.415-j*.032,-.064,.201-.013*(j%3),.007,.005,'#7c8e9a')
    for(let j=0;j<4;j++)w.box(.048+j*.031,.258+j*.015,-.064,.019,.059+j*.03,.005,j===3?'#d08551':'#59939d')
  }
  panel(w,0,.013,.204,.428,.026,.147,ink,.012,'rubber')
  for(let j=0;j<5;j++)w.box(0,.029,.152+j*.026,.403,.008,.02,slate)
  w.ball(.312,.021,.205,.036,.024,.057,ink,'paint')
  w.beam(.311,.027,.187,.311,.045,.184,.006,steel,8)
}

export function broadcastConsole(w){
  const b=(x,y,z,W,h,d,c,m='paint')=>w.box(x,y,z,W,h,d,c,0,m)
  const knob=(x,y,z,r,c)=>w.beam(x,y,z,x,y,z+.024,r,c,14,'paint')
  panel(w,0,.116,-.081,.537,.212,.307,slate,.022,'paint')
  b(0,.117,.076,.515,.178,.016,ink)
  w.sign('年 级 广 播',0,.172,.089,.188,.052,'#fff7cc')
  b(-.129,.103,.087,.172,.065,.009,'#101b21')
  for(let j=0;j<10;j++)for(let k=0;k<2;k++){
    b(-.196+j*.015,.09+k*.023,.093,.01,.012,.004,j<4?'#79e6a7':j<8?'#86764d':'#773d3c',j<4?'light':'paint')
  }
  for(let j=0;j<3;j++){
    const x=.019+j*.062
    knob(x,.101,.084,.022,steel)
    b(x,.112,.11,.003,.014,.004,ink)
  }
  knob(.217,.102,.084,.027,'#d55245')
  b(.215,.166,.089,.018,.009,.006,'#7bf4b2','light')
  // A near-field speaker, tweeter and bass cone in a veneered enclosure.
  panel(w,.391,.199,-.076,.206,.392,.259,'#926341',.021,'wood')
  b(.391,.198,.057,.185,.354,.015,ink)
  for(const [y,r] of [[.144,.078],[.297,.039]]){
    knob(.391,y,.054,r,slate)
    knob(.391,y,.061,r*.82,'#172029')
    knob(.391,y,.069,r*.34,'#414850')
  }
  // Table microphone with curved adjustable neck, windscreen and live ring.
  panel(w,-.295,.03,.167,.181,.06,.171,ink,.035,'paint')
  b(-.295,.064,.207,.076,.016,.039,'#c7463c')
  w.cyl(-.295,.091,.137,.024,.037,.069,steel,14,'metal')
  const path=[[.117,.137],[.301,.137],[.384,.16],[.436,.203],[.464,.241]]
  for(let j=1;j<path.length;j++){
    const [y,z]=path[j-1],[Y,Z]=path[j]
    w.beam(-.295,y,z,-.295,Y,Z,.012,ink,10,'metal')
  }
  w.beam(-.295,.459,.234,-.295,.48,.264,.021,'#ff7560',14,'light')
  w.ball(-.295,.496,.289,.035,.037,.054,ink,'fabric')
  w.beam(-.295,.024,.09,-.223,.014,.004,.006,ink,8)
}
