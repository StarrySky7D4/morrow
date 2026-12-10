import { nextGeneration, validGeneration } from './EditorDraft';

export class FontChoice {
  family: string = '';
  asset: string = '';
  name: string = '';
}

export interface FontRecord {
  choice: FontChoice;
  revision: string;
}

export interface FontReply {
  ok: boolean;
  error: string;
  effect: string;
  receipt_revision: string;
  font?: FontRecord;
}

export type FontStatus = 'unloaded' | 'ready' | 'read-failed' | 'unavailable' | 'failed' | 'unknown';

export class FontView {
  choice: FontChoice = new FontChoice();
  revision: string = '0';
  family: string = '';
  status: FontStatus = 'unloaded';
  busy: boolean = false;
  canChange: boolean = false;
}

interface FontPort {
  send: (request: string) => Promise<FontReply>;
  loadAsset: (asset: string) => Promise<void>;
  operation: () => string;
}

interface SaveRequest {
  operation: string;
  expected_revision: string;
  choice: FontChoice;
}

interface FontEnvelope {
  action: string;
  font: SaveRequest;
}

class PendingFontSave {
  request: SaveRequest;
  wire: string;

  constructor(request: SaveRequest) {
    this.request = request;
    const envelope: FontEnvelope = { action: 'font_save', font: request };
    this.wire = JSON.stringify(envelope);
  }
}

// Match Flutter's UTF-8 limits, rejecting invalid UTF-16 before transport.
function preferenceText(value: string, budget: number): boolean {
  if (typeof value !== 'string' || value.length > budget || /[\u0000-\u001f\u007f-\u009f]/.test(value)) {
    return false;
  }
  let bytes = 0;
  for (let i = 0; i < value.length; i++) {
    const unit = value.charCodeAt(i);
    if (unit >= 0xd800 && unit <= 0xdbff) {
      const low = value.charCodeAt(++i);
      if (!(low >= 0xdc00 && low <= 0xdfff)) { return false; }
      bytes += 4;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return false;
    } else {
      bytes += unit <= 0x7f ? 1 : unit <= 0x7ff ? 2 : 3;
    }
  }
  return bytes <= budget;
}

export function validFontAsset(value: string): boolean {
  return typeof value === 'string' && value.length === 64 && /^[0-9a-f]+$/.test(value);
}

export function validFontFamily(value: string): boolean {
  return preferenceText(value, 128) && value === value.trim();
}

export function checkedFontChoice(value: FontChoice): FontChoice {
  if (!value || !validFontFamily(value.family) ||
    !preferenceText(value.name, 255) || (value.asset !== '' && !validFontAsset(value.asset)) ||
    (value.asset ? value.family !== '' || value.name === '' : value.name !== '')) {
    throw new Error('Invalid font choice');
  }
  const choice = new FontChoice();
  choice.family = value.family;
  choice.asset = value.asset;
  choice.name = value.name;
  return choice;
}

export function resolvedFontFamily(choice: FontChoice): string {
  return choice.asset ? 'MorrowFont_' + choice.asset : choice.family;
}

function sameChoice(a: FontChoice, b: FontChoice): boolean {
  return a.family === b.family && a.asset === b.asset && a.name === b.name;
}

function fontRecord(reply: FontReply): FontRecord {
  if (!reply || reply.ok !== true || reply.error !== '' || !reply.font || !validGeneration(reply.font.revision)) {
    throw new Error('Invalid native font reply');
  }
  const choice = checkedFontChoice(reply.font.choice);
  if (reply.font.revision === '0' && !sameChoice(choice, new FontChoice())) {
    throw new Error('Invalid absent font record');
  }
  return { choice, revision: reply.font.revision };
}

function revisionAtLeast(value: string, expected: string): boolean {
  return value.length > expected.length || value.length === expected.length && value >= expected;
}

// One instance per application files directory. The existing native workbench
// serializes Store calls. This owner also covers picker/loader waits and retains
// the literal of any issued save whose outcome has not been observed.
export class FontWorkbench {
  private current: FontRecord = { choice: new FontChoice(), revision: '0' };
  private family: string = '';
  private status: FontStatus = 'unloaded';
  private busy: boolean = false;
  private pending: PendingFontSave | undefined;
  private port: FontPort;
  private listeners: Set<() => void> = new Set<() => void>();

  constructor(port: FontPort) {
    this.port = port;
  }

  subscribe(listener: () => void): () => void {
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  private setBusy(busy: boolean): void {
    this.busy = busy;
    for (const listener of this.listeners) {
      // A view can detach during notification. It does not own this operation.
      try { listener(); } catch (_) {}
    }
  }

  view(): FontView {
    const view = new FontView();
    view.choice = checkedFontChoice(this.current.choice);
    view.revision = this.current.revision;
    view.family = this.family;
    view.status = this.pending ? 'unknown' : this.status;
    view.busy = this.busy;
    view.canChange = !this.busy && !this.pending &&
      (this.status === 'ready' || this.status === 'unavailable' || this.status === 'failed');
    return view;
  }

  private async activate(record: FontRecord, owns: () => boolean): Promise<void> {
    let available = true;
    if (record.choice.asset) {
      try {
        await this.port.loadAsset(record.choice.asset);
      } catch (_) {
        available = false;
      }
    }
    if (!owns()) { return; }
    this.current = record;
    this.family = available ? resolvedFontFamily(record.choice) : '';
    this.status = available ? 'ready' : 'unavailable';
  }

  async restore(owns: () => boolean): Promise<void> {
    if (this.busy || this.pending || !owns()) { return; }
    this.setBusy(true);
    try {
      const reply = await this.port.send('{"action":"font_read"}');
      if (!owns()) { return; }
      if (reply.effect !== 'not_committed' || reply.receipt_revision !== '') {
        throw new Error('Invalid font read acknowledgement');
      }
      await this.activate(fontRecord(reply), owns);
    } catch (_) {
      if (owns()) { this.status = 'read-failed'; }
    } finally {
      this.setBusy(false);
    }
  }

  async change(choose: () => Promise<FontChoice | undefined>, owns: () => boolean): Promise<void> {
    if (!this.view().canChange || !owns()) { return; }
    this.setBusy(true);
    try {
      const selected = await choose();
      if (!selected || !owns()) { return; }
      const choice = checkedFontChoice(selected);
      const revision = this.current.revision;
      if (choice.asset) {
        await this.port.loadAsset(choice.asset);
        if (!owns()) { return; }
      }
      if (revision !== '0' && sameChoice(choice, this.current.choice)) {
        this.family = resolvedFontFamily(choice);
        this.status = 'ready';
        return;
      }
      nextGeneration(revision);
      const operation = this.port.operation();
      if (!/^[A-Za-z0-9_.-]{1,128}$/.test(operation) || operation.startsWith('morrow-host-')) {
        throw new Error('Invalid font operation');
      }
      const pending = new PendingFontSave({ operation, expected_revision: revision, choice });
      this.pending = pending;
      await this.sendPending(pending, owns);
    } catch (_) {
      if (!this.pending && owns()) { this.status = 'failed'; }
    } finally {
      this.setBusy(false);
    }
  }

  async retry(owns: () => boolean): Promise<void> {
    const pending = this.pending;
    if (!pending || this.busy || !owns()) { return; }
    this.setBusy(true);
    try {
      await this.sendPending(pending, owns);
    } catch (_) {
      // Keep the issued request until an exact acknowledgement can be observed.
    } finally {
      this.setBusy(false);
    }
  }

  private async sendPending(pending: PendingFontSave, owns: () => boolean): Promise<void> {
    const reply = await this.port.send(pending.wire);
    if (!owns()) { return; }
    if (reply.ok === false && reply.effect === 'not_committed' &&
      typeof reply.error === 'string' && reply.error.length > 0 && reply.receipt_revision === '') {
      this.pending = undefined;
      this.status = 'read-failed';
      return;
    }
    const record = fontRecord(reply);
    const revision = nextGeneration(pending.request.expected_revision);
    if (reply.effect !== 'committed' || reply.receipt_revision !== revision || !revisionAtLeast(record.revision, revision) ||
      record.revision === revision && !sameChoice(record.choice, pending.request.choice)) {
      throw new Error('Unconfirmed font save');
    }
    await this.activate(record, owns);
    if (owns()) { this.pending = undefined; }
  }
}
