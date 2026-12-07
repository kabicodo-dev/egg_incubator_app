'use strict';
// Local-only proof of the real-account configuration overlay. Fake values only;
// no real key, no hosted request, no tracked-file change.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {spawn,spawnSync}=require('node:child_process');
const fs=require('node:fs');
const path=require('node:path');

const SOURCE=__dirname;
const SERVER=path.join(SOURCE,'serve-admin-preview.py');
const GENERATOR=path.join(SOURCE,'generate-public-config.py');
const TRACKED=path.join(SOURCE,'public-config.js');
const PYTHON=process.env.SMARTHATCH_PYTHON||'python';
// The project ref is a public identifier already pinned in main-account-page.js
// and now also by the preview server. Only the key below is fake.
const PROJECT_REF='suopuhgtwyqkpupzvdng';
const FAKE={project:PROJECT_REF,
  url:'https://'+PROJECT_REF+'.supabase.co',
  key:'sb_publishable_local-test-key'};
const CLOSED_CSP=/connect-src 'none'/;

const probe=spawnSync(PYTHON,['-c','import tempfile;print(tempfile.gettempdir())'],
  {encoding:'utf8'});
const HAS_PYTHON=probe.status===0;
const TMP_ROOT=HAS_PYTHON?probe.stdout.trim():'';
const skip=HAS_PYTHON?false:'python interpreter not available';
const clean=dir=>fs.rmSync(dir,{recursive:true,force:true});

function startServer(extraEnv={}){
  return new Promise((resolve,reject)=>{
    const child=spawn(PYTHON,['-B',SERVER],{stdio:['ignore','pipe','pipe'],
      env:{...process.env,SMARTHATCH_PREVIEW_PORT:'0',
        SMARTHATCH_PUBLIC_CONFIG:'',...extraEnv}});
    let out='',err='',settled=false;
    const timer=setTimeout(()=>{
      settled=true;child.kill();
      reject(new Error('preview did not start\n'+out+err));
    },20000);
    child.stdout.on('data',chunk=>{
      out+=chunk;
      const match=out.match(/landing: http:\/\/127\.0\.0\.1:(\d+)/);
      if(match&&!settled){
        settled=true;clearTimeout(timer);
        resolve({child,base:'http://127.0.0.1:'+match[1],
          output:()=>out,
          stop(){child.kill();}});
      }
    });
    child.stderr.on('data',chunk=>{err+=chunk;});
    child.on('exit',code=>{
      if(!settled){settled=true;clearTimeout(timer);
        reject(new Error('preview exited with '+code+'\n'+out+err));}
    });
  });
}

function refuse(extraEnv){
  return spawnSync(PYTHON,['-B',SERVER],{encoding:'utf8',timeout:20000,
    env:{...process.env,...extraEnv}});
}

test('without an overlay the served config is byte-identical to the tracked null file',
  {skip},async()=>{
  const tracked=fs.readFileSync(TRACKED);
  const server=await startServer();
  try{
    assert.equal(server.base.includes(':0'),false);
    const response=await fetch(server.base+'/public-config.js');
    assert.equal(response.status,200);
    assert.deepEqual(Buffer.from(await response.arrayBuffer()),tracked);
    assert.match(tracked.toString(),/const REAL_ACCOUNT_CONFIG=null;/);
    assert.match(server.output(),/null real config, no hosted connections\./);
    const page=await fetch(server.base+'/');
    assert.equal(page.status,200);
    const forbidden=await fetch(server.base+'/generate-public-config.py');
    assert.equal(forbidden.status,404);
  }finally{server.stop();}
});

test('with an external config file the served bytes are the generated config',
  {skip},async()=>{
  const dir=fs.mkdtempSync(path.join(TMP_ROOT,'smarthatch-overlay-config-'));
  const output=path.join(dir,'public-config.js');
  try{
    const trackedBefore=fs.readFileSync(TRACKED);
    const generate=spawnSync(PYTHON,['-B',GENERATOR,'--url',FAKE.url,
      '--public-key',FAKE.key,'--expected-project',FAKE.project,
      '--output',output],{encoding:'utf8',timeout:20000});
    assert.equal(generate.status,0,generate.stderr);
    assert.match(generate.stdout,/not activated/);
    const generated=fs.readFileSync(output);
    assert.match(generated.toString(),/REAL_ACCOUNT_CONFIG=Object\.freeze/);
    const server=await startServer({SMARTHATCH_PUBLIC_CONFIG:output});
    try{
      const response=await fetch(server.base+'/public-config.js');
      assert.equal(response.status,200);
      assert.deepEqual(Buffer.from(await response.arrayBuffer()),generated);
      assert.match(server.output(),/external config overlay active/);
      // The allowlist itself is unchanged: repo sources still serve, helpers still 404.
      assert.equal((await fetch(server.base+'/main-account-page.js')).status,200);
      assert.equal((await fetch(server.base+'/generate-public-config.py')).status,404);
    }finally{server.stop();}
    // The tracked file is never written by generation, serving or overlay use.
    assert.deepEqual(fs.readFileSync(TRACKED),trackedBefore);
    assert.match(trackedBefore.toString(),/const REAL_ACCOUNT_CONFIG=null;/);
    assert.doesNotMatch(trackedBefore.toString(),/https:\/\/|sb_publishable_|eyJ/);
  }finally{clean(dir);}
});

test('tracked public-config.js still contains no URL or key',()=>{
  const tracked=fs.readFileSync(TRACKED,'utf8');
  assert.match(tracked,/const REAL_ACCOUNT_CONFIG=null;/);
  assert.doesNotMatch(tracked,/https:\/\/|sb_publishable_|eyJ/);
});

test('the overlay never serves a file from outside the allowed roots',{skip},()=>{
  // A generated config placed outside every allowed root must be refused.
  const outsideDir=fs.mkdtempSync(path.join(path.dirname(TMP_ROOT),
    'smarthatch-overlay-outside-'));
  try{
    const outside=path.join(outsideDir,'public-config.js');
    fs.writeFileSync(outside,"const REAL_ACCOUNT_CONFIG=null;\n");
    const outsideRun=refuse({SMARTHATCH_PUBLIC_CONFIG:outside});
    assert.notEqual(outsideRun.status,0);
    assert.match(outsideRun.stderr,/allowed overlay root/);
    assert.doesNotMatch(outsideRun.stdout,/landing:/);
    // Repository files are never an overlay, even though this worktree sits
    // under the system temporary root.
    const repoRun=refuse({SMARTHATCH_PUBLIC_CONFIG:TRACKED});
    assert.notEqual(repoRun.status,0);
    assert.match(repoRun.stderr,/must not be inside the repository/);
    assert.doesNotMatch(repoRun.stdout,/landing:/);
    // A non-config file inside an allowed root is refused as well.
    const dir=fs.mkdtempSync(path.join(TMP_ROOT,'smarthatch-overlay-notconfig-'));
    try{
      const notConfig=path.join(dir,'notes.txt');
      fs.writeFileSync(notConfig,'no configuration here');
      const notConfigRun=refuse({SMARTHATCH_PUBLIC_CONFIG:notConfig});
      assert.notEqual(notConfigRun.status,0);
      assert.match(notConfigRun.stderr,/not a generated public config/);
      assert.doesNotMatch(notConfigRun.stdout,/landing:/);
    }finally{clean(dir);}
  }finally{clean(outsideDir);}
});

test("without an overlay the served page keeps connect-src 'none'",{skip},async()=>{
  const server=await startServer();
  try{
    const page=await fetch(server.base+'/');
    assert.equal(page.status,200);
    assert.match(await page.text(),CLOSED_CSP);
    assert.match(server.output(),/connect-src 'none'/);
  }finally{server.stop();}
});

test('an activated overlay serves only the pinned project origin',{skip},async()=>{
  const dir=fs.mkdtempSync(path.join(TMP_ROOT,'smarthatch-overlay-csp-'));
  try{
    const output=path.join(dir,'public-config.js');
    const generate=spawnSync(PYTHON,['-B',GENERATOR,'--url',FAKE.url,
      '--public-key',FAKE.key,'--expected-project',FAKE.project,
      '--output',output],{encoding:'utf8',timeout:20000});
    assert.equal(generate.status,0,generate.stderr);
    const server=await startServer({SMARTHATCH_PUBLIC_CONFIG:output});
    try{
      const html=await (await fetch(server.base+'/')).text();
      assert.doesNotMatch(html,CLOSED_CSP);
      assert.match(html,/connect-src https:\/\/suopuhgtwyqkpupzvdng\.supabase\.co/);
      // Only connect-src moved; every other directive stays as strict as before.
      assert.match(html,/script-src 'self'/);
      assert.match(html,/form-action 'none'/);
      assert.match(html,/default-src 'self'/);
      assert.match(server.output(),
        /Served CSP allows only https:\/\/suopuhgtwyqkpupzvdng\.supabase\.co\./);
      // The tracked page on disk still ships the closed policy.
      assert.match(fs.readFileSync(path.join(SOURCE,'index.html'),'utf8'),CLOSED_CSP);
      assert.match(fs.readFileSync(path.join(SOURCE,'preview.html'),'utf8'),CLOSED_CSP);
    }finally{server.stop();}
  }finally{clean(dir);}
});

test('an overlay for any other project origin is refused at startup',{skip},()=>{
  const dir=fs.mkdtempSync(path.join(TMP_ROOT,'smarthatch-overlay-foreign-'));
  try{
    const output=path.join(dir,'public-config.js');
    const foreign='zzzzzzzzzzzzzzzzzzzz';
    const generate=spawnSync(PYTHON,['-B',GENERATOR,'--url',
      'https://'+foreign+'.supabase.co','--public-key',FAKE.key,
      '--expected-project',foreign,'--output',output],
      {encoding:'utf8',timeout:20000});
    assert.equal(generate.status,0,generate.stderr);
    const run=refuse({SMARTHATCH_PUBLIC_CONFIG:output});
    assert.notEqual(run.status,0);
    assert.match(run.stderr,/expected project ref/);
    assert.doesNotMatch(run.stdout,/landing:/);
  }finally{clean(dir);}
});
