'use strict';
// Internal presentation port, NOT a server response schema. Wire decoding must
// be supplied from the reviewed shared API contract; there is no fixture fallback.
const RealWorkspace=(()=>{
  const escape=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  function create({auth,port,show}){
    let disposed=false,sequence=0,revision=auth.accountRevision,page='home',sessionId=null,data=null,detail=null,busy=false,feedback='',ready=false,reviewTarget=null,canManageOwned=false,historySequence=0,history=[],historyStatus='idle';
    function draw(state,message=feedback){
      feedback=message;
      ready=state==='ready';
      if(!disposed)show({state,page,sessionId,data,detail,message,busy,reviewTarget,canManageOwned,history,historyStatus,accountId:auth.accountId});
    }
    function clear(){
      sequence++;page='home';sessionId=null;data=null;detail=null;busy=false;feedback='';reviewTarget=null;canManageOwned=false;revision=auth.accountRevision;
      historySequence++;history=[];historyStatus='idle';
      draw(auth.status==='signedIn'?'idle':'signedOut');
    }
    const unsubscribe=auth.subscribe(()=>{
      // Any identity change discards the entire previous account view immediately.
      if(auth.status!=='signedIn'||revision!==auth.accountRevision)clear();
    });
    async function open(next='home',id,target=null){
      if(disposed||busy)return;
      if(!['home','history','detail','invitations','notifications','administration'].includes(next))return;
      page=next;sessionId=next==='detail'?id:null;data=null;detail=null;reviewTarget=null;feedback='';ready=false;const started=++sequence,account=auth.accountRevision;
      historySequence++;history=[];historyStatus='idle';
      if(auth.status!=='signedIn'){draw('signedOut');return;}
      if(!port){draw('unavailable','Account record access is unavailable until the shared API contract is connected.');return;}
      draw('loading');
      try{
        const result=next==='detail'?await port.getSession(id):await port.getWorkspace();
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        if(next==='detail'){
          if(target){
            if(!result.results.some(r=>r.id===target.resultId))throw Error('Result no longer available');
            if(typeof target.approve==='boolean'&&!(result.role==='owner'&&result.canReview&&result.results.some(r=>
                r.id===target.resultId&&r.status==='pending_owner_confirmation')))
              throw Error('Review no longer available');
          }
          const access=port.listAccess?await port.listAccess(id):null;
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          if(access&&typeof access.is_owner==='boolean'&&access.is_owner!==(result.role==='owner'))
            throw Error('Access changed while loading');
          detail={...result,access};reviewTarget=target;
          if(result.role==='owner')canManageOwned=true;
        }else{data=result;canManageOwned=!!result.canManageOwned;}
        draw('ready');
        if(detail?.role==='owner')await loadHistory();
      }catch(_){
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        data=null;detail=null;draw('unavailable','Records could not be loaded. Access may have changed. Refresh to check your current access.');
      }
    }
    async function loadHistory(){
      if(disposed||busy||!ready||page!=='detail'||detail?.role!=='owner')return;
      const started=sequence,account=auth.accountRevision,key=detail.id,request=++historySequence;
      history=[];historyStatus='loading';draw('ready');
      const current=()=>!disposed&&started===sequence&&request===historySequence&&
        account===auth.accountRevision&&auth.status==='signedIn'&&detail?.id===key&&detail?.role==='owner';
      try{
        if(!port.listAccessHistory)throw Error('History port unavailable');
        const events=await port.listAccessHistory(key);
        if(!current())return;
        history=events;historyStatus='ready';draw('ready');
      }catch(_){
        if(!current())return;
        history=[];historyStatus='unavailable';draw('ready');
      }
    }
    async function openNotification(id,approve){
      if(disposed||busy||!ready||page!=='notifications')return;
      const item=data?.notifications?.find(n=>n.id===id);
      if(!item||typeof item.sessionId!=='string'||!/^[1-9][0-9]*$/.test(item.sessionId))return;
      if(typeof approve==='boolean'){
        if(!item.canReview||!item.resultId)return;
        await open('detail',item.sessionId,{resultId:item.resultId,approve});
      }else await open('detail',item.sessionId,item.resultId?{resultId:item.resultId}:null);
    }
    async function perform(action,input={}){
      if(disposed||busy||!ready||auth.status!=='signedIn'||!port)return;
      const allowed=action==='markRead'
        ?page==='notifications'&&data?.notifications?.some(n=>n.id===input.id&&n.statusText==='unread')
        :action==='accept'
        ?data?.invitations?.some(i=>i.id===input.id&&i.canAccept)
        :detail&&(action==='submit'?detail.canSubmit:
          action==='review'?detail.role==='owner'&&detail.canReview&&typeof input.approve==='boolean'&&detail.results.some(r=>r.id===input.id&&r.status==='pending_owner_confirmation'):
          action==='invite'?detail.role==='owner'&&detail.canManage:
          action==='revoke'&&detail.role==='owner'&&detail.canManage&&detail.access?.members?.some(m=>
            m.id===input.id&&['pending','active'].includes(m.status)));
      if(!allowed)return;
      const original=detail,selected=detail?.id,account=auth.accountRevision,started=sequence;
      if(action==='submit'&&(!Number.isInteger(input.count)||input.count<0||input.count>detail.quantity)){
        draw('ready','Enter a whole hatched count from zero to the original egg quantity.');return;
      }
      busy=true;historySequence++;history=[];historyStatus='idle';let outcome='ready';draw('ready');
      try{
        if(action==='markRead')await port.markNotification(input.id,'read');
        else if(action==='accept')await port.acceptInvitation(input.id);
        else if(action==='invite')await port.inviteMonitor(selected,input.email);
        else if(action==='revoke')await port.revokeMonitor(input.id);
        else if(action==='submit')await port.submitResult(selected,input.count);
        else if(action==='review')await port.reviewResult(input.id,input.approve,input.note);
        if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
        if(action==='accept'||action==='markRead'){
          const saved=await port.getWorkspace();
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          if(action==='markRead'){
            const prior=data.notifications.find(n=>n.id===input.id);
            if(saved.notificationsUnavailable||!saved.notifications.some(n=>n.id===prior.id&&
                n.sessionId===prior.sessionId&&n.resultId===prior.resultId&&n.statusText==='read'))
              throw Error('Unconfirmed notification');
          }else{
            const invitation=data.invitations.find(i=>i.id===input.id);
            if(!saved.invitations.some(i=>i.id===input.id&&i.sessionId===invitation.sessionId&&i.statusText==='active')||
                !saved.records.some(r=>r.id===invitation.sessionId))throw Error('Unconfirmed acceptance');
          }
          data=saved;
        }else{
          const saved=await port.getSession(selected);
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          if(action==='submit'&&(!saved.results.some(r=>r.submitted_by===auth.accountId&&r.eggs_hatched===input.count&&
               !original.results.some(old=>old.id===r.id)&&
               r.status===(original.role==='owner'?'approved':'pending_owner_confirmation'))||
               (original.role==='owner'&&saved.sessionStatus!=='Completed')))throw Error('Unconfirmed result');
          if(action==='review'){
            const prior=original.results.find(r=>r.id===input.id);
            if(saved.role!=='owner'||!saved.results.some(r=>r.id===input.id&&
                r.eggs_hatched===prior.eggs_hatched&&r.submitted_by===prior.submitted_by&&
                r.reviewed_by===auth.accountId&&typeof r.reviewed_at==='string'&&r.reviewed_at&&
                r.status===(input.approve?'approved':'returned'))||
                (input.approve&&saved.sessionStatus!=='Completed'))throw Error('Unconfirmed review');
          }
          saved.access=await port.listAccess(selected);
          if(action==='invite'&&!saved.access.members?.some(m=>m.invitee_email?.toLowerCase()===String(input.email).trim().toLowerCase()&&['active','pending'].includes(m.status)))throw Error('Unconfirmed invite');
          if(action==='revoke'&&!saved.access.members?.some(m=>m.id===input.id&&m.status==='revoked'))throw Error('Unconfirmed revocation');
          if(disposed||started!==sequence||account!==auth.accountRevision||auth.status!=='signedIn')return;
          detail=saved;reviewTarget=null;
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
    return Object.freeze({open,openNotification,loadHistory,perform,clear,dispose(){disposed=true;sequence++;historySequence++;history=[];data=null;detail=null;unsubscribe?.();}});
  }
  function render(view){
    const nav=['home','history','invitations','notifications',...(view.canManageOwned||view.data?.canManageOwned||view.page==='administration'?['administration']:[])].map(page=>`<button class="text-button" data-workspace-page="${page}" ${view.busy?'disabled':''} ${page===view.page?'aria-current="page"':''}>${page[0].toUpperCase()+page.slice(1)}</button>`).join('');
    const attribution=id=>!id?'Attribution unavailable':id===view.accountId?'Your current account':'Another recorded account';
    const actions={invite:'Monitor invited',accept:'Invitation accepted',revoke:'Monitor access removed',
      submit:'Hatch result submitted',approve:'Hatch result approved',return:'Hatch result returned',
      invitation_expired:'Invitation expired',batch_settings_saved:'Batch settings saved',other:'Other recorded activity'};
    function historyPanel(){
      if(view.detail?.role!=='owner')return '';
      const events=view.historyStatus==='ready'
        ?view.history?.length?`<ol>${view.history.map(e=>`<li><p>${escape(actions[e.action])}</p><p>Recorded: ${escape(e.created_at)}</p><p>Actor: ${attribution(e.actor_user_id)} · Target: ${attribution(e.target_user_id)}</p></li>`).join('')}</ol>`:'<p>No saved access-history events were returned.</p>'
        :`<p role="status">${view.historyStatus==='loading'?'Loading saved access history…':view.historyStatus==='unavailable'?'Access history could not be verified. Your saved incubation details remain available. Refresh access history to check again.':'Refresh access history to see saved activity.'}</p>`;
      return `<section aria-label="Owner access history"><h3>Access history</h3><p>Saved audit-record times, not physical operation times. Only recorded events are shown; missing activity is not reconstructed.</p>${events}<button data-access-history-refresh ${view.historyStatus==='loading'?'disabled':''}>Refresh access history</button></section>`;
    }
    function notificationActions(item){
      const canOpen=typeof item.sessionId==='string'&&/^[1-9][0-9]*$/.test(item.sessionId);
      return `${canOpen?`<button data-open-notification="${escape(item.id)}">Open matching incubation</button>${item.canReview?`<button data-open-notification="${escape(item.id)}" data-approve="true">Approve</button><button data-open-notification="${escape(item.id)}" data-approve="false">Disapprove</button>`:''}`:'<p>No matching incubation link is available.</p>'}${item.statusText==='unread'?`<button data-read-notification="${escape(item.id)}">Mark as read</button>`:''}`;
    }
    let content='';
    if(view.state==='loading')content='<p role="status">Loading your authorized records…</p>';
    else if(view.state!=='ready')content=`<p role="status">${escape(view.message||'Sign in to view your records.')}</p>`;
    else if(view.page==='detail'){
      const record=view.detail;
      content=record?`<h3>${escape(record.title)}</h3><p>${escape(record.statusText)}</p><p>${escape(record.accessText)}</p>
        <p>Original eggs: ${escape(record.quantity)} · Saved start (time zone unconfirmed): ${escape(record.reportedStart||'unavailable')}</p>
        ${record.settings?`<p>Saved targets: ${escape(record.settings.target_temperature)} °C / ${escape(record.settings.target_humidity)}% humidity · ${escape(record.settings.incubation_days)} days. These are not measured readings.</p>`:''}
        <p>Actual temperature: unavailable · Humidity: unavailable</p><p>Turning and confirmed incubation day: unavailable</p><p>Live readings and hardware controls are not available in this website.</p>
        ${(record.results||[]).map(r=>`<article ${view.reviewTarget?.resultId===r.id?'aria-label="Selected result for owner review"':''}><h4>${view.reviewTarget?.resultId===r.id?'Selected result for review':'Saved hatch result'}</h4><p>Hatched: ${escape(r.eggs_hatched)} of ${escape(record.quantity)} · ${escape(r.status)}</p><p>Submitted by: ${attribution(r.submitted_by)} · Submitted: ${escape(r.submitted_at||'unavailable')}</p>${r.reviewed_at?`<p>Reviewed: ${escape(r.reviewed_at)}</p>`:''}${r.review_note?`<p>${escape(r.review_note)}</p>`:''}${record.role==='owner'&&record.canReview&&r.status==='pending_owner_confirmation'?`<button data-review-result="${escape(r.id)}" data-approve="true" data-count="${escape(r.eggs_hatched)}">Approve result</button><button data-review-result="${escape(r.id)}" data-approve="false" data-count="${escape(r.eggs_hatched)}">Disapprove result</button>`:''}</article>`).join('')}
        ${record.canSubmit?'<form data-workspace-submit><label>Hatched eggs <input name="count" type="number" min="0" max="'+escape(record.quantity)+'" step="1" required></label><button class="button primary" type="submit">Review and save result</button></form>':''}
         ${record.role==='monitor'?'<p>Manual results are sent to the owner for confirmation.</p>':''}
         <h3>Shared access</h3>${(record.access?.members||[]).map(m=>`<p>${escape(m.invitee_email)} · ${escape(m.status)} ${record.role==='owner'&&record.canManage&&['pending','active'].includes(m.status)?`<button data-revoke-monitor="${escape(m.id)}">Remove access</button>`:''}</p>`).join('')}
          ${record.role==='owner'&&record.canManage?'<form data-workspace-invite><label>Farmer / monitor email <input name="email" type="email" required></label><button class="button primary" type="submit">Invite monitor</button></form>':''}${historyPanel()}`:'<p>This record is unavailable or no longer shared with you.</p>';
    }else if(view.page==='notifications'&&view.data?.notificationsUnavailable){
      content='<p role="status">Notifications could not be verified. Refresh to check again. Your ordinary incubation records remain available.</p>';
    }else if(view.page==='administration'&&!view.data?.canManageOwned){
      content='<p>No owned-incubation administration is assigned to this account. Admin sign in does not grant access. You can still use your normal farmer screens.</p>';
    }else{
      const items=view.page==='invitations'?view.data.invitations:view.page==='notifications'?view.data.notifications:
        view.page==='administration'?view.data.records.filter(r=>r.role==='owner'):view.data.records;
      content=items?.length?items.map(item=>`<article class="real-record"><h3>${escape(item.title)}</h3><p>${escape(item.statusText==='unread'?'Unread notification':item.statusText)}</p>${item.id&&['home','history','administration'].includes(view.page)?`<button class="text-button" data-workspace-session="${escape(item.id)}">View details / shared access</button>`:''}${view.page==='notifications'?notificationActions(item):''}${view.page==='invitations'&&item.canAccept?`<button data-accept-invitation="${escape(item.id)}">Accept invitation</button>`:''}</article>`).join(''):`<p>No ${view.page==='invitations'?'invitations':view.page==='notifications'?'notifications':'authorized records'} to show.</p>`;
    }
    return `<section class="real-account-panel"><h2 id="real-workspace-title">${escape(view.page==='detail'?'Incubation details':view.page[0].toUpperCase()+view.page.slice(1))}</h2><nav aria-label="Account workspace">${nav}</nav>${view.message?`<p role="status">${escape(view.message)}</p>`:''}<fieldset ${view.busy?'disabled':''} style="border:0;padding:0;margin:0">${content}</fieldset><button class="button secondary" data-workspace-refresh ${view.busy?'disabled':''}>Refresh records</button><button class="text-button" data-real-logout>Log out</button></section>`;
  }
  return Object.freeze({create,render});
})();
