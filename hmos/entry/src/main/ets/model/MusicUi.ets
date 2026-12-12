import { MusicLibraryView } from './MusicLibrary';
import { MusicPlaybackView } from './MusicPlayback';
import { MusicLyricOption } from './MusicLyricsSearch';

export class MusicLyricsSearchView {
  title: string = '';
  artist: string = '';
  phase: string = 'idle';
  canApply: boolean = false;
  options: MusicLyricOption[] = [];
}

export class MusicRecoveryChoice {
  trackId: string = '';
  title: string = '';
  phase: string = '';
}
export class MusicSpoolView {
  spoolId: string = '';
  name: string = '';
  byteLength: string = '0';
  originalSaved: boolean = false;
  choices: MusicRecoveryChoice[] = [];
  canStart: boolean = false;
}
export class MusicUiView {
  library: MusicLibraryView = new MusicLibraryView();
  playback: MusicPlaybackView = new MusicPlaybackView();
  seekToken: string = '';
  seekPositionMs: number = 0;
  spools: MusicSpoolView[] = [];
  working: boolean = false;
  error: string = '';
  notice: string = '';
  controlsEnabled: boolean = false;
  coverUri: string = '';
  canWrite: boolean = false;
  supportsFolderSelection: boolean = false;
  canInspectImport: boolean = false;
  canContinueImport: boolean = false;
  canReconcileImport: boolean = false;
  canFinishImport: boolean = false;
  canRetryBegin: boolean = false;
  canRetryRead: boolean = false;
  canRetryMutation: boolean = false;
  canDiscardKnownMutation: boolean = false;
  diagnostics: string[] = [];
  lyricsOpen: boolean = false;
  lyricsLoading: boolean = false;
  lyricsFeedback: string = '';
  canRetryLyrics: boolean = false;
  lyricsSearch: MusicLyricsSearchView | undefined = undefined;
  lyricsText: string = '';
  lyricsTitle: string = '';
  lyricsSource: string = '';
  lyricsUntimed: boolean = false;
  unsavedLyrics: string = '';
  unsavedLyricsTrackId: string = '';
  unsavedLyricsTitle: string = '';
  footerText: string = '';
  footerStatus: '' | '无时间轴' | '暂无歌词' | '尚未读取到歌词' = '';
}
export interface MusicUiCallbacks {
  action: (action: string, trackId: string, value: number, spoolId: string) => void;
  seek?: (token: string, value: number, commit: boolean) => void;
  cancelSeek?: (token: string) => void;
  reorder: (trackIds: string[]) => void;
}
