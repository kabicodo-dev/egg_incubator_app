'use strict';
// Memory-only account and narrow data port. Configuration remains opt-in.
const RealAccountAuth=(()=>{
  const messages={
    invalidInput:'Enter a valid email address and your password.',
    verificationRequired:'Verify your email before signing in.',
    rejected:'We could not complete that request. Check your details and try again.',
    unavailable:'The account service is unavailable. Please try again later.'
  };
  function failure(code){
    const error=new Error(messages[code]);error.code=code;return error;
  }
  function safeFailure(error){
    if(error?.code==='email_not_confirmed')return failure('verificationRequired');
    const status=Number(error?.status);
    return failure(!status||status>=500?'unavailable':'rejected');
  }
  function validConfig(config,expectedProjectRef){
    if(!config||!/^[a-z0-9]{20}$/.test(expectedProjectRef)||typeof config.publicKey!=='string'||!config.publicKey.trim())return false;
    try{
      const url=new URL(config.url);
      if(url.protocol!=='https:'||url.hostname!==`${expectedProjectRef}.supabase.co`||
         url.port||url.username||url.password||url.search||url.hash||url.pathname!=='/')return false;
      const key=config.publicKey.trim();
      if(key.startsWith('sb_publishable_'))return key.length>'sb_publishable_'.length;
      const payload=JSON.parse(atob(key.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')));
      return payload.role==='anon';
    }catch(_){return false;}
  }
  function create({config,expectedProjectRef,createClient,now=Date.now,
    schedule=globalThis.setTimeout,cancel=globalThis.clearTimeout}={}){
    if(!validConfig(config,expectedProjectRef)||typeof createClient!=='function')throw failure('unavailable');
    // No redirect processing, persistence, automatic refresh or anonymous fallback.
    const client=createClient(config.url.trim(),config.publicKey.trim(),{auth:{
      persistSession:false,autoRefreshToken:false,detectSessionInUrl:false
    }});
    const auth=client.auth;
    let session=null,pending=false,epoch=0,requestEpoch=0,disposed=false,signedOutLatch=false,expiryTimer;
    const listeners=new Set();
    const sameIdentity=(a,b)=>['id','email','email_confirmed_at','is_anonymous'].every(key=>
      a?.user?.[key]===b?.user?.[key]);
    function status(){
      const user=session?.user;
      if(disposed||!Number.isFinite(session?.expires_at)||session.expires_at*1000<=now()||
         !user||user.is_anonymous===true||typeof user.email!=='string'||!user.email.trim())return 'signedOut';
      return typeof user.email_confirmed_at==='string'&&user.email_confirmed_at.trim()
        ?'signedIn':'verificationRequired';
    }
    function update(value){
      if(expiryTimer!==undefined)cancel?.(expiryTimer);
      if(!sameIdentity(session,value))epoch++;
      session=value;
      if(session&&Number.isFinite(session.expires_at)&&typeof schedule==='function'){
        expiryTimer=schedule(()=>{
          expiryTimer=undefined;
          if(session?.expires_at*1000<=now())update(null);
          else if(!disposed)update(session);
        },Math.max(0,Math.min(2147483647,session.expires_at*1000-now())));
      }
      for(const listener of listeners)listener(status());
    }
    const subscription=auth.onAuthStateChange((_event,value)=>{if(!disposed&&!signedOutLatch)update(value);}).data.subscription;
    async function request(kind,{email,password}={}){
      if(typeof email!=='string'||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())||
         typeof password!=='string'||!password.length)throw failure('invalidInput');
      if(disposed||pending||session!==null)throw failure('rejected');
      pending=true;signedOutLatch=false;const started=requestEpoch,identityEpoch=epoch;
      try{
        const result=await auth[kind]({email:email.trim(),password});
        if(disposed||requestEpoch!==started)throw failure('rejected');
        if(epoch!==identityEpoch&&(!session||!sameIdentity(session,result.data?.session)))
          throw failure('rejected');
        if(result.error)throw safeFailure(result.error);
        if(kind==='signUp'&&!result.data?.user)throw failure('unavailable');
        update(result.data?.session??null);
        const value=status();
        if(kind==='signUp')return value==='signedIn'?value:'verificationRequired';
        if(value==='verificationRequired')throw failure('verificationRequired');
        if(value!=='signedIn')throw failure('unavailable');
        return value;
      }catch(error){
        if(Object.hasOwn(messages,error?.code))throw failure(error.code);
        throw failure('unavailable');
      }finally{pending=false;}
    }
    function denyWorkspace(){
      const error=new Error('Real workspace, record sync and administrator access are unavailable.');
      error.code='REAL_WORKSPACE_NOT_READY';throw error;
    }
    async function readAccount(name,args={}){
      if(status()!=='signedIn')throw failure('rejected');
      const started=epoch;
      try{
        const result=await client.rpc(name,args);
        if(disposed||epoch!==started||status()!=='signedIn')throw failure('rejected');
        if(result.error)throw safeFailure(result.error);
        return result.data;
      }catch(error){
        if(Object.hasOwn(messages,error?.code))throw failure(error.code);
        throw failure('unavailable');
      }
    }
    function id(value){
      if(typeof value!=='string'||!/^[1-9][0-9]*$/.test(value)||BigInt(value)>9223372036854775807n)
        throw failure('invalidInput');
      return value;
    }
    function uuid(value){
      if(typeof value!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value))
        throw failure('invalidInput');
      return value;
    }
    return Object.freeze({
      get status(){return status();},
      get accountId(){return status()==='signedIn'?session.user.id:null;},
      checkSession(){if(session&&status()==='signedOut')update(null);return status();},
      get accountRevision(){return epoch;},
      data:Object.freeze({
        getWorkspace:()=>readAccount('shared_get_workspace'),
        getSession(id){
          if(typeof id!=='string'||!/^[1-9][0-9]*$/.test(id)||BigInt(id)>9223372036854775807n)
            return Promise.reject(failure('invalidInput'));
          return readAccount('shared_get_session',{p_session_id:id});
        },
        listNotifications:()=>readAccount('shared_list_notifications',{p_limit:50}),
        markNotification:(notificationId,state)=>{
          if(!['read','unread'].includes(state))throw failure('invalidInput');
          return readAccount('shared_mark_notification',{p_notification_id:uuid(notificationId),p_state:state});
        },
        listAccess:sessionId=>readAccount('shared_list_access',{p_session_id:id(sessionId)}),
        listAccessHistory:sessionId=>readAccount('shared_list_access_history',{p_session_id:id(sessionId)}),
        inviteMonitor:(sessionId,email)=>readAccount('shared_invite_monitor',{p_session_id:id(sessionId),p_email:String(email).trim().toLowerCase()}),
        revokeMonitor:membershipId=>readAccount('shared_revoke_monitor',{p_membership_id:uuid(membershipId)}),
        acceptInvitation:membershipId=>readAccount('shared_accept_invitation',{p_membership_id:uuid(membershipId)}),
        submitResult:(sessionId,count)=>{
          if(!Number.isSafeInteger(count)||count<0)throw failure('invalidInput');
          return readAccount('shared_submit_result',{p_session_id:id(sessionId),p_eggs_hatched:count});
        },
        reviewResult:(resultId,approve,note)=>{
          if(typeof approve!=='boolean')throw failure('invalidInput');
          return readAccount('shared_review_result',{p_result_id:uuid(resultId),p_approve:approve,p_note:typeof note==='string'?note.trim()||null:null});
        }
      }),
      workspaceReady:false,
      signUp:input=>request('signUp',input),
      signIn:input=>request('signInWithPassword',input),
      async restoreSession(){
        if(disposed||pending)throw failure('rejected');
        pending=true;signedOutLatch=false;const started=requestEpoch,identityEpoch=epoch;
        try{
          const result=await auth.getSession();
          if(disposed||requestEpoch!==started)throw failure('rejected');
          if(epoch!==identityEpoch&&(!session||!sameIdentity(session,result.data?.session)))
            throw failure('rejected');
          if(result.error)throw safeFailure(result.error);
          update(result.data?.session??null);return status();
        }catch(error){
          if(!disposed&&requestEpoch===started&&epoch===identityEpoch)update(null);
          if(Object.hasOwn(messages,error?.code))throw failure(error.code);
          throw failure('unavailable');
        }finally{pending=false;}
      },
      async signOut(){
        if(disposed)throw failure('rejected');
        epoch++;requestEpoch++;signedOutLatch=true;update(null);
        try{
          const result=await auth.signOut({scope:'local'});
          if(result.error)throw safeFailure(result.error);
        }catch(error){
          if(Object.hasOwn(messages,error?.code))throw failure(error.code);
          throw failure('unavailable');
        }
      },
      subscribe(listener){listeners.add(listener);return ()=>listeners.delete(listener);},
      dispose(){disposed=true;epoch++;requestEpoch++;session=null;if(expiryTimer!==undefined)cancel?.(expiryTimer);listeners.clear();subscription.unsubscribe();},
      enterWorkspace:denyWorkspace,sync:denyWorkspace,authorizeAdmin:denyWorkspace
    });
  }
  return Object.freeze({create,validConfig});
})();
