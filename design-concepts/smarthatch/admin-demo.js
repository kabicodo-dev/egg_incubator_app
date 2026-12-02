'use strict';

// Farmer administration screens. Access is granted by the signed-in account's
// administrator role, which this preview stores in this browser only.
const AdminDemo = (() => {
  // Example fixtures only. example.com is reserved for documentation and
  // cannot receive mail; these are not real farmer accounts.
  const farmers = Object.freeze([
    {id: 'member-maria', name: 'Maria Santos', email: 'maria.santos@example.com', verified: true},
    {id: 'member-juan', name: 'Juan Dela Cruz', email: 'juan.delacruz@example.com', verified: true},
    {id: 'member-ana', name: 'Ana Reyes', email: 'ana.reyes@example.com', verified: true},
    {id: 'member-liza', name: 'Liza Mendoza', email: 'liza.mendoza@example.com', verified: true}
  ]);
  const record = Object.freeze({name: 'Chicken Batch 01', detail: '12 eggs · started 26 October 2026'});
  let admin = false;
  let assigned = null;
  let selected = null;
  let search = '';
  let verification = 'all';
  let events = [];

  function reset() {
    admin = false;
    assigned = selected = null;
    search = '';
    verification = 'all';
    events = [];
  }

  // Role comes from the signed-in account, never from a client toggle.
  function applyRole(role) {
    const next = role === 'admin';
    if (next === admin) return; // keep the current screen when the role is unchanged
    admin = next;
    selected = null;
    search = '';
    verification = 'all';
  }

  function tabs(active) {
    const entries = [['admin-tools', 'Farmers'], ['admin-assign', 'Record access'], ['admin-activity', 'Access log']];
    return `<nav class="admin-tabs" aria-label="Farmer management sections">${entries.map(([page, label]) =>
      `<button data-page="${page}" ${page === active ? 'aria-current="page"' : ''}>${label}</button>`
    ).join('')}</nav>`;
  }

  function emailStatus(user) {
    return `<span class="status-label ${user.verified ? 'verified' : 'pending'}"><i aria-hidden="true"></i>${user.verified ? 'Verified' : 'Not verified'}</span>`;
  }

  function farmerRow(user) {
    return `<tr>
      <th scope="row" data-label="Farmer"><div class="table-person"><span class="admin-avatar" aria-hidden="true">${user.name.split(' ').map(part => part[0]).join('').slice(0, 2)}</span>
        <span><strong>${escapeHtml(user.name)}</strong><small>${escapeHtml(user.email)}</small></span></div></th>
      <td data-label="Email status">${emailStatus(user)}</td>
      <td data-label="Record access">${assigned === user.id ? `<span class="assigned-record">${record.name}</span>` : '<span class="muted">Not assigned</span>'}</td>
      <td data-label="Action" class="table-action"><button class="row-action" data-admin-farmer="${user.id}" aria-label="Open ${escapeHtml(user.name)}">View details <span aria-hidden="true">→</span></button></td>
    </tr>`;
  }

  function farmersPage() {
    if (!admin) return '';
    const matches = farmers.filter(user =>
      (user.name + ' ' + user.email).toLowerCase().includes(search.toLowerCase()) &&
      (verification === 'all' || (verification === 'verified' ? user.verified : !user.verified))
    );
    return `${tabs('admin-tools')}
      <section class="management-panel" aria-labelledby="farmer-list-title">
        <div class="panel-heading"><div><h2 id="farmer-list-title">Farmer accounts</h2><p>Review accounts and choose who can view an incubation record.</p></div><span class="panel-count">${farmers.length} accounts</span></div>
        <form id="admin-farmer-search" class="table-toolbar">
          <div class="field search-field"><label for="admin-search">Search farmers</label><input id="admin-search" name="search" type="search" maxlength="100" value="${escapeHtml(search)}" placeholder="Name or email"></div>
          <div class="field"><label for="admin-verification">Email status</label><select id="admin-verification" name="verification">${[['all', 'All statuses'], ['verified', 'Verified'], ['pending', 'Not verified']].map(([value, label]) => `<option value="${value}" ${value === verification ? 'selected' : ''}>${label}</option>`).join('')}</select></div>
          <button class="button secondary" type="submit">Apply filters</button>
        </form>
        <div class="table-scroll"><table class="management-table"><caption class="sr-only">Farmer accounts and their record access</caption><thead><tr><th scope="col">Farmer</th><th scope="col">Email status</th><th scope="col">Record access</th><th scope="col"><span class="sr-only">Actions</span></th></tr></thead><tbody>${matches.map(farmerRow).join('')}</tbody></table></div>
        ${matches.length ? '' : '<div class="table-empty"><h3>No matching farmers</h3><p>Try another name or choose a different email status.</p><button class="row-action" data-admin-clear>Clear filters</button></div>'}
        <div class="panel-footer" role="status">${matches.length} of ${farmers.length} farmers shown<span>Administrator view</span></div>
      </section>`;
  }

  function farmerPage() {
    if (!admin) return '';
    const user = farmers.find(item => item.id === selected);
    if (!user) return farmersPage();
    const hasAccess = assigned === user.id;
    return `${tabs('admin-tools')}<div class="detail-layout">
      <section class="management-panel" aria-labelledby="farmer-detail-title">
        <div class="panel-heading"><div class="table-person"><span class="admin-avatar" aria-hidden="true">${user.name.split(' ').map(part => part[0]).join('').slice(0, 2)}</span><div><h2 id="farmer-detail-title">${escapeHtml(user.name)}</h2><p>Farmer account</p></div></div>${emailStatus(user)}</div>
        <dl class="account-facts"><div><dt>Email address</dt><dd>${escapeHtml(user.email)}</dd></div><div><dt>Record access</dt><dd>${hasAccess ? record.name : 'Not assigned'}</dd></div><div><dt>Account type</dt><dd>Farmer</dd></div></dl>
        <div class="panel-actions">${hasAccess
          ? '<button class="button admin-danger" data-admin-access="remove">Remove record access</button>'
          : user.verified
            ? '<button class="button primary" data-page="admin-assign">Assign records</button>'
            : '<p class="inline-warning"><strong>Verify email first.</strong> This account cannot receive record access yet.</p>'}</div>
      </section>
      <aside class="context-note"><h3>What does access allow?</h3><p>The farmer can view the records assigned to their account.</p><p>Assignment does not start an incubation, change its original information, or grant hardware control.</p><button class="row-action" data-page="admin-tools">Back to farmers</button></aside>
    </div>`;
  }

  function assignmentPage() {
    if (!admin) return '';
    const owner = farmers.find(user => user.id === assigned);
    return `${tabs('admin-assign')}<div class="detail-layout">
      <section class="management-panel" aria-labelledby="record-access-title">
        <div class="panel-heading"><div><h2 id="record-access-title">Record assignment</h2><p>Choose the farmer allowed to view this record.</p></div></div>
        <div class="record-choice"><span class="record-mark" aria-hidden="true">A</span><div><strong>${record.name}</strong><small>${record.detail}</small></div><span class="status-label">${owner ? 'Assigned' : 'Not assigned'}</span></div>
        ${owner ? `<dl class="account-facts"><div><dt>Assigned farmer</dt><dd>${escapeHtml(owner.name)}</dd></div><div><dt>Email address</dt><dd>${escapeHtml(owner.email)}</dd></div></dl><div class="panel-actions"><p class="inline-help">To assign a different farmer, remove the existing access first. The record will be preserved.</p><button class="button admin-danger" data-admin-access="remove">Remove record access</button></div>`
          : `<form id="admin-assignment" class="assignment-form"><div class="field"><label for="admin-assignee">Farmer account</label><select id="admin-assignee" name="farmer" aria-describedby="assignment-help" required><option value="">Choose a verified farmer</option>${farmers.filter(user => user.verified).map(user => `<option value="${user.id}" ${selected === user.id ? 'selected' : ''}>${escapeHtml(user.name)}</option>`).join('')}</select><small id="assignment-help">Only accounts with a verified email are listed.</small></div><div class="form-actions"><button class="button primary" type="submit">Review assignment</button><button class="button secondary" type="button" data-page="admin-tools">Cancel</button></div></form>`}
      </section>
      <aside class="context-note"><h3>Access is not ownership</h3><p>This connects a farmer to an existing record. It does not rewrite the original batch, register the running incubation or send a command.</p><p>Changes made here are recorded in this browser session.</p></aside>
    </div>`;
  }

  function activityPage() {
    if (!admin) return '';
    return `${tabs('admin-activity')}<section class="management-panel" aria-labelledby="access-log-title">
      <div class="panel-heading"><div><h2 id="access-log-title">Access changes</h2><p>Assignments and removals made in this session.</p></div><span class="panel-count">${events.length} ${events.length === 1 ? 'change' : 'changes'}</span></div>
      ${events.length ? `<ol class="access-timeline">${events.map(event => `<li><span class="event-marker" aria-hidden="true"></span><div><strong>${escapeHtml(event.title)}</strong><p>${escapeHtml(event.detail)}</p><small>Administrator · Change ${event.number}</small></div></li>`).join('')}</ol>`
        : '<div class="table-empty"><span class="empty-mark" aria-hidden="true">↳</span><h3>No access changes yet</h3><p>When you assign or remove record access, the change will appear here.</p><button class="row-action" data-page="admin-assign">Review record access →</button></div>'}
      <div class="panel-footer">Session record — reloading this page clears this list.</div>
    </section>`;
  }

  function confirmAccess(id) {
    if (!admin || !currentAccount()) return;
    const user = farmers.find(item => item.id === id);
    if (id !== null && (!user?.verified || assigned !== null)) return;
    const removing = id === null;
    if (removing && assigned === null) return;
    const owner = farmers.find(item => item.id === assigned);
    showModal(`<div class="assignment-confirmation"><h2>${removing ? 'Remove record access?' : `Assign ${record.name}?`}</h2>
      <p>${removing ? `${escapeHtml(owner.name)} will no longer be linked to this record. The record itself will not be deleted.` : `${escapeHtml(user.name)} will be able to view this record.`}</p>
      <dl class="confirmation-facts"><div><dt>Record</dt><dd>${record.name}</dd></div><div><dt>Farmer</dt><dd>${escapeHtml((user || owner).name)}</dd></div></dl>
      <p class="inline-help">No incubation will be started, stopped or changed.</p>
      <div class="modal-actions"><button class="button secondary" data-close>Cancel</button><button class="button ${removing ? 'admin-danger' : 'primary'}" data-admin-confirm="${removing ? 'remove' : user.id}">${removing ? 'Remove access' : 'Assign record'}</button></div></div>`);
  }

  function commit(id) {
    if (!admin || !currentAccount()) return false;
    const removing = id === 'remove';
    const user = farmers.find(item => item.id === id);
    if (removing ? assigned === null : !user?.verified || assigned !== null) return false;
    const name = farmers.find(item => item.id === assigned)?.name;
    assigned = removing ? null : user.id;
    events.unshift({
      number: events.length + 1,
      title: removing ? 'Record access removed' : 'Record access assigned',
      detail: removing ? `${name} can no longer view ${record.name}. The record was preserved.` : `${user.name} can now view ${record.name}.`
    });
    if (modal.open) modal.close();
    setFeedback(removing ? 'Record access removed' : 'Record assigned', 'The incubation record itself was not changed.');
    navigate('admin-assign');
    return true;
  }

  function handleClick(el) {
    if (el.hasAttribute('data-admin-farmer')) {
      if (admin) {selected = el.dataset.adminFarmer; navigate('admin-farmer');}
      return true;
    }
    if (el.hasAttribute('data-admin-clear')) {
      if (admin) {search = ''; verification = 'all'; render();}
      return true;
    }
    if (el.hasAttribute('data-admin-access')) {confirmAccess(null); return true;}
    if (el.hasAttribute('data-admin-confirm')) {commit(el.dataset.adminConfirm); return true;}
    return false;
  }

  function handleSubmit(form, data) {
    if (form.id === 'admin-farmer-search') {
      if (admin) {
        search = String(data.get('search') || '').slice(0, 100);
        const value = String(data.get('verification') || 'all');
        verification = ['all', 'verified', 'pending'].includes(value) ? value : 'all';
        render();
      }
      return true;
    }
    if (form.id === 'admin-assignment') {confirmAccess(String(data.get('farmer') || '')); return true;}
    return false;
  }

  const pages = {
    'admin-tools': farmersPage,
    'admin-farmers': farmersPage,
    'admin-farmer': farmerPage,
    'admin-assign': assignmentPage,
    'admin-activity': activityPage
  };
  return {reset, applyRole, pages, handleClick, handleSubmit, isAdmin: () => admin};
})();
