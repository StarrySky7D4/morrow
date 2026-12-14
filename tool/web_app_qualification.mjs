import {writeFile,readFile,mkdtemp} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {browserWaitPolicy,waitForBrowser} from './web_browser_wait.mjs';
const waitPolicy=browserWaitPolicy();
const waitDiagnostics=[];
const waitDiagnosticsPath=fileURLToPath(new URL('../build/web-wait-diagnostics.json',import.meta.url));
import {qualifyTheme} from './web_theme_qualification.mjs';

const legacySnapshot=JSON.stringify({version:1,theme:'white',glass:'frosted',background:'ambient',ideas:[{
  id:'legacy-browser-card',title:'Legacy browser content',description:'Preserved source',category:'灵感',
  time:'刚刚',icon:0,color:4287137450,favorite:false,todos:[],completed:[],stage:'待整理',attachments:[],
}]});
function context(call,sessionId) {
  const evaluate=async expression=>{
    const response=await call('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true},sessionId);
    if(response.exceptionDetails)throw Error(response.exceptionDetails.text+': '+(response.exceptionDetails.exception?.description??''));
    return response.result?.value;
  };
  const until=(check,label)=>waitForBrowser(check,label,waitPolicy,{observe:async event=>{
    // Preserve the original deadline crossing and transport/UI state. This is
    // test-fixture metadata only; never copy business frames or file bytes.
    console.log('Browser wait: '+JSON.stringify(event));
    try {
      const state=await evaluate(`(()=>({
        readyState:document.readyState,
        activity:globalThis.__mediaWorkerActivity??null,
        fileInputs:[...document.querySelectorAll('input[type=file]')].map(e=>({accept:e.accept,multiple:e.multiple,files:[...e.files].map(f=>({name:f.name,size:f.size}))})),
        musicImport:[...document.querySelectorAll('flt-semantics')].filter(e=>(e.getAttribute('aria-label')??e.textContent??'').trim()==='Import music').map(e=>({disabled:e.getAttribute('aria-disabled')}))
      }))()`);
      waitDiagnostics.push({...event,state});
      await writeFile(waitDiagnosticsPath,JSON.stringify(waitDiagnostics,null,2));
    } catch(error) {console.warn('Browser wait diagnostic unavailable: '+error.message);}
  }});
  return {evaluate,until};
}
export async function prepareWebApp(call,sessionId,site,variant) {
  const {evaluate,until}=context(call,sessionId);
  if(['fresh','media','theme'].includes(variant))await call('Page.addScriptToEvaluateOnNewDocument',{source:`
    // Observe transport receipts in the isolated test page, without changing
    // the application or acknowledging/retrying any transaction ourselves.
    const NativeWorker=globalThis.Worker;
    globalThis.__mediaWorkerActivity={pending:0,sent:0,last:performance.now()};
    globalThis.__draftFileActivity={imports:[],exports:0,previews:[]};
    globalThis.Worker=class extends NativeWorker {
      constructor(url,options) {
        super(url,options);
        if(new URL(url,location.href).pathname.endsWith('/host-worker.mjs')) {
          this.addEventListener('error',event=>console.warn('Device worker error:',event.message));
          const activity=globalThis.__mediaWorkerActivity;
          const send=this.postMessage.bind(this);
          let holdTheme=false;
          this.postMessage=(message,...args)=>{
            if(['request','theme-package','draft-file'].includes(message?.kind)){activity.pending++;activity.sent++;activity.last=performance.now();}
            if(message?.kind==='draft-file') {
              if(message.blob instanceof Blob)globalThis.__draftFileActivity.imports.push(message.blob.size);
              else globalThis.__draftFileActivity.exports++;
            }
            if(message?.kind==='theme-package'&&globalThis.__holdThemeReceipt)holdTheme=true;
            return send(message,...args);
          };
          this.addEventListener('message',(event)=>{
            const {data}=event;
            if(data?.kind==='reply'&&data.blob instanceof Blob)globalThis.__draftFileActivity.previews.push(data.blob.size);
            if(data?.kind==='exit'&&data.code)console.warn('Device worker failed:',data.message);
            if(data?.kind==='reply'&&holdTheme){event.stopImmediatePropagation();globalThis.__themeReceiptHeld=true;return;}
            if(data?.kind==='reply'){activity.pending--;activity.last=performance.now();}
          });
        }
      }
    };
  `},sessionId);
  // Establish the real HTML origin with app startup blocked until test data
  // is seeded. JSON document viewers differ between browser builds and are
  // unsuitable as fixture documents. Only harness-owned profiles are used.
  await call('Network.setBlockedURLs',{urls:[new URL('flutter_bootstrap.js',site).href+'*']},sessionId);
  const navigation=await call('Page.navigate',{url:site},sessionId);
  if(navigation.errorText)throw Error('Fixture navigation: '+navigation.errorText);
  await until(async()=>{try{return await evaluate(`location.href===${JSON.stringify(site)}&&document.readyState!=='loading'`);}catch{return false;}},'fixture origin');
  if(variant==='legacy')await evaluate(`localStorage.setItem('flutter.daemon.studio.v1',${JSON.stringify(JSON.stringify(legacySnapshot))})`);
  if(variant==='orphan')await evaluate(`(async()=>{const root=await navigator.storage.getDirectory();const d=await root.getDirectoryHandle('morrow-workbench-v1',{create:true});await d.getFileHandle('preserved-fixture',{create:true});})()`);
  await call('Network.setBlockedURLs',{urls:[]},sessionId);
  await call('Emulation.setDeviceMetricsOverride',{width:1280,height:['media','theme'].includes(variant)?2200:900,deviceScaleFactor:1,mobile:false},sessionId);
}
export async function qualifyWebApp(call,sessionId,base,root,variant) {
  const rawCall=call;
  let activeSession=sessionId;
  call=(method,params={},target)=>rawCall(method,params,target===sessionId?activeSession:target);
  const {evaluate,until}=context(call,sessionId);
  const reopenPage=async()=>{
    const site=await evaluate('location.href');
    const {targetInfo}=await rawCall('Target.getTargetInfo',{},activeSession);
    await rawCall('Target.closeTarget',{targetId:targetInfo.targetId});
    const {targetId}=await rawCall('Target.createTarget',{url:'about:blank'});
    const next=await rawCall('Target.attachToTarget',{targetId,flatten:true});
    activeSession=next.sessionId;
    for(const domain of ['Page','Runtime','Log','Network'])await call(`${domain}.enable`,{},sessionId);
    await call('Target.setAutoAttach',{autoAttach:true,waitForDebuggerOnStart:true,flatten:true},sessionId);
    const version=await rawCall('Browser.getVersion');
    await call('Network.setUserAgentOverride',{userAgent:version.userAgent,acceptLanguage:'en-US,en'},sessionId);
    await call('Emulation.setLocaleOverride',{locale:'en_US'},sessionId);
    if(waitPolicy.cpuRate!==1)await call('Emulation.setCPUThrottlingRate',{rate:waitPolicy.cpuRate},sessionId);
    await prepareWebApp(rawCall,activeSession,site,variant);
    await call('Page.navigate',{url:site},sessionId);
  };
  const rect=label=>evaluate(`(()=>{
    const nodes=[...document.querySelectorAll('[aria-label], [role=button], flt-semantics')];
    const e=nodes.find(e=>(e.getAttribute('aria-label')??e.textContent??'').trim().split(/\\r?\\n/).includes(${JSON.stringify(label)})&&e.getBoundingClientRect().width>0);
    if(!e)return null;const r=e.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};
  })()`);
  const enable=async()=>{
    await until(async()=>{
      await evaluate("(document.querySelector('flt-semantics-placeholder')??document.querySelector('flt-glass-pane')?.shadowRoot?.querySelector('flt-semantics-placeholder'))?.click()");
      return await evaluate("document.querySelectorAll('flt-semantics').length>0");
    },'Flutter accessibility');
  };
  const waitLabel=label=>until(async()=>!!await rect(label),label);
  const click=async label=>{
    await waitLabel(label);const r=await rect(label);
    await call('Input.dispatchMouseEvent',{type:'mousePressed',x:r.x,y:r.y,button:'left',clickCount:1},sessionId);
    await call('Input.dispatchMouseEvent',{type:'mouseReleased',x:r.x,y:r.y,button:'left',clickCount:1},sessionId);
  };
  const state=()=>evaluate("import('./workbench/device-identity.mjs').then(m=>m.inspectDeviceLibrary('main'))");
  try {
    await enable();
    if(variant==='theme') {
      await qualifyTheme({call,sessionId,root,evaluate,until,rect,enable,waitLabel,click,reopenPage});
    } else if(variant==='media') {
      await click('Create local workspace');await waitLabel('New idea');
      const selectFile=async(label,file)=>{
        await call('Page.setInterceptFileChooserDialog',{enabled:true},sessionId);
        await click(label);
        await until(()=>evaluate("!!document.querySelector('input[type=file]')"),'media file picker');
        const input=await call('Runtime.evaluate',{expression:"document.querySelector('input[type=file]')"},sessionId);
        await call('DOM.setFileInputFiles',{files:[file],objectId:input.result.objectId},sessionId);
        await call('Page.setInterceptFileChooserDialog',{enabled:false},sessionId);
      };
      const noSaveFailure=async()=>{
        if(await rect('Review save')||await rect('Could not save. Your changes remain in this session.'))throw Error('Imported media broke preferences persistence');
      };
      const idle=async()=>{
        // Wait for actual Worker receipts, including preference confirmation.
        // A fixed sleep can cut a committed operation off before its receipt
        // is acknowledged on slower CI machines, correctly triggering review.
        await until(async()=>{
          await noSaveFailure();
          return await evaluate('(()=>{const a=globalThis.__mediaWorkerActivity;return a.sent>0&&a.pending===0&&performance.now()-a.last>1000;})()');
        },'media preference receipts');
      };
      // Music and appearance are separate tabs. Finish the preceding import
      // before switching and wait for any resulting preference writes.
      const inspector=async tab=>{
        await idle();
        await click(tab);
        await idle();
      };
      const reopen=async()=>{
        await idle();
        await call('Page.reload',{ignoreCache:true},sessionId);await enable();
        await waitLabel('New idea');await noSaveFailure();
        await inspector('Style');
      };
      await inspector('Style');
      await click('Texture');
      await idle();
      await selectFile('Local media',path.join(root,'test/fixtures/texture.png'));
      await waitLabel('texture.png');
      const wav=Buffer.alloc(44+1600);wav.write('RIFF');wav.writeUInt32LE(wav.length-8,4);wav.write('WAVEfmt ',8);wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(1,22);wav.writeUInt32LE(8000,24);wav.writeUInt32LE(16000,28);wav.writeUInt16LE(2,32);wav.writeUInt16LE(16,34);wav.write('data',36);wav.writeUInt32LE(1600,40);
      const audioPath=path.join(root,'build/browser-media-track.wav');await writeFile(audioPath,wav);
      await inspector('Music');
      await selectFile('Import music',audioPath);await waitLabel('browser-media-track');
      await inspector('Style');
      await click('Dark');await reopen();
      await waitLabel('texture.png');
      const selectedTheme=label=>evaluate(`(()=>{const e=[...document.querySelectorAll('[role=button]')].find(e=>(e.getAttribute('aria-label')??e.textContent??'').trim()===${JSON.stringify(label)});return e?.getAttribute('aria-current')==='true'||e?.getAttribute('aria-checked')==='true'||e?.getAttribute('aria-selected')==='true';})()`);
      if(!await selectedTheme('Dark'))throw Error('Theme edit following media import was not restored');
      await inspector('Music');await waitLabel('browser-media-track');
      await inspector('Style');
      const videoBytes=await evaluate(`(async()=>{const c=document.createElement('canvas');c.width=32;c.height=32;const stream=c.captureStream(10);const recorder=new MediaRecorder(stream,{mimeType:'video/webm;codecs=vp8'});const parts=[];recorder.ondataavailable=e=>parts.push(e.data);const done=new Promise(r=>recorder.onstop=r);recorder.start();c.getContext('2d').fillRect(0,0,32,32);await new Promise(r=>setTimeout(r,350));recorder.stop();await done;stream.getTracks().forEach(t=>t.stop());return Array.from(new Uint8Array(await new Blob(parts).arrayBuffer()));})()`);
      const videoPath=path.join(root,'build/browser-background.webm');await writeFile(videoPath,Buffer.from(videoBytes));
      await selectFile('Local media',videoPath);await waitLabel('browser-background.webm');
      await click('White');await reopen();
      await waitLabel('browser-background.webm');
      if(!await selectedTheme('White'))throw Error('Later settings were not saved after video import');
      await inspector('Music');await waitLabel('browser-media-track');
    } else if(variant==='legacy') {
      await waitLabel('Open existing content');
      if(await rect('Create local workspace'))throw Error('Legacy content offered replacement');
      await click('Open existing content');
      await waitLabel('Legacy browser content');
      const raw=await evaluate("localStorage.getItem('flutter.daemon.studio.v1')");
      if(raw!==JSON.stringify(legacySnapshot)||await state()!=='empty')throw Error('Legacy source was changed or new library was created');
    } else if(variant==='orphan') {
      await waitLabel('Try again');
      if(await rect('Create local workspace')||await state()!=='orphaned')throw Error('Orphaned content was hidden by a new library');
      const entries=await evaluate("(async()=>{const d=await(await navigator.storage.getDirectory()).getDirectoryHandle('morrow-workbench-v1');const names=[];for await(const [name]of d.entries())names.push(name);return names;})()");
      if(entries.length!==1||entries[0]!=='preserved-fixture')throw Error('Orphaned storage modified');
    } else {
      await click('Create local workspace');
      await waitLabel('New idea');
      const identity=await evaluate("import('./workbench/device-identity.mjs').then(m=>m.inspectDeviceIdentity('main')).then(v=>v.logId)");
      if(await state()!=='ready')throw Error('Identity not ready after application startup');
      if(process.argv.includes('--offline-edits')) {
        await call('Network.emulateNetworkConditions',{offline:true,latency:0,downloadThroughput:-1,uploadThroughput:-1},sessionId);
        if(await evaluate('navigator.onLine'))throw Error('Offline acceptance did not disconnect the page');
      }
      await click('New idea');
      await waitLabel('Save idea');
      await until(()=>evaluate("['INPUT','TEXTAREA'].includes(document.activeElement?.tagName)"),'editor focus');
      await call('Input.insertText',{text:'Browser application card'},sessionId);
      const attachmentPath=path.join(root,'build/browser-local-attachment.txt');
      await writeFile(attachmentPath,'Device-only original attachment\n本地原件😀\n');
      await call('Page.setInterceptFileChooserDialog',{enabled:true},sessionId);
      await click('Import file');
      await until(()=>evaluate("!!document.querySelector('input[type=file]')"),'browser file picker');
      const input=await call('Runtime.evaluate',{expression:"document.querySelector('input[type=file]')"},sessionId);
      await call('DOM.setFileInputFiles',{files:[attachmentPath],objectId:input.result.objectId},sessionId);
      await call('Page.setInterceptFileChooserDialog',{enabled:false},sessionId);
      await waitLabel('browser-local-attachment.txt');
      // A local preview alone cannot prove that the draft journal retained
      // the selected bytes. Require the confirmed export before card save.
      const draft=await evaluate('globalThis.__draftFileActivity');
      const selectedSize=(await readFile(attachmentPath)).length;
      if(draft?.imports?.length!==1||draft.imports[0]!==selectedSize||draft.exports!==1||
         draft.previews?.length!==1||draft.previews[0]!==selectedSize) {
        throw Error('Expected one draft import and one host preview of the original attachment');
      }
      // Commit the text field's focus/selection update before submitting. The
      // editor intentionally keeps a successor draft if selection changes
      // while a save is in flight, so typing and submitting in one frame is
      // not the ordinary settled-input scenario this startup check covers.
      await call('Input.dispatchKeyEvent',{type:'keyDown',key:'Tab',code:'Tab',windowsVirtualKeyCode:9},sessionId);
      await call('Input.dispatchKeyEvent',{type:'keyUp',key:'Tab',code:'Tab',windowsVirtualKeyCode:9},sessionId);
      await evaluate('new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))');
      await click('Save idea');
      await waitLabel('Browser application card');
      if(await rect('Review save')||await rect('Retry query'))throw Error('Committed card left a preferences or query failure');
      if(await evaluate("localStorage.getItem('flutter.daemon.studio.v1')")!==null)throw Error('Application wrote new content to old storage');
      if(process.argv.includes('--offline-edits'))await call('Network.emulateNetworkConditions',{offline:false,latency:0,downloadThroughput:-1,uploadThroughput:-1},sessionId);
      await call('Page.reload',{ignoreCache:true},sessionId);
      await enable();
      await waitLabel('Browser application card');
      if(await rect('Review save')||await rect('Retry query'))throw Error('Reopened workspace has a preferences or query failure');
      await until(()=>evaluate("[...document.querySelectorAll('flt-semantics')].some(e=>(e.getAttribute('aria-label')??e.textContent??'').includes('browser-local-attachment.txt'))"),'reopened attachment in actual card');
      const downloadDirectory=await mkdtemp(path.join(root,'build/browser-attachment-download-'));
      await call('Browser.setDownloadBehavior',{behavior:'allow',downloadPath:downloadDirectory});
      await click('Browser application card');
      await click('Save attachment as');
      await until(async()=>{
        try {return (await readFile(path.join(downloadDirectory,'browser-local-attachment.txt'))).equals(await readFile(attachmentPath));}
        catch(error) {if(error.code==='ENOENT')return false;throw error;}
      },'downloaded original attachment bytes');
      await call('Input.dispatchKeyEvent',{type:'keyDown',key:'Escape',code:'Escape',windowsVirtualKeyCode:27},sessionId);
      await call('Input.dispatchKeyEvent',{type:'keyUp',key:'Escape',code:'Escape',windowsVirtualKeyCode:27},sessionId);
      const reopened=await evaluate("import('./workbench/device-identity.mjs').then(m=>m.inspectDeviceIdentity('main')).then(v=>v.logId)");
      if(reopened!==identity)throw Error('Page reload changed identity');
      // If a legacy snapshot later coexists, both stores must remain reachable.
      await evaluate(`localStorage.setItem('flutter.daemon.studio.v1',${JSON.stringify(JSON.stringify(legacySnapshot))})`);
      await call('Page.reload',{ignoreCache:true},sessionId);await enable();
      await waitLabel('Reopen workspace');await waitLabel('Open existing content');
      if(await rect('Create local workspace'))throw Error('Coexisting stores offered replacement');
      await click('Open existing content');await waitLabel('Legacy browser content');
      await call('Page.reload',{ignoreCache:true},sessionId);await enable();
      await click('Reopen workspace');await waitLabel('Browser application card');
      if(await evaluate("localStorage.getItem('flutter.daemon.studio.v1')")!==JSON.stringify(legacySnapshot))throw Error('Opening the new workspace replaced legacy content');
    }
    const screenshot=await call('Page.captureScreenshot',{format:'png'},sessionId);
    await writeFile(path.join(root,`build/web-bootstrap-${variant}.png`),Buffer.from(screenshot.data,'base64'));
    return `PASS: formal Web application ${variant}${process.argv.includes('--offline-edits')?' (offline editing)':''}: ${variant==='theme'?'original theme file inspection, rejected files, interrupted import recovery, light/dark rendering, persistent enable/disable and uninstall':variant==='media'?'real PNG/WAV/WebM file imports, later theme edits and full page reload preserve media and settings':variant==='fresh'?'UI file selection/save, OPFS attachment persistence, full page reload, exact original file download and explicit access to coexisting old/new content':variant==='legacy'?'existing content remains accessible and unchanged':'missing identity preserves orphaned data and prevents creation'}`;
  } catch(error) {
    console.error('Application acceptance failed:',error.stack??error);
    try {
      const screenshot=await call('Page.captureScreenshot',{format:'png'},sessionId);
      await writeFile(path.join(root,`build/web-bootstrap-${variant}-failure.png`),Buffer.from(screenshot.data,'base64'));
      await writeFile(path.join(root,`build/web-bootstrap-${variant}-failure.html`),await evaluate('document.body.outerHTML'));
    } catch(diagnosticError) { console.error('Failure capture unavailable:',diagnosticError.message); }
    throw error;
  }
}
