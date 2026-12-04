'use strict';
// Internal presentation port, NOT a server response schema. Wire decoding must
// be supplied from the reviewed shared API contract; there is no fixture fallback.
const RealWorkspace=(()=>{
  const escape=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  function create({auth,port,show}){
    let disposed=false,sequence=0,revision=auth.accountRevision,page='home',data=null,detail=null,busy=false,feedback='';
    function draw(state,message=feedback){
      feedback=message;
      if(!disposed)show({state,page,data,detail,message,busy});
    }
    function clear(){
      sequence++;data=null;detail=null;busy=false;feedback='';revision=auth.accountRevision;
      draw(auth.status==='signedIn'?'idle':'signedOut');
    }
    const unsubscribe=auth.subscribe(()=>{
      // Any identity change discards the entire previous account view immediately.
      if(auth.status!=='signedIn'||revision!==auth.accountRevision)clear();
    });
    async function open(next='home',id){
      if(disposed||busy)return;
      if(!['home','history','detail','invitations','notifications','administration'].includes(next))return;
      page=next;data=null;detail=null;feedback='';const started=++sequence,account=auth.accountRevision;
      if(auth.status!=='signedIn'){draw('signedOut');return;}
      if(!port){draw('unavailable','Account record access is unavailable until the shared API contract is connected.');return;}
      draw('loading');
      try{
        const result=next==='detail'?await port.getSession(id):await port.getWorkspace();
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        if(next==='detail'){
          detail=result;
          if(port.listAccess)detail.access=await port.listAccess(id);
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        }else data=result;
        draw('ready');
      }catch(_){
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        data=null;detail=null;draw('unavailable','Records could not be loaded. Access may have changed. Refresh to check your current access.');
      }
    }
    async function perform(action,input={}){
      if(disposed||busy||auth.status!=='signedIn'||!port)return;
      const allowed=action==='accept'
        ?data?.invitations?.some(i=>i.id===input.id&&i.canAccept)
        :detail&&(action==='submit'?detail.canSubmit:
          action==='review'?detail.canReview&&detail.results.some(r=>r.id===input.id&&r.status==='pending_owner_confirmation'):
          ['invite','revoke'].includes(action)&&detail.canManage);
      if(!allowed)return;
      const selected=detail?.id,account=auth.accountRevision,started=sequence;
      if(action==='submit'&&(!Number.isInteger(input.count)||input.count<0||input.count>detail.quantity)){
        draw('ready','Enter a whole hatched count from zero to the original egg quantity.');return;
      }
      busy=true;let outcome='ready';draw('ready');
      try{
        if(action==='accept')await port.acceptInvitation(input.id);
        else if(action==='invite')await port.inviteMonitor(selected,input.email);
        else if(action==='revoke')await port.revokeMonitor(input.id);
        else if(action==='submit')await port.submitResult(selected,input.count);
        else if(action==='review')await port.reviewResult(input.id,input.approve,input.note);
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        if(action==='accept'){
          const saved=await port.getWorkspace();
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          if(!saved.invitations.some(i=>i.id===input.id&&i.statusText==='active'))throw Error('Unconfirmed acceptance');
          data=saved;
        }else{
          const saved=await port.getSession(selected);
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          if(action==='submit'&&!saved.results.some(r=>r.submitted_by===auth.accountId&&r.eggs_hatched===input.count&&
              r.status===(detail.role==='owner'?'approved':'pending_owner_confirmation')))throw Error('Unconfirmed result');
          if(action==='review'&&!saved.results.some(r=>r.id===input.id&&r.status===(input.approve?'approved':'returned')))throw Error('Unconfirmed review');
          saved.access=await port.listAccess(selected);
          if(action==='invite'&&!saved.access.members?.some(m=>m.invitee_email?.toLowerCase()===String(input.email).trim().toLowerCase()&&['active','pending'].includes(m.status)))throw Error('Unconfirmed invite');
          if(action==='revoke'&&!saved.access.members?.some(m=>m.id===input.id&&m.status==='revoked'))throw Error('Unconfirmed revocation');
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          detail=saved;
        }
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        draw('ready','Saved change confirmed from your current records. No hardware command was sent.');
      }catch(_){
        if(!disposed&&started===sequence&&account===auth.accountRevision&&auth.status==='signedIn'){
          outcome='unavailable';data=null;detail=null;
          draw(outcome,'Change not confirmed. Refresh the saved records before trying again; it may already have been saved.');
        }
      }finally{
        if(!disposed&&started===sequence&&account===auth.accountRevision&&auth.status==='signedIn'){
          busy=false;draw(outcome);
        }
      }
    }
    return Object.freeze({open,perform,clear,dispose(){clear();disposed=true;unsubscribe?.();}});
  }
  function render(view){
    const nav=['home','history','invitations','notifications',...(view.data?.canManageOwned||view.page==='administration'?['administration']:[])].map(page=>`<button class="text-button" data-workspace-page="${page}" ${view.busy?'disabled':''} ${page===view.page?'aria-current="page"':''}>${page[0].toUpperCase()+page.slice(1)}</button>`).join('');
    let content='';
    if(view.state==='loading')content='<p role="status">Loading your authorized records…</p>';
    else if(view.state!=='ready')content=`<p role="status">${escape(view.message||'Sign in to view your records.')}</p>`;
    else if(view.page==='detail'){
      const record=view.detail;
      content=record?`<h3>${escape(record.title)}</h3><p>${escape(record.statusText)}</p><p>${escape(record.accessText)}</p>
        <p>Original eggs: ${escape(record.quantity)} · Saved start (time zone unconfirmed): ${escape(record.reportedStart||'unavailable')}</p>
        ${record.settings?`<p>Saved targets: ${escape(record.settings.target_temperature)} °C / ${escape(record.settings.target_humidity)}% humidity · ${escape(record.settings.incubation_days)} days. These are not measured readings.</p>`:''}
        <p>Actual temperature: unavailable · Humidity: unavailable</p><p>Turning and confirmed incubation day: unavailable</p><p>Live readings and hardware controls are not available in this website.</p>
        ${(record.results||[]).map(r=>`<article><p>Hatched: ${escape(r.eggs_hatched)} · ${escape(r.status)}</p>${r.review_note?`<p>${escape(r.review_note)}</p>`:''}${record.canReview&&r.status==='pending_owner_confirmation'?`<button data-review-result="${escape(r.id)}" data-approve="true">Approve result</button><button data-review-result="${escape(r.id)}" data-approve="false">Disapprove result</button>`:''}</article>`).join('')}
        ${record.canSubmit?'<form data-workspace-submit><label>Hatched eggs <input name="count" type="number" min="0" max="'+escape(record.quantity)+'" step="1" required></label><button class="button primary" type="submit">Review and save result</button></form>':''}
        <h3>Shared access</h3>${(record.access?.members||[]).map(m=>`<p>${escape(m.invitee_email)} · ${escape(m.status)} ${record.canManage&&['pending','active'].includes(m.status)?`<button data-revoke-monitor="${escape(m.id)}">Remove access</button>`:''}</p>`).join('')}
        ${record.canManage?'<form data-workspace-invite><label>Farmer / monitor email <input name="email" type="email" required></label><button class="button primary" type="submit">Invite monitor</button></form>':''}`:'<p>This record is unavailable or no longer shared with you.</p>';
    }else if(view.page==='administration'&&!view.data?.canManageOwned){
      content='<p>No owned-incubation administration is assigned to this account. Admin sign in does not grant access. You can still use your normal farmer screens.</p>';
    }else{
      const items=view.page==='invitations'?view.data.invitations:view.page==='notifications'?view.data.notifications:
        view.page==='administration'?view.data.records.filter(r=>r.role==='owner'):view.data.records;
      content=items?.length?items.map(item=>`<article class="real-record"><h3>${escape(item.title)}</h3><p>${escape(item.statusText)}</p>${item.id&&['home','history','administration'].includes(view.page)?`<button class="text-button" data-workspace-session="${escape(item.id)}">View details / shared access</button>`:''}${view.page==='invitations'&&item.canAccept?`<button data-accept-invitation="${escape(item.id)}">Accept invitation</button>`:''}</article>`).join(''):`<p>No ${view.page==='invitations'?'invitations':view.page==='notifications'?'notifications':'authorized records'} to show.</p>`;
    }
    return `<section class="real-account-panel"><h2 id="real-workspace-title">${escape(view.page==='detail'?'Incubation details':view.page[0].toUpperCase()+view.page.slice(1))}</h2><nav aria-label="Account workspace">${nav}</nav>${view.message?`<p role="status">${escape(view.message)}</p>`:''}<fieldset ${view.busy?'disabled':''} style="border:0;padding:0;margin:0">${content}</fieldset><button class="button secondary" data-workspace-refresh ${view.busy?'disabled':''}>Refresh records</button><button class="text-button" data-real-logout>Log out</button></section>`;
  }
  return Object.freeze({create,render});
})();
