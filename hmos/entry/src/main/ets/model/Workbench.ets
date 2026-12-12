import native from 'libmorrow.so';
import { util } from '@kit.ArkTS';
import { DraftRecord } from './EditorDraft';
import { DraftHistoryReply } from './DraftHistory';
import { HandoffReply } from './DraftHandoffRecovery';
import { SaveRecoveryReply } from './EditorSaveRecovery';
import { MarkdownDoc, MarkdownImageSpan } from './Markdown';
import { AssetView, ImportRequest, ImportRecord, ImportDecision } from './Attachments';
import { readWorkspace, WorkspaceProjection } from './WorkspaceCatalog';
import { LibraryBackupAppearance, SavedAppearanceSnapshot, WindowsAppearanceProfile } from './LibraryAppearance';
export interface TaskView { id: string; text: string; completion: number; }
export interface CardView {
  id: string; revision: string; source: string; title: string; description: string;
  icon?: number; color?: number;
  created_at_unix_ms?: string;
  content_kind?: string;
  format_version?: number;
  hypothesis: string; conclusion: string; category: string; stage: string;
  favorite: boolean; deleted: boolean; deleted_at: string; tasks: TaskView[]; assets: AssetView[];
}
export class Command {
  action: string = 'list'; path: string = ''; operation: string = ''; id: string = '';
  source: string = ''; title: string = ''; description: string = ''; hypothesis: string = '';
  conclusion: string = ''; todos: string = ''; category: string = ''; stage: string = ''; task_id: string = '';
  text: string = ''; flag: boolean = false; now_ms: string = '';
  order: string[] = [];
  section: string = '概览'; filter: string = '全部'; sort: string = '最近添加';
  query_scope?: string;
  draft_id: string = ''; generation: string = '';
  draft_operation: string = ''; attachment_id: string = '';
  draft_request_sha256?: string;
  import_request?: ImportRequest;
}
export interface WorkspaceQueryReply {
  operation: string;
  failure?: string;
}
export interface Reply {
  ok: boolean; error: string; cards: CardView[]; ids: string[]; drafts: DraftRecord[]; receipt_revision: string; profile: string; effect: string;
  markdown: MarkdownDoc; paste_text: string;
  markdown_image_spans?: MarkdownImageSpan[];
  imports: ImportRecord[];
  draft_history?: DraftHistoryReply;
  handoff_recovery?: HandoffReply;
  editor_recovery?: SaveRecoveryReply;
  import_decisions?: ImportDecision[];
  import_decision_next_after?: string;
  workspace?: WorkspaceProjection;
  query?: WorkspaceQueryReply;
  library_scope?: string;
  library_appearance?: WindowsAppearanceProfile;
  appearance_snapshot?: SavedAppearanceSnapshot;
}
interface WorkspaceOpenCommand { action: string; path: string; }
interface WorkspaceCardCommand { action: string; id: string; }
// Single admission owner. No implicit mutation retry; native database work runs
// off the UI thread. The caller owns each immutable serialized proposal.
class Workbench {
  private tail: Promise<void> = Promise.resolve();
  private workspaceMode: boolean = false;
  private libraryScope: string = '';
  private queue<T>(operation: () => Promise<T>): Promise<T> {
    const result: Promise<T> = this.tail.then(operation);
    this.tail = result.then((): void => {}, (): void => {}); return result;
  }
  private async readReply(serialized: string): Promise<Reply> {
    return JSON.parse(await native.request(serialized)) as Reply;
  }
  send(serialized: string): Promise<Reply> {
    return this.queue(async (): Promise<Reply> => {
      const command = JSON.parse(serialized) as Command;
      if (command.action === 'open') {
        const open: WorkspaceOpenCommand = { action: 'workspace_open', path: command.path };
        const result = await this.readReply(JSON.stringify(open));
        this.workspaceMode = result.ok || result.error === 'AlreadyOpen';
        this.libraryScope = this.workspaceMode ? result.library_scope ?? '' : '';
        if (!result.ok) { return result; }
      } else if (!this.workspaceMode || command.action !== 'list') {
        const result = await this.readReply(serialized);
        if (command.action === 'close' && result.ok) { this.workspaceMode = false; this.libraryScope = ''; }
        return result;
      } else if (command.id) {
        const read: WorkspaceCardCommand = { action: 'workspace_card', id: command.id };
        return this.readReply(JSON.stringify(read));
      }
      const result = await readWorkspace(util.generateRandomUUID(true), (wire: string): Promise<Reply> => this.readReply(wire));
      result.library_scope = this.libraryScope;
      return result;
    });
  }
  private requireScope(scope?: string): void {
    if (scope !== undefined && (!this.workspaceMode || scope !== this.libraryScope)) {
      throw new Error('PluginFileLibraryChanged');
    }
  }
  sendRaw(serialized: string, scope?: string, admit?: () => boolean): Promise<string> {
    return this.queue((): Promise<string> => {
      this.requireScope(scope);
      if (admit && !admit()) { throw new Error('WorkbenchRequestCancelled'); }
      return native.request(serialized);
    });
  }
  sendChangesPage(serialized: string, scope: string, submission: string, admit: () => boolean,
    started: () => void): Promise<string> {
    return this.queue((): Promise<string> => {
      this.requireScope(scope);
      if (!admit()) { throw new Error('WorkbenchRequestCancelled'); }
      const reply = native.requestChangesPage(serialized, submission);
      started();
      return reply;
    });
  }
  stopChangesPage(scope: string, submission: string): boolean {
    this.requireScope(scope);
    return native.stopChangesPage(submission);
  }
  importFd(serialized: string, fd: number, scope?: string): Promise<string> {
    return this.queue((): Promise<string> => {
      this.requireScope(scope);
      return native.importFile(serialized, fd);
    });
  }
  exportFd(serialized: string, fd: number): Promise<string> { return this.queue((): Promise<string> => native.exportFile(serialized, fd)); }
  exportLibrarySnapshot(appearance: LibraryBackupAppearance, fd: number): Promise<string> {
    const request = new Command();
    request.action = 'library_backup_snapshot'; request.id = appearance.scope;
    const serialized = JSON.stringify(request);
    return this.queue((): Promise<string> => native.librarySnapshot(serialized, fd, appearance.raw));
  }
}
export const workbench: Workbench = new Workbench();
