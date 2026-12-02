'use strict';
// Browser-local accounts. Existing website data stays in the original namespace.
function readStore(){
  WebsiteAccounts.requireLocal();
  let raw;try{raw=localStorage.getItem(STORE_KEY);}catch(_){throw Error('Browser storage is unavailable. Please try again.');}
  if(!raw)return {schema:1,accounts:[]};
  let store;try{store=JSON.parse(raw);}catch(_){throw Error('Your saved account could not be read. It has not been replaced.');}
  if(store.schema!==1||!Array.isArray(store.accounts)||store.accounts.some(a=>!a||typeof a.id!=='string'||typeof a.name!=='string'||typeof a.email!=='string'||typeof a.hash!=='string'))throw Error('Your saved account could not be opened. It has not been replaced.');
  return store;
}
function writeStore(store){WebsiteAccounts.requireLocal();try{localStorage.setItem(STORE_KEY,JSON.stringify(store));}catch(_){throw Error('Changes could not be saved. Check your browser storage and try again.');}}
function currentAccount(){return state.userId?readStore().accounts.find(a=>a.id===state.userId)||null:null;}
function requireAccount(){const a=currentAccount();if(!a)throw Error('Please log in to continue.');return a;}
function mutateAccount(change){const store=readStore(),a=store.accounts.find(a=>a.id===state.userId);if(!a)throw Error('Please log in again.');change(a);writeStore(store);}
function randomHex(bytes=16){return Array.from(crypto.getRandomValues(new Uint8Array(bytes)),n=>n.toString(16).padStart(2,'0')).join('');}
async function hashSecret(secret,salt){
  if(!globalThis.crypto?.subtle)throw Error('Secure browser storage is unavailable here. Open this page using HTTPS or localhost.');
  const key=await crypto.subtle.importKey('raw',new TextEncoder().encode(secret),'PBKDF2',false,['deriveBits']);
  const bits=await crypto.subtle.deriveBits({name:'PBKDF2',salt:new TextEncoder().encode(salt),iterations:PASSWORD_ROUNDS,hash:'SHA-256'},key,256);
  return Array.from(new Uint8Array(bits),n=>n.toString(16).padStart(2,'0')).join('');
}
function sameHash(a,b){if(typeof a!=='string'||typeof b!=='string'||a.length!==b.length)return false;let difference=0;for(let i=0;i<a.length;i++)difference|=a.charCodeAt(i)^b.charCodeAt(i);return difference===0;}
function passwordEyeIcon(visible=false){
  const path=visible
    ? '<path d="m3 3 18 18M10.6 10.6a2 2 0 0 0 2.8 2.8M9.9 5.2A10.7 10.7 0 0 1 12 5c6 0 10 7 10 7a18 18 0 0 1-3 3.7M6.6 6.6A20 20 0 0 0 2 12s4 7 10 7a10 10 0 0 0 5.4-1.6"/>'
    : '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>';
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${path}</svg>`;
}
function passwordField(id,name,label,autocomplete,help=false){
  return `<div class="field"><label for="${id}">${label}</label><div class="password-field"><input id="${id}" name="${name}" type="password" minlength="8" maxlength="128" required autocomplete="${autocomplete}" ${help?'aria-describedby="password-help"':''}><button type="button" data-password-toggle data-password-label="${label.toLowerCase()}" aria-controls="${id}" aria-label="Show ${label.toLowerCase()}" title="Show ${label.toLowerCase()}" aria-pressed="false">${passwordEyeIcon()}</button></div>${help?'<small id="password-help">Use at least 8 characters.</small>':''}</div>`;
}
function hasAdministrator(){return readStore().accounts.some(a=>a.role==='admin');}
function adminDefaults(){
  const config=typeof ADMIN_ACCESS==='object'&&ADMIN_ACCESS?ADMIN_ACCESS:{};
  return {
    name:typeof config.name==='string'?config.name.slice(0,60):'',
    email:typeof config.email==='string'?config.email.slice(0,254):''
  };
}
function authDialog(mode='login'){
  if(!['login','signup','reset','admin','admin-setup'].includes(mode))mode='login';
  const signup=mode==='signup',reset=mode==='reset',admin=mode==='admin',setup=mode==='admin-setup';
  const administrator=hasAdministrator();
  const defaults=setup?adminDefaults():{name:'',email:''};
  const tabs=(signup||reset||admin||setup)?'':`<div class="auth-tabs" role="group" aria-label="Account access"><button data-auth="login" class="active" aria-pressed="true">Log in</button><button data-auth="signup" aria-pressed="false">Sign up</button></div>`;
  const title=setup?'Set up local administrator access':admin?'Local administrator sign in':reset?'Reset your local password':signup?'Create your local account':'Welcome back';
  const intro=setup?'Create an administrator for this browser workspace only. This does not grant real administrator access.':admin?'Sign in with a browser-local administrator account. This does not authorize cloud access.':reset?'Enter your saved recovery code and choose a new password.':signup?'Create an account in this browser only. Real signup and email verification are not available in this build.':'Log in to the account saved in this browser.';
  const submitLabel=setup?'Create administrator account':admin?'Sign in':reset?'Save new password':signup?'Create account':'Log in';
  showModal(`<div class="auth-layout">
    <aside class="auth-welcome"><img src="../../assets/logo.png" alt="SmartHatch logo"><h2>SmartHatch</h2><p>Your incubation records,<br>in one place.</p><small>${admin||setup?'Administration':'Farmer workspace'}</small></aside>
    <section class="auth-content" aria-labelledby="auth-title">
      <button class="auth-close icon-button" data-close aria-label="Close account dialog">×</button>
      ${tabs}
      <h2 id="auth-title">${title}</h2>
      <p>${intro}</p>
      <form id="auth-form" data-mode="${mode}">
        ${signup||setup?`<div class="field"><label for="auth-name">Your name</label><input id="auth-name" name="name" maxlength="60" required autocomplete="name" value="${escapeHtml(defaults.name)}"></div>`:''}
        <div class="field"><label for="auth-email">Email</label><input id="auth-email" name="email" type="email" maxlength="254" required autocomplete="${admin||setup?'username':'email'}" inputmode="email" autocapitalize="none" spellcheck="false" value="${escapeHtml(defaults.email)}"></div>
        ${reset?'<div class="field"><label for="recovery-code">Recovery code</label><input id="recovery-code" name="recovery" required autocomplete="off" autocapitalize="characters" spellcheck="false"></div>':''}
        ${passwordField('auth-password','password',reset?'New password':'Password',signup||reset||setup?'new-password':'current-password',signup||reset||setup)}
        ${signup||reset||setup?passwordField('confirm-password','confirm','Confirm password','new-password'):'<button type="button" class="text-button forgot-password" data-auth="reset">Forgot password?</button>'}
        <p class="auth-error" role="alert" hidden></p>
        <button class="button primary auth-submit" type="submit">${submitLabel}</button>
      </form>
      ${admin||setup?`<button type="button" class="text-button auth-alt" data-auth="login">← Back to farmer log in</button>`:`<button type="button" class="text-button auth-alt" data-auth="admin">Local administrator sign in</button>`}
      ${admin&&!administrator?`<button type="button" class="text-button auth-alt" data-auth="admin-setup">Set up local administrator access</button>`:''}
      <p class="auth-local-note">Accounts are saved in this browser only and do not sync across devices. No verification email is sent; keep your recovery code safe.</p>
    </section></div>`);
  modal.classList.add('auth-dialog');
  modal.scrollTop=0;
}
async function submitAuth(form){
  const epoch=authEpoch,data=new FormData(form),mode=form.dataset.mode,email=String(data.get('email')||'').trim().toLowerCase(),password=String(data.get('password')||''),name=String(data.get('name')||'').trim();
  const valid=()=>epoch===authEpoch&&modal.open&&form===$('#auth-form'),error=form.querySelector('.auth-error'),submit=form.querySelector('[type="submit"]'),label=submit.innerHTML;
  error.hidden=true;submit.disabled=true;submit.textContent='Please wait…';
  try{
    if(!email||email.length>254||!/^\S+@\S+\.\S+$/.test(email))throw Error('Please enter a valid email address.');
    if(password.length<8||password.length>128||!password.trim())throw Error('Use a password with 8 to 128 characters.');
    if(mode!=='login'&&mode!=='admin'&&password!==String(data.get('confirm')))throw Error('The passwords do not match.');
    if(mode==='admin'){
      const a=readStore().accounts.find(item=>item.email===email);
      if(!a)throw Error('No administrator account matches these details.');
      const hash=await hashSecret(password,a.salt);if(!valid())return;
      if(!sameHash(hash,a.hash))throw Error('The email or password is incorrect.');
      if(a.role!=='admin')throw Error('This account does not have administrator access.');
      const latest=readStore().accounts.find(item=>item.id===a.id);
      if(!latest||latest.hash!==a.hash)throw Error('Your account changed. Please sign in again.');
      enterAccount(a.id);navigate('admin-tools');return;
    }
    if(mode==='admin-setup'){
      if(hasAdministrator())throw Error('An administrator account already exists in this browser.');
      if(!name||name.length>60)throw Error('Please enter your name using 1–60 characters.');
      if(readStore().accounts.some(a=>a.email===email))throw Error('This email already has an account in this browser. Sign in instead.');
      const salt=randomHex(),recoverySalt=randomHex(),code=randomHex().toUpperCase(),id=randomHex();
      const [hash,recoveryHash]=await Promise.all([hashSecret(password,salt),hashSecret(code,recoverySalt)]);if(!valid())return;
      const store=readStore();if(store.accounts.some(a=>a.email===email)||store.accounts.some(a=>a.role==='admin'))throw Error('This administrator could not be created. Please try again.');
      store.accounts.push({id,name,email,salt,hash,recoverySalt,recoveryHash,rounds:PASSWORD_ROUNDS,createdAt:Date.now(),role:'admin'});writeStore(store);enterAccount(id);
      showModal(`<div class="recovery-panel"><span class="icon-chip">♡</span><h2>Administrator access created, ${escapeHtml(name.split(/\s+/)[0])}.</h2><p>Save this recovery code somewhere safe. You’ll need it if you forget your password.</p><div class="recovery-code" tabindex="0">${code.match(/.{1,4}/g).join('-')}</div><p class="app-footnote">This code is shown only once. It cannot restore data removed from the browser.</p><button class="button primary app-wide" data-page="admin-tools">Open administration →</button></div>`);return;
    }
    if(mode==='signup'){
      if(!name||name.length>60)throw Error('Please enter your name using 1–60 characters.');
      if(readStore().accounts.some(a=>a.email===email))throw Error('This email already has an account in this browser. Please log in.');
      const salt=randomHex(),recoverySalt=randomHex(),code=randomHex().toUpperCase(),id=randomHex();
      const [hash,recoveryHash]=await Promise.all([hashSecret(password,salt),hashSecret(code,recoverySalt)]);if(!valid())return;
      const store=readStore();if(store.accounts.some(a=>a.email===email))throw Error('This account already exists. Please log in.');
      store.accounts.push({id,name,email,salt,hash,recoverySalt,recoveryHash,rounds:PASSWORD_ROUNDS,createdAt:Date.now()});writeStore(store);enterAccount(id);
      showModal(`<div class="recovery-panel"><span class="icon-chip">♡</span><h2>Welcome, ${escapeHtml(name.split(/\s+/)[0])}.</h2><p>Save this recovery code somewhere safe. You’ll need it if you forget your password.</p><div class="recovery-code" tabindex="0">${code.match(/.{1,4}/g).join('-')}</div><p class="app-footnote">This code is shown only once. It cannot restore data removed from the phone.</p><button class="button primary app-wide" data-page="home">Open SmartHatch →</button></div>`);
    }else{
      const a=readStore().accounts.find(a=>a.email===email);if(!a)throw Error(mode==='reset'?'The email or recovery code does not match an account in this browser.':'The email or password does not match an account in this browser.');
      if(mode==='login'){
        const hash=await hashSecret(password,a.salt);if(!valid())return;if(!sameHash(hash,a.hash))throw Error('The email or password does not match an account in this browser.');
        const latest=readStore().accounts.find(item=>item.id===a.id);if(!latest||latest.hash!==a.hash)throw Error('Your account changed. Please log in again.');enterAccount(a.id);navigate('home');
      }else{
        const code=String(data.get('recovery')||'').replace(/[\s-]/g,'').toUpperCase(),recoveryHash=await hashSecret(code,a.recoverySalt);if(!valid())return;if(!sameHash(recoveryHash,a.recoveryHash))throw Error('The email or recovery code does not match an account on this phone.');
        const salt=randomHex(),hash=await hashSecret(password,salt);if(!valid())return;const store=readStore(),latest=store.accounts.find(item=>item.id===a.id);if(!latest||latest.hash!==a.hash)throw Error('Your account changed. Please try again.');Object.assign(latest,{salt,hash});writeStore(store);
        if(state.userId===a.id)logout();showModal('<h2>Your password is updated.</h2><p>Log in with your new password.</p><button class="button primary" data-auth="login">Back to log in →</button>');
      }
    }
  }catch(failure){if(valid()){error.textContent=failure.message||'Please try again.';error.hidden=false;}}
  finally{if(valid()){submit.disabled=false;submit.innerHTML=label;}}
}
function logout(){state.userId=null;resetViewState();content.innerHTML='';$('#navigation').innerHTML='';$('.adoption-topbar').innerHTML='';$('#app').hidden=true;$('#landing').hidden=false;if(modal.open)modal.close();document.querySelectorAll('video').forEach(video=>video.pause());window.scrollTo({top:0,behavior:'instant'});}
function handleError(failure){const message=failure.message||'Please try again.',error=modal.open?$('.auth-error',$('#modal-content')):null;if(error){error.textContent=message;error.hidden=false;return;}setFeedback('Changes could not be saved',message,'error');if(state.userId){try{render();}catch(_){logout();showModal(`<h2>Your account could not be opened.</h2><p>${escapeHtml(message)}</p><p>Your saved data has not been replaced.</p><button class="button secondary" data-close>Close</button>`);}}}
