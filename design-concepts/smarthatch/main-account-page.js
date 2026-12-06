'use strict';
// Main-page controller has no local account/storage/admin/workspace imports.
const MainAccountPage=(()=>{
  function create({config,adapterFactory,show}){
    let auth=null,mode='login',busy=false,disposed=false,opened=false,feedback='';
    function currentStatus(){return auth?.status??'signedOut';}
    function draw(message=feedback){
      feedback=message;
      if(!disposed&&opened)show({mode,busy,status:currentStatus(),message});
    }
    function open(next='login'){
      if(disposed||busy)return;
      opened=true;feedback='';
      mode=next==='signup'?'signup':next==='admin'?'admin':'login';
      if(!auth){
        try{
          auth=adapterFactory(config);
          auth.subscribe(()=>draw());
        }catch(_){
          show({mode,busy:false,status:'unavailable',
            message:'Real account access is unavailable: public configuration is missing or unusable. No sign-in or signup request was sent.'});
          return;
        }
      }
      draw();
    }
    async function submit({email,password,confirm}={}){
      if(!auth||busy||disposed)return;
      if(mode==='signup'&&password!==confirm){draw('The passwords do not match.');return;}
      busy=true;draw();
      try{
        const status=await auth[mode==='signup'?'signUp':'signIn']({email,password});
        draw(status==='verificationRequired'
          ?'Email verification is required. If you receive a verification email, follow it, then return and sign in. Email delivery and the return flow have not been configured or verified by this build.'
          :'');
      }catch(error){draw(error.message||'Account access is unavailable.');}
      finally{busy=false;draw();}
    }
    async function logout(){
      if(!auth||busy||disposed)return;
      busy=true;draw();
      try{await auth.signOut();draw('You are signed out.');}
      catch(error){draw(error.message||'Sign-out could not be completed.');}
      finally{busy=false;draw();}
    }
    return Object.freeze({open,submit,logout,
      close(){opened=false;},
      dispose(){disposed=true;auth?.dispose();},
      get status(){return currentStatus();}});
  }
  return Object.freeze({create});
})();

if(typeof document!=='undefined'){
  const dialog=document.querySelector('#modal');
  const body=document.querySelector('#modal-content');
  let workspace=null,workspacePage='home',workspaceId,accountAuth=null,workspaceRevision;
  // Main project selected by the user; never fall back to the test database.
  const PROJECT_REF='suopuhgtwyqkpupzvdng';
  const escape=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const controller=MainAccountPage.create({
    config:typeof REAL_ACCOUNT_CONFIG==='undefined'?null:REAL_ACCOUNT_CONFIG,
    adapterFactory:config=>{
      const auth=RealAccountAuth.create({
        config,expectedProjectRef:PROJECT_REF,
        createClient:globalThis.supabase?.createClient
      });
      accountAuth=auth;
      workspace=RealWorkspace.create({auth,
        port:SharedWorkspaceContract.createPort(auth),
         show:view=>{
          if(!dialog.open)return;
          workspacePage=view.page;workspaceId=view.sessionId??undefined;
          body.innerHTML=RealWorkspace.render(view);
          dialog.setAttribute('aria-labelledby','real-workspace-title');
        }});
      return auth;
    },
    show(view){
      const ready=view.status==='signedIn',unavailable=view.status==='unavailable',unverified=view.status==='verificationRequired';
       if(ready){
         if(!dialog.open)dialog.showModal();
          if(workspaceRevision!==accountAuth.accountRevision){
            workspaceRevision=accountAuth.accountRevision;
            workspacePage=view.mode==='admin'?'administration':'home';workspaceId=undefined;
          }
          void workspace.open(workspacePage,workspaceId);return;
       }
       workspaceRevision=undefined;workspacePage='home';workspaceId=undefined;
      const title=unavailable?'Account access unavailable':unverified?'Verify your email':view.mode==='signup'?'Create your SmartHatch account':view.mode==='admin'?'Admin sign in':'Log in to SmartHatch';
      const fields=ready||unavailable||unverified?'':`<form id="real-auth-form">
        <div class="field"><label for="real-email">Email</label><input id="real-email" name="email" type="email" maxlength="254" autocomplete="email" required></div>
        <div class="field"><label for="real-password">Password</label><input id="real-password" name="password" type="password" autocomplete="${view.mode==='signup'?'new-password':'current-password'}" required></div>
        ${view.mode==='signup'?'<div class="field"><label for="real-confirm">Confirm password</label><input id="real-confirm" name="confirm" type="password" autocomplete="new-password" required></div>':''}
        <button class="button primary" type="submit" ${view.busy?'disabled':''}>${view.busy?'Please wait…':view.mode==='signup'?'Create account':'Log in'}</button>
        <button class="text-button" type="button" data-real-auth="${view.mode==='signup'||view.mode==='admin'?'login':'signup'}" ${view.busy?'disabled':''}>${view.mode==='signup'||view.mode==='admin'?'Back to log in':'Create an account'}</button>
      </form>`;
      body.innerHTML=`<section class="real-account-panel"><h2 id="real-account-title">${title}</h2>
        ${unverified?'<p role="status">This session has no verified email. It cannot access records. Clear the session before signing in again.</p><button class="button secondary" data-real-logout '+(view.busy?'disabled':'')+'>Clear unverified session</button>':''}
        ${view.message?`<p role="status">${escape(view.message)}</p>`:''}${fields}
        <p class="auth-local-note">Use the same SmartHatch account on website and Android. Admin sign in opens management only for incubations assigned to you as owner. Email return pages and password recovery are not available in this build.</p>
        <button class="text-button" type="button" data-real-close>Close</button></section>`;
      dialog.setAttribute('aria-labelledby','real-account-title');
      if(!dialog.open)dialog.showModal();
    }
  });
  document.addEventListener('click',event=>{
    const el=event.target.closest('button,a');if(!el)return;
    if(el.hasAttribute('data-enter')){workspacePage='home';workspaceId=undefined;controller.open();}
    else if(el.hasAttribute('data-real-auth')){
      workspacePage=el.dataset.realAuth==='admin'?'administration':'home';workspaceId=undefined;
      controller.open(el.dataset.realAuth);
    }
    else if(el.hasAttribute('data-real-close')){controller.close();dialog.close();}
    else if(el.hasAttribute('data-real-logout'))void controller.logout();
    else if(el.hasAttribute('data-workspace-page')){
      workspacePage=el.dataset.workspacePage;workspaceId=undefined;
      void workspace?.open(workspacePage);
    }else if(el.hasAttribute('data-workspace-session')){
      workspacePage='detail';workspaceId=el.dataset.workspaceSession;
      void workspace?.open(workspacePage,workspaceId);
    }else if(el.hasAttribute('data-workspace-refresh'))void workspace?.open(workspacePage,workspaceId);
     else if(el.hasAttribute('data-access-history-refresh'))void workspace?.loadHistory();
     else if(el.hasAttribute('data-read-notification'))void workspace?.perform('markRead',{id:el.dataset.readNotification});
     else if(el.hasAttribute('data-open-notification')){
       const approve=el.dataset.approve;
       void workspace?.openNotification(el.dataset.openNotification,approve===undefined?undefined:approve==='true');
     }
     else if(el.hasAttribute('data-accept-invitation')){
       if(globalThis.confirm?.('Accept this invitation to monitor the shared incubation?'))
         void workspace?.perform('accept',{id:el.dataset.acceptInvitation});
     }
    else if(el.hasAttribute('data-revoke-monitor')){
      if(globalThis.confirm?.('Remove this monitor’s access to your incubation?'))
        void workspace?.perform('revoke',{id:el.dataset.revokeMonitor});
    }else if(el.hasAttribute('data-review-result')){
      const approve=el.dataset.approve==='true';
       if(globalThis.confirm?.(approve?`Approve the saved count of ${el.dataset.count} hatched eggs? This completes the cloud record, not a physical Stop.`:`Disapprove the saved count of ${el.dataset.count} hatched eggs and return it to the monitor?`))
        void workspace?.perform('review',{id:el.dataset.reviewResult,approve});
    }
    else if(el.hasAttribute('data-motion-toggle')){
      const paused=document.documentElement.classList.toggle('motion-paused');
      el.setAttribute('aria-pressed',String(paused));el.textContent=paused?'Resume animations':'Pause animations';
    }else if(el.hasAttribute('data-incubator-view')){
      const angle=el.dataset.incubatorView==='angle',image=document.querySelector('#incubator-photo');
      image.src=`../../assets/physicalincubator${angle?'2':'1'}.png`;
      image.alt=angle?'SmartHatch incubator, side angle':'SmartHatch incubator, front view';
      document.querySelectorAll('[data-incubator-view]').forEach(button=>button.setAttribute('aria-pressed',String(button===el)));
    }
  });
  document.addEventListener('submit',event=>{
    if(event.target.hasAttribute?.('data-workspace-invite')){
      event.preventDefault();const data=new FormData(event.target);
      void workspace?.perform('invite',{email:data.get('email')});return;
    }
    if(event.target.hasAttribute?.('data-workspace-submit')){
      event.preventDefault();const data=new FormData(event.target),value=data.get('count');
      if(typeof value==='string'&&/^[0-9]+$/.test(value)&&globalThis.confirm?.(`Save ${value} hatched eggs? This is a manual record, not a hardware Stop.`))
        void workspace?.perform('submit',{count:Number(value)});
      return;
    }
    if(event.target.id!=='real-auth-form')return;
    event.preventDefault();
    const data=new FormData(event.target);
    void controller.submit({email:data.get('email'),password:data.get('password'),confirm:data.get('confirm')});
  });
   dialog.addEventListener('close',()=>{
     controller.close();workspace?.clear();workspacePage='home';workspaceId=undefined;body.innerHTML='';
  });
  document.addEventListener('visibilitychange',()=>accountAuth?.checkSession());
  window.addEventListener('pageshow',()=>accountAuth?.checkSession());
  window.addEventListener('pagehide',event=>{if(!event.persisted){workspace?.dispose();controller.dispose();}document.querySelectorAll('video').forEach(v=>v.pause());});
}
