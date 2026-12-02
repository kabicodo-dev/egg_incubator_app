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
      mode=next==='signup'?'signup':'login';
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
  const escape=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const controller=MainAccountPage.create({
    config:typeof REAL_ACCOUNT_CONFIG==='undefined'?null:REAL_ACCOUNT_CONFIG,
    adapterFactory:config=>RealAccountAuth.create({
      config,expectedProjectRef:config?.expectedProjectRef,
      createClient:globalThis.supabase?.createClient
    }),
    show(view){
      const ready=view.status==='signedIn',unavailable=view.status==='unavailable',unverified=view.status==='verificationRequired';
      const title=ready?'Account ready':unavailable?'Account access unavailable':unverified?'Verify your email':view.mode==='signup'?'Create your SmartHatch account':'Log in to SmartHatch';
      const fields=ready||unavailable||unverified?'':`<form id="real-auth-form">
        <div class="field"><label for="real-email">Email</label><input id="real-email" name="email" type="email" maxlength="254" autocomplete="email" required></div>
        <div class="field"><label for="real-password">Password</label><input id="real-password" name="password" type="password" autocomplete="${view.mode==='signup'?'new-password':'current-password'}" required></div>
        ${view.mode==='signup'?'<div class="field"><label for="real-confirm">Confirm password</label><input id="real-confirm" name="confirm" type="password" autocomplete="new-password" required></div>':''}
        <button class="button primary" type="submit" ${view.busy?'disabled':''}>${view.busy?'Please wait…':view.mode==='signup'?'Create account':'Log in'}</button>
        <button class="text-button" type="button" data-real-auth="${view.mode==='signup'?'login':'signup'}" ${view.busy?'disabled':''}>${view.mode==='signup'?'Back to log in':'Create an account'}</button>
      </form>`;
      body.innerHTML=`<section class="real-account-panel"><h2 id="real-account-title">${title}</h2>
        ${ready?'<p role="status">Your verified account is signed in. Record access is unavailable until the account-scoped backend APIs are verified. No incubator records, settings, live readings or administration tools are available here.</p><button class="button primary" data-real-logout '+(view.busy?'disabled':'')+'>Log out</button>':''}
        ${unverified?'<p role="status">This session has no verified email. It cannot access records. Clear the session before signing in again.</p><button class="button secondary" data-real-logout '+(view.busy?'disabled':'')+'>Clear unverified session</button>':''}
        ${view.message?`<p role="status">${escape(view.message)}</p>`:''}${fields}
        <p class="auth-local-note">Real accounts are separate from the <a href="preview.html">local simulator preview</a>. Preview records are never uploaded. Email return pages and password recovery are not available in this build.</p>
        <button class="text-button" type="button" data-real-close>Close</button></section>`;
      dialog.setAttribute('aria-labelledby','real-account-title');
      if(!dialog.open)dialog.showModal();
    }
  });
  document.addEventListener('click',event=>{
    const el=event.target.closest('button,a');if(!el)return;
    if(el.hasAttribute('data-enter'))controller.open();
    else if(el.hasAttribute('data-real-auth'))controller.open(el.dataset.realAuth);
    else if(el.hasAttribute('data-real-close')){controller.close();dialog.close();}
    else if(el.hasAttribute('data-real-logout'))void controller.logout();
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
    if(event.target.id!=='real-auth-form')return;
    event.preventDefault();
    const data=new FormData(event.target);
    void controller.submit({email:data.get('email'),password:data.get('password'),confirm:data.get('confirm')});
  });
  dialog.addEventListener('close',()=>controller.close());
  window.addEventListener('pagehide',event=>{if(!event.persisted)controller.dispose();document.querySelectorAll('video').forEach(v=>v.pause());});
}
