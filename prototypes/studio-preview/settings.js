// The two workbenches share profiles through StudioSession. Secrets stay in memory.
const supported=agents.map(({id,name})=>({id,name}))
agents.length=0
let pendingLocal=null, serviceRevision=0
let serviceVersion=null, reviewVersion=null
let modelRevision=0, preferredLocalModel=''
function expireReview(){
 if(!modal.open||working||reviewVersion===serviceVersion)return false
 releasePreview()
 modal.close()
 toast('服务设置已变更，请重新导入并确认接收方。')
 return true
}
const servicesTitle=$('#settingsTitle')
servicesTitle.tabIndex=-1
servicesTitle.autofocus=true
$('#serviceList>p').textContent='服务仅用于「模板配色」里的「导入截图」。取色、内置模板和照片换色无需配置代理或云端服务。'
$('#serviceList h3').outerHTML='<div class="row"><h3>本机代理</h3><button class="link" id="rescan">重新检测</button></div><small id="found" role="status"></small>'
$('#addCloud').textContent='＋ 添加云端服务'
$('#ephemeral').textContent='本机代理配置保存在这台 Mac 上。云端配置与密钥仅本次运行有效。发送截图前会请你确认接收方。'
$('#settings').hidden=false
const serviceHint=$('#cloudForm small'),cloudModel=$('#model'),saveService=$('#saveCloud')
cloudModel.parentElement.insertAdjacentHTML('afterend',`
<div id="localModelField" hidden>
 <div class="row"><label for="localModel">视觉模型</label><button type="button" class="link" id="refreshModels">刷新模型</button></div>
 <select id="localModel" aria-describedby="modelStatus" required disabled></select>
 <p id="modelStatus" role="status"></p>
</div>`)
const localModelField=$('#localModelField'),localModelSelect=$('#localModel')
const refreshModels=$('#refreshModels'),modelStatus=$('#modelStatus')
function setModelOptions(models){
 const placeholder=new Option('请选择模型','',true,true)
 placeholder.disabled=true
 const options=models.map(model=>{
  const option=new Option(model,model)
  option.setAttribute('data-studio-user','')
  return option
 })
 localModelSelect.replaceChildren(placeholder,...options)
}
async function loadLocalModels(){
 if(!pendingLocal||form.hidden||!settings.open)return
 const revision=++modelRevision,engine=pendingLocal.id
 const isCurrent=()=>revision===modelRevision&&pendingLocal?.id===engine&&!form.hidden&&settings.open
 setModelOptions([])
 localModelSelect.disabled=refreshModels.disabled=saveService.disabled=true
 modelStatus.textContent='正在读取模型…'
 try{
  const {models}=await native('listModels',{engine})
  if(!isCurrent())return
  setModelOptions(models)
  const previous=preferredLocalModel
  preferredLocalModel=models.includes(previous)?previous:''
  localModelSelect.value=preferredLocalModel
  localModelSelect.disabled=!models.length
  saveService.disabled=!preferredLocalModel
  modelStatus.textContent=!models.length?'未找到可用模型，请检查本机代理后刷新。':
   previous&&!preferredLocalModel?'原模型不在列表中，请重新选择。':''
 }catch{
  if(isCurrent())modelStatus.textContent='模型读取失败，请刷新重试。'
 }finally{
  if(isCurrent())refreshModels.disabled=false
 }
}
refreshModels.onclick=loadLocalModels
localModelSelect.onchange=()=>{
 preferredLocalModel=localModelSelect.value
 saveService.disabled=!preferredLocalModel
 modelStatus.textContent=preferredLocalModel?'':'请选择一个模型。'
}
function serviceButton(title,run){
 const b=element('button','link',title)
 b.onclick=run
 return b
}
function serviceRow(service,discovered=false){
 const local=!service.endpoint
 const missing=local&&!available.includes(service.id)
 const row=element('div','service'),caption=element('div')
 const label=element('strong','trim',service.name)
 label.title=service.name
 label.setAttribute('data-studio-user','')
 const tag=local?supported.find(s=>s.id===service.id).name:new URL(service.endpoint).host
 const sub=discovered?(missing?'未检测到命令':'已检测到 · 可添加'):((missing?'未检测到 · ':service.enabled?'已启用 · ':'已停用 · ')+(service.name===tag?'':tag+' · ')+service.model)
 const desc=element('small','trim',sub)
 desc.title=sub
 caption.append(label,desc);row.append(caption)
 if(discovered){
  const add=serviceButton('添加',()=>editService(null,service))
  add.disabled=missing
  add.setAttribute('aria-label','添加 '+service.name)
  row.append(add)
  return row
 }
 const toggle=element('input')
 toggle.type='checkbox';toggle.checked=service.enabled&&!missing;toggle.disabled=missing
 toggle.setAttribute('aria-label','启用 '+service.name)
 toggle.onchange=()=>{service.enabled=toggle.checked;saveServices()}
 const edit=serviceButton('编辑',()=>editService(service,local?service:null))
 const remove=serviceButton('移除',()=>{
  if(!window.confirm(studioText('移除「'+service.name+'」'+(local?'的配置？不会卸载本机程序。':'及本次会话中的密钥？'))))return
  const list=local?agents:clouds
  list.splice(list.indexOf(service),1)
  saveServices()
 })
 remove.classList.add('remove')
 for(const b of [edit,remove])b.setAttribute('aria-label',b.textContent+' '+service.name)
 row.append(edit,remove,toggle)
 return row
}
function serviceStatus(){
 return available.length?'检测到 '+available.length+' 个命令 · 登录状态和模型权限需在代理中确认':'未找到命令。请先安装并登录 Codex 或 Pi，再重新检测。'
}
function showSettings(){
 $('#found').textContent=serviceStatus()
 $('#locals').replaceChildren(...supported.map(s=>{
  const profile=agents.find(a=>a.id===s.id)
  return serviceRow(profile||s,!profile)
 }))
 $('#clouds').replaceChildren(...clouds.map(s=>serviceRow(s)))
 if(!clouds.length)$('#clouds').append(element('small','','可添加支持图像的 OpenAI 兼容接口。'))
}
function applyServices(){
 const selectedId=selectedService?.id
 selectedService=enabled().find(s=>s.id===selectedId)
 updateServices()
 showSettings()
}
async function refreshServices(){
 const revision=++serviceRevision
 const state=await native('getServices')
 if(revision!==serviceRevision)return
 serviceVersion=state.version
 expireReview()
 available.splice(0,available.length,...state.available)
 agents.splice(0,agents.length,...state.local.filter(a=>supported.some(s=>s.id===a.id)))
 clouds.splice(0,clouds.length,...state.clouds)
 // A native view update can reload profiles while the editor is open.
 if(currentEdit){
  const updated=[...agents,...clouds].find(item=>item.id===currentEdit.id)
  if(updated)currentEdit=updated
  else hideForm()
 }
 applyServices()
}
async function saveServices(){
 const revision=++serviceRevision
 applyServices()
 try{
  const version=await native('saveServices',{local:agents,clouds})
  if(revision===serviceRevision)serviceVersion=version
 }
 catch{await refreshServices();toast('设置未保存，请重试')}
}
function editService(service,local){
 ++modelRevision
 form.reset();currentEdit=service;pendingLocal=local
 $('#cloudName').value=service?.name||local?.name||''
 $('#endpoint').value=service?.endpoint||''
 cloudModel.value=local?'':service?.model||''
 for(const input of [$('#endpoint'),keyInput,cloudModel]){
  input.disabled=!!local;input.parentElement.hidden=!!local
 }
 localModelField.hidden=!local
 localModelSelect.disabled=true
 refreshModels.disabled=saveService.disabled=!!local
 setModelOptions([])
 modelStatus.textContent=''
 preferredLocalModel=local?service?.model||'':''
 keyInput.required=!service&&!local
 keyInput.placeholder=service?'留空沿用原密钥，更换地址需重填':'仅在本次运行中使用'
 serviceHint.textContent=local?
  '从本机代理读取模型，截图仅在你确认后发送。':
  '需要支持图像的 Chat Completions 接口。保存配置时不会发送请求。'
 $('#formError').hidden=true;form.hidden=false;$('#serviceList').hidden=$('#ephemeral').hidden=true
 servicesTitle.textContent=(service?'编辑':'添加')+(local?'本机代理':'云端服务')
 $('#cloudName').focus();$('#cloudName').select()
 if(local)loadLocalModels()
}
function hideForm(){
 ++modelRevision
 form.reset();keyInput.value='';form.hidden=true;currentEdit=pendingLocal=null
 preferredLocalModel=''
 setModelOptions([])
 localModelSelect.disabled=true
 refreshModels.disabled=saveService.disabled=false
 modelStatus.textContent=''
 $('#serviceList').hidden=$('#ephemeral').hidden=false
 servicesTitle.textContent='设置'
}
async function openServices(){
 await refreshServices()
 if(!settings.open){hideForm();settings.showModal()}
 servicesTitle.focus({preventScroll:true})
}
$('#settings').onclick=openServices
$('#closeSettings').onclick=()=>settings.close()
settings.onclose=()=>{if(!settings.open)hideForm()}
settings.oncancel=e=>{if(!form.hidden){e.preventDefault();hideForm();servicesTitle.focus()}}
$('#addCloud').onclick=()=>editService(null,null)
$('#back').onclick=()=>{hideForm();servicesTitle.focus()}
$('#rescan').onclick=async()=>{
 await refreshServices()
 $('#found').textContent='已更新 · '+serviceStatus()
}
$('#endpoint').oninput=()=>{
 const changed=$('#endpoint').value.trim()!==currentEdit?.endpoint
 keyInput.required=changed
 keyInput.placeholder=changed?'请填写此地址对应的密钥':'留空沿用原密钥'
}
form.onsubmit=e=>{
 e.preventDefault()
 const name=$('#cloudName').value.trim(),model=pendingLocal?localModelSelect.value:cloudModel.value.trim(),key=keyInput.value.trim()
 const fail=text=>{$('#formError').textContent=text;$('#formError').hidden=false}
 const taken=[...agents,...clouds].filter(s=>s!==currentEdit).map(s=>s.name)
 taken.push('参考图',...supported.filter(s=>s.id!==pendingLocal?.id).map(s=>s.name))
 if(!name||taken.some(n=>n.toLowerCase()===name.toLowerCase()))return fail('请填写一个未使用的服务名称。')
 if(pendingLocal&&(localModelSelect.disabled||!model))return fail('请先选择模型。')
 if(!/^[!-~]+$/.test(model))return fail('请填写模型 ID，不能包含空格。')
 if(pendingLocal){
  if(!/^[a-zA-Z0-9][a-zA-Z0-9._:/-]{0,127}$/.test(model))return fail('模型 ID 必须以字母或数字开头，只支持英文、数字和 . _ : / -')
  const service=currentEdit||{id:pendingLocal.id,enabled:true}
  Object.assign(service,{name,model})
  if(!currentEdit)agents.push(service)
 }else{
  let url
  try{url=new URL($('#endpoint').value.trim())}catch{return fail('请填写完整的 HTTPS 接口地址。')}
  if(url.protocol!=='https:'||url.username||url.password||url.href.includes('?')||url.href.includes('#')||!url.pathname.endsWith('/chat/completions'))return fail('请使用以 /chat/completions 结尾的 HTTPS 地址，不含账号或查询参数。')
  if(!key&&url.href!==currentEdit?.endpoint)return fail('新增或更换接口地址时需填写 API 密钥。')
  if(key&&!/^[!-~]+$/.test(key))return fail('请检查密钥中的空格或特殊字符。')
  const service=currentEdit||{id:'cloud-'+Date.now()+'-'+(++serial),enabled:true}
  Object.assign(service,{name,model,endpoint:url.href,key:key||service.key})
  if(!currentEdit)clouds.push(service)
 }
 hideForm();saveServices();servicesTitle.focus()
}
