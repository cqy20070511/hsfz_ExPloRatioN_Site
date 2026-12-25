import template from './whiteboardEditor.html'
import css from './whiteboardEditor.css'
import {colors,W,H} from './whiteboardArt.js'
import {boardDocument,encode,decode,maxFileBytes,limits,maxLines,maxLetters} from './whiteboardDocument.js'
import {boardInput} from './whiteboardInput.js'

const hints={
  hand:'滚轮或双指放大，拖动查看。点击缩放比例可看全板。',
  pen:'在板上写写画画。想找块空地，可以先用板擦。',
  text:'点选位置写字，拖动新文字可挪位。再点一下可修改。',
  erase:'原来的手写字也能擦掉。擦错时点撤销，或恢复原板。'
}
const title={pen:'笔粗',text:'字号',erase:'大小'}
const filename='东403-娱乐白板.json'

function palette(container,pick){
  const labels=['黑','蓝','红','绿','紫']
  const swatches=colors.map((color,i)=>{
    const b=document.createElement('button')
    b.type='button'
    b.setAttribute('aria-label',labels[i]+'色')
    b.appendChild(document.createElement('i')).style.background=color
    b.onclick=()=>pick(color)
    container.append(b)
    return b
  })
  return color=>swatches.forEach((b,i)=>b.setAttribute('aria-pressed',String(colors[i]===color)))
}
function sizeControl(label,update){
  const input=label.querySelector('input'),out=label.querySelector('output')
  input.oninput=()=>{out.textContent=input.value;update(+input.value)}
  return (tool,value)=>{
    const [min,max]=limits[tool]
    label.querySelector('span').textContent=title[tool]
    input.setAttribute('aria-label',tool==='erase'?'板擦大小':tool==='text'?'文字大小':'画笔粗细')
    input.min=min;input.max=max;input.value=value;out.textContent=value
  }
}

// The game and the lightweight, offline editor use the same controls and file format.
export function whiteboardEditor(art,{finish,changed,standalone=false}){
  const root=document.createElement('dialog'),style=document.createElement('style')
  style.textContent=css;document.head.append(style)
  root.id='board403';root.setAttribute('aria-labelledby','wbTitle')
  root.innerHTML=template;document.body.append(root)
  const get=selector=>root.querySelector(selector)
  const button=id=>get('[data-action="'+id+'"]')
  const state=get('#wbState'),hint=get('#wbHint')
  const txt=get('#wbText'),files=get('#wbFiles'),confirm=get('#wbConfirm'),photo=get('#wbPhoto')
  const settings={tool:'hand',color:colors[0],sizes:{pen:6,text:44,erase:62}}
  const tools=[...root.querySelectorAll('[data-tool]')]
  get('.wbFrame').append(art.canvas)
  art.canvas.setAttribute('aria-label','高三 13 班后墙的手写白板')
  function report(message,warning=false){
    state.textContent=message;state.toggleAttribute('data-warning',warning)
    button('undo').disabled=!doc.canUndo
    button('redo').disabled=!doc.canRedo
    button('reset').disabled=!doc.ops.length
  }
  const doc=boardDocument(ops=>{art.replay(ops);changed()},report)
  const input=boardInput(root,art,doc,settings,editText)
  const choose=palette(get('.wbSettings .wbColors'),color=>{
    settings.color=color
    select(settings.tool==='text'?'text':'pen')
  })
  const resize=sizeControl(get('.wbSettings .wbSize'),v=>settings.sizes[settings.tool]=v)
  function select(tool){
    input.cancel()
    root.dataset.tool=settings.tool=tool
    tools.forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.tool===tool)))
    const size=get('.wbSettings .wbSize')
    size.hidden=tool==='hand'
    button('blank').hidden=tool!=='erase'
    if(!size.hidden)resize(tool,settings.sizes[tool])
    get('.wbSettings .wbColors').hidden=tool==='erase'
    choose(settings.color)
    hint.textContent=hints[tool]
  }
  for(const b of tools)b.onclick=()=>select(b.dataset.tool)
  button('undo').onclick=()=>{input.cancel();doc.undo()}
  button('redo').onclick=()=>{input.cancel();doc.redo()}
  for(const b of root.querySelectorAll('[data-dismiss]'))b.onclick=()=>b.closest('dialog').close()
  function replace(next,caption,action){
    get('#wbConfirmTitle').textContent=caption
    const ok=confirm.querySelector('.wbPrimary')
    ok.textContent=action
    ok.onclick=()=>{confirm.close();input.cancel();doc.commit(next)}
    confirm.showModal()
  }
  button('reset').onclick=()=>replace([],'恢复高三时的原板？','恢复原板')
  button('blank').onclick=()=>replace([{kind:'blank'}],'擦空整块白板？','擦空整板')

  // Text remains a record with its original location, size and colour.
  const field=txt.querySelector('textarea'),form=txt.querySelector('form')
  const clean=txt.querySelector('[type=checkbox]')
  const remove=txt.querySelector('.wbDelete'),submit=txt.querySelector('[type=submit]')
  const err=txt.querySelector('[role=status]')
  let draft,index
  const paintText=palette(txt.querySelector('.wbColors'),color=>{
    draft.color=color;paintText(color);field.style.color=color
  })
  const sizeText=sizeControl(txt.querySelector('.wbSize'),size=>draft.size=size)
  field.maxLength=maxLetters
  function editText({x,y},at){
    index=at
    draft=at<0?{kind:'text',x,y,size:settings.sizes.text,color:settings.color,text:'',clean:true}:{...doc.ops[at]}
    clean.checked=draft.clean
    get('#wbTextTitle').textContent=at<0?'写一段话':'修改文字'
    remove.hidden=at<0
    submit.textContent=at<0?'写上去':'保存修改'
    field.value=draft.text;field.style.color=draft.color
    paintText(draft.color);sizeText('text',draft.size)
    err.textContent=''
    txt.showModal();field.focus({preventScroll:true})
  }
  function saveText(label){
    const next=doc.ops.slice()
    if(!label)next.splice(index,1)
    else{
      const box=art.box(label)
      label.x=Math.round(Math.min(W-box.w,label.x))
      label.y=Math.round(Math.min(H-box.h,label.y))
      if(index<0)next.push(label)
      else next[index]=label
      settings.color=label.color;settings.sizes.text=label.size
      select('text')
    }
    if(doc.commit(next))txt.close()
    else err.textContent='白板已满，请先导出副本或撤销部分修改。'
  }
  form.onsubmit=e=>{
    e.preventDefault()
    const text=field.value.trim()
    if(!text){err.textContent='写点内容再保存。';return}
    if(text.split('\n').length>maxLines){err.textContent='每次最多写 '+maxLines+' 行。';return}
    saveText({...draft,text,clean:clean.checked})
  }
  remove.onclick=()=>saveText(null)
  field.oninput=()=>err.textContent=''
  field.onkeydown=e=>{
    if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing){e.preventDefault();form.requestSubmit()}
  }

  const file=files.querySelector('input'),alert=files.querySelector('[role=alert]')
  button('files').onclick=()=>{input.cancel();alert.textContent='';files.showModal()}
  button('image').onclick=()=>{
    const url=art.canvas.toDataURL('image/png')
    photo.querySelector('img').src=photo.querySelector('a').href=url
    files.close();photo.showModal()
  }
  photo.onclose=()=>{photo.querySelector('img').removeAttribute('src');photo.querySelector('a').removeAttribute('href')}
  button('export').onclick=()=>{
    const link=document.createElement('a')
    link.download=filename
    link.href=URL.createObjectURL(new Blob([encode(doc.ops)],{type:'application/json'}))
    files.append(link);link.click();link.remove()
    setTimeout(()=>URL.revokeObjectURL(link.href),30000)
  }
  button('import').onclick=()=>{file.value='';file.click()}
  file.onchange=async()=>{
    const selected=file.files[0]
    if(!selected)return
    try{
      if(selected.size>maxFileBytes)throw Error()
      const next=decode(await selected.text())
      if(!files.open)return
      files.close();replace(next,'导入这份白板副本？','确认导入')
    }catch{alert.textContent='无法导入，请选择从东 403 导出的白板副本（JSON，最多 2 MB）。'}
  }

  if(standalone){
    button('done').textContent='保存图片'
    button('done').onclick=()=>button('image').click()
  }else button('done').onclick=finish
  root.oncancel=e=>{e.preventDefault();if(!standalone)finish()}
  root.onkeydown=e=>{
    // Leave native text editing, IME and nested dialog Esc handling intact.
    e.stopPropagation()
    if(root.querySelector('dialog[open]')||e.isComposing||input.busy)return
    const mod=e.metaKey||e.ctrlKey
    if(mod&&['KeyZ','KeyY'].includes(e.code)){
      e.preventDefault()
      if(e.code==='KeyY'||e.shiftKey)doc.redo()
      else doc.undo()
    }else if(!mod&&['Equal','Minus','Digit0'].includes(e.code)){
      e.preventDefault()
      if(e.code==='Digit0')input.fit()
      else input.change(e.code==='Equal'?1.5:1/1.5)
    }
  }
  doc.load()
  return {
    show(){
      select('hand')
      if(!root.open)root.showModal()
      input.fit()
      get('.wbStage').focus({preventScroll:true})
    },
    close(){
      input.cancel()
      for(const sub of root.querySelectorAll('dialog[open]'))sub.close()
      root.close()
    }
  }
}
