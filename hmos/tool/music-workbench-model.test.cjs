'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {fixture,ready,settle,deferred,sha,request,track,plain}=require('./music-workbench-test-harness.cjs');
const {reply}=require('./music-library-test-harness.cjs');
const actions=f=>f.wires.map(w=>JSON.parse(w).music.action);
const audioUri=(f,id,bytes=Buffer.alloc(64,7))=>{const uri='content://music/'+id;f.put(uri,bytes,id+'.wav');return uri;};

test('Windows batch linking admits unique complete names and keeps ambiguous files available for manual linking', async () => {
  const windows = [
    ['windows-audio-000', '旋律.wav', sha('旋律.wav')],
    ['windows-audio-001', 'Second.wav', sha('second.wav')],
    ['windows-audio-002', 'Shared.flac'],
    ['windows-audio-003', 'SHARED.FLAC']
  ].map(([track_id, name, filename_sha256]) => ({ track_id, name, title: '',
    previous_selection: track_id === 'windows-audio-001', filename_sha256 }));
  let f;
  f = fixture({ initial: [ready('retained')], send(wire, receive) {
    const command = JSON.parse(wire).music;
    if (command.action === 'read' && !command.after) {
      const result = JSON.parse(receive(wire));
      result.music.windows_playlist = true;
      return JSON.stringify(result);
    }
    if (command.action === 'windows_tracks') {
      assert.equal(command.library_revision, f.revision);
      return reply({ ...f.current('windows_tracks'), windows_tracks: windows.filter(item =>
        !f.records.some(record => record.track_id === item.track_id)) });
    }
    return receive(wire);
  } });
  const selections = [
    ['candidate-one', 'SECOND.WAV'], ['different-album', 'second.wav'], ['same-album-name', 'Shared.flac'],
    ['different-extension', '旋律.flac'], ['matching', '旋律.WAV'], ['unrelated', 'Other.wav']
  ].map(([id, name]) => {
    const uri = 'content://music/' + id;
    f.put(uri, Buffer.from(id), name);
    return uri;
  });
  f.select(selections);
  await f.controller.load();
  await f.controller.action('relink_windows_batch');
  assert.deepEqual(f.imports.map(wire => JSON.parse(wire).music.request.track_id), ['windows-audio-000']);
  assert.equal(f.audio.get('windows-audio-000').toString(), 'matching');
  assert.equal(f.trace.filter(entry => entry[0] === 'prepare').length, 1);
  assert.deepEqual(plain(f.controller.view().library.windows_tracks).map(track => track.track_id),
    ['windows-audio-001', 'windows-audio-002', 'windows-audio-003']);
  assert.match(f.controller.view().notice, /其余文件已跳过/);

  f.select([selections[1]]);
  await f.controller.action('relink_windows_batch');
  assert.deepEqual(f.imports.map(wire => JSON.parse(wire).music.request.track_id), ['windows-audio-000', 'windows-audio-001']);
  assert.equal(f.audio.get('windows-audio-001').toString(), 'different-album');
  assert.equal(f.controller.view().library.selected_track_id, 'retained');
});

test('the system audio picker restores the matched Windows selection on the first batch without starting playback', async () => {
  const windows = ['First.wav', 'Second.wav'].map((name, index) => ({
    track_id: 'windows-audio-00' + index, name, title: '', previous_selection: index === 1,
    filename_sha256: sha(name.toLowerCase())
  }));
  let pickerOpened = false;
  const f = fixture({
    picker() { assert.fail('the system audio action dispatched the document picker'); },
    audioPicker(options) {
      pickerOpened = true;
      assert.equal(options.maxSelectNumber, 20);
    },
    send(wire, receive) {
      const command = JSON.parse(wire).music;
      if (command.action === 'read' && !command.after) {
        const result = JSON.parse(receive(wire));
        result.music.windows_playlist = true;
        return JSON.stringify(result);
      }
      if (command.action === 'windows_tracks') {
        return reply({ ...f.current('windows_tracks'), windows_tracks: windows.filter(item =>
          !f.records.some(record => record.track_id === item.track_id)) });
      }
      return receive(wire);
    }
  });
  f.bump();
  f.select(windows.map(item => {
    const uri = 'content://music/' + item.track_id;
    f.put(uri, Buffer.from(item.name), item.name);
    return uri;
  }));

  await f.controller.load();
  await f.controller.action('relink_windows_batch_audio');
  assert.equal(pickerOpened, true);
  assert.deepEqual(f.imports.map(wire => JSON.parse(wire).music.request.track_id), ['windows-audio-001', 'windows-audio-000']);
  assert.equal(f.controller.view().library.selected_track_id, 'windows-audio-001');
  assert.equal(f.players.length, 0);
  assert.ok(!actions(f).includes('select'));
});

test('one selection binds the same-name LRC to the original audio and stores it before Begin', async () => {
  let f;
  const lyric = '[00:00.01]Selected local lyrics';
  const song = 'content://selection/song', sidecar = 'content://selection/sidecar', other = 'content://selection/other';
  f = fixture({send:(wire,receive) => {
    const command = JSON.parse(wire).music;
    if (command.action === 'import_begin_with_sidecar') {
      assert.equal(command.lyrics,lyric);
      assert.deepEqual(command.request.sidecar,{name:'SONG.LRC',byte_length:String(Buffer.byteLength(lyric)),sha256:sha(lyric)});
      const directory = '/app/files/hmos-music-spool/' + f.controller.activeSpool.spoolId;
      const saved = JSON.parse(f.nodes.get(directory + '/metadata.json').bytes.toString());
      assert.equal(saved.sidecar.text,lyric);
      const savedAt = f.trace.findLastIndex(entry=>entry[0]==='fsync'&&entry[1]===directory+'/metadata.json');
      const beginAt = f.trace.findIndex(entry=>entry[0]==='request'&&entry[1]==='import_begin_with_sidecar');
      assert.ok(savedAt >= 0 && savedAt < beginAt);
      assert.ok(!f.nodes.get(directory+'/request.json').bytes.toString().includes(lyric));
    }
    return receive(wire);
  }});
  f.put(song,Buffer.alloc(64,3),'song.wav');
  f.put(sidecar,lyric,'SONG.LRC');
  f.put(other,'[00:00]Different song','other.LRC');
  f.select([sidecar,other,song]);
  await f.controller.load();
  await f.controller.action('add');
  const track=f.controller.view().library.tracks[0];
  assert.ok(track);
  assert.equal(track.lyric_source,'歌词文件');
  assert.equal(f.lyrics.get(track.track_id).text,lyric);
  assert.deepEqual(actions(f).filter(action=>action==='import_begin_with_sidecar'||action==='set_lyrics'),['import_begin_with_sidecar']);
  assert.equal(f.imports.length,1);
});

test('only the selected same-name LRC is read and a UTF-8 BOM is removed before saving', async () => {
  const root = 'content://selection';
  const f = fixture({picker:config=>assert.equal(config.selectMode,0)});
  f.put(root+'/audio',Buffer.alloc(64,1),'Theme.wav');
  f.put(root+'/sidecar','\uFEFF[00:00]Selected sidecar','THEME.LRC');
  f.put(root+'/unselected','[00:00]Unselected sibling','Theme.lrc');
  f.put(root+'/unmatched','[00:00]Does not match','unmatched.LRC');
  f.select([root+'/audio',root+'/sidecar',root+'/unmatched']);
  await f.controller.load();
  await f.controller.action('add');
  const records=f.controller.view().library.tracks;
  assert.equal(records.length,1);
  assert.equal(records[0].name,'Theme.wav');
  assert.equal(f.lyrics.get(records[0].track_id).text,'[00:00]Selected sidecar');
  assert.ok(!f.trace.some(item=>item[0]==='open'&&item[1]===root+'/unselected'));
});

test('separate single-file selections import the pair only after a matching LRC is chosen', async () => {
  const audio = 'content://selection/audio', wrong = 'content://selection/wrong', lyrics = 'content://selection/lyrics';
  let result = [];
  const f = fixture({picker:options=>{
    assert.equal(options.maxSelectNumber,1);
    f.select(options.fileSuffixFilters ? result : [audio]);
  }});
  f.put(audio,Buffer.alloc(64,12),'Theme.wav');
  f.put(wrong,'[00:00]Different track','Another.LRC');
  f.put(lyrics,'[00:00]Chosen separately','THEME.LRC');
  await f.controller.load();
  await f.controller.action('add_with_lyrics');
  result = [wrong];
  await f.controller.action('add_with_lyrics');
  assert.equal(f.imports.length,0);
  assert.ok(!actions(f).some(action=>action.startsWith('import_begin')));
  result = [lyrics];
  await f.controller.action('add_with_lyrics');
  const [saved] = f.controller.view().library.tracks;
  assert.equal(f.imports.length,1);
  assert.equal(saved.name,'Theme.wav');
  assert.equal(f.lyrics.get(saved.track_id).text,'[00:00]Chosen separately');
});

test('a granted music folder imports direct audio children and their matching LRC after foreground return', async () => {
  const path = '/storage/Users/currentUser/Download/专辑 #1';
  const uri = 'file://docs/storage/Users/currentUser/Download/' + encodeURIComponent('专辑 #1');
  const title = 'Theme # 歌词';
  const lyrics = '[00:00.00]Local folder companion';
  const pickerReply = deferred();
  const f = fixture({picker: async options => {
    assert.equal(options.selectMode, 1);
    assert.equal(options.maxSelectNumber, 1);
    await pickerReply.promise;
  }});
  f.select([uri]);
  f.nodes.set(path, {kind:'directory'});
  f.put(path + '/' + title + '.wav', Buffer.alloc(64, 7));
  f.put(path + '/' + title.toUpperCase() + '.LRC', '\uFEFF' + lyrics);
  f.put(path + '/unmatched.LRC', '[00:00]Unmatched');
  f.put(path + '/ignored.png', 'Non-audio');
  f.nodes.set(path + '/nested.wav', {kind:'directory'});
  f.put(path + '/nested.wav/nested.mp3', Buffer.alloc(64, 9));
  f.nodes.set(path + '/link.wav', {kind:'symlink'});
  await f.controller.load();
  assert.equal(f.controller.view().supportsFolderSelection, true);
  const importing = f.controller.action('add_folder');
  await settle();
  f.setForeground(false);
  await f.controller.background();
  pickerReply.resolve();
  await settle();
  assert.ok(!f.trace.some(item => item[0] === 'list-folder'));
  assert.equal(f.imports.length, 0);
  f.setForeground(true);
  f.controller.foreground();
  await importing;
  assert.equal(f.controller.view().error, '');
  assert.deepEqual(f.trace.filter(item => item[0] === 'list-folder'), [['list-folder', path, 513]]);
  assert.deepEqual(f.trace.filter(item => item[0] === 'open' && item[1].startsWith('file://docs/')).map(item => item[1]), [
    uri + '/' + encodeURIComponent(title.toUpperCase() + '.LRC'),
    uri + '/' + encodeURIComponent(title + '.wav'),
  ]);
  const [saved] = f.controller.view().library.tracks;
  assert.equal(f.imports.length, 1);
  assert.equal(saved.name, title + '.wav');
  assert.equal(f.lyrics.get(saved.track_id).text, lyrics);
  assert.deepEqual(JSON.parse(f.imports[0]).music.request.sidecar, {
    name: title.toUpperCase() + '.LRC', byte_length: String(Buffer.byteLength(lyrics)), sha256: sha(lyrics),
  });
});

test('missing, invalid and ambiguous folder lyrics leave their audio importable', async () => {
  const path = '/storage/Users/currentUser/Download/Album';
  const f = fixture();
  f.nodes.set(path, {kind:'directory'});
  f.select(['file://docs' + path]);
  for (const name of ['Ambiguous', 'Invalid', 'Missing']) f.put(path + '/' + name + '.mp3', Buffer.alloc(64, 4));
  f.put(path + '/AMBIGUOUS.LRC', '[00:00]First possible source');
  f.put(path + '/Ambiguous.lrc', '[00:00]Second possible source');
  f.put(path + '/Invalid.LRC', Buffer.from([0xff, 0xfe]));
  await f.controller.load();
  await f.controller.action('add_folder');
  assert.equal(f.controller.view().error, '');
  assert.equal(f.imports.length, 3);
  assert.ok(f.imports.every(wire => !JSON.parse(wire).music.request.sidecar));
  assert.ok(!f.trace.some(item => item[0] === 'open' && /ambiguous\.lrc$/i.test(item[1])));
  assert.equal(f.fds.size, 0);
});

test('an unsupported, cancelled, remote or over-budget folder never starts a music import', async () => {
  const path = '/storage/Users/currentUser/Download/Album';
  const uri = 'file://docs' + path;
  for (const [options, selection, count, extension, expectedError] of [
    [{folderSelection:false}, [uri], 1, 'wav', /当前设备/],
    [{}, [], 1, 'wav', /^$/],
    [{}, ['file://other' + path], 1, 'wav', /设备上的/],
    [{remoteFolder:true}, [uri], 1, 'wav', /设备上的/],
    [{}, [uri], 0, 'wav', /没有可导入/],
    [{}, [uri], 21, 'wav', /内容过多/],
    [{}, [uri], 513, 'png', /内容过多/],
  ]) {
    const f = fixture(options);
    f.select(selection);
    f.nodes.set(path, {kind:'directory'});
    for (let i = 0; i < count; i++) f.put(path + '/track-' + i + '.' + extension, Buffer.alloc(64, 4));
    await f.controller.load();
    await f.controller.action('add_folder');
    assert.match(f.controller.view().error, expectedError);
    assert.equal(f.imports.length, 0);
    assert.ok(!actions(f).some(action => action.startsWith('import_begin')));
    assert.ok(!f.trace.some(item => item[0] === 'open' && item[1].startsWith(uri + '/')));
  }
});

test('cover selection copies the original and restores only the selected track artwork', async () => {
  const picture = Buffer.from('cover fixture bytes');
  const f = fixture({initial:[ready('A'),ready('B')], picker:config => {
    assert.deepEqual(Array.from(config.fileSuffixFilters),['图片|.png,.jpg,.jpeg,.webp']);
  }});
  const uri = 'content://music/artwork';
  f.put(uri,picture,'Artwork.PNG');
  f.select([uri]);
  await f.controller.load();
  await f.controller.action('cover_choose');
  await settle();
  const asset = sha(picture);
  const imagePath = '/app/files/hmos-texture-assets/' + asset + '.png';
  assert.equal(f.controller.view().coverUri,'file://morrow' + imagePath);
  assert.deepEqual(f.nodes.get(imagePath).bytes,picture);
  assert.equal(f.records[0].cover.asset,asset);
  assert.equal(f.records[1].cover,undefined);
  const operation = f.wires.map(wire=>JSON.parse(wire).music).find(command=>command.action==='set_cover');
  assert.equal(operation.track_id,'A');
  assert.ok(!JSON.stringify(operation).includes(uri));
  const restart = f.checkpoint();

  f.options.send = (wire,receive) => JSON.parse(wire).music.action === 'set_cover' ?
    JSON.stringify({ ok:false, error:'CoverWriteRejected', effect:'not_committed', receipt_revision:'' }) : receive(wire);
  f.put('content://music/rejected-artwork','replacement','replacement.png');
  f.select(['content://music/rejected-artwork']);
  await f.controller.action('cover_choose');
  await settle();
  assert.ok(f.controller.view().library.original_mutation);
  assert.equal(f.controller.view().coverUri,'file://morrow' + imagePath);

  const reopened = fixture({restart});
  reopened.nodes.delete(uri);
  await reopened.controller.load();
  await settle();
  assert.equal(reopened.controller.view().coverUri,'file://morrow' + imagePath);
  await reopened.controller.action('select','B');
  await settle();
  assert.equal(reopened.controller.view().coverUri,'');
  await reopened.controller.action('select','A');
  await settle();
  assert.equal(reopened.controller.view().coverUri,'file://morrow' + imagePath);

  const damaged = fixture({restart});
  damaged.nodes.get(imagePath).bytes[0] ^= 1;
  await damaged.controller.load();
  await settle();
  assert.equal(damaged.controller.view().coverUri,'');
  assert.equal(damaged.records[0].cover.asset,asset);
});

test('cover picker resume keeps the original track even after selection changed', async () => {
  const picker = deferred();
  const f = fixture({initial:[ready('A'),ready('B')], picker:() => picker.promise});
  const uri = 'content://music/cover-original';
  f.put(uri,'cover from the original picker','original.png');
  f.select([uri]);
  await f.controller.load();
  const pending = f.controller.action('cover_choose');
  await settle();
  f.setForeground(false);
  await f.controller.background();
  picker.resolve();
  await settle();
  f.setSelected('B');
  f.bump();
  f.setForeground(true);
  f.controller.foreground();
  await pending;
  await settle();
  assert.equal(f.records[0].cover.name,'original.png');
  assert.equal(f.records[1].cover,undefined);
  assert.equal(f.controller.view().library.selected_track_id,'B');
  assert.equal(f.controller.view().coverUri,'');
});

const lyricsResponse = (trackName, artistName, lyrics = '[00:00.00]Original fixture') => ({
  responseCode: 200,
  result: JSON.stringify([
    { trackName, artistName, instrumental: true, syncedLyrics: 'discard' },
    { trackName, artistName, albumName: 'Fixture album', duration: 21, syncedLyrics: lyrics }
  ])
});

test('manual LRCLIB search saves only a chosen result from the current search', async () => {
  const f = fixture({initial:[ready('A'),ready('B')], lyricHttp:(url, options) => {
    assert.equal(options.method, 'GET');
    assert.equal(new URL(url).origin, 'https://lrclib.net');
    assert.equal(new URL(url).searchParams.get('track_name'), 'A & B');
    assert.equal(new URL(url).searchParams.get('artist_name'), '歌手');
    return lyricsResponse('A & B','歌手');
  }});
  await f.controller.load();
  assert.ok(!f.trace.some(row => row[0] === 'lyric-http'));
  await f.controller.action('lyrics_search_open');
  assert.equal(f.controller.view().lyricsSearch.title,'A');
  await f.controller.searchLyrics(' A & B ', ' 歌手 ');
  const old = f.controller.view().lyricsSearch.options[0];
  assert.equal(f.controller.view().lyricsSearch.options.length,1);
  assert.equal(old.album,'Fixture album');
  assert.equal(old.synced,true);
  assert.ok(!Object.hasOwn(old,'lyrics'));
  await f.controller.searchLyrics('A & B','歌手');
  await f.controller.action('lyrics_search_apply',old.id);
  assert.equal(actions(f).filter(action => action === 'set_lyrics').length,0);
  await f.controller.action('lyrics_search_apply',f.controller.view().lyricsSearch.options[0].id);
  assert.equal(f.lyrics.get('A').text,'[00:00.00]Original fixture');
  assert.equal(f.lyrics.get('A').source,'LRCLIB · 歌手');
  assert.ok(!f.lyrics.has('B'));
  assert.equal(f.controller.view().lyricsSearch,undefined);
});

test('manual lyric results survive a natural advance and save to the original track at the fresh revision', async () => {
  const answer = deferred(), advancing = deferred(), allowAdvance = deferred();
  const text = '[00:00.01]Lyrics for the original track';
  const f = fixture({initial:[ready('A'),ready('B')], lyricHttp:() => answer.promise, send:async (wire, receive) => {
    const operation = JSON.parse(wire).music;
    if (operation.action === 'select' && operation.track_id === 'B') {
      advancing.resolve(); await allowAdvance.promise;
    }
    return receive(wire);
  }});
  await f.controller.load();
  await f.controller.action('select','A');
  await f.controller.action('lyrics_search_open');
  const search = f.controller.searchLyrics('A','Fixture artist');
  f.players.at(-1).listeners.stateChange('completed');
  await advancing.promise;
  answer.resolve(lyricsResponse('A','Fixture artist',text));
  await search;
  assert.equal(f.controller.view().lyricsSearch.options.length,1);
  assert.equal(f.controller.view().lyricsSearch.canApply,false);
  allowAdvance.resolve();
  await settle();
  const targetRevision = f.revision;
  const results = f.controller.view().lyricsSearch;
  assert.equal(f.controller.view().playback.trackId,'B');
  assert.equal(results.title,'A');
  assert.equal(results.canApply,true);
  await f.controller.action('lyrics_search_apply',results.options[0].id);
  const writes = f.wires.map(wire => JSON.parse(wire).music).filter(op => op.action === 'set_lyrics');
  assert.equal(writes.length,1);
  assert.equal(writes[0].track_id,'A');
  assert.equal(writes[0].library_revision,targetRevision);
  assert.equal(f.lyrics.get('A').text,text);
  assert.equal(f.lyrics.has('B'),false);
  assert.equal(f.selected,'B');
  const restarted = fixture({restart:f.checkpoint()});
  await restarted.controller.load();
  await restarted.controller.action('lyrics_view','A');
  assert.equal(restarted.controller.view().lyricsText,text);
  await restarted.controller.dispose();
  await f.controller.dispose();
});

test('manual lyric selection rejects a removed original track and an equal-length lyrics replacement', async () => {
  const original = 'Original lyrics';
  const replacement = 'Replaced lyrics';
  assert.equal(Buffer.byteLength(original),Buffer.byteLength(replacement));
  for (const remove of [true,false]) {
    const a = {...ready('A'),lyric_source:'fixture.lrc',lyrics_byte_length:String(Buffer.byteLength(original))};
    const f = fixture({initial:[a,ready('B')], lyricHttp:() => lyricsResponse('A','Fixture artist')});
    f.lyrics.set('A',{text:original,source:'fixture.lrc',lines:[],untimed:true});
    await f.controller.load();
    await f.controller.action('lyrics_search_open');
    await f.controller.searchLyrics('A','');
    const option = f.controller.view().lyricsSearch.options[0].id;
    if (remove) { await f.controller.action('remove','A'); }
    else {
      f.lyrics.get('A').text = replacement;
      f.bump();
      await f.controller.load();
    }
    await f.controller.action('lyrics_search_apply',option);
    assert.equal(f.controller.view().lyricsSearch.phase,'stale');
    assert.equal(f.controller.view().lyricsSearch.canApply,false);
    assert.equal(f.controller.view().lyricsSearch.options.length,0);
    assert.ok(!actions(f).includes('set_lyrics'));
    if (!remove) { assert.equal(f.lyrics.get('A').text,replacement); }
    await f.controller.dispose();
  }
});

test('closing during the original lyrics recheck never dispatches the selected candidate', async () => {
  const original = '[00:00.00]Original';
  const a = {...ready('A'),lyric_source:'fixture.lrc',lyrics_byte_length:String(Buffer.byteLength(original))};
  const checking = deferred(), confirmed = deferred();
  let hold = false;
  const f = fixture({initial:[a,ready('B')], lyricHttp:() => lyricsResponse('A','Fixture artist'), send:async (wire, receive) => {
    const op = JSON.parse(wire).music;
    if (hold && op.action === 'lyrics_read' && op.track_id === 'A') { checking.resolve(); await confirmed.promise; }
    return receive(wire);
  }});
  f.lyrics.set('A',{text:original,source:'fixture.lrc',lines:[],untimed:true});
  await f.controller.load();
  await f.controller.action('lyrics_search_open');
  await f.controller.action('select','B');
  await f.controller.searchLyrics('A','');
  hold = true;
  const apply = f.controller.action('lyrics_search_apply',f.controller.view().lyricsSearch.options[0].id);
  await checking.promise;
  await f.controller.action('lyrics_search_close');
  confirmed.resolve();
  await apply;
  assert.equal(f.controller.view().lyricsSearch,undefined);
  assert.equal(f.lyrics.get('A').text,original);
  assert.ok(!actions(f).includes('set_lyrics'));
  await f.controller.dispose();
});

const lyricRequests = f => f.trace.filter(row => row[0] === 'lyric-http').map(row => new URL(row[1]).searchParams.get('track_name'));
const emptyLyrics = {responseCode:200, result:'[]'};
function automaticState(f) {
  const view = f.controller.view();
  return [view.lyricsLoading, view.lyricsFeedback, view.canRetryLyrics];
}

test('automatic feedback follows the selected source, survives reorder and coalesces an explicit retry', async () => {
  const first = deferred(), retry = deferred();
  let calls = 0;
  const f = fixture({initial:[ready('A'),ready('B')],online:true,lyricHttp:() => {
    if (++calls === 1) { return first.promise; }
    if (calls === 2) { return {responseCode:503, result:''}; }
    return retry.promise;
  },match:() => 0});
  await f.controller.load();
  assert.deepEqual(automaticState(f),[true,'',false]);
  assert.ok(f.views.at(-1).lyricsLoading);
  assert.equal(f.controller.view().working,false);
  await f.controller.action('lyrics_retry','A');
  first.resolve(emptyLyrics); await settle();
  assert.deepEqual(automaticState(f),[false,'未找到歌词，可导入或重新搜索',true]);
  assert.equal(f.controller.view().notice,'');
  await f.controller.action('lyrics_retry','B');
  await f.controller.reorder(['B','A']);
  assert.deepEqual(lyricRequests(f),['A']);
  await f.controller.action('select','B'); await settle();
  assert.deepEqual(automaticState(f),[false,'无法连接歌词服务，请稍后重试或导入本地歌词。',true]);
  await f.controller.action('select','A'); await settle();
  assert.deepEqual(automaticState(f),[false,'未找到歌词，可导入或重新搜索',true]);
  const active = f.controller.action('lyrics_retry','A');
  await f.controller.action('lyrics_retry','A');
  assert.deepEqual(automaticState(f),[true,'',false]);
  assert.deepEqual(lyricRequests(f),['A','B','A']);
  retry.resolve(lyricsResponse('A','Fixture artist'));
  await active; await settle();
  assert.equal(f.lyrics.get('A').source,'LRCLIB · Fixture artist');
  assert.deepEqual(automaticState(f),[false,'',false]);
  assert.equal(actions(f).filter(action => action === 'set_lyrics').length,1);
  await f.controller.action('lyrics_retry','A');
  assert.equal(lyricRequests(f).length,3);
});

test('a late automatic query cannot hide the new track feedback or overwrite a different import with the same ID', async () => {
  const first = deferred(), replaced = deferred();
  let calls = 0;
  const f = fixture({initial:[ready('A'),ready('B')],online:true,lyricHttp:() => {
    if (++calls === 1) { return first.promise; }
    if (calls === 2) { return replaced.promise; }
    if (calls === 3) {
      return {responseCode:200,result:JSON.stringify(['One','Two'].map(artistName =>
        ({trackName:'B',artistName,plainLyrics:'Ambiguous'})))};
    }
    return emptyLyrics;
  },match:query => query.candidates.length > 1 ? -1 : 0});
  await f.controller.load();
  await f.controller.action('select','B'); await settle();
  assert.deepEqual(lyricRequests(f),['A','B']);
  assert.deepEqual(automaticState(f),[true,'',false]);
  const next = {...f.records[1].request,operation_id:'replaced-B',sha256:sha('other file')};
  f.records[1] = track(next, f.revision);
  await f.controller.load(); await settle();
  assert.deepEqual(lyricRequests(f),['A','B','B']);
  assert.deepEqual(automaticState(f),[false,'存在多个版本，请在搜索中选择',true]);
  first.resolve(lyricsResponse('A','First')); replaced.resolve(lyricsResponse('B','Old import'));
  await settle();
  assert.deepEqual(automaticState(f),[false,'存在多个版本，请在搜索中选择',true]);
  assert.equal(actions(f).includes('set_lyrics'),false);
  assert.equal(f.controller.view().notice,'');
  f.records[1] = track({...next,operation_id:'third-B'},f.revision);
  await f.controller.load(); await settle();
  assert.deepEqual(automaticState(f),[false,'未找到歌词，可导入或重新搜索',true]);
  assert.deepEqual(lyricRequests(f),['A','B','B','B']);
});

test('a cached no-match is published immediately when switching away from a pending search', async () => {
  const delayed = deferred();
  const f = fixture({initial:[ready('A'),ready('B')],online:true,lyricHttp:url =>
    new URL(url).searchParams.get('track_name') === 'A' ? emptyLyrics : delayed.promise});
  await f.controller.load(); await settle();
  await f.controller.action('select','B'); await settle();
  assert.deepEqual(automaticState(f),[true,'',false]);
  await f.controller.action('select','A'); await settle();
  assert.equal(f.views.at(-1).lyricsFeedback,'未找到歌词，可导入或重新搜索');
  assert.equal(f.views.at(-1).canRetryLyrics,true);
  delayed.resolve(lyricsResponse('B','Old artist')); await settle();
  assert.deepEqual(lyricRequests(f),['A','B']);
  assert.equal(actions(f).includes('set_lyrics'),false);
  assert.equal(f.controller.view().notice,'');
});

test('manual search and background stop matching without accepting late results or a duplicate retry', async () => {
  const before = deferred(), after = deferred();
  let request = 0;
  const f = fixture({initial:[ready('A')],online:true,lyricHttp:() => ++request === 1 ? before.promise : after.promise,match:() => 0});
  await f.controller.load();
  f.setForeground(false); await f.controller.background();
  assert.deepEqual(automaticState(f),[false,'',false]);
  f.setForeground(true); f.controller.foreground();
  assert.deepEqual(automaticState(f),[true,'',false]);
  before.resolve(lyricsResponse('A','Previous foreground')); await settle();
  assert.deepEqual(automaticState(f),[true,'',false]);
  await f.controller.action('lyrics_search_open');
  assert.deepEqual(automaticState(f),[false,'',false]);
  await f.controller.action('lyrics_retry','A');
  after.resolve(lyricsResponse('A','Before manual search')); await settle();
  assert.equal(f.controller.view().lyricsSearch.phase,'idle');
  assert.deepEqual(lyricRequests(f),['A','A']);
  assert.equal(actions(f).includes('match'),false);
  assert.equal(actions(f).includes('set_lyrics'),false);
  await f.controller.action('lyrics_search_close');
  await f.controller.action('lyrics_online','',0);
  await f.controller.action('lyrics_retry','A');
  assert.deepEqual(lyricRequests(f),['A','A']);
  assert.deepEqual(automaticState(f),[false,'',false]);
});

test('automatic match results cannot displace locally selected lyrics or recovery text', async () => {
  for (const fail of [false,true]) {
    const matching = deferred(), started = deferred();
    const f = fixture({initial:[ready('A'),ready('B')],online:true,lyricHttp:() => lyricsResponse('A','Auto'),match:() => 0,
      send:async (wire, receive) => {
        const op = JSON.parse(wire).music;
        if (op.action === 'match') {
          const response = receive(wire); started.resolve(); await matching.promise; return response;
        }
        if (fail && op.action === 'set_lyrics') {
          return JSON.stringify({ok:false,error:'conflict',effect:'not_committed',receipt_revision:''});
        }
        return receive(wire);
      }});
    f.put('content://lyrics','Local text','local.lrc'); f.select(['content://lyrics']);
    await f.controller.load(); await started.promise;
    const local = f.controller.action('lyrics_import','A');
    await settle();
    assert.equal(f.controller.view().lyricsLoading,false);
    matching.resolve(); await local; await settle();
    if (fail) { await f.controller.action('mutation_discard_known'); }
    if (fail) {
      await f.controller.action('select','B'); await settle();
      assert.equal(f.controller.view().unsavedLyricsTrackId,'A');
      assert.equal(f.controller.view().unsavedLyrics,'Local text');
    } else { assert.equal(f.lyrics.get('A').text,'Local text'); }
    assert.deepEqual(automaticState(f),[false,'',false]);
    assert.deepEqual(lyricRequests(f),['A']);
    assert.equal(actions(f).filter(action => action === 'set_lyrics').length,1);
  }
});

test('automatic lyrics uses Rust match decisions and preserves lyrics across restart', async () => {
  const initial = {...ready('A'),artist:'Fixture artist',duration_ms:'21000'};
  const f = fixture({initial:[initial], lyricHttp:() => lyricsResponse('A','Fixture artist'), match:(request) => {
    assert.equal(request.title,'A');
    assert.equal(request.duration,21);
    assert.deepEqual(request.candidates,[{title:'A',artist:'Fixture artist',duration:21,synced:true,has_lyrics:true}]);
    return 0;
  }});
  await f.controller.load();
  await f.controller.action('lyrics_online','',1);
  await settle();
  assert.equal(f.controller.view().library.online_lyrics,true);
  assert.equal(f.lyrics.get('A').source,'LRCLIB · Fixture artist');
  const restored = fixture({restart:f.checkpoint()});
  await restored.controller.load();
  await settle();
  assert.equal(restored.controller.view().library.online_lyrics,true);
  assert.ok(!restored.trace.some(row => row[0] === 'lyric-http'));
  assert.equal(restored.lyrics.get('A').text,'[00:00.00]Original fixture');
});

test('closing a search or disabling automatic lyrics invalidates the in-flight response', async () => {
  const manual = deferred();
  const automatic = deferred();
  const f = fixture({initial:[ready('A')], lyricHttp:() => manual.promise});
  await f.controller.load();
  await f.controller.action('lyrics_search_open');
  const search = f.controller.searchLyrics('A','');
  await f.controller.action('lyrics_search_close');
  manual.resolve(lyricsResponse('A','Fixture artist'));
  await search;
  assert.equal(f.controller.view().lyricsSearch,undefined);
  assert.ok(!actions(f).includes('set_lyrics'));

  const g = fixture({initial:[ready('A')], lyricHttp:() => automatic.promise, match:() => 0});
  await g.controller.load();
  await g.controller.action('lyrics_online','',1);
  assert.ok(g.trace.some(row => row[0] === 'lyric-http'));
  await g.controller.action('lyrics_online','',0);
  automatic.resolve(lyricsResponse('A','Fixture artist'));
  await settle();
  assert.equal(g.controller.view().library.online_lyrics,false);
  assert.ok(!actions(g).some(action => action === 'match' || action === 'set_lyrics'));
});

test('automatic lyrics can finish after a competing local lyrics read', async () => {
  const firstSearch = deferred(), localRead = deferred();
  let requests = 0;
  const response = lyricsResponse('A','Fixture artist');
  const f = fixture({initial:[ready('A')], match:() => 0,
    lyricHttp:() => ++requests === 1 ? firstSearch.promise : response,
    send:async (wire, receive) => {
      if (JSON.parse(wire).music.action === 'lyrics_read') { await localRead.promise; }
      return receive(wire);
    }
  });
  await f.controller.load();
  await f.controller.action('lyrics_online','',1);
  const viewing = f.controller.action('lyrics_view');
  await settle();
  firstSearch.resolve(response);
  await settle();
  assert.equal(requests,1);
  assert.ok(!actions(f).includes('set_lyrics'));
  localRead.resolve();
  await viewing;
  await settle();
  assert.equal(requests,2);
  assert.equal(f.lyrics.get('A').source,'LRCLIB · Fixture artist');
});

test('real composed registration is gated by exact request fsync and close ACK before Native begin',async()=>{
 let f;f=fixture({send:(wire,receive)=>{const c=JSON.parse(wire).music;if(c.action==='import_begin'){
  const plan=f.controller.view().library.import_plan,path='/app/files/hmos-music-spool/'+f.controller.activeSpool.spoolId+'/request.json';
  assert.equal(f.nodes.get(path).bytes.toString(),plan.original_import);assert.equal(f.controller.activeSpool.requestJson,plan.original_import);
  const sync=f.trace.findLastIndex(t=>t[0]==='fsync'&&t[1]===path),close=f.trace.findLastIndex(t=>t[0]==='close'&&t[1]===path),begin=f.trace.findLastIndex(t=>t[0]==='request'&&t[1]==='import_begin');
  assert.ok(sync>=0&&sync<close&&close<begin);assert.equal([...f.fds.values()].some(fd=>fd.path===path),false);
 }return receive(wire);}});f.select([audioUri(f,'durable')]);await f.controller.load();await f.controller.action('add');
 assert.equal(f.imports.length,1);assert.equal(f.controller.view().library.tracks.length,1);assert.equal(f.controller.view().spools.length,0);
});
test('write/fsync/close persistence failure never registers Native or sends audio; recover retains original content',async()=>{
 for(const op of ['write','fsync','close']){
  const f=fixture(),path='/app/files/hmos-music-spool/music-000001/request.json';f.faults.set(op+':'+path,Error('PersistUnknown'));
  f.select([audioUri(f,'failure')]);await f.controller.load();await f.controller.action('add');
  const plan=f.controller.view().library.import_plan;assert.equal(plan.phase,'unissued');assert.equal(plan.unknown,true);
  assert.equal(actions(f).includes('import_begin'),false);assert.equal(f.imports.length,0);assert.equal(f.records.length,0);
  assert.ok(f.nodes.has(path));assert.ok(f.nodes.has(path.replace('request.json','data')));
  if(op!=='write'){
   assert.equal(f.nodes.get(path).bytes.toString(),plan.original_import);f.faults.clear();await f.controller.action('retry_io');
   await f.controller.action('begin_retry');assert.equal(f.wires.at(-1),plan.original_begin);assert.equal(f.controller.view().canContinueImport,true);assert.equal(f.imports.length,0);
  }
 }
});
test('controlled fresh instance recovers durable wire before begin; explicit inspect and original begin are separate from audio continuation',async()=>{
 let f;f=fixture({fsync:p=>{if(p.endsWith('/request.json')){f.setForeground(false);f.setForeground(true);}}});
 f.select([audioUri(f,'prebegin')]);await f.controller.load();await f.controller.action('add');
 const original=f.controller.view().library.import_plan;assert.equal(actions(f).includes('import_begin'),false);assert.equal(f.imports.length,0);
 const g=fixture({restart:f.checkpoint()});await g.controller.load();assert.deepEqual(actions(g),['read']);assert.equal(g.players.length,0);
 const spool=g.controller.view().spools[0];assert.equal(spool.originalSaved,true);assert.equal(spool.canStart,false);
 await g.controller.action('spool_resume','',0,spool.spoolId);assert.equal(g.controller.view().canRetryBegin,true);assert.equal(g.imports.length,0);
 assert.equal(g.controller.view().library.import_plan.original_import,original.original_import);assert.equal(g.controller.view().library.import_plan.original_begin,original.original_begin);
 await g.controller.action('begin_retry');assert.equal(g.wires.at(-1),original.original_begin);assert.equal(g.controller.view().canContinueImport,true);assert.equal(g.imports.length,0);
 await g.controller.action('import_continue');assert.deepEqual(g.imports,[original.original_import]);assert.equal(g.records.length,1);assert.equal(g.controller.view().spools.length,0);
});
test('controlled fresh instance recovers lost begin result with original IDs/CAS and no implicit begin or FD replay',async()=>{
 for(const committed of [false,true]){
  const f=fixture({send:(wire,receive)=>{if(JSON.parse(wire).music.action==='import_begin'){if(committed)receive(wire);throw Error('LostBegin');}return receive(wire);}});
  f.select([audioUri(f,'begin')]);await f.controller.load();await f.controller.action('add');const original=f.controller.view().library.import_plan;
  const g=fixture({restart:f.checkpoint()});await g.controller.load();assert.equal(actions(g).includes('import_begin'),false);assert.equal(g.imports.length,0);
  await g.controller.action('spool_resume','',0,g.controller.view().spools[0].spoolId);
  assert.equal(g.controller.view().library.import_plan.original_import,original.original_import);assert.equal(g.controller.view().canContinueImport,committed);
  if(!committed)await g.controller.action('begin_retry');
  assert.equal(g.records.length,1);assert.deepEqual(g.records[0].request,plain(original.request));assert.equal(g.imports.length,0);
  await g.controller.action('import_continue');assert.deepEqual(g.imports,[original.original_import]);assert.equal(g.records[0].phase,'ready');
 }
});
test('controlled fresh instance inspects retained Pending/Ready and does not resend complete audio on reconciliation or finish',async()=>{
 for(const ready of [false,true]){
  const f=fixture({importFile:(wire,id,complete)=>{if(ready)complete();throw Error('LostAudioResult');}});
  f.select([audioUri(f,'retained')]);await f.controller.load();await f.controller.action('add');const original=f.controller.view().library.import_plan;
  const g=fixture({restart:f.checkpoint()});await g.controller.load();await g.controller.action('spool_resume','',0,g.controller.view().spools[0].spoolId);
  assert.equal(g.controller.view().library.import_plan.phase,ready?'ready':'pending');assert.equal(g.imports.length,0);assert.equal(g.players.length,0);
  if(!ready)await g.controller.action('import_reconcile');
  assert.equal(g.controller.view().canFinishImport,true);assert.equal(g.controller.view().library.import_plan.original_import,original.original_import);
  await g.controller.action('import_finish');assert.equal(g.imports.length,0);assert.equal(g.controller.view().spools.length,0);assert.equal(g.records.length,1);
 }
});
test('controlled fresh instance keeps unretained Pending distinct; only explicit same-wire continuation streams audio',async()=>{
 const f=fixture({importFile:(wire,id,complete,t)=>{t.bytes_retained=false;throw Error('NoRetainedAudio');}});
 f.select([audioUri(f,'pending')]);await f.controller.load();await f.controller.action('add');const original=f.controller.view().library.import_plan;
 const g=fixture({restart:f.checkpoint()});await g.controller.load();await g.controller.action('spool_resume','',0,g.controller.view().spools[0].spoolId);
 await g.controller.action('import_reconcile');assert.equal(g.controller.view().canContinueImport,true);assert.equal(g.controller.view().canFinishImport,false);assert.equal(g.imports.length,0);
 await g.controller.action('import_continue');assert.deepEqual(g.imports,[original.original_import]);assert.deepEqual(g.records[0].request,plain(original.request));
});
test('stale original CAS after pre-begin recovery is preserved on rejected retry, with no substitute import or FD replay',async()=>{
 let f;f=fixture({fsync:p=>{if(p.endsWith('/request.json')){f.setForeground(false);f.setForeground(true);}}});f.select([audioUri(f,'stale')]);
 await f.controller.load();await f.controller.action('add');const original=f.controller.view().library.import_plan;f.bump();
 const g=fixture({restart:f.checkpoint()});await g.controller.load();await g.controller.action('spool_resume','',0,g.controller.view().spools[0].spoolId);await g.controller.action('begin_retry');
 assert.equal(g.wires.at(-1),original.original_begin);assert.equal(g.imports.length,0);assert.equal(g.records.length,0);assert.equal(g.controller.view().library.import_plan.original_import,original.original_import);
 await g.controller.action('spool_start','',0,g.controller.view().spools[0].spoolId);assert.equal(g.records.length,0);assert.equal(g.imports.length,0);
});

test('explicit audio picker ticket accepts same-page foreground return and refreshes library before capture and CAS',async()=>{
 const gate=deferred(),f=fixture({picker:()=>gate.promise});f.select([audioUri(f,'picker')]);await f.controller.load();const adding=f.controller.action('add');await settle();
 f.setForeground(false);await f.controller.background();f.setForeground(true);f.controller.foreground();gate.resolve();await adding;
 assert.equal(f.controller.view().error,'');assert.equal(f.records.length,1);assert.equal(f.imports.length,1);assert.deepEqual(actions(f).slice(0,3),['read','read','import_begin']);
});
test('picker promise returning before foreground retains ticket without writes until explicit same-page foreground event',async()=>{
 const gate=deferred(),f=fixture({picker:()=>gate.promise});f.select([audioUri(f,'early')]);await f.controller.load();const adding=f.controller.action('add');await settle();
 f.setForeground(false);await f.controller.background();gate.resolve();await settle();assert.equal(f.controller.view().working,true);assert.equal(f.records.length,0);assert.equal(f.imports.length,0);assert.deepEqual(actions(f),['read']);
 f.setForeground(true);f.controller.foreground();await adding;assert.equal(f.records.length,1);assert.equal(f.controller.view().error,'');
});
test('picker refreshed CAS uses actual changed library revision while preserving target sources',async()=>{
 const gate=deferred(),f=fixture({initial:[ready('A')],picker:()=>gate.promise});f.select([audioUri(f,'fresh')]);await f.controller.load();const adding=f.controller.action('add');await settle();
 f.setForeground(false);f.bump();f.setForeground(true);f.controller.foreground();gate.resolve();await adding;
 const begin=f.wires.map(w=>JSON.parse(w).music).find(c=>c.action==='import_begin');assert.equal(begin.request.expected_revision,'2');assert.equal(f.records.length,2);
});
test('picker rebasing reports current capture errors instead of hiding them under the obsolete epoch',async()=>{
 const gate=deferred(),f=fixture({picker:()=>gate.promise});const uri=audioUri(f,'broken');f.select([uri]);await f.controller.load();const adding=f.controller.action('add');await settle();
 f.setForeground(false);f.setForeground(true);f.controller.foreground();f.faults.set('open:'+uri,Error('CapturedGrantUnavailable'));gate.resolve();await adding;
 assert.match(f.controller.view().error,/CapturedGrantUnavailable/);assert.equal(f.imports.length,0);assert.equal(f.records.length,0);
});
test('ordinary Native asynchronous work cannot borrow the authorized picker epoch exception',async()=>{
 const gate=deferred();let block=false;const f=fixture({send:async(wire,receive)=>{if(block&&JSON.parse(wire).music.action==='policy')await gate.promise;return receive(wire);}});
 await f.controller.load();block=true;const playing=f.controller.action('toggle');await settle();f.setForeground(false);f.setForeground(true);f.controller.foreground();gate.resolve();await playing;
 assert.equal(f.players.length,0);assert.equal(f.controller.view().library.unknown,true);assert.equal(f.controller.view().working,false);
});
test('disposing before picker return or while waiting for foreground cancels only that ticket and prevents music writes',async()=>{
 for(const early of [false,true]){
  const gate=deferred(),f=fixture({picker:()=>gate.promise});f.select([audioUri(f,'disposed')]);await f.controller.load();const adding=f.controller.action('add');await settle();f.setForeground(false);
  if(early){gate.resolve();await settle();}await f.controller.dispose();if(!early)gate.resolve();await adding;
  f.setForeground(true);f.controller.foreground();assert.equal(f.records.length,0);assert.equal(f.imports.length,0);assert.deepEqual(actions(f),['read']);assert.equal(f.fds.size,0);
 }
});
test('lyrics picker normal foreground return preserves whole text and rechecks original target before Store write',async()=>{
 const gate=deferred(),f=fixture({initial:[ready('A')],picker:()=>gate.promise}),text='[00:00]完整 汉字 🧪\nSecond line';f.put('content://lyrics',text,'local.lrc');f.select(['content://lyrics']);await f.controller.load();
 const importing=f.controller.action('lyrics_import','A');await settle();f.setForeground(false);f.setForeground(true);f.controller.foreground();gate.resolve();await importing;
 const command=f.wires.map(w=>JSON.parse(w).music).find(c=>c.action==='set_lyrics');assert.equal(command.lyrics,text);assert.equal(command.track_id,'A');assert.equal(f.controller.view().error,'');assert.equal(f.controller.view().lyricsText,text);
});
test('lyrics picker result received in background waits without losing full text or issuing Store writes',async()=>{
 const gate=deferred(),f=fixture({initial:[ready('A')],picker:()=>gate.promise}),text='whole lyrics';f.put('content://lyrics',text,'local.lrc');f.select(['content://lyrics']);await f.controller.load();
 const importing=f.controller.action('lyrics_import','A');await settle();f.setForeground(false);gate.resolve();await settle();assert.equal(actions(f).includes('set_lyrics'),false);assert.equal(f.controller.view().working,true);
 f.setForeground(true);f.controller.foreground();await importing;assert.equal(f.controller.view().lyricsText,text);assert.equal(f.controller.view().error,'');
});
test('changed original lyric track after picker retains full raw text with original identity/title and never writes replacement',async()=>{
 for(const change of ['retired','source']){
  const gate=deferred(),f=fixture({initial:[ready('A'),ready('B')],picker:()=>gate.promise}),text='Full raw text for A';f.put('content://lyrics',text,'local.txt');f.select(['content://lyrics']);await f.controller.load();
  const importing=f.controller.action('lyrics_import','A');await settle();f.setForeground(false);const t=f.records.find(t=>t.track_id==='A');
  if(change==='retired'){t.phase='retired';f.order.splice(f.order.indexOf('A'),1);f.setSelected('B');}else{t.sha256='0'.repeat(64);t.request.sha256=t.sha256;t.request_json=JSON.stringify({action:'music_import',music:{action:'import_file',request:t.request}});t.request_sha256=sha(t.request_json);}
  f.bump();f.setForeground(true);f.controller.foreground();gate.resolve();await importing;
  assert.equal(actions(f).includes('set_lyrics'),false);assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(f.controller.view().unsavedLyricsTrackId,'A');assert.equal(f.controller.view().unsavedLyricsTitle,'A');assert.match(f.controller.view().error,/曲目已变化/);
 }
});
test('fresh read Unknown after picker keeps whole selected lyrics and exact read retry while withholding writes',async()=>{
 const gate=deferred();let reads=0;const f=fixture({initial:[ready('A')],picker:()=>gate.promise,send:(wire,receive)=>{if(JSON.parse(wire).music.action==='read'&&++reads===2)throw Error('FreshReadUnknown');return receive(wire);}}),text='whole preserved lyrics';
 f.put('content://lyrics',text,'local.txt');f.select(['content://lyrics']);await f.controller.load();const importing=f.controller.action('lyrics_import','A');await settle();f.setForeground(false);f.setForeground(true);f.controller.foreground();gate.resolve();await importing;
 assert.equal(actions(f).includes('set_lyrics'),false);assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(f.controller.view().unsavedLyricsTrackId,'A');assert.ok(f.controller.view().library.original_read);assert.equal(f.controller.view().library.unknown,true);
});
test('rebased oversized lyrics keep complete original text and surface current write limit without any Native mutation',async()=>{
 const gate=deferred(),f=fixture({initial:[ready('A')],picker:()=>gate.promise}),text='界'.repeat(20000);f.put('content://lyrics',text,'large.txt');f.select(['content://lyrics']);await f.controller.load();
 const importing=f.controller.action('lyrics_import','A');await settle();f.setForeground(false);f.setForeground(true);f.controller.foreground();gate.resolve();await importing;
 assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(f.controller.view().unsavedLyricsTrackId,'A');assert.equal(Buffer.byteLength(text),60000);assert.match(f.controller.view().error,/完整歌词/);assert.equal(actions(f).includes('set_lyrics'),false);
});
test('cancelled audio/lyrics picker ticket performs no fresh Store read, file capture or mutation after foreground return',async()=>{
 for(const action of ['add','lyrics_import']){
  const gate=deferred(),f=fixture({initial:[ready('A')],picker:()=>gate.promise});f.select([]);await f.controller.load();const picking=f.controller.action(action,'A');await settle();
  f.setForeground(false);f.setForeground(true);f.controller.foreground();gate.resolve();await picking;
  assert.deepEqual(actions(f),['read']);assert.equal(f.imports.length,0);assert.equal(f.controller.view().spools.length,0);assert.equal(f.controller.view().error,'');assert.equal(f.fds.size,0);
 }
});

test('startup reads actual durable selection and spool metadata without CAS, player creation or autoplay',async()=>{
 const f=fixture({initial:[ready('A'),ready('B')],selected:'B'});await f.controller.load();await settle();
 assert.equal(f.controller.view().library.selected_track_id,'B');assert.equal(f.controller.view().playback.phase,'idle');
 assert.deepEqual(actions(f),['read']);assert.equal(f.players.length,0);assert.equal(f.fds.size,0);
});
test('actual Library selection is committed before file export and actual AVPlayer ACK is the only playing state',async()=>{
 const f=fixture({initial:[ready('A'),ready('B')],noPlayAck:true});await f.controller.load();await f.controller.action('select','B');await settle();
 assert.equal(f.selected,'B');assert.equal(f.controller.view().playback.phase,'prepared');assert.equal(f.controller.view().library.library_revision,'2');
 assert.deepEqual(actions(f),['read','policy','select','read','lyrics_read']);
 assert.ok(f.trace.findIndex(x=>x[0]==='request'&&x[1]==='select')<f.trace.findIndex(x=>x[0]==='export'));
 assert.ok(f.trace.findIndex(x=>x[0]==='beforePlay')<f.trace.findIndex(x=>x[0]==='fdSrc'));
 f.players[0].listeners.stateChange('playing');assert.equal(f.controller.view().playback.phase,'playing');
 await f.controller.dispose();assert.equal(f.fds.size,0);
});
test('already selected track creates no CAS and repeated same track selection retains its exact FD player',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('select','A');await settle();
 const player=f.players[0],descriptor=player.descriptor;await f.controller.action('select','A');await settle();
 assert.equal(actions(f).filter(x=>x==='select').length,0);assert.equal(f.players.length,1);assert.equal(player.descriptor,descriptor);
 await f.controller.dispose();
});
test('pure policy failure never opens a player or replaces real transport with proposed success',async()=>{
 const f=fixture({initial:[ready('A')],policy:()=>{throw Error('policy Unknown');}});await f.controller.load();await f.controller.action('toggle');
 assert.equal(f.players.length,0);assert.equal(f.controller.view().playback.phase,'idle');assert.equal(f.controller.view().canRetryRead,true);
 assert.equal(f.controller.view().library.unknown,true);
});
test('invalid row selection cannot wrap negative policy index into a different valid track',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('select','missing');
 assert.deepEqual(actions(f),['read']);assert.equal(f.players.length,0);assert.match(f.controller.view().error,/不在/);
});
test('native seek proposal reaches actual player with clamped milliseconds, pause requires actual ACK',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('select','A');await settle();
 await f.controller.action('seek','',99999);await settle();assert.ok(f.players[0].calls.some(x=>Array.isArray(x)&&x[0]==='seek'&&x[1]===9000));
 assert.equal(f.controller.view().playback.positionMs,9000);await f.controller.action('toggle');await settle();
 assert.equal(f.controller.view().playback.phase,'paused');assert.ok(f.players[0].calls.includes('pause'));await f.controller.dispose();
});
test('previous and next use actual Native policy and durable selected CAS; EOF also admits the new stable track',async()=>{
 const f=fixture({initial:[ready('A'),ready('B')]});await f.controller.load();await f.controller.action('select','A');await settle();
 await f.controller.action('next');await settle();assert.equal(f.selected,'B');assert.equal(f.controller.view().playback.trackId,'B');
 await f.controller.action('previous');await settle();assert.equal(f.selected,'A');
 f.players.at(-1).listeners.stateChange('completed');await settle();assert.equal(f.selected,'B');assert.equal(f.controller.view().playback.trackId,'B');
 assert.equal(f.trace.filter(x=>x[0]==='beforePlay').length,4);await f.controller.dispose();
});
test('reorder and removal of another track keep the current source FD and playing position',async()=>{
 const f=fixture({initial:[ready('A'),ready('B'),ready('C')]});await f.controller.load();await f.controller.action('select','B');await settle();
 const p=f.players[0],d=p.descriptor;p.listeners.timeUpdate(2500);await f.controller.reorder(['C','B','A']);await settle();
 assert.equal(f.players.length,1);assert.equal(p.descriptor,d);assert.equal(f.controller.view().playback.positionMs,2500);
 await f.controller.action('remove','A');await settle();assert.equal(f.players.length,1);assert.equal(f.selected,'B');assert.equal(f.controller.view().playback.phase,'playing');
 await f.controller.dispose();
});
test('removing current track closes old AVPlayer and FD before opening persisted replacement; last removal stops',async()=>{
 const f=fixture({initial:[ready('A'),ready('B')]});await f.controller.load();await f.controller.action('select','A');await settle();
 const first=f.players[0];await f.controller.action('remove','A');await settle();assert.ok(first.calls.includes('release'));assert.equal(f.selected,'B');
 assert.equal(f.controller.view().playback.trackId,'B');assert.equal(f.controller.view().playback.phase,'playing');
 await f.controller.action('remove','B');await settle();assert.equal(f.selected,'');assert.equal(f.controller.view().playback.phase,'idle');assert.equal(f.fds.size,0);
});
test('whole multi-file batch uses captured grants, unique requests and releases spools only after matching Ready',async()=>{
 const f=fixture();f.select([audioUri(f,'one'),audioUri(f,'two',Buffer.alloc(71,9))]);await f.controller.load();await f.controller.action('add');
 assert.equal(f.imports.length,2);assert.equal(f.records.length,2);assert.equal(new Set(f.records.map(x=>x.import_operation)).size,2);
 assert.equal(f.controller.view().library.tracks.length,2);assert.equal(f.controller.view().spools.length,0);assert.equal(f.fds.size,0);assert.equal(f.players.length,0);
 const original=f.imports[0],id=f.records[0].track_id;assert.equal(JSON.parse(original).music.request.track_id,id);
 assert.ok(f.trace.some(x=>x[0]==='fsync'&&x[1].endsWith('/request.json')));assert.ok(f.records.every(x=>x.bytes_retained&&x.phase==='ready'));
});
test('Unknown first import stops batch and preserves complete source, exact original request and plan',async()=>{
 const f=fixture({importFile:()=>{throw Error('FD import Unknown');}});f.select([audioUri(f,'one'),audioUri(f,'two')]);
 await f.controller.load();await f.controller.action('add');const state=f.controller.view();
 assert.equal(f.imports.length,1);assert.equal(f.records.length,1);assert.equal(state.library.import_plan.unknown,true);assert.equal(state.spools.length,1);
 assert.equal(state.canContinueImport,false);assert.equal(state.canInspectImport,true);assert.equal(state.canFinishImport,false);
 const dir='/app/files/hmos-music-spool/'+state.spools[0].spoolId;assert.equal(f.nodes.get(dir+'/request.json').bytes.toString(),f.imports[0]);assert.ok(f.nodes.has(dir+'/data'));
 await f.controller.action('add');assert.equal(f.imports.length,1);assert.equal(f.records.length,1);
});
test('explicit inspect then reconcile qualifies retained complete audio before separate finish, without FD replay',async()=>{
 const f=fixture({importFile:()=>{throw Error('lost after bytes retained');}});f.select([audioUri(f,'one')]);await f.controller.load();await f.controller.action('add');
 const original=f.imports[0];await f.controller.action('import_inspect');assert.equal(f.controller.view().library.import_plan.phase,'pending');
 await f.controller.action('import_reconcile');assert.equal(f.controller.view().canFinishImport,true);assert.equal(f.imports.length,1);assert.equal(f.imports[0],original);
 assert.equal(f.controller.view().spools.length,1);await f.controller.action('import_finish');assert.equal(f.controller.view().spools.length,0);assert.equal(f.controller.view().library.tracks.length,1);
});
test('Ready spool release failure keeps original cleanup identity; explicit finish retry uses same qualified receipt',async()=>{
 const f=fixture();f.select([audioUri(f,'one')]);await f.controller.load();f.faults.set('unlink:/app/files/hmos-music-spool/music-000001/data',Error('release rejected'));
 await f.controller.action('add');assert.equal(f.controller.view().canFinishImport,true);assert.equal(f.controller.view().spools.length,0);assert.equal(f.imports.length,1);assert.ok(f.nodes.has('/app/files/hmos-music-spool/music-000001/data'));
 f.faults.clear();await f.controller.action('import_finish');assert.equal(f.controller.view().spools.length,0);assert.equal(f.imports.length,1);
});
test('recovered blank sidecar lists all matching actual Pending choices; explicit selection inspects its original literal only',async()=>{
 const bytes=Buffer.alloc(64,7),r=request('pending-A','0');r.name='same.wav';r.sha256=sha(bytes);const a=track(r,'1','pending');
 const s=request('pending-B','0');s.name=r.name;s.sha256=r.sha256;const b=track(s,'1','pending');
 const f=fixture({initial:[a,b]});const spool=await f.spool(r.name,bytes);await f.controller.load();const state=f.controller.view();
 assert.equal(state.spools[0].canStart,false);assert.deepEqual(Array.from(state.spools[0].choices,x=>x.trackId),['pending-A','pending-B']);
 await f.controller.action('spool_resume','',0,spool.id);assert.equal(f.controller.view().library.import_plan,undefined);assert.match(f.controller.view().error,/明确选择/);
 await f.controller.action('spool_resume','pending-B',0,spool.id);assert.equal(f.controller.view().library.import_plan.request.track_id,'pending-B');
 assert.equal(f.controller.view().library.import_plan.original_import,b.request_json);assert.equal(f.imports.length,0);assert.equal(f.controller.view().canContinueImport,true);
 await f.controller.action('import_continue');assert.equal(f.imports[0],b.request_json);assert.equal(f.records.find(t=>t.track_id==='pending-A').phase,'pending');
});
test('recovered persisted request always inspects exact literal and never permits fresh start or guessed ID',async()=>{
 const bytes=Buffer.alloc(64,7),r=request('pending-A','0');r.name='same.wav';r.sha256=sha(bytes);const a=track(r,'1','pending');
 const f=fixture({initial:[a]});const spool=await f.spool(r.name,bytes,a.request_json);await f.controller.load();
 assert.equal(f.controller.view().spools[0].originalSaved,true);assert.equal(f.controller.view().spools[0].canStart,false);
 await f.controller.action('spool_start','',0,spool.id);assert.equal(actions(f).filter(x=>x==='import_begin').length,0);
 await f.controller.action('spool_resume','invented',0,spool.id);assert.equal(f.controller.view().library.import_plan.original_import,a.request_json);assert.equal(f.imports.length,0);
});
test('only recovered unissued cache with no Pending match permits explicit new start',async()=>{
 const f=fixture(),spool=await f.spool();await f.controller.load();assert.equal(f.controller.view().spools[0].canStart,true);
 await f.controller.action('spool_start','',0,spool.id);assert.equal(f.records.length,1);assert.equal(f.imports.length,1);assert.equal(f.controller.view().spools.length,0);
});
test('fixed mutation Unknown blocks new writes and explicit retry reuses same operation bytes',async()=>{
 let lost=true;const f=fixture({initial:[ready('A'),ready('B')],send:(wire,receive)=>{
  const c=JSON.parse(wire).music;if(c.action==='reorder'&&lost){lost=false;receive(wire);throw Error('write ACK lost');}return receive(wire);}});
 await f.controller.load();await f.controller.reorder(['B','A']);const original=f.controller.view().library.original_mutation;
 assert.equal(f.controller.view().canRetryMutation,true);assert.equal(f.controller.view().canDiscardKnownMutation,false);
 await f.controller.action('lyrics_toggle');assert.equal(actions(f).filter(x=>x==='show_lyrics').length,0);
 await f.controller.action('mutation_retry');assert.equal(f.wires.filter(w=>JSON.parse(w).music.action==='reorder').every(w=>w===original),true);
 assert.deepEqual(Array.from(f.controller.view().library.order),['B','A']);assert.equal(f.controller.view().library.unknown,false);
});
test('known no-write retains fixed operation and allows explicit discard, while full lyrics text remains recoverable',async()=>{
 const f=fixture({initial:[ready('A')],send:(wire,receive)=>JSON.parse(wire).music.action==='set_lyrics'?JSON.stringify({ok:false,error:'conflict',effect:'not_committed',receipt_revision:''}):receive(wire)});
 const text='complete 汉字\nlocal lyrics';f.put('content://lyrics',text,'local.lrc');f.select(['content://lyrics']);await f.controller.load();
 await f.controller.action('lyrics_import','A');assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(f.controller.view().canDiscardKnownMutation,true);
 await f.controller.action('mutation_discard_known');assert.equal(f.controller.view().library.original_mutation,'');assert.equal(f.controller.view().unsavedLyrics,text);
});
test('oversized lyrics are fully captured and retained unsaved without cropping or dispatching native write',async()=>{
 const f=fixture({initial:[ready('A')]}),text='汉'.repeat(20000);f.put('content://lyrics',text,'large.lrc');f.select(['content://lyrics']);await f.controller.load();await f.controller.action('lyrics_import','A');
 assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(actions(f).includes('set_lyrics'),false);assert.equal(Buffer.byteLength(f.controller.view().unsavedLyrics),60000);
});
test('Rust parsed lyric lines are cached once; live player positions compute footer without Store reads per callback',async()=>{
 const initial=ready('A'),text='[00:01]First\n[00:03]Second';initial.lyrics_byte_length=String(Buffer.byteLength(text));initial.lyric_source='local.lrc';
 const f=fixture({initial:[initial],show:true});f.lyrics.set('A',{text,source:'local.lrc',lines:[{time_ms:'1000',text:'First'},{time_ms:'3000',text:'Second'}],untimed:false});
 await f.controller.load();await f.controller.action('select','A');await settle();const before=f.wires.length;
 for(let i=0;i<100;i++)f.players[0].listeners.timeUpdate(3500+i);assert.equal(f.wires.length,before);assert.equal(f.controller.view().footerText,'Second');
 await f.controller.action('toggle');await settle();assert.equal(f.controller.view().footerText,'');await f.controller.action('lyrics_view','A');assert.equal(f.controller.view().lyricsText,text);assert.equal(f.controller.view().lyricsOpen,true);
 await f.controller.action('lyrics_close');assert.equal(f.controller.view().lyricsOpen,false);await f.controller.dispose();
});
test('foreground loss invalidates late selected acknowledgement even after returning; no new player is opened',async()=>{
 const gate=deferred();const f=fixture({initial:[ready('A'),ready('B')],send:async(wire,receive)=>{
  if(JSON.parse(wire).music.action==='select'){const r=receive(wire);await gate.promise;return r;}return receive(wire);}});
 await f.controller.load();const pending=f.controller.action('select','B');await settle();f.setForeground(false);await f.controller.background();f.setForeground(true);f.controller.foreground();gate.resolve();await pending;await settle();
 assert.equal(f.players.length,0);assert.equal(f.controller.view().library.unknown,true);assert.equal(f.controller.view().canRetryMutation,true);
});
test('background pauses real player and foreground never automatically restarts it',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('select','A');await settle();f.setForeground(false);await f.controller.background();
 assert.ok(f.players[0].calls.includes('pause'));assert.equal(f.controller.view().playback.background,true);f.setForeground(true);f.controller.foreground();await settle();
 assert.equal(f.players[0].calls.filter(x=>x==='play').length,1);await f.controller.action('toggle');await settle();assert.equal(f.players[0].calls.filter(x=>x==='play').length,2);await f.controller.dispose();
});
test('original player release failure retains actual FD and explicit close retry frees only that resource',async()=>{
 let fail=true;const f=fixture({initial:[ready('A')],release:()=>{if(fail)throw Error('release Unknown');}});await f.controller.load();await f.controller.action('select','A');await settle();
 const descriptor=f.players[0].descriptor;await f.controller.action('retry_close');assert.equal(f.controller.view().playback.phase,'cleanup_failed');assert.ok(f.fds.has(descriptor.fd));
 fail=false;await f.controller.action('retry_close');assert.equal(f.controller.view().playback.phase,'idle');assert.equal(f.fds.size,0);
});
test('music requests remain in its independent action/host contract and never create idea drafts or business mutations',async()=>{
 const f=fixture();f.select([audioUri(f,'one')]);await f.controller.load();await f.controller.action('add');await f.controller.action('toggle');await settle();
 for(const wire of f.wires.concat(f.imports)){const c=JSON.parse(wire);assert.ok(['music','music_import'].includes(c.action));assert.equal('draft_id'in c,false);assert.equal('card_id'in c,false);}
 await f.controller.dispose();
});
test('idle controls permit empty-library add and confirmed selected first toggle without startup player or CAS',async()=>{
 const empty=fixture();await empty.controller.load();assert.equal(empty.controller.view().controlsEnabled,true);assert.equal(empty.controller.view().canWrite,true);
 const f=fixture({initial:[ready('A')]});await f.controller.load();assert.equal(f.controller.view().controlsEnabled,true);assert.equal(f.players.length,0);
 await f.controller.action('toggle');await settle();assert.equal(f.controller.view().playback.phase,'playing');assert.equal(actions(f).filter(x=>x==='select').length,0);await f.controller.dispose();
});
test('lyrics toggle applies explicit target and repeated same target creates no extra native mutation',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('lyrics_toggle','',1);assert.equal(f.controller.view().library.show_lyrics,true);
 await f.controller.action('lyrics_toggle','',1);assert.equal(actions(f).filter(x=>x==='show_lyrics').length,1);await f.controller.action('lyrics_toggle','',0);assert.equal(f.controller.view().library.show_lyrics,false);
 await f.controller.action('lyrics_toggle','',7);assert.equal(actions(f).filter(x=>x==='show_lyrics').length,2);
});
test('lyrics read Unknown cannot prevent explicit pause of already owned playing player',async()=>{
 const f=fixture({initial:[ready('A')],send:(wire,receive)=>{if(JSON.parse(wire).music.action==='lyrics_read')throw Error('lyrics Unknown');return receive(wire);}});
 await f.controller.load();await f.controller.action('select','A');await settle();assert.equal(f.controller.view().library.unknown,true);assert.equal(f.controller.view().playback.phase,'playing');
 assert.equal(f.controller.view().canWrite,false);assert.equal(f.controller.view().controlsEnabled,true);const policies=actions(f).filter(x=>x==='policy').length;
 await f.controller.action('toggle');await settle();assert.equal(f.controller.view().playback.phase,'paused');assert.ok(f.players[0].calls.includes('pause'));assert.equal(actions(f).filter(x=>x==='policy').length,policies);await f.controller.dispose();
});
test('other mutation Unknown cannot block explicit pause and held lyrics remain viewable',async()=>{
 const initial=ready('A'),text='full local lyrics';initial.lyric_source='local.lrc';initial.lyrics_byte_length=String(Buffer.byteLength(text));
 const f=fixture({initial:[initial],send:(wire,receive)=>{const r=receive(wire);return JSON.parse(wire).music.action==='show_lyrics'?'malformed reply':r;}});
 f.lyrics.set('A',{text,source:'local.lrc',lines:[],untimed:true});await f.controller.load();await f.controller.action('select','A');await settle();
 await f.controller.action('lyrics_toggle','',1);assert.equal(f.controller.view().library.unknown,true);await f.controller.action('lyrics_view','A');assert.equal(f.controller.view().lyricsText,text);
 assert.equal(f.controller.view().lyricsOpen,true);await f.controller.action('toggle');await settle();assert.equal(f.controller.view().playback.phase,'paused');await f.controller.dispose();
});
test('media exclusivity requires actual pause ACK and rejects player pause failure or missing ACK',async()=>{
 const f=fixture({initial:[ready('A')]});await f.controller.load();await f.controller.action('select','A');await settle();await f.controller.pauseForMedia();assert.equal(f.controller.view().playback.phase,'paused');await f.controller.dispose();
 const g=fixture({initial:[ready('A')],pause:()=>{throw Error('pause failed');}});await g.controller.load();await g.controller.action('select','A');await settle();await assert.rejects(g.controller.pauseForMedia(),/未确认暂停/);assert.equal(g.controller.view().playback.phase,'failed');await g.controller.dispose();
 const h=fixture({initial:[ready('A')],noPauseAck:true});await h.controller.load();await h.controller.action('select','A');await settle();await assert.rejects(h.controller.pauseForMedia(),/未确认暂停/);assert.equal(h.controller.view().playback.phase,'playing');await h.controller.dispose();
});
test('full snapshot recovered after lost removal ACK retires original owned player without autoplaying replacement',async()=>{
 let lost=true;const f=fixture({initial:[ready('A'),ready('B')],send:(wire,receive)=>{const r=receive(wire);if(JSON.parse(wire).music.action==='remove'&&lost){lost=false;throw Error('removal ACK lost');}return r;}});
 await f.controller.load();await f.controller.action('select','A');await settle();const p=f.players[0];await f.controller.action('remove','A');assert.equal(f.controller.view().playback.phase,'playing');
 await f.controller.action('mutation_retry');await settle();assert.equal(f.selected,'B');assert.equal(f.controller.view().playback.phase,'idle');assert.ok(p.calls.includes('release'));assert.equal(f.players.length,1);assert.equal(f.fds.size,0);
});
test('removal committed but refresh read lost closes retired source only after exact original read is qualified',async()=>{
 let removed=false,lost=true;const f=fixture({initial:[ready('A'),ready('B')],send:(wire,receive)=>{const c=JSON.parse(wire).music;
  if(c.action==='read'&&removed&&lost){lost=false;throw Error('fresh snapshot lost');}const r=receive(wire);if(c.action==='remove')removed=true;return r;}});
 await f.controller.load();await f.controller.action('select','A');await settle();await f.controller.action('remove','A');assert.equal(f.controller.view().canRetryRead,true);assert.equal(f.controller.view().playback.phase,'playing');
 await f.controller.action('read_retry');await settle();assert.equal(f.controller.view().playback.phase,'idle');assert.equal(f.players.length,1);assert.equal(f.fds.size,0);
});
test('footer matches Flutter before first timestamp, empty timed line, untimed first line and known empty lyrics',async()=>{
 const timed=ready('A'),text='[00:01]First\n[00:03]';timed.lyric_source='local.lrc';timed.lyrics_byte_length=String(Buffer.byteLength(text));
 const f=fixture({initial:[timed],show:true});f.lyrics.set('A',{text,source:'local.lrc',lines:[{time_ms:'1000',text:'First'},{time_ms:'3000',text:''}],untimed:false});
 await f.controller.load();await f.controller.action('select','A');await settle();assert.equal(f.controller.view().footerText,'♪ A');f.players[0].listeners.timeUpdate(3500);assert.equal(f.controller.view().footerText,'♪');await f.controller.dispose();
 const raw=ready('A'),plainText='  First line\nSecond line';raw.lyric_source='local.txt';raw.lyrics_byte_length=String(Buffer.byteLength(plainText));
 const g=fixture({initial:[raw],show:true});g.lyrics.set('A',{text:plainText,source:'local.txt',lines:[],untimed:true});await g.controller.load();await g.controller.action('select','A');await settle();assert.equal(g.controller.view().footerText,'First line');assert.equal(g.controller.view().footerStatus,'无时间轴');await g.controller.dispose();
 const h=fixture({initial:[ready('A')],show:true});await h.controller.load();await h.controller.action('select','A');await settle();assert.equal(h.controller.view().footerText,'♪ A');assert.equal(h.controller.view().footerStatus,'暂无歌词');await h.controller.dispose();
});
test('viewing other track full lyrics does not replace current track cached footer timeline',async()=>{
 const a=ready('A'),b=ready('B');for(const t of [a,b]){t.lyric_source='local.lrc';t.lyrics_byte_length='1';}
 const f=fixture({initial:[a,b],show:true});f.lyrics.set('A',{text:'A',source:'local.lrc',lines:[{time_ms:'0',text:'playing A'}],untimed:false});f.lyrics.set('B',{text:'B',source:'local.lrc',lines:[],untimed:true});
 await f.controller.load();await f.controller.action('select','A');await settle();await f.controller.action('lyrics_view','B');assert.equal(f.controller.view().lyricsText,'B');assert.equal(f.controller.view().footerText,'playing A');await f.controller.dispose();
});
test('explicit unissued begin retry preserves original operation and CAS after lost registration response',async()=>{
 for(const committed of [false,true]){
  let lost=true;const f=fixture({send:(wire,receive)=>{if(JSON.parse(wire).music.action==='import_begin'&&lost){lost=false;if(committed)receive(wire);throw Error('registration Unknown');}return receive(wire);}});
  f.select([audioUri(f,'one')]);await f.controller.load();await f.controller.action('add');assert.equal(f.controller.view().canRetryBegin,true);assert.equal(f.imports.length,0);
  const original=f.controller.view().library.import_plan.original_begin;await f.controller.action('begin_retry');assert.equal(f.controller.view().canContinueImport,true);
  const begins=f.wires.filter(w=>JSON.parse(w).music.action==='import_begin');assert.equal(begins.length,2);assert.equal(begins.every(w=>w===original),true);assert.equal(f.records.length,1);assert.equal(f.imports.length,0);
 }
});
test('unsaved whole lyrics belong only to original track; another viewer does not consume or relabel them',async()=>{
 const f=fixture({initial:[ready('A'),ready('B')]}),text='B'.repeat(60000);f.put('content://lyrics',text,'B.lrc');f.select(['content://lyrics']);
 await f.controller.load();await f.controller.action('lyrics_import','B');assert.equal(f.controller.view().unsavedLyrics,text);assert.equal(f.controller.view().lyricsTitle,'B');assert.equal(f.controller.view().unsavedLyricsTrackId,'B');assert.equal(f.controller.view().unsavedLyricsTitle,'B');
 await f.controller.action('lyrics_view','A');assert.equal(f.controller.view().lyricsTitle,'A');assert.equal(f.controller.view().unsavedLyrics,'');assert.equal(f.controller.view().unsavedLyricsTrackId,'B');assert.equal(f.controller.view().unsavedLyricsTitle,'B');
 assert.ok(f.wires.some(w=>{const c=JSON.parse(w).music;return c.action==='lyrics_read'&&c.track_id==='A';}));
 await f.controller.action('lyrics_view','B');assert.equal(f.controller.view().lyricsTitle,'B');assert.equal(f.controller.view().unsavedLyrics,text);
});
test('actual complete Store-produced 16+2 pages reach coordinator without fabricated entries, player opens or startup writes',async()=>{
 const fs=require('node:fs'),path=require('node:path'),bytes=fs.readFileSync(path.resolve(__dirname,'../reports/ui-source/v29/music-store-fixture.json'));
 assert.equal(sha(bytes),'da6d8df4f50f59555a4064ab29c9b302ce29b85a843deb03f2f5c9eb0d83b9b2');const real=JSON.parse(bytes);
 const f=fixture({send:wire=>{const c=JSON.parse(wire).music;assert.equal(c.action,'read');assert.equal(c.limit,16);
  if(c.after==='')return JSON.stringify(real.read_pages[0]);assert.equal(c.after,real.read_pages[0].music.next_after);return JSON.stringify(real.read_pages[1]);}});
 await f.controller.load();const state=f.controller.view();assert.equal(state.library.records.length,18);assert.equal(state.library.tracks.length,2);assert.equal(state.library.unknown,false);
 assert.deepEqual(plain(state.library.records),real.read_pages.flatMap(p=>p.music.tracks));assert.equal(f.players.length,0);assert.equal(f.fds.size,0);assert.equal(f.imports.length,0);
});
test('partially removed Ready source retains exact release handle through retry_io and never reappears as complete import source',async()=>{
 const f=fixture(),dir='/app/files/hmos-music-spool/music-000001';f.select([audioUri(f,'one')]);await f.controller.load();
 f.faults.set('unlink:'+dir+'/metadata.json',Error('metadata cleanup Unknown'));await f.controller.action('add');const original=f.controller.activeSpool;
 assert.equal(f.controller.view().canFinishImport,true);assert.equal(f.nodes.has(dir+'/data'),false);assert.ok(f.nodes.has(dir+'/metadata.json'));assert.equal(f.controller.view().spools.length,0);
 await f.controller.action('retry_io');assert.equal(f.controller.activeSpool,original);assert.equal(f.controller.files.entries.get(original.spoolId).value,original);assert.equal(f.controller.view().spools.length,0);
 f.faults.clear();await f.controller.action('import_finish');assert.equal(f.controller.view().library.import_plan,undefined);assert.equal(f.nodes.has(dir),false);assert.equal(f.imports.length,1);assert.equal(f.controller.view().library.tracks.length,1);
});
