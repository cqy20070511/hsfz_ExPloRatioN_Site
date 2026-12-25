import {pianoSound} from './pianoSound.js'
import {pianoSite,animateKeys} from './pianoModel.js'

const names=['C','C♯','D','D♯','E','F','F♯','G','G♯','A','A♯','B']
const shortcuts='ZSXDCVGBHNJMQ2W3ER5T6Y7UI'
const pitch=i=>names[i%12]+(3+Math.floor(i/12))
const code=i=>/\d/.test(shortcuts[i])?'Digit'+shortcuts[i]:'Key'+shortcuts[i]

export function lobbyPiano({scene,p,avatar,panel,$}){
  const dialog=$('piano'),board=$('pianoBoard'),monitor=$('pianoNote'),pedal=$('pianoPedal')
  const sound=pianoSound(text=>{monitor.textContent=text})
  const point=pianoSite.world(0,.78,.03)
  const front=pianoSite.world(0,0,1).sub(pianoSite.world(0,0,0))
  const seat=pianoSite.world(0,0,.505)
  const pressKey=animateKeys(scene)
  const owners=new Map(),down=new Map(),buttons=[],mapping=new Map()
  let space=false,latched=false,prior
  function hold(on){
    sound.sustain(on)
    pedal.setAttribute('aria-pressed',String(on))
  }
  function readout(){
    const notes=Array.from(down.keys()).sort((a,b)=>a-b)
    monitor.textContent=!notes.length?'C3 – C5':notes.length===1&&notes[0]===12?'中央 C · C4':
      notes.length>4?notes.length+' 音':notes.map(pitch).join('  ')
  }
  function press(owner,key,strength=1){
    if(owners.get(owner)===key)return
    release(owner)
    if(key==null)return
    owners.set(owner,key)
    down.set(key,(down.get(key)||0)+1)
    buttons[key].classList.add('playing')
    pressKey(key,true)
    sound.play(key,strength)
    readout()
  }
  function release(owner){
    if(!owners.has(owner))return
    const key=owners.get(owner)
    owners.delete(owner)
    if(down.get(key)>1){down.set(key,down.get(key)-1);return}
    down.delete(key)
    buttons[key].classList.remove('playing')
    pressKey(key,false)
    sound.lift(key)
    readout()
  }
  function silence(){
    for(const owner of owners.keys())release(owner)
    latched=space=false;hold(false);sound.clear()
  }
  let white=0
  for(let i=0;i<=24;i++){
    const b=document.createElement('button'),black=names[i%12].length===2
    b.type='button'
    b.className=black?'sharp':'natural'
    b.style.left=(white-(black?.303:0))*100/15+'%'
    b.dataset.note=i
    b.setAttribute('aria-label',(i===12?'中央 C ':'')+pitch(i)+' · '+shortcuts[i])
    b.setAttribute('aria-keyshortcuts',shortcuts[i])
    const note=document.createElement('span'),label=document.createElement('small')
    note.textContent=pitch(i);label.textContent=shortcuts[i]
    if(!black){white++;b.append(note)}
    b.append(label)
    if(i===12)b.classList.add('middle')
    // Keyboard and screen-reader activation of a focused button.
    b.onclick=e=>{
      if(e.detail||!dialog.open)return
      const id=Symbol()
      press(id,i)
      setTimeout(()=>release(id),230)
    }
    board.append(b)
    buttons.push(b);mapping.set(code(i),i)
  }
  mapping.set('Comma',12)
  const hit=e=>{
    const target=document.elementFromPoint(e.clientX,e.clientY)?.closest('[data-note]')
    return target&&board.contains(target)?Number(target.dataset.note):null
  }
  board.onpointerdown=e=>{
    if(e.button!==0)return
    e.preventDefault()
    board.setPointerCapture(e.pointerId)
    press(e.pointerId,hit(e),e.pointerType==='pen'?.48+e.pressure*.68:1)
  }
  board.onpointermove=e=>{
    if(board.hasPointerCapture(e.pointerId))press(e.pointerId,hit(e))
  }
  board.onpointercancel=board.onpointerup=board.onlostpointercapture=e=>release(e.pointerId)
  board.oncontextmenu=e=>e.preventDefault()
  pedal.onclick=()=>{latched=!latched;hold(space||latched)}
  $('pianoVolume').oninput=e=>sound.volume(Number(e.target.value)/100)
  $('pianoExit').onclick=()=>panel('')
  dialog.oncancel=e=>{e.preventDefault();panel('')}
  addEventListener('blur',()=>{if(dialog.open)silence()})
  document.addEventListener('visibilitychange',()=>{if(document.hidden&&dialog.open)silence()})
  addEventListener('keyup',e=>{
    if(!dialog.open)return
    if(e.code==='Space'){space=false;hold(latched)}
    release(e.code)
  })
  return {
    point,get seat(){return dialog.open?seat:null},
    nearby(){
      const dx=p.x-point.x,dz=p.z-point.z
      return Math.abs(p.y-seat.y)<.24&&dx*dx+dz*dz<2.47**2&&dx*front.x+dz*front.z>-.55
    },
    open(){panel('piano')},
    show(){
      prior={position:p.clone(),heading:avatar.root.rotation.y}
      p.copy(seat);avatar.root.rotation.y=pianoSite.angle
      dialog.showModal()
      sound.prepare()
    },
    close(){
      silence()
      dialog.close()
      p.copy(prior.position);avatar.root.rotation.y=prior.heading
    },
    key(e){
      const k=e.code
      if(k==='Escape'){e.preventDefault();if(!e.repeat)panel('');return}
      if(k==='Space'||mapping.has(k)){
        e.preventDefault()
        if(e.repeat)return
        if(k==='Space'){space=true;hold(true)}
        else press(k,mapping.get(k))
      }
    },
    frame(cam){
      const aspect=cam.aspect
      const scale=Math.max(innerHeight<500?1.22:1.04,1.08/aspect)
      cam.position.copy(pianoSite.world(.41*scale,1.44+.35*(scale-1),1.22*scale))
      cam.lookAt(pianoSite.world(0,innerHeight<500?.47:.545,-.21))
    }
  }
}
