import {tableUnits} from './diningPlan.js'
import {diningAnnex, openDoor} from './diningAnnex.js'
import * as T from 'three'

// Main dining room, in metres, with its west entrance at local (0, 13.5).
// Photo 18 shows the temporary dividers. The second walk-through shows open
// tables, a red entrance mat, air curtains and inset food pans. The spacing,
// food, wall graphics and sequence of seat numbers are interpretive.
const pi=Math.PI,H=pi/2,ivory='#fffdf1',steel='#979d9a',black='#2b2927'
const decal='食堂 · 座号与海报', paving='食堂 · 灰麻地砖'
const partitions='食堂 · 隔板与座号',warm='食堂 · 保温台'
const plane=new T.PlaneGeometry()
function materials(w){
  const canvas=document.createElement('canvas');canvas.width=1024;canvas.height=1536
  let c=canvas.getContext('2d'),seed=231
  const rand=()=> (seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296
  const disk=(x,y,r,col)=>{c.fillStyle=col;c.beginPath();c.arc(x,y,r,0,2*pi);c.fill()}
  c.textAlign='center';c.textBaseline='middle'
  for(let i=0;i<256;i++){
    const x=32+i%16*64,y=32+64*(i>>4)
    disk(x,y,30,'#16583e');disk(x,y,27,ivory);disk(x,y,25,'#08613d')
    c.fillStyle='#f8ffe9';c.font='bold '+(i<99?29:23)+'px Georgia,serif'
    c.fillText(String(i+1),x,y,46)
  }
  // Fan grille and blades share a cut-out texture.
  c.save();c.translate(247,1281)
  for(let i=0;i<4;i++){
    c.rotate(H);c.fillStyle='#555b58'
    c.fill(new Path2D('M0 0C65 -48 123 -75 202 -39Q235 35 160 66Q64 69 0 0'))
  }
  c.strokeStyle='#3c4140';c.lineWidth=3.5
  for(let i=0;i<92;i++){
    c.rotate(pi/46);c.beginPath();c.moveTo(0,0);c.lineTo(234,0);c.stroke()
  }
  for(let i=0;i<11;i++){
    c.beginPath();c.arc(0,0,44+i*19,0,2*pi);c.stroke()
  }
  c.lineWidth=10;c.beginPath();c.arc(0,0,234,0,2*pi);c.stroke()
  disk(0,0,54,'#9a9c94');disk(0,0,47,'#dedfd7')
  disk(-5,-6,37,'#b6b9af');disk(0,0,9,'#abad9d')
  c.restore()
  for(let i=0;i<3;i++){
    c.save();c.translate(502+173*i,1034)
    const wash=c.createLinearGradient(0,0,110,305)
    wash.addColorStop(0,['#b9cc85','#e4e3cd','#d8e2c3'][i])
    wash.addColorStop(1,['#a7c793','#c8d3c2','#b9cc9f'][i])
    c.fillStyle=wash;c.fillRect(0,0,170,305)
    c.save();c.beginPath();c.rect(0,0,170,305);c.clip()
    for(let j=0;j<9;j++){
      c.save();c.translate(167-j*9,4+(j%3)*5);c.rotate(j%2?-.63:.44)
      c.fillStyle=['#536b40','#8aa658','#447754'][j%3]
      c.beginPath();c.ellipse(0,6,5,14,0,0,pi*2);c.fill();c.restore()
    }
    c.restore()
    c.fillStyle=i===0?'#ffffef':'#754336';c.font='bold 27px KaiTi,serif'
    c.fillText(['不剩饭 · 不剩菜','光盘行动','均衡膳食'][i],85,63,150)
    disk(85,145,52,'#9fae99');disk(84,143,51,'#f4f2d9')
    disk(84,143,39,'#cdd1b4');disk(84,143,36,'#fffce5')
    if(i===1){
      c.lineWidth=4;c.strokeStyle='#6b4230'
      for(let j=0;j<2;j++){c.beginPath();c.moveTo(50+9*j,101);c.lineTo(132+5*j,178);c.stroke()}
    }else{
      for(let j=0;j<12;j++){
        const a=j*pi/6
        disk(84+22*Math.sin(a),142+19*Math.cos(a),8,['#d69445','#709344','#b74331'][j%3])
      }
      disk(84,141,16,'#f5edd1');disk(84,141,10,'#e7b237')
    }
    c.fillStyle='#394a38';c.font='bold 18px KaiTi,serif'
    c.fillText(['珍惜每一粒米','按需取餐','蔬果常相伴'][i],85,226)
    for(let j=0;j<5;j++)c.fillRect(22,246+j*8,126-(j===4?46:j%3*5),2)
    c.restore()
  }
  // Perforated return grille, kept in the poster atlas. The outer louvres
  // are separate geometry so the four vents read even from the doorway.
  c.save();c.translate(503,1343);c.scale(519/192,1)
  c.fillStyle='#e7e8e1';c.fillRect(0,0,192,192)
  c.beginPath();c.roundRect(3,3,186,186,23);c.clip()
  c.fillStyle='#444c4e';c.fillRect(0,0,192,192)
  c.fillStyle='#b1b7b6';c.fillRect(5,5,182,182)
  for(let j=0;j<45;j++)for(let i=0;i<45;i++)
    disk(7+4*i+2*(j%2),7+4*j,1.48,'#495051')
  c.restore()
  const map=new T.CanvasTexture(canvas)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  w.materials[decal]=new T.MeshBasicMaterial({name:decal,map,vertexColors:true,alphaTest:.31,side:T.DoubleSide})
  const floor=document.createElement('canvas');floor.width=floor.height=512;c=floor.getContext('2d')
  for(let i=0;i<4;i++)for(let j=0;j<4;j++){
    c.fillStyle='hsl(40,4%,'+(55+rand()*6)+'%)';c.fillRect(i*128,j*128,128,128)
    c.strokeStyle='#615f5a';c.strokeRect(i*128,j*128,128,128)
  }
  const pixels=c.getImageData(0,0,512,512)
  for(let i=0;i<pixels.data.length;i+=4){
    const b=35*(rand()-.5)
    for(let j=0;j<3;j++)pixels.data[i+j]+=b
  }
  c.putImageData(pixels,0,0)
  const tiles=new T.CanvasTexture(floor)
  tiles.colorSpace=T.SRGBColorSpace;tiles.anisotropy=4;tiles.wrapT=tiles.wrapS=T.RepeatWrapping
  w.materials[paving]=new T.MeshPhongMaterial({name:paving,map:tiles,vertexColors:true,shininess:30,specular:0x65605a})
  w.scales[paving]=2.4
  // A whole face of a tiled pier. The thin band and the stone veining
  // use a shared texture, avoiding separate tile meshes on every column.
  const ceramic=document.createElement('canvas')
  ceramic.width=256;ceramic.height=1536;c=ceramic.getContext('2d')
  for(const [top,height,rows,color] of [[0,944,7,'#fafaf6'],[980,556,4,'#eee6cd']]){
    const dx=256/3,dy=height/rows
    for(let i=0;i<3;i++)for(let j=0;j<rows;j++){
      c.save();c.translate(i*dx,top+j*dy)
      c.fillStyle=color;c.fillRect(0,0,dx+1,dy+1)
      c.beginPath();c.rect(0,0,dx,dy);c.clip()
      for(let k=0;k<35;k++){
        const a=rand()*dx,b=rand()*dy
        c.lineWidth=1+rand()*5;c.strokeStyle=rand()<.5?'#8e827013':'#ffffff35'
        c.beginPath();c.moveTo(a,b);c.quadraticCurveTo(a+rand()*10,b+14,a+16,b+33);c.stroke()
      }
      c.strokeStyle='#b5b2a6';c.lineWidth=1.4;c.strokeRect(0,0,dx,dy);c.restore()
    }
  }
  c.fillStyle='#f5f4ed';c.fillRect(0,944,256,36)
  c.fillStyle='#adaaa0';for(const y of [944,978])c.fillRect(0,y,256,2)
  for(const x of [38,128,218]){
    c.save();c.translate(x,962)
    c.strokeStyle='#798273';c.lineWidth=1.6;c.beginPath()
    c.moveTo(-20,7);c.quadraticCurveTo(-4,-7,19,3);c.stroke()
    for(let i=-1;i<=1;i++){
      c.fillStyle='#808a80';c.beginPath();c.ellipse(i*14,-3+i,5,2.3,i-.5,0,pi*2);c.fill()
    }
    for(let k=0;k<5;k++)disk(5*Math.cos(k*1.257),5*Math.sin(k*1.257),3.5,'#5b6572')
    disk(0,0,2.7,'#e7c999');c.restore()
  }
  const face=new T.CanvasTexture(ceramic)
  face.colorSpace=T.SRGBColorSpace;face.anisotropy=4
  const pierName='食堂 · 花边瓷砖'
  w.materials[pierName]=new T.MeshPhongMaterial({name:pierName,map:face,vertexColors:true,shininess:44,specular:0x555451})
  // Bake the warm wash of the counter lights into one material, without extra
  // point lights that would affect the render cost of the whole campus.
  w.materials[warm]=new T.MeshPhongMaterial({name:warm,vertexColors:true,emissive:0x704526,shininess:43,specular:0xffd9a8})
}
function print(w,x,y,z,W,D,X,Y,dX,dY,yaw=0,rx=0){
  const rot=rx?new T.Quaternion().setFromEuler(new T.Euler(rx,0,0)):null
  w.add(plane,x,y,z,W,D,1,'#ffffff',yaw,decal,rot,{x:(X+1)/1024,y:1-(Y+dY-1)/1536,w:(dX-2)/1024,h:(dY-2)/1536})
}
function mesh(v,t){
  const g=new T.BufferGeometry()
  g.setAttribute('position',new T.Float32BufferAttribute(v,3));g.setIndex(t);g.computeVertexNormals();return g
}
// The moulded seat has a shallow scoop and a rounded square rim.
const stool=(()=>{
  const v=[],t=[],n=12
  for(let j=0;j<3;j++)for(let k=0;k<n;k++){
    const a=2*pi*k/n,r=[.98,1,.89][j],f=x=>Math.sign(x)*Math.abs(x)**.38
    v.push(r*f(Math.cos(a)),[-.75,.44,.85][j],r*f(Math.sin(a)))
    let i=j*n+k,b=j*n+(k+1)%n
    if(j<2)t.push(i,i+n,b,b,i+n,b+n)
    else t.push(i,n*3,b)
    if(j===0&&k>0&&k<n-1)t.push(0,i,b)
  }
  v.push(0,.32,0)
  return mesh(v,t)
})()
const screen=(()=>{
  const v=[],t=[],profile=[[-.5,-.5],[.5,-.5],[.5,.44],[.49,.485],[.475,.5],[-.475,.5],[-.49,.485],[-.5,.44]]
  const n=profile.length
  for(const z of [-.5,.5])for(const [x,y] of profile)v.push(x,y,z)
  for(let i=0;i<n;i++){
    const j=(i+1)%n;t.push(i,j,i+n,j,j+n,i+n)
    if(i>0&&j)t.push(0,j,i,n,n+i,n+j)
  }
  return mesh(v,t)
})()
function pedestal(w,x,z,top,width){
  w.box(x,.079,z,width,.018,width,'#494f50',0,'metal')
  w.box(x,.1,z,width-.009,.026,width-.009,'#bbc1be',0,'brushed')
  w.box(x,(top+.11)*.5,z,.054,top-.11,.054,'#989e9d',0,'brushed')
}
function station(w,x,z){
  w.hit(x,.745,z,1.68,1.35,2.88)
  // One continuous enamel rim. Each row of four seats is welded to a
  // common square tube. Each yellow seat has a square steel foot.
  w.box(x,.814,z,.832,.063,2.85,ivory,0,'paint')
  w.box(x,.848,z,.765,.009,2.786,z>13&&x<0?(x< -17?'#94c8c8':'#4ab3c1'):'#43bece',0,'resin')
  w.box(x,.758,z,.069,.051,2.474,'#777b76',0,'metal')
  for(const s of [-1,1]){
    pedestal(w,x,z+s*1.151,.779,.144)
    w.box(x,.756,z+s*1.151,.659,.052,.069,steel,0,'metal')
    const X=x+s*.634
    w.box(X,.453,z,.058,.066,2.312,'#848886',0,'brushed')
    for(const t of [-1.071,-.359,.359,1.071])pedestal(w,X,z+t,.427,.138)
    for(const dz of [-1.071,-.359,.359,1.071]){
      const colors=w.batch('resin').c,start=colors.length
      w.add(stool,X,.511,z+dz,.181,.035,.196,'#ffbf16',0,'resin')
      w.seat(X,.5222,z+dz,-s*H,'餐凳')
      // Shade the rolled underside so the profile survives diffuse lighting.
      for(let k=start;k<start+36;k++)colors[k]=Math.round(colors[k]*.55)
    }
  }
}
function divider(w,x,z,id){
  for(let half of [-1,1]){
    const Z=z+.715*half
    w.add(screen,x,1.131,Z,1.368,.558,.018,'#d9d7ec',H)
    w.add(screen,x,1.121,Z,.766,.547,.016,'#c6c4dd')
    for(let t of [-1,1]){
      w.box(x+.32*t,.86,Z,.105,.022,.072,'#fff8ed')
      for(let s of [-1,1]){
        print(w,x+s*.013,1.324,Z+t*.59,.103,.103,64*(id%16),64*(id>>4),64,64,H*s)
        id++
      }
    }
  }
}
// A pressed-metal recess with a rolled lip and a sloping inner edge. Used
// both for the large serving pans and for the individual wells of a tray.
const pan=(()=>{
  const v=[],t=[],n=16
  for(const [r,y] of [[.88,0],[.98,.92],[1,.98],[.98,1],[.88,1],[.841,.88],[.76,.21],[.707,.15]]){
    const first=v.length/3
    for(let i=0;i<n;i++){
      const a=i*pi/8,f=k=>Math.sign(k)*Math.abs(k)**.31
      v.push(r*.5*f(Math.cos(a)),y,r*.5*f(Math.sin(a)))
      const p=first+i,q=first+(i+1)%n
      if(first)t.push(p-n,p,q-n,q-n,p,q)
    }
  }
  const center=v.length/3
  v.push(0,.15,0)
  for(let i=0;i<n;i++)t.push(center-n+i,center,center-n+(i+1)%n)
  return mesh(v,t)
})()
// Tangent highlights and a darker inner bevel keep the stamped recesses
// legible even from a distance in the diffuse light of the dining hall.
const profileShade=[.22,.38,.9,1,.87,.32,.19,.57,.68]
function recess(w,x,y,z,width,height,depth){
  const colors=w.batch('metal').c,offset=colors.length
  w.add(pan,x,y,z,width,height,depth,'#edf4f6',0,'metal')
  for(let i=0;i<pan.attributes.position.count;i++){
    const light=profileShade[i>>4]*(.88+.12*Math.cos(i*pi/4))
    const k=offset+i*3
    for(let c=k;c<k+3;c++)colors[c]=Math.round(colors[c]*light)
  }
}
function tray(w,x,z,a,sticks){
  w.at(x,z,a,()=>{
    w.box(0,.856,0,.383,.006,.266,'#798387',0,'metal')
    w.box(0,.86,0,.393,.005,.276,'#bdc7cb',0,'metal')
    for(let [u,v,b,d] of [[-.091,.053,.198,.154],[.102,.053,.176,.154],[-.128,-.08,.123,.102],[0,-.08,.123,.102],[.128,-.08,.123,.102]])
      recess(w,u,.862,v,b,.03,d)
    // Five wells stay inside the table dividers and clear of the hand rig.
    const variant=Math.abs(Math.round(13*x+21*z))%3
    for(const [u,v,r,col] of [[-.091,.05,.075,'#fff5df'],[.102,.051,.064,'#72a446'],[-.128,-.081,.041,'#c3793e'],[0,-.081,.042,'#efac37'],[.128,-.081,.042,variant?'#af4b32':'#ecd3a1']]){
      w.add(morsel,u,.898,v,r,.032,r*.816,col,0)
      for(let j=0;j<9;j++){
        const t=2.4*j+variant,l=r*Math.sqrt(j/10)*.841
        const tint=u<0&&v>0?'#fff8e9':j%3?col:v>0?'#b4c950':j===6?'#648341':'#eec07e'
        w.add(morsel,u+l*Math.sin(t),.925-.017*l/r,v+l*.74*Math.cos(t),r*.35,.012+j%3*.004,r*.259,tint,t)
      }
    }
    const side=sticks?-1:1
    w.cyl(.251*side,.902,-.013,.085,.048,.095,ivory,18)
    w.cyl(.251*side,.951,-.013,.087,.087,.008,steel,18,'metal')
    w.cyl(.251*side,.956,-.013,.078,.079,.004,'#c38b49',18)
    for(let i=0;i<6;i++)w.add(morsel,.251*side+.045*Math.sin(i),.959,-.013+.039*Math.cos(i),.013,.003,.009,i%2?'#437632':'#fee4ac',i)
    if(sticks)for(let s of [-1,1])w.beam(.071,.864,.154+s*.006,-.17,.864,.146+s*.005,.004,'#6d432b',7)
  })
}
function fan(w,x,z,angle){
  w.at(x,z,angle,()=>{
    w.box(0,2.648,.024,.145,.223,.06,'#414441')
    w.beam(0,2.605,.035,0,2.707,.187,.033,black,6)
    w.beam(0,2.67,.127,0,2.604,.35,.088,'#c2c6c5',10)
    // Back and front of the tilted guard share a grille texture.
    print(w,0,2.63,.268,.62,.62,0,1034,496,496,0,.28)
    print(w,0,2.603,.361,.675,.675,0,1034,496,496,0,.28)
    for(const a of [0,H,pi,-H]){
      const dx=Math.sin(a),dy=Math.cos(a)
      w.beam(.293*dx,2.63+.281*dy,.268+.081*dy,.316*dx,2.603+.304*dy,.361+.087*dy,.008,black,5)
    }
  })
}
function pier(w,x,z){
  w.hit(x,1.868,z,.615,3.626,.615)
  for(const a of [0,H,pi,-H]){
    w.add(plane,x+.3165*Math.sin(a),1.868,z+.3165*Math.cos(a),.633,3.626,1,ivory,a,
      '食堂 · 花边瓷砖',null,{x:0,y:0,w:1,h:1})
  }
  w.box(x,.084,z,.643,.032,.643,'#918d82')
  fan(w,x,z+.312,0)
}
function tiledHall(w,width){
  // Repeat a complete wall tile face so the floral frieze lines up with the columns.
  const count=Math.ceil(width/.89),dx=width/count
  for(let j=0;j<count;j++)w.add(plane,(j+.5)*dx-width/2,1.868,0,dx+.002,3.626,1,
    '#fffefa',0,'食堂 · 花边瓷砖',null,{x:0,y:0,w:1,h:1})
  for(const [j,u] of [-.38,-.16,.015,.22,.37].entries())
    print(w,u*width,2.128,.019,.676,1.193,502+173*(j%3),1034,170,305)
}
function suspended(w,x,z){
  w.box(x,3.533,z,1.433,.113,1.369,'#f6f3e6')
  w.box(x,3.455,z,1.296,.051,1.264,'#e2e4df')
  w.box(x,3.416,z,1.026,.049,1.026,'#edece4')
  for(const a of [0,H,pi,-H])w.at(x,z,a,()=>{
    w.box(0,3.428,.566,.956,.013,.097,'#353e42')
    w.tilt(0,3.414,.566,.918,.012,.064,'#c8cfcd',-.32)
  })
  print(w,x,3.389,z,.886,.886,503,1343,519,192,0,H)
}
const morsel=new T.IcosahedronGeometry(1,0)
function serving(w,j,style){
  const x=.61*j,k=(j+3+style*2)%7
  recess(w,x,.982,.349,.598,.105,.594)
  if(k!==6){
    const base=['#c67a31','#879835','#c8a87a','#b8492d','#7f9b33','#dfab46'][k]
    w.box(x,1.028,.349,.449,.035,.451,base)
    for(let i=0;i<25;i++){
      const a=i*2.39+style,dx=(i%5-2)*.09,dz=(Math.floor(i/5)-2)*.089
      const c=i%11===0?'#54813b':i%7===1?'#d35734':i%4?'#fff2d5':base
      w.add(morsel,x+dx,1.044+.014*Math.cos(a),.349+dz,.078,.036,.054,i%3?base:c,a)
    }
  }
  if(j%2===0){
    const u=x-.083
    const y=k===6?.998:1.055
    recess(w,u,y,.294,.143,.044,.124)
    w.beam(u+.047,y+.042,.279,u+.247,1.36,-.002,.009,'#e4e3de',8,'metal')
    w.beam(u+.204,1.308,.058,u+.26,1.378,-.023,.017,'#533e35',8)
  }
}
// Each strip is a single decal. Names and prices are period-style examples.
const menuKey='食堂 · 价目表'
function menuSheet(w){
  const entries=[
    '鲜肉包 红豆包 香芋酥 蛋挞 奶黄包 花卷 馒头 蒸饺 糯米鸡 葱油饼',
    '白切鸡 红烧鱼 西红柿炒蛋 香菇滑鸡 豆腐 蒸水蛋 时蔬 紫菜蛋汤 白饭 杂粮饭',
    '蒸排骨 土豆牛肉 肉末茄子 豆角炒肉 蒜蓉菜心 冬瓜焖鸭 凉拌青瓜 咕噜肉 炒三丝 豉油鸡',
    '叉烧饭 鸡扒饭 牛肉饭 烧鸭饭 咖喱鸡饭 肉酱意粉 炒牛河 云吞面 汤米粉 陈村粉',
    '米饭 杂粮饭 红薯 玉米 冬瓜汤 老火汤 莲藕汤 绿豆沙 小米粥 白粥',
    '炸油条 炸春卷 芝麻球 咸水角 夹口酥 咸豆糕 每日蛋 炸馒头 鸡蛋糕 蛋挞'
  ]
  const price=[[2,1.5,2,2,1.5,1,1,3,4,1.5],[4,3,2,4,1.5,1.5,1,1,.5,1],
    [4,4,2,2,1.5,3,1.5,4,2,4],[7,7,8,7,7,6,6,5,5,5],[.5,1,1.5,1.5,1,3,2,1.5,1,1],[1.5,1.5,1,1,1,1,2,1,2,2]]
  const a=document.createElement('canvas');a.width=1536;a.height=6*112
  const g=a.getContext('2d')
  g.textBaseline='middle'
  for(let j=0;j<6;j++){
    const top=j*112
    let grad=g.createLinearGradient(0,0,1536,0)
    grad.addColorStop(0,'#b5dd73');grad.addColorStop(.25,'#f7f9d7');grad.addColorStop(.88,'#fffae8');grad.addColorStop(1,'#c4e793')
    g.fillStyle=grad;g.fillRect(0,top,1536,112)
    entries[j].split(' ').forEach((name,i)=>{
      const x=307*(i>>1),y=top+30+52*(i%2)
      if(i%2===0&&i){g.fillStyle='#89b759';g.fillRect(x,top+8,2,96)}
      g.textAlign='left';g.font='bold 36px Microsoft YaHei';g.fillStyle='#154738'
      g.fillText(name,x+17,y,171)
      g.textAlign='right';g.fillStyle='#a63432';g.font='bold 37px Georgia'
      g.fillText(price[j][i].toFixed(2),x+283,y,92)
    })
  }
  const map=new T.CanvasTexture(a);map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  w.materials[menuKey]=new T.MeshBasicMaterial({name:menuKey,map,vertexColors:true})
}
function menu(w,style){
  w.box(0,2.333,.817,4.714,.347,.073,'#65913b',0,'paint')
  w.add(plane,0,2.333,.86,4.651,.316,1,'#fff',0,menuKey,null,{x:0,y:1-(style+1)/6,w:1,h:1/6})
  for(let j=-1;j<=1;j++){
    const x=j*1.543
    w.beam(x,3.168,.877,x,3.168,1.017,.046,black)
    for(let k=0;k<8;k++){
      const p=t=>[x,3.164+.213*Math.sin(t),1.009+.207*(1-Math.cos(t))]
      w.beam(...p(k*pi/8),...p((k+1)*pi/8),.012,black,6)
    }
    w.cyl(x,3.143,1.423,.04,.088,.093,black,12)
    w.cyl(x,3.092,1.423,.081,.079,.013,'#fff7d3',12,'light')
  }
  // Stacked crockery on the shelf behind the glass.
  w.box(0,1.543,-.119,4.387,.042,.369,'#b6c1c0',0,'brushed')
  for(let j of [-1,1]){
    w.box(j*1.902,1.379,-.176,.046,.31,.063,steel,0,'metal')
    for(let i=0;i<3;i++){
      let x=j*(1.24+i*.294)
      for(let k=0;k<3+(i+style)%4;k++){
        w.cyl(x,1.604+.039*k,-.11,.121,.062,.079,'#e6e9e4',14)
        w.cyl(x,1.639+.039*k,-.11,.125,.124,.012,'#97b4c1',14)
      }
    }
  }
  w.beam(-1.987,1.909,.775,-1.987,1.909,.806,.199,'#66953d',26)
  w.beam(-1.987,1.909,.806,-1.987,1.909,.813,.18,'#e4ee9c',26,'light')
  w.sign(String(11+style),-1.987,1.911,.819,.298,.292,'#bf4126')
}
function counter(w,style){
  const title=['风味面点','大众套餐','现炒小菜','特色风味','主食汤品','点心'][style]
  const dark='#353635',green='#1c7054'
  w.wall(0,.508,.159,4.74,.935,1.309,'#f7ede1',0,'mosaic')
  w.hit(0,1.48,.91,4.744,2.91,.2)
  w.box(0,.978,.297,4.744,.041,1.388,'#cdd4d2',0,'metal')
  w.box(0,1.032,.857,4.744,.11,.34,dark,0,'granite')
  w.box(0,1.032,-.166,4.744,.104,.427,'#bdb49f',0,warm)
  w.box(0,.157,.819,4.743,.18,.035,'#6e6256',0,'granite')
  w.box(0,1.897,-.396,4.742,2.632,.144,'#9e927e',0,warm)
  w.box(0,2.87,.184,4.744,.56,1.287,'#f2eee4')
  w.box(0,2.87,.861,4.743,.504,.089,green)
  w.box(0,2.625,.918,4.743,.024,.047,'#eee1a8',0,'light')
  w.box(0,2.87,.918,4.605,.452,.034,'#bee2b7',0,'light')
  w.sign('华南师范大学附属中学食堂',.14,2.905,.944,3.261,.279,'#184863')
  w.box(0,2.572,.91,4.742,.142,.074,'#237e68')
  w.sign(title,0,2.571,.954,1.06,.126,'#fffbdc')
  w.box(0,.445,.82,4.74,.157,.031,'#dfa59b',0,'tiles')
  menu(w,style)
  for(let s of [-1,1]){
    w.box(2.31*s,1.924,.583,.097,1.91,.096,steel,0,'brushed')
    w.box(s*2.252,1.031,.348,.235,.105,.6,'#c0b6a0',0,warm)
    w.box(s*2.345,1.88,.159,.054,1.955,1.027,'#ad9c81',0,warm)
  }
  for(let j=-3;j<=3;j++)serving(w,j,style)
  // Accessible openings along the low edge of the clear splashguard.
  for(let i=-1;i<=1;i++){
    const u=i*1.544
    w.box(u,2.553,.335,1.428,.153,.556,'#b2a18b',0,warm)
    w.box(u,2.467,.338,1.405,.059,.439,'#ffe3ac',0,'light')
    w.box(u,2.493,.616,1.389,.058,.029,'#ffcf83',0,'light')
    w.box(u,1.644,.763,1.55,.034,.059,'#abb7af',0,'metal')
    w.add(plane,u,2.105,.76,1.534,.918,1,'#8fb7b8',0,windowMat)
    w.box(u+.767,1.86,.759,.034,1.63,.05,steel,0,'metal')
    for(let j=0;j<3;j++)w.box(u,2.247+j*.018,.773,1.482,.007,.007,'#dce7df',0,windowMat)
  }
  // Counter-side payment display and small green lamp.
  const tx=style%2?1.59:-1.59
  w.box(tx,1.102,.903,.213,.036,.167,black)
  w.cyl(tx,1.207,.9,.02,.02,.211,black)
  w.tilt(tx,1.372,.918,.286,.217,.081,'#294872',-.253)
  w.tilt(tx,1.371,.922,.271,.199,.081,steel,-.253)
  w.tilt(tx,1.378,.958,.217,.133,.018,'#092e33',-.253)
  w.sign('0.00',tx,1.385,.999,.187,.097,'#e1ffff','#1559b8')
  w.box(tx+.105,1.316,.995,.028,.013,.011,'#87ed8f',0,'light')
  w.box(tx+.307,1.099,.91,.219,.025,.188,'#214979')
  w.sign('刷卡',tx+.309,1.044,1.032,.227,.087,'#eeffef','#2c5684')
  w.box(0,2.267,-.31,4.428,.029,.038,'#f6c789',0,'light')
  for(let j=-3;j<=3;j++)w.box(j*.61,1.72,-.318,.022,1.143,.021,'#ba9d7f',0,warm)
}
// One-storey visitor route. The counter and side hall meet at the inner
// corner. Keep counter lengths and column spacing independent of seat IDs.
const windowMat='食堂 · 透明玻璃', displays='食堂 · 屏幕'
function glazing(w){
  w.materials[windowMat]=new T.MeshPhongMaterial({name:windowMat,vertexColors:true,transparent:true,opacity:.145,depthWrite:false,side:T.DoubleSide,shininess:63})
  const el=document.createElement('canvas');el.width=1024;el.height=512
  const c=el.getContext('2d')
  // Draw small schematic canteen kitchen feeds for the three suspended screens.
  function rect(x,y,W,D,col){c.fillStyle=col;c.fillRect(x,y,W,D)}
  function word(t,x,y,size,col){c.fillStyle=col;c.font='bold '+size+'px Microsoft YaHei,sans-serif';c.textBaseline='middle';c.fillText(t,x,y)}
  for(let i=0;i<3;i++){
    c.save();c.translate(i*340,0);c.beginPath();c.rect(0,0,340,200);c.clip()
    rect(0,0,340,200,'#909da6');rect(0,115,340,85,'#425469')
    for(let j=0;j<8;j++){
      const u=j*49-20*i
      rect(u,15,46,33,j%2?'#748190':'#b1c2ca')
      rect(u+2,18,41,21,'#354257');rect(u+4,20,39,3,'#bfccd3')
      rect(u,57,45,38,'#a4b9c0');rect(u,97,45,18,'#6c7984')
    }
    c.save();c.transform(1,.08*(i-1.4),-.56,.59,34*i,71)
    for(let k=0;k<2;k++){
      const y=k*111
      rect(-60,y+53,510,25,'#374559');rect(-60,y,510,56,'#bacace')
      for(let j=-1;j<7;j++){
        rect(j*67,y+3,62,46,'#536574');rect(j*67+3,y+5,56,38,['#938263','#969e96','#6d816e'][(j+1+i+k)%3])
        rect(j*67+2,y+6,3,29,'#d4dee2')
      }
    }
    c.restore()
    for(let k=0;k<2;k++){rect(60+148*k-i*27,1,7,148,'#333e49');rect(60+148*k-i*27,1,2,141,'#b6c9c8')}
    for(let k=0;k<100;k++)rect(0,k*2,340,1,'#101d322e')
    rect(0,0,340,27,'#0f1c31b5');word('明厨亮灶    /    '+['备餐间','烹调间','分餐间'][i],12,14,15,'#e0edff');rect(319,10,6,6,'#99f0bb')
    c.restore()
  }
  rect(0,202,1024,200,'#140f17')
  c.shadowBlur=9;c.shadowColor='#fc271d'
  word('珍惜粮食，按需取餐',65,254,64,'#fc3820')
  word('文明用餐，自觉排队',65,346,64,'#ff3a23')
  c.shadowBlur=0
  for(let i=0;i<1024;i+=5)rect(i,202,1.3,199,'#240f0c91')
  for(let i=202;i<402;i+=5)rect(0,i,1024,1.3,'#240f0c91')
  const m=new T.CanvasTexture(el);m.anisotropy=4;m.colorSpace=T.SRGBColorSpace
  w.materials[displays]=new T.MeshBasicMaterial({map:m,vertexColors:true,name:displays})
}
function suspendedScreens(w){
  for(const x of [-2.13,2.1]){
    for(const s of [-1,1])w.cyl(x+s*1.48,3.25,10.56,.026,.026,.77,'#403f37',7,'metal')
    const n=x<0?3:1,W=x<0?1.34:3.94
    for(let j=0;j<n;j++){
      const a=x+(j-(n-1)/2)*(W+.022)
      w.box(a,2.745,10.56,W,.816,.124,'#1a1c1f')
      w.box(a,2.73,10.48,W*.7,.45,.063,'#292a2b')
      w.add(plane,a,2.746,10.625,W-.066,.748,1,'#fff',0,displays,null,
        {x:n>1?(j*340+2)/1024:0,y:n>1?313/512:112/512,w:n>1?336/1024:1,h:196/512})
      w.box(a+.45*W,2.352,10.626,.016,.011,.008,'#6adb92',0,'light')
    }
  }
}
function hallColumn(w,x,z){
  w.cyl(x,1.879,z,.344,.344,3.636,'#eddbbc',24,'reeds')
  w.hit(x,1.85,z,.65,3.7,.65)
  w.cyl(x,.139,z,.36,.36,.144,'#856e61',24,'granite')
  w.cyl(x,3.399,z,.384,.348,.158,'#f2e6d0',24)
}
function ceilingFan(w,x,z){
  const mint='#84b29e'
  w.cyl(x,3.356,z,.023,.023,.59,'#cfded4',8)
  w.cyl(x,3.553,z,.108,.069,.125,mint,10)
  w.cyl(x,3.07,z,.133,.12,.118,mint,16)
  w.cyl(x,3.011,z,.11,.077,.026,'#cad9c4',12)
  for(let i=0;i<3;i++)w.at(x,z,i*2*pi/3+x,()=>{
    w.box(.14,3.062,0,.18,.02,.074,'#567567')
    w.tilt(.477,3.052,.018,.559,.018,.136,mint,.16)
  })
}
function entryHall(w){
  // Recess the counters 3 m behind their old line to leave a broad turning aisle.
  w.box(-12.75,.052,4.68,36.5,.034,17.64,'#ede0c9',0,'floor')
  w.box(0,.052,13.72,8.4,.034,.45,'#d4bdad',0,'granite')
  w.box(-12.75,3.717,4.69,36.53,.117,17.66,'#fffbe9')
  w.box(-25.97,3.829,4.69,10.08,.19,17.83,'#d7c5b2')
  w.wall(0,3.545,13.38,8.45,.372,.24,ivory)
  for(let s of [-1,1]){
    hallColumn(w,s*4.42,13.064)
    w.box(4.42*s,3.51,4.61,.49,.42,17.28,'#fff7dd')
  }
  for(let z of [-3.87,2.2,7.13,13.24])w.box(-12.75,3.509,z,36.47,.335,.327,ivory)
  w.wall(-15.21,1.877,13.373,22.28,3.75,.245,'#f5e3c6',0,'tiles')
  w.box(-15.21,.68,13.22,22.27,1.238,.072,'#e9cbac',0,'tiles')
  w.box(-15.21,.171,13.165,22.27,.2,.068,'#846255',0,'granite')
  for(let x of [-25.97,-15.33,-4.84])fan(w,x,13.051,pi)
  for(let x of [-8,-13,-18,-23,-28])for(let z of [8.14,11.883]){
    w.box(x,3.586,z,2.03,.103,.195,'#e1ded4')
    w.box(x,3.518,z,1.94,.046,.157,'#ffffde',0,'light')
  }
  for(let x of [-3.01,2.96])for(let z of [-2.15,.43,5.28,9.12,11.88]){
    w.box(x,3.594,z,.18,.118,1.81,'#cdcbbd')
    w.box(x,3.518,z,.14,.043,1.74,'#fffdee',0,'light')
  }
  for(let x of [-28.3,-23.2,-18,-12.8,-7.6,0])ceilingFan(w,x,9.6)
  for(let v of [4.18,-1.18])ceilingFan(w,0,v)
  suspendedScreens(w)
  // The front axis terminates at a tiled wall, not a door or occupied space.
  w.wall(0,1.862,-4.066,42,3.741,.25,'#f9f2dd',0,'tiles')
  w.box(.49,.68,-3.912,9.84,1.232,.074,'#ead6bc',0,'tiles')
  w.box(.49,.155,-3.87,9.84,.194,.052,'#77604b',0,'granite')
  w.box(.49,1.31,-3.846,9.84,.049,.079,'#ae9876',0,'brushed')
  w.at(.48,-3.903,0,()=>gardenPanel(w))
  for(let x of [-3.4,4.26]){
    w.cyl(x,.347,-3.445,.313,.234,.58,'#b47756',12,'ceramic')
    w.hit(x,.484,-3.445,.655,.95,.639)
    for(let j=0;j<11;j++){
      let a=j*2.4,r=.155+.026*(j%5)
      w.beam(x,.592,-3.445,x+Math.sin(a)*r,.875+.14*(j%5),-3.445+Math.cos(a)*r,.046,'#3d7036',6)
      w.bush(x+Math.sin(a)*r,.889+.14*(j%5),-3.445+Math.cos(a)*r,.163,.289,.186,['#619047','#466e39','#76a65c'][j%3])
    }
  }
  for(const x of [-23.86,-19.74,-15.62,-11.5,-7.38])w.at(x,13.137,pi,()=>{
    w.box(0,1.787,0,3.733,1.62,.09,steel,0,'metal')
    w.box(0,1.787,.057,3.655,1.551,.03,'#9cbbab')
    w.sign(['食品安全','文明餐厅','食堂公示栏','一周食谱','营养与健康'][Math.round((x+23.86)/4.12)],0,2.372,.078,3.607,.33,'#fffde8','#247261')
    for(let j=-2;j<=2;j++){
      w.box(j*.703,1.625,.081,.648,.967,.018,'#fcf9e8')
      w.box(j*.703,1.973,.095,.451,.071,.016,'#a34330')
      for(let k=0;k<8;k++)w.box(j*.703,1.854-k*.082,.095,.508-(k%3)*.04,.019,.008,'#778b81')
    }
  })
}
function gardenPanel(w){
  // Garden and teaching wings, in a horizontal enamel school mural.
  const name='食堂 · 聚清园壁画'
  const c=document.createElement('canvas'); c.width=1536;c.height=480
  const g=c.getContext('2d')
  const box=(x,y,a,b,color)=>{g.fillStyle=color;g.fillRect(x,y,a,b)}
  const disk=(x,y,a,b,color)=>{g.fillStyle=color;g.beginPath();g.ellipse(x,y,a,b,0,0,2*pi);g.fill()}
  const sky=g.createLinearGradient(0,0,0,350)
  sky.addColorStop(0,'#79b9d1');sky.addColorStop(1,'#f6efd0')
  box(0,0,1536,480,sky)
  for(let i=0;i<28;i++)disk((i*499)%1540,54+42*Math.sin(i),70+(i%7)*15,7+14*(i%3)/2,'#fffae175')
  for(let i=0;i<28;i++)box(i*59,115+62*Math.sin(i*4),47,238,'#7398a666')
  box(0,319,1536,162,'#7f9760')
  for(let s of [-1,1]){
    g.save();if(s>0){g.translate(1536,0);g.scale(-1,1)}
    box(0,94,546,222,'#d1c6a5')
    for(let j=0;j<6;j++)for(let i=0;i<7;i++){
      let x=i*78,y=102+j*35
      box(x,y,73,24,'#3c5760');box(x,y+15,74,16,'#f4e6c5')
      disk(x+39,y+24,20,12,'#cfbfa5');box(x+19,y+15,40,13,'#fff4de')
    }
    for(let i=0;i<82;i++){
      const x=i*7.5,y=318+Math.cos(i*21)*12
      disk(x,y,14+8*Math.sin(i),20,['#517959','#376557','#a2c069'][i%3])
    }
    g.restore()
  }
  for(let i=0;i<3;i++){box(540+i*17,166-i*12,456-i*34,170,'#f7e9d5')}
  for(let j=0;j<4;j++)box(550,182+j*36,436,21,'#567482')
  for(let i=0;i<11;i++)box(550+i*42,178,12,149,'#c18969')
  disk(768,408,577,61,'#e0d8bd');disk(768,408,552,56,'#46918a')
  for(let i=0;i<12;i++)disk(768+548*Math.cos(i*pi/6),406+58*Math.sin(i*pi/6),19,19,'#eadeb5')
  g.strokeStyle='#fff2d4';g.lineWidth=21;g.beginPath();g.moveTo(252,400);g.quadraticCurveTo(768,300,1284,400);g.stroke()
  g.font='bold 50px SimSun,serif';g.fillStyle='#14485c';g.textAlign='center';g.fillText('华南师范大学附属中学',768,84)
  const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace
  w.materials[name]=new T.MeshLambertMaterial({name,map:t,vertexColors:true})
  w.box(0,2.234,0,5.604,1.804,.118,'#886241',0,'oak')
  w.add(plane,0,2.234,.064,5.477,1.696,1,ivory,0,name,null,{x:0,y:0,w:1,h:1})
  for(let x of [-1.9,0,1.9])w.box(x,3.212,.238,1.472,.079,.068,'#fffce1',0,'light')
}
function windowBay(w,width,inside=false){
  const n=Math.ceil(width/4.43),span=width/n
  w.wall(0,.404,0,width,.807,.228,'#eee1bb',0,'tiles')
  w.wall(0,3.476,0,width,.58,.232,ivory,0,'tiles')
  w.hit(0,1.88,0,width,3.74,.183)
  for(let j=0;j<n;j++){
    const x=(j+.5)*span-width/2
    w.box(x,.819,0,span,.062,.312,'#d0c6b5',0,'granite')
    w.box(x,2.594,0,span,.074,.121,black)
    for(let i=-2;i<=2;i++)w.box(x+i*span/4,2.008,0,i%2?.051:.073,2.38,.092,'#392f2a')
    w.add(plane,x,2.008,0,span,2.38,1,'#87b6b9',0,windowMat)
    for(let s of [-1,1]){
      w.box(x,1.703,.064*s,span*.498,1.678,.043,'#423b37',0,windowMat)
      w.box(x+s*span*.24,1.721,.073,.044,1.716,.05,black)
      w.box(x,2.536,s*.071,span*.485,.037,.029,'#302e29')
    }
  }
  for(let j=0;j<=n;j++){
    const x=j*span-width/2
    w.wall(x,1.888,0,inside?.273:.481,3.746,.322,'#f9f5e8',0,'tiles')
    if(j!==0&&j<n&&!inside){
      fan(w,x,.167,0)
      print(w,x,1.801,.172,.426,.771,502+j%3*173,1034,170,305)
    }
  }
}
function service(w){
  // Four counters along the left, two along the return. A solid tiled
  // back-of-house core fills the blind side rather than leaving a hollow.
  w.wall(-13.765,1.863,3.251,13.97,3.722,9.603,'#eee2c9',0,'tiles')
  w.wall(-5.673,1.867,-1.46,2.248,3.724,.179,'#eee7d2',0,'tiles')
  w.wall(-25.37,1.873,8.797,.403,3.74,1.51,'#fff1dc',0,'tiles')
  w.wall(-5.384,1.872,8.797,1.682,3.74,1.596,'#f7e7c7',0,'tiles')
  w.box(-5.381,2.879,8.794,1.756,.506,1.683,'#17614f')
  w.at(-22.831,8.553,0,()=>counter(w,5))
  for(let i=0;i<3;i++)w.at(-18.087+4.744*i,8.553,0,()=>counter(w,i))
  for(let i=0;i<2;i++)w.at(-5.542,1+i*4.744,H,()=>counter(w,4-i))
  for(const [x,z,a] of [[-5.383,9.606,0],[-4.518,8.787,H]])w.at(x,z,a,()=>{
    w.sign('师生食堂',0,2.87,.036,1.47,.331,'#fff3c3','transparent')
    w.box(0,1.972,.018,.741,1.047,.054,'#29463d')
    print(w,0,1.973,.053,.68,.99,502,1034,170,305)
    w.box(0,.968,.043,1.694,.119,.127,'#373a36',0,'granite')
  })
  // A return wall behind the illuminated service apertures.
  w.box(-6.4,1.903,3.39,.854,3.721,9.547,'#eee6d0',0,'tiles')
  w.box(-13.42,3.462,8.451,14.26,.666,1.474,'#f5ecdb',0,'tiles')
  w.box(-5.62,3.46,3.347,1.538,.664,9.498,'#f7edd9',0,'tiles')
  w.box(-22.743,3.462,8.451,4.91,.666,1.474,ivory)
  for(const u of [-15.72,-10.97,-6.36])w.box(u,.077,10.966,.047,.009,2.794,'#826248')
  for(const v of [1.92,6.46])w.box(-3.018,.077,v,2.825,.009,.047,'#826248')
  // Low metal queue dividers leave both ends open for the turn.
  for(const x of [-15.72,-10.97]){
    for(let z of [10.03,11.56]){
      w.cyl(x,.111,z,.101,.117,.073,steel,12,'metal')
      w.cyl(x,.541,z,.03,.03,.826,'#babdb7',10,'metal')
    }
    for(let y of [.542,.938])w.beam(x,y,10.03,x,y,11.56,.031,'#cacdc2',10,'metal')
    w.hit(x,.533,10.798,.122,.93,1.643)
  }
}
function dining(w){
  // The two routes on the right are independent. The room is enclosed on
  // all four sides. A separate passage beyond the glazing goes outdoors.
  w.wall(20.862,1.87,2.99,.241,3.74,14.23,'#f5f2eb',0,'tiles')
  w.at(20.862,11.7,H,()=>openDoor(w,3.2))
  w.at(5.49,-1.047,-H,()=>windowBay(w,5.814,true))
  w.at(5.49,3,H,()=>openDoor(w,2.28))
  w.at(5.49,6.319,-H,()=>windowBay(w,4.36,true))
  w.at(13.18,8.5,pi,()=>windowBay(w,15.39,true))
  w.at(12.596,13.368,pi,()=>windowBay(w,16.384))
  w.box(5.49,2.942,3,.286,.342,2.54,ivory)
  w.at(5.305,3,-H,()=>{
    w.box(0,2.994,0,2.19,.322,.198,'#f6f7ed')
    for(let k=-2;k<=2;k++)w.box(0,2.974+k*.049,.116,2,.018,.058,'#626767')
  })
  for(let v of [-1.51,2.2,6.25])w.at(20.72,v,-H,()=>{
    if(v===2.2)fan(w,0,0,0)
    else print(w,0,2.18,.028,.716,1.26,502+(v<0?0:1)*173,1034,170,305)
  })
  for(let u of [8.44,12.79,17.26])fan(w,u,-3.917,0)
  w.box(13.247,.05,4.696,15.508,.038,17.59,'#f8f7f6',0,paving)
  w.box(13.247,3.71,2.215,15.51,.148,12.63,'#51482f')
  w.box(13.247,3.71,10.998,15.51,.148,4.987,'#fff8e4')
  for(let j=0;j<76;j++)w.box(5.586+j*.202,3.583,2.214,.092,.134,12.55,j%4?'#d2bca0':'#cbb493',0,'oak')
  for(let x of [7,10.1,13.2,16.3,19.4])for(let z of [-1.647,2.115,6.36,10.78]){
    w.box(x,3.492,z,.249,.089,1.969,'#b0aea1')
    w.box(x,3.431,z,.203,.042,1.883,'#fffee9',0,'light')
  }
  for(let x of [8.55,14.65,18.15])suspended(w,x,1.2)
  for(let x of [8.55,14.65,18.15])ceilingFan(w,x,10.45)
  // Behind the service windows there is no accessible dining area.
  w.wall(0,1.87,-8.85,42,3.74,9.312,'#ebddc5',0,'tiles')
  w.wall(-25.919,1.87,-.51,10.19,3.74,7.13,'#ebddc5',0,'tiles')
  w.wall(-28.1,1.87,-.87,5.8,3.74,14.74,'#f3e8ca',0,'tiles')
  w.wall(-30.88,1.87,9.985,.24,3.74,6.98,'#ece1be',0,'tiles')
  w.at(-30.736,9.95,H,()=>{
    fan(w,0,0,0)
    for(let i=-2;i<=2;i++){
      w.box(i*1.14,1.713,.062,.914,1.345,.06,'#be9657',0,'brushed')
      print(w,i*1.14,1.713,.099,.868,1.294,502+(i+3)%3*173,1034,170,305)
    }
  })
}
// A366/A367, in the memoir's canteen section. Each dish fits the same
// half table as the pressed trays, including when the dividers are shown.
function alumniLunch(w,x,z,noodles){
  w.at(x,z,-H,()=>w.elevate(.853,()=>{
    const china='#faf8ef',blue='#285280'
    const bowl=new T.LatheGeometry([[.039,0],[.051,.002],[.052,.01],[.078,.019],
      [.099,.036],[.116,.065],[.128,.091],[.129,.1],[.124,.1],[.122,.092],
      [.11,.068],[.08,.032],[.042,.021],[0,.021]].map(([r,h])=>new T.Vector2(r,h)),40)
    w.add(bowl,0,0,0,1,1,1,china,0,'ceramic')
    const rim=new T.TorusGeometry(.126,.002,5,48)
    if(noodles){
      const rot=new T.Quaternion().setFromAxisAngle(new T.Vector3(1,0,0),H)
      for(const y of [.091,.1])w.add(rim,0,y,0,1,1,1,blue,0,'ceramic',rot)
      for(let j=0;j<36;j++)w.at(0,0,j*pi/18,()=>{
        w.tilt(0,.089,.126,.012,.014,.002,blue,.39,.65)
        w.tilt(0,.091,.12,.013,.016,.003,blue,.39,-.65)
      })
      w.cyl(0,.068,0,.119,.091,.031,'#d58b33',36,'resin')
      for(let j=0;j<9;j++){
        const pts=[]
        for(let k=0;k<13;k++){
          const t=k*.72+j*2.4,r=.048+.022*Math.sin(t*2+j*.9)
          pts.push(new T.Vector3(r*Math.cos(t),.085+j*.0016+.004*Math.sin(k*1.8+j),r*Math.sin(t)))
        }
        w.add(new T.TubeGeometry(new T.CatmullRomCurve3(pts),35,.0029,5),0,0,0,1,1,1,j%2?'#ffedaa':'#f9df9c')
      }
      for(let i=0;i<11;i++){
        const a=1.32+i*.189
        w.ball(.091*Math.cos(a),.087+i%2*.004,.087*Math.sin(a),.011,.008,.007,i%3?'#b36b24':'#df963f')
      }
      w.ball(.048,.097,-.056,.051,.009,.046,'#d58126')
      w.ball(.047,.1,-.056,.048,.01,.044,'#fff0b1')
      w.ball(.051,.11,-.055,.024,.011,.025,'#f3a830')
      for(const s of [-1,1])w.beam(.016,.101,.008+s*.006,.225,.117,-.055+s*.014,.0044,'#602915',7,'oak')
    }else{
      w.cyl(0,.069,0,.107,.073,.061,'#49522a',30)
      w.cyl(0,.099,0,.103,.104,.006,'#f3a320',30)
      for(let j=0;j<15;j++)w.at(0,0,j*2*pi/15,()=>{
        w.ball(0,.078,.093,.024,.025,.015,'#55612b')
        w.ball(0,.101,.087,.024,.006,.016,'#f2ad36')
      })
      w.ball(0,.1,0,.074,.024,.074,'#fff6d7')
      for(let j=0;j<53;j++){
        const t=j*2.4,r=Math.sqrt(j/53)*.072
        w.add(morsel,r*Math.cos(t),.122-.017*r/.072,Math.sin(t)*r,.006,.004,.003,j%3?'#fff7db':'#e8d8ae',t)
      }
      for(let j=0;j<7;j++){
        const t=j*2.4
        w.add(morsel,.026+.033*Math.cos(t),.13+.006*Math.cos(t),.043*Math.sin(t),.027,.017,.016,j%2?'#93492c':'#af6145',t)
      }
    }
    for(let i=0;i<4;i++){
      const z=.024-i*.018
      w.beam(-.075,.111,z,-.105,.113,z+.039,.008,'#cfde84')
      w.add(morsel,-.071,.112+i*.001,z,.029,.015,.019,i%2?'#386e26':'#53852e',-1)
    }
    const y=noodles?.105:.133
    w.ball(-.026,y,.031,.032,.006,.022,'#b5b1a7','metal')
    w.beam(-.05,y,.029,-.219,y+.026,.048,.0062,'#b1b5ae',8,'metal')
  }))
}
function seating(w){

  // Shallow contact shadows remain visible when phone shadow maps are off.
  const cloth=document.createElement("canvas");cloth.width=128;cloth.height=192
  const c=cloth.getContext("2d");c.filter="blur(7px)"
  c.fillStyle="#251f1c4c";c.fillRect(32,22,64,148)
  for(const a of [-1,0,1])for(const b of [-1,1]){c.fillStyle="#211e18a0";c.fillRect(55+a*30,87+b*56,18,18)}
  const contact="食堂 · 桌底阴影",map=new T.CanvasTexture(cloth);map.colorSpace=T.SRGBColorSpace
  w.materials[contact]=new T.MeshBasicMaterial({name:contact,map,transparent:true,depthWrite:false,vertexColors:true})
  const flat=new T.Quaternion().setFromEuler(new T.Euler(-H,0,0))
  // Keep IDs stable and use the first 256 cells of the seat atlas.
  const rows=tableUnits
  for(const [x,z] of rows){
    station(w,x,z)
    w.add(plane,x,.076,z,2.65,3.87,1,ivory,0,contact,flat,{x:0,y:0,w:1,h:1})
  }
  for(const [i,s,t] of [[3,-1,.37],[6,-1,1.07],[7,1,-.36],[10,1,.36],[12,-1,-1.08],[14,-1,.36],[16,1,-.36],[20,1,1.06],[24,-1,-.36],[28,1,.36]]){
    const [x,z]=rows[i]
    if(i===14){
      alumniLunch(w,x-.194,z+.36,false)
      alumniLunch(w,x-.194,z-.36,true)
    }else tray(w,x+s*.195,z+t,s*H+.023,s>0)
  }
  const parent=w.name
  w.group(partitions)
  rows.forEach(([x,z],i)=>divider(w,x,z,i*8))
  w.group(parent)
}
export function canteen(w){
  materials(w);glazing(w);menuSheet(w)
  entryHall(w);w.at(0,-3,0,()=>service(w));dining(w);seating(w)
  diningAnnex(w,{windowBay,station,tray,suspended,ceilingFan,fan,pier,tiledHall})
}
