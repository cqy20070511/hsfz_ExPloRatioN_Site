import * as T from 'three'
import photo from '../schoolBoards/east403.jpg'
import {surfaceImages} from './surfaceLibrary.js'
import {scale} from './plan.js'
import {W,H,boardArt} from './whiteboardArt.js'

// Called in the rear-wall frame for this room only. The room plan scales
// horizontal measurements but not heights. Keep the photograph's aspect.
export function mountWhiteboard403(w,floor){
  const width=.904,height=width*scale*H/W,y=floor+1.818
  const art=boardArt(),map=new T.CanvasTexture(art.canvas)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=8
  const name='东403 · 娱乐白板',key='label:'+name
  const material=new T.MeshPhongMaterial({name,map,shininess:7,specular:0x111313})
  w.materials[key]=material
  const ready=new Promise(resolve=>surfaceImages.load(photo,image=>{
    art.init(image);map.needsUpdate=true;resolve(true)
  },undefined,()=>resolve(false)))
  w.whiteboard403={art,material,ready}
  w.at(2.074,0,0,()=>{
    const box=(x,v,z,W,H,d,color,mat='paint')=>w.box(x,y+v,z,W,H,d,color,0,mat)
    box(0,0,-.006,width+.04,height+.04,.088,'#8b928e')
    box(0,0,.038,width+.009,height+.009,.017,'#f2f1e7')
    w.add(new T.PlaneGeometry(),0,y,.048,width,height,1,'white',0,key,null,{x:0,y:0,w:1,h:1})
    // Extruded aluminium channel, outer lip, moulded corners and marker tray.
    for(const side of [-1,1]){
      box(0,side*(height/2+.011),.046,width+.044,.023,.035,'#ccd1ca')
      box(side*(width/2+.011),0,.046,.023,height+.009,.035,'#c6cac6')
      box(0,side*(height/2+.004),.064,width+.006,.003,.004,'#eef1ea','metal')
      box(side*(width/2+.004),0,.064,.003,height,.004,'#eff2eb','metal')
      for(const end of [-1,1]){
        const x=side*(width/2+.01),v=end*(height/2+.01)
        box(x,v,.054,.03,.031,.028,'#999e9a')
        w.beam(x,y+v,.068,x,y+v,.07,.003,'#727774',8,'steel')
      }
    }
    const bottom=-height/2
    box(.107,bottom-.014,.076,.245,.012,.083,'#c1c6c0')
    box(.107,bottom-.007,.115,.245,.023,.009,'#b9beb8')
    w.beam(.013,y+bottom+.002,.088,.144,y+bottom+.002,.088,.009,'#232529',12,'paint')
    w.beam(.011,y+bottom+.002,.088,.053,y+bottom+.002,.088,.010,'#13171b',12,'rubber')
    box(.083,bottom+.002,.097,.034,.009,.002,'#e0e1d8')
    // Six raised magnets follow the photographed note, scroll and tissue.
    for(const [u,v,color] of [[34,27,'#00847d'],[306,51,'#046591'],[422,36,'#684b8c'],
                              [941,59,'#794890'],[1478,34,'#473364'],[1302,490,'#00653f']]){
      const x=(u/W-.5)*width,h=y+(.5-v/H)*height
      w.beam(x,h,.048,x,h,.056,.0152,color,24,'paint')
      w.beam(x,h,.056,x,h,.061,.0124,color,24,'paint')
      w.ball(x,h,.061,.0119,.0116,.002,color,'paint')
    }
  })
}
