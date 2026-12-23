// Reserve the center for native navigation. Keep live feedback beside the swatches.
$('#tray .row h2').after(guide)
const pickerButton=element('button','soft','拾色')
pickerButton.id='openPicker'
pickerButton.title='切换到拾色'
pickerButton.insertAdjacentHTML('afterbegin',icon('pipette'))
pickerButton.onclick=async()=>{
 try{await native('openPicker')}catch{toast('无法打开拾色，请重试')}
}
$('.brand h1').after(pickerButton)
const updateHeader=()=>native('dialogState',{open:!!document.querySelector('dialog[open]')})
const dialogObserver=new MutationObserver(updateHeader)
for(const dialog of $$('dialog'))dialogObserver.observe(dialog,{attributes:true,attributeFilter:['open']})
updateHeader()
