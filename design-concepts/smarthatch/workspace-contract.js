'use strict';
// SmartHatch_Workspace_Read_LOCAL_v1: no local records, role inference or ID rounding.
const SharedWorkspaceContract=(()=>{
  const bad=()=>{throw Error('The shared workspace response could not be verified.');};
  function object(v){if(!v||typeof v!=='object'||Array.isArray(v))bad();return v;}
  function id(v){if(typeof v!=='string'||!/^[1-9][0-9]*$/.test(v)||BigInt(v)>9223372036854775807n)bad();return v;}
  function signedId(v){
    if(typeof v!=='string'||!/^(?:0|-?[1-9][0-9]*)$/.test(v)||
        BigInt(v)<-9223372036854775808n||BigInt(v)>9223372036854775807n)bad();
    return v;
  }
  function uuid(v){if(typeof v!=='string'||!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(v))bad();return v;}
  function closed(v,keys){
    object(v);if(Object.keys(v).length!==keys.length||keys.some(k=>!Object.hasOwn(v,k)))bad();
  }
  function list(v){if(!Array.isArray(v))bad();return v;}
  function flag(v){if(typeof v!=='boolean')bad();return v;}
  function record(raw){
    const s=object(raw),key=id(s.id),caps=object(s.capabilities);
    if(!['owner','monitor'].includes(s.role)||!Number.isInteger(s.egg_quantity)||
        s.egg_quantity<0||flag(caps.can_manage_access)!==(s.role==='owner')||
        (flag(caps.can_review_result)&&s.role!=='owner'))bad();
    const results=list(s.results).map(r=>{
      object(r);if(id(r.session_id)!==key||typeof r.id!=='string'||typeof r.submitted_by!=='string'||
        !Number.isInteger(r.eggs_hatched)||r.eggs_hatched<0||r.eggs_hatched>s.egg_quantity||
        !['pending_owner_confirmation','approved','returned'].includes(r.status))bad();
      return {...r};
    });
    if(s.settings&&id(object(s.settings).session_id)!==key)bad();
    object(s.start);object(s.telemetry);
    return {id:key,title:`${s.egg_type||'Incubation'} · Batch #${key}`,
      statusText:results.some(r=>r.status==='pending_owner_confirmation')
        ?'Waiting for owner confirmation':s.status||'Status unavailable',
      accessText:s.role==='owner'?'Owner — manage your own incubation':'Monitor — shared access',
      role:s.role,quantity:s.egg_quantity,sessionStatus:s.status,
      canManage:flag(caps.can_manage_access),canSubmit:flag(caps.can_submit_result),
      canReview:flag(caps.can_review_result),results,settings:s.settings,
      // Preserve timezone-less legacy Start as evidence, never infer confirmed day.
      reportedStart:typeof s.start.value==='string'?s.start.value:null};
  }
  function workspace(raw,accountId){
    const w=object(raw),account=object(w.account),caps=object(w.capabilities);
    if(w.api_version!==1||!accountId||account.user_id!==accountId||account.email_verified!==true)bad();
    const records=list(w.sessions).map(record);
    if(new Set(records.map(r=>r.id)).size!==records.length)bad();
    const canManageOwned=flag(caps.can_manage_owned_incubations);
    if(flag(caps.administration_available)!==canManageOwned)bad();
    if(flag(caps.can_manage_all_farmers)||flag(caps.application_admin))bad();
    if(canManageOwned!==records.some(r=>r.role==='owner'))bad();
    const invitations=list(w.invitations).map(v=>{
      object(v);id(v.session_id);
      if(typeof v.id!=='string'||typeof v.status!=='string'||
          (flag(v.can_accept)&&v.status!=='pending'))bad();
      return {id:v.id,sessionId:v.session_id,title:`Invitation · Batch #${v.session_id}`,
        statusText:v.status,canAccept:flag(v.can_accept)};
    });
    return {records,invitations,notifications:[],canManageOwned};
  }
  function session(raw,requestedId){
    const value=object(raw);if(value.api_version!==1)bad();
    const result=record(value.session);if(result.id!==id(requestedId))bad();return result;
  }
  function notification(raw){
    const n=object(raw),payload=object(n.payload);
    // A parsed JSON number may already have lost bigint precision. Never guess.
    const sessionId=n.session_id===null?null:signedId(n.session_id);
    uuid(n.id);
    if(typeof n.type!=='string'||
        !['unread','read','actioned','dismissed'].includes(n.action_state))bad();
    const resultType=['result_pending','result_approved','result_returned'].includes(n.type);
    if(resultType)uuid(payload.result_id);
    return {id:n.id,sessionId,resultId:resultType?payload.result_id:null,
      type:n.type,title:n.type.replaceAll('_',' '),statusText:n.action_state};
  }
  function accessHistory(raw,requestedId){
    const value=object(raw),key=id(requestedId);
    closed(value,['api_version','session_id','events']);
    if(value.api_version!==1||signedId(value.session_id)!==key)bad();
    const seen=new Set();
    return list(value.events).map(e=>{
      closed(e,['id','session_id','actor_user_id','target_user_id','action','created_at']);
      signedId(e.id);if(signedId(e.session_id)!==key||seen.has(e.id))bad();seen.add(e.id);
      if(e.actor_user_id!==null)uuid(e.actor_user_id);
      if(e.target_user_id!==null)uuid(e.target_user_id);
      if(!['invite','accept','revoke','submit','approve','return','invitation_expired','batch_settings_saved','other'].includes(e.action)||
          typeof e.created_at!=='string'||!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/.test(e.created_at)||
          !Number.isFinite(Date.parse(e.created_at)))bad();
      return {...e};
    });
  }
  function createPort(auth){
    return Object.freeze({
      async getWorkspace(){
        const account=auth.accountId;
        const w=workspace(await auth.data.getWorkspace(),account);
        if(auth.accountId!==account)bad();
        try{
          const response=object(await auth.data.listNotifications());
          w.notifications=list(response.notifications).map(notification).map(n=>{
            const owned=w.records.find(r=>r.id===n.sessionId&&r.role==='owner');
            return {...n,canReview:!!(n.type==='result_pending'&&owned?.canReview&&owned.results.some(r=>
              r.id===n.resultId&&r.status==='pending_owner_confirmation'))};
          });
        }catch(_){
          // A legacy numeric notification ID must not disable ordinary records.
          w.notifications=[];w.notificationsUnavailable=true;
        }
        if(auth.accountId!==account)bad();
        return w;
      },
      async getSession(key){return session(await auth.data.getSession(id(key)),key);},
      async listAccessHistory(key){
        const account=auth.accountId,revision=auth.accountRevision;
        const raw=await auth.data.listAccessHistory(id(key));
        if(auth.accountId!==account||auth.accountRevision!==revision)bad();
        return accessHistory(raw,key);
      },
      async listAccess(key){
        const response=object(await auth.data.listAccess(id(key)));
        if(id(response.session_id)!==key)bad();
        flag(response.is_owner);
        list(response.members).forEach(m=>{
          object(m);
          if(id(m.session_id)!==key||typeof m.id!=='string'||
              typeof m.invitee_email!=='string'||m.role!=='monitor'||
              !['pending','active','revoked','expired'].includes(m.status))bad();
        });
        return response;
      },
      inviteMonitor:(key,email)=>auth.data.inviteMonitor(id(key),email),
      revokeMonitor:key=>auth.data.revokeMonitor(key),
      acceptInvitation:key=>auth.data.acceptInvitation(key),
      markNotification:(key,state)=>auth.data.markNotification(key,state),
      submitResult:(key,count)=>auth.data.submitResult(id(key),count),
      reviewResult:(key,approve,note)=>auth.data.reviewResult(key,approve,note)
    });
  }
  return Object.freeze({record,workspace,session,notification,accessHistory,createPort});
})();
