import * as T from 'three'
import {panel} from './rounded.js'

// Local origin is the centre of the keyboard, +Z towards the bench.
// Left of the centre aisle when entering from 聚清园, facing the split stairs.
const X=-2.55,Z=-49.60,Y=.069,angle=.43
export const pianoSite={angle,world(x,y,z){
  return new T.Vector3(X+x*Math.cos(angle)+z*Math.sin(angle),Y+y,Z+z*Math.cos(angle)-x*Math.sin(angle))
}}
const black='#141922',trim='#353641',gold='#d4a156'
const hinge=-.735,lidAngle=.41
function outline(inset=0,front=.283){
  const s=new T.Shape(),r=.738-inset
  s.moveTo(-r,front)
  s.lineTo(-r,1.54)
  s.bezierCurveTo(-r,1.91-inset,-.25,1.98-inset,.015,1.77-inset)
  s.bezierCurveTo(.286-inset,1.55-inset,.071-inset,1.13,.51-inset,.967)
  s.bezierCurveTo(.69-inset,.90,r,.885,r,.66)
  s.lineTo(r,front)
  s.closePath()
  return s
}
function rim(w,y,h,inset,col,open=false,ring=false){
  const s=outline(inset,open?.548:.283)
  if(ring)s.holes.push(outline(inset+.055,.323))
  const g=new T.ExtrudeGeometry(s,{depth:h,curveSegments:16,bevelThickness:.004,bevelSize:.004,bevelSegments:2})
  g.rotateX(-Math.PI/2)
  if(open)g.translate(-hinge,0,0).rotateZ(lidAngle).translate(hinge,0,0)
  w.add(g,0,y,0,1,1,1,col,0,'pianoLacquer')
  g.dispose()
}

function musicBook(w){
  // Two facing pages of an original short melody, laid out on grand staves.
  const paper=document.createElement('canvas')
  paper.width=1024;paper.height=640
  const c=paper.getContext('2d')
  const grad=c.createLinearGradient(0,0,1024,0)
  for(const [x,color] of [[0,'#e8d4b1'],[.06,'#fff6dd'],[.46,'#fff8e9'],[.5,'#c4af88'],[.54,'#fff4de'],[.94,'#fffaee'],[1,'#e4d2b9']])grad.addColorStop(x,color)
  c.fillStyle=grad;c.fillRect(0,0,1024,640)
  c.fillStyle=c.strokeStyle='#3d3832'
  const line=(x,y,u,v)=>{c.beginPath();c.moveTo(x,y);c.lineTo(u,v);c.stroke()}
  const melody=[0,2,4,5,4,2,1,0,2,3,4,6,5,4,2,1,0,4,5,7,6,3,4,2,3,2,1,3,2,1,0,0]
  for(let pg=0;pg<2;pg++){
    const x=pg*512+38
    c.textAlign='center';c.font='bold 31px KaiTi,serif'
    c.fillText(pg?'状 元 桥':'聚 清 园',x+218,53)
    c.textAlign='left';c.font='italic 15px Georgia'
    c.fillText(pg?'Cantabile':'Andante',x,84)
    for(let sys=0;sys<4;sys++){
      const top=104+sys*130
      c.lineWidth=1.6
      for(const xx of [0,229,437])line(x+xx,top,x+xx,top+98)
      for(let part=0;part<2;part++){
        const y=top+66*part
        c.lineWidth=1
        for(let j=0;j<5;j++)line(x,y+j*8,x+437,y+j*8)
        c.save()
        c.translate(x+17,y)
        c.lineWidth=2.6
        c.beginPath()
        if(part){
          c.moveTo(-7,9);c.bezierCurveTo(-5,-4,9,0,4,12);c.quadraticCurveTo(1,20,-9,24)
        }else{
          c.moveTo(-3,29);c.bezierCurveTo(-12,21,5,15,7,24)
          c.bezierCurveTo(11,35,-11,38,-10,23)
          c.bezierCurveTo(-10,14,9,9,0,-9)
          c.bezierCurveTo(-9,-1,5,26,2,39)
          c.quadraticCurveTo(0,46,-6,40)
        }
        c.stroke()
        for(const [a,b,r] of (part?[[-6,9,3],[10,4,1.7],[10,12,1.7]]:[[-5,39,2.7]])){
          c.beginPath();c.arc(a,b,r,0,Math.PI*2);c.fill()
        }
        c.restore()
        for(let j=0;j<8;j++){
          const sx=x+43+j*51,step=part?[1,5,3,5][j%4]:melody[(pg*16+sys*8+j)%32]
          const sy=y+(part?30:40)-4*step
          c.beginPath();c.ellipse(sx,sy,6.1,4.1,-.31,0,Math.PI*2);c.fill()
          c.lineWidth=1.65
          if(sy>=y+39)line(sx-10,sy,sx+10,sy)
          if(sy>y+15)line(sx+5,sy,sx+5,sy-25)
          else line(sx-5,sy,sx-5,sy+25)
        }
      }
    }
  }
  const map=new T.CanvasTexture(paper)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  w.materials.pianoScore=new T.MeshLambertMaterial({map,name:'pianoScore',side:T.DoubleSide})
  const g=new T.PlaneGeometry(.476,.29,32,1)
  const positions=g.attributes.position
  for(let i=0;i<positions.count;i++){
    const x=positions.getX(i)
    positions.setZ(i,.013*Math.sin(Math.abs(x)*Math.PI/.238))
  }
  g.computeVertexNormals();g.rotateX(-.26)
  // World.add uses the campus atlas for UVs, so supply this page's full region.
  w.add(g,0,1.144,-.308,1,1,1,'#fffaf1',0,'pianoScore',null,{x:0,y:0,w:1,h:1})
  g.dispose()
  w.tilt(0,1.135,-.335,.59,.312,.028,black,-.26,0,'pianoLacquer')
  w.box(0,1,-.304,.61,.022,.137,black)
  w.box(0,1.012,-.239,.61,.012,.01,gold,0,'metal')
}
export function buildPiano(w){
  w.group('格物楼 · 一楼钢琴')
  w.materials.pianoLacquer=new T.MeshPhongMaterial({name:'pianoLacquer',vertexColors:true,shininess:92,specular:0x575962})
  w.at(X,Z,angle,()=>w.elevate(Y,()=>{
    const lacquer=(x,y,z,a,b,c,color=black,r=.012)=>panel(w,x,y,z,a,b,c,color,r,'pianoLacquer')
    // Curved case, bronze harp and propped lid.
    rim(w,.612,.067,0,black)
    rim(w,.683,.033,.05,'#ac7534')
    rim(w,.678,.239,0,black,false,true)
    rim(w,.91,.012,.015,'#af814c',false,true)
    rim(w,.932,.031,-.008,black,true)
    rim(w,.962,.01,-.016,'#262c35',true)
    for(let i=0;i<58;i++){
      const x=-.65+i*.0225,len=x<.005?1.695-.54*(x+.335)**2:x<.19?1.54-2.3*x:1.08-.48*x
      w.beam(x,.763,-.355,x-.014,.755,-len,.0024,i%3?'#ebbd70':'#ffde90',5,'metal')
      w.cyl(x,.767,-.37,.004,.004,.03,gold,6,'metal')
    }
    for(const [x,z] of [[-.64,-1.55],[-.32,-1.79],[0,-1.62],[.325,-.944],[.65,-.775]])
      w.beam(x,.802,-.39,x*.94,.795,z,.022,gold,10,'metal')
    w.beam(-.66,.801,-.407,.657,.801,-.407,.035,gold,12,'metal')
    w.beam(.648,.851,-.633,.48,.926+(.48-hinge)*Math.tan(lidAngle),-.745,.016,trim,10,'pianoLacquer')
    for(let z of [-.695,-.986,-1.35])w.beam(hinge,.93,z,hinge,.93,z+.13,.012,gold,8,'metal')
    for(const s of [-1,1])lacquer(.713*s,.933,-.416,.057,.033,.264)
    lacquer(0,.937,-.529,1.451,.026,.03)
    // Keybed, cheeks, fallboard and the line of red felt behind the keys.
    lacquer(0,.662,-.111,1.493,.105,.458)
    lacquer(0,.843,-.137,1.399,.225,.059)
    lacquer(0,.953,-.215,1.448,.041,.217,'#242730')
    w.box(0,.771,-.091,1.274,.02,.014,'#99253a')
    w.box(0,.659,.12,1.449,.008,.005,gold,0,'metal')
    w.box(0,.929,-.106,1.392,.006,.005,gold,0,'metal')
    w.sign('聚  清  漫  游',0,.852,-.105,.22,.044,'#eac17c')
    for(let s of [-1,1]){
      lacquer(.688*s,.784,-.017,.102,.154,.269)
      lacquer(.705*s,.844,-.217,.069,.211,.22)
      w.beam(s*.623,.79,-.099,s*.52,.79,-.099,.008,gold,9,'metal')
    }
    // Tapered legs and twin brass casters.
    for(const [x,z] of [[-.635,-.063],[.635,-.063],[-.32,-1.608]]){
      lacquer(x,.588,z,.164,.105,.151)
      w.cyl(x,.333,z,.076,.037,.496,black,8,'pianoLacquer')
      w.cyl(x,.118,z,.043,.043,.062,gold,12,'metal')
      w.cyl(x,.066,z,.037,.04,.054,'#976432',10,'metal')
      for(const s of [-1,1])w.beam(x+s*.006,.031,z,x+s*.031,.031,z,.031,gold,12,'metal')
    }
    for(let s of [-1,1]){
      w.cyl(.095*s,.34,-.266,.021,.026,.515,black,10)
      w.beam(.095*s,.12,-.267,.212*s,.608,-.51,.011,gold,8,'metal')
    }
    lacquer(0,.097,-.255,.294,.09,.111)
    for(let k=-1;k<=1;k++){
      w.beam(k*.071,.118,-.263,k*.071,.635,-.263,.006,gold,8,'metal')
      w.beam(k*.071,.082,-.234,k*.071,.067,-.115,.011,gold,8,'metal')
      w.ball(k*.071,.069,-.11,.022,.011,.043,gold,'metal')
    }
    // Upholstered bench with piping, button tufts and adjustment wheels.
    lacquer(0,.372,.505,.685,.098,.32)
    lacquer(0,.428,.505,.714,.062,.346,'#2b252b',.035)
    lacquer(0,.461,.505,.709,.038,.341,'#3d3436',.034)
    for(let s of [-1,1]){
      for(let k=-2;k<=2;k++)w.ball(k*.119,.48,.505+s*.074,.012,.003,.012,'#17191a')
      for(let q of [-1,1]){
        lacquer(.284*q,.18,.505+s*.114,.054,.359,.054)
        w.box(.284*q,.025,.505+s*.114,.057,.032,.057,gold,0,'metal')
      }
      w.beam(.341*s,.365,.505,.382*s,.365,.505,.043,trim,12)
      w.beam(.382*s,.365,.505,.384*s,.365,.505,.016,gold,10,'metal')
    }
    musicBook(w)
    w.hit(0,.521,-.452,1.49,1.04,1.143)
    w.hit(-.285,.542,-1.298,.886,1.084,.823)
    w.hit(-.321,.55,-1.728,.602,1.10,.267)
    w.hit(0,.24,.505,.721,.48,.35)
  }))
}

// The keyboard has 88 physical keys. Only the two octaves centred on C4
// respond to play. Instancing keeps this to a single draw call.
export function animateKeys(scene){
  const keys=new T.InstancedMesh(new T.BoxGeometry(),new T.MeshStandardMaterial({roughness:.33}),88)
  keys.name='格物楼 · 琴键'
  keys.position.set(X,Y,Z);keys.rotation.y=angle
  keys.receiveShadow=true
  const obj=new T.Object3D(),color=new T.Color(),layout=[]
  let white=0
  for(let midi=21;midi<=108;midi++){
    const sharp=[1,3,6,8,10].includes(midi%12)
    layout.push([(white-26+(sharp?0:.5))*.024,sharp])
    if(!sharp)white++
  }
  function update(i,active){
    const [x,sharp]=layout[i]
    obj.position.set(x,(sharp?.773:.739)-(active?.008:0),sharp?-.033:.002)
    obj.scale.set(sharp?.014:.0231,sharp?.031:.037,sharp?.113:.185)
    obj.rotation.x=active?.061:0;obj.updateMatrix()
    keys.setMatrixAt(i,obj.matrix)
    keys.setColorAt(i,color.set(active?'#f2ae53':sharp?'#101321':'#fffaf2'))
    keys.instanceColor.needsUpdate=keys.instanceMatrix.needsUpdate=true
  }
  for(let i=0;i<88;i++)update(i,false)
  scene.add(keys)
  // The baked floor light predates this instrument. A single transparent
  // footprint keeps all three casters and the four bench feet grounded.
  const floor=document.createElement('canvas')
  floor.width=384;floor.height=512
  const c=floor.getContext('2d')
  function shade(x,z,a,b,opacity){
    c.save()
    c.translate((x+1.5)*128,(z+2.5)*128)
    c.scale(a*128,b*128)
    const g=c.createRadialGradient(0,0,0,0,0,1)
    g.addColorStop(0,'rgba(21,13,13,'+opacity+')');g.addColorStop(1,'rgba(21,13,13,0)')
    c.fillStyle=g;c.fillRect(-1,-1,2,2);c.restore()
  }
  shade(-.11,-.57,1.17,1.48,.32)
  shade(0,.49,.65,.39,.46)
  for(const s of [-1,1]){
    shade(.635*s,-.063,.186,.16,.59)
    for(const t of [-1,1])shade(.284*s,.505+t*.114,.115,.11,.68)
  }
  shade(-.32,-1.608,.19,.18,.57)
  const base=new T.Mesh(new T.PlaneGeometry(3,4).rotateX(-Math.PI/2),
    new T.MeshBasicMaterial({map:new T.CanvasTexture(floor),transparent:true,depthWrite:false}))
  base.position.copy(pianoSite.world(0,.007,-.5));base.rotation.y=angle
  scene.add(base)
  return (key,active)=>update(48+key-21,active)
}
