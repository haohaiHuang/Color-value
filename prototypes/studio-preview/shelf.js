// Keep the action outside <summary> so it works even with the list collapsed.
function shelfAction(list,id,style,label){
 const group=element('div','shelfGroup'),details=$(list).closest('details')
 const button=element('button',style)
 button.id=id;button.title=label;button.setAttribute('aria-label',label)
 details.before(group);group.append(details,button)
 return button
}
const saveBoard=shelfAction('#paletteList','saveBoard','square','保存当前五色')
saveBoard.innerHTML='<svg class="glyph" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14M12 5v14"/></svg>'
saveBoard.onclick=async()=>{
 const colors=$$('#strip .value').map(b=>b.textContent)
 if(colors.length!==5){toast('当前没有完整的五色');return}
 saveBoard.disabled=true
 try{
  const name=typeof photoMenu!=='undefined'&&photoId==='local'?doc.scene.name:studioText(doc.scene.name)
  await native('board',{name,colors})
  $('#paletteList').closest('details').open=true
  toast('已保存到我的色板')
 }catch{toast('未能保存色板')}
 finally{saveBoard.disabled=false}
}
const editStars=shelfAction('#stars','editStars','soft','编辑收藏')
let editingStars=false
editStars.onclick=()=>{editingStars=!editingStars;showStars()}
$('#stars').closest('details').ontoggle=e=>{
 if(!e.target.open&&editingStars){editingStars=false;showStars()}
}
function showStars(){
 if(!stars.length)editingStars=false
 editStars.hidden=!stars.length
 editStars.textContent=editingStars?'完成':'编辑'
 editStars.title=editingStars?'完成编辑':'编辑收藏'
 editStars.setAttribute('aria-label',editStars.title)
 editStars.setAttribute('aria-pressed',String(editingStars))
 $('#stars').replaceChildren(...stars.map(c=>{
  if(!editingStars)return pigment(c)
  const b=element('button','unstar')
  b.style.setProperty('--paint',c)
  b.title='取消收藏 '+c;b.setAttribute('aria-label',b.title)
  b.onclick=async()=>{
   b.disabled=true
   try{await native('unfavorite',{color:c});toast('已取消收藏 '+c)}
   catch{b.disabled=false;toast('未能取消收藏')}
  }
  return b
 }))
 if(!stars.length)$('#stars').append(element('span','empty','点右侧星标收藏颜色'))
}
function showShelf(){
 showStars()
 const list=$('#paletteList')
 list.replaceChildren(...boards.map(([name,colors,id])=>{
  const row=element('div'),heading=element('div','row'),dots=element('div','dots')
  const remove=element('button','square removeBoard')
  remove.innerHTML=icon('close')
  remove.title='移除色板「'+name+'」';remove.setAttribute('aria-label',remove.title)
  remove.onclick=async()=>{
   if(!confirm(studioText('移除色板「'+name+'」？')))return
   remove.disabled=true
   try{await native('removeBoard',{id});toast('已移除色板')}
   catch{remove.disabled=false;toast('未能移除色板')}
  }
  heading.append(element('h3','',name),remove)
  dots.append(...colors.map(pigment));row.append(heading,dots);return row
 }))
 if(!boards.length)list.append(element('span','empty','点 + 保存当前五色'))
}
