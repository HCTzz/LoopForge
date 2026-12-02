const renderSOPCatalogBase=renderSOPCatalog;
renderSOPCatalog=function(){renderSOPCatalogBase();const success=document.querySelector('.overview-metric.success span');if(success)success.textContent='成功完成的运行';const successSmall=document.querySelector('.overview-metric.success small');if(successSmall)successSmall.textContent='累计成功次数'};
// hehaifeng 2026-11-27：定制覆盖上游复制命令实现，兼容普通 HTTP 和剪贴板权限拒绝；上游修复后删除本段。
runnerCopyCommand=async function(btn,text,message){
  const done=()=>{
    toast(message,'ok');
    if(!btn.dataset.label)btn.dataset.label=btn.textContent;
    btn.textContent='已复制';btn.classList.add('copied');
    clearTimeout(btn._copiedTimer);
    btn._copiedTimer=setTimeout(()=>{btn.textContent=btn.dataset.label;btn.classList.remove('copied')},1400);
  };
  if(navigator.clipboard&&window.isSecureContext){
    try{await navigator.clipboard.writeText(text);done();return}catch{}
  }
  const field=document.createElement('textarea');
  field.value=text;field.readOnly=true;field.tabIndex=-1;field.setAttribute('aria-hidden','true');
  field.style.cssText='position:fixed;top:0;left:0;width:1px;height:1px;padding:0;border:0;opacity:0';
  (btn.closest('.runner-command-box')||document.body).append(field);
  field.focus({preventScroll:true});field.select();
  let copied=false;
  try{copied=document.execCommand('copy')}catch{copied=false}
  field.remove();btn.focus({preventScroll:true});
  if(copied)done();else toast('复制失败，请手动选择复制','err');
};
boot().catch(e=>{finishBootLoader();document.body.innerHTML=`<pre style="padding:30px">启动失败：${escapeHTML(e.message)}</pre>`});
