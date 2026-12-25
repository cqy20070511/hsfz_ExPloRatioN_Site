// The only source image is the supplied photograph. The editable document
// contains board-space strokes and labels, never a rewritten copy of the photo.
export const W=1500,H=1240
export const colors=['#192126','#244caa','#b92836','#00795e','#774191']
const clamp=(v,n)=>Math.max(0,Math.min(v,n))

function surface(w=W,h=H){
  const canvas=document.createElement('canvas')
  canvas.width=w;canvas.height=h
  return canvas
}

// Sample the inner enamel, inside the photographed aluminium frame. Adjust
// for the slight perspective across the board without stretching the writing.
function projectPhoto(c,image){
  for(let y=0;y<H;y+=10){
    const v=(y+5)/H, left=76-5*v, top=2+1262*v
    const dx=1486+33*v, dy=12-36*v
    c.save()
    c.beginPath();c.rect(0,y,W,10);c.clip()
    c.setTransform(W/dx,-dy/dx,0,1,-left*W/dx,y+5-top+left*dy/dx)
    c.drawImage(image,0,0)
    c.restore()
  }
}

// Estimate the colour of the enamel around each eraser mark. A light sample
// in each tile ignores most dark marker lines and retains the daylight gradient.
function cleanSurface(original){
  const small=surface(38,31),ctx=small.getContext('2d')
  const pixels=original.getContext('2d').getImageData(0,0,W,H).data
  for(let j=0;j<small.height;j++)for(let i=0;i<small.width;i++){
    const samples=[]
    for(let y=2;y<40;y+=4)for(let x=2;x<40;x+=4){
      const k=4*((40*j+y)*W+Math.min(W-1,40*i+x))
      samples.push(k)
    }
    samples.sort((a,b)=>pixels[a+1]-pixels[b+1])
    const k=samples[73]
    const [r,g,b]=[pixels[k],pixels[k+1],pixels[k+2]]
    // A magnet or a dark fold of the scroll is not an enamel sample.
    ctx.fillStyle=g<145||Math.max(r,g,b)-Math.min(r,g,b)>35?'#bdbdb9':'rgb('+r+','+g+','+b+')'
    ctx.fillRect(i,j,1,1)
  }
  const clean=surface(),out=clean.getContext('2d')
  out.imageSmoothingQuality='high'
  out.drawImage(small,0,0,W,H)
  return clean
}

export function textBox(c,op){
  const {size,text}=op,lines=text.split('\n')
  c.font='600 '+size+'px KaiTi, STKaiti, "Microsoft YaHei", "PingFang SC", sans-serif'
  c.textBaseline='middle'
  const w=Math.min(W,Math.max(...lines.map(s=>c.measureText(s).width))+4)
  const h=lines.length*size*1.24
  return {x:clamp(op.x,W-w),y:clamp(op.y,H-h),w,h,lines}
}

export function boardArt(){
  const canvas=surface(),c=canvas.getContext('2d')
  let photo,original,eraser,blank=false
  const enamel=c.createLinearGradient(0,0,W*.6,H)
  enamel.addColorStop(0,'#e2e3df')
  enamel.addColorStop(.34,'#f7f7f2')
  enamel.addColorStop(1,'#d9dcd9')
  c.fillStyle='#edece0';c.fillRect(0,0,W,H)
  function init(image){
    photo=image
    projectPhoto(c,image)
  }
  // Keep the extra full-size buffers out of the ordinary campus walkthrough.
  function base(){
    if(!original){
      original=surface()
      projectPhoto(original.getContext('2d'),photo)
    }
    return original
  }
  function clean(){
    if(blank)return enamel
    return eraser??=c.createPattern(cleanSurface(base()),'no-repeat')
  }
  function ink(op,from=0){
    if(op.kind==='blank'){
      blank=true
      c.fillStyle=enamel
      c.fillRect(0,0,W,H)
      return
    }
    if(op.kind==='text'){
      const {x,y,w,h,lines}=textBox(c,op)
      if(op.clean){
        c.fillStyle=clean()
        c.fillRect(x-5,y-3,w+10,h+6)
      }
      c.fillStyle=op.color
      lines.forEach((s,i)=>c.fillText(s,x+2,y+op.size*1.24*(i+.5),W-4))
      return
    }
    const {points,size}=op
    c.lineJoin=c.lineCap='round';c.lineWidth=size
    c.strokeStyle=c.fillStyle=op.kind==='erase'?clean():op.color
    c.beginPath()
    if(points.length===2){
      c.arc(points[0],points[1],size/2,0,2*Math.PI)
      c.fill()
    }else{
      c.moveTo(points[from],points[from+1])
      for(let j=from+2;j<points.length;j+=2)c.lineTo(points[j],points[j+1])
      c.stroke()
    }
  }
  function replay(ops){
    blank=false
    if(ops[0]?.kind!=='blank')c.drawImage(base(),0,0)
    for(const op of ops)ink(op)
  }
  function hitText(ops,x,y){
    for(let i=ops.length-1;i>=0;i--){
      if(ops[i].kind!=='text')continue
      const box=textBox(c,ops[i])
      if(x>=box.x-6&&x<=box.x+box.w+6&&y>=box.y-6&&y<=box.y+box.h+6)return i
    }
    return -1
  }
  return {canvas,init,ink,replay,hitText,box:op=>textBox(c,op),get ready(){return !!photo}}
}
