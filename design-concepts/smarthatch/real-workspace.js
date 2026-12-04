'use strict';
// Internal presentation port, NOT a server response schema. Wire decoding must
// be supplied from the reviewed shared API contract; there is no fixture fallback.
const RealWorkspace=(()=>{
  const escape=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  function create({auth,port,show}){
    let disposed=false,sequence=0,revision=auth.accountRevision,page='home',data=null,detail=null;
    function draw(state,message=''){
      if(!disposed)show({state,page,data,detail,message});
    }
    function clear(){
      sequence++;data=null;detail=null;revision=auth.accountRevision;
      draw(auth.status==='signedIn'?'idle':'signedOut');
    }
    const unsubscribe=auth.subscribe(()=>{
      // Any identity change discards the entire previous account view immediately.
      if(auth.status!=='signedIn'||revision!==auth.accountRevision)clear();
    });
    async function open(next='home',id){
      if(disposed)return;
      if(!['home','history','detail','invitations','notifications'].includes(next))return;
      page=next;data=null;detail=null;const started=++sequence,account=auth.accountRevision;
      if(auth.status!=='signedIn'){draw('signedOut');return;}
      if(!port){draw('unavailable','Account record access is unavailable until the shared API contract is connected.');return;}
      draw('loading');
      try{
        const result=next==='detail'?await port.getSession(id):await port.getWorkspace();
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        if(next==='detail')detail=result;else data=result;
        draw('ready');
      }catch(_){
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        data=null;detail=null;draw('unavailable','Records could not be loaded. Access may have changed. Refresh to check your current access.');
      }
    }
    return Object.freeze({open,clear,dispose(){clear();disposed=true;unsubscribe?.();}});
  }
  function render(view){
    const nav=['home','history','invitations','notifications'].map(page=>`<button class="text-button" data-workspace-page="${page}" ${page===view.page?'aria-current="page"':''}>${page[0].toUpperCase()+page.slice(1)}</button>`).join('');
    let content='';
    if(view.state==='loading')content='<p role="status">Loading your authorized records…</p>';
    else if(view.state!=='ready')content=`<p role="status">${escape(view.message||'Sign in to view your records.')}</p>`;
    else if(view.page==='detail'){
      const record=view.detail;
      content=record?`<h3>${escape(record.title)}</h3><p>${escape(record.statusText)}</p><p>${escape(record.accessText)}</p><p>Actual temperature: unavailable · Humidity: unavailable</p><p>Turning and confirmed incubation day: unavailable</p><p>Live readings and hardware controls are not available in this website.</p>`:'<p>This record is unavailable or no longer shared with you.</p>';
    }else{
      const items=view.page==='invitations'?view.data.invitations:view.page==='notifications'?view.data.notifications:view.data.records;
      content=items?.length?items.map(item=>`<article class="real-record"><h3>${escape(item.title)}</h3><p>${escape(item.statusText)}</p>${item.id&&['home','history'].includes(view.page)?`<button class="text-button" data-workspace-session="${escape(item.id)}">View details</button>`:''}</article>`).join(''):`<p>No ${view.page==='invitations'?'invitations':view.page==='notifications'?'notifications':'authorized records'} to show.</p>`;
    }
    return `<section class="real-account-panel"><h2 id="real-workspace-title">${escape(view.page==='detail'?'Incubation details':view.page[0].toUpperCase()+view.page.slice(1))}</h2><nav aria-label="Account workspace">${nav}</nav>${content}<button class="button secondary" data-workspace-refresh>Refresh records</button><button class="text-button" data-real-logout>Log out</button></section>`;
  }
  return Object.freeze({create,render});
})();
