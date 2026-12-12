'use strict';
const assert=require('node:assert/strict'),{test}=require('node:test');
const{harness,plain,deferred,settle,source}=require('./index-appearance-test-harness.cjs');
function raw(patch={}) {const h=harness();return JSON.stringify(Object.assign(new h.actual.AppearanceSnapshot(),patch));}
function preview(h,patch){Object.assign(h.page,patch);h.page.persistAppearance();}
const buttons=h=>h.render().filter(n=>n.type==='Button').map(n=>n.attributes.id?.[0]);

test('appearance captions use the live language, color preview and all four backgrounds without changing preferences', () => {
  const h = harness(), page = h.page;
  let preview = '';
  page.compassPreviewFor = target => target === 'theme' ? preview : '';
  const languages = ['en', 'ja', 'ko', 'de', 'fr', 'es', 'pt', 'ru'];
  for (const locale of languages) {
    page.locale = locale;
    page.themeColor = '';
    assert.notEqual(page.themeColorCaption(), '默认主题色 · 全局控件');
    page.themeColor = '#ab34fe';
    assert.match(page.themeColorCaption(), /#AB34FE/);
    assert.doesNotMatch(page.themeColorCaption(), /全局控件|\{color\}/);
    preview = '#cc00aa';
    assert.match(page.themeColorCaption(), /#CC00AA/);
    preview = '';
    const captions = new Set();
    for (const mode of ['默认', '纯色', '纹理', '透明']) {
      page.canvasBackground = mode;
      const value = page.canvasCaption();
      page.locale = 'zh';
      assert.notEqual(value, page.canvasCaption(), locale + mode);
      page.locale = locale;
      captions.add(value);
    }
    assert.equal(captions.size, 4);
    for (const key of ['圆角', '保留原色', '黑白灰', '深黑', '亮白', '重新读取并核对', '保存当前外观']) {
      assert.notEqual(page.t(key), key, locale + key);
    }
  }
  page.locale = 'zh';
  assert.equal(page.themeColorCaption(), '#AB34FE · 全局控件');
  assert.equal(h.counts().puts, 0);
});

test('translated appearance status reflects the actual persistence outcome and keeps recovery controls', () => {
  const h = harness();
  for (const state of ['not-loaded', 'loading', 'read-failed', 'write-unknown', 'saving', 'preview', 'confirmed', 'invalid']) {
    const view = {state: ['saving','preview','confirmed','invalid'].includes(state) ? 'ready' : state,
      busy: state === 'saving', dirty: state === 'preview'};
    h.page.appearanceView = view;
    h.page.appearanceInputError = state === 'invalid' ? 'invalid' : '';
    const source = h.page.appearanceStatus = state === 'invalid' ? '当前外观输入尚未通过校验，未保存。' :
      h.actual.appearancePreferenceStatus(view);
    for (const locale of ['zh','en','ja','ko','de','fr','es','pt','ru']) {
      h.page.locale = locale;
      const rendered = h.render().find(n => n.type === 'Text');
      assert.equal(rendered.args[0], h.page.t(source));
      assert.equal(rendered.args[0] === source, locale === 'zh', state + locale);
      assert.equal(rendered.args[0].startsWith('✓'), state === 'confirmed');
      assert.equal(h.page.appearanceStatus, source);
      assert.deepEqual(buttons(h), ['read-failed','write-unknown'].includes(state) ? ['appearance-recover'] :
        ['preview','invalid'].includes(state) ? ['appearance-save-preview'] : []);
    }
  }
});

test('startup reads the active library plugin before enabling writes, preserving access on failure', async () => {
  for (const outcome of [true, false, 'unavailable']) {
    const calls = [];
    const h = harness({ libraryScope: 'library-a1b2c3', async readBuiltinState(scope, admit) {
      calls.push([scope, admit()]);
      if (outcome === 'unavailable') throw new Error('PluginLibraryDirectoryType');
      return { writable: outcome };
    } });
    await h.boot();
    assert.deepEqual(calls, [['library-a1b2c3', true]]);
    assert.equal(h.page.ready, true);
    assert.equal(h.page.builtinWritable, outcome === true);
  }
});

test('actual daily tips save waits for readback and preserves renamed or reordered completion keys', async () => {
  const gate = deferred();
  const key = '给自己倒一杯水';
  const h = harness({ raw: raw({ daily: [key, 'unrelated-key'] }),
    async flush(_n, backend) { await gate.promise; backend.disk = backend.cache; } });
  await h.boot();
  h.page.settingsOpen = true; h.page.settingsPage = '材质 / 此刻的小事'; h.page.materialDraft.id = 'daily';
  h.page.settingsRoutes.pushPath({ name: '组件与卡片' });
  h.page.settingsRoutes.pushPath({ name: h.page.settingsPage });
  h.page.loadTipDraft(h.page.tipTexts);
  h.page.editTipText(key, 'unfocused widget echo', h.page.tipEpoch);
  assert.equal(h.page.tipDraft[0].text, key);
  assert.equal(h.page.tipChanged, false);
  h.page.tipFocused = key;
  h.page.editTipText(key, '喝一杯水', h.page.tipEpoch);
  h.page.moveTip(key, 1, h.page.tipEpoch);
  h.page.tipFocused = 'caption';
  h.page.editTipText('caption', '今天留一点余地', h.page.tipEpoch);
  const save = h.page.saveTipSettings([]);
  await settle();
  assert.equal(h.page.materialSaving, true);
  assert.equal(h.page.tipTexts.daily.length, 0);
  assert.equal(h.page.settingsPage, '材质 / 此刻的小事');
  assert.equal(h.counts().puts, 1);
  gate.resolve(); await save;
  assert.deepEqual(JSON.parse(h.backend.disk).daily, [key, 'unrelated-key']);
  assert.deepEqual(JSON.parse(h.backend.disk).materials, []);
  assert.equal(h.page.tipTexts.daily[1].id, key);
  assert.equal(h.page.tipTexts.daily[1].text, '喝一杯水');
  assert.equal(h.page.tipTexts.caption, '今天留一点余地');
  assert.equal(h.page.settingsPage, '组件与卡片');
});

test('actual tip save failure leaves text in the editor and the original tips visible', async () => {
  const h = harness({ raw: raw(), async flush() { throw new Error('no flush confirmation'); } });
  await h.boot();
  h.page.settingsOpen = true; h.page.settingsPage = '材质 / 底部提示与歌词'; h.page.materialDraft.id = 'footer';
  h.page.loadTipDraft(h.page.tipTexts);
  h.page.tipFocused = 'tip-0';
  h.page.editTipText('tip-0', '保留草稿', h.page.tipEpoch);
  await h.page.saveTipSettings([]);
  assert.equal(h.page.appearanceView.state, 'write-unknown');
  assert.equal(h.page.tipTexts.footer.length, 0);
  assert.equal(h.page.tipDraft[0].text, '保留草稿');
  assert.equal(h.page.settingsPage, '材质 / 底部提示与歌词');
  assert.match(h.page.tipSaveError, /保存未确认/);
  await h.page.saveTipSettings([]);
  assert.equal(h.counts().puts, 1);
});

test('real aboutToAppear restores complete preferences through actual namespace/has/get',async()=>{
  const h=harness({raw:raw({theme:'深色',opacity:34,radius:8,locale:'ja',font:'Stored family',visualStyle:'paper'})});await h.boot();
  assert.deepEqual(h.events.filter(event => event.kind === 'keyboard-avoid-mode'), [{ kind: 'keyboard-avoid-mode', mode: 3 }]);
  assert.equal(h.page.appearanceView.state,'ready');assert.equal(h.page.theme,'深色');assert.equal(h.page.dark,true);assert.equal(h.page.glassOpacity,34);
  assert.equal(h.page.radius,8);assert.equal(h.page.locale,'ja');assert.equal(h.page.fontFamily,'Stored family');assert.equal(h.page.visualStyle,'paper');
  assert.deepEqual(h.counts(),{opens:1,has:1,gets:1,puts:0,flushes:0});assert.equal(h.events.find(x=>x.kind==='open').name,'studio-appearance');h.assertFrozen();
});
test('actual missing key defaults are positively observed and never call get or put',async()=>{
  const h=harness();await h.boot();assert.equal(h.page.appearanceView.state,'ready');assert.equal(h.page.glassOpacity,76);
  assert.deepEqual(h.counts(),{opens:1,has:1,gets:0,puts:0,flushes:0});assert.deepEqual(buttons(h),[]);
});
test('an imported appearance seeds a private library and a later local edit wins after reopening', async () => {
  const libraryScope = 'library-Ab12cD';
  const namespace = 'studio-appearance-' + libraryScope;
  const profile = { version: 1, locale: 'ja', font: 'Imported family',
    appearance: JSON.parse(raw({ theme: '自定义', lightness: 34, radius: 23,
      visualStyle: 'clay', styleDepth: 0, sidebarExpanded: false })) };
  const options = { libraryScope, namespace, readWindowsAppearance: () => profile };
  const initial = harness(options);
  await initial.boot();
  assert.equal(initial.page.ready, true, initial.page.message);
  for (const kind of ['sibling-codex', 'sibling-changes']) {
    assert.equal(initial.events.find(event => event.kind === kind)?.scope, libraryScope);
  }
  assert.equal(initial.page.appearanceView.state, 'ready');
  assert.equal(initial.page.visualStyle, 'clay');
  assert.equal(initial.page.styleDepth, 0);
  assert.equal(initial.page.sidebarExpanded, false);
  assert.equal(initial.page.locale, 'ja');
  assert.equal(initial.page.fontFamily, 'Imported family');
  assert.equal(initial.counts().puts, 0);
  assert.equal(initial.events.find(event => event.kind === 'open').name, namespace);
  preview(initial, { radius: 28 });
  await settle();
  const reopened = harness({ ...options, raw: initial.backend.disk });
  await reopened.boot();
  assert.equal(reopened.page.radius, 28);
  assert.equal(reopened.page.visualStyle, 'clay');
  const olderLibrary = harness({ libraryScope });
  await olderLibrary.boot();
  assert.equal(olderLibrary.events.find(event => event.kind === 'open').name, 'studio-appearance');
});

test('a missing Windows profile reply cannot fall through to global writes and can be retried', async () => {
  const libraryScope = 'library-St8bR2';
  let fail = true;
  const h = harness({ libraryScope, namespace: 'studio-appearance-' + libraryScope, readWindowsAppearance() {
    if (fail) { throw new Error('transport closed'); }
    return { version: 1, locale: 'en', font: null, appearance: null };
  }});
  await h.boot();
  assert.equal(h.page.ready, true);
  assert.equal(h.page.appearanceView.state, 'read-failed');
  preview(h, { radius: 19 });
  await settle();
  assert.equal(h.counts().puts, 0);
  fail = false;
  await h.page.recoverAppearance();
  assert.equal(h.page.appearanceView.state, 'ready');
  assert.equal(h.page.locale, 'en');
  assert.equal(h.page.radius, 20);
});

test('restored library appearance comes from the backup, then yields to newer confirmed local settings', async () => {
  const libraryScope = 'library-Bak123';
  const namespace = 'studio-appearance-' + libraryScope;
  const backedUp = raw({ visualStyle: 'clay', styleDepth: 1.42, locale: 'fr' });
  const h = harness({ libraryScope, namespace, appearanceSnapshot: { raw: backedUp, scoped: true } });
  await h.boot();
  assert.equal(h.page.visualStyle, 'clay');
  assert.equal(h.page.styleDepth, 1.42);
  assert.equal(h.page.locale, 'fr');
  assert.equal(h.counts().puts, 0);
  assert.deepEqual(plain(await h.page.appearanceForBackup()), { scope: libraryScope, raw: backedUp });
  preview(h, { styleDepth: 1 });
  await settle();
  const reopened = harness({ libraryScope, namespace, raw: h.backend.disk, appearanceSnapshot: { raw: backedUp, scoped: true } });
  await reopened.boot();
  assert.equal(reopened.page.styleDepth, 1);
});

test('backup takes the acknowledged appearance bytes even when its replacement is unknown', async () => {
  const previous = raw({ opacity: 67 }).replace(/}$/, ',"future":{"decimal":1e-3}}');
  const h = harness({ raw: previous, flush() { throw new Error('lost acknowledgement'); } });
  await h.boot();
  preview(h, { glassOpacity: 72 });
  const result = await h.page.appearanceForBackup();
  assert.equal(h.page.appearanceView.state, 'write-unknown');
  assert.deepEqual(plain(result), { scope: '', raw: previous });
  assert.equal(JSON.parse(h.backend.cache).opacity, 72);
});

test('workbench follows the device language until a manual choice and restores the choice on restart', async () => {
  const h = harness({ systemLanguage: 'ja-JP' });
  await h.boot();
  assert.equal(h.page.languageChoice(), 'system');
  assert.equal(h.page.locale, 'ja');
  assert.equal(h.page.languageName('system'), 'システムに合わせる');
  assert.equal(h.page.t('草稿'), '下書き');
  h.page.systemLanguage = 'de-DE';
  h.page.systemLanguageChanged();
  assert.equal(h.page.t('草稿'), 'Entwürfe');
  assert.equal(h.counts().puts, 0);

  h.page.selectLanguage(h.actual.uiLanguageChoices.indexOf('fr'));
  await settle();
  const saved = JSON.parse(h.backend.disk);
  assert.equal(saved.locale, 'fr');
  assert.equal(saved.followSystemLanguage, false);
  h.page.systemLanguage = 'pt-BR';
  h.page.systemLanguageChanged();
  assert.equal(h.page.t('草稿'), 'Brouillons');

  const restored = harness({ raw: h.backend.disk, systemLanguage: 'ko-KR' });
  await restored.boot();
  assert.equal(restored.page.locale, 'fr');
  restored.page.selectLanguage(0);
  await settle();
  assert.equal(restored.page.t('草稿'), '초안');
  assert.equal(JSON.parse(restored.backend.disk).followSystemLanguage, true);
  restored.page.systemLanguage = 'ar-EG';
  restored.page.systemLanguageChanged();
  assert.equal(restored.page.t('草稿'), 'Drafts');
  assert.equal(restored.counts().puts, 1);
});
test('actual existing empty or nonstring records block ordinary UI writes',async()=>{
  for(const value of ['',true,7,[],{}]){const h=harness({raw:value});await h.boot();preview(h,{glassOpacity:32});await settle();
    assert.equal(h.page.appearanceView.state,'read-failed');assert.equal(h.backend.cache,value);assert.equal(h.counts().puts,0);
    assert.match(h.page.appearanceStatus,/原数据仍保留/);assert.deepEqual(buttons(h),['appearance-recover']);}
});
test('actual preference open failure is retained and has no write path',async()=>{
  const h=harness({open(){throw new Error('namespace unavailable');}});await h.boot();preview(h,{glassOpacity:31});await settle();
  assert.equal(h.page.appearanceView.state,'read-failed');assert.deepEqual(h.counts(),{opens:1,has:0,gets:0,puts:0,flushes:0});
  assert.match(h.page.appearanceStatus,/不会覆盖/);
});
test('actual has/get failures cannot become missing defaults',async()=>{
  for(const phase of ['has','get']){const options={raw:raw({opacity:46})};options[phase]=()=>{throw new Error('read service fault');};
    const h=harness(options);await h.boot();preview(h,{glassOpacity:31});await settle();assert.equal(h.page.appearanceView.state,'read-failed');
    assert.equal(h.counts().puts,0);assert.equal(JSON.parse(h.backend.disk).opacity,46);}
});
test('malformed and incomplete originals remain unchanged after UI controls change',async()=>{
  for(const original of ['{','{}',raw({opacity:'bad'})]){const h=harness({raw:original});await h.boot();preview(h,{theme:'深色',glassOpacity:30});await settle();
    assert.equal(h.page.appearanceView.state,'read-failed');assert.equal(h.backend.disk,original);assert.equal(h.counts().puts,0);}
});
test('actual full UI snapshot captures every preference field without shared arrays',async()=>{
  const h=harness();await h.boot();const m=Object.assign(new h.actual.MaterialChoice(),{id:'music',enabled:true,depth:1.5});
  preview(h,{theme:'自定义',mode:'超透',glassOpacity:27,radius:9,themeColor:'#234567',toneGray:37,lightness:35,
    canvasBackground:'透明',solid:'#456789',solidTint:3,canvasLiquid:true,canvasBlur:11,canvasOpacity:53,canvasColor:'#345678',
    legacyFontFamily:'Local family',fontFamily:'MorrowFont_'+'a'.repeat(64),locale:'ru',followSystemLanguage:false,
    daily:['one'],materials:[m],visualStyle:'clay',styleDepth:1.6,codexFace:true});
  h.page.daily.push('not captured');h.page.materials[0].opacity=12;await settle();const saved=JSON.parse(h.backend.disk);
  assert.deepEqual(saved,{theme:'自定义',mode:'超透',opacity:27,radius:9,accent:'#234567',grayscale:37,lightness:35,background:'透明',solid:'#456789',solidTint:3,
    canvasLiquid:true,canvasBlur:11,canvasOpacity:53,canvasColor:'#345678',texture:null,mediaPlaying:true,font:'Local family',locale:'ru',daily:['one'],materials:[{id:'music',enabled:true,mode:'跟随主题',blur:22,
      opacity:76,radius:20,inheritRadius:true,color:'',follow:'',depth:1.5}],tipTexts:{corner:[],footer:[],daily:[],caption:''},visualStyle:'clay',styleDepth:1.6,
      sidebarExpanded:true,appearanceExpanded:true,followSystemLanguage:false,codexFace:true});assert.equal(h.page.dark,true);
});
test('solid preset survives reopening and a newer preset invalidates the color picker', async () => {
  const h = harness();
  await h.boot();
  preview(h, { canvasBackground: '纯色', solid: '', solidTint: 2 });
  await h.page.appearanceOperation;
  const reopened = harness({ raw: h.backend.disk });
  await reopened.boot();
  assert.equal(reopened.page.solidTint, 2);
  assert.equal(reopened.page.solid, '');
  reopened.page.colorCompass = { target: 'solid' };
  let revoked = 0;
  reopened.page.revokeColorCompass = () => { revoked++; };
  reopened.page.applyAppearance(Object.assign(reopened.page.appearanceUiValue(), { solidTint: 3 }));
  assert.equal(revoked, 1);
  assert.equal(reopened.page.solidTint, 3);
});
test('workbench panel controls save both viable states and compact settings uses the existing route', async () => {
  const h = harness();
  await h.boot();
  h.page.viewportWidth = 1107;
  h.page.toggleSidebar();
  h.page.toggleAppearancePanel();
  await h.page.appearanceOperation;
  const saved = JSON.parse(h.backend.disk);
  assert.equal(saved.sidebarExpanded, false);
  assert.equal(saved.appearanceExpanded, false);
  const reopened = harness({ raw: h.backend.disk });
  await reopened.boot();
  assert.equal(reopened.page.sidebarExpanded, false);
  assert.equal(reopened.page.showAppearance, false);
  reopened.page.viewportWidth = 744;
  reopened.page.toggleAppearancePanel();
  assert.equal(reopened.page.settingsPage, '设置');
  assert.equal(reopened.page.settingsOpen, true);
  assert.equal(reopened.page.showAppearance, false);
  assert.equal(reopened.counts().puts, 0);
  assert.equal(reopened.page.animateWorkspacePanels(), false);
});
test('normal actual UI save reuses one Preferences instance and confirms flush/readback',async()=>{
  const h=harness();await h.boot();preview(h,{glassOpacity:26});await settle();assert.equal(h.page.appearanceView.current.opacity,26);
  assert.equal(h.counts().opens,1);assert.equal(h.counts().puts,1);assert.equal(h.counts().flushes,1);assert.equal(h.page.appearanceView.dirty,false);
  assert.match(h.page.appearanceStatus,/已在本机确认/);assert.deepEqual(buttons(h),[]);
});
const imageTexture = { name: 'example.png', kind: 'image', asset: 'b'.repeat(64), byteLength: 512 };

test('texture selection appears on the actual canvas only after confirmed preference save', async () => {
  const gate = deferred();
  const h = harness({ raw: raw({ background: '纹理' }),
    async pickTexture(_context, returned, owns) { assert.equal(await returned(), true); assert.equal(owns(), true); return imageTexture; },
    async flush(_n, backend) { await gate.promise; backend.disk = backend.cache; } });
  await h.boot(); h.page.settingsOpen = true;
  await h.page.importTexture(); await settle();
  assert.equal(h.page.appearanceView.current.texture, null); assert.equal(h.page.textureCanvas, undefined);
  gate.resolve(); await settle();
  assert.deepEqual(plain(JSON.parse(h.backend.disk).texture), imageTexture);
  assert.equal(h.page.textureCanvas.uri, 'file://test/' + imageTexture.asset);
});

test('closing the settings route invalidates a late background selection', async () => {
  const gate = deferred();
  const h = harness({ raw: raw({ background: '纹理' }), pickTexture: () => gate.promise });
  await h.boot(); h.page.settingsOpen = true;
  const pending = h.page.importTexture();
  h.page.settingsOpen = false; h.page.revokeTextureRoute();
  gate.resolve(imageTexture); await pending; await settle();
  assert.equal(h.counts().puts, 0); assert.equal(h.page.textureCanvas, undefined);
});

test('the current backdrop survives stale file verification and decoder errors from a previous source', async () => {
  const first = deferred();
  const second = { ...imageTexture, name: 'replacement.png', asset: 'c'.repeat(64) };
  const h = harness({ raw: raw({ background: '纹理', texture: imageTexture }),
    resolveTexture: source => source.asset === imageTexture.asset ? first.promise : Promise.resolve('file://test/replacement') });
  await h.boot();
  preview(h, { texture: second }); await settle();
  assert.equal(h.page.textureCanvas.uri, 'file://test/replacement');
  const token = h.page.textureCanvas.token;
  first.resolve('file://test/stale'); await settle(); h.page.texturePlaybackFailed(token - 1);
  assert.equal(h.page.textureCanvas.uri, 'file://test/replacement'); assert.equal(h.page.textureUnavailable, false);
});
test('actual preview never reports saved while put/flush is pending',async()=>{
  const gate=deferred(),h=harness({async flush(n,b){await gate.promise;b.disk=b.cache;}});await h.boot();preview(h,{glassOpacity:25});await settle();
  assert.equal(h.page.appearanceView.busy,true);assert.equal(h.page.appearanceView.current.opacity,76);assert.equal(h.page.glassOpacity,25);
  assert.match(h.page.appearanceStatus,/正在保存/);assert.equal(h.backend.disk,undefined);h.render();
  assert.equal(h.nodes.find(n=>n.attributes.id?.[0]==='appearance-save-preview').attributes.enabled[0],false);
  gate.resolve();await settle();assert.equal(h.page.appearanceView.current.opacity,25);
});
test('actual rapid UI changes are serialized and older ACK never restores older UI',async()=>{
  const gate=deferred(),h=harness({async flush(n,b){if(n===1)await gate.promise;b.disk=b.cache;}});await h.boot();
  preview(h,{glassOpacity:30});preview(h,{glassOpacity:40});preview(h,{glassOpacity:50});await settle();assert.equal(h.counts().puts,1);
  assert.equal(h.page.glassOpacity,50);assert.equal(h.page.appearanceView.candidate.opacity,50);gate.resolve();await settle();
  assert.deepEqual(h.events.filter(x=>x.kind==='put').map(x=>JSON.parse(x.raw).opacity),[30,40,50]);assert.equal(h.page.glassOpacity,50);
  assert.equal(h.page.appearanceView.current.opacity,50);assert.equal(h.page.appearanceView.busy,false);
});
test('actual put lost ACK preserves origin and blocks later queued UI write',async()=>{
  const h=harness({raw:raw({opacity:66}),put(text,n,b){b.cache=text;throw new Error('put ACK lost');}});await h.boot();
  preview(h,{glassOpacity:30});preview(h,{glassOpacity:40});await settle();assert.equal(h.counts().puts,1);assert.equal(h.counts().flushes,0);
  assert.equal(h.page.appearanceView.state,'write-unknown');assert.equal(h.page.appearanceView.current.opacity,66);
  assert.equal(JSON.parse(h.page.appearanceView.unknownRaw).opacity,30);assert.equal(h.page.glassOpacity,40);
  assert.match(h.page.appearanceStatus,/尚未确认/);assert.deepEqual(buttons(h),['appearance-recover']);
});
test('actual flush unknown leaves saved current separate from visible candidate',async()=>{
  const h=harness({raw:raw({opacity:65}),flush(n,b){b.disk=b.cache;throw new Error('flush ACK lost');}});await h.boot();preview(h,{glassOpacity:30});await settle();
  assert.equal(JSON.parse(h.backend.disk).opacity,30);assert.equal(h.page.appearanceView.current.opacity,65);assert.equal(h.page.glassOpacity,30);
  assert.equal(h.page.appearanceView.state,'write-unknown');assert.match(h.page.appearanceStatus,/尚未确认/);
});
test('real rendered recovery button rereads without automatically putting UI candidate',async()=>{
  let unavailable=true;const h=harness({raw:raw({opacity:60}),open(){if(unavailable)throw new Error('offline');}});await h.boot();
  preview(h,{glassOpacity:24});await settle();unavailable=false;h.render();await h.click('appearance-recover');await settle();
  assert.equal(h.page.appearanceView.state,'ready');assert.equal(h.page.appearanceView.current.opacity,60);assert.equal(h.page.glassOpacity,24);
  assert.equal(h.page.appearanceView.dirty,true);assert.equal(h.counts().puts,0);assert.deepEqual(buttons(h),['appearance-save-preview']);
  await h.click('appearance-save-preview');await settle();assert.equal(h.counts().puts,1);assert.equal(JSON.parse(h.backend.disk).opacity,24);
});
test('actual read-only recovery with no candidate applies complete repaired stored UI',async()=>{
  const h=harness({raw:'{'});await h.boot();h.backend.cache=raw({opacity:42,theme:'深色',locale:'ko'});h.render();await h.click('appearance-recover');await settle();
  assert.equal(h.page.glassOpacity,42);assert.equal(h.page.theme,'深色');assert.equal(h.page.locale,'ko');assert.equal(h.page.appearanceView.dirty,false);
  assert.equal(h.counts().puts,0);assert.equal(h.counts().flushes,0);
});
test('actual unknown recovery confirms observed candidate with fresh flush/readback',async()=>{
  const h=harness({raw:raw({opacity:60}),flush(n,b){if(n===1)throw new Error('lost first flush');b.disk=b.cache;}});await h.boot();
  preview(h,{glassOpacity:33});await settle();h.render();await h.click('appearance-recover');await settle();
  assert.equal(h.page.appearanceView.state,'ready');assert.equal(h.page.appearanceView.current.opacity,33);assert.equal(h.page.glassOpacity,33);
  assert.equal(h.counts().puts,1);assert.equal(h.counts().flushes,2);assert.equal(JSON.parse(h.backend.disk).opacity,33);
});
test('actual repeated recovery failure does not put defaults or old confirmed bytes',async()=>{
  const h=harness({raw:'{'});await h.boot();preview(h,{glassOpacity:31});await settle();h.render();await h.click('appearance-recover');await settle();
  assert.equal(h.page.appearanceView.state,'read-failed');assert.equal(h.backend.disk,'{');assert.equal(h.counts().puts,0);
});
test('initial restore result does not override newer input produced before its await',async()=>{
  const h=harness({raw:raw({opacity:62})});h.page.aboutToAppear();preview(h,{glassOpacity:29});await settle();
  assert.equal(h.page.glassOpacity,29);assert.equal(h.page.appearanceView.current.opacity,62);assert.equal(h.page.appearanceView.candidate.opacity,29);
  assert.match(h.page.appearanceStatus,/尚未保存/);assert.equal(h.counts().puts,0);
});
test('initial restore response loses owner on actual background event and cannot apply UI',async()=>{
  const h=harness({raw:raw({opacity:62}),get(n,backend){if(n===1)h.foreground(false);return backend.cache;}});
  h.page.aboutToAppear();await settle();assert.equal(h.page.glassOpacity,76);
  assert.equal(h.page.appearancePreferences.view().state,'not-loaded');h.foreground(true);await settle();assert.equal(h.page.glassOpacity,62);
});
test('returning during the initial read restores the still-unloaded appearance after startup', async () => {
  const h = harness({ raw: raw({ opacity: 62 }), get(n, backend) {
    if (n === 1) { h.foreground(false); h.foreground(true); }
    return backend.cache;
  }});
  await h.boot();
  assert.equal(h.page.appearanceView.state, 'ready');
  assert.equal(h.page.glassOpacity, 62);
  assert.equal(h.counts().puts, 0);
});
test('actual background/foreground events do not replay unknown write or recover automatically',async()=>{
  const h=harness({raw:raw(),flush(){throw new Error('unknown');}});await h.boot();preview(h,{glassOpacity:22});await settle();
  const counts=h.counts();h.foreground(false);h.foreground(true);await settle();assert.deepEqual(h.counts(),counts);
  assert.equal(h.page.appearanceView.state,'write-unknown');assert.match(h.page.appearanceStatus,/尚未确认/);
});
test('actual background during pending put prevents flush and later queue dispatch',async()=>{
  const gate=deferred(),h=harness({raw:raw(),async put(text,n,b){b.cache=text;await gate.promise;}});await h.boot();
  preview(h,{glassOpacity:25});preview(h,{glassOpacity:35});await settle();h.foreground(false);gate.resolve();await settle();
  assert.equal(h.counts().puts,1);assert.equal(h.counts().flushes,0);assert.equal(h.page.appearancePreferences.view().state,'write-unknown');
  h.foreground(true);await settle();assert.equal(h.page.appearanceView.current.opacity,76);assert.equal(h.page.glassOpacity,35);
});
test('actual background during pending flush preserves UI and original current after ACK',async()=>{
  const gate=deferred(),h=harness({raw:raw({opacity:63}),async flush(n,b){await gate.promise;b.disk=b.cache;}});await h.boot();
  preview(h,{glassOpacity:25});await settle();h.foreground(false);gate.resolve();await settle();h.foreground(true);await settle();
  assert.equal(h.page.appearanceView.state,'write-unknown');assert.equal(h.page.appearanceView.current.opacity,63);assert.equal(h.page.glassOpacity,25);
});
test('actual page close disposes preference model and prevents late current/UI update',async()=>{
  const gate=deferred(),h=harness({raw:raw({opacity:61}),async put(text,n,b){b.cache=text;await gate.promise;}});await h.boot();
  preview(h,{glassOpacity:25});await settle();const status=h.page.appearanceStatus;h.close();assert.equal(h.page.pageAlive,false);gate.resolve();await settle();
  assert.equal(h.page.appearanceStatus,status);assert.equal(h.page.appearancePreferences.view().current.opacity,61);assert.equal(h.counts().flushes,0);
  preview(h,{glassOpacity:35});await settle();assert.equal(h.counts().puts,1);
});
test('actual recovery late response cannot apply current to new foreground epoch',async()=>{
  const gate=deferred(),h=harness({raw:raw({opacity:60}),flush(n,b){if(n===1)throw new Error('unknown');return gate.promise.then(()=>{b.disk=b.cache;});}});await h.boot();
  preview(h,{glassOpacity:25});await settle();const recovering=h.page.recoverAppearance();await settle();h.foreground(false);h.foreground(true);gate.resolve();await recovering;await settle();
  assert.equal(h.page.glassOpacity,25);assert.equal(h.page.appearanceView.current.opacity,60);assert.equal(h.page.appearanceView.state,'write-unknown');
});
test('invalid latest UI candidate cannot be greenwashed by an older durable ACK',async()=>{
  const gate=deferred(),h=harness({raw:raw(),async flush(n,b){await gate.promise;b.disk=b.cache;}});await h.boot();
  preview(h,{glassOpacity:30});await settle();preview(h,{glassOpacity:NaN});assert.match(h.page.appearanceStatus,/尚未通过校验/);
  gate.resolve();await settle();assert.equal(h.counts().puts,1);assert.equal(h.page.appearanceView.current.opacity,30);assert.ok(Number.isNaN(h.page.glassOpacity));
  assert.match(h.page.appearanceStatus,/尚未通过校验/);assert.ok(!h.page.appearanceStatus.includes('已在本机确认'));assert.deepEqual(buttons(h),['appearance-save-preview']);
});
test('actual save-preview handler cannot overwrite invalid inputs',async()=>{
  const h=harness({raw:raw()});await h.boot();preview(h,{locale:'bad'});await settle();h.render();await h.click('appearance-save-preview');await settle();
  assert.equal(h.counts().puts,0);assert.match(h.page.appearanceStatus,/尚未通过校验/);preview(h,{locale:'en'});await settle();
  assert.equal(h.counts().puts,1);assert.equal(h.page.appearanceView.current.locale,'en');assert.match(h.page.appearanceStatus,/已在本机确认/);
});
test('original external drift blocks real Index save and preserves latest UI',async()=>{
  const h=harness({raw:raw({opacity:63})});await h.boot();h.backend.cache=raw({opacity:48});preview(h,{glassOpacity:27});await settle();
  assert.equal(h.page.appearanceView.state,'read-failed');assert.equal(h.page.appearanceView.current.opacity,63);assert.equal(h.page.glassOpacity,27);
  assert.equal(h.counts().puts,0);assert.equal(JSON.parse(h.backend.cache).opacity,48);
});
test('actual Index narrow edits preserve original top/material future values',async()=>{
  const h0=harness(),m=Object.assign(new h0.actual.MaterialChoice(),{id:'music'});
  const original=raw({materials:[m]}).replace('"id":"music"','"id":"music","future":{"large":9007199254740993123}').slice(0,-1)+',"future":{"raw":9007199254740993123456789}}';
  const h=harness({raw:original});await h.boot();preview(h,{glassOpacity:38});await settle();
  assert.ok(h.backend.disk.includes('"large":9007199254740993123'));assert.ok(h.backend.disk.includes('"raw":9007199254740993123456789'));
  assert.equal(h.page.appearanceView.current.opacity,38);h.assertFrozen();
});
test('actual rendered status contains no unconditional saved fallback or technical raw data',async()=>{
  const h=harness({raw:'{'});await h.boot();const text=h.render().filter(n=>n.type==='Text').map(n=>n.args[0]).join(' ');
  assert.match(text,/不会覆盖/);assert.ok(!text.includes('自动保存在本机'));assert.ok(!text.includes('appearance-v1'));
  assert.match(source,/if \(page !== '设置' && page !== '插件管理' && page !== '网络与文件访问' &&\s+!this\.tipSettingsRoute\(page\)\) \{\s+this\.AppearanceState\(true, page\)\s+\}/);
  assert.match(source,/if \(this\.appearanceView\.state !== 'ready' \|\| this\.appearanceView\.busy\) \{ this\.AppearanceState\(true, page\) \}/);
});
test('busy unknown recovery button is disabled and cannot start another service operation',async()=>{
  const gate=deferred(),h=harness({raw:raw(),flush(n,b){if(n===1)throw new Error('unknown');return gate.promise.then(()=>{b.disk=b.cache;});}});await h.boot();
  preview(h,{glassOpacity:28});await settle();const recovering=h.page.recoverAppearance();await settle();const counts=h.counts();
  // Loading shows accurate progress; the recovery action itself is guarded.
  await h.page.recoverAppearance();assert.deepEqual(h.counts(),counts);assert.match(h.page.appearanceStatus,/正在读取/);
  gate.resolve();await recovering;await settle();assert.equal(h.counts().puts,1);
});
test('actual new Index page cannot read or write over old closed page live flush',async()=>{
  const gate=deferred(),h=harness({raw:raw(),async flush(n,b){const captured=b.cache;if(n===1)await gate.promise;b.disk=captured;}});await h.boot();
  preview(h,{glassOpacity:30});await settle();h.close();const replacement=h.newPage(),counts=h.counts();replacement.aboutToAppear();await settle();
  replacement.glassOpacity=50;replacement.persistAppearance();await settle();await replacement.recoverAppearance();
  assert.deepEqual(h.counts(),counts);assert.equal(replacement.appearanceView.state,'write-unknown');assert.equal(replacement.appearanceView.busy,true);
  assert.equal(replacement.appearanceView.current.opacity,76);assert.equal(JSON.parse(replacement.appearanceView.unknownRaw).opacity,30);
  assert.equal(replacement.glassOpacity,50);gate.resolve();await settle();assert.equal(replacement.appearanceView.busy,false);
  assert.equal(replacement.appearanceView.state,'write-unknown');assert.equal(replacement.appearanceView.current.opacity,76);
  assert.equal(JSON.parse(h.backend.disk).opacity,30);assert.ok(!replacement.appearanceStatus.includes('已在本机确认'));
});
test('actual replacement page confirms old terminal outcome before explicit new preview save',async()=>{
  const gate=deferred(),h=harness({raw:raw(),async flush(n,b){const captured=b.cache;if(n===1)await gate.promise;b.disk=captured;}});await h.boot();
  preview(h,{glassOpacity:30});await settle();h.close();const replacement=h.newPage();replacement.aboutToAppear();await settle();
  replacement.glassOpacity=50;replacement.persistAppearance();gate.resolve();await settle();await replacement.recoverAppearance();await settle();
  assert.equal(replacement.appearanceView.current.opacity,30);assert.equal(replacement.glassOpacity,50);assert.equal(replacement.appearanceView.dirty,true);assert.equal(h.counts().puts,1);
  replacement.saveAppearancePreview();await settle();assert.equal(replacement.appearanceView.current.opacity,50);assert.equal(JSON.parse(h.backend.disk).opacity,50);
  assert.equal(h.counts().puts,2);assert.equal(h.counts().flushes,3);
});
test('actual new page preserves old terminal unknown bytes and needs user recovery',async()=>{
  const h=harness({raw:raw({opacity:64}),flush(){throw new Error('terminal failed ACK');}});await h.boot();preview(h,{glassOpacity:29});await settle();h.close();
  const replacement=h.newPage(),counts=h.counts();replacement.aboutToAppear();await settle();assert.deepEqual(h.counts(),counts);
  assert.equal(replacement.appearanceView.state,'write-unknown');assert.equal(replacement.appearanceView.current.opacity,64);
  assert.equal(JSON.parse(replacement.appearanceView.unknownRaw).opacity,29);assert.ok(!replacement.appearanceStatus.includes('已在本机确认'));
});
