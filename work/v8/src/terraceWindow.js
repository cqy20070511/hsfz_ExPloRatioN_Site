import {terraceTaps} from './diningPlan.js'
import * as T from 'three'

// The pink sill, metal water station, sports illustration and notice layout
// occur together behind the slatted tables in the school's 2026 autumn photos.
function artwork(w){
  const c=document.createElement('canvas');c.width=1536;c.height=768
  const g=c.getContext('2d'),face=new T.PlaneGeometry()
  g.fillStyle='#fbfaf0';g.fillRect(0,0,1536,768)
  g.fillStyle='#eef5ea';g.fillRect(0,0,505,768)
  g.save();g.translate(38,102);g.rotate(-.06)
  for(let j=0;j<3;j++){
    g.fillStyle=['#d5e39b','#94cea8','#f5b252'][j]
    g.beginPath();g.moveTo(8,426+j*61);g.quadraticCurveTo(245,186+j*78,469,565+j*40)
    g.quadraticCurveTo(211,293+j*87,8,536+j*61);g.fill()
  }
  function path(col,pts){
    g.fillStyle=col;g.beginPath()
    for(const [x,y] of pts)g.lineTo(x,y)
    g.closePath();g.fill()
  }
  const oval=(x,y,rx,ry,t,a)=>{g.fillStyle=a;g.beginPath();g.ellipse(x,y,rx,ry,t,0,2*Math.PI);g.fill()}
  path('#196985',[[240,245],[300,280],[355,505],[320,476],[260,368],[240,449],[92,422],[205,403]])
  path('#36aca6',[[68,52],[139,151],[223,163],[397,376],[281,271],[219,352],[179,216],[114,168]])
  path('#96bb35',[[95,119],[153,147],[218,159],[236,232],[177,181]])
  path('#f19945',[[221,198],[219,317],[268,277]])
  oval(247,151,28,35,-.41,'#105e7d');oval(238,161,21,25,-.41,'#e7a031')
  oval(106,39,39,38,.26,'#f8bb39')
  for(let i=0;i<3;i++)oval(94+i*10,32+i*7,7,31,1.1,['#c8d735','#16839b','#6eae39'][i])
  g.restore()
  // Notices are newly typeset, with no invented ordering links or QR codes.
  const txt=(s,x,y,h,col='#2c3639')=>{g.fillStyle=col;g.font='bold '+h+'px Microsoft YaHei';g.textAlign='center';g.fillText(s,x,y)}
  g.fillStyle='#baddd3';g.fillRect(512,0,508,768)
  g.fillStyle='#ffdf28';g.fillRect(512,0,508,98)
  for(let i=0;i<18;i++)path('#342d1f',[[523+i*28,83],[535+i*28,83],[525+i*28,96],[513+i*28,96]])
  txt('⚠ 注意台阶 小心地滑',766,65,44,'#9e2626')
  txt('垃圾分类',766,181,49);txt('从我做起',766,243,48)
  for(let i=0;i<4;i++){
    const col=['#2477b1','#399855','#c94f42','#55595a'][i],x=625+i%2*239,y=i<2?323:562
    g.fillStyle=col;g.fillRect(x-65,y,130,105);g.fillRect(x-74,y-15,148,12);g.fillRect(x-36,y-23,72,9)
    txt(['♻','◈','!','◯'][i],x,y+73,59,'white');txt(['可回收物','厨余垃圾','有害垃圾','其他垃圾'][i],x,y+148,31)
  }
  txt('学生订餐操作指引',1280,84,43)
  for(let i=0;i<4;i++){
    const y=i*151+161,x=1280
    g.fillStyle='#eab857';g.fillRect(x-204,y-21,408,56)
    txt(['选择用餐日期','选择餐次及菜品','核对订单','按时取餐'][i],x,y+20,30)
    if(i<3)txt('↓',x,y+101,42,'#579e87')
  }
  const map=new T.CanvasTexture(c),name='食堂 · 窗下展板'
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  w.materials[name]=new T.MeshLambertMaterial({name,map,vertexColors:true})
  return (i,x,y,z,W,Y)=>w.add(face,x,y,z,W,Y,1,'#ffffff',0,name,null,{x:(i*512+4)/1536,y:.002,w:503/1536,h:.996})
}
export function terraceWindow(w){
  const b=(x,y,z,W,Y,Z,c,m='plain')=>w.box(x,y,z,W,Y,Z,c,0,m)
  const print=artwork(w),ivory='#f1eee6',pink='#e0a19b',steel='#aaacab',black='#292829'
  b(0,1.698,.024,9.29,3.26,.086,ivory,'tiles')
  b(.651,.767,.069,7.993,1.39,.079,pink,'tiles')
  b(.651,1.46,.101,8.03,.088,.139,'#d99d92','tiles')
  b(.651,2.341,.081,7.98,1.724,.076,'#362f2b','metal')
  for(let i=0;i<8;i++){
    const x=(i-3.5)*.976+.65
    b(x,2.358,.126,.933,1.545,.022,['#515858','#474f51','#505b5a'][i%3],'glass')
    b(x,2.872,.143,.952,.038,.047,black,'metal')
    if(i%2)b(x-.43,2.124,.159,.031,.184,.043,black,'metal')
  }
  b(-3.991,1.715,.059,1.289,3.219,.135,ivory,'tiles')
  print(0,-3.997,1.844,.131,1.233,2.66)
  for(let j=0;j<2;j++){
    const x=-1.89+j*.84
    b(x,.904,.124,.824,1.07,.023,ivory)
    print(j+1,x,.906,.143,.81,1.056)
  }
  for(const [x,len] of [[-.082,1.426],[3.66,1.763]]){
    b(x,.508,.311,len,.826,.427,ivory,'metal')
    b(x,.136,.324,len,.091,.462,black)
    b(x,.931,.324,len+.051,.056,.511,black,'granite')
    b(x,1.019,.145,len+.044,.189,.051,black)
    for(let j=-1;j<=1;j++)b(x+j*len*.483,.501,.531,.012,.739,.014,'#645e56')
    for(let s of [-1,1])b(x+.046*s,.784,.541,.031,.03,.031,steel,'brushed')
    w.hit(x,.539,.311,len,.914,.45)
  }
  // Four taps above the drip tray with control LEDs and a kick plate.
  const x=-3.395
  b(x,.517,.432,1.546,.888,.678,'#909695','brushed')
  w.hit(x,.673,.416,1.56,1.212,.717)
  b(x,.971,.436,1.571,.036,.694,'#5b6263','brushed')
  b(x,1.169,.174,1.561,.515,.157,steel,'brushed')
  b(x,.151,.779,1.534,.129,.034,black,'metal')
  b(x-.452,1.285,.26,.289,.195,.02,'#254844')
  for(let j=0;j<3;j++)b(x-.541+.089*j,1.283,.276,.048,.018,.009,'#81d990','light')
  for(const [j,a] of terraceTaps.entries()){
    w.beam(a,1.29,.239,a,1.29,.366,.023,ivory,9,'brushed')
    w.beam(a,1.294,.364,a,1.234,.364,.018,ivory,8,'brushed')
    w.cyl(a,1.321,.306,.028,.022,.035,j===3?'#9c3730':'#405e78',10)
  }
  for(let j=0;j<30;j++)b(x-.683+j*.047,.994,.477,.026,.017,.415,steel,'brushed')
  b(x,.994,.774,1.58,.058,.035,steel,'metal')
  w.beam(-2.65,.173,.209,-.55,.173,.209,.021,ivory)
  w.beam(-1.167,.173,.209,-1.167,.31,.209,.023,ivory)
}
