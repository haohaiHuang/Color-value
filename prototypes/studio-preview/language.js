// Keep labels reversible without reloading the document or recreating the photo editor.
let studioLanguage
function studioText(text){
 if(studioLanguage!=='en'||!/[\u3400-\u9fff]/.test(text))return text
 if(Object.hasOwn(studioEnglish,text))return studioEnglish[text]
 for(const phrase of studioPhrases){
  const result=phrase(text)
  if(result!==undefined)return result
 }
 return text.includes('、') ? text.split('、').map(studioLayer).join(', ') : studioLayer(text)
}

const studioLabels=new WeakMap()
const labelAttributes=['title','aria-label','placeholder','alt']
const untranslated='script,style,svg,#ring,[data-studio-user],#paletteList h3,#receivers strong,#receivers small'

function translateLabel(node,key){
 const value=key ? node.getAttribute(key) : node.data
 if(!value)return
 let labels=studioLabels.get(node)
 const previous=labels?.[key]
 const source=previous?.translated===value?previous.source:value
 const label=source.trim()
 let translated=source
 if(studioLanguage==='en' && label){
  const owner=key?node:node.parentElement
  let result=studioText(label)
  if(owner.id==='openPicker'&&label==='拾色')result='Picker'
  if(owner.id==='import'&&label==='导入截图')result='Import'
  translated=source.replace(label,()=>result)
 }
 if(value===translated)return
 if(!labels){labels={};studioLabels.set(node,labels)}
 labels[key]={source,translated}
 if(key)node.setAttribute(key,translated)
 else node.data=translated
}

function translateUI(node){
 if(node.nodeType===Node.TEXT_NODE){translateLabel(node,'');return}
 if(node.nodeType!==Node.ELEMENT_NODE||node.matches(untranslated))return
 for(const key of labelAttributes)if(node.hasAttribute(key))translateLabel(node,key)
 for(const child of node.childNodes)translateUI(child)
}

// Only inspect labels changed by the workbench, never the artwork or form values.
const studioObserver=new MutationObserver(changes=>{
 for(const change of changes){
  const node=change.target
  const element=node.nodeType===Node.TEXT_NODE?node.parentElement:node
  if(!element?.isConnected||element.closest(untranslated))continue
  if(change.type==='childList'){
   for(const child of change.addedNodes)if(child.parentNode===node)translateUI(child)
  }else if(change.type==='attributes'&&change.attributeName!=='data-studio-user'){
   translateLabel(node,change.attributeName)
  }else translateUI(node)
 }
})

window.setStudioLanguage=language=>{
 const next=language==='en'?'en':'zh'
 if(studioLanguage===next)return
 studioObserver.disconnect()
 studioLanguage=next
 document.documentElement.lang=next==='en'?'en':'zh-CN'
 translateUI(document.querySelector('title'))
 translateUI(document.body)
 if(next==='en')studioObserver.observe(document.body,{
  subtree:true,childList:true,characterData:true,attributeFilter:[...labelAttributes,'data-studio-user']
 })
}
window.setStudioLanguage(document.documentElement.lang)
