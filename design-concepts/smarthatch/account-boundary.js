'use strict';
// Preparation only: no SDK, credentials, session restoration or data migration.
// "local" means the existing virtual/offline browser workspace, not real Auth.
const AccountBoundary=(()=>{
  const blocked=()=>{
    const failure=new Error('Real accounts and cloud sync are not available in this build. Local accounts cannot authorize cloud access.');
    failure.code='REAL_ACCOUNT_NOT_READY';
    throw failure;
  };
  function create(mode){
    if(mode!=='local'&&mode!=='real')throw Error('Unsupported account mode.');
    return Object.freeze({
      mode,
      cloudReady:false,
      requireLocal(){
        if(mode!=='local')blocked();
      },
      // Deny even when handed a local admin role, email, record or saved session.
      signUp:blocked,
      signIn:blocked,
      restoreSession:blocked,
      sync:blocked,
      authorizeAdmin:blocked
    });
  }
  return Object.freeze({create});
})();
// Source-selected only. Never infer a real mode from a URL or browser storage.
const WebsiteAccounts=AccountBoundary.create('local');
