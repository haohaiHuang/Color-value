const welcome=element('dialog')
welcome.id='welcome'
welcome.setAttribute('aria-labelledby','welcomeTitle')
welcome.innerHTML=`
 <div class="row introHead">
  <h2 id="welcomeTitle" tabindex="-1" autofocus>${$('.brand .mark').outerHTML}<span>快速上手</span></h2>
  <button id="skipIntro" class="square" aria-label="关闭帮助">${icon('close')}</button>
 </div>
 <div class="lessons">
  <button class="lesson" id="startTemplate">
   <svg class="sceneChip" viewBox="0 0 88 60" aria-hidden="true">
    <path fill="#dce5da" d="M0 0h88v60H0z"/>
    <circle fill="#f8bf66" cx="60" cy="17" r="9"/>
    <path fill="#94afa0" d="M0 37 26 10l22 21 14-7 26 16v20H0Z"/>
    <path fill="#4e826c" d="M0 27q22 0 45 12 14 6 43-14v35H0Z"/>
    <path fill="#235545" d="M0 51Q19 48 40 33T88 21v39H0Z"/>
    <g transform="translate(12 39)">
     <rect width="64" height="14" rx="4" fill="#fffdf6"/>
     <path fill="#235545" d="M3 3h11v8H3z"/><path fill="#659580" d="M15 3h11v8H15z"/>
     <path fill="#b5c9b6" d="M27 3h10v8H27z"/><path fill="#f8bf66" d="M38 3h11v8H38z"/>
     <path fill="#da8456" d="M50 3h11v8H50z"/>
    </g>
   </svg>
   <span>模板配色<small>打开内置模板，选中文字或图形，再点色块换色。</small></span>${icon('down')}
  </button>
  <button class="lesson" id="startPhoto">
   <svg class="sceneChip" viewBox="0 0 88 60" aria-hidden="true">
    <path fill="#f4e7d5" d="M0 0h88v60H0z"/><path fill="#e7d4ba" d="M0 44h88v16H0z"/>
    <path fill="#fff7e9" d="M10 0h10L0 32V16Zm14 0h19L13 44H0Z"/>
    <ellipse cx="44" cy="50" rx="36" ry="3" fill="#765036" opacity=".18"/>
    <path stroke="#644535" stroke-width="3" d="M18 45v6m52-6v6"/>
    <rect x="15" y="16" width="58" height="30" rx="8" fill="#a74e2d"/>
    <rect x="16" y="16" width="28" height="18" rx="5" fill="#dd8047"/>
    <rect x="44" y="16" width="29" height="30" rx="5" fill="#245853"/>
    <rect x="45" y="16" width="28" height="18" rx="5" fill="#52968b"/>
    <rect x="16" y="34" width="28" height="7" rx="3" fill="#f19e61"/>
    <rect x="44" y="34" width="28" height="7" rx="3" fill="#74b2a3"/>
    <rect x="10" y="29" width="10" height="18" rx="4" fill="#c46536"/>
    <rect x="68" y="29" width="10" height="18" rx="4" fill="#35736a"/>
    <path stroke="white" stroke-width="1.5" d="M44 6v48"/><circle cx="44" cy="30" r="3" fill="white"/>
   </svg>
   <span>照片换色<small id="photoRequirement">点选物体再换色，照片留在本机。</small></span>${icon('down')}
  </button>
  <button class="lesson" id="startService">
   <svg class="sceneChip" viewBox="0 0 88 60" aria-hidden="true">
    <path fill="#dce6f1" d="M0 0h88v60H0z"/>
    <rect x="13" y="10" width="62" height="42" rx="5" fill="#879ec4" opacity=".3"/>
    <rect x="13" y="8" width="62" height="42" rx="5" fill="#fcfdff"/>
    <path stroke="#dde4ec" d="M13 17h62"/>
    <path stroke="#8194b0" stroke-linecap="round" stroke-width="2.5" d="M19 13h.1m4 0h.1m4 0h.1"/>
    <rect x="18" y="22" width="14" height="23" rx="2" fill="#d9e3f2"/>
    <path stroke="#647fa7" stroke-width="3" stroke-linecap="round" d="M39 24h16"/>
    <path fill="#9db6db" d="M38 37h5v8h-5zm8-5h5v13h-5zm8 3h5v10h-5zm8-6h5v16h-5z"/>
    <path fill="#294773" stroke="white" stroke-width="1.5" stroke-linejoin="round" d="m57 32 20 9-8 2 5 8-5 3-5-9-5 6Z"/>
   </svg>
   <span>导入截图<small>连接本机代理或云端服务，把截图转成可编辑的模板。</small></span>${icon('down')}
  </button>
 </div>
 <div class="row introFoot">
  <button id="readGuide" class="link"><svg class="glyph" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 6Q7 3 2 5v14q5-2 10 1 5-3 10-1V5q-5-2-10 1v14"/></svg>使用说明</button>
  <button id="watchGuide" class="link"><svg class="glyph" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9.5"/><path d="m10 8 6 4-6 4Z" fill="currentColor" stroke="none"/></svg>观看操作视频</button>
  <button class="btn primary" id="dismissIntro">回到工作台</button>
 </div>`
document.body.append(welcome)
const helpButton=element('button','soft','帮助')
helpButton.id='quickHelp'
helpButton.title='快速上手、使用说明与视频'
helpButton.onclick=()=>showWelcome()
$('#settings').before(helpButton)
// Give WebKit a neutral entry point without adding the heading to the Tab order.
const workbenchTitle=$('.brand h1')
workbenchTitle.tabIndex=-1
function focusEntry(){
 if(welcome.open)$('#welcomeTitle').focus({preventScroll:true})
 else if(document.activeElement===document.body||document.activeElement===helpButton)
  workbenchTitle.focus({preventScroll:true})
}
focusEntry()
if(!document.hasFocus())window.addEventListener('focus',focusEntry,{once:true})
async function showWelcome(first=false){
 if(settings.open||modal.open||welcome.open||$('#loadModel')?.open)return
 $('#welcomeTitle span').textContent=first?'欢迎使用拾色 Studio':'快速上手'
 $('#dismissIntro').textContent=first?'开始使用':'回到工作台'
 welcome.showModal();$('#welcomeTitle').focus()
 const state=await native('modelStatus')
 $('#photoRequirement').textContent=state==='local'?'当前系统低于 macOS 27，换色效果可能不佳。点选物体后可离线换色。':
 state==='similar'?'当前系统低于 macOS 27，换色效果可能不佳。按相近颜色选区后可调整范围。':
 state==='ready'?'点选照片里的物体，再选新颜色。照片留在本机。':
 '首次点选物体时，会询问是否下载 Apple Vision 模型。'
}
function finishIntro(tab){
 welcome.close()
 return native('finishIntro',tab?{tab}:{})
}
$('#startPhoto').onclick=()=>finishIntro('photo')
$('#startTemplate').onclick=()=>finishIntro('template')
$('#startService').onclick=async()=>{await finishIntro();openServices()}
$('#skipIntro').onclick=$('#dismissIntro').onclick=()=>finishIntro()
welcome.oncancel=e=>{e.preventDefault();finishIntro()}
for(const [id,action] of [['#readGuide','guide'],['#watchGuide','movie']]){
 $(id).onclick=async()=>{
  if(!await native(action))$(id).textContent='无法打开，请检查安装包'
 }
}
window.addEventListener('keydown',e=>{
 if(welcome.open||$('#loadModel')?.open)e.stopImmediatePropagation()
},true)
refreshServices()
if(typeof photoMenu==='undefined')native('intro').then(first=>{if(first)showWelcome(true)})
