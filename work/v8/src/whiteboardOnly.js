import photo from '../schoolBoards/east403.jpg'
import {boardArt} from './whiteboardArt.js'
import {whiteboardEditor} from './whiteboardEditor.js'

// A small, fully offline companion for devices that cannot load the 3D campus.
const image=new Image()
image.onload=()=>{
  const art=boardArt()
  art.init(image)
  whiteboardEditor(art,{standalone:true,changed(){}}).show()
  document.querySelector('main').remove()
}
image.onerror=()=>document.querySelector('main').textContent='未能加载白板原图，请重新打开完整的 HTML 文件。'
image.src=photo
