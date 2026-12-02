'use strict';
// Opt-in Auth-only preparation. Never imported or activated by the local website.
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
  function create({config,expectedProjectRef,createClient,now=Date.now}={}){
    if(!validConfig(config,expectedProjectRef)||typeof createClient!=='function')throw failure('unavailable');
    // No redirect processing, persistence, automatic refresh or anonymous fallback.
    const auth=createClient(config.url.trim(),config.publicKey.trim(),{auth:{
      persistSession:false,autoRefreshToken:false,detectSessionInUrl:false
    }}).auth;
    let session=null,pending=false,epoch=0,disposed=false,signedOutLatch=false;
    const listeners=new Set();
    function status(){
      const user=session?.user;
      if(disposed||!Number.isFinite(session?.expires_at)||session.expires_at*1000<=now()||
         !user||user.is_anonymous===true||typeof user.email!=='string'||!user.email.trim())return 'signedOut';
      return typeof user.email_confirmed_at==='string'&&user.email_confirmed_at.trim()
        ?'signedIn':'verificationRequired';
    }
    function update(value){
      session=value;
      for(const listener of listeners)listener(status());
    }
    const subscription=auth.onAuthStateChange((_event,value)=>{if(!disposed&&!signedOutLatch)update(value);}).data.subscription;
    async function request(kind,{email,password}={}){
      if(typeof email!=='string'||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())||
         typeof password!=='string'||!password.length)throw failure('invalidInput');
      if(disposed||pending||session!==null)throw failure('rejected');
      pending=true;signedOutLatch=false;const started=epoch;
      try{
        const result=await auth[kind]({email:email.trim(),password});
        if(disposed||epoch!==started)throw failure('rejected');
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
    return Object.freeze({
      get status(){return status();},
      workspaceReady:false,
      signUp:input=>request('signUp',input),
      signIn:input=>request('signInWithPassword',input),
      async restoreSession(){
        if(disposed||pending)throw failure('rejected');
        pending=true;signedOutLatch=false;const started=epoch;
        try{
          const result=await auth.getSession();
          if(disposed||epoch!==started)throw failure('rejected');
          if(result.error)throw safeFailure(result.error);
          update(result.data?.session??null);return status();
        }catch(error){
          update(null);
          if(Object.hasOwn(messages,error?.code))throw failure(error.code);
          throw failure('unavailable');
        }finally{pending=false;}
      },
      async signOut(){
        if(disposed)throw failure('rejected');
        epoch++;signedOutLatch=true;update(null);
        try{
          const result=await auth.signOut({scope:'local'});
          if(result.error)throw safeFailure(result.error);
        }catch(error){
          if(Object.hasOwn(messages,error?.code))throw failure(error.code);
          throw failure('unavailable');
        }
      },
      subscribe(listener){listeners.add(listener);return ()=>listeners.delete(listener);},
      dispose(){disposed=true;epoch++;session=null;listeners.clear();subscription.unsubscribe();},
      enterWorkspace:denyWorkspace,sync:denyWorkspace,authorizeAdmin:denyWorkspace
    });
  }
  return Object.freeze({create,validConfig});
})();
