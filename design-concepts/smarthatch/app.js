'use strict';
// Estimated elapsed days from reported Start; sensor snapshot stays fixed and not live.
const $=(selector,root=document)=>root.querySelector(selector);
const content=$('#content'),modal=$('#modal');
// Preserve existing website accounts and legacy virtual batches without relabeling them.
const STORE_KEY='smarthatch.virtual.accounts.v1',PASSWORD_ROUNDS=150000,DAY=86400000;
const state={userId:null,page:'home',species:'chicken',feedback:null};
let authEpoch=0;
// Owner-reported batch: Chicken, 12 eggs, started 26 Oct 2026 8:00 AM PHT.
// The original Day 11 snapshot is retained as metadata, not current elapsed time.
// Reported Start and device clock are not controller-confirmed timing evidence.
const BATCH=Object.freeze({
  species:'chicken',name:'Chicken',local:'Manok',eggs:12,
  start:'2026-10-26T08:00:00+08:00',durationDays:21,snapshotDay:11,
  readingAt:'2026-11-05T09:00:00+08:00',
  temperature:36.3,humidity:51,turns:null,turnsTotal:null,
  lastTurnAt:null,valuesReportedOn:'2026-11-04'
});
const escapeHtml=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const species={
  chicken:{name:'Chicken',local:'Manok',days:21,temperature:'37.5 °C',humidity:'55%',description:'Chicken eggs are a familiar choice for poultry keepers. Only fertile eggs can develop into chicks. Choose fresh eggs with clean, intact shells.'},
  duck:{name:'Duck',local:'Philippine Mallard Duck · Itik',days:28,temperature:'37.5 °C',humidity:'65%',description:'Itik eggs are larger than chicken eggs and have their own incubation needs. Choose fresh, fertile eggs with intact shells. Prepared balut and salted eggs are not suitable for starting a batch.'},
  quail:{name:'Quail',local:'Japanese Quail · Pugo',days:18,temperature:'37.5 °C',humidity:'58%',description:'Pugo eggs are small and usually have speckled shells. Handle them gently and choose fresh, fertile eggs with intact shells.'}
};
const icons={home:'<path d="m3 10 9-7 9 7v10H3Z"/><path d="M9 20v-7h6v7"/>',species:'<path d="M19 14c0 5-3 7-7 7s-7-2-7-7S9 3 12 3s7 6 7 11Z"/>',history:'<path d="M3 11a9 9 0 1 1 2 7M3 4v7h7M12 7v5l3 2"/>',profile:'<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>'};
icons.monitor='<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8m-4-4v4M6 11h3l2-4 3 7 2-3h2"/>';
icons.farmers='<circle cx="9" cy="8" r="3"/><path d="M3 20v-2a6 6 0 0 1 12 0v2M17 5a3 3 0 0 1 0 6m2 3a5 5 0 0 1 2 4v2"/>';
icons.logout='<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>';
function icon(id){return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[id]||icons.species}</svg>`;}
function art(type,classes=''){return `<img class="${classes}" src="../../assets/species/${type}.png" alt="${species[type].name} eggs">`;}
function greetingForHour(hour){return hour<12?'Good morning':hour<18?'Good afternoon':'Good evening';}
function sectionLabel(text){return `<div class="app-section-label">${text}</div>`;}
function button(label,page,primary=false){return `<button class="button ${primary?'primary':'secondary'} app-wide" data-page="${page}">${label}</button>`;}
function notice(title,message,tone='info',classes=''){return `<section class="app-notice ${tone} ${classes}" role="${tone==='error'?'alert':'status'}"><span class="notice-symbol" aria-hidden="true">${tone==='error'?'!':tone==='warning'?'⚠':tone==='success'?'✓':'ⓘ'}</span><div><strong>${escapeHtml(title)}</strong><p>${escapeHtml(message)}</p></div></section>`;}
function feedback(){return state.feedback?notice(state.feedback.title,state.feedback.message,state.feedback.tone):'';}
function setFeedback(title,message,tone='info'){state.feedback={title,message,tone};}
function snapshotNotice(){return notice('Readings are not live','The 36.3 °C and 51% values were reported on 4 November; they have not been confirmed for the 5 November, 9:00 AM snapshot. Updating the day estimate does not update these readings. This website cannot connect to the incubator.','warning','saved-warning');}
function legacyHistory(){
  const records=currentAccount()?.batches;
  if(!Array.isArray(records)||!records.length)return '';
  return sectionLabel('EARLIER VIRTUAL RECORDS')+'<p class="app-footnote">Preserved from the earlier website. These virtual records are separate from the reported incubation and remain read-only here.</p>'+records.map(r=>{
    if(!r||typeof r!=='object')return '';
    const label=species[r.type]?.name||'Saved species';
    const count=Number.isInteger(r.eggs)&&r.eggs>0?r.eggs:'—';
    const result=Number.isInteger(r.hatched)&&r.hatched>=0?r.hatched:'Not recorded';
    return `<article class="card adoption-record"><h3>${escapeHtml(label)} · Virtual record</h3><p>Batch ${escapeHtml(String(r.id??'—').slice(0,80))} · ${escapeHtml(count)} eggs</p><p>Status: ${escapeHtml(String(r.status??'Unknown').slice(0,40))}</p><p>Hatched: ${escapeHtml(result)}</p><p>Started: ${escapeHtml(String(r.start??'Unknown').slice(0,80))}</p></article>`;
  }).join('');
}
function resetViewState(){Object.assign(state,{page:'home',species:'chicken',feedback:null});AdminDemo.reset();}
function enterAccount(id){WebsiteAccounts.requireLocal();resetViewState();state.userId=id;}
function activeBatch(){return currentAccount()?BATCH:null;}
function allRecords(){return currentAccount()?[BATCH]:[];}
function expectedHatch(){return new Date(Date.parse(BATCH.start)+BATCH.durationDays*DAY);}
function instantLabel(date){return new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',year:'numeric',hour:'numeric',minute:'2-digit',hour12:true,timeZone:'Asia/Manila'}).format(new Date(date))+' PHT';}
function elapsedDayValue(){return '<span data-elapsed-day>—</span>';}
function elapsedProgress(){return '<div class="journey-progress"><i data-elapsed-progress style="width:0%"></i></div>';}
function elapsedContext(){return '<small class="day-context" data-elapsed-context>Estimated · reported start</small>';}
function elapsedTimeNote(){return '<p class="app-footnote elapsed-note">Day estimate uses the reported start and your device clock—not controller-confirmed time. <span data-elapsed-clock></span></p>';}
function refreshElapsedDay(now=Date.now()){
  if(!state.userId||!document.querySelector('[data-elapsed-day]'))return;
  const time=typeof IncubationElapsed==='object'?IncubationElapsed.calculate(BATCH.start,now,BATCH.durationDays):{day:null,progressPercent:null,reason:'calculator-unavailable'};
  const update=(selector,text)=>document.querySelectorAll(selector).forEach(el=>{if(el.textContent!==text)el.textContent=text;});
  update('[data-elapsed-day]',time.day===null?'—':String(time.day));
  update('[data-elapsed-context]',time.reason==='calculator-unavailable'?'Estimate unavailable · reload preview':time.day===null?'Estimate unavailable · check device clock':'Estimated · reported start');
  document.querySelectorAll('[data-elapsed-progress]').forEach(el=>{el.style.width=(time.progressPercent??0).toFixed(2)+'%';el.parentElement.hidden=time.progressPercent===null;});
  update('[data-elapsed-clock]',time.reason==='calculator-unavailable'?'Reload the page to load the day calculator.':time.day===null?'Check the reported start and device clock.':'As of '+instantLabel(now)+'.');
}
function ongoingBadge(){return '<span class="reported-status">◴ &nbsp; Ongoing incubation</span>';}
function blockedEntry(){return `<section class="blocked-entry"><button class="button secondary app-wide" disabled>Start a new incubation</button><p>An incubation is already ongoing: Chicken · 12 eggs. Review the current incubation before starting another batch.</p></section>`;}
function summaryDates(){return `<div class="summary-list"><div class="summary-row"><span>Reported start</span><strong>${instantLabel(BATCH.start)}</strong></div><div class="summary-row"><span>Expected hatch · Estimate</span><strong>${instantLabel(expectedHatch())}</strong></div></div>`;}
function reportCard(){return `<article class="card report-card"><div class="record-heading">${art('chicken')}<div><h2>Chicken incubation</h2><p>12 eggs set</p></div></div>${ongoingBadge()}<div class="summary-row"><span>Incubation day${elapsedContext()}</span><strong class="reported-day">${elapsedDayValue()}<small>/${BATCH.durationDays}</small></strong></div>${elapsedProgress()}${elapsedTimeNote()}</article>`;}
function render(){
  const account=currentAccount();if(!account)return logout();
  AdminDemo.applyRole(account.role==='admin'?'admin':'farmer');
  if(state.page.startsWith('admin-')&&!AdminDemo.isAdmin())state.page='home';
  const titles={home:`${greetingForHour(new Date().getHours())}, ${account.name.trim().split(/\s+/)[0]||'there'}.`,monitor:'Current incubation',species:'Egg species',details:species[state.species].name,history:'Incubation history',profile:'My account',edit:'Edit profile',guide:'Farmer guide',blocked:'Current incubation','admin-tools':'Manage farmers','admin-farmers':'Manage farmers','admin-farmer':'Farmer details','admin-assign':'Record access','admin-activity':'Access log'};
  const descriptions={home:'Your incubation at a glance.',monitor:'Review the estimated day, last reported readings and original dates.',species:'Reference information for Chicken, Itik and Pugo.',history:'Your reported incubation and preserved earlier records.',profile:'Account details saved in this browser.','admin-tools':'Review farmer accounts and manage access to incubation records.','admin-farmers':'Review farmer accounts and manage access to incubation records.','admin-farmer':'Account information and assigned record access.','admin-assign':'Link an existing incubation record to a verified farmer.','admin-activity':'Review record-access changes from this session.'};
  const header=$('.adoption-topbar');header.classList.remove('home-topbar');
  const heading=state.page==='home'?`${greetingForHour(new Date().getHours())}, <span class="greeting-name">${escapeHtml(account.name.trim().split(/\s+/)[0]||'there')}</span>.`:escapeHtml(titles[state.page]||'SmartHatch');
  header.innerHTML=`<div class="header-copy"><span class="header-eyebrow">${state.page.startsWith('admin-')?'Administration':'Workspace'}</span><h1 ${state.page==='home'?'class="personal-greeting"':''}>${heading}</h1>${descriptions[state.page]?`<p class="header-description">${escapeHtml(descriptions[state.page])}</p>`:''}</div><div class="header-account"><span>${escapeHtml(account.name.trim().split(/\s+/)[0]||'Account')}<small>${AdminDemo.isAdmin()?'Administrator':'Farmer'}</small></span><button class="app-profile-button" data-page="profile" aria-label="Open my account">${icon('profile')}</button></div>`;
  const tab=state.page.startsWith('admin-')?'admin-tools':state.page==='details'?'species':state.page==='edit'||state.page==='guide'?'profile':state.page==='blocked'?'monitor':state.page;
  if(state.page.startsWith('admin-'))header.querySelector('.header-copy').insertAdjacentHTML('beforeend','<p class="app-footnote">Local administration exercise only. Listed farmers and assignments are illustrative, not real accounts or cloud permissions.</p>');
  const navItem=(id,label,symbol)=>`<button class="nav-item ${tab===id?'active':''}" data-page="${id}" aria-label="${label}" title="${label}" ${tab===id?'aria-current="page"':''}>${icon(symbol)}<span>${label}</span></button>`;
  $('#navigation').innerHTML='<p class="website-nav-label">Workspace</p>'+[['home','Home','home'],['monitor','Current Incubation','monitor'],['species','Species','species'],['history','History','history'],['profile','My Account','profile']].map(([id,label,symbol])=>navItem(id,label,symbol)).join('')+(AdminDemo.isAdmin()?'<p class="website-nav-label">Administration</p>'+navItem('admin-tools','Manage Farmers','farmers'):'')+'<div class="website-sidebar-footer"><button class="nav-item sidebar-logout" data-logout aria-label="Log out" title="Log out">'+icon('logout')+'<span>Log out</span></button></div>';
  $('#navigation').hidden=false;
  const pages={home:homePage,monitor:monitorPage,species:speciesPage,details:detailsPage,history:historyPage,profile:profilePage,edit:editProfilePage,guide:guidePage,blocked:blockedPage,...AdminDemo.pages};
  content.innerHTML=feedback()+(pages[state.page]||homePage)();
  if(state.page==='history')content.insertAdjacentHTML('beforeend',legacyHistory());
  refreshElapsedDay();
}
function navigate(page){
  const account=currentAccount();if(!account)return authDialog('login');
  AdminDemo.applyRole(account.role==='admin'?'admin':'farmer');
  if(['choose','setup','checklist','start','finish','new'].includes(page))page='blocked';
  if(!['home','monitor','species','details','history','profile','edit','guide','blocked',...Object.keys(AdminDemo.pages)].includes(page))page='home';
  if(page.startsWith('admin-')&&!AdminDemo.isAdmin())page='home';
  document.querySelectorAll('video').forEach(video=>video.pause());if(modal.open)modal.close();state.page=page;$('#landing').hidden=true;$('#app').hidden=false;render();window.scrollTo({top:0,behavior:'instant'});content.focus({preventScroll:true});
  if(typeof content.getAnimations==='function')content.getAnimations().forEach(a=>a.cancel());
  if(!matchMedia('(prefers-reduced-motion: reduce)').matches&&!document.documentElement.classList.contains('motion-paused')&&typeof content.animate==='function')content.animate([{opacity:.6,transform:'translateY(7px)'},{opacity:1,transform:'translateY(0)'}],{duration:220,easing:'ease-out'});
}
function homePage(){return `<div class="website-home-grid"><section>${sectionLabel('CURRENT INCUBATION')}${reportCard()}${button('View Current Incubation','monitor',true)}</section><section>${sectionLabel('LAST REPORTED READINGS')}<div class="card home-readings offline-readings"><h2>Incubator Readings</h2><p class="repo-muted">Values reported on 4 November 2026</p><div class="home-sensor-grid"><div><span>Temperature</span><strong>${BATCH.temperature} <small>°C</small></strong></div><div><span>Humidity</span><strong>${BATCH.humidity} <small>%</small></strong></div></div><div class="repo-turning">↻ &nbsp; Egg turning: no confirmed update</div></div>${snapshotNotice()}</section></div>${sectionLabel('OVERVIEW')}<div class="app-overview-stats"><button class="card app-stat" data-page="history"><span class="stat-icon">▣</span><strong>1</strong><span>ONGOING INCUBATION</span></button><button class="card app-stat" data-page="history"><span class="stat-icon">♧</span><strong>—</strong><span>HATCH RESULT</span><small>Not recorded</small></button><button class="card app-stat" data-page="species"><span class="stat-icon">${icon('species')}</span><strong class="stat-word">Chicken</strong><span>CURRENT SPECIES</span></button></div>`;}
function profileSpecs(id){const s=species[id];return `<div class="preset-values"><div><strong>${s.temperature}</strong><small>Temperature</small></div><div><strong>${s.humidity} RH</strong><small>Humidity</small></div><div><strong>${s.days} days</strong><small>Incubation Duration</small></div></div>`;}
function speciesPage(){return '<p class="screen-intro">Browse the species information. A new batch cannot start while the current incubation is ongoing.</p><div class="app-species-list">'+Object.entries(species).map(([id,s])=>`<article class="card app-species-card"><button class="repo-species-head" data-species="${id}">${art(id,'app-species-art')}<span><strong>${s.name}</strong><small>${s.local}</small></span><span class="repo-chevron">›</span></button><p>${s.description}</p>${profileSpecs(id)}<button class="button secondary app-wide" data-species="${id}">View species details</button></article>`).join('')+'</div>';}
function detailsPage(){const s=species[state.species];return `<div class="repo-species-details">${art(state.species,'detail-species-art')}<h2>${s.name}</h2><p class="repo-muted">${s.local}</p><div class="summary-list"><div class="summary-row"><span>Incubation Duration</span><strong>${s.days} days</strong></div><div class="summary-row"><span>Temperature</span><strong>${s.temperature}</strong></div><div class="summary-row"><span>Humidity</span><strong>${s.humidity} RH</strong></div></div><p class="app-footnote">These are species settings, not live readings.</p>${sectionLabel('ABOUT THIS SPECIES')}<p>${s.description}</p>${blockedEntry()}${button('View Current Incubation','monitor',true)}</div>`;}
function dial(label,value,unit,maximum){return `<div class="reading-tile"><span>${label}</span><div class="reading-arc" style="--reading-fill:${value/maximum*50}%"><div><strong>${value}</strong><small>${unit}</small></div></div><small>Display scale 0–${maximum} ${unit}</small></div>`;}
function monitorPage(){return `<section class="card adoption-monitor"><div class="monitor-identity">${art('chicken')}<h2>Chicken</h2><p>12 eggs set</p>${ongoingBadge()}</div><div class="paired-metrics"><div><span>Incubation day${elapsedContext()}</span><strong>${elapsedDayValue()}<small>/${BATCH.durationDays}</small></strong>${elapsedProgress()}</div><div><span>Egg turning</span><strong>—</strong><small>No confirmed update</small></div></div>${elapsedTimeNote()}<div class="reading-freshness"><strong>Sensor snapshot: ${instantLabel(BATCH.readingAt)}</strong></div>${snapshotNotice()}<div class="sensor-pair">${dial('Temperature',BATCH.temperature,'°C',50)}${dial('Humidity',BATCH.humidity,'%',100)}</div>${summaryDates()}<p class="app-footnote">Expected hatch is an estimate—not a guaranteed result or automatic completion.</p></section>`+button('View History','history');}
function blockedPage(){return notice('An incubation is already ongoing','The Chicken incubation contains 12 eggs. A second incubation cannot be started while this batch is ongoing.','warning')+reportCard()+button('View Current Incubation','monitor',true);}
function historyPage(){return `<p class="screen-intro">No hatch result has been recorded. The current day is estimated from the reported start. Earlier virtual records remain separate and read-only.</p><article class="card adoption-record"><div class="record-heading">${art('chicken')}<div><h3>Chicken incubation</h3><small>12 eggs set · Owner-reported start</small></div></div>${ongoingBadge()}<div class="record-figures"><div><small>Estimated incubation day</small><strong>${elapsedDayValue()} / ${BATCH.durationDays}</strong></div><div><small>Hatch result</small><strong>Not recorded</strong></div></div>${elapsedTimeNote()}<button class="record-expand" data-expand="record-details" aria-expanded="false" aria-controls="record-details">Dates &amp; information <span>⌄</span></button><div id="record-details" class="record-expanded" hidden>${summaryDates()}<p>Sensor snapshot: ${instantLabel(BATCH.readingAt)}. This website cannot receive new incubator readings.</p></div><button class="text-button" data-page="monitor">View Current Incubation →</button></article>`;}
function option(label,page,id='profile'){return `<button class="profile-option" data-page="${page}"><span class="repo-option-icon">${icon(id)}</span><span><strong>${label}</strong></span><span aria-hidden="true">›</span></button>`;}
function profilePage(){const a=requireAccount();return `<section class="profile-identity"><div class="profile-avatar">${icon('profile')}</div><h2>${escapeHtml(a.name)}</h2></section>${sectionLabel('PROFILE')}<section class="option-group">${option('Edit Profile','edit')}${option('Farmer Guide','guide','history')}<button class="profile-option" data-version><span class="repo-option-icon">${icon('history')}</span><span><strong>App Version</strong><small>SmartHatch 0.9</small></span><span aria-hidden="true">›</span></button></section><button class="text-button app-wide" data-logout>Log out</button>`;}
function editProfilePage(){const a=requireAccount();return `<form id="profile-form" data-owner="${a.id}"><div class="profile-avatar">${icon('profile')}</div><div class="field"><label for="profile-name">Your name</label><input id="profile-name" name="name" required maxlength="60" autocomplete="name" value="${escapeHtml(a.name)}"></div><button class="button primary app-wide" type="submit">Save changes</button></form>`;}
function guidePage(){return '<p class="screen-intro">A few simple steps to help you care for the current batch.</p>'+$('#farmer-guide .farmer-steps').outerHTML+button('View Current Incubation','monitor',true);}
function showModal(html){authEpoch++;modal.classList.remove('auth-dialog','filter-dialog');$('#modal-content').innerHTML=html;const heading=modal.querySelector('h2');if(heading){if(!heading.id)heading.id='modal-heading';modal.setAttribute('aria-labelledby',heading.id);modal.removeAttribute('aria-label');}else{modal.removeAttribute('aria-labelledby');modal.setAttribute('aria-label','SmartHatch message');}if(!modal.open)modal.showModal();modal.scrollTop=0;}
document.addEventListener('click',event=>{
  const el=event.target.closest('button,a');if(!el)return;
  try{
    if(AdminDemo.handleClick(el))return;
    if(el.hasAttribute('data-enter'))return state.userId?navigate('home'):authDialog('login');
    if(el.hasAttribute('data-auth'))return authDialog(el.dataset.auth);
    if(el.hasAttribute('data-close'))return modal.close();
    if(el.hasAttribute('data-password-toggle')){const id=el.getAttribute('aria-controls');if(!['auth-password','confirm-password'].includes(id))return;const input=modal.querySelector('#'+id);if(!input||input.form!==el.form||input.form?.id!=='auth-form')return;const show=input.type==='password',label=(show?'Hide ':'Show ')+el.dataset.passwordLabel;input.type=show?'text':'password';el.innerHTML=passwordEyeIcon(show);el.setAttribute('aria-pressed',String(show));el.setAttribute('aria-label',label);el.title=label;return;}
    if(el.hasAttribute('data-motion-toggle')){const paused=document.documentElement.classList.toggle('motion-paused');el.setAttribute('aria-pressed',String(paused));el.textContent=paused?'Resume animations':'Pause animations';return;}
    if(el.hasAttribute('data-incubator-view')){const angle=el.dataset.incubatorView==='angle',image=$('#incubator-photo');image.src=`../../assets/physicalincubator${angle?'2':'1'}.png`;image.alt=angle?'SmartHatch incubator, side angle':'SmartHatch incubator, front view';document.querySelectorAll('[data-incubator-view]').forEach(b=>b.setAttribute('aria-pressed',String(b===el)));return;}
    if(el.hasAttribute('data-page')){event.preventDefault();state.feedback=null;return navigate(el.dataset.page);}
    if(el.hasAttribute('data-new')||el.hasAttribute('data-start')||el.hasAttribute('data-confirm-start')||el.hasAttribute('data-finish'))return navigate('blocked');
    if(el.hasAttribute('data-species')){if(!species[el.dataset.species])return;state.species=el.dataset.species;if(!currentAccount()){const s=species[state.species];return showModal(`<h2>${s.name} · ${s.local}</h2>${profileSpecs(state.species)}<p>${s.description}</p><button class="button secondary" data-close>Back</button>`);}return navigate('details');}
    if(el.hasAttribute('data-expand')){const panel=document.getElementById(el.dataset.expand);panel.hidden=!panel.hidden;el.setAttribute('aria-expanded',String(!panel.hidden));el.querySelector('span').textContent=panel.hidden?'⌄':'⌃';return;}
    if(el.hasAttribute('data-version'))return showModal('<h2>SmartHatch · Preview build</h2><p>Days are estimated from the reported start and your device clock. Sensor values remain an old snapshot. Accounts stay in this browser and do not sync with the APK. This website cannot connect to the incubator or start another batch.</p><button class="button primary" data-close>Got it</button>');
    if(el.hasAttribute('data-logout'))return showModal('<h2>Log out of SmartHatch?</h2><p>Your account stays saved in this browser.</p><div class="modal-actions"><button class="button secondary" data-close>Stay here</button><button class="button primary" data-confirm-logout>Log out</button></div>');
    if(el.hasAttribute('data-confirm-logout'))return logout();
  }catch(failure){handleError(failure);}
});
document.addEventListener('input',event=>{const error=event.target.form?.querySelector('.auth-error');if(error)error.hidden=true;});
document.addEventListener('submit',event=>{event.preventDefault();const form=event.target,data=new FormData(form);if(form.id==='auth-form')return void submitAuth(form);try{if(AdminDemo.handleSubmit(form,data))return;if(form.id==='profile-form'){if(form.dataset.owner!==state.userId)throw Error('Please reopen your profile.');const name=String(data.get('name')||'').trim();if(!name||name.length>60){setFeedback('Please enter your name','Use 1–60 characters, not only spaces.','error');return render();}mutateAccount(a=>{a.name=name;});setFeedback('Profile updated','Your name has been saved.','success');return navigate('profile');}}catch(failure){handleError(failure);}});
modal.addEventListener('close',()=>{if(!modal.open){authEpoch++;$('#modal-content').innerHTML='';}});
document.addEventListener('visibilitychange',()=>{if(document.hidden)document.querySelectorAll('video').forEach(v=>v.pause());else refreshElapsedDay();});
window.addEventListener('pageshow',()=>refreshElapsedDay());
window.setInterval(()=>{if(!document.hidden)refreshElapsedDay();},30000);
window.addEventListener('pagehide',()=>document.querySelectorAll('video').forEach(v=>v.pause()));
window.addEventListener('storage',event=>{if(event.key===STORE_KEY&&state.userId){try{if(!currentAccount())logout();else if(!modal.open)render();}catch(failure){handleError(failure);}}});
if(location.hostname==='appassets.androidplatform.net')document.documentElement.classList.add('native-app');
