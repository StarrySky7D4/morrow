import { ColorWheel } from './ColorWheel';
import { CompassColor, hexFromHsv, hsvFromHex, parseCompassHex } from '../model/ColorCompass';
import { accessibility } from '@kit.AccessibilityKit';
import { inputMethod } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MarkdownDoc, MarkdownPreviewCoordinator, MarkdownAttachment, collectMarkdownImages, resolveMarkdownImage } from '../model/Markdown';
import { MarkdownPreview } from './MarkdownPreview';
import { AttachmentImagePreview } from './AttachmentImagePreview';
import { AttachmentPdfPreview, pdfPageControlsHeight } from './AttachmentPdfPreview';
import { AttachmentDocxPreview } from './AttachmentDocxPreview';
import { AttachmentXlsxPreview } from './AttachmentXlsxPreview';
import { AttachmentMediaPreview, createAttachmentPlayer } from './AttachmentMediaPreview';
import { AttachmentPlayback, PlaybackSource, PlaybackView } from '../model/AttachmentPlayback';
import { MusicWorkbench } from '../model/MusicWorkbench';
import { MusicLyricsSearchView, MusicUiCallbacks, MusicUiView } from '../model/MusicUi';
import { MusicPanelContent } from './MusicPanel';
import { ActionMenuEntry } from './ActionMenuEntry';
import { SurfaceInteraction } from './SurfaceInteraction';
import { MusicFooterContent, LyricsDialogContent } from './MusicFooter';
import { MusicLyricsSearchDialog } from './MusicLyricsSearchDialog';
import { AttachmentOpen, AttachmentOpenState, AttachmentOpenView, attachmentOpenBlocked } from '../model/AttachmentOpen';
import { AttachmentFullscreen, AttachmentScreenAwake, AttachmentScreenWriter, FullscreenView, FullscreenWindow,
  createAttachmentScreenWriter, createFullscreenWindow } from '../model/AttachmentFullscreen';
import { AttachmentImportSelection, AttachmentImportBoundary, AttachmentImportIdentity, AttachmentImportReceipt,
  AttachmentImportSelectionState, attachmentImportTitle } from '../model/AttachmentImportSelection';
import { ImageReadTarget, ImageLease, VerifiedImageView, VerifiedImages } from '../model/VerifiedImages';
import { insertPasteChecked, samePasteTarget } from '../model/EditorPaste';
import { draftImageLink, rebindDraftImages } from '../model/DraftImageReferences';
import { EditorFieldPolicy, editorFieldLimit } from '../model/EditorFieldPolicy';
import { EditorInputPolicy } from '../model/EditorInputPolicy';
import { editorInputHash } from '../model/EditorInputHash';
import { EditorDirectInput, EditorDirectInputProposal } from '../model/EditorDirectInput';
import { EditorTodos } from './EditorTodos';
import { EditorTextField } from './EditorTextField';
import { RestoreDocumentSelection } from '../model/DocumentSelection';
import { StyledSelectField, StyledSelectOption } from './StyledSelectField';
import { componentDragBounds, ReorderLine, ReorderPreview } from './ReorderUi';
import { EditorViewLease } from './EditorViewLease';
import { SettingsPageTransition } from './SettingsPageTransition';
import { SettingsDestination } from './SettingsDestination';
import { SettingsGlassPanel } from './SettingsGlassPanel';
import { AppearanceSlider } from './AppearanceSlider';
import { AppearancePreview } from './AppearancePreview';
import { CollapsiblePanel } from './CollapsiblePanel';
import { WorkspaceSideFaces } from './WorkspaceSideFaces';
import { EditorTodosStatus } from '../model/EditorTodos';
import { ClipboardFormat, ClipboardInput, ClipboardSnapshot, ClipboardSource } from '../model/ClipboardInput';
import { ClipboardPaste, ClipboardPasteAttachment, ClipboardPastePlan, ClipboardPasteBoundary,
  ClipboardPasteIdentity, ClipboardPasteReceipt, ClipboardPasteResult } from '../model/ClipboardPaste';
import { writeLocalPlainText } from '../model/PlainClipboard';
import { DraftReviewRetirement } from '../model/DraftReviewRetirement';
import { uiText } from '../model/UiStrings';
import { resolveUiLocale, uiLanguageChoices, uiLanguageNames } from '../model/UiLocale';
import { preferences } from '@kit.ArkData';
import { AppearanceSnapshot, InputAppearance, MaterialChoice, TipItem, TipTexts, alpha, mix, contrast, onAccent, themeTint, visualStyles, visualStyleLabels,
  styleRadiusScale, reliefFrame, resolveMaterial, normalizeMaterials, canFollow, blockedMaterialSources, materialFollowChain, materialPreset,
  materialModes, summaryMaterialId, summaryMaterialIds,
  defaultDailyTipIds, maxTipItems, tipComponentIds, tipCompletion } from '../model/Appearance';
import { workspaceTipItems, replaceWorkspaceTips, moveTipItem, moveTipRelative, tipTextOverflow } from '../model/WorkspaceTips';
import { WorkspaceTipEditor } from './WorkspaceTipEditor';
import { CardBadgePaint, cardBadgePaint, cardGlyph } from '../model/CardAppearance';
import { cardCreationMillis, defaultCardColor } from '../model/CardDefaults';
import { CardCreationTime } from './CardCreationTime';
import { RotatingTip } from './RotatingTip';
import { AppearancePreferences, AppearancePreferenceView, appearancePreferenceStatus, appearancePreferenceName,
  appearancePreferenceKey, decodeAppearancePreferences, encodeAppearancePreferences, validateAppearanceCandidate } from '../model/AppearancePreferences';
import { FontChoice, FontView, validFontFamily } from '../model/FontWorkbench';
import { FontFiles, applicationFontFiles, readSystemFontFamilies } from '../model/FontFiles';
import { ThemeEntry, ThemePresentation, ThemeTokens, ThemeView, ThemeWorkbench } from '../model/ThemeWorkbench';
import { ThemeArtwork } from './ThemeArtwork';
import { PluginLibrary } from './PluginLibrary';
import { BuiltinPluginTools } from './BuiltinPluginTools';
import { readBuiltinState } from '../model/BuiltinPluginWorkbench';
import { IoPanelStyle } from './IoSettingsGroup';
import { LibraryProtection, libraryProtectionNotice } from './LibraryProtection';
import { PluginCardTasks } from './PluginCardTasks';
import { OnlineTextureSource, ResolvedTexture, TextureSelection, TextureSource, onlineTexture,
  textureAssetName } from '../model/TextureSource';
import { TextureFiles } from '../model/TextureFiles';
import { TextureVideo, TextureVideoEvents, TextureVideoView } from '../model/TextureVideo';
import { TextureBackdrop } from './TextureBackdrop';
import { CanvasBackdrop } from './CanvasBackdrop';
import { canvasLiquidRadius, DialogRefractionLight, dialogRefractionSourceId, RefractionMotion } from '../model/CanvasRefraction';
import { PlatformTextureVideo } from './PlatformTextureVideo';
import { TextureLinkDialog } from './TextureLinkDialog';
import { StudioDialogLayer } from './StudioDialogLayer';
import { SurfaceRelief } from './SurfaceRelief';
import { VisualStyleSwatch } from './VisualStyleSwatch';
import { StyledInputFrame } from './StyledInputFrame';
import { TaskAddInput } from './TaskAddInput';
import { StyledCheckbox } from './StyledCheckbox';
import { StyledSwitch } from './StyledSwitch';
import { GlassShadows } from './GlassShadows';
import { GlassBorderPaint, GlassMaterialRim, GlassMaterialAnimator, GlassPaint, GlassPaintScene, GlassShadowPaint,
  blendGlassPaint, blendInputAppearance } from './GlassMaterialMotion';
import { RecessedGlassRelief } from './RecessedGlassRelief';
import { AmbientBackdrop, IdeaOrb, GlassRim, PaperBackdrop } from './StudioArtwork';
import { common, wantConstant } from '@kit.AbilityKit';
import { LazyVWaterFlowLayout, LazyVWaterFlowLayoutAttribute,
  AnimatorResult, ColorMetrics, curves, FrameCallback, LengthMetrics, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { util } from '@kit.ArkTS';
import native from 'libmorrow.so';
import { CardView, Command, Reply, TaskView, workbench } from '../model/Workbench';
import { LibraryBackupAppearance, windowsAppearanceSeed } from '../model/LibraryAppearance';
import { CardDeletion, confirmedCardDeletion, deletionUndoRemaining } from '../model/CardDeletion';
import { CodexLink, CodexLinkRequest, CodexProposal, CodexReferenceChoice, CodexTurn, canReviewCodexOriginal } from '../model/CodexAssist';
import { CodexAttachmentPage, readCodexAttachment } from '../model/CodexAttachment';
import { CodexHistory } from '../model/CodexHistory';
import { CodexWorkspace } from '../model/CodexWorkspace';
import { CardChangesWatch } from '../model/CardChangesWatch';
import { PluginWorkbench } from '../model/PluginWorkbench';
import { CodexAssistant } from './CodexAssistant';
import { HardwareKeyboard } from './HardwareKeyboard';
import { mergeWorkspaceCard } from '../model/WorkspaceCatalog';
import { CardDataSource, WorkspaceCard } from '../model/CardDataSource';
import { FavoriteMark } from './FavoriteMark';
import { cardAttachmentLabel, cardCoverKey, cardCoverTargets, firstCardImage } from '../model/CardAttachments';
import { CardDragBounds, CardDragPoint, CardOrderPreferences, DragInsertion, cardDragScrollDelta, cardDropSide,
  cardOrderPage, dragPayloadMatches, moveRelative } from '../model/CardOrder';
import { ATTACHMENT_EXPORT_LIMIT, AttachmentFiles, PreparedAttachment, VerifiedPreview, AttachmentRecoveryDiagnostic, ExportDestinationError,
  AttachmentPreparationError, ClipboardConversion, FileStreamReply } from '../model/AttachmentFiles';
import { AssetView, ImportRecord, ImportCommand, attachmentKind, attachmentSize, attachmentIcon, attachmentDetails,
  attachmentPreviewKind, attachmentPreviewable, selectedImport, sameImport, storedAssetView, ImportDecision, ImportDecisionCommand,
  ImportDecisionIntent, sameImportDecision, validImportDecision } from '../model/Attachments';
import { QueryConditions, QueryCoordinator, QueryFailure, QueryState } from '../model/QueryCoordinator';
import { Values as DraftValues, TextValue as DraftTextValue, DraftScope, DraftRecord,
  AssetSelection, StoredAsset, EditorDraftCoordinator, DraftSaveFailure, copyValues, copyText, copyScope, sameValues, nextGeneration,
  validateRecord, validGeneration, sameForkLink, copyRecord } from '../model/EditorDraft';
import { EditorDraftForkCoordinator } from '../model/EditorDraftFork';
import { DraftHistoryCommand, DraftHistoryPage, DraftHistoryRow, copyHistoryProof, validDraftHistoryPage,
  DraftArchiveAttempt, sameRetirement, historyWithArchive, sameDraftHistoryProof, matchesRetiredDraft } from '../model/DraftHistory';
import { HandoffDetail, HandoffOperationRejected, HandoffPage, HandoffRecoveryCommand, HandoffRow, HandoffStep, handoffActionLabel,
  handoffActionPrompt, handoffResult, handoffStatusLabel, handoffSteps, validateHandoffDetail,
  validateHandoffPage } from '../model/DraftHandoffRecovery';
import { SaveRecoveryCommand, SaveRecoveryDetail, SaveRecoveryPage, SaveRecoveryRow, SaveRecoveryStep, saveRecoveryActionLabel,
  saveRecoveryResult, saveRecoveryStatusLabel, saveRecoverySteps, validateSaveRecoveryDetail,
  validateSaveRecoveryPage } from '../model/EditorSaveRecovery';
import { EditorBusinessFields, EditorBusinessSubmission } from '../model/EditorBusiness';
import { EditorBusinessSessionCoordinator, EditorBusinessSessionHooks, EditorBusinessSessionReply, EditorBusinessSessionOwnerHooks,
  EditorIntentView, EditorIntentProof, sameEditorIntentProof } from '../model/EditorBusinessSession';
import { EditorBusinessHandoffCoordinator, EditorBusinessHandoffHooks, EditorBusinessHandoffReply } from '../model/EditorBusinessHandoff';
import { EditorBusinessRecoveryCoordinator, EditorBusinessRecoveryReady } from '../model/EditorBusinessRecovery';

class BusinessEditorBinding {
  parent: EditorDraftCoordinator | undefined;
  liveDraft: EditorDraftCoordinator;
  identity: string;
  owner: string;
  epoch: number;
  values: DraftValues;
  publication: DraftRecord;
  constructor(parent: EditorDraftCoordinator | undefined, identity: string, owner: string, epoch: number,
    values: DraftValues, publication: DraftRecord, liveDraft?: EditorDraftCoordinator) {
    if (!parent && !liveDraft) { throw new Error('Business editor needs a real current writer'); }
    this.parent = parent; this.liveDraft = liveDraft ?? parent!; this.identity = identity; this.owner = owner;
    this.epoch = epoch; this.values = copyValues(values); this.publication = publication;
  }
}

class CardDrag {
  card: CardView;
  token: string;
  revision: number;
  nonce: string;
  constructor(card: CardView, token: string, revision: number, nonce: string) {
    this.card = card; this.token = token; this.revision = revision; this.nonce = nonce;
  }
}
interface SettingsSliderOptions {
  min?: number;
  step?: number;
  compact?: boolean;
  tight?: boolean;
  save?: boolean;
  fullPane?: boolean;
  acceptInput?: () => boolean;
}
interface RawForkRetirementIdentity { operation_id: string; }
interface RawForkRetirementCommand { fork_retirement: RawForkRetirementIdentity; }
interface BodyPreviewPress { owner: string; source: SourceType; value: DraftTextValue; }
interface BodyPasteCaretEcho { owner: string; target: DraftTextValue; caret: number; }
interface TodoPasteFocus { owner: string; revision: number; intent: number; }
interface EditorFieldFocus { owner: string; name: string; }
interface PaneFocusOrigin { id: string; library: string; route: string; keyboard?: boolean; fallback?: string; }
interface AttachmentFocusOrigin { id: string; sourceCurrent: () => boolean; closedEpoch?: number; }
type ColorCompassTarget = 'theme' | 'solid' | 'canvas' | 'material';
interface ColorCompassSession { target: ColorCompassTarget; route: string; material: string; }
type StudioDialogKind = '' | 'drafts' | 'editor' | 'detail' | 'attachment' | 'import-decisions' |
  'lyrics' | 'lyrics-search' | 'texture' | 'color-compass' | 'task-rename' | 'task-confirmation';
enum StudioDialogStage { Primary, TaskRename, Attachment, ImportDecisions, Lyrics, LyricsSearch, Texture, ColorCompass }
class AfterLayoutFrame extends FrameCallback {
  private readonly restore: () => void;
  constructor(restore: () => void) { super(); this.restore = restore; }
  onFrame(_time: number): void {}
  onIdle(_time: number): void { this.restore(); }
}
interface DetailTaskInput { incarnation: number; taskId: string; source: string; text: string; composing: boolean; }
interface TaskConfirmation {
  command: Command;
  card: CardView;
  owner: string;
  epoch: number;
  taskText: string;
}
interface TaskRenameForm {
  fieldId: string;
  token: string;
  buttonPrefix: string;
  value: () => string;
  editable: () => boolean;
  canSave: () => boolean;
  change: (text: string, preview?: PreviewText) => void;
  focus: () => void;
  save: () => void;
}
interface SavedTaskDrag {
  card: CardView;
  task: TaskView;
  owner: string;
  epoch: number;
  nonce: string;
  point?: CardDragPoint;
}

interface CardCreationQuery {
  library: string;
  queryEpoch: number;
  section: string;
  filter: string;
  search: string;
  draftId: string;
}

interface ProjectMove {
  operation: string;
  library: string;
  section: string;
  queryEpoch: number;
  editorEpoch: number;
  id: string;
  revision: string;
  title: string;
  expires: number;
}

interface QuickCaptureRequest extends CardCreationQuery {
  input: string;
  title: string;
  epoch: number;
}


@Component
struct WorkspaceCardSlot {
  @ObjectLink value: WorkspaceCard;
  @BuilderParam content: (card: CardView, placement: WorkspaceCard) => void;
  build() {
    // Keep the outer page/id node through sorting. Recreate only a revised
    // card's presentation so event handlers also receive the current CAS data.
    ForEach([this.value.card], (card: CardView) => {
      this.content(card, this.value)
    }, (card: CardView) => card.revision)
  }
}

@Component
struct WorkspaceQueryProgress {
  @Prop accent: string = '';
  @Prop @Watch('updateMotion') animate: boolean = false;
  @State private segmentX: number = 34;
  private animator: AnimatorResult | undefined = undefined;

  aboutToAppear(): void { this.updateMotion(); }
  aboutToDisappear(): void { this.stopMotion(); }

  private stopMotion(): void {
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* The view has already detached. */ }
    }
  }

  private updateMotion(): void {
    this.stopMotion();
    this.segmentX = 34;
    if (!this.animate) { return; }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 1500, easing: 'linear', delay: 0, begin: -32, end: 100,
        fill: 'none', direction: 'normal', iterations: -1
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.animator === animator) { this.segmentX = value; }
      };
      animator.play();
    } catch (_) { this.stopMotion(); }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row().width(32).height(4).backgroundColor(this.accent).borderRadius(2).translate({ x: this.segmentX })
    }.width(100).height(4).backgroundColor(alpha(this.accent, .18)).borderRadius(2).clip(true)
      .accessibilityLevel('no')
  }
}

@Component
struct ExperimentNumber {
  @ObjectLink placement: WorkspaceCard;
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop accent: string = '';
  build() {
    Text('EXP ' + (this.placement.index + 1).toString().padStart(2, '0'))
      .fontFamily(this.fontFamily).fontSize(11).letterSpacing(2).fontColor(this.accent)
      .id('experiment-number:' + this.placement.card.id)
  }
}

@Entry
@Component
struct Index {
  @State @Watch('workspaceContentChanged') cards: CardView[] = [];
  @State @Watch('workspaceSelectionChanged') section: string = '概览';
  @State @Watch('workspaceConditionsChanged') search: string = '';
  @State searchComposing: boolean = false;
  @State queryIds: string[] = [];
  @State queryPhase: string = 'idle';
  @State queryRefreshing: boolean = false;
  @State queryTerminal: boolean = false;
  @State queryCapacity: boolean = false;
  @State selected: string = '';
  @State @Watch('updateMarkdown') detailId: string = '';
  @State orderRevision: number = 0;
  @State orderWorking: boolean = false;
  @State orderError: string = '';
  @State dragSource: string = '';
  @State private cardInsertion: DragInsertion | undefined = undefined;
  private heldCard: CardDrag | undefined = undefined;
  private cardDragPoint: CardDragPoint | undefined = undefined;
  private cardDragTimer: number = -1;
  private visibleCardNodes: Map<string, WorkspaceCard> = new Map();
  @State private workspaceCoverViews: VerifiedImageView[] = [];
  private workspaceCovers: VerifiedImages | undefined = undefined;
  private workspaceCoverTimer: number = -1;
  @State @Watch('clearCorrectedTitleError') title: string = '';
  @State private editorTitleErrorOwner: string = '';
  @State @Watch('updateMarkdown') description: string = '';
  @State hypothesis: string = '';
  @State conclusion: string = '';
  @State category: string = '灵感';
  @State taskText: string = '';
  @State taskEditId: string = '';
  @State taskRenameOwner: string = '';
  @State private taskRenameFocused: boolean = false;
  private taskRenameSource: string = '';
  @State taskRenameText: string = '';
  @State private detailTaskCard: string = '';
  @State private detailPluginCard: string = '';
  @State private detailTaskStage: string = '';
  @State private detailTaskAdd: DetailTaskInput | undefined = undefined;
  @State private detailTaskRename: DetailTaskInput | undefined = undefined;
  @State private taskConfirmation: TaskConfirmation | undefined = undefined;
  private detailTaskIncarnation: number = 0;
  private taskRenameFocus: string = '';
  private savedTaskDrag: SavedTaskDrag | undefined = undefined;
  @State private savedTaskInsertion: DragInsertion | undefined = undefined;
  private savedTaskDragTimer: number = -1;
  private visibleSavedTaskRows: Set<string> = new Set();
  @State fieldCountLabels: string[] = ['', '', '', '', '', ''];
  @State fieldValidationWorking: boolean = false;
  private fieldPolicy: EditorFieldPolicy = new EditorFieldPolicy((request: string): Promise<string> => native.editorField(request));
  private fieldCountEpochs: Map<string, number> = new Map();
  private editorInputEpoch: number = 0;
  private inputRevisions: Map<string, number> = new Map();
  @State inputRulesRevision: number = 0;
  @State inputRulesMessage: string = '';
  @State todoInputValue: DraftTextValue = new DraftTextValue();
  @State todoInputRevision: number = 0;
  @State todoBusinessReady: boolean = false;
  @State todoFormatPending: boolean = false;
  private inputPolicy: EditorInputPolicy = new EditorInputPolicy((request: string): Promise<string> => native.editorInput(request), editorInputHash);
  private directInput: EditorDirectInput = new EditorDirectInput({
    isCurrent: (owner: string, key: string, revision: number, value: DraftTextValue): boolean => this.directInputCurrent(owner, key, revision, value),
    format: (field: string, oldValue: DraftTextValue, newValue: DraftTextValue, owned: () => boolean) => this.inputPolicy.format(field, oldValue, newValue, owned),
    apply: (proposal: EditorDirectInputProposal, owned: () => boolean): number | undefined => this.applyDirectInput(proposal, owned),
    changed: (): void => this.directInputChanged()
  });
  private taskRenameValue: DraftTextValue = new DraftTextValue();
  @State dirty: boolean = false;
  @State busy: boolean = false;
  @State ready: boolean = false;
  @State private libraryScope: string = '';
  private codexWorkspace?: CodexWorkspace;
  private changesWatch?: CardChangesWatch;
  @State message: string = '';
  @State private deleteNotice: CardDeletion | null = null;
  private deleteNoticeTimer: number = -1;
  private submittedProjectMove?: ProjectMove;
  @State private projectNotice: ProjectMove | null = null;
  private projectNoticeTimer: number = -1;
  @State private undoTimes: string[] = [];
  private undoExpiryTimer: number = -1;
  @State @Watch('revokeTextureRoute') private codexFace: boolean = false;
  @State private codexInitial: CodexLinkRequest | null = null;
  @State private codexDropHovered: boolean = false;
  @State @Watch('updateMarkdown') editorOpen: boolean = false;
  private editorTitleFocusOwner: string = '';
  @State editorFieldFocus: EditorFieldFocus | null = null;
  private workbenchFocusedId: string = '';
  private paneFocusOrigin: PaneFocusOrigin | undefined = undefined;
  private settingsReturnFocus: PaneFocusOrigin | undefined = undefined;
  @State keyboardMenuAnchor: string = '';
  @State selectFieldMenu: string = '';
  @State @Watch('fontSettingsOpenChanged') settingsOpen: boolean = false;
  @State settingsTransitionBusy: boolean = false;
  @State private builtinWritable: boolean = false;
  @State private builtinConfiguring: boolean = false;
  @State private settingsPaneVisible: boolean = false;
  @State dark: boolean = false;
  @State glassOpacity: number = 76;
  @State radius: number = 20;
  @State viewportWidth: number = 440;
  @State viewportHeight: number = 676;
  @State contentWidth: number = 416;
  @State private heroContentHeight: number = 0;
  @State @Watch('workspaceSelectionChanged') filter: string = '全部';
  @State @Watch('workspaceConditionsChanged') sort: string = '默认顺序';
  @State capture: string = '';
  @State captureComposing: boolean = false;
  @State quickCapturePhase: string = '';
  private captureEpoch: number = 0;
  private captureRequest: QuickCaptureRequest | undefined = undefined;
  private workspaceSelectionEpoch: number = 0;
  private creationQuery: CardCreationQuery | undefined = undefined;
  @State @Watch('revokeTextureRoute') showAppearance: boolean = true;
  @State sidebarExpanded: boolean = true;
  @State sidebarHeight: number = 0;
  @State hoveredSection: string = '';
  @State pending: string = '';
  @State businessWorking: boolean = false;
  @State businessStatus: string = '';
  @State businessIntents: EditorIntentView[] = [];
  @State businessListError: string = '';
  @State businessNext: string = '';
  private businessSession: EditorBusinessSessionCoordinator | undefined = undefined;
  private businessBinding: BusinessEditorBinding | undefined = undefined;
  private ownedTodosBaseline: EditorBusinessSessionCoordinator | undefined = undefined;
  private businessRecoveryIdentity: string = '';
  private businessRecovery: EditorBusinessRecoveryCoordinator | undefined = undefined;
  private businessRecoverySession: EditorBusinessSessionCoordinator | undefined = undefined;
  private editorOpenIdentity: string = '';
  private editorBusinessMode: string = 'edit';
  private businessHandoff: EditorBusinessHandoffCoordinator | undefined = undefined;
  private businessHandoffCloseOperation: string = '';
  private businessCloseExact: boolean = false;
  @State draftStatus: string = '';
  // The coordinator is not observable. Undefined means settled, an empty string
  // blocks submission, and a frozen request also exposes the recovery buttons.
  @State private pendingDraftWrite: string | undefined = undefined;
  @State draftRecords: DraftRecord[] = [];
  private draftListEpoch: number = 0;
  @State draftsOpen: boolean = false;
  @State draftsReturnToWorkbench: boolean = false;
  @State draftWorking: boolean = false;
  @State @Watch('reviewChanged') draftReview: DraftRecord | undefined = undefined;
  @State private previewReviewBody: boolean = false;
  @State private draftReviewRetirements: DraftReviewRetirement[] = [];
  @State draftActionBusy: boolean = false;
  @State draftDrawerStatus: string = '';
  @State draftHistoryOpen: boolean = false;
  @State draftHistoryPage: DraftHistoryPage | undefined = undefined;
  @State draftHistorySelected: DraftHistoryRow | undefined = undefined;
  @State draftHistoryRecord: DraftRecord | undefined = undefined;
  @State draftHistoryBlocked: boolean = false;
  @State draftHistoryCursor: string = '';
  @State draftHistoryNotice: string = '';
  @State private draftHistoryPending: DraftArchiveAttempt[] = [];
  @State private draftHistoryStale: boolean = false;
  @State handoffRecoveryOpen: boolean = false;
  @State handoffRecoveryPage: HandoffPage | undefined = undefined;
  @State handoffRecoveryDetail: HandoffDetail | undefined = undefined;
  @State handoffRecoveryAfter: string = '';
  @State handoffRecoveryNotice: string = '';
  @State handoffRecoveryReadRequired: boolean = false;
  @State saveRecoveryOpen: boolean = false;
  @State saveRecoveryPage: SaveRecoveryPage | undefined = undefined;
  @State saveRecoveryDetail: SaveRecoveryDetail | undefined = undefined;
  @State saveRecoveryAfter: string = '';
  @State saveRecoveryNotice: string = '';
  @State saveRecoveryReadRequired: boolean = false;
  @State importDecisionOpen: boolean = false;
  @State importDecisionBusy: boolean = false;
  @State importDecisions: ImportDecision[] = [];
  @State importDecisionAfter: string = '';
  @State importDecisionNotice: string = '';
  @State attachmentWorking: boolean = false;
  @State attachmentSelectionState: AttachmentImportSelectionState = { phase: 'idle', busy: false, total: 0, started: 0, selected: 0, retained: 0, error: '' };
  private attachmentSelection: AttachmentImportSelection | undefined = undefined;
  private attachmentEditEpoch: number = 0;
  private attachmentEditorIdentity: string = '';
  private attachmentEditingValues: string = '';
  @State editorAssets: AssetView[] = [];
  @State importRecords: ImportRecord[] = [];
  @State pendingSpools: PreparedAttachment[] = [];
  @State attachmentDiagnostics: AttachmentRecoveryDiagnostic[] = [];
  private attachmentFiles: AttachmentFiles | undefined = undefined;
  @State attachmentPending: string = '';
  @State attachmentPreview: VerifiedPreview | undefined = undefined;
  @State attachmentPreviewOpen: boolean = false;
  @State attachmentPreviewLoading: boolean = false;
  @State @Watch('updateAttachmentScreen') attachmentPreviewFailure: string = '';
  @State attachmentPreviewKind: string = 'image';
  @State attachmentPreviewTitle: string = '';
  @State private attachmentPreviewFrameHeight: number = -1;
  @State attachmentPreviewClosing: boolean = false;
  @State mediaFullscreen: boolean = false;
  @State fullscreenState: FullscreenView = new FullscreenView();
  private fullscreen: AttachmentFullscreen = new AttachmentFullscreen(
    (): Promise<FullscreenWindow> => createFullscreenWindow(this.getUIContext().getHostContext() as common.UIAbilityContext),
    window.Orientation.LANDSCAPE, (): void => {
      if (this.pageAlive) { this.fullscreenState = this.fullscreen.view(); this.mediaFullscreen = this.fullscreenState.active; }
    });
  @State @Watch('updateAttachmentScreen') mediaView: PlaybackView = new PlaybackView();
  private attachmentScreen: AttachmentScreenAwake = new AttachmentScreenAwake(
    (): Promise<AttachmentScreenWriter> => createAttachmentScreenWriter(this.getUIContext().getHostContext() as common.UIAbilityContext),
    (message: string): void => { hilog.warn(0x0000, 'Morrow', 'Could not update video screen wake state: %{public}s', message); });
  private mediaPlayback: AttachmentPlayback = new AttachmentPlayback(createAttachmentPlayer,
    (): void => {
      if (this.pageAlive) {
        const prior = this.mediaView.phase; this.mediaView = this.mediaPlayback.view();
        if (this.mediaView.phase === 'failed' && prior !== 'failed') { this.exitMediaFullscreen(); }
      }
    });
  @StorageLink('hmos-foreground') @Watch('foregroundChanged') foreground: boolean = true;
  @StorageProp('hmos-system-language') @Watch('systemLanguageChanged') systemLanguage: string = 'en';
  @State musicView: MusicUiView = new MusicUiView();
  @State private musicDraggingFrom: string = '';
  @State lyricsSearchExitView: MusicLyricsSearchView | undefined = undefined;
  private readonly inactiveLyricsSearch = new MusicLyricsSearchView();
  private music: MusicWorkbench | undefined = undefined;
  private musicPage: string = util.generateRandomUUID(true);
  private musicEpoch: number = 0;
  private mediaToggleWorking: boolean = false;
  private musicCallbacks: MusicUiCallbacks = {
    action: (action: string, trackId: string, value: number, spoolId: string): void => { this.musicAction(action, trackId, value, spoolId); },
    seek: (token: string, value: number, commit: boolean): void => {
      if (this.pageAlive && this.foreground) { this.music?.seek(token, value, commit); }
    },
    cancelSeek: (token: string): void => { this.music?.cancelSeek(token); },
    reorder: (trackIds: string[]): void => { this.musicReorder(trackIds); }
  };
  @State fileOpenState: AttachmentOpenState = new AttachmentOpenState();
  private fileOpen: AttachmentOpen | undefined = undefined;
  private attachmentPreviewEpoch: number = 0;
  private attachmentPreviewFallback: (() => Promise<void>) | undefined = undefined;
  private attachmentPreviewSource: (() => boolean) | undefined = undefined;
  private attachmentFocusOrigin: AttachmentFocusOrigin | undefined = undefined;
  @State previewCleanupPending: boolean = false;
  @State previewCleanupWorking: boolean = false;
  @State draftConflict: boolean = false;
  @State draftRetiring: boolean = false;
  @State draftRetirementUnknown: boolean = false;
  @State draftRetiredIdentity: string = '';
  private retirementInput: Map<string, string> = new Map();
  private draftRetirement: string = '';
  private submittedRaw: DraftValues | undefined = undefined;
  private submittedInputEpoch: number = -1;
  private submittedEditor: string = '';
  private submittedDraft: EditorDraftCoordinator | undefined = undefined;
  private submittedTodoRevision: number = -1;
  private submittedEditorTask: boolean = false;
  private submittedRename: DraftTextValue | undefined = undefined;
  private submittedRenameEpoch: number = -1;
  private submittedRenameEditor: string = '';
  private submittedTaskCard: CardView | undefined = undefined;
  private submittedDetailTaskInput: DetailTaskInput | undefined = undefined;
  private editorDraft: EditorDraftCoordinator | undefined = undefined;
  @State editorViewVisible: boolean = true;
  @State editorViewOwner: string = '';
  @State editorFocusIntent: number = 0;
  private editorViewRevoked: boolean = true;
  private editorDetachResolve: (() => void) | undefined = undefined;
  private editorMountResolve: ((mounted: boolean) => void) | undefined = undefined;
  private editorBoundaryDraft: EditorDraftCoordinator | undefined = undefined;
  @State editorBoundary: string = '';
  private rawFork: EditorDraftForkCoordinator | undefined = undefined;
  private rawForkParent: EditorDraftCoordinator | undefined = undefined;
  private rawForkOwner: string = '';
  private rawForkRetirement: string = '';
  private rawForkRetirementUnknown: boolean = false;
  @State rawForkWorking: boolean = false;
  @State rawForkAction: string = '';
  @State rawForkStatus: string = '';
  private editorValues: DraftValues = new DraftValues();
  private draftSource: string = '';
  @State private draftRestoreInput: boolean = false;
  private draftSelectionPending: Set<string> = new Set();
  private focusedSelectionRestore?: RestoreDocumentSelection;
  private draftFocusedFields: Set<string> = new Set();
  private draftCaptureBlocked: Set<string> = new Set();
  @State draftCaptureIncomplete: boolean = false;
  private titleController: RichEditorStyledStringController = new RichEditorStyledStringController();
  private workspaceSearchController: TextInputController = new TextInputController();
  @State private workspaceSoftKeyboard: boolean = false;
  private descriptionController: RichEditorStyledStringController = new RichEditorStyledStringController();
  private hypothesisController: RichEditorStyledStringController = new RichEditorStyledStringController();
  private conclusionController: RichEditorStyledStringController = new RichEditorStyledStringController();
  private taskController: TextInputController = new TextInputController();
  private taskRenameController: TextInputController = new TextInputController();
  private editorScroller: Scroller = new Scroller();
  @State mode: string = '磨砂';
  @State visualStyle: string = 'flat';
  @State styleDepth: number = 1;
  @State stylePickerOpen: boolean = false;
  @State private styleSwatchesVisible: boolean = false;
  @State private railStyleSwatchesVisible: boolean = false;
  @State surfaceAreas: Record<string, number[]> = {};
  @State private glassProgress: number = 1;
  private glassFrom: GlassPaintScene | undefined = undefined;
  private glassTarget: GlassPaintScene | undefined = undefined;
  private readonly glassAnimator: GlassMaterialAnimator = new GlassMaterialAnimator();
  private readonly dialogOptics = new DialogRefractionLight();
  private readonly refractionMotion = new RefractionMotion(
    (): boolean => this.textureCanvas?.kind === 'gif' || this.textureCanvas?.kind === 'video');
  @State private dialogRefractionVersions: number[] = [0, 0, 0, 0, 0, 0, 0];
  @State theme: string = '白色';
  @State themeColor: string = '';
  @State toneGray: number = 0;
  @State lightness: number = 88.5;
  @State @Watch('backgroundModeChanged') canvasBackground: string = '默认';
  @State solid: string = '';
  @State solidTint: number = 0;
  @State canvasLiquid: boolean = false;
  @State canvasBlur: number = 0;
  @State canvasOpacity: number = 0;
  @State canvasColor: string = '';
  @State texture: TextureSelection | null = null;
  @State mediaPlaying: boolean = true;
  @State textureMotionReduced: boolean = false;
  @State textureCanvas: ResolvedTexture | undefined = undefined;
  @State textureImageReady: number = -1;
  @State textureImporting: boolean = false;
  @State textureImportFailed: boolean = false;
  @State textureUnavailable: boolean = false;
  @State textureVideoView: TextureVideoView = new TextureVideoView();
  @State textureLinkOpen: boolean = false;
  @State themeView: ThemeView = new ThemeView();
  private themeWorkbench: ThemeWorkbench | undefined;
  @State studioClosing: string = '';
  private studioExitFinish: (() => void) | undefined;
  private textureFiles: TextureFiles | undefined;
  private textureVideo: TextureVideo | undefined;
  private textureMotionListening: boolean = false;
  private textureMotionChanged: (reduced: boolean) => void = (reduced: boolean): void => {
    if (!this.pageAlive) { return; }
    this.textureMotionReduced = reduced;
    if (reduced) {
      this.finishGlassPaint();
      this.stopWorkspaceReveal();
    }
    this.textureVideo?.setPlaying(this.textureShouldPlay());
  };
  private textureKey: string = '';
  private textureLoad: number = 0;
  private textureRouteEpoch: number = 0;
  private texturePickerReturn: ((active: boolean) => void) | undefined;
  @State fontFamily: string = '';
  @State fontDraft: string = '';
  @State fontView: FontView = new FontView();
  @State private fontDraftEdited: boolean = false;
  @State private fontDraftComposing: boolean = false;
  @State private fontFieldFocused: boolean = false;
  @State private fontLabelWidth: number = 0;
  @State private systemFontFamilies: string[] = ['HarmonyOS Sans'];
  private fontFiles: FontFiles | undefined;
  private unsubscribeFont: (() => void) | undefined;
  private legacyFontFamily: string = '';
  private fontRouteEpoch: number = 0;
  private fontPickerReturn: ((active: boolean) => void) | undefined;
  @State locale: string = 'zh';
  @State followSystemLanguage: boolean = true;
  @State daily: string[] = [];
  private readonly dailySwapCurve = curves.cubicBezierCurve(.215, .61, .355, 1);
  @State tipTexts: TipTexts = new TipTexts();
  @State tipDraft: TipItem[] = [];
  @State tipCaption: string = '';
  @State tipEpoch: number = 0;
  @State tipSaveError: string = '';
  @State tipFocused: string = '';
  @State materialSaving: boolean = false;
  private tipChanged: boolean = false;
  private useDefaultTips: boolean = false;
  private useDefaultCaption: boolean = false;
  private materialBaseline: string = '';
  @State tipRevision: number = 0;
  private tipScroller: Scroller = new Scroller();
  @State materials: MaterialChoice[] = [];
  @State materialDraft: MaterialChoice = new MaterialChoice();
  @State @Watch('settingsRouteChanged') settingsPage: string = '设置';
  @State private colorCompass: ColorCompassSession | undefined = undefined;
  @State private compassColor: CompassColor = hsvFromHex('#7662BA');
  @State private compassHex: string = '#7662BA';
  @State private compassHexInvalid: boolean = false;
  @State private compassHexComposing: boolean = false;
  @State private compassHexFocused: boolean = false;
  @State private compassRevoked: boolean = false;
  @State private compassPreview: string = '';
  @State showTone: boolean = false;
  @State playlistOpen: boolean = false;
  @State @Watch('updateMarkdown') previewBody: boolean = false;
  @State markdownDoc: MarkdownDoc = new MarkdownDoc();
  @State markdownLoading: boolean = false;
  @State markdownError: string = '';
  @State markdownAssets: MarkdownAttachment[] = [];
  @State markdownImages: VerifiedImageView[] = [];
  private inlineImages: VerifiedImages = new VerifiedImages(
    async (target: ImageReadTarget): Promise<ImageLease> => {
      if (!this.pageAlive || !this.attachmentFiles) { throw new Error('图片读取已关闭'); }
      return await this.attachmentFiles.previewFile(target.request, target.name,
        (serialized: string, fd: number): Promise<string> => workbench.exportFd(serialized, fd), 'inline', target.byte_length, target.sha256);
    }, async (token: string): Promise<void> => { await this.releaseImageToken(token); },
    (): void => { this.markdownImages = this.inlineImages.views(); });
  @State pasteWorking: boolean = false;
  @State private editorPasteNotice: string = '';
  @State private inlinePasteVisible: boolean = false;
  @State focusedPasteField: string = '';
  private bodyPasteCaretEcho: BodyPasteCaretEcho | undefined = undefined;
  private todoPasteFocus: TodoPasteFocus | undefined = undefined;
  private clipboardInput: ClipboardInput = new ClipboardInput();
  private clipboardPaste: ClipboardPaste | undefined = undefined;
  @State lastDraftField: string = 'description';
  private markdown: MarkdownPreviewCoordinator = new MarkdownPreviewCoordinator(
    async (text: string): Promise<MarkdownDoc> => {
      const command = new Command(); command.action = 'markdown'; command.text = text;
      const reply = await workbench.send(JSON.stringify(command));
      if (!reply.ok) { throw new Error(reply.error); }
      return reply.markdown;
    }, (): void => {
      this.markdownDoc = this.markdown.doc ?? new MarkdownDoc(); this.markdownLoading = this.markdown.loading; this.markdownError = this.markdown.error;
      this.updateInlineImages();
    });
  @State appearanceStatus: string = '外观设置尚未读取，当前改动未保存。';
  @State appearanceView: AppearancePreferenceView = new AppearancePreferenceView();
  private appearanceNamespace: string = appearancePreferenceName;
  private appearanceSeed: string | undefined = undefined;
  private appearanceSeedFailed: boolean = false;
  private appearancePreferences: AppearancePreferences | undefined = undefined;
  private appearancePage: string = util.generateRandomUUID(true);
  private appearanceEpoch: number = 0;
  private appearanceInputRevision: number = 0;
  private appearanceInputError: string = '';
  private appearanceOperation: Promise<void> = Promise.resolve();
  private orderStore: preferences.Preferences | undefined = undefined;
  private cardOrder: CardOrderPreferences = new CardOrderPreferences(
    async (): Promise<string | undefined> => {
      if (!this.orderStore) { throw new Error('卡片顺序设置不可用'); }
      const raw = this.orderStore.getSync('card-order-v1', '') as string; return raw || undefined;
    }, async (raw: string): Promise<void> => {
      if (!this.orderStore) { throw new Error('卡片顺序设置不可用'); }
      const prior = this.orderStore.getSync('card-order-v1', '') as string;
      try { await this.orderStore.put('card-order-v1', raw); await this.orderStore.flush(); }
      catch (error) {
        // Preferences.put also changes its in-memory cache. Roll that cache
        // back so an unrelated later flush cannot persist a failed candidate.
        this.orderStore.putSync('card-order-v1', prior); throw new Error('卡片顺序写入失败');
      }
    }, (): void => {
      this.orderRevision = this.cardOrder.revision; this.orderWorking = this.cardOrder.busy || this.cardOrder.loading;
      this.orderError = this.cardOrder.error; this.updateWorkspaceCards();
    });
  private settingsRoutes: NavPathStack = new NavPathStack();
  @State private settingsDirectEntry: boolean = false;
  private settingsOpeners: string[] = [];
  private settingsShown: string = '';
  private settingsFocus: string = 'settings-back';
  private settingsRootScroller: Scroller = new Scroller();
  private materialListScroller: Scroller = new Scroller();
  private settingsRootOffset: number = 0;
  private materialListOffset: number = 0;
  private materialListTopIndex: number = 0;
  private materialListTopId: string = '';
  private materialListTopInset: number = 0;
  private settingsScrollTimer: number = -1;
  private workspaceScroller: Scroller = new Scroller();
  @State private workspaceRevealOpacity: number = 1;
  private workspaceRevealAnimator: AnimatorResult | undefined = undefined;
  @State private workspaceKeyboardVisible: boolean = false;
  @State private workspaceFooterHeight: number = 56;
  private workspaceKeyboardWindow: window.Window | undefined;
  private workspaceKeyboardEpoch: number = 0;
  private workspaceKeyboardChanged: (height: number) => void = (height: number): void => {
    if (this.workspaceKeyboardWindow) { this.workspaceKeyboardVisible = height > 0; }
  };
  private detailScroller: Scroller = new Scroller();
  private detailOffset: number = 0;
  private detailBeforePluginOffset: number = 0;
  private workspaceCards: CardDataSource = new CardDataSource();
  private workspaceResultScope: string = '';
  private updateWorkspaceCards(): void {
    if (this.heldCard && !this.ownsCardDrag(this.heldCard)) { this.endCardDrag(); }
    const cards = this.visibleCards();
    const scope = this.libraryScope + ':' + this.section;
    // Keep only the current grid mounted during a blocking query. Membership
    // for ordering, menus and attachment reads comes from the live query.
    if (!this.workspaceQueryPending() || this.workspaceResultScope !== scope) {
      const visible = this.workspaceResultScope === scope && this.foreground && !this.textureMotionReduced &&
        !this.settingsOpen && !this.settingsTransitionBusy ? this.visibleCardNodes : undefined;
      this.workspaceResultScope = scope;
      this.workspaceCards.replace(this.section, cards, visible);
    }
    const page = cardOrderPage(this.section);
    if (page) { this.cardOrder.setView(page, this.pageCards().map((c: CardView): string => c.id),
      cards.map((c: CardView): string => c.id), this.cardViewToken()); }
    else { this.cardOrder.setView('', [], [], ''); }
    if (this.section === '收藏') { this.refreshWorkspaceCovers(); }
  }
  @State private contentGeneration: number = 0;
  private queryNeedsRestore: boolean = false;
  private queries: QueryCoordinator = new QueryCoordinator(
    async (conditions: QueryConditions, operation: string, admit: () => boolean): Promise<string[]> => {
      const cmd = new Command(); cmd.action = conditions.readOnly ? 'query' : 'workspace_query';
      if (!conditions.readOnly) {
        cmd.operation = operation; cmd.query_scope = conditions.scope;
      }
      cmd.section = conditions.section; cmd.filter = conditions.filter;
      cmd.text = conditions.text; cmd.sort = conditions.sort;
      // Plain query accepts no query_scope. Both paths check the library at native queue admission.
      const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(cmd), conditions.scope, admit)) as Reply;
      if (conditions.readOnly) {
        if (!reply.ok || reply.query !== undefined || reply.effect !== 'not_committed') {
          throw new Error(reply.error || 'WorkspaceQueryReplyMismatch');
        }
      } else {
        if (reply.query?.operation !== operation) { throw new Error(reply.error || 'WorkspaceQueryReplyMismatch'); }
        if (!reply.ok) { throw new QueryFailure(reply.error, reply.query.failure ?? ''); }
      }
      if (!Array.isArray(reply.ids)) { throw new Error('WorkspaceQueryReplyMismatch'); }
      return reply.ids;
    }, (state: QueryState): void => this.acceptWorkspaceQuery(state),
    (): string => 'query-' + util.generateRandomUUID(true).replace(/-/g, ''));
  private acceptWorkspaceQuery(state: QueryState): void {
    if (state.phase === 'loading' && !state.refreshing) {
      if (this.keyboardMenuAnchor.startsWith('card:') || this.keyboardMenuAnchor.startsWith('workbench-menu:card:')) {
        this.keyboardMenuAnchor = '';
      }
      if (!this.queryNeedsRestore) {
        // Read the old offset before the native scroller can clamp it to the loading panel.
        if (this.queryPhase === 'ready' || this.queryRefreshing) { this.rememberWorkspace(); }
        this.cancelWorkspaceRestore();
        this.queryNeedsRestore = true;
      }
    }
    this.queryIds = state.ids; this.queryPhase = state.phase; this.queryRefreshing = state.refreshing;
    this.queryTerminal = state.terminal; this.queryCapacity = state.capacity;
    this.updateWorkspaceCards();
    if (state.phase === 'ready' && this.queryNeedsRestore) { this.restoreWorkspace(); }
  }
  private workspaceQueryPending(): boolean {
    return this.section !== '回收站' && this.queryPhase === 'loading' && !this.queryRefreshing;
  }
  private workspaceContentChanged(): void {
    this.refreshUndoWindows(this.cards.filter((c: CardView) => c.deleted).map((c: CardView) => c.deleted_at));
    this.contentGeneration++; this.updateWorkspaceCards(); this.workspaceConditionsChanged(); this.updateMarkdown();
  }
  private workspaceSelectionChanged(): void {
    if (this.projectNotice || this.submittedProjectMove) { this.clearProjectMove(); }
    this.workspaceSelectionEpoch++;
    this.workspaceConditionsChanged();
  }
  private setBuiltinWritable(value: boolean): void {
    if (this.builtinWritable === value) { return; }
    this.builtinWritable = value;
    this.workspaceConditionsChanged();
  }
  private workspaceConditionsChanged(): void {
    if (!this.ready) { return; }
    if (this.workspaceCovers || this.section === '收藏') { this.refreshWorkspaceCovers(); }
    if (this.section === '回收站') {
      this.queries.invalidate(); this.updateWorkspaceCards(); return;
    }
    const conditions = new QueryConditions(); conditions.generation = this.contentGeneration;
    conditions.scope = this.libraryScope;
    conditions.readOnly = !this.builtinWritable;
    conditions.section = this.section === '灵感' ? '灵感收件箱' : this.section === '进行中' ? '小项目' :
      this.section === '实验' ? '实验室' : this.section === '收藏' ? '已收藏' : '概览';
    conditions.filter = this.filter;
    conditions.text = this.search;
    conditions.sort = this.sort === '标题' ? '标题排序' : this.sort === '收藏优先' ? '收藏优先' : '最近添加';
    this.queries.select(conditions, this.searchComposing);
  }
  private workspaceSearchChanged(value: string, preview?: PreviewText): void {
    const composing = !!preview?.value.length;
    const changed = composing !== this.searchComposing;
    if (changed || (!composing && value !== this.search)) {
      if (this.projectNotice || this.submittedProjectMove) { this.clearProjectMove(); }
      this.workspaceSelectionEpoch++;
    }
    this.searchComposing = composing;
    if (!composing && value !== this.search) {
      // The search watcher reads the committed text and the new composition state together.
      this.search = value;
    } else if (changed) {
      this.workspaceConditionsChanged();
    }
  }
  private clearWorkspaceSearch(): void {
    if (this.searchComposing) { this.workspaceSearchController.clearPreviewText(); }
    this.workspaceSearchChanged('');
  }
  private workspaceOffsets: Map<string, number> = new Map();
  private workspaceRestoreEpoch: number = 0;
  private restoringWorkspace: boolean = false;
  private rememberWorkspace(): void {
    if (this.restoringWorkspace || this.settingsOpen || this.settingsTransitionBusy || this.queryNeedsRestore ||
      this.workspaceQueryPending()) { return; }
    const y = Math.max(0, this.workspaceScroller.currentOffset().yOffset);
    // One entry per navigation section, including Trash. Switching libraries clears the map.
    this.workspaceOffsets.set(this.section, y);
  }
  private restoreWorkspace(): void {
    if (!this.workspaceHasRestorableLayout()) { return; }
    const epoch = ++this.workspaceRestoreEpoch;
    const page = this.section, library = this.libraryScope;
    this.restoringWorkspace = true;
    try {
      this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
        if (epoch !== this.workspaceRestoreEpoch) { return; }
        try {
          if (this.section !== page || this.libraryScope !== library || !this.workspaceHasRestorableLayout()) { return; }
          this.workspaceScroller.scrollTo({ xOffset: 0, yOffset: this.workspaceOffsets.get(page) ?? 0 });
          this.queryNeedsRestore = false;
        } catch (_) {
          // The native viewport can detach during a route transition.
        } finally {
          this.restoringWorkspace = false;
        }
      }));
    } catch (_) {
      this.cancelWorkspaceRestore();
    }
  }
  private workspaceHasRestorableLayout(): boolean {
    return this.pageAlive && !this.settingsOpen && (this.section === '回收站' ||
      ((this.queryPhase === 'ready' || this.queryRefreshing) && this.workspaceCards.totalCount() > 0));
  }
  private cancelWorkspaceRestore(): void {
    this.workspaceRestoreEpoch++;
    this.restoringWorkspace = false;
  }
  private async watchWorkspaceKeyboard(): Promise<void> {
    if (this.workspaceKeyboardWindow) { return; }
    const epoch = ++this.workspaceKeyboardEpoch;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const main = await window.getLastWindow(context);
      if (!this.pageAlive || epoch !== this.workspaceKeyboardEpoch) { return; }
      main.on('keyboardHeightChange', this.workspaceKeyboardChanged);
      this.workspaceKeyboardWindow = main;
      this.workspaceKeyboardChanged(main.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height);
    } catch (_) { /* The window may detach before the keyboard service responds. */ }
  }
  private stopWorkspaceKeyboard(): void {
    this.workspaceKeyboardEpoch++;
    const main = this.workspaceKeyboardWindow;
    this.workspaceKeyboardWindow = undefined;
    this.workspaceKeyboardVisible = false;
    try { main?.off('keyboardHeightChange', this.workspaceKeyboardChanged); } catch (_) {}
  }
  private settingsRouteChanged(): void {
    this.revokeFontRoute();
    this.revokeTextureRoute();
  }
  private rememberSettingsScroll(page: string = this.settingsPage): void {
    if (!this.settingsOpen || this.settingsTransitionBusy || this.settingsShown !== page ||
      this.settingsPage !== page || this.settingsScrollTimer !== -1) { return; }
    if (page === '设置' && !this.codexFace) { this.settingsRootOffset = Math.max(0, this.settingsRootScroller.currentOffset().yOffset); }
    else if (page === '组件与卡片') {
      this.materialListOffset = Math.max(0, this.materialListScroller.currentOffset().yOffset);
      if (this.materialListTopId) {
        const row = this.materialListScroller.getItemRect(this.materialListTopIndex);
        if (row.height > 0) { this.materialListTopInset = -row.y; }
      }
    }
  }
  private materialListIndexChanged(first: number): void {
    if (!this.settingsOpen || this.settingsPage !== '组件与卡片' || this.settingsShown !== '组件与卡片' ||
      this.settingsScrollTimer !== -1) { return; }
    this.materialListTopIndex = first;
    this.materialListTopId = this.materialCatalogIds()[first - 1] ?? '';
    this.materialListTopInset = 0;
    this.rememberSettingsScroll();
  }
  private restoreSettingsScroll(): void {
    if (this.settingsScrollTimer !== -1) { clearTimeout(this.settingsScrollTimer); }
    const page = this.settingsPage;
    if ((page !== '设置' || this.codexFace) && page !== '组件与卡片') {
      this.settingsScrollTimer = -1;
      return;
    }
    const scroller = page === '设置' ? this.settingsRootScroller : this.materialListScroller;
    this.settingsScrollTimer = setTimeout(() => {
      if (this.pageAlive && this.settingsOpen && this.settingsPage === page && (page !== '设置' || !this.codexFace)) {
        const index = page === '组件与卡片' && this.materialListTopId ?
          this.materialCatalogIds().indexOf(this.materialListTopId) : -1;
        if (index >= 0) {
          scroller.scrollToIndex(index + 1, false, ScrollAlign.START,
            { extraOffset: LengthMetrics.vp(this.materialListTopInset) });
        } else {
          const y = page === '设置' ? this.settingsRootOffset : this.materialListOffset;
          scroller.scrollTo({ xOffset: 0, yOffset: y });
        }
      }
      this.settingsScrollTimer = -1;
    }, 16);
  }
  private pageAlive: boolean = false;

  aboutToAppear(): void {
    this.pageAlive = true;
    this.systemLanguageChanged();
    const uiContext = this.getUIContext();
    // Measure dialogs in the space above the keyboard and let their scroll containers reveal the caret.
    uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE_WITH_CARET);
    const context = uiContext.getHostContext() as common.UIAbilityContext;
    this.fontFiles = applicationFontFiles(context);
    this.textureFiles = new TextureFiles(context.filesDir);
    try {
      this.textureMotionReduced = accessibility.isAnimationReduceEnabledSync();
      if (!this.textureMotionListening) {
        accessibility.onAnimationReduceStateChange(this.textureMotionChanged);
        this.textureMotionListening = true;
      }
    } catch (_) { /* This setting is unavailable on some devices. */ }
    if (!this.textureVideo) {
      this.textureVideo = new TextureVideo({
        create: (source: ResolvedTexture, surface: string, events: TextureVideoEvents): PlatformTextureVideo =>
          new PlatformTextureVideo(source, surface, events),
        beforeSound: (): Promise<void> => this.beforeTextureSound(),
        changed: (): void => {
          if (this.pageAlive && this.textureVideo) {
            this.textureVideoView = this.textureVideo.view();
            this.refractionMotion.video(this.textureVideoView.frame && this.textureVideoView.playing && this.textureShouldPlay());
          }
        }
      });
    }
    this.unsubscribeFont = this.fontFiles.settings.subscribe((): void => this.refreshFont());
    this.themeWorkbench = new ThemeWorkbench(context, (view: ThemeView): void => this.applyThemeView(view));
    uiContext.getFont().registerFont({ familyName: 'MorrowIcons', familySrc: $rawfile('materialicons.otf') });
    this.start();
  }
  private initializeLibrary(context: common.UIAbilityContext): void {
    if (!this.music) {
      this.music = new MusicWorkbench(context, {
        owned: (): boolean => this.pageAlive,
        foreground: (): boolean => this.foreground,
        owner: (): string => this.musicPage + ':' + this.musicEpoch.toString(),
        changed: (): void => { if (this.pageAlive && this.music) { this.musicView = this.music.view(); } },
        beforePlay: (): Promise<void> => this.beforeMusicPlay(),
        canStartAudio: (): boolean => !this.textureVideo?.blocksAudio()
      }, this.textureFiles, this.libraryScope);
    }
    if (!this.attachmentFiles) { this.attachmentFiles = new AttachmentFiles(context, this.libraryScope); }
    const files = this.attachmentFiles;
    this.fileOpen = new AttachmentOpen(context, (lease: VerifiedPreview): boolean => files.isPreviewActive(lease),
      async (token: string): Promise<void> => {
        try { await files.releasePreview(token); }
        finally { if (this.pageAlive) { this.previewCleanupPending = files.previewCleanupPending(); } }
      }, (state: AttachmentOpenState): void => { if (this.pageAlive) { this.fileOpenState = state; } });
    this.fileOpenState = this.fileOpen.snapshot();
    this.previewCleanupPending = this.attachmentFiles.previewCleanupPending();
    this.restoreCardOrder();
  }
  private topStudioDialog(): StudioDialogKind {
    // Independent layers stack in build order above the mutually exclusive primary dialogs.
    if (this.colorCompass) { return 'color-compass'; }
    if (this.textureLinkOpen) { return 'texture'; }
    if (this.musicView.lyricsSearch || this.lyricsSearchExitView) { return 'lyrics-search'; }
    if (this.musicView.lyricsOpen) { return 'lyrics'; }
    if (this.importDecisionOpen) { return 'import-decisions'; }
    if (this.attachmentPreviewOpen) { return 'attachment'; }
    if (this.draftsOpen) { return 'drafts'; }
    if (this.taskConfirmation) { return 'task-confirmation'; }
    if (this.editorOpen ? this.taskEditId : this.detailId && this.detailTaskRename) { return 'task-rename'; }
    if (this.editorOpen) { return 'editor'; }
    if (this.detailId) { return 'detail'; }
    return '';
  }
  onBackPress(): boolean {
    if (this.builtinConfiguring) { return true; }
    if (this.selectFieldMenu) { this.selectFieldMenu = ''; return true; }
    if (this.workbenchMenuOpen()) { this.keyboardMenuDismissed(this.keyboardMenuAnchor); return true; }
    if (this.studioClosing || this.attachmentPreviewClosing) { return true; }
    switch (this.topStudioDialog()) {
      case 'color-compass': this.closeColorCompass(); return true;
      case 'texture': this.closeTextureLink(); return true;
      case 'lyrics-search': this.requestMusicLyricsSearchClose(); return true;
      case 'lyrics': this.requestMusicLyricsClose(); return true;
      case 'import-decisions': this.closeImportDecisions(); return true;
      case 'attachment':
        if (this.mediaFullscreen) { this.exitMediaFullscreen(); }
        else { this.requestAttachmentPreviewClose(); }
        return true;
      case 'drafts': this.closeDrafts(); return true;
      case 'task-confirmation': this.finishTaskConfirmation(this.taskConfirmation, false); return true;
      case 'task-rename': this.cancelTaskRename(); return true;
      case 'editor': this.closeEditor(); return true;
      case 'detail': this.closeDetail(); return true;
    }
    if (this.themeView?.preview) { this.themeWorkbench?.cancel(); return true; }
    if (this.settingsOpen) { this.backSettings(); return true; }
    return this.settingsTransitionBusy;
  }
  private foregroundSurfaceAvailable(): boolean {
    return this.pageAlive && this.foreground && this.ready &&
      !this.studioClosing && !this.attachmentPreviewClosing && this.topStudioDialog() === '';
  }
  private settingsSurfaceVisible(): boolean {
    return this.settingsTransitionBusy ? this.settingsPaneVisible : this.settingsOpen;
  }
  private workbenchShortcutAvailable(): boolean {
    return !this.settingsSurfaceVisible() && !this.selectFieldMenu && this.foregroundSurfaceAvailable();
  }
  private contextMenuAvailable(settingsHome: boolean): boolean {
    return this.settingsSurfaceVisible() === settingsHome && (!settingsHome || this.settingsPage === '设置') &&
      this.foregroundSurfaceAvailable();
  }
  private contextMenuKey(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) { return false; }
    const shiftedF10 = event.keyCode === KeyCode.KEYCODE_F10 && event.getModifierKeyState?.(['Shift']) &&
      !event.getModifierKeyState?.(['Ctrl']) && !event.getModifierKeyState?.(['Alt']);
    return event.keyCode === KeyCode.KEYCODE_MENU || !!shiftedF10;
  }
  private showKeyboardMenu(event: KeyEvent, anchor: string, settingsHome: boolean = false): boolean {
    if (this.keyboardMenuAnchor || !this.contextMenuKey(event) || !this.contextMenuAvailable(settingsHome)) { return false; }
    this.keyboardMenuAnchor = anchor;
    return true;
  }
  private keyboardMenuDismissed(anchor: string): void {
    if (this.keyboardMenuAnchor === anchor) { this.keyboardMenuAnchor = ''; }
  }
  private workbenchMenuOpen(): boolean {
    // Native right-click menus handle Escape and release their own anchor on dismissal.
    return !!this.keyboardMenuAnchor && !this.keyboardMenuAnchor.startsWith('card-context:') &&
      !this.keyboardMenuAnchor.startsWith('surface-context:');
  }
  private openWorkbenchMenu(anchor: string): void {
    if (!this.keyboardMenuAnchor && this.workbenchShortcutAvailable()) { this.keyboardMenuAnchor = anchor; }
  }
  private focusWorkbenchSearch(): void {
    if (this.keyboardMenuAnchor || !this.workbenchShortcutAvailable()) { return; }
    try { this.getUIContext().getFocusController().requestFocus('workbench-search'); }
    catch (_) { /* The header can be unmounted while focus transfers. */ }
  }
  private workspaceUsesHardwareKeyboard(): boolean {
    return this.viewportWidth >= 1050 && !this.workspaceSoftKeyboard;
  }
  private workspaceInputAutoKeyboard(): boolean {
    // Touch still opens the system keyboard. Restored focus must not open it mid-transition.
    return this.viewportWidth >= 1050 && this.workspaceSoftKeyboard && !this.settingsTransitionBusy && !this.settingsOpen;
  }
  private toggleWorkspaceSoftKeyboard(buttonId: string, available: boolean): void {
    if (!available) { return; }
    const focus = this.getUIContext().getFocusController();
    try { focus.requestFocus(buttonId); }
    catch (_) { focus.clearFocus(); }
    this.workspaceSoftKeyboard = !this.workspaceSoftKeyboard;
  }
  private trackWorkbenchFocus(id: string, focused: boolean): void {
    if (focused) { this.workbenchFocusedId = id; }
    else if (this.workbenchFocusedId === id) { this.workbenchFocusedId = ''; }
  }
  private rememberWorkbenchFocus(): void {
    if (!this.workbenchShortcutAvailable()) { return; }
    this.rememberPaneFocus(this.workbenchFocusedId);
  }
  private paneRoute(): string {
    return this.settingsSurfaceVisible() ? 'settings:' + this.settingsPage : 'workspace:' + this.section;
  }
  private rememberPaneFocus(id: string): void {
    this.paneFocusOrigin = id ? { id: id, library: this.libraryScope, route: this.paneRoute() } : undefined;
  }
  private restorePaneFocus(): void {
    const origin = this.paneFocusOrigin;
    if (!origin) { return; }
    try {
      this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
        if (this.paneFocusOrigin !== origin) { return; }
        if (!this.pageAlive || this.libraryScope !== origin.library || this.paneRoute() !== origin.route) {
          this.paneFocusOrigin = undefined;
          return;
        }
        if (!this.foregroundSurfaceAvailable() || this.keyboardMenuAnchor) { return; }
        this.paneFocusOrigin = undefined;
        try {
          const focus = this.getUIContext().getFocusController();
          try { focus.requestFocus(origin.id); }
          catch (_) {
            if (!origin.fallback || origin.fallback === origin.id) { return; }
            focus.requestFocus(origin.fallback);
          }
          if (origin.keyboard) { focus.activate(true); }
        } catch (_) { /* The control may have been removed or filtered out. */ }
      }));
    } catch (_) { /* The page can detach before the focus request is queued. */ }
  }
  private settingsPaneChanged(settingsVisible: boolean): void {
    if (settingsVisible && (this.projectNotice || this.submittedProjectMove)) { this.clearProjectMove(); }
    this.settingsPaneVisible = settingsVisible;
    this.keyboardMenuAnchor = '';
    this.selectFieldMenu = '';
    if (settingsVisible) {
      if (this.heldCard) { this.endCardDrag(); }
      if (this.settingsShown === this.settingsPage) { this.settingsDestinationShown(this.settingsPage); }
    } else {
      this.restoreWorkspace();
      this.paneFocusOrigin = this.settingsReturnFocus;
      this.settingsReturnFocus = undefined;
    }
    this.refreshWorkspaceCovers();
    this.restorePaneFocus();
  }
  private settingsDestinationShown(page: string): void {
    if (!this.settingsOpen || this.settingsPage !== page) { return; }
    this.settingsShown = page;
    if (!this.settingsPaneVisible) { return; }
    this.restoreSettingsScroll();
    this.rememberPaneFocus(this.settingsFocus);
    if (this.paneFocusOrigin) { this.paneFocusOrigin.fallback = 'settings-back'; }
    this.settingsFocus = 'settings-back';
    this.restorePaneFocus();
  }
  private newCardFromShortcut(): void {
    if (!this.keyboardMenuAnchor && this.workbenchShortcutAvailable()) { this.newCard(); }
  }
  private focusFreshEditorTitle(owner: string): void {
    if (!owner || owner !== this.editorTitleFocusOwner) { return; }
    this.editorTitleFocusOwner = '';
    if (!this.foreground || !this.ownsEditorView(owner) || !this.editorViewVisible || !this.editorTextEnabled('title') ||
      this.editorFieldFocus?.owner === owner) { return; }
    try { this.getUIContext().getFocusController().requestFocus('draft-title'); }
    catch (_) { /* The editor can close before the field receives focus. */ }
  }
  private clearCorrectedTitleError(): void {
    if (this.editorTitleErrorOwner && this.title.trim().length > 0) { this.editorTitleErrorOwner = ''; }
  }
  private showRequiredEditorTitle(): void {
    this.editorTitleErrorOwner = this.editorViewOwner;
    this.message = '';
    if (!this.foreground || !this.editorViewVisible || this.topStudioDialog() !== 'editor' || this.studioClosing ||
      !this.editorTextEnabled('title')) { return; }
    try {
      this.editorScroller.scrollTo({ xOffset: 0, yOffset: 0 });
      this.getUIContext().getFocusController().requestFocus('draft-title');
    } catch (_) { /* The editor may have begun closing before the native controls responded. */ }
  }
  private editorTitleErrorColor(owner: string): string {
    return owner && this.editorTitleErrorOwner === owner ? (this.dark ? '#FFB4AB' : '#BA1A1A') : '';
  }
  private escapeForegroundFromShortcut(): void {
    if (!this.pageAlive || !this.foreground || (this.keyboardMenuAnchor && !this.workbenchMenuOpen())) { return; }
    if (this.keyboardMenuAnchor || this.selectFieldMenu || this.topStudioDialog() || this.studioClosing || this.attachmentPreviewClosing) {
      if (this.paneFocusOrigin && this.topStudioDialog()) { this.paneFocusOrigin.keyboard = true; }
      this.onBackPress();
      return;
    }
    if (this.settingsOpen) { this.onBackPress(); }
  }
  aboutToDisappear(): void {
    if (this.projectNotice || this.submittedProjectMove) { this.clearProjectMove(); }
    this.clearDeleteNotice();
    if (this.undoExpiryTimer >= 0) { clearTimeout(this.undoExpiryTimer); this.undoExpiryTimer = -1; }
    this.finishGlassPaint();
    this.stopWorkspaceReveal();
    if (this.heldCard) { this.endCardDrag(); }
    if (this.savedTaskDrag) { this.finishSavedTaskDrag(); }
    this.unsubscribeFont?.();
    this.unsubscribeFont = undefined;
    this.revokeFontRoute();
    this.revokeTextureRoute();
    this.textureLoad++;
    if (this.textureMotionListening) {
      this.textureMotionListening = false;
      try { accessibility.offAnimationReduceStateChange(this.textureMotionChanged); } catch (_) {}
    }
    this.textureVideo?.setSound(false);
    this.refractionMotion.video(false);
    this.textureVideo?.use(undefined);
    this.textureCanvas = undefined;
    this.textureKey = '';
    this.appearanceEpoch++;
    this.appearancePreferences?.dispose();
    this.themeWorkbench?.dispose();
    this.directInput.stop(); this.inputPolicy.stop();
    this.fieldPolicy.stop(); this.editorInputEpoch++;
    this.clipboardPaste?.stop();
    this.attachmentSelection?.stop();
    this.closeAttachmentPreview();
    this.musicEpoch++;
    this.music?.dispose().catch((): void => {});
    this.pageAlive = false;
    this.codexWorkspace?.dispose();
    this.changesWatch?.dispose();
    this.changesWatch = undefined;
    this.finishStudioExit(this.studioClosing);
    const detach = this.editorDetachResolve; this.editorDetachResolve = undefined;
    if (detach) { detach(); } // Cancels the wait; pageAlive=false rejects cleanup.
    const mount = this.editorMountResolve; this.editorMountResolve = undefined;
    if (mount) { mount(false); }
    // No mutation is replayed on destruction. Only earlier acknowledged raw
    // journal generations are recoverable after a forced process termination.
    this.editorDraft?.dispose();
    this.businessRecovery?.dispose();
    this.markdown.dispose();
    this.inlineImages.dispose();
    if (this.workspaceCoverTimer >= 0) { clearTimeout(this.workspaceCoverTimer); this.workspaceCoverTimer = -1; }
    this.workspaceCovers?.dispose();
    this.workspaceCovers = undefined;
    this.workspaceCoverViews = [];
    this.queries.dispose();
    this.cardOrder.dispose();
    this.cancelWorkspaceRestore();
    if (this.settingsScrollTimer !== -1) { clearTimeout(this.settingsScrollTimer); }
  }
  private foregroundChanged(): void {
    if (!this.foreground && (this.projectNotice || this.submittedProjectMove)) { this.clearProjectMove(); }
    if (this.foreground && this.undoExpiryTimer >= 0) { this.refreshUndoWindows(); }
    this.changesWatch?.setForeground(this.foreground);
    this.appearanceEpoch++;
    if (this.workspaceCovers || this.section === '收藏') { this.refreshWorkspaceCovers(); }
    if (!this.foreground) {
      this.keyboardMenuAnchor = '';
      this.codexWorkspace?.stop();
      this.finishGlassPaint();
      this.stopWorkspaceReveal();
      if (this.heldCard) { this.endCardDrag(); }
      if (this.savedTaskDrag) { this.finishSavedTaskDrag(); }
    }
    if (this.foreground) {
      const pickerReturn = this.fontPickerReturn;
      this.fontPickerReturn = undefined;
      pickerReturn?.(true);
      const textureReturn = this.texturePickerReturn;
      this.texturePickerReturn = undefined;
      textureReturn?.(true);
      this.refreshFont();
      if (this.ready) { this.themeWorkbench?.refresh(); }
    }
    if (this.pageAlive && this.foreground) {
      if (this.appearancePreferences) { this.refreshAppearanceState(); }
      if (!this.busy && this.appearanceView.state === 'not-loaded') { this.restoreAppearance(); }
      if (this.appearanceView.busy) { this.waitAppearanceForeground(); }
    }
    this.musicEpoch++;
    if (!this.foreground) {
      this.textureVideo?.setPlaying(false);
      this.music?.background().catch((): void => {});
    }
    else { this.music?.foreground(); }
    if (!this.foreground) { this.directInput.stop(); this.inputPolicy.stop(); this.fieldPolicy.stop(); this.editorInputEpoch++; this.clipboardPaste?.stop(); this.mediaPlayback.pauseForBackground(); this.exitMediaFullscreen(); }
    else { this.fileOpen?.reconcile(); if (this.editorOpen) { this.bindInputRules(); this.refreshFieldCounts(); } }
  }
  private async musicAction(action: string, trackId: string = '', value: number = 0, spoolId: string = ''): Promise<void> {
    if (!this.pageAlive || !this.foreground || !this.music) { return; }
    await this.music.action(action, trackId, value, spoolId);
    if (this.pageAlive) { this.musicView = this.music.view(); }
  }
  private async searchMusicLyrics(title: string, artist: string): Promise<void> {
    if (!this.pageAlive || !this.foreground || !this.music || this.studioClosing === 'lyrics-search') { return; }
    await this.music.searchLyrics(title, artist);
  }
  private requestMusicLyricsClose(): void {
    if (!this.musicView.lyricsOpen || this.studioClosing) { return; }
    this.beginStudioExit('lyrics', (): void => { this.musicAction('lyrics_close'); });
  }
  private requestMusicLyricsSearchClose(): void {
    const view = this.musicView.lyricsSearch;
    if (!view || this.studioClosing) { return; }
    // Hold the rendered form through the exit while the controller cancels its request.
    this.lyricsSearchExitView = view;
    this.beginStudioExit('lyrics-search', (): void => { this.lyricsSearchExitView = undefined; });
    this.releaseStudioInput();
    this.musicAction('lyrics_search_close');
  }
  private async musicReorder(trackIds: string[]): Promise<void> {
    if (!this.pageAlive || !this.foreground || !this.music) { return; }
    await this.music.reorder(trackIds);
    if (this.pageAlive) { this.musicView = this.music.view(); }
  }
  private async beforeMusicPlay(): Promise<void> {
    if (this.textureVideo?.blocksAudio()) { throw new Error(this.t('声音状态未能确认，请重试。')); }
    if (!this.pageAlive || !this.foreground || this.mediaToggleWorking ||
      (this.attachmentPreviewOpen && ['audio', 'video'].includes(this.attachmentPreviewKind))) {
      throw new Error('请先结束附件媒体预览，再播放音乐。');
    }
    await this.mediaPlayback.pauseForBackground();
    if (!this.pageAlive || !this.foreground || ['playing', 'failed', 'cleanup_failed', 'closing', 'loading', 'preparing'].includes(this.mediaPlayback.view().phase)) {
      throw new Error('附件媒体尚未确认暂停，音乐未启动。');
    }
    if (this.textureVideo?.blocksAudio()) { throw new Error(this.t('声音状态未能确认，请重试。')); }
  }
  private async beforeTextureSound(): Promise<void> {
    if (!this.pageAlive || !this.foreground || this.mediaToggleWorking ||
      (this.attachmentPreviewOpen && ['audio', 'video'].includes(this.attachmentPreviewKind))) {
      throw new Error('Attachment preview owns audio');
    }
    await this.music?.pauseForMedia();
    await this.mediaPlayback.pauseForBackground();
    if (!this.pageAlive || !this.foreground || this.mediaToggleWorking ||
      (this.attachmentPreviewOpen && ['audio', 'video'].includes(this.attachmentPreviewKind)) ||
      !['idle', 'prepared', 'paused', 'completed'].includes(this.mediaPlayback.view().phase)) {
      throw new Error('Audio pause was not confirmed');
    }
  }
  private async toggleAttachmentMedia(token: string): Promise<void> {
    if (!this.pageAlive || !this.foreground || this.mediaToggleWorking || !this.attachmentPreviewOpen ||
      this.attachmentPreviewExiting() || !token || token !== this.mediaView.token) { return; }
    const epoch = this.attachmentPreviewEpoch; this.mediaToggleWorking = true;
    try {
      if (this.textureVideo?.blocksAudio()) { throw new Error(this.t('请先关闭背景声音。')); }
      await this.music?.pauseForMedia();
      if (!this.pageAlive || !this.foreground || epoch !== this.attachmentPreviewEpoch ||
        this.attachmentPreviewExiting() || token !== this.mediaView.token) { return; }
      if (this.textureVideo?.blocksAudio()) { throw new Error(this.t('请先关闭背景声音。')); }
      await this.mediaPlayback.toggle(token);
    } catch (error) { if (this.pageAlive && epoch === this.attachmentPreviewEpoch) { this.attachmentPreviewFailure = '媒体切换未完成：' + String(error); } }
    finally { this.mediaToggleWorking = false; }
  }
  private async switchMediaFullscreen(token: string): Promise<void> {
    if (!this.pageAlive || !this.attachmentPreviewOpen || this.attachmentPreviewExiting() || !token || token !== this.mediaView.token) { return; }
    try { await this.fullscreen.toggle(); }
    catch (_) { if (this.pageAlive) { this.message = this.fullscreen.view().error || '全屏切换未完成，请重试。'; } }
  }
  private updateAttachmentScreen(): void {
    this.attachmentScreen.set(this.pageAlive && this.foreground && this.attachmentPreviewOpen &&
      !this.attachmentPreviewExiting() && !this.attachmentPreviewFailure && this.mediaView.keepScreenOn);
  }
  private async exitMediaFullscreen(): Promise<void> {
    try { await this.fullscreen.exit(); }
    catch (_) { if (this.pageAlive) { this.message = this.fullscreen.view().error || '窗口恢复未完成，请重试退出。'; } }
  }
  private current(): CardView | undefined { return this.cards.find((c: CardView) => c.id === this.selected); }
  private visibleCards(): CardView[] {
    if (this.section === '回收站') {
      // Deleted rows have their own restore workflow; normal query_v2 excludes
      // them by contract. Keep this explicitly separate from live queries.
      const needle = this.search.toLowerCase();
      const items = this.cards.filter((c: CardView): boolean => {
        if (!c.deleted || needle.length === 0) { return c.deleted; }
        // Match query_v2::v2_matches using the attachment metadata retained on deletion.
        const names = c.assets.map((asset: AssetView): string => asset.name).join(' ');
        return [c.title, c.description, c.hypothesis, c.conclusion, names].join(' ').toLowerCase().includes(needle);
      });
      if (this.sort === '标题') { items.sort((a: CardView, b: CardView): number => a.title < b.title ? -1 : a.title > b.title ? 1 : 0); }
      if (this.sort === '收藏优先') { items.sort((a: CardView, b: CardView): number => Number(b.favorite) - Number(a.favorite)); }
      return items;
    }
    const byId = new Map<string, CardView>(); this.cards.forEach((c: CardView) => byId.set(c.id, c));
    const items: CardView[] = [];
    const pageIds = new Set<string>(this.pageCards().map((c: CardView): string => c.id));
    this.queryIds.forEach((id: string): void => { const card = byId.get(id); if (card && pageIds.has(id)) { items.push(card); } });
    const page = cardOrderPage(this.section);
    if (!page || !this.cardOrder.manual(page)) { return items; }
    const ordered = this.cardOrder.order(page, items.map((c: CardView): string => c.id));
    return ordered.map((id: string): CardView => byId.get(id)!);
  }
  private async start(): Promise<void> {
    this.busy = true;
    this.builtinWritable = false;
    const cmd = new Command(); cmd.action = 'open';
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    cmd.path = context.filesDir + '/hmos-development.sqlite';
    try {
      let result: Reply = await workbench.send(JSON.stringify(cmd));
      if (!result.ok && result.error === 'AlreadyOpen') { result = await workbench.send(JSON.stringify(new Command())); }
      if (!result.ok) { this.message = libraryProtectionNotice(result.error, this.locale); return; }
      const scope = result.library_scope ?? '';
      if (scope && !/^library-[A-Za-z0-9]{6}$/.test(scope)) {
        this.message = libraryProtectionNotice('LibrarySelectionInvalid', this.locale);
        return;
      }
      if (scope !== this.libraryScope) {
        if (this.editorOpenIdentity) { this.releaseEditorRead(this.editorOpenIdentity); }
        this.codexWorkspace?.dispose();
        this.codexWorkspace = undefined;
        this.changesWatch?.dispose();
        this.changesWatch = undefined;
        this.cancelWorkspaceRestore();
        this.workspaceOffsets.clear();
        this.queryNeedsRestore = false;
        this.libraryScope = scope;
        this.workspaceCards.replace(this.section, []);
        this.queries.invalidate();
      }
      try {
        const state = await readBuiltinState(scope, (): boolean => this.pageAlive && this.libraryScope === scope);
        if (!this.pageAlive || this.libraryScope !== scope) { return; }
        this.builtinWritable = state.writable;
      } catch (_) {
        // A failed plugin read must leave the catalog, existing drafts and settings accessible.
        if (!this.pageAlive || this.libraryScope !== scope) { return; }
        this.builtinWritable = false;
      }
      await this.prepareLibraryAppearance();
      if (!this.pageAlive) { return; }
      await this.restoreAppearance();
      if (!this.music) { this.initializeLibrary(context); }
      if (!this.codexWorkspace) {
        this.codexWorkspace = new CodexWorkspace(new CodexHistory(context.filesDir, scope),
          (): PluginWorkbench => new PluginWorkbench(context, (): void => {}, true),
          (): boolean => this.pageAlive && this.ready && this.foreground && this.libraryScope === scope);
      }
      if (!this.changesWatch) { this.changesWatch = new CardChangesWatch(scope, this.foreground); }
      this.setWorkspaceCards(result.cards); this.ready = true; this.message = ''; this.workspaceConditionsChanged();
      this.refreshFont();
      this.themeWorkbench?.refresh();
      await this.loadDrafts();
      await this.loadBusinessIntents();
      await this.music?.load();
    } catch (_) { this.message = '打开失败，请重试'; }
    finally {
      if (this.pageAlive && (!this.appearancePreferences || this.appearancePreferences.view().state === 'not-loaded')) {
        await this.restoreAppearance();
      }
      this.busy = false;
    }
  }
  private async loadDrafts(): Promise<void> {
    const epoch = ++this.draftListEpoch;
    const library = this.libraryScope;
    const records = this.draftRecords;
    const owner = this.editorViewOwner;
    // A closing editor can finish this read after a new visit, another list
    // request, or a newer publication. Never replace a newer inventory.
    const current = (): boolean => this.pageAlive && this.libraryScope === library &&
      this.draftListEpoch === epoch && this.draftRecords === records && this.editorViewOwner === owner;
    const cmd = new Command(); cmd.action = 'draft_list';
    try {
      const result = await workbench.send(JSON.stringify(cmd));
      if (!current()) { return; }
      if (!result.ok || !Array.isArray(result.drafts)) { throw new Error(result.error || 'Draft list unavailable'); }
      this.draftRecords = result.drafts;
    } catch (error) {
      if (current()) { throw new Error(String(error)); }
    }
  }
  private closeDrafts(): void {
    if (!this.draftsOpen || this.draftActionBusy || this.attachmentWorking || this.studioClosing) { return; }
    if (this.handoffRecoveryOpen && this.saveRecoveryOpen) {
      this.handoffRecoveryOpen = false; this.handoffRecoveryDetail = undefined;
      return;
    }
    if (this.saveRecoveryOpen) {
      if (this.saveRecoveryDetail) { this.saveRecoveryDetail = undefined; this.saveRecoveryNotice = ''; return; }
      if (!this.draftsReturnToWorkbench) { this.saveRecoveryOpen = false; return; }
    }
    if (this.handoffRecoveryOpen) {
      if (this.handoffRecoveryDetail && !this.handoffRecoverySplit()) {
        this.handoffRecoveryDetail = undefined; this.handoffRecoveryNotice = ''; return;
      }
      if (!this.draftsReturnToWorkbench) {
        this.handoffRecoveryOpen = false; this.handoffRecoveryDetail = undefined;
        return;
      }
    }
    if (this.draftHistoryOpen) {
      if (this.draftHistorySelected && !this.draftHistorySplit()) { this.clearDraftHistorySelection(); return; }
      this.draftHistoryOpen = false;
      this.clearDraftHistorySelection();
      return;
    }
    this.draftDrawerStatus = '';
    if (this.draftReview) { this.draftReview = undefined; return; }
    this.beginStudioExit('drafts', (): void => {
      this.draftsOpen = false;
      this.draftsReturnToWorkbench = false;
      this.saveRecoveryOpen = false;
      this.handoffRecoveryOpen = false;
      this.handoffRecoveryDetail = undefined;
    });
  }
  private openDrafts(entry: 'drafts' | 'edits' | 'handoffs' = 'drafts'): void {
    this.draftReview = undefined;
    this.draftHistoryOpen = false;
    this.handoffRecoveryOpen = false;
    this.saveRecoveryOpen = false;
    this.draftsReturnToWorkbench = entry !== 'drafts';
    this.draftsOpen = true;
    if (entry === 'edits') { this.openSaveRecovery(); return; }
    if (entry === 'handoffs') { this.openHandoffRecovery(); return; }
    this.loadBusinessIntents();
    this.refreshDraftList();
  }
  private draftRecoveryBackLabel(): string { return this.draftsReturnToWorkbench ? '关闭' : '返回草稿列表'; }
  private draftActionsAvailable(): boolean {
    return this.pageAlive && this.foreground && this.draftsOpen && !this.draftActionBusy && !this.attachmentWorking &&
      !this.attachmentPreviewOpen && !this.businessWorking && !this.studioClosing;
  }
  private activeDraftSnapshot(record: DraftRecord): boolean {
    return record.active && record.current_active && record.repeated === false &&
      validGeneration(record.generation) && record.generation !== '0' && record.generation === record.current_generation &&
      /^[0-9a-f]{64}$/.test(record.request_sha256);
  }
  private sameDraftSnapshot(expected: DraftRecord, observed: DraftRecord): boolean {
    return this.activeDraftSnapshot(observed) && expected.scope.card_id === observed.scope.card_id &&
      expected.scope.draft_id === observed.scope.draft_id && expected.generation === observed.generation &&
      expected.operation_id === observed.operation_id && expected.request_sha256 === observed.request_sha256;
  }
  private async refreshDraftList(): Promise<void> {
    if (!this.draftActionsAvailable() || this.draftReview) { return; }
    this.draftActionBusy = true; this.draftDrawerStatus = '正在读取草稿…';
    try { await this.loadDrafts(); this.draftDrawerStatus = ''; }
    catch (_) { this.draftDrawerStatus = '草稿列表未能刷新。'; }
    finally { this.draftActionBusy = false; }
  }
  private async refreshChangedDraft(): Promise<void> {
    this.draftReview = undefined;
    this.draftDrawerStatus = '草稿已有更新，请在列表中重新选择。';
    try { await this.loadDrafts(); }
    catch (_) { this.draftDrawerStatus = '草稿列表未能刷新。'; }
  }
  private async inspectDraft(record: DraftRecord, resume: boolean = false): Promise<void> {
    if (!this.draftActionsAvailable() || !this.activeDraftSnapshot(record) ||
      resume && this.pendingReviewRetirement(record)) { return; }
    const cmd = new Command(); cmd.action = 'draft_read';
    cmd.id = record.scope.card_id; cmd.draft_id = record.scope.draft_id;
    this.draftActionBusy = true; this.draftDrawerStatus = '正在读取草稿…';
    try {
      const result = await workbench.send(JSON.stringify(cmd));
      if (!this.pageAlive || !this.foreground || !this.draftsOpen) { this.draftDrawerStatus = ''; return; }
      if (!result.ok || !Array.isArray(result.drafts)) { throw new Error(result.error); }
      const observed = result.drafts[0];
      if (result.drafts.length !== 1 || !observed || !this.sameDraftSnapshot(record, observed)) {
        await this.refreshChangedDraft();
        return;
      }
      validateRecord(observed, true);
      this.draftDrawerStatus = '';
      if (resume) { this.restoreDraft(observed); }
      else { this.draftReview = observed; }
    } catch (_) {
      if (this.pageAlive && this.draftsOpen) { this.draftDrawerStatus = '草稿读取失败，请重试。'; }
    } finally { this.draftActionBusy = false; }
  }
  private pendingReviewRetirement(record: DraftRecord): DraftReviewRetirement | undefined {
    return this.draftReviewRetirements.find((attempt: DraftReviewRetirement): boolean => attempt.matches(this.libraryScope, record));
  }
  private canRetireReviewedDraft(record: DraftRecord): boolean {
    return this.draftActionsAvailable() && this.ready && !this.busy && !this.editorOpen && !this.editorDraft &&
      !!this.draftReview && this.sameDraftSnapshot(record, this.draftReview) && !this.pendingReviewRetirement(record);
  }
  private confirmReviewedDraftRetirement(record: DraftRecord): void {
    if (!this.canRetireReviewedDraft(record)) { return; }
    const library = this.libraryScope;
    const label = this.t('退役已存草稿');
    this.getUIContext().showAlertDialog({ title: label,
      message: (record.values.title.text || this.t('还没起名字的想法')) + '\n\n' +
        this.t('退役后可在草稿历史查看文字。附件副本将释放，如需保留请先导出草稿。'),
      primaryButton: { value: this.t('取消'), action: () => {} },
      secondaryButton: { value: label, action: () => this.retireReviewedDraft(record, library) } });
  }
  private async retireReviewedDraft(record: DraftRecord, library: string): Promise<void> {
    if (this.libraryScope !== library || !this.canRetireReviewedDraft(record)) { return; }
    const read = new Command(); read.action = 'draft_read';
    read.id = record.scope.card_id; read.draft_id = record.scope.draft_id;
    this.draftActionBusy = true; this.draftDrawerStatus = '正在读取草稿…';
    let attempt: DraftReviewRetirement | undefined;
    try {
      const current = await workbench.send(JSON.stringify(read));
      if (!this.pageAlive || !this.foreground || !this.draftsOpen || this.libraryScope !== library ||
        this.editorOpen || this.editorDraft || this.busy || this.studioClosing ||
        !this.draftReview || !this.sameDraftSnapshot(record, this.draftReview)) {
        if (this.pageAlive && this.libraryScope === library) { this.draftDrawerStatus = ''; }
        return;
      }
      if (!current.ok || !Array.isArray(current.drafts)) { throw new Error(current.error); }
      const observed = current.drafts[0];
      if (current.drafts.length !== 1 || !observed || !this.sameDraftSnapshot(record, observed)) {
        await this.refreshChangedDraft();
        return;
      }
      validateRecord(observed, true);
      attempt = new DraftReviewRetirement(observed, library, util.generateRandomUUID(true));
      this.draftReviewRetirements = this.draftReviewRetirements.concat([attempt]);
      this.draftDrawerStatus = '正在退役已存草稿…';
      await attempt.start(wire => workbench.send(wire));
      await this.finishReviewedDraftRetirement(attempt, true);
    } catch (error) {
      if (attempt && error instanceof DraftSaveFailure && error.knownRejected) {
        await this.finishReviewedDraftRetirement(attempt, false);
      } else if (this.pageAlive && this.libraryScope === library) {
        this.draftDrawerStatus = attempt ? '退役结果待核对。' : '草稿读取失败，请重试。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private async inspectReviewedDraftRetirement(attempt: DraftReviewRetirement): Promise<void> {
    const isPending = (): boolean =>
      this.pendingReviewRetirement(attempt.record)?.operation === attempt.operation && this.libraryScope === attempt.library;
    if (!this.draftActionsAvailable() || !isPending()) { return; }
    this.draftActionBusy = true; this.draftDrawerStatus = '正在读取草稿…';
    try {
      const retired = await attempt.inspect(wire => workbench.send(wire), () => this.pageAlive && this.foreground &&
        this.draftsOpen && isPending());
      await this.finishReviewedDraftRetirement(attempt, retired);
    } catch (_) {
      if (this.pageAlive && this.libraryScope === attempt.library) { this.draftDrawerStatus = '退役结果待核对。'; }
    } finally { this.draftActionBusy = false; }
  }
  private async finishReviewedDraftRetirement(attempt: DraftReviewRetirement, retired: boolean): Promise<void> {
    this.draftReviewRetirements = this.draftReviewRetirements.filter(
      (value: DraftReviewRetirement): boolean => value.library !== attempt.library || value.operation !== attempt.operation);
    if (!this.pageAlive || this.libraryScope !== attempt.library) { return; }
    if (this.draftReview && attempt.matches(this.libraryScope, this.draftReview)) { this.draftReview = undefined; }
    if (retired) {
      this.draftRecords = this.draftRecords.filter((record: DraftRecord): boolean => !attempt.matches(this.libraryScope, record));
      if (this.captureRequest?.draftId === attempt.record.scope.draft_id) { this.captureRequest = undefined; }
    }
    const status = retired ? '草稿已退役，可在草稿历史查看。' : '退役未完成，请在列表中重新核对。';
    this.draftDrawerStatus = status;
    try { await this.loadDrafts(); }
    catch (_) { this.draftDrawerStatus = this.t(status) + '\n' + this.t('草稿列表未能刷新。'); }
  }
  private canExportDraft(record: DraftRecord): boolean {
    return this.draftActionsAvailable() && !!this.attachmentFiles && this.activeDraftSnapshot(record);
  }
  private async exportDraft(record: DraftRecord): Promise<void> {
    const files = this.attachmentFiles;
    if (!files || !this.canExportDraft(record)) { return; }
    const cmd = new Command(); cmd.action = 'draft_archive_export';
    cmd.id = record.scope.card_id; cmd.draft_id = record.scope.draft_id; cmd.generation = record.generation;
    cmd.draft_operation = record.operation_id; cmd.draft_request_sha256 = record.request_sha256;
    this.draftActionBusy = true; this.draftDrawerStatus = '正在导出草稿…';
    try {
      const saved = await files.exportToPicker(JSON.stringify(cmd), `morrow-draft-${Date.now()}.zip`,
        async (wire: string, fd: number): Promise<string> => {
          const result = await workbench.exportFd(wire, fd);
          if (!this.pageAlive || !this.foreground || !this.draftsOpen) { throw new Error('DraftExportClosed'); }
          const reply = JSON.parse(result) as Reply;
          if (!reply.ok && reply.error === 'DraftExportSnapshotChanged') { throw new Error('DraftExportSnapshotChanged'); }
          return result;
        }, true);
      if (this.pageAlive) { this.draftDrawerStatus = saved ? '草稿已导出。' : ''; }
    } catch (error) {
      if (!this.pageAlive) { return; }
      const message = (error as Error).message;
      if (message === 'DraftExportSnapshotChanged') {
        await this.refreshChangedDraft();
      } else if (error instanceof ExportDestinationError) {
        this.draftDrawerStatus = '草稿导出结果待核对，请检查目标文件。';
      } else { this.draftDrawerStatus = '草稿导出未完成。'; }
    } finally { this.draftActionBusy = false; }
  }
  private draftHistorySplit(): boolean { return this.studioDialogWidth(760) >= 620; }
  private clearDraftHistorySelection(): void {
    this.draftHistorySelected = undefined; this.draftHistoryRecord = undefined; this.draftHistoryBlocked = false;
    this.draftHistoryNotice = ''; this.draftHistoryStale = false;
  }
  private openDraftHistory(): void {
    if (!this.draftActionsAvailable()) { return; }
    this.clearDraftHistorySelection(); this.draftHistoryPage = undefined; this.draftHistoryCursor = '';
    this.draftHistoryOpen = true;
    this.refreshDraftHistory('');
  }
  private draftHistoryCurrent(library: string): boolean {
    return this.pageAlive && this.foreground && this.draftsOpen && this.draftHistoryOpen && this.libraryScope === library;
  }
  private pendingDraftArchive(row?: DraftHistoryRow): DraftArchiveAttempt | undefined {
    return this.draftHistoryPending.find((attempt: DraftArchiveAttempt): boolean =>
      attempt.library === this.libraryScope && (!row || sameRetirement(row, attempt.row)));
  }
  private finishDraftArchive(attempt: DraftArchiveAttempt): void {
    this.draftHistoryPending = this.draftHistoryPending.filter((entry: DraftArchiveAttempt): boolean =>
      entry.library !== attempt.library || entry.operation !== attempt.operation);
  }
  private async sendDraftHistory(command: DraftHistoryCommand, library: string): Promise<Reply> {
    const wire = await workbench.sendRaw(JSON.stringify(command), library, (): boolean => this.draftHistoryCurrent(library));
    if (!this.draftHistoryCurrent(library)) { throw new Error('DraftHistoryClosed'); }
    return JSON.parse(wire) as Reply;
  }
  private async readDraftHistoryPage(cursor: string, library: string): Promise<DraftHistoryPage> {
    const command = new DraftHistoryCommand(); command.action = 'draft_history_list'; command.draft_history.cursor = cursor;
    const reply = await this.sendDraftHistory(command, library);
    const page = reply.draft_history?.page;
    if (!reply.ok || reply.effect !== 'not_committed' || !page || !validDraftHistoryPage(page) ||
      (cursor && page.next_cursor === cursor)) { throw new Error('DraftHistoryPageChanged'); }
    return page;
  }
  private showDraftHistory(row: DraftHistoryRow, reply: Reply, library: string): void {
    const metadata = reply.draft_history, record = reply.drafts[0];
    if (!this.draftHistoryCurrent(library) || !reply.ok || !metadata || metadata.page !== null ||
      reply.drafts.length !== 1 || !matchesRetiredDraft(row, record) || typeof metadata.blocked !== 'boolean' ||
      metadata.archive_operation !== row.archive_operation) { throw new Error('DraftHistorySnapshotChanged'); }
    validateRecord(record, true);
    this.draftHistorySelected = row; this.draftHistoryRecord = record; this.draftHistoryBlocked = metadata.blocked;
    this.draftHistoryStale = false;
    const attempt = this.pendingDraftArchive(row);
    if (attempt) {
      this.finishDraftArchive(attempt);
      this.draftHistoryNotice = row.archive_operation === attempt.operation ? '草稿已归档。' :
        row.archive_operation ? '原记录已由其他操作归档。' : '已核对，原记录尚未归档。';
    }
  }
  private async inspectDraftHistory(row: DraftHistoryRow, library: string): Promise<void> {
    const attempt = this.pendingDraftArchive(row);
    // Rust checks the archive marker independently of pagination. Only an explicit
    // mismatch permits a second read against the original unarchived proof.
    let target = attempt && !row.archive_operation ? historyWithArchive(row, attempt.operation) : row;
    const command = new DraftHistoryCommand(); command.action = 'draft_history_read';
    command.draft_history.proof = copyHistoryProof(target);
    let reply = await this.sendDraftHistory(command, library);
    if (attempt && !row.archive_operation && !reply.ok && reply.effect === 'not_committed' &&
      reply.error === 'DraftHistorySnapshotChanged') {
      target = row; command.draft_history.proof = copyHistoryProof(target);
      reply = await this.sendDraftHistory(command, library);
    }
    if (reply.effect !== 'not_committed') { throw new Error('DraftHistoryUnexpectedEffect'); }
    this.showDraftHistory(target, reply, library);
  }
  private async refreshDraftHistory(cursor: string, check?: DraftHistoryRow): Promise<void> {
    if (!this.draftHistoryOpen || !this.draftActionsAvailable()) { return; }
    const library = this.libraryScope, selected = check ?? this.draftHistorySelected;
    this.draftActionBusy = true; this.draftHistoryNotice = '';
    try {
      const page = await this.readDraftHistoryPage(cursor, library);
      if (!this.draftHistoryCurrent(library)) { return; }
      if (selected) {
        const listed = page.rows.find((item: DraftHistoryRow): boolean =>
          item.card_id === selected.card_id && item.draft_id === selected.draft_id);
        if (listed && (!sameRetirement(selected, listed) ||
          (selected.archive_operation && !sameDraftHistoryProof(selected, listed)))) {
          throw new Error('DraftHistorySelectionChanged');
        }
        await this.inspectDraftHistory(listed ?? selected, library);
      }
      if (this.draftHistoryCurrent(library)) { this.draftHistoryPage = page; this.draftHistoryCursor = cursor; }
    } catch (_) {
      if (this.draftHistoryCurrent(library)) {
        this.draftHistoryStale = !!this.draftHistorySelected; this.draftHistoryNotice = '草稿历史读取失败，请刷新。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private async selectDraftHistory(row: DraftHistoryRow): Promise<void> {
    if (!this.draftHistoryOpen || !this.draftActionsAvailable()) { return; }
    if (this.pendingDraftArchive(row)) {
      await this.refreshDraftHistory(this.draftHistoryCursor, row);
      return;
    }
    const library = this.libraryScope;
    this.draftActionBusy = true; this.draftHistoryNotice = '';
    try { await this.inspectDraftHistory(row, library); }
    catch (_) {
      if (this.draftHistoryCurrent(library)) {
        this.clearDraftHistorySelection(); this.draftHistoryNotice = '草稿历史读取失败，请刷新。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private async archiveDraftHistory(): Promise<void> {
    const row = this.draftHistorySelected;
    if (!row || row.archive_operation || this.draftHistoryBlocked || this.draftHistoryStale || this.pendingDraftArchive(row) ||
      !this.draftHistoryOpen || !this.draftActionsAvailable()) { return; }
    const library = this.libraryScope;
    const attempt: DraftArchiveAttempt = { library: library, row: row, operation: util.generateRandomUUID(true) };
    const command = new DraftHistoryCommand(); command.action = 'draft_history_archive';
    command.draft_history.proof = copyHistoryProof(row); command.draft_history.operation = attempt.operation;
    this.draftHistoryPending = this.draftHistoryPending.concat([attempt]);
    this.draftActionBusy = true; this.draftHistoryNotice = '';
    try {
      const reply = await this.sendDraftHistory(command, library);
      if (!this.draftHistoryCurrent(library)) { return; }
      if (!reply.ok && reply.effect === 'not_committed' && reply.error === 'DraftHistoryArchiveCapacity') {
        this.finishDraftArchive(attempt); this.draftHistoryNotice = '草稿归档额度已满。'; return;
      }
      if (!reply.ok || reply.effect !== 'committed') { throw new Error('DraftHistoryArchiveReceiptChanged'); }
      this.showDraftHistory(historyWithArchive(row, attempt.operation), reply, library);
      try {
        const page = await this.readDraftHistoryPage(this.draftHistoryCursor, library);
        if (this.draftHistoryCurrent(library)) { this.draftHistoryPage = page; }
      } catch (_) {
        if (this.draftHistoryCurrent(library)) {
          // Do not offer the obsolete unarchived marker for a second selection.
          this.draftHistoryPage = undefined;
          this.draftHistoryNotice = '操作已确认，但列表尚未刷新。请刷新查看最新状态。';
        }
      }
    } catch (_) {
      if (this.draftHistoryCurrent(library)) { this.draftHistoryNotice = '归档结果尚未确认，请刷新核对原记录。'; }
    } finally { this.draftActionBusy = false; }
  }
  private async exportDraftHistory(): Promise<void> {
    const row = this.draftHistorySelected, files = this.attachmentFiles;
    if (!row || !files || !this.draftHistoryOpen || !this.draftActionsAvailable() ||
      this.draftHistoryStale || this.pendingDraftArchive(row)) { return; }
    const command = new DraftHistoryCommand(); command.action = 'draft_history_export'; command.draft_history.proof = copyHistoryProof(row);
    this.draftActionBusy = true; this.draftHistoryNotice = '';
    try {
      const saved = await files.exportToPicker(JSON.stringify(command), `morrow-draft-history-${Date.now()}.json`,
        async (wire: string, fd: number): Promise<string> => {
          const result = await workbench.exportFd(wire, fd);
          if (!this.pageAlive || !this.foreground || !this.draftHistoryOpen) { throw new Error('DraftHistoryClosed'); }
          return result;
        }, true);
      if (this.pageAlive) { this.draftHistoryNotice = saved ? '历史记录已导出。' : ''; }
    } catch (error) {
      if (this.pageAlive) {
        this.draftHistoryNotice = error instanceof ExportDestinationError ? '草稿导出结果待核对，请检查目标文件。' : '草稿导出未完成。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private handoffRecoveryCurrent(): boolean {
    return this.pageAlive && this.foreground && this.draftsOpen && this.handoffRecoveryOpen;
  }
  private handoffRecoverySplit(): boolean { return this.studioDialogWidth(668) >= 620; }
  private openHandoffRecovery(): void {
    if (!this.draftActionsAvailable()) { return; }
    this.handoffRecoveryOpen = true; this.handoffRecoveryPage = undefined; this.handoffRecoveryDetail = undefined;
    this.handoffRecoveryAfter = ''; this.handoffRecoveryNotice = ''; this.handoffRecoveryReadRequired = false;
    this.refreshHandoffRecovery('');
  }
  private async readHandoffRecoveryPage(after: string): Promise<void> {
    const reply = await workbench.send(JSON.stringify(new HandoffRecoveryCommand('list', after)));
    const page = reply.handoff_recovery?.page;
    if (!reply.ok || reply.effect !== 'not_committed' || !page || reply.handoff_recovery?.detail !== null) {
      throw new Error('Incomplete handoff page');
    }
    validateHandoffPage(page, after);
    if (this.handoffRecoveryCurrent()) {
      this.handoffRecoveryPage = page; this.handoffRecoveryAfter = after;
    }
  }
  private async readHandoffRecoveryDetail(proof: EditorIntentProof, cardId: string,
    step: string = 'read', observed: string = ''): Promise<HandoffDetail> {
    const reply = await workbench.send(JSON.stringify(new HandoffRecoveryCommand(step, '', proof, observed)));
    const detail = reply.handoff_recovery?.detail;
    if (!reply.ok && reply.effect === 'not_committed') { throw new HandoffOperationRejected(reply.error); }
    if (!reply.ok || reply.effect !== (step === 'read' ? 'not_committed' : 'committed') ||
      !detail || reply.handoff_recovery?.page !== null) { throw new Error('Incomplete handoff detail'); }
    validateHandoffDetail(detail, proof, cardId);
    return detail;
  }
  private async refreshHandoffRecovery(after: string, keepSelected: boolean = false): Promise<void> {
    if (!this.handoffRecoveryCurrent() || !this.draftActionsAvailable()) { return; }
    const linkedSave = this.saveRecoveryOpen ? this.saveRecoveryDetail?.row : undefined;
    const row = linkedSave ?? (keepSelected ? this.handoffRecoveryDetail?.row : undefined);
    if (!row) { this.handoffRecoveryDetail = undefined; }
    this.draftActionBusy = true; this.handoffRecoveryNotice = '';
    try {
      if (!linkedSave) { await this.readHandoffRecoveryPage(after); }
      if (row && this.handoffRecoveryCurrent()) {
        const detail = await this.readHandoffRecoveryDetail(row.proof, row.card_id);
        if (this.handoffRecoveryCurrent()) { this.handoffRecoveryDetail = detail; }
      }
      if (this.handoffRecoveryCurrent()) { this.handoffRecoveryReadRequired = false; }
    } catch (_) {
      if (this.handoffRecoveryCurrent()) {
        this.handoffRecoveryReadRequired = !!row;
        this.handoffRecoveryNotice = '无法完成操作，请刷新并核对记录。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private async selectHandoffRecovery(row: HandoffRow): Promise<void> {
    if (!this.handoffRecoveryCurrent() || !this.draftActionsAvailable()) { return; }
    this.draftActionBusy = true; this.handoffRecoveryNotice = '';
    try {
      const detail = await this.readHandoffRecoveryDetail(row.proof, row.card_id);
      if (this.handoffRecoveryCurrent()) {
        this.handoffRecoveryDetail = detail; this.handoffRecoveryReadRequired = false;
      }
    } catch (_) {
      if (this.handoffRecoveryCurrent()) {
        this.handoffRecoveryDetail = undefined;
        this.handoffRecoveryNotice = '无法完成操作，请刷新并核对记录。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private canActOnHandoff(detail: HandoffDetail, step: HandoffStep): boolean {
    const session = this.businessSession, current = this.handoffRecoveryDetail;
    return this.handoffRecoveryCurrent() && this.draftActionsAvailable() && this.editorIdleForRead() &&
      !this.handoffRecoveryReadRequired && !this.businessHandoff && !!current && current.observed === detail.observed &&
      handoffSteps(detail).includes(step) && (!this.businessPending() ||
        !!session?.proof && !session.unknown && !session.saving && sameEditorIntentProof(session.proof, detail.row.proof));
  }
  private confirmHandoffRecovery(detail: HandoffDetail, step: HandoffStep): void {
    if (!this.canActOnHandoff(detail, step)) { return; }
    this.getUIContext().showAlertDialog({ title: this.t('确认处理草稿交接'), message: this.t(handoffActionPrompt(step)),
      primaryButton: { value: this.t('返回'), action: () => {} },
      secondaryButton: { value: this.t(handoffActionLabel(step)), action: () => { this.actOnHandoffRecovery(detail, step); } } });
  }
  private async actOnHandoffRecovery(detail: HandoffDetail, step: HandoffStep): Promise<void> {
    if (!this.canActOnHandoff(detail, step)) { return; }
    this.draftActionBusy = true; this.handoffRecoveryNotice = '';
    try {
      const updated = await this.readHandoffRecoveryDetail(detail.row.proof, detail.row.card_id, step, detail.observed);
      if (updated.row.status !== handoffResult(step)) { throw new Error('Handoff result status differs'); }
      const original = this.businessSession?.proof;
      if (original && sameEditorIntentProof(original, detail.row.proof)) {
        this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined;
        this.businessSession = undefined; this.businessBinding = undefined; this.businessChanged();
      }
      if (!this.pageAlive || !this.handoffRecoveryOpen) { return; }
      this.handoffRecoveryDetail = updated;
      if (!this.handoffRecoveryCurrent()) {
        this.handoffRecoveryNotice = '操作已确认，但列表尚未刷新。请刷新查看最新状态。';
        return;
      }
      this.handoffRecoveryNotice = '操作已确认保存。';
      try {
        await this.loadDrafts(); await this.loadBusinessIntents();
        if (!this.saveRecoveryOpen) { await this.readHandoffRecoveryPage(this.handoffRecoveryAfter); }
      } catch (_) {
        if (this.handoffRecoveryCurrent()) { this.handoffRecoveryNotice = '操作已确认，但列表尚未刷新。请刷新查看最新状态。'; }
      }
    } catch (error) {
      if (this.pageAlive && this.handoffRecoveryOpen) {
        this.handoffRecoveryReadRequired = true;
        this.handoffRecoveryNotice = error instanceof HandoffOperationRejected ?
          '无法完成操作，请刷新并核对记录。' : '交接结果尚未确认，请刷新核对原记录。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private saveRecoveryCurrent(): boolean {
    return this.pageAlive && this.foreground && this.draftsOpen && this.saveRecoveryOpen && !this.handoffRecoveryOpen;
  }
  private openSaveRecovery(): void {
    if (!this.draftActionsAvailable()) { return; }
    this.saveRecoveryOpen = true; this.saveRecoveryPage = undefined; this.saveRecoveryDetail = undefined;
    this.saveRecoveryAfter = ''; this.saveRecoveryNotice = ''; this.saveRecoveryReadRequired = false;
    this.refreshSaveRecovery('');
  }
  private async readSaveRecoveryPage(after: string): Promise<void> {
    const reply = await workbench.send(JSON.stringify(new SaveRecoveryCommand('list', after)));
    const page = reply.editor_recovery?.page;
    if (!reply.ok || reply.effect !== 'not_committed' || !page || reply.editor_recovery?.detail !== null) {
      throw new Error('Incomplete editor save recovery page');
    }
    validateSaveRecoveryPage(page, after);
    if (this.saveRecoveryCurrent()) { this.saveRecoveryPage = page; this.saveRecoveryAfter = after; }
  }
  private async readSaveRecoveryDetail(row: SaveRecoveryRow, step: string = 'read', observed: string = ''): Promise<SaveRecoveryDetail> {
    const command = new SaveRecoveryCommand(step, '', row.proof, observed);
    const reply = await workbench.send(JSON.stringify(command));
    const detail = reply.editor_recovery?.detail;
    if (!reply.ok) { throw new DraftSaveFailure(reply.effect === 'not_committed', reply.error); }
    if (reply.effect !== (step === 'read' ? 'not_committed' : 'committed') ||
      !detail || reply.editor_recovery?.page !== null) { throw new Error('Incomplete editor save recovery detail'); }
    validateSaveRecoveryDetail(detail, row);
    return detail;
  }
  private async refreshSaveRecovery(after: string, row?: SaveRecoveryRow): Promise<void> {
    if (!this.saveRecoveryCurrent() || !this.draftActionsAvailable()) { return; }
    this.draftActionBusy = true; this.saveRecoveryNotice = '';
    try {
      await this.readSaveRecoveryPage(after);
      const detail = row && this.saveRecoveryCurrent() ? await this.readSaveRecoveryDetail(row) : undefined;
      if (this.saveRecoveryCurrent()) {
        this.saveRecoveryDetail = detail; this.saveRecoveryReadRequired = false;
      }
    } catch (_) {
      if (this.saveRecoveryCurrent()) {
        this.saveRecoveryReadRequired = true;
        this.saveRecoveryNotice = '未能完成核对，原提案仍保留。请刷新后重试。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private async selectSaveRecovery(row: SaveRecoveryRow): Promise<void> {
    if (!this.saveRecoveryCurrent() || !this.draftActionsAvailable()) { return; }
    this.draftActionBusy = true; this.saveRecoveryNotice = '';
    try {
      const detail = await this.readSaveRecoveryDetail(row);
      if (this.saveRecoveryCurrent()) {
        this.saveRecoveryDetail = detail; this.saveRecoveryReadRequired = false;
      }
    } catch (_) {
      if (this.saveRecoveryCurrent()) {
        this.saveRecoveryDetail = undefined;
        this.saveRecoveryNotice = '未能完成核对，原提案仍保留。请刷新后重试。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private canActOnSaveRecovery(detail: SaveRecoveryDetail, step: SaveRecoveryStep): boolean {
    const session = this.businessSession, current = this.saveRecoveryDetail;
    return this.saveRecoveryCurrent() && this.draftActionsAvailable() && this.editorIdleForRead() &&
      !this.saveRecoveryReadRequired && !this.businessHandoff && !!current && current.observed === detail.observed &&
      saveRecoverySteps(detail).includes(step) && (!this.businessPending() ||
        !!session?.proof && !session.saving && sameEditorIntentProof(session.proof, detail.row.proof));
  }
  private requestSaveRecoveryStep(detail: SaveRecoveryDetail, step: SaveRecoveryStep): void {
    if (!this.canActOnSaveRecovery(detail, step)) { return; }
    if (step !== 'abandon') { this.actOnSaveRecovery(detail, step); return; }
    this.getUIContext().showAlertDialog({
      title: this.t('放弃旧编辑'), message: this.t('放弃原保存请求，保留草稿和当前卡片。'),
      primaryButton: { value: this.t('返回'), action: () => {} },
      secondaryButton: { value: this.t('放弃旧编辑'), action: () => { this.actOnSaveRecovery(detail, step); } }
    });
  }
  private async actOnSaveRecovery(detail: SaveRecoveryDetail, step: SaveRecoveryStep): Promise<void> {
    if (!this.canActOnSaveRecovery(detail, step)) { return; }
    this.draftActionBusy = true; this.saveRecoveryNotice = '';
    try {
      const updated = await this.readSaveRecoveryDetail(detail.row, step, detail.observed);
      if (updated.row.status !== saveRecoveryResult(step, detail.newer_draft)) { throw new Error('Editor recovery result changed'); }
      const original = this.businessSession?.proof;
      if (original && sameEditorIntentProof(original, detail.row.proof)) {
        this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined;
        this.businessSession = undefined; this.businessBinding = undefined; this.businessChanged();
      }
      if (!this.pageAlive || !this.saveRecoveryOpen) { return; }
      this.saveRecoveryDetail = updated;
      if (!this.saveRecoveryCurrent()) { return; }
      try {
        if (updated.current) { await this.refreshAfterBusiness(detail.row.card_id); }
        else { await this.loadDrafts(); await this.loadBusinessIntents(); }
        await this.readSaveRecoveryPage(this.saveRecoveryAfter);
      } catch (_) {
        if (this.saveRecoveryCurrent()) { this.saveRecoveryNotice = '操作已确认，但列表尚未刷新。请刷新查看最新状态。'; }
      }
    } catch (error) {
      if (this.pageAlive && this.saveRecoveryOpen) {
        this.saveRecoveryReadRequired = true;
        this.saveRecoveryNotice = error instanceof DraftSaveFailure && error.knownRejected ?
          '未能完成核对，原提案仍保留。请刷新后重试。' : '操作结果尚未确认，请刷新核对原记录。';
      }
    } finally { this.draftActionBusy = false; }
  }
  private draftChanged(): void {
    const draft = this.editorDraft;
    this.pendingDraftWrite = draft?.unknown ? (draft.canInspectPending ||
      (this.draftWorking && !draft.conflicted) ? draft.pending ?? '' : '') : undefined;
    if (!draft) { return; }
    if (this.draftRetiredIdentity === draft.scope.draft_id) {
      this.draftStatus = '旧草稿已清理，较新的输入仅在当前编辑器中，尚未写入新草稿。'; return;
    }
    if (this.draftCaptureIncomplete && this.retirementInput?.size > 0) {
      this.draftStatus = '清理期间有新的输入，仅保留在当前编辑器，尚未写入新草稿'; return;
    }
    const values = JSON.stringify(draft.current);
    if (values !== this.attachmentEditingValues) { this.attachmentEditingValues = values; this.attachmentEditEpoch++; }
    this.refreshEditorAssets();
    this.updateInlineImages();
    this.draftStatus = this.rawFork ? this.rawForkStatus || '完整输入正在接续保留' : draft.unknown ? '草稿回复未确认，原请求已保留' : draft.conflicted ? '草稿世代已变化，请核对' :
      draft.error.length > 0 ? '草稿保存失败：' + draft.error : draft.saving ? '正在保留草稿…' :
      draft.dirty ? '草稿等待保存' : draft.confirmed ? '草稿已保留' : '';
    const confirmed = draft.confirmed;
    if (confirmed && confirmed.active && confirmed.current_active && confirmed.generation === confirmed.current_generation) {
      const others = this.draftRecords.filter((r: DraftRecord) => r.scope.draft_id !== confirmed.scope.draft_id);
      this.draftRecords = others.concat([confirmed]);
    }
  }
  private draftField(name: string): DraftTextValue {
    return name === 'title' ? this.editorValues.title : name === 'description' ? this.editorValues.description :
      name === 'hypothesis' ? this.editorValues.hypothesis : name === 'conclusion' ? this.editorValues.conclusion : this.editorValues.todos;
  }
  private newCardTodos(): boolean {
    return this.editorDraft?.scope.source_kind === 1 || !!this.ownedTodosBaseline &&
      this.ownedTodosBaseline.qualified && this.ownedTodosBaseline.confirmed?.card_id === this.editorDraft?.scope.card_id;
  }
  // Only older HMOS journals can have a pending task in a versioned body edit.
  // Even whitespace belongs to the user until explicitly cleared.
  private hasRecoveredTaskInput(): boolean {
    return !this.newCardTodos() && (this.taskText.length > 0 || this.editorValues.todos.text.length > 0 ||
      this.draftCaptureBlocked.has('todos'));
  }
  private canResumeTaskInput(): boolean {
    const draft = this.editorDraft, card = this.current();
    if (!draft || !card || !this.editorOpen || !this.hasRecoveredTaskInput() || this.ownedTodosBaseline ||
      (this.editorBusinessMode !== 'current_v2' && this.editorBusinessMode !== 'edit') ||
      card.deleted || !this.hasVersionedTasks(card) || card.tasks.length >= 128) { return false; }
    const scope = draft.scope, record = draft.confirmed;
    // Only a plain draft can follow the task receipt onto the next source.
    return scope.source_kind === 0 && scope.card_id === card.id && scope.source_revision === card.revision &&
      scope.source === card.source && !record?.fork_link && !record?.business_link;
  }
  private recoveredTaskHint(): string {
    return this.t(this.canResumeTaskInput() && this.taskText.trim().length > 0 ?
      '草稿中有未添加的待办。请先添加，或复制后清空输入框，再保存正文。' :
      '此草稿不能直接添加待办。请复制文字并清空输入框，再保存正文。');
  }
  private directOwner(key: string): string { return key === 'taskRename' ? this.attachmentEditorIdentity + ':' + this.taskEditId : this.attachmentEditorIdentity; }
  private directValue(key: string): DraftTextValue { return key === 'taskRename' ? this.taskRenameValue : this.draftField(key); }
  private directInputCurrent(owner: string, key: string, revision: number, value: DraftTextValue): boolean {
    return this.pageAlive && this.foreground && this.editorOpen && !!this.editorDraft && !this.editorDraft.disposed &&
      !this.editorViewRevoked && !this.draftRetiring && !this.draftRetirementUnknown && this.draftRetiredIdentity !== this.editorDraft.scope.draft_id &&
      !this.draftCaptureBlocked.has(key) && owner === this.directOwner(key) &&
      this.inputRevisions.get(key) === revision && (key !== 'taskRename' || !!this.taskEditId) && samePasteTarget(value, this.directValue(key));
  }
  private bindInputRules(): void {
    // A foreground rebind must not make a changed-then-restored task look
    // like the original revision still awaiting its receipt.
    const todoRevision = this.inputRevisions.get('todos') ?? 0;
    this.directInput.stop(); this.inputPolicy.stop(); this.inputRevisions.clear();
    for (const key of ['title', 'description', 'hypothesis', 'conclusion', 'todos']) {
      if (key === 'todos' && this.newCardTodos()) { this.directInput.unbind(key); continue; }
      const revision = key === 'todos' ? todoRevision : 0;
      this.inputRevisions.set(key, revision);
      this.directInput.bind(key, key, this.directOwner(key), revision, copyText(this.directValue(key)));
    }
    this.directInput.unbind('taskRename');
    if (this.taskEditId) { this.inputRevisions.set('taskRename', 0); this.directInput.bind('taskRename', 'todos', this.directOwner('taskRename'), 0, copyText(this.taskRenameValue)); }
    this.todoInputValue = copyText(this.editorValues.todos); this.todoInputRevision++; this.todoBusinessReady = !this.newCardTodos();
    this.directInputChanged();
  }
  private captureDirectInput(key: string, preview: boolean = false): void {
    if (key === 'todos' && this.newCardTodos()) {
      this.todoInputValue = copyText(this.editorValues.todos); this.todoInputRevision++; this.todoBusinessReady = false; return;
    }
    const revision = (this.inputRevisions.get(key) ?? 0) + 1; this.inputRevisions.set(key, revision);
    this.directInput.capture(key, this.directOwner(key), revision, copyText(this.directValue(key)), preview);
  }
  // A paste/import has already passed its own full-value preflight. Adopt its
  // final selection before binding; keyboard formatting must not reissue it.
  private adoptExternalInput(name: string, input: DraftTextValue): void {
    const value = copyText(input);
    if (name === 'title') { this.editorValues.title = value; this.title = value.text; }
    else if (name === 'description') { this.editorValues.description = value; this.description = value.text; }
    else if (name === 'hypothesis') { this.editorValues.hypothesis = value; this.hypothesis = value.text; }
    else if (name === 'conclusion') { this.editorValues.conclusion = value; this.conclusion = value.text; }
    else { this.editorValues.todos = value; this.taskText = value.text; }
    this.editorInputEpoch++; if (name !== 'todos') { this.dirty = true; }
    this.draftCaptureBlocked.delete(name); this.draftCaptureIncomplete = this.draftCaptureBlocked.size > 0;
    if (name === 'todos' && this.newCardTodos()) {
      this.todoInputValue = copyText(value); this.todoInputRevision++; this.todoBusinessReady = false;
    } else {
      const revision = (this.inputRevisions.get(name) ?? 0) + 1; this.inputRevisions.set(name, revision);
      this.directInput.bind(name, name, this.directOwner(name), revision, value);
    }
    this.editorDraft!.update(copyValues(this.editorValues)); this.refreshFieldCount(name);
  }
  private retirementCapture(name: string, value: string, preview?: PreviewText, start?: number, end?: number): boolean {
    if (!this.draftRetiring && !this.draftRetirementUnknown && this.draftRetiredIdentity !== this.editorDraft?.scope.draft_id) { return false; }
    if (!this.retirementInput) { this.retirementInput = new Map(); }
    this.retirementInput.set(name + (start === undefined ? ':text' : ':selection'), JSON.stringify({ value: value, preview: preview, start: start, end: end }));
    this.editorInputEpoch++; this.draftCaptureBlocked.add(name); this.draftCaptureIncomplete = true;
    const field = this.draftField(name), candidate = preview?.value ?? '', offset = preview?.offset ?? -1;
    if (start !== undefined && end !== undefined) {
      if (Number.isInteger(start) && Number.isInteger(end) && start >= -1 && end >= -1 && start <= field.text.length && end <= field.text.length) {
        field.selection_base = start; field.selection_extent = end;
      }
    } else if (name !== 'todos' || !this.newCardTodos()) {
      if (name === 'title') { this.title = value; }
      else if (name === 'description') { this.description = value; }
      else if (name === 'hypothesis') { this.hypothesis = value; }
      else if (name === 'conclusion') { this.conclusion = value; }
      else { this.taskText = value; }
      if (!candidate.length || (Number.isInteger(offset) && offset >= 0 && offset <= value.length)) {
        field.text = candidate.length ? value.slice(0, offset) + candidate + value.slice(offset) : value;
        field.composing_start = candidate.length ? offset : -1; field.composing_end = candidate.length ? offset + candidate.length : -1;
        if (field.selection_base > field.text.length) { field.selection_base = -1; }
        if (field.selection_extent > field.text.length) { field.selection_extent = -1; }
      }
    }
    // This callback cannot acquire a write on a possibly retired identity.
    // Keep the complete SDK event locally and revoke close/save qualification.
    this.draftStatus = '清理期间有新的输入，仅保留在当前编辑器，尚未写入新草稿';
    this.message = this.draftStatus; return true;
  }
  private directInputChanged(): void {
    this.inputRulesRevision++;
    const keys = ['title', 'description', 'hypothesis', 'conclusion', 'todos', 'taskRename'];
    this.inputRulesMessage = keys.map((key: string): string => { const state = this.directInput?.view(key); return state?.error || state?.notice || ''; })
      .filter((value: string): boolean => value.length > 0).join('\n');
  }
  private applyDirectInput(proposal: EditorDirectInputProposal, owned: () => boolean): number | undefined {
    if (!owned() || !this.directInputCurrent(proposal.owner, proposal.key, proposal.revision, proposal.expected) ||
      proposal.value.composing_start !== -1 || proposal.value.composing_end !== -1) { return undefined; }
    const value = copyText(proposal.value), key = proposal.key;
    if (key === 'taskRename') { this.taskRenameValue = value; this.taskRenameText = value.text; }
    else {
      if (key === 'title') { this.editorValues.title = value; this.title = value.text; }
      else if (key === 'description') { this.editorValues.description = value; this.description = value.text; }
      else if (key === 'hypothesis') { this.editorValues.hypothesis = value; this.hypothesis = value.text; }
      else if (key === 'conclusion') { this.editorValues.conclusion = value; this.conclusion = value.text; }
      else { this.editorValues.todos = value; this.taskText = value.text; }
      if (key !== 'todos') { this.dirty = true; }
      this.editorDraft!.update(copyValues(this.editorValues));
    }
    this.editorInputEpoch++; const revision = proposal.revision + 1; this.inputRevisions.set(key, revision);
    if (key !== 'taskRename') { this.draftSelectionPending.add(key); if (this.draftFocusedFields.has(key)) { this.restoreSelection(key); } }
    else {
      const editor = this.attachmentEditorIdentity, task = this.taskEditId;
      setTimeout((): void => {
        if (this.attachmentEditorIdentity === editor && this.taskEditId === task && this.directInputCurrent(proposal.owner, key, revision, value)) {
          const start = Math.min(value.selection_base, value.selection_extent), end = Math.max(value.selection_base, value.selection_extent);
          if (start >= 0 && end >= 0) { if (start === end) { this.taskRenameController.caretPosition(start); } else { this.taskRenameController.setTextSelection(start, end, { menuPolicy: MenuPolicy.HIDE }); } }
        }
      }, 16);
    }
    this.refreshFieldCount(key); return revision;
  }
  private inputReadyFor(action: string, passiveCapture: boolean = false): boolean {
    if (this.draftRetiredIdentity && this.draftRetiredIdentity === this.editorDraft?.scope.draft_id) { return false; }
    if (action === 'create' || action === 'edit') {
      const emptyCaptureTodos = passiveCapture && this.editorValues.todos.text === '' &&
        this.editorValues.todos.composing_start === -1 && this.editorValues.todos.composing_end === -1;
      return ['title', 'description', 'hypothesis', 'conclusion'].every((key: string): boolean => this.directInput.canConfirm(key)) &&
        (!this.newCardTodos() || this.todoBusinessReady || emptyCaptureTodos);
    }
    return action === 'task_add' ? this.directInput.canConfirm('todos') : action === 'task_rename' ? this.directInput.canConfirm('taskRename') : true;
  }
  private retryInputRules(): void {
    for (const key of ['title', 'description', 'hypothesis', 'conclusion', 'todos', 'taskRename']) { this.directInput.retry(key); }
  }
  private captureTodoRows(value: DraftTextValue, owner: string): number | undefined {
    if (owner === this.attachmentEditorIdentity && this.pageAlive && this.editorOpen && this.editorDraft &&
        this.retirementCapture('todos', JSON.stringify(value))) { return undefined; }
    if (!this.pageAlive || !this.editorOpen || !this.editorDraft || this.editorDraft.disposed || !this.newCardTodos() ||
      owner !== this.attachmentEditorIdentity || !this.editorTextEnabled('todos') || this.draftRestoreInput) { return undefined; }
    this.editorValues.todos = copyText(value); this.taskText = value.text; this.dirty = true; this.editorInputEpoch++;
    this.retirementInput?.delete('todos:text'); this.retirementInput?.delete('todos:selection');
    this.todoInputValue = copyText(value); this.todoInputRevision++; this.todoBusinessReady = false;
    this.draftCaptureBlocked.delete('todos'); this.draftCaptureIncomplete = this.draftCaptureBlocked.size > 0;
    this.editorDraft.update(copyValues(this.editorValues)); this.refreshFieldCount('todos'); return this.todoInputRevision;
  }
  private todoRowsCurrent(owner: string, revision: number, value: DraftTextValue): boolean {
    return this.pageAlive && this.foreground && this.editorOpen && !!this.editorDraft && !this.editorDraft.disposed && this.newCardTodos() &&
      owner === this.attachmentEditorIdentity && revision === this.todoInputRevision && samePasteTarget(value, this.editorValues.todos);
  }
  private todoRowsStatus(status: EditorTodosStatus): void {
    if (this.draftRetiring || this.draftRetirementUnknown || this.draftRetiredIdentity === this.editorDraft?.scope.draft_id) { return; }
    if (this.draftCaptureBlocked.has('todos') && this.retirementInput?.has('todos:text')) { return; }
    if (!this.todoRowsCurrent(status.owner, status.revision, status.value)) { return; }
    this.todoBusinessReady = status.business_ready; this.todoFormatPending = status.format_pending;
    if (status.raw_capture_complete) { this.draftCaptureBlocked.delete('todos'); } else { this.draftCaptureBlocked.add('todos'); }
    this.draftCaptureIncomplete = this.draftCaptureBlocked.size > 0;
  }
  private canRestoreTodoPasteFocus(owner: string, revision: number): boolean {
    const paste = this.todoPasteFocus;
    return !!paste && paste.owner === owner && paste.revision === revision && revision === this.todoInputRevision &&
      paste.intent === this.editorFocusIntent && this.foreground && this.ownsEditorView(owner) &&
      this.topStudioDialog() === 'editor' && !this.studioClosing;
  }
  private verticalBounds(element: string): number[] {
    try {
      const context = this.getUIContext(), bounds = context.getComponentUtils().getRectangleById(element);
      const top = context.px2vp(bounds.windowOffset.y), bottom = top + context.px2vp(bounds.size.height);
      return Number.isFinite(top) && Number.isFinite(bottom) && bottom > top ? [top, bottom] : [];
    } catch (_) { return []; }
  }
  private revealTodoRow(owner: string, element: string): void {
    const revision = this.todoInputRevision;
    setTimeout((): void => {
      if (!this.ownsEditorView(owner) || !this.newCardTodos() || revision !== this.todoInputRevision || !this.foreground) { return; }
      try {
        const context = this.getUIContext(), row = context.getComponentUtils().getRectangleById(element), bounds = this.verticalBounds('editor-scroll');
        const top = context.px2vp(row.windowOffset.y), bottom = top + context.px2vp(row.size.height);
        if (bounds.length === 2 && Number.isFinite(top) && Number.isFinite(bottom)) {
          this.editorScroller.scrollBy(0, top < bounds[0] ? top - bounds[0] : bottom > bounds[1] ? bottom - bounds[1] : 0);
        }
      } catch (_) {} // A changed/unmounted row is never replaced by a guessed target.
    }, 16);
  }
  private fieldCountIndex(name: string): number {
    return name === 'title' ? 0 : name === 'description' ? 1 : name === 'hypothesis' ? 2 : name === 'conclusion' ? 3 : name === 'todos' ? 4 : 5;
  }
  private setFieldCount(name: string, label: string): void {
    const labels = this.fieldCountLabels.slice(); labels[this.fieldCountIndex(name)] = label; this.fieldCountLabels = labels;
  }
  private fieldCountLabel(name: string): string { return this.fieldCountLabels[this.fieldCountIndex(name)] || '计数中…'; }
  private refreshFieldCounts(): void {
    for (const name of ['title', 'description', 'hypothesis', 'conclusion', 'todos']) { this.refreshFieldCount(name); }
    if (this.taskEditId) { this.refreshFieldCount('taskRename'); }
  }
  private async refreshFieldCount(name: string): Promise<void> {
    const draft = this.editorDraft, editor = this.attachmentEditorIdentity, task = this.taskEditId;
    if (!this.pageAlive || !this.foreground || !this.editorOpen || !draft || draft.disposed) { return; }
    const rename = name === 'taskRename', field = rename ? 'todos' : name;
    const snapshot = copyText(rename ? this.taskRenameValue : this.draftField(name));
    const epoch = (this.fieldCountEpochs.get(name) ?? 0) + 1; this.fieldCountEpochs.set(name, epoch);
    const owned = (): boolean => this.pageAlive && this.foreground && this.editorOpen && this.editorDraft === draft && !draft.disposed &&
      this.attachmentEditorIdentity === editor && this.fieldCountEpochs.get(name) === epoch &&
      (!rename || this.taskEditId === task) && samePasteTarget(snapshot, rename ? this.taskRenameValue : this.draftField(name));
    this.setFieldCount(name, '计数中…');
    try {
      const result = await this.fieldPolicy.checkField(field, snapshot.text, owned);
      if (!owned()) { return; }
      this.setFieldCount(name, result.grapheme_count < 0 ? '计数未确认，完整输入已保留' :
        result.grapheme_count.toString() + ' / ' + editorFieldLimit(field).toString() + (result.ok ? '' : ' · 超出字数，完整输入已保留'));
    } catch (_) { if (owned()) { this.setFieldCount(name, '计数未确认，完整输入已保留'); } }
  }
  private taskRenameChanged(value: string, preview?: PreviewText): void {
    this.editorInputEpoch++; this.taskRenameText = value;
    const candidate = preview?.value ?? '', offset = preview?.offset ?? -1;
    const valid = candidate.length === 0 || (Number.isInteger(offset) && offset >= 0 && offset <= value.length);
    this.taskRenameValue.text = valid && candidate ? value.slice(0, offset) + candidate + value.slice(offset) : value;
    this.taskRenameValue.composing_start = candidate.length > 0 ? Math.max(0, offset) : -1;
    this.taskRenameValue.composing_end = candidate.length > 0 ? Math.max(0, offset) + candidate.length : -1;
    this.captureDirectInput('taskRename', candidate.length > 0);
    this.refreshFieldCount('taskRename');
  }
  private reviewChanged(): void {
    if (!this.previewReviewBody) { return; }
    // A different saved snapshot always starts as source, even if it has the same text.
    this.previewReviewBody = false;
    this.updateMarkdown();
  }
  private canUseReviewBody(record: DraftRecord): boolean {
    return this.draftActionsAvailable() && this.topStudioDialog() === 'drafts' &&
      !!this.draftReview && this.sameDraftSnapshot(record, this.draftReview);
  }
  private toggleReviewBody(record: DraftRecord): void {
    if (!this.canUseReviewBody(record)) { return; }
    this.previewReviewBody = !this.previewReviewBody;
    this.updateMarkdown();
  }
  private previewedDraft(): DraftRecord | undefined {
    return this.draftsOpen && this.previewReviewBody && !this.editorOpen ? this.draftReview : undefined;
  }
  private updateMarkdown(): void {
    const review = this.previewedDraft();
    if (review) {
      this.markdown.update('review:' + this.libraryScope + ':' + review.request_sha256,
        review.values.description.text, this.pageAlive && !!review.values.description.text.trim());
      this.updateInlineImages(); return;
    }
    const detail = this.cards.find((c: CardView): boolean => c.id === this.detailId);
    if (detail && !this.editorOpen) {
      this.markdown.update('detail:' + detail.id + ':' + detail.revision, detail.description, this.pageAlive); this.updateInlineImages(); return;
    }
    this.markdown.update(this.editorDraft?.scope.draft_id ?? '', this.description, this.pageAlive && this.editorOpen && this.previewBody);
    this.updateInlineImages();
  }
  private updateInlineImages(): void {
    const review = this.previewedDraft();
    const card = !this.editorOpen && !review ? this.cards.find((value: CardView): boolean => value.id === this.detailId) : undefined;
    const enabled = this.pageAlive && (!!review || !!card || this.editorOpen && this.previewBody);
    const assets: AssetView[] = !enabled ? [] : review ?
      review.assets.map((pin: StoredAsset): AssetView => storedAssetView(pin)) : card?.assets ?? this.editorAssets;
    const pins = review?.assets ?? (this.editorOpen ? this.editorDraft?.confirmed?.assets : undefined);
    this.markdownAssets = assets.map((asset: AssetView): MarkdownAttachment => {
      const value = new MarkdownAttachment(); value.id = asset.id; value.name = asset.name; value.kind = asset.kind;
      const pin = pins?.find((item: StoredAsset): boolean => item.selection.asset_id === asset.id &&
        item.display_name === asset.name && item.sha256 === asset.sha256 && item.byte_length === asset.byte_length);
      if (pin) { value.aliases = pin.selection.aliases.slice(); }
      return value;
    });
    const targets: ImageReadTarget[] = [];
    if (enabled) {
      for (const href of collectMarkdownImages(this.markdownDoc)) {
        const resolved = resolveMarkdownImage(href, this.markdownAssets);
        const asset = assets.find((value: AssetView): boolean => value.id === resolved.attachment_id);
        if (resolved.kind !== 'attachment' || !asset || targets.some((target: ImageReadTarget): boolean => target.id === asset.id)) { continue; }
        try {
          const target = new ImageReadTarget(); target.id = asset.id; target.name = asset.name; target.byte_length = asset.byte_length;
          target.sha256 = asset.sha256;
          target.request = this.attachmentReadRequest(asset, card, review); targets.push(target);
        } catch (_) {} // The renderer shows unavailable metadata rather than opening a source path.
      }
    }
    this.inlineImages.update(targets);
  }
  private openInlineImage(id: string, review?: DraftRecord): void {
    if (review) {
      if (!this.previewReviewBody || !this.canUseReviewBody(review)) { return; }
      const pin = review.assets.find((value: StoredAsset): boolean => value.selection.asset_id === id);
      if (pin) { this.previewAttachment(storedAssetView(pin), undefined, review); }
      return;
    }
    if (this.draftsOpen) { return; }
    const card = !this.editorOpen ? this.cards.find((value: CardView): boolean => value.id === this.detailId) : undefined;
    const asset = (card?.assets ?? this.editorAssets).find((value: AssetView): boolean => value.id === id);
    if (asset) { this.previewAttachment(asset, card); }
  }
  private pasteTargetName(): string {
    return this.pasteFieldName(this.lastDraftField);
  }
  private pasteVisibilityChanged(owner: string, visible: boolean): void {
    if (this.ownsEditorView(owner)) { this.inlinePasteVisible = visible; }
  }
  private pasteFooterVisible(): boolean {
    // ArkUI can scroll the entire clipboard toolbar away to reveal a focused
    // field. Keep the result accessible without moving the editing caret.
    return !!this.editorPasteNotice && !this.pasteWorking && !this.inlinePasteVisible;
  }
  private pasteFieldName(field: string): string {
    return field === 'title' ? '标题' : field === 'hypothesis' ? '假设' :
      field === 'conclusion' ? '结论' : field === 'todos' ? '待办输入' : '正文';
  }
  private pasteReason(message: string): string {
    const line = message.replace(/^(Error:\s*)+/, '');
    const format = /^剪贴板格式 (.+?) 未读取：(.+)$/.exec(line);
    if (format) {
      return this.t('剪贴板格式 {type} 未读取：{reason}').replace('{type}', (): string => format[1])
        .replace('{reason}', (): string => this.t(format[2]));
    }
    for (const prefix of ['系统剪贴板文件无法打开或读取：', '剪贴板文件引用无法读取：', '文字规则未确认，图片已保留为附件：']) {
      if (line.startsWith(prefix)) {
        return this.t(prefix + '{reason}').replace('{reason}', (): string => this.t(line.slice(prefix.length)));
      }
    }
    return this.t(line);
  }
  private pasteFeedback(result: ClipboardPasteResult, field: string): string {
    const count = result.selected.toString() + '/' + result.total.toString();
    const complete = result.phase === 'complete';
    const key = !complete ? '粘贴已停止 · 已确认附件 {count}' : result.total === 0 ? '内容已保留 · {target}' :
      result.text_inserted ? '内容已保留 · {target} · 附件 {count}' : '内容已保留 · 附件 {count}';
    const lines = [this.t(key).replace('{target}', (): string => this.t(this.pasteFieldName(field))).replace('{count}', count)];
    for (const message of (complete ? result.warnings : [result.error])) {
      for (const line of message.split('\n')) {
        const reason = this.pasteReason(line);
        if (reason && !lines.includes(reason)) { lines.push(reason); }
      }
    }
    return lines.join('\n');
  }
  private canPaste(): boolean {
    if (this.businessWorking || this.businessPending()) { return false; }
    return this.ready && this.editorOpen && !!this.editorDraft && !this.editorDraft.disposed &&
      !this.attachmentWorking && !this.pasteWorking && !this.fieldValidationWorking && !this.draftRestoreInput && !this.busy && !this.draftWorking && !this.draftRetiring && !this.draftRetirementUnknown &&
      !this.rawFork && !this.rawForkWorking && !this.editorBoundary && !this.editorViewRevoked &&
      !this.draftCaptureIncomplete && !this.editorDraft.unknown && this.pending.length === 0 && !this.current()?.deleted &&
      (this.lastDraftField === 'todos' && this.newCardTodos() ? this.todoBusinessReady : this.directInput.canConfirm(this.lastDraftField));
  }
  private pasteFromKeyboard(owner: string, field: string, event: KeyEvent,
    fieldFocused: () => boolean = (): boolean => true): boolean {
    if (event.type !== KeyType.Down || event.metaKey !== 0 ||
      (event.keyCode !== KeyCode.KEYCODE_V && event.keyCode !== KeyCode.KEYCODE_INSERT)) { return false; }
    const ctrl = event.getModifierKeyState?.(['Ctrl']);
    const shift = event.getModifierKeyState?.(['Shift']);
    const paste = event.keyCode === KeyCode.KEYCODE_V ? ctrl && !shift : shift && !ctrl;
    if (!paste || event.getModifierKeyState?.(['Alt']) ||
      !this.foreground || !this.ownsEditorView(owner) || this.topStudioDialog() !== 'editor' || this.studioClosing ||
      this.lastDraftField !== field || !this.draftFocusedFields.has(field) || !fieldFocused()) { return false; }
    if (this.pasteWorking) { return true; }
    if (!this.canPaste() || !this.attachmentFiles) { return false; }
    // Claim the actual shortcut before the native text widget reads the
    // clipboard so both paths cannot apply the same key press.
    this.pasteContent(undefined, fieldFocused, event.keyCode === KeyCode.KEYCODE_INSERT);
    return true;
  }
  private previewFocusedPaste(owner: string, text: string): void {
    // Keep the active editor visible on compact screens. A split view can
    // display the result while typing continues at the native caret.
    const draft = this.editorDraft;
    if (!text || this.previewBody || !this.bodyPreviewCanSplit() || !this.ownsEditorView(owner) ||
      !this.foreground || this.topStudioDialog() !== 'editor' || this.studioClosing ||
      !draft || draft.disposed || draft.unknown || draft.conflicted || this.draftRetiring ||
      this.draftRetirementUnknown || this.draftCaptureIncomplete || this.draftRestoreInput ||
      this.lastDraftField !== 'description' || !this.draftFocusedFields.has('description')) { return; }
    const field = this.draftField('description');
    if (field.composing_start !== -1 || field.composing_end !== -1 || field.text !== text || this.description !== text) { return; }
    this.setBodyPreview(true);
  }
  private pasteBodyTable(editorOwner: string, text: string): boolean {
    if (!text.includes('\t') || !text.includes('\n') || !this.ownsEditorView(editorOwner)) { return false; }
    if (!this.foreground || !this.bodyInputVisible() || !this.draftFocusedFields.has('description') ||
      this.lastDraftField !== 'description' || !this.canPaste() || !this.attachmentFiles) {
      this.editorPasteNotice = this.t('请完成当前编辑，再粘贴表格。'); return true;
    }
    const range = this.descriptionController.getSelection(), value = this.draftField('description');
    // An untouched field has no recorded range. Its normal paste position is the end of its text.
    const unset = value.selection_base === -1 && value.selection_extent === -1;
    const start = unset ? value.text.length : Math.min(value.selection_base, value.selection_extent);
    const end = unset ? start : Math.max(value.selection_base, value.selection_extent);
    if (!range) { this.editorPasteNotice = this.t('文字选区无法确认，请重新选择插入位置。'); return true; }
    const nativeStart = range.start !== undefined && range.start >= 0 ? range.start : this.descriptionController.getCaretOffset();
    const nativeEnd = range.end !== undefined && range.end >= 0 ? range.end : this.descriptionController.getCaretOffset();
    if (nativeStart !== start || nativeEnd !== end) {
      this.editorPasteNotice = this.t('文字选区无法确认，请重新选择插入位置。'); return true;
    }
    this.pasteContent(text);
    return true;
  }
  private interruptFocusedBodyPaste(owner: string): void {
    if (!this.ownsEditorView(owner)) { return; }
    this.bodyPasteCaretEcho = undefined;
    if (this.focusedPasteField === 'description') { this.editorInputEpoch++; }
  }
  private async pasteContent(nativeTable?: string, keyboardFocus?: () => boolean, shiftInsert: boolean = false): Promise<void> {
    if (!this.canPaste() || !this.attachmentFiles) { return; }
    const draft = this.editorDraft!, files = this.attachmentFiles, name = this.lastDraftField;
    const snapshot = copyText(this.draftField(name)), originalValues = draft.current, editor = this.attachmentEditorIdentity, inputEpoch = this.editorInputEpoch;
    const focusIntent = this.editorFocusIntent, fromNative = nativeTable !== undefined;
    const fromKeyboard = keyboardFocus !== undefined;
    if (snapshot.composing_start !== -1 || snapshot.composing_end !== -1) {
      this.editorPasteNotice = this.t('请先完成输入法候选，再粘贴内容。'); return;
    }
    const spools: Map<string, PreparedAttachment> = new Map<string, PreparedAttachment>();
    let input: ClipboardSnapshot | undefined = undefined;
    // Admission permits this paste's confirmed pins, but no newer editing
    // value, source editor, composition or selection may be borrowed.
    const owner = (): boolean => {
      if (!this.pageAlive || !this.foreground || !this.editorOpen || this.editorDraft !== draft || draft.disposed || this.draftRetiring ||
        this.draftRetirementUnknown || this.draftCaptureIncomplete || draft.unknown || draft.conflicted || this.draftConflict ||
        this.attachmentEditorIdentity !== editor || this.editorInputEpoch !== inputEpoch || !samePasteTarget(snapshot, this.draftField(name))) { return false; }
      if ((fromNative || fromKeyboard) && (!this.ownsEditorView(editor) || this.editorFocusIntent !== focusIntent ||
        !this.draftFocusedFields.has(name) || (name === 'description' && !this.bodyInputVisible()))) { return false; }
      if (keyboardFocus && (!keyboardFocus() || this.topStudioDialog() !== 'editor' || this.studioClosing)) { return false; }
      const current = draft.current; current.assets = originalValues.assets;
      return sameValues(current, originalValues);
    };
    this.bodyPasteCaretEcho = fromNative && snapshot.selection_base !== snapshot.selection_extent ?
      { owner: editor, target: snapshot, caret: Math.max(snapshot.selection_base, snapshot.selection_extent) } : undefined;
    this.editorPasteNotice = ''; this.inlinePasteVisible = false;
    this.focusedPasteField = fromNative || fromKeyboard ? name : ''; this.pasteWorking = true;
    try {
      input = nativeTable === undefined ? await this.clipboardInput.readAuthorized(owner) : this.clipboardInput.captureNativeText(nativeTable, owner);
      if (!owner() || !await this.loadImports()) { throw new Error('粘贴目标或附件记录已变化，未开始导入。'); }
      const plan: ClipboardPastePlan = await this.prepareClipboardPlan(input, files, name, owner, spools);
      if (!owner() || !this.clipboardInput.isCurrent(input)) { throw new Error('剪贴板或插入位置已变化，未开始导入。'); }
      if (!plan.text && plan.attachments.length === 0) {
        // Some systems return no records for Shift+Insert even when Ctrl+V can
        // read the same clipboard. Keep the selection and await an explicit retry.
        const empty = shiftInsert ? 'Shift+Insert 未能读取内容。请按 Ctrl+V 或点击“粘贴”。' : '剪贴板中没有可读取的内容。';
        throw new Error(plan.warnings.join('\n') || empty);
      }
      if (draft.dirty || draft.saving) {
        // Confirm earlier input before the paste coordinator freezes its generation.
        // A selection-only autosave can otherwise finish during text preflight.
        await draft.flush();
        if (!owner() || !this.clipboardInput.isCurrent(input)) {
          throw new Error('保留草稿期间剪贴板或插入位置已变化，未开始导入。');
        }
      }
      await this.clipboardInput.dispose(input); input = undefined;
      const coordinator = new ClipboardPaste({
        read: (): ClipboardPasteBoundary => this.clipboardBoundary(draft, editor, name, owner),
        checkText: async (value: DraftTextValue, _boundary: ClipboardPasteBoundary): Promise<void> => {
          await this.fieldPolicy.requireTextValue(name, value, owner);
        },
        fitsImageReferences: async (text: string): Promise<boolean> => {
          const checked = await this.fieldPolicy.checkField(name, text, owner);
          if (!checked.ok && checked.error !== 'EditorFieldGraphemeLimit' && checked.error !== 'EditorFieldTextBytesLimit') {
            throw new Error('文字规则未确认，图片已保留为附件：' + checked.error);
          }
          return checked.ok;
        },
        confirm: async (_boundary: ClipboardPasteBoundary): Promise<ClipboardPasteBoundary> => {
          await draft.ensureConfirmed(); return this.clipboardBoundary(draft, editor, name, owner);
        },
        importOne: (item: ClipboardPasteAttachment, identity: ClipboardPasteIdentity,
          boundary: ClipboardPasteBoundary): Promise<ClipboardPasteReceipt> =>
          this.importClipboardAttachment(draft, files, editor, name, owner, spools, item, identity, boundary),
        commitText: async (value: DraftTextValue, _boundary: ClipboardPasteBoundary): Promise<ClipboardPasteBoundary> => {
          if (!owner()) { throw new Error('粘贴目标已变化，正文未插入。'); }
          if (this.focusedPasteField === 'description') {
            // Updating the native text may first move its caret to the end.
            this.bodyPasteCaretEcho = value.selection_extent === value.text.length ? undefined :
              { owner: editor, target: value, caret: value.text.length };
          }
          const todoRows = name === 'todos' && this.newCardTodos();
          if (todoRows && fromKeyboard) {
            this.todoPasteFocus = { owner: editor, revision: this.todoInputRevision + 1, intent: focusIntent };
          }
          this.adoptExternalInput(name, value);
          if (!todoRows) { this.draftSelectionPending.add(name); }
          await draft.flush();
          const after = this.clipboardBoundary(draft, editor, name, (): boolean => true);
          const others = draft.current; others.assets = originalValues.assets;
          if (name === 'title') { others.title = originalValues.title; }
          else if (name === 'description') { others.description = originalValues.description; }
          else if (name === 'hypothesis') { others.hypothesis = originalValues.hypothesis; }
          else if (name === 'conclusion') { others.conclusion = originalValues.conclusion; }
          else { others.todos = originalValues.todos; }
          after.blocked = !this.pageAlive || !this.foreground || !this.editorOpen || this.editorDraft !== draft || draft.disposed ||
            this.attachmentEditorIdentity !== editor || !sameValues(others, originalValues) || draft.dirty || draft.unknown ||
            draft.conflicted || !draft.confirmed || !sameValues(draft.current, draft.confirmed.values);
          return after;
        },
        operation: (): string => util.generateRandomUUID(true)
      });
      this.clipboardPaste = coordinator;
      const result = await coordinator.run(plan);
      if (this.pageAlive && this.editorOpen && this.editorDraft === draft && this.attachmentEditorIdentity === editor) {
        if (result.phase === 'complete' && !draft.current.title.text.trim() && plan.attachments.length > 0) {
          const title = attachmentImportTitle(draft.current.title.text, plan.attachments[0].name);
          if (title !== undefined && !draft.dirty && !draft.unknown && draft.confirmed) {
            const values = draft.current; values.title.text = title; values.title.selection_base = title.length; values.title.selection_extent = title.length;
            this.adoptExternalInput('title', values.title); await draft.flush();
          }
        }
        if (!this.pageAlive || !this.editorOpen || this.editorDraft !== draft || this.attachmentEditorIdentity !== editor) { return; }
        if (name === 'description' && result.text_inserted) {
          if (!fromNative && !fromKeyboard) { this.setBodyPreview(true); }
          else if (result.phase === 'complete' && this.editorFocusIntent === focusIntent && !draft.dirty &&
            draft.confirmed && (!keyboardFocus || keyboardFocus())) {
            this.previewFocusedPaste(editor, draft.confirmed.values.description.text);
          }
          this.updateMarkdown();
        }
        if (result.text_inserted && (name !== 'description' || this.bodyInputVisible())) { this.restoreSelection(name); }
        this.editorPasteNotice = this.pasteFeedback(result, name);
      }
    } catch (error) {
      if (this.pageAlive && this.editorOpen && this.editorDraft === draft && this.attachmentEditorIdentity === editor) {
        this.editorPasteNotice = String(error).split('\n').map((line: string): string => this.pasteReason(line)).join('\n');
      }
    } finally {
      if (input) { try { await this.clipboardInput.dispose(input); } catch (_) {} }
      for (const spool of spools.values()) {
        // A possibly issued import keeps its immutable request and spool for
        // the existing recovery UI. Only unissued preparation is abandoned.
        if (!spool.original_request) { try { await files.release(spool); } catch (_) {} }
      }
      if (fromNative && owner()) {
        this.draftSelectionPending.add(name); this.restoreSelection(name);
      }
      if (this.bodyPasteCaretEcho?.target === snapshot) { this.bodyPasteCaretEcho = undefined; }
      this.clipboardPaste = undefined;
      this.focusedPasteField = ''; this.pasteWorking = false; this.draftChanged(); await this.loadImports();
    }
  }

  private clipboardBoundary(draft: EditorDraftCoordinator, editor: string, name: string,
    owner: () => boolean): ClipboardPasteBoundary {
    return { editor_id: editor, card_id: draft.scope.card_id, draft_id: draft.scope.draft_id,
      generation: draft.confirmed?.generation ?? '0', selected_count: draft.current.assets.length,
      import_count: this.importRecords.length, target: copyText(this.draftField(name)),
      blocked: !owner() || this.busy || this.draftWorking || this.draftRetiring || this.draftRetirementUnknown ||
        !!this.attachmentPending || this.pending.length > 0 };
  }

  private async importClipboardAttachment(draft: EditorDraftCoordinator, files: AttachmentFiles, editor: string,
    name: string, owner: () => boolean, spools: Map<string, PreparedAttachment>, item: ClipboardPasteAttachment,
    identity: ClipboardPasteIdentity, boundary: ClipboardPasteBoundary): Promise<ClipboardPasteReceipt> {
    const spool = spools.get(item.key);
    if (!spool || spool.name !== item.name || spool.byte_length !== item.byte_length || spool.sha256 !== item.sha256 || !owner()) {
      return { outcome: 'cancelled', identity, asset_id: '', next: undefined };
    }
    const command = new ImportCommand(); const request = command.import_request;
    request.card_id = identity.card_id; request.draft_id = identity.draft_id; request.expected_generation = identity.expected_generation;
    request.operation_id = identity.operation_id; request.name = item.name; request.kind = attachmentKind(item.name);
    request.byte_length = item.byte_length; request.sha256 = item.sha256;
    try {
      const current = this.clipboardBoundary(draft, editor, name, owner);
      if (current.blocked || current.generation !== boundary.generation || current.selected_count !== boundary.selected_count ||
        current.import_count !== boundary.import_count || !samePasteTarget(current.target, boundary.target)) {
        return { outcome: 'cancelled', identity, asset_id: '', next: undefined };
      }
      const outcome = await this.acceptPreparedImport(draft, spool, JSON.stringify(command), false);
      const record = this.importRecords.find((entry: ImportRecord): boolean => entry.request.operation_id === identity.operation_id);
      const assetId = outcome === 'selected' && record ? selectedImport(record, request).asset_id : '';
      return { outcome, identity, asset_id: assetId,
        next: outcome === 'selected' ? this.clipboardBoundary(draft, editor, name, owner) : undefined };
    } catch (_) { return { outcome: spool.original_request ? 'unknown' : 'failed', identity, asset_id: '', next: undefined }; }
  }

  private async prepareClipboardPlan(snapshot: ClipboardSnapshot, files: AttachmentFiles, name: string,
    owner: () => boolean, spools: Map<string, PreparedAttachment>): Promise<ClipboardPastePlan> {
    const plan: ClipboardPastePlan = { text: '', attachments: [], warnings: snapshot.warnings.slice() };
    const prepared: Map<ClipboardSource, PreparedAttachment> = new Map<ClipboardSource, PreparedAttachment>();
    const parts: string[] = [];
    const check = (): void => { if (!owner() || !this.clipboardInput.isCurrent(snapshot)) { throw new Error('剪贴板或粘贴位置已变化，尚未开始加入。'); } };
    const prepare = async (source: ClipboardSource): Promise<PreparedAttachment> => {
      check(); const prior = prepared.get(source); if (prior) { return prior; }
      const spool = await files.prepareClipboard(source); spools.set(spool.spool_id, spool); prepared.set(source, spool); check(); return spool;
    };
    const append = (spool: PreparedAttachment, references: string[] = []): ClipboardPasteAttachment => {
      let item = plan.attachments.find((entry: ClipboardPasteAttachment): boolean => entry.key === spool.spool_id);
      if (!item) {
        item = { key: spool.spool_id, name: spool.name, byte_length: spool.byte_length, sha256: spool.sha256,
          references: [], image: ['image', 'gif'].includes(attachmentKind(spool.name)) }; plan.attachments.push(item);
      }
      for (const reference of references) { if (!item.references.includes(reference)) { item.references.push(reference); } }
      return item;
    };
    const appendImage = async (spool: PreparedAttachment, reference: string): Promise<void> => {
      const prior = plan.attachments.find((item: ClipboardPasteAttachment): boolean =>
        item.image && item.sha256 === spool.sha256 && item.byte_length === spool.byte_length);
      if (prior && prior.key !== spool.spool_id) {
        if (!prior.references.includes(reference)) { prior.references.push(reference); }
        await files.release(spool); spools.delete(spool.spool_id);
      } else { append(spool, [reference]); }
    };
    for (const record of snapshot.records) {
      check();
      if (record.file) {
        try {
          // An explicit file keeps its own attachment identity and name.
          append(await prepare(record.file));
        } catch (_) {
          check();
          const warning = this.t('有一项剪贴板内容无法读取，其余可读内容已保留。');
          if (!plan.warnings.includes(warning)) { plan.warnings.push(warning); }
        }
        continue;
      }
      const converted = new Map<ClipboardFormat, string>();
      for (const source of [record.html, record.rtf, record.xml]) {
        if (!source) { continue; }
        const spool = await prepare(source); append(spool);
        try {
          const conversion: ClipboardConversion = await files.convertPreparedClipboard(spool, source.format, name); check();
          plan.warnings.push(...conversion.warnings);
          for (const image of conversion.images) {
            const duplicate = plan.attachments.find((item: ClipboardPasteAttachment): boolean =>
              item.references.includes(image.name) && item.image && item.byte_length === image.byte_length && item.sha256 === image.sha256);
            if (duplicate) { continue; }
            const embedded = await files.prepareEmbeddedClipboardImage(spool, conversion, image.local_id);
            spools.set(embedded.spool_id, embedded); check(); await appendImage(embedded, image.name);
          }
          if (conversion.paste_text.trim().length > 0) { converted.set(source.format, conversion.paste_text); }
        } catch (error) {
          check(); plan.warnings.push(this.t('已保留 {name} 原件，转换未完成：{reason}')
            .replace('{reason}', (): string => this.pasteReason(String(error))).replace('{name}', (): string => spool.name));
        }
      }
      const rich = converted.get('xml') ?? converted.get('html');
      let plain = record.plain_text;
      if (record.plain && (name === 'description' ? rich === undefined : !plain)) {
        const spool = await prepare(record.plain);
        const conversion = await files.convertPreparedClipboard(spool, 'plain', name); check();
        plain = conversion.paste_text;
        if (plain !== record.plain_text) { append(spool); plan.warnings.push('表格已转换，原始 TSV 已保留。'); }
        else { await files.release(spool); spools.delete(spool.spool_id); }
      }
      const rtf = converted.get('rtf');
      const text = name === 'description' ? rich || plain || rtf || record.uri_text : plain || rich || rtf || record.uri_text;
      if (text) { parts.push(text); }
      for (const source of record.binary) { append(await prepare(source)); }
      if (record.image) {
        const spool = await prepare(record.image);
        await appendImage(spool, 'clipboard-image-' + spool.sha256);
      }
    }
    plan.text = parts.join('\n\n');
    plan.append_images = name === 'description' && !plan.text &&
      plan.attachments.some((item: ClipboardPasteAttachment): boolean => item.image);
    check(); return plan;
  }
  private async openMarkdownLink(href: string, fromCodex: boolean = false, review?: DraftRecord): Promise<void> {
    // Only the validated native projection supplies these URLs. Attachment
    // handles stay inside the library and are never opened as external paths.
    const value = href.toLowerCase(), assistant = this.codexWorkspace;
    const chatVisible = (): boolean => this.pageAlive && this.foreground && this.ready && this.codexVisible() &&
      !!assistant && this.codexWorkspace === assistant && !this.editorOpen && !this.draftsOpen &&
      !this.detailId && !this.attachmentPreviewOpen;
    const available = review ? this.previewReviewBody && this.canUseReviewBody(review) :
      fromCodex ? chatVisible() : !this.draftsOpen && (this.editorOpen || !!this.detailId);
    if (!this.pageAlive || !available ||
      (!value.startsWith('https://') && !value.startsWith('http://') && !value.startsWith('mailto:'))) { return; }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (value.startsWith('mailto:')) {
        await context.startAbility({ action: wantConstant.Action.ACTION_SEND_TO_DATA, uri: href });
      } else {
        await context.openLink(href, { appLinkingOnly: false, hideFailureTipDialog: true });
      }
    } catch (_) {
      const error = '链接无法打开，请检查可用的浏览器或邮件应用。';
      if (review) {
        if (this.previewReviewBody && this.canUseReviewBody(review)) { this.draftDrawerStatus = error; }
      } else if (fromCodex) {
        if (chatVisible()) { this.getUIContext().getPromptAction().showToast({ message: this.t(error) }); }
      } else if (this.pageAlive) { this.message = error; }
    }
  }
  private draftTextChanged(name: string, value: string, preview?: PreviewText): void {
    if (this.pageAlive && this.editorOpen && this.editorDraft && this.retirementCapture(name, value, preview)) { return; }
    if (!this.pageAlive || !this.editorOpen || !this.editorDraft || this.editorDraft.disposed || this.draftRestoreInput || this.attachmentWorking || this.draftRetiring || this.draftRetirementUnknown) { return; }
    this.editorInputEpoch++;
    const field = this.draftField(name);
    const offset = preview?.offset ?? -1, candidate = preview?.value ?? '';
    if (candidate.length > 0 && (!Number.isInteger(offset) || offset < 0 || offset > value.length)) {
      this.draftCaptureBlocked.add(name); this.draftCaptureIncomplete = true;
      this.fieldCountEpochs.set(name, (this.fieldCountEpochs.get(name) ?? 0) + 1);
      this.setFieldCount(name, '计数未确认，完整输入已保留');
      this.message = '输入法预编辑位置无法确认，请完成输入后保留草稿。'; return;
    }
    this.draftCaptureBlocked.delete(name); this.draftCaptureIncomplete = this.draftCaptureBlocked.size > 0;
    this.draftSelectionPending.delete(name);
    field.text = candidate.length > 0 ? value.slice(0, offset) + candidate + value.slice(offset) : value;
    field.composing_start = candidate.length > 0 ? offset : -1;
    field.composing_end = candidate.length > 0 ? offset + candidate.length : -1;
    // Selection is independent of an edit's range. Retain valid controller
    // offsets; a later selection callback captures the actual current range.
    if (field.selection_base > field.text.length) { field.selection_base = -1; }
    if (field.selection_extent > field.text.length) { field.selection_extent = -1; }
    this.editorValues.category = this.category;
    this.editorDraft?.update(copyValues(this.editorValues));
    this.captureDirectInput(name, candidate.length > 0);
    this.refreshFieldCount(name);
  }
  private draftSelectionChanged(name: string, start: number, end: number): void {
    if (this.pageAlive && this.editorOpen && this.editorDraft && this.draftFocusedFields.has(name) &&
        this.retirementCapture(name, this.draftField(name).text, undefined, start, end)) { return; }
    if (!this.pageAlive || !this.editorOpen || this.editorDraft?.disposed || !this.draftFocusedFields.has(name) || this.draftRestoreInput || this.attachmentWorking || this.draftRetiring || this.draftRetirementUnknown || !this.editorDraft) { return; }
    const field = this.draftField(name);
    if (this.draftCaptureBlocked.has(name) || start < -1 || end < -1 || start > field.text.length || end > field.text.length) { return; }
    // An actual focused selection supersedes a scheduled restoration. Native
    // construction events are already excluded by the focused-field guard.
    this.draftSelectionPending.delete(name);
    if (field.selection_base === start && field.selection_extent === end) { return; }
    field.selection_base = start; field.selection_extent = end;
    this.editorInputEpoch++;
    this.editorDraft.update(copyValues(this.editorValues));
    this.captureDirectInput(name, field.composing_start !== -1 || field.composing_end !== -1);
    this.refreshFieldCount(name);
  }
  private restoreSelection(name: string): void {
    if (!this.draftSelectionPending.has(name)) { return; }
    const value = copyText(this.draftField(name)), start = value.selection_base, end = value.selection_extent;
    const draft = this.editorDraft, owner = this.editorViewOwner;
    const restore = this.focusedSelectionRestore;
    if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end < 0 ||
      start > value.text.length || end > value.text.length || value.composing_start !== -1 || value.composing_end !== -1) {
      this.draftSelectionPending.delete(name); return;
    }
    // Do not start a new IME composition or steal focus. The caller already
    // focused this field; native controllers cannot restore the old IME session.
    setTimeout(() => {
      if (!this.ownsEditorView(owner) || !draft || draft.disposed || this.draftRetiring || this.draftRetirementUnknown || this.editorDraft !== draft) { return; }
      if (!this.draftFocusedFields.has(name) || !this.draftSelectionPending.has(name)) { return; }
      if (restore !== this.focusedSelectionRestore || (restore && !this.editorFieldFocused(owner, name))) { return; }
      if (!samePasteTarget(value, this.draftField(name))) { this.draftSelectionPending.delete(name); return; }
      this.draftSelectionPending.delete(name);
      const low = Math.min(start, end), high = Math.max(start, end);
      if (name === 'title' || name === 'description' || name === 'hypothesis' || name === 'conclusion') {
        // Only the focused instance can restore the anchor behind ArkUI's ordered range.
        if (restore) { restore(value.text, start, end); return; }
        if (low !== high) { return; }
        const controller = name === 'title' ? this.titleController : name === 'description' ? this.descriptionController :
          name === 'hypothesis' ? this.hypothesisController : this.conclusionController;
        controller.setCaretOffset(low);
      } else {
        if (low === high) { this.taskController.caretPosition(low); }
        else { this.taskController.setTextSelection(low, high, { menuPolicy: MenuPolicy.HIDE }); }
      }
    }, 16);
  }
  private focusDraftField(name: string): void {
    if (!this.pageAlive || !this.editorOpen || !this.editorDraft || this.editorDraft.disposed || this.draftRetiring || this.draftRetirementUnknown) { return; }
    // A native control emits its initial selection while being constructed.
    // Only a field that the user actually focuses can create a selection-only
    // generation; viewing an unchanged card must not consume a journal slot.
    this.lastDraftField = name;
    this.draftFocusedFields.clear(); this.draftFocusedFields.add(name); this.restoreSelection(name);
  }
  private blurDraftField(name: string): void { this.draftFocusedFields.delete(name); }
  private ownsEditorView(owner: string): boolean {
    return !!owner && owner === this.editorViewOwner && owner === this.attachmentEditorIdentity &&
      !this.editorViewRevoked && this.pageAlive && this.editorOpen;
  }
  private editorLeaseMounted(owner: string): void {
    if (owner !== this.editorViewOwner || owner !== this.attachmentEditorIdentity || !this.editorViewVisible || !this.editorOpen) { return; }
    this.editorViewRevoked = false;
    const resolve = this.editorMountResolve; this.editorMountResolve = undefined;
    if (resolve) { resolve(true); }
  }
  private editorLeaseRevoked(owner: string): void {
    if (owner !== this.editorViewOwner || this.editorViewRevoked) { return; }
    // Revoke before resolving the waiter. No cleanup transport is admitted
    // while a view with this lease can submit another accepted SDK capture.
    this.editorViewRevoked = true;
    this.focusedSelectionRestore = undefined;
    this.directInput.stop(); this.inputPolicy.stop(); this.fieldPolicy.stop();
    const resolve = this.editorDetachResolve; this.editorDetachResolve = undefined;
    if (resolve) { resolve(); }
  }
  private leaseTextChanged(owner: string, name: string, value: string, preview?: PreviewText): void {
    if (!this.ownsEditorView(owner)) { return; }
    if (preview?.value.length && (!Number.isInteger(preview.offset) || preview.offset < 0 || preview.offset > value.length)) {
      this.retirementInput.set(name + ':text', JSON.stringify({ value: value, preview: preview }));
    }
    this.editorInputChanged(name, value, preview);
  }
  private leaseSelectionChanged(owner: string, name: string, start: number, end: number): void {
    // A control's unfocused construction range is presentation state. Admit
    // the original lease and a focused field before retaining an invalid event.
    if (!this.ownsEditorView(owner) || !this.draftFocusedFields.has(name)) { return; }
    if (!Number.isInteger(start) || !Number.isInteger(end) || start < -1 || end < -1 ||
      start > this.draftField(name).text.length || end > this.draftField(name).text.length) {
      this.leaseUncaptured(owner, name, JSON.stringify({ start: start, end: end })); return;
    }
    const paste = this.bodyPasteCaretEcho;
    if (name === 'description' && paste?.owner === owner) {
      const current = this.draftField(name);
      if (start === end && end === paste.caret && samePasteTarget(paste.target, current)) {
        // Closing the selection overlay or updating controlled text can emit a caret change without user input.
        this.bodyPasteCaretEcho = undefined;
        if (this.focusedPasteField !== 'description') { this.draftSelectionPending.add(name); this.restoreSelection(name); }
        return;
      }
      if (current.selection_base !== start || current.selection_extent !== end) { this.bodyPasteCaretEcho = undefined; }
    }
    this.draftSelectionChanged(name, start, end);
  }
  private leaseFocusChanged(owner: string, name: string, focused: boolean, restore?: RestoreDocumentSelection): void {
    if (!this.ownsEditorView(owner)) { return; }
    if (!focused && name === 'description' && this.bodyPasteCaretEcho?.owner === owner) { this.bodyPasteCaretEcho = undefined; }
    if (focused) {
      this.editorFieldFocus = { owner: owner, name: name };
      this.focusedSelectionRestore = restore;
    } else if (this.editorFieldFocused(owner, name)) {
      this.editorFieldFocus = null;
      this.focusedSelectionRestore = undefined;
    }
    if (focused) { this.editorFocusIntent++; this.focusDraftField(name); } else { this.blurDraftField(name); }
  }
  private leaseTaskRenameChanged(owner: string, task: string, incarnation: string, value: string, preview?: PreviewText): void {
    if (!this.ownsEditorView(owner) || !incarnation || incarnation !== this.taskRenameOwner || task !== this.taskEditId) { return; }
    this.taskRenameChanged(value, preview);
  }
  private leaseTaskRenameFocus(owner: string, task: string, incarnation: string): void {
    if (this.ownsEditorView(owner) && incarnation && incarnation === this.taskRenameOwner && task === this.taskEditId) { this.editorFocusIntent++; }
  }
  private leaseUncaptured(owner: string, name: string, event: string): void {
    if (!this.ownsEditorView(owner)) { return; }
    this.retirementInput.set(name + ':text', event); this.editorInputEpoch++;
    this.draftCaptureBlocked.add(name); this.draftCaptureIncomplete = true;
    this.message = '当前事件尚未完整捕获，原事件已保留；草稿清理已停止。';
  }
  private async revokeEditorView(draft: EditorDraftCoordinator): Promise<boolean> {
    const owner = this.editorViewOwner;
    if (!this.pageAlive || !this.editorOpen || this.editorDraft !== draft || !this.ownsEditorView(owner) || this.editorDetachResolve) { return false; }
    if (this.quickCapturePhase !== 'saving' && this.studioDialogsAnimate() && !this.studioClosing) {
      await new Promise<void>((resolve: () => void) => { this.beginStudioExit('editor', resolve); });
      if (this.editorDraft !== draft || !this.ownsEditorView(owner) || this.editorDetachResolve) { return false; }
    }
    this.editorBoundaryDraft = draft;
    const detached = new Promise<void>((resolve: () => void): void => { this.editorDetachResolve = resolve; });
    this.editorViewVisible = false;
    await detached;
    if (!this.pageAlive || !this.editorOpen || this.editorDraft !== draft || this.editorViewOwner !== owner ||
      !this.editorViewRevoked || this.editorViewVisible) { return false; }
    this.releaseStudioInput();
    return true;
  }
  private async remountEditorView(draft: EditorDraftCoordinator): Promise<boolean> {
    if (!this.pageAlive || !this.editorOpen || this.editorDraft !== draft || draft.disposed || !this.editorViewRevoked || this.editorMountResolve) { return false; }
    // Preserve full TextValues and the original scope; no attachDraft or
    // string-only reconstruction, and no synthetic end of IME composition.
    this.title = this.editorValues.title.text; this.description = this.editorValues.description.text;
    this.hypothesis = this.editorValues.hypothesis.text; this.conclusion = this.editorValues.conclusion.text;
    this.taskText = this.editorValues.todos.text;
    this.editorPasteNotice = ''; this.inlinePasteVisible = false;
    this.attachmentEditorIdentity = util.generateRandomUUID(true); this.editorViewOwner = this.attachmentEditorIdentity;
    const owner = this.editorViewOwner;
    const mounted = new Promise<boolean>((resolve: (mounted: boolean) => void): void => { this.editorMountResolve = resolve; });
    this.editorViewRevoked = true; this.editorViewVisible = true; this.editorInputEpoch++;
    this.draftFocusedFields.clear(); this.draftSelectionPending = new Set(['title', 'description', 'hypothesis', 'conclusion', 'todos']);
    this.bindInputRules(); this.refreshFieldCounts();
    return await mounted && this.pageAlive && this.editorDraft === draft && this.ownsEditorView(owner);
  }
  private rawForkCurrent(fork: EditorDraftForkCoordinator, parent: EditorDraftCoordinator, owner: string): boolean {
    return this.pageAlive && this.editorOpen && !this.editorViewRevoked && this.attachmentEditorIdentity === owner &&
      this.editorViewOwner === owner && this.rawFork === fork && this.rawForkParent === parent && !parent.disposed &&
      (this.editorDraft === parent || this.editorDraft?.scope.draft_id === fork.scope.draft_id);
  }
  private async sendRawDraft(serialized: string): Promise<DraftRecord> {
    const result = await workbench.send(serialized);
    if (!result.ok) { throw new DraftSaveFailure(result.effect === 'not_committed', result.error); }
    if (result.drafts.length !== 1) { throw new Error('草稿回执缺失'); }
    return result.drafts[0];
  }
  private async beginRawFork(): Promise<void> {
    if (this.businessWorking || this.businessPending()) { return; }
    if (this.rawForkWorking || this.rawFork || this.pending.length > 0 || this.attachmentWorking || this.pasteWorking || this.editorBoundary) { return; }
    const parent = this.editorDraft, owner = this.attachmentEditorIdentity;
    if (!parent || parent.disposed || !this.ownsEditorView(owner) || this.draftCaptureIncomplete) { this.message = '完整输入尚未确认，接续未开始。'; return; }
    const selected = new Set(parent.current.assets.map((asset: AssetSelection): string => asset.asset_id));
    if (this.attachmentPending || this.pendingSpools.length > 0 || this.importRecords.some((record: ImportRecord): boolean =>
      record.phase === 'pending' || record.phase === 'unknown' || record.phase === 'ready' && !selected.has(record.asset_id))) {
      this.rawForkStatus = '尚未加入草稿的附件导入仍归原草稿，请先核对或处理，再接续。'; this.message = this.rawForkStatus; return;
    }
    this.rawForkWorking = true; this.rawForkStatus = '正在接续保留完整输入…';
    try {
      // Settle an already issued save before freezing its exact parent proof.
      // Unknown is never reconciled by this call.
      await parent.ensureConfirmed();
      if (!this.ownsEditorView(owner) || this.editorDraft !== parent || this.draftCaptureIncomplete || parent.saving || parent.unknown || parent.conflicted) {
        throw new Error('原草稿或完整输入已变化，接续未开始');
      }
      const scope = copyScope(parent.scope); scope.draft_id = util.generateRandomUUID(true);
      this.rawForkParent = parent; this.rawForkOwner = owner;
      const fork = new EditorDraftForkCoordinator(parent, scope, parent.current, util.generateRandomUUID(true), {
        send: (serialized: string): Promise<DraftRecord> => this.sendRawDraft(serialized),
        changed: (): void => this.draftChanged(), operation: (): string => util.generateRandomUUID(true),
        isCurrent: (): boolean => this.pageAlive && this.editorOpen && !this.editorViewRevoked &&
          this.attachmentEditorIdentity === owner && this.editorViewOwner === owner && !parent.disposed &&
          (this.editorDraft === parent || this.editorDraft?.scope.draft_id === scope.draft_id)
      });
      this.rawFork = fork;
      await fork.begin(); await this.finishRawFork(fork, parent, owner);
    } catch (error) { this.rawForkFailed(String(error)); }
    finally { this.rawForkWorking = false; this.draftChanged(); }
  }
  private rawForkFailed(error: string): void {
    const fork = this.rawFork;
    this.rawForkAction = this.rawForkRetirement ? 'retirement' : fork?.unknown ? 'first' :
      this.editorDraft !== this.rawForkParent && this.editorDraft?.unknown ? 'child' : fork?.conflicted ? 'conflict' : 'continue';
    this.rawForkStatus = '接续未完成，原输入与操作仍保留：' + error; this.message = this.rawForkStatus;
  }
  private async finishRawFork(fork: EditorDraftForkCoordinator, parent: EditorDraftCoordinator, owner: string, reconcile: boolean = false): Promise<void> {
    if (!this.rawForkCurrent(fork, parent, owner) || this.draftCaptureIncomplete) { throw new Error('接续的界面归属或完整输入无法确认'); }
    let child = this.editorDraft;
    if (child === parent) {
      child = fork.openChild();
      this.rawForkRetirement = fork.retirementCommand(util.generateRandomUUID(true));
      child.update(copyValues(parent.current));
      // Switch in the same synchronous turn before the first child flush.
      // Every subsequent accepted callback writes only this live child.
      this.editorDraft = child; this.editorValues = copyValues(child.current);
      this.attachmentEditingValues = ''; this.draftChanged();
    }
    if (!child || child.scope.draft_id !== fork.scope.draft_id || child.unknown || child.conflicted) { throw new Error('子草稿需显式核对原请求'); }
    const confirmed = await child.flush();
    const epoch = this.editorInputEpoch, latest = child.current;
    if (!confirmed || !this.rawForkCurrent(fork, parent, owner) || this.editorDraft !== child || this.draftCaptureIncomplete ||
      child.dirty || child.unknown || !sameValues(latest, confirmed.values) || !sameValues(latest, this.editorValues)) {
      throw new Error('较新的完整输入尚未由子草稿确认');
    }
    if (this.editorInputEpoch !== epoch || !sameValues(latest, child.current)) { throw new Error('接续输入已变化'); }
    await this.retireRawForkParent(fork, parent, child, owner, reconcile);
  }
  private async retireRawForkParent(fork: EditorDraftForkCoordinator, parent: EditorDraftCoordinator,
    child: EditorDraftCoordinator, owner: string, reconcile: boolean): Promise<void> {
    if (!this.rawForkCurrent(fork, parent, owner) || this.editorDraft !== child || !this.rawForkRetirement ||
      this.rawForkRetirementUnknown && !reconcile) { throw new Error('父草稿清理需核对原操作'); }
    const original = this.rawForkRetirement, command = JSON.parse(original) as RawForkRetirementCommand;
    const proof = fork.parentProof, parentRecord = parent.confirmed!;
    let result: Reply;
    try { result = await workbench.send(original); }
    catch (_) { this.rawForkRetirementUnknown = true; throw new Error('父草稿清理回复未确认'); }
    if (!result.ok) {
      if (result.effect !== 'not_committed' || this.rawForkRetirementUnknown) { this.rawForkRetirementUnknown = true; }
      throw new Error(result.error);
    }
    try {
      if (result.drafts.length !== 1) { throw new Error('父草稿清理回执缺失'); }
      const record = result.drafts[0]; validateRecord(record, true);
      if (record.active || record.scope.card_id !== parentRecord.scope.card_id || record.scope.draft_id !== parentRecord.scope.draft_id ||
        record.scope.source_kind !== parentRecord.scope.source_kind || record.scope.source_revision !== parentRecord.scope.source_revision ||
        record.scope.source !== parentRecord.scope.source || record.generation !== nextGeneration(proof.parent_generation) ||
        record.operation_id !== proof.parent_save_operation || record.request_sha256 !== proof.parent_request_sha256 ||
        !sameValues(record.values, parentRecord.values) || !record.fork_retirement ||
        record.fork_retirement.child_draft_id !== child.scope.draft_id ||
        record.fork_retirement.operation_id !== command.fork_retirement.operation_id ||
        !sameForkLink(record.fork_retirement.fork_link, proof)) { throw new Error('父草稿清理回执不匹配'); }
      if (!this.rawForkCurrent(fork, parent, owner) || this.editorDraft !== child) { throw new Error('清理结果属于原界面，请从草稿入口核对'); }
      parent.dispose(); this.rawFork = undefined; this.rawForkParent = undefined; this.rawForkOwner = '';
      this.rawForkRetirement = ''; this.rawForkRetirementUnknown = false; this.rawForkAction = '';
      this.draftRecords = this.draftRecords.filter((value: DraftRecord): boolean => value.scope.draft_id !== proof.parent_draft_id);
      this.rawForkStatus = '接续草稿已建立，较新的输入以草稿确认状态为准。原卡片来源保持不变，请核对后继续处理。'; this.message = this.rawForkStatus;
      if (record.current_active || record.current_generation !== record.generation) { this.message += '父草稿的当前状态已变化，请从草稿入口核对。'; }
    } catch (error) { this.rawForkRetirementUnknown = true; throw new Error(String(error)); }
  }
  private async retryRawFork(): Promise<void> {
    if (this.businessWorking || this.businessPending()) { return; }
    const fork = this.rawFork, parent = this.rawForkParent, owner = this.rawForkOwner;
    if (!fork || !parent || this.rawForkWorking || this.busy || !this.rawForkCurrent(fork, parent, owner)) { return; }
    this.rawForkWorking = true;
    try {
      if (!fork.confirmed && !fork.unknown && !fork.conflicted) {
        fork.releaseRejectedParent(); this.rawFork = undefined; this.rawForkParent = undefined; this.rawForkOwner = '';
        this.rawForkAction = ''; this.rawForkWorking = false; await this.beginRawFork(); return;
      }
      if (fork.unknown) { await fork.retry(); }
      else if (this.editorDraft !== parent && this.editorDraft?.unknown) { await this.editorDraft.retry(); }
      await this.finishRawFork(fork, parent, owner, this.rawForkRetirementUnknown);
    } catch (error) { this.rawForkFailed(String(error)); }
    finally { this.rawForkWorking = false; this.draftChanged(); }
  }
  private attachDraft(card?: CardView, restored?: DraftRecord, preserveFocus: boolean = false,
    preparedWriter?: EditorDraftCoordinator): void {
    if (preparedWriter && (!restored || preparedWriter.disposed || !preparedWriter.writesPaused ||
      preparedWriter.scope.card_id !== restored.scope.card_id || preparedWriter.scope.draft_id !== restored.scope.draft_id ||
      preparedWriter.scope.source_kind !== restored.scope.source_kind || preparedWriter.scope.source_revision !== restored.scope.source_revision ||
      preparedWriter.scope.source !== restored.scope.source || !sameValues(preparedWriter.current, restored.values))) {
      throw new Error('Prepared recovery writer differs from the complete current native record');
    }
    // A reopened journal draft is a different visit, even if the draft ID matches.
    this.creationQuery = undefined;
    this.ownedTodosBaseline = undefined;
    if (!this.businessPending()) {
      this.businessSession = undefined; this.businessBinding = undefined;
      if (!preparedWriter) { this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined; }
      this.businessChanged();
    }
    this.draftRetiredIdentity = ''; this.retirementInput.clear();
    this.fieldPolicy.stop(); this.editorInputEpoch++; this.fieldCountEpochs.clear();
    this.fieldCountLabels = ['', '', '', '', '', ''];
    this.taskRenameValue = new DraftTextValue();
    this.attachmentSelection?.stop(); this.attachmentSelection = undefined;
    this.editorPasteNotice = ''; this.inlinePasteVisible = false;
    this.attachmentEditorIdentity = util.generateRandomUUID(true); this.attachmentEditingValues = '';
    this.editorViewOwner = this.attachmentEditorIdentity; this.editorViewRevoked = true; this.editorViewVisible = true; this.editorBoundary = '';
    this.editorTitleFocusOwner = '';
    this.attachmentSelectionState = { phase: 'idle', busy: false, total: 0, started: 0, selected: 0, retained: 0, error: '' };
    if (this.editorDraft && this.editorDraft !== preparedWriter) { this.editorDraft.dispose(); }
    this.draftConflict = false; this.draftStatus = ''; this.pendingDraftWrite = undefined;
    this.draftSelectionPending = restored ? new Set(['title', 'description', 'hypothesis', 'conclusion', 'todos']) : new Set();
    if (!preserveFocus) { this.draftFocusedFields.clear(); this.lastDraftField = 'description'; }
    this.draftRestoreInput = !!restored; this.draftCaptureBlocked.clear(); this.draftCaptureIncomplete = false;
    const scope = restored?.scope ?? new DraftScope();
    if (!restored) {
      scope.card_id = card?.id ?? util.generateRandomUUID(true); scope.draft_id = util.generateRandomUUID(true);
      scope.source_kind = card ? 0 : 1; scope.source_revision = card?.revision ?? '0'; scope.source = card?.source ?? '';
    }
    this.draftSource = scope.source;
    this.editorBusinessMode = scope.source_kind === 1 ? 'create' :
      card?.content_kind === 'v2' || card?.content_kind === 'legacy' ? 'current_v2' : 'unknown';
    const values = restored ? copyValues(restored.values) : new DraftValues();
    if (!restored) {
      values.title.text = this.title; values.description.text = this.description;
      values.hypothesis.text = this.hypothesis; values.conclusion.text = this.conclusion;
      values.todos.text = this.taskText; values.category = this.category;
      values.stage = card?.stage ?? this.newDraftStage(this.category);
      if (!card && this.section === '收藏') { values.initial_favorite = true; }
      values.assets = (card?.assets ?? []).map((asset: AssetView): AssetSelection => {
        const selected = new AssetSelection(); selected.asset_id = asset.id; selected.origin = 0; return selected;
      });
    }
    this.editorValues = values;
    this.editorDraft = preparedWriter ?? new EditorDraftCoordinator(scope, values,
      async (serialized: string): Promise<DraftRecord> => {
        if (this.draftRetiredIdentity === scope.draft_id) { throw new DraftSaveFailure(true, '旧草稿已清理，当前输入尚未写入新草稿'); }
        const result = await workbench.send(serialized);
        if (!result.ok) { throw new DraftSaveFailure(result.effect === 'not_committed', result.error); }
        if (result.drafts.length !== 1) { throw new Error('草稿回执缺失'); }
        return result.drafts[0];
      }, () => this.draftChanged(), () => util.generateRandomUUID(true), restored);
    this.bindInputRules();
    // A restored frozen baseline remains separate from the current business
    // record. No implicit rebase or overwrite is permitted.
    this.draftConflict = scope.source_kind === 0 ? card?.revision !== scope.source_revision : !!card;
    this.draftChanged(); this.updateMarkdown(); this.refreshFieldCounts();
    this.importRecords = []; this.pendingSpools = []; this.attachmentDiagnostics = [];
    // A passive quick capture owns a fresh, attachment-free draft. Discover
    // import state when that draft is exposed for editing after a failed save.
    if (this.quickCapturePhase !== 'saving') { this.loadImports(); }
  }
  private restoreDraft(record: DraftRecord): void {
    if (this.businessWorking || this.businessPending()) { this.message = '请先核对原保存请求，当前编辑器仍保留。'; return; }
    if (this.busy || this.pending.length > 0 || this.editorOpen) { return; }
    if (record.business_link) { this.recoverLinkedBusinessDraft(record); return; }
    this.openDraftRecord(record);
  }
  private openDraftRecord(record: DraftRecord): void {
    this.draftRestoreInput = true;
    this.selected = record.scope.source_kind === 0 ? record.scope.card_id : '';
    this.title = record.values.title.text; this.description = record.values.description.text;
    this.hypothesis = record.values.hypothesis.text; this.conclusion = record.values.conclusion.text;
    this.taskText = record.values.todos.text; this.category = record.values.category;
    this.taskEditId = ''; this.taskRenameText = ''; this.previewBody = false; this.editorOpen = true;
    this.draftsOpen = false; this.draftReview = undefined;
    this.dirty = true; this.message = '';
    this.attachDraft(this.cards.find((c: CardView) => c.id === record.scope.card_id), record);
    const draft = this.editorDraft;
    setTimeout(() => { if (this.editorDraft === draft) { this.draftRestoreInput = false; } }, 16);
    if (this.draftConflict) { this.message = '原卡片已变化，草稿文字已保留。请查看当前卡片并核对；此草稿不会覆盖新的修订。'; }
  }
  private async flushDraft(): Promise<boolean> {
    if (this.rawFork && this.editorDraft === this.rawForkParent) {
      this.message = '接续原请求尚未确认，请使用接续核对入口。'; return false;
    }
    if (this.draftRetiredIdentity && this.draftRetiredIdentity === this.editorDraft?.scope.draft_id) {
      this.message = '旧草稿已清理，较新的输入仅在当前编辑器中，尚未写入新草稿。'; return false;
    }
    if (this.draftCaptureIncomplete) { this.message = '当前输入尚未完整捕获，请完成输入后重试，编辑器保持打开。'; return false; }
    const draft = this.editorDraft;
    if (!draft) { return true; }
    this.draftWorking = true;
    try {
      const record = await draft.flush();
      if (this.editorDraft !== draft || this.draftCaptureIncomplete || draft.dirty || draft.unknown ||
        (record && !sameValues(draft.current, record.values))) {
        this.message = '当前输入在保留期间发生变化，请再次保留，编辑器保持打开。'; return false;
      }
      return true;
    }
    catch (error) { this.message = '最新输入尚未保留：' + String(error); return false; }
    finally { this.draftWorking = false; this.draftChanged(); }
  }
  private refreshEditorAssets(): void {
    const draft = this.editorDraft;
    const sources: AssetView[] = (this.current()?.assets ?? []).slice();
    for (const pin of draft?.confirmed?.assets ?? []) {
      sources.push(storedAssetView(pin));
    }
    for (const item of this.importRecords) {
      sources.push({ id: item.asset_id, name: item.request.name, kind: item.request.kind, byte_length: item.request.byte_length, sha256: item.request.sha256, media_type: '' });
    }
    this.editorAssets = (draft?.current.assets ?? []).map((selected: AssetSelection): AssetView =>
      sources.filter((asset: AssetView): boolean => asset.id === selected.asset_id).pop() ??
      { id: selected.asset_id, name: '附件信息待核对', kind: 'file', byte_length: '0', sha256: '', media_type: '' });
  }
  private canImportAttachment(): boolean {
    if (this.businessWorking || this.businessPending()) { return false; }
    return this.pageAlive && this.ready && this.editorOpen && !!this.editorDraft && !this.attachmentWorking &&
      !this.rawFork && !this.rawForkWorking && !this.editorBoundary && !this.editorViewRevoked &&
      !this.pasteWorking && !this.busy && !this.draftWorking && !this.draftRetiring && !this.draftRetirementUnknown && !this.attachmentPending &&
      !this.draftConflict && !this.draftCaptureIncomplete && !this.editorDraft?.unknown && this.pending.length === 0;
  }
  private async loadImports(): Promise<boolean> {
    const draft = this.editorDraft, files = this.attachmentFiles;
    if (!draft || !files) { return false; }
    try {
      const cmd = new Command(); cmd.action = 'import_list'; cmd.id = draft.scope.card_id; cmd.draft_id = draft.scope.draft_id;
      const result = await workbench.send(JSON.stringify(cmd));
      if (!result.ok) { throw new Error(result.error); }
      const spools = await files.recover();
      if (this.editorDraft !== draft || !this.editorOpen || !this.pageAlive) { return false; }
      this.importRecords = result.imports;
      this.attachmentDiagnostics = files.recoveryDiagnostics();
      this.pendingSpools = spools.filter((spool: PreparedAttachment): boolean => {
        if (!spool.original_request) { return true; } // No native request was admitted; show cancel-preparation explicitly.
        try { const frozen = JSON.parse(spool.original_request) as ImportCommand;
          return frozen.action === 'import_file' && frozen.import_request.card_id === draft.scope.card_id && frozen.import_request.draft_id === draft.scope.draft_id;
        } catch (_) { return false; }
      });
      this.refreshEditorAssets();
      return true;
    } catch (error) { if (this.editorDraft === draft) { this.message = '附件记录读取失败：' + String(error); } return false; }
  }
  private importBoundary(draft: EditorDraftCoordinator, editor: string): AttachmentImportBoundary {
    return { editor_id: this.attachmentEditorIdentity, card_id: draft.scope.card_id, draft_id: draft.scope.draft_id,
      generation: draft.confirmed?.generation ?? '0', edit_epoch: this.attachmentEditEpoch,
      selected_count: draft.current.assets.length, import_count: this.importRecords.length, title: draft.current.title.text,
      blocked: !this.pageAlive || !this.editorOpen || this.editorDraft !== draft || this.attachmentEditorIdentity !== editor ||
        draft.disposed || draft.unknown || draft.conflicted || this.draftConflict || this.draftCaptureIncomplete ||
        this.busy || this.pasteWorking || this.draftRetiring || this.draftRetirementUnknown || !!this.attachmentPending || !!this.pending ||
        this.title !== draft.current.title.text };
  }
  private async importAttachment(): Promise<void> {
    if (!this.canImportAttachment() || !this.attachmentFiles || !this.editorDraft) { return; }
    const draft = this.editorDraft, files = this.attachmentFiles, editor = this.attachmentEditorIdentity;
    const current = draft.current; this.editorPasteNotice = ''; this.attachmentWorking = true;
    try {
      // Settle already scheduled input before a slow picker. A cancelled
      // unchanged source editor still never creates a new raw journal.
      if (draft.dirty || draft.saving) { await draft.ensureConfirmed(); }
      if (this.importBoundary(draft, editor).blocked || !sameValues(current, draft.current) || !await this.loadImports()) { return; }
      const selection = new AttachmentImportSelection({
        read: (): AttachmentImportBoundary => this.importBoundary(draft, editor),
        select: (maximum: number): Promise<string[]> => files.selectUris(maximum),
        confirm: async (_boundary: AttachmentImportBoundary): Promise<AttachmentImportBoundary> => {
          await draft.ensureConfirmed(); return this.importBoundary(draft, editor);
        },
        importOne: (uri: string, identity: AttachmentImportIdentity, boundary: AttachmentImportBoundary): Promise<AttachmentImportReceipt> =>
          this.importSelectedUri(draft, files, editor, uri, identity, boundary),
        operation: (): string => util.generateRandomUUID(true),
        changed: (state: AttachmentImportSelectionState): void => {
          if (this.pageAlive && this.editorDraft === draft && this.attachmentEditorIdentity === editor) { this.attachmentSelectionState = state; }
        }
      });
      this.attachmentSelection = selection;
      // The selection publishes progress and its final result to the same editor.
      await selection.run();
    } catch (error) {
      if (this.pageAlive && this.editorOpen && this.editorDraft === draft && this.attachmentEditorIdentity === editor) {
        this.message = this.t('附件导入尚未确认：{reason}').replace('{reason}', (): string => this.pasteReason(String(error)));
      }
    } finally { files.discardSelection(); this.attachmentWorking = false; this.draftChanged(); await this.loadImports(); }
  }
  private async importSelectedUri(draft: EditorDraftCoordinator, files: AttachmentFiles, editor: string, uri: string,
    identity: AttachmentImportIdentity, boundary: AttachmentImportBoundary): Promise<AttachmentImportReceipt> {
    let spool: PreparedAttachment | undefined = undefined;
    try {
      spool = await files.prepareUri(uri);
      const now = this.importBoundary(draft, editor);
      if (now.blocked || draft.dirty || now.generation !== identity.expected_generation || now.edit_epoch !== boundary.edit_epoch ||
        now.selected_count !== boundary.selected_count || now.import_count !== boundary.import_count || now.title !== boundary.title) {
        return { outcome: 'cancelled', identity, name: spool.name, next: undefined, error: '草稿发生变化，后续附件未开始导入。' };
      }
      const cmd = new ImportCommand(); const request = cmd.import_request;
      request.card_id = identity.card_id; request.draft_id = identity.draft_id;
      request.expected_generation = identity.expected_generation; request.operation_id = identity.operation_id;
      request.name = spool.name; request.kind = attachmentKind(spool.name); request.byte_length = spool.byte_length; request.sha256 = spool.sha256;
      const outcome = await this.acceptPreparedImport(draft, spool, JSON.stringify(cmd), true);
      return { outcome, identity, name: spool.name, next: outcome === 'selected' ? this.importBoundary(draft, editor) : undefined,
        error: outcome === 'selected' ? '' : '附件已保留，后续附件未开始导入。' };
    } catch (error) {
      const reason = error instanceof AttachmentPreparationError ? error.message : '附件准备失败，后续附件未开始导入。';
      return { outcome: spool?.original_request ? 'unknown' : 'failed', identity, name: spool?.name ?? '', next: undefined,
        error: spool?.original_request ? '附件导入尚未确认，原请求已保留；后续附件未开始导入。' : reason };
    } finally {
      if (spool && !spool.original_request) { try { await files.release(spool); } catch (_) {} }
    }
  }
  private async acceptPreparedImport(draft: EditorDraftCoordinator, spool: PreparedAttachment, original: string, fillTitle: boolean = false): Promise<string> {
    const files = this.attachmentFiles;
    if (!files) { return 'retained'; }
    const request = (JSON.parse(original) as ImportCommand).import_request;
    const result = JSON.parse(await files.importPrepared(spool, original,
      (serialized: string, fd: number): Promise<string> => workbench.importFd(serialized, fd))) as Reply;
    if (!result.ok || result.imports.length !== 1) { throw new Error(result.error || '附件回执缺失'); }
    const record = result.imports[0];
    if (!sameImport(record.request, request)) { throw new Error('原附件回执身份不匹配。'); }
    if (this.editorDraft !== draft || !this.editorOpen || !this.pageAlive) { return 'retained'; }
    if (record.phase === 'retired') { await files.release(spool); this.message = '原导入已结束。'; return 'cancelled'; }
    selectedImport(record, request);
    this.importRecords = this.importRecords.filter((r: ImportRecord): boolean => r.request.operation_id !== request.operation_id).concat([record]);
    await files.release(spool); // Ready is retained in Rust; URI/spool are no longer recovery evidence.
    if (this.editorDraft !== draft || !this.editorOpen || !this.pageAlive || draft.disposed || draft.conflicted || this.draftConflict) { return 'retained'; }
    if (draft.confirmed?.generation !== request.expected_generation || draft.dirty || draft.unknown) {
      this.message = '附件已导入，草稿已变化；可在待处理附件中明确加入。'; return 'retained';
    }
    return await this.addImportedAsset(record, fillTitle, draft) ? 'selected' : 'retained';
  }
  private async retryAttachment(spool: PreparedAttachment): Promise<void> {
    if (!this.canImportAttachment() || !this.editorDraft || !spool.original_request) { return; }
    const draft = this.editorDraft; this.attachmentWorking = true;
    try { await this.acceptPreparedImport(draft, spool, spool.original_request); }
    catch (error) { this.message = '原附件请求核对失败：' + String(error); }
    finally { this.attachmentWorking = false; this.draftChanged(); await this.loadImports(); }
  }
  private async addImportedAsset(record: ImportRecord, fillTitle: boolean = false, expectedDraft?: EditorDraftCoordinator): Promise<boolean> {
    const draft = expectedDraft ?? this.editorDraft;
    if (!draft || draft !== this.editorDraft || !this.pageAlive || !this.editorOpen || draft.disposed || draft.conflicted ||
      record.request.card_id !== draft.scope.card_id || record.request.draft_id !== draft.scope.draft_id ||
      draft.unknown || draft.dirty || !draft.confirmed) { this.message = '请先保留当前草稿，再加入附件。'; return false; }
    const selected = selectedImport(record, record.request);
    const values = draft.current;
    if (values.assets.some((asset: AssetSelection): boolean => asset.asset_id === selected.asset_id)) { return true; }
    const title = fillTitle ? attachmentImportTitle(values.title.text, record.request.name) : undefined;
    if (title !== undefined) {
      const text = new DraftTextValue(); text.text = title; text.selection_base = title.length; text.selection_extent = title.length;
      values.title = text; this.title = title;
    }
    values.assets.push(selected); this.editorValues = copyValues(values); this.dirty = true;
    if (title !== undefined) { this.adoptExternalInput('title', values.title); }
    else { draft.update(values); }
    await draft.flush(); this.message = '附件已保留在草稿中，保存卡片后生效。';
    return this.editorDraft === draft && !draft.dirty && !draft.unknown && !!draft.confirmed && sameValues(draft.current, draft.confirmed.values);
  }
  private async selectPendingImport(record: ImportRecord): Promise<void> {
    if (!this.canImportAttachment()) { return; }
    this.attachmentWorking = true;
    try { await this.addImportedAsset(record); }
    catch (error) { this.message = '附件加入尚未确认：' + String(error); }
    finally { this.attachmentWorking = false; this.draftChanged(); await this.loadImports(); }
  }
  private removeEditorAsset(asset: AssetView, owner: string): void {
    if (!this.canUseAttachmentActions(asset, undefined, undefined, 'remove', owner) || !this.editorDraft) { return; }
    const values = this.editorDraft.current;
    values.assets = values.assets.filter((selection: AssetSelection): boolean => selection.asset_id !== asset.id);
    this.editorValues = copyValues(values); this.dirty = true; this.editorDraft.update(values);
  }
  private abandonImport(record: ImportRecord): void {
    if (!this.canImportAttachment() || !this.editorDraft?.confirmed) { return; }
    const draft = this.editorDraft;
    this.getUIContext().showAlertDialog({ title: '放弃这次附件导入？', message: record.request.name,
      primaryButton: { value: '继续保留', action: () => {} }, secondaryButton: { value: '放弃导入', action: () => {
        if (this.editorDraft !== draft || !this.canImportAttachment() || !draft.confirmed) { return; }
        this.confirmImportAbandonment(draft, record);
      } } });
  }
  private async sendImportDecision(action: string, intent: ImportDecisionIntent): Promise<ImportDecision> {
    const command = new ImportDecisionCommand(); command.action = action; command.import_decision = intent;
    const reply = await workbench.send(JSON.stringify(command));
    const records = reply.import_decisions;
    if (!reply.ok || !Array.isArray(records) || records.length !== 1 || !sameImportDecision(intent, records[0])) {
      throw new Error(reply.error || 'ImportDecisionReceiptChanged');
    }
    return records[0];
  }
  private async completeImportAbandonment(intent: ImportDecisionIntent): Promise<ImportDecision> {
    const committed = await this.sendImportDecision('import_decision_commit', intent);
    if (committed.status !== 'committed') { throw new Error('ImportAbandonmentUnconfirmed'); }
    if (!committed.cleanup_pending || !this.pageAlive || !this.foreground) { return committed; }
    try {
      const cleaned = await this.sendImportDecision('import_decision_cleanup', intent);
      if (cleaned.status === 'committed' && cleaned.committed_revision === committed.committed_revision) { return cleaned; }
      return committed;
    }
    catch (_) { return committed; }
  }
  private async confirmImportAbandonment(draft: EditorDraftCoordinator, record: ImportRecord): Promise<void> {
    const generation = draft.confirmed?.generation;
    if (!generation || !this.foreground || this.editorDraft !== draft || !this.canImportAttachment() ||
      record.request.card_id !== draft.scope.card_id || record.request.draft_id !== draft.scope.draft_id) { return; }
    const intent = new ImportDecisionIntent(); intent.request = record.request;
    intent.operation = util.generateRandomUUID(true); intent.expected_generation = generation;
    this.attachmentWorking = true;
    try {
      const prepared = await this.sendImportDecision('import_decision_prepare', intent);
      if (prepared.status !== 'pending') { throw new Error('ImportAbandonmentNotPending'); }
      if (!this.pageAlive || !this.foreground || !this.editorOpen || this.editorDraft !== draft ||
        draft.confirmed?.generation !== generation || draft.dirty || draft.unknown) { return; }
      const confirmed = await this.completeImportAbandonment(intent);
      if (this.pageAlive && this.editorDraft === draft) { this.message = this.importDecisionStatus(confirmed); }
    } catch (_) {
      if (this.pageAlive && this.editorDraft === draft) { this.message = '未能核对这笔决定。请刷新后重试。'; }
    } finally { this.attachmentWorking = false; await this.loadImports(); }
  }
  private canOpenImportDecisions(): boolean {
    return this.pageAlive && this.foreground && this.ready && !this.attachmentWorking && !this.draftActionBusy &&
      !this.importDecisionOpen && !this.attachmentPreviewOpen && !this.studioClosing;
  }
  private openImportDecisions(): void {
    if (!this.canOpenImportDecisions()) { return; }
    this.importDecisions = []; this.importDecisionAfter = ''; this.importDecisionNotice = '';
    this.importDecisionOpen = true;
    this.refreshImportDecisions();
  }
  private closeImportDecisions(): void {
    if (!this.importDecisionOpen || this.importDecisionBusy || this.studioClosing) { return; }
    this.beginStudioExit('import-decisions', (): void => { this.importDecisionOpen = false; });
  }
  private async readImportDecisionPage(after: string): Promise<void> {
    const command = new ImportDecisionCommand(); command.action = 'import_decision_list'; command.import_decision.after = after;
    const reply = await workbench.send(JSON.stringify(command));
    const page = reply.import_decisions; const next = reply.import_decision_next_after;
    if (!reply.ok || !Array.isArray(page) || page.length > 16 || !page.every(validImportDecision) ||
      typeof next !== 'string' || (next.length > 0 && (next === after || page.length !== 16))) {
      throw new Error(reply.error || 'ImportDecisionPageChanged');
    }
    if (!this.pageAlive || !this.importDecisionOpen) { return; }
    const loaded = after ? this.importDecisions.concat(page) : page;
    if (new Set<string>(loaded.map((item: ImportDecision): string => item.operation)).size !== loaded.length) {
      throw new Error('DuplicateImportDecision');
    }
    this.importDecisions = loaded; this.importDecisionAfter = next;
  }
  private async refreshImportDecisions(more: boolean = false): Promise<void> {
    if (!this.importDecisionOpen || !this.pageAlive || !this.foreground || this.importDecisionBusy ||
      (more && !this.importDecisionAfter)) { return; }
    this.importDecisionBusy = true; this.importDecisionNotice = '';
    try { await this.readImportDecisionPage(more ? this.importDecisionAfter : ''); }
    catch (_) { this.importDecisionNotice = '未能核对这笔决定。请刷新后重试。'; }
    finally { this.importDecisionBusy = false; }
  }
  private importDecisionStatus(record: ImportDecision): string {
    if (record.status === 'pending') { return '待确认：原放弃请求尚未确认。'; }
    if (record.status === 'cancelled') { return '已取消：原来的放弃请求不会再执行。'; }
    if (record.status === 'conflict') { return '冲突：草稿已变化，只能取消这笔请求。'; }
    return record.cleanup_pending ? '导入已结束，清理待确认' : '已完成：已放弃这次附件导入。';
  }
  private confirmCancelImportDecision(record: ImportDecision): void {
    if (!record.cancellable || this.importDecisionBusy || !this.importDecisionOpen) { return; }
    this.getUIContext().showAlertDialog({
      title: this.t('取消这笔放弃请求？'),
      message: this.t('取消后，原来的放弃请求将失效。这不会删除附件，也不会撤销其他修改。'),
      primaryButton: { value: this.t('关闭'), action: () => {} },
      secondaryButton: { value: this.t('取消放弃请求'), action: (): void => { this.actOnImportDecision(record, 'import_decision_cancel'); } }
    });
  }
  private async actOnImportDecision(record: ImportDecision, action: string): Promise<void> {
    if (!this.pageAlive || !this.foreground || !this.importDecisionOpen || this.importDecisionBusy || this.studioClosing) { return; }
    const intent = new ImportDecisionIntent(); intent.request = record.request;
    intent.operation = record.operation; intent.expected_generation = record.expected_generation;
    if (!this.importDecisions.some((item: ImportDecision): boolean => sameImportDecision(intent, item))) { return; }
    this.importDecisionBusy = true; this.importDecisionNotice = '';
    try {
      const current = await this.sendImportDecision('import_decision_read', intent);
      if (!this.pageAlive || !this.foreground || !this.importDecisionOpen) { return; }
      const applicable = action === 'import_decision_cancel' ? current.cancellable :
        action === 'import_decision_commit' ? current.status === 'pending' :
        action === 'import_decision_cleanup' && current.cleanup_pending;
      if (!applicable) {
        this.importDecisions = this.importDecisions.map((item: ImportDecision): ImportDecision =>
          item.operation === current.operation ? current : item);
        return;
      }
      const confirmed = action === 'import_decision_commit' ?
        await this.completeImportAbandonment(intent) : await this.sendImportDecision(action, intent);
      if (!this.pageAlive || !this.importDecisionOpen) { return; }
      this.importDecisions = this.importDecisions.map((item: ImportDecision): ImportDecision =>
        item.operation === current.operation ? confirmed : item);
      try { await this.readImportDecisionPage(''); }
      catch (_) { this.importDecisionNotice = '操作已确认，但列表尚未刷新。请刷新查看最新状态。'; }
      if (this.editorOpen) { await this.loadImports(); }
    } catch (_) {
      if (this.pageAlive) { this.importDecisionNotice = '未能核对这笔决定。请刷新后重试。'; }
    } finally { this.importDecisionBusy = false; }
  }
  private async cancelPrepared(spool: PreparedAttachment): Promise<void> {
    if (!this.attachmentFiles || spool.original_request || this.attachmentWorking) { return; }
    this.attachmentWorking = true;
    try { await this.attachmentFiles.release(spool); this.message = '尚未开始的附件准备已取消。'; }
    catch (error) { this.message = '附件缓存清理失败：' + String(error); }
    finally { this.attachmentWorking = false; await this.loadImports(); }
  }
  private async reconcileImports(): Promise<void> {
    const draft = this.editorDraft;
    if (!draft || this.attachmentWorking) { return; }
    const cmd = new Command(); cmd.action = 'import_reconcile'; cmd.id = draft.scope.card_id; cmd.draft_id = draft.scope.draft_id;
    this.attachmentPending = JSON.stringify(cmd); await this.retryAttachmentCleanup();
  }
  private async retryAttachmentCleanup(): Promise<void> {
    if (!this.attachmentPending || this.attachmentWorking) { return; }
    const original = this.attachmentPending; this.attachmentWorking = true;
    try {
      const result = await workbench.send(original);
      if (!result.ok) {
        if (result.effect === 'not_committed') { this.attachmentPending = ''; }
        throw new Error(result.error);
      }
      this.attachmentPending = ''; this.message = '原附件导入已结束。';
    } catch (error) { this.message = '附件清理尚未确认：' + String(error); }
    finally { this.attachmentWorking = false; await this.loadImports(); }
  }
  private sameAttachment(expected: AssetView, actual: AssetView): boolean {
    return expected.id === actual.id && expected.sha256 === actual.sha256 && expected.byte_length === actual.byte_length &&
      expected.name === actual.name && expected.kind === actual.kind;
  }
  private attachmentReadCommand(asset: AssetView, c?: CardView, review?: DraftRecord): Command {
    const cmd = new Command();
    if (c) {
      const current = this.cards.find((card: CardView): boolean => card.id === c.id);
      // Favorite covers also read a saved attachment without opening the detail dialog.
      // The dialog owner is checked separately for interactive actions.
      if (review || !current || current.source !== c.source || current.revision !== c.revision ||
        current.deleted !== c.deleted || !current.assets.some((value: AssetView): boolean => this.sameAttachment(asset, value))) {
        throw new Error('附件来源已变化，请重新打开卡片。');
      }
      cmd.action = 'attachment_export'; cmd.id = c.id; cmd.source = c.source; cmd.generation = c.revision;
    } else if (review) {
      if (!this.draftsOpen || !this.draftReview || !this.sameDraftSnapshot(review, this.draftReview) ||
        !this.draftReview.assets.some((pin: StoredAsset): boolean => this.sameAttachment(asset, storedAssetView(pin)))) {
        throw new Error('DraftReviewAttachmentChanged');
      }
      cmd.action = 'draft_asset_export'; cmd.id = review.scope.card_id;
      cmd.draft_id = review.scope.draft_id; cmd.generation = review.generation;
    } else {
      const draft = this.editorDraft;
      if (!this.editorOpen || !draft || draft.disposed || !draft.current.assets.some((selection: AssetSelection): boolean => selection.asset_id === asset.id)) {
        throw new Error('附件已从当前草稿移除。');
      }
      const confirmed = draft.confirmed;
      const pin = confirmed?.assets.find((value: StoredAsset): boolean => value.selection.asset_id === asset.id);
      if (confirmed && pin) {
        if (pin.display_name !== asset.name || pin.sha256 !== asset.sha256 || pin.byte_length !== asset.byte_length) {
          throw new Error('附件信息尚未确认，请先保留草稿后重试。');
        }
        cmd.action = 'draft_asset_export'; cmd.id = draft.scope.card_id; cmd.draft_id = draft.scope.draft_id; cmd.generation = confirmed.generation;
      } else {
        const current = this.current();
        if (!current || current.id !== draft.scope.card_id || current.source !== this.draftSource ||
          !current.assets.some((value: AssetView): boolean => this.sameAttachment(asset, value))) {
          throw new Error('附件信息尚未确认，请先保留草稿后重试。');
        }
        cmd.action = 'attachment_export'; cmd.id = current.id; cmd.source = current.source; cmd.generation = current.revision;
      }
    }
    cmd.attachment_id = asset.id;
    return cmd;
  }
  private attachmentReadRequest(asset: AssetView, c?: CardView, review?: DraftRecord): string {
    return JSON.stringify(this.attachmentReadCommand(asset, c, review));
  }
  private attachmentSourceCheck(request: string, asset: AssetView, c?: CardView, review?: DraftRecord): () => boolean {
    const library = this.libraryScope, files = this.attachmentFiles;
    const draft = this.editorDraft, owner = this.editorViewOwner;
    return (): boolean => {
      if (!this.pageAlive || library !== this.libraryScope || this.attachmentFiles !== files || (c && this.detailId !== c.id) ||
        (!c && !review && (this.editorDraft !== draft || !this.ownsEditorView(owner)))) { return false; }
      try { return this.attachmentReadRequest(asset, c, review) === request; }
      catch (_) { return false; }
    };
  }
  private async saveAttachmentCopy(asset: AssetView, card?: CardView, review?: DraftRecord, owner: string = ''): Promise<void> {
    const files = this.attachmentFiles;
    if (!files || !this.canUseAttachmentActions(asset, card, review, 'save', owner)) { return; }
    const request = this.attachmentReadRequest(asset, card, review), route = this.topStudioDialog();
    const current = this.attachmentSourceCheck(request, asset, card, review);
    const visible = (): boolean => !this.studioClosing && this.topStudioDialog() === route && current();
    this.attachmentWorking = true;
    if (review) { this.draftDrawerStatus = this.t('正在导出附件…'); }
    try {
      const saved = await files.exportToPicker(request, asset.name, async (wire: string, fd: number): Promise<string> => {
        // File work can queue behind another operation. Check the owner again before the native read and before the picker.
        if (!this.foreground || !visible() || wire !== request) { throw new Error('附件来源已变化，请重新打开卡片。'); }
        const response = await workbench.exportFd(wire, fd);
        const result = JSON.parse(response) as FileStreamReply;
        if (!this.foreground || !visible() || !result.ok || result.byte_length !== asset.byte_length || result.sha256 !== asset.sha256) {
          throw new Error('文件未能完成读取或验证。');
        }
        return response;
      }, !!review);
      if (!visible()) { return; }
      if (review) { this.draftDrawerStatus = saved ? this.t('附件已导出。') : ''; }
      else { this.message = this.t(saved ? '附件已导出。' : '已取消导出。'); }
    } catch (error) {
      if (!visible()) { return; }
      if (review) {
        this.draftDrawerStatus = this.t(error instanceof ExportDestinationError ?
          '附件保存结果待核对，请检查目标文件。' : '附件导出未完成。');
      } else {
        this.message = this.t('附件导出未完成：') + this.t(error instanceof Error ? error.message : String(error));
      }
    } finally { this.attachmentWorking = false; }
  }
  private async previewAttachment(asset: AssetView, c?: CardView, review?: DraftRecord, returnTileFocus: boolean = false): Promise<void> {
    if (!this.attachmentFiles || !this.canUseAttachmentActions(asset, c, review, 'preview', this.editorViewOwner)) { return; }
    const files = this.attachmentFiles, epoch = ++this.attachmentPreviewEpoch;
    const route = this.topStudioDialog();
    const kind = attachmentPreviewKind(asset);
    let candidate: VerifiedPreview | undefined = undefined;
    this.attachmentWorking = true; this.attachmentPreviewOpen = true; this.attachmentPreviewLoading = true; this.attachmentPreviewFailure = '';
    this.attachmentPreviewKind = kind; this.attachmentPreviewTitle = asset.name; this.attachmentPreviewFallback = undefined;
    this.attachmentFocusOrigin = undefined; this.attachmentPreviewSource = undefined;
    this.attachmentPreviewFrameHeight = -1; this.mediaFullscreen = false;
    try {
      const original = this.attachmentReadRequest(asset, c, review);
      const current = this.attachmentSourceCheck(original, asset, c, review);
      if (returnTileFocus) {
        this.attachmentFocusOrigin = {
          id: this.attachmentTileActionId(asset, c, review),
          sourceCurrent: (): boolean => this.topStudioDialog() === route && current()
        };
      }
      const verified = await files.previewFile(original, asset.name,
        (serialized: string, fd: number): Promise<string> => workbench.exportFd(serialized, fd), 'dialog', asset.byte_length, asset.sha256);
      candidate = verified;
      if (!this.pageAlive || epoch !== this.attachmentPreviewEpoch) { return; }
      if (!current()) { throw new Error('附件来源已变化，请重新打开卡片。'); }
      this.attachmentPreview = verified; candidate = undefined;
      if (['pdf', 'docx', 'xlsx', 'audio', 'video'].includes(kind) && !attachmentOpenBlocked(asset.name)) {
        this.attachmentPreviewSource = current;
        this.attachmentPreviewFallback = async (): Promise<void> => {
          if (this.topStudioDialog() !== route || !current()) { return; }
          await this.openSystemAttachment(asset, true, c, review);
        };
      }
      if (kind === 'audio' || kind === 'video') {
        await this.music?.pauseForMedia();
        if (!this.pageAlive || !this.foreground || epoch !== this.attachmentPreviewEpoch || !current()) { return; }
        const source = new PlaybackSource(); source.token = verified.token; source.path = verified.path;
        source.uri = verified.uri; source.kind = kind; source.byteLength = Number(verified.byte_length);
        await this.mediaPlayback.open(source);
      }
    } catch (error) {
      if (this.pageAlive && epoch === this.attachmentPreviewEpoch) {
        this.attachmentPreviewFailure = this.t('附件预览失败：') + this.t(error instanceof Error ? error.message : String(error));
      }
    }
    finally {
      if (candidate) { try { await this.releaseImageToken(candidate.token); } catch (_) {} }
      this.attachmentWorking = false;
      if (epoch === this.attachmentPreviewEpoch) { this.attachmentPreviewLoading = false; }
      this.restoreAttachmentFocus();
    }
  }
  private attachmentPreviewExiting(): boolean {
    return this.studioClosing === 'attachment' || this.attachmentPreviewClosing;
  }
  private canOpenPreviewExternally(): boolean {
    return this.pageAlive && this.foreground && !this.busy && !this.attachmentWorking &&
      this.attachmentPreviewOpen && !this.attachmentPreviewExiting() && !this.mediaFullscreen &&
      !!this.attachmentPreview && !!this.attachmentPreviewFallback && !!this.attachmentPreviewSource &&
      !!this.fileOpen && this.fileOpenState.can_open_default && this.attachmentPreviewSource() &&
      (this.attachmentPreviewIsDocument() ||
        this.mediaView.phase === 'failed' && this.mediaView.token === this.attachmentPreview.token);
  }
  private requestAttachmentFallback(): void {
    const open = this.attachmentPreviewFallback;
    if (!open || !this.canOpenPreviewExternally()) { return; }
    this.attachmentPreviewEpoch++;
    this.beginStudioExit('attachment', (): void => { this.openAttachmentAfterPreview(open); });
  }
  private async openAttachmentAfterPreview(open: () => Promise<void>): Promise<void> {
    const epoch = this.attachmentPreviewEpoch + 1;
    await this.closeAttachmentPreview();
    if (this.pageAlive && this.foreground && !this.attachmentPreviewOpen && epoch === this.attachmentPreviewEpoch) { await open(); }
  }
  private requestAttachmentPreviewClose(): void {
    if (!this.attachmentPreviewOpen || this.attachmentPreviewClosing || this.studioClosing) { return; }
    if (this.mediaFullscreen) { this.closeAttachmentPreview(true); return; }
    // Stop accepting a late preview preparation or play request at the start
    // of the visual exit. The verified file stays owned until player disposal.
    this.attachmentPreviewEpoch++;
    this.beginStudioExit('attachment', (): void => { this.closeAttachmentPreview(true); });
    this.updateAttachmentScreen();
  }
  private async closeAttachmentPreview(returnTileFocus: boolean = false): Promise<void> {
    if (this.attachmentPreviewClosing) { return; }
    const epoch = ++this.attachmentPreviewEpoch;
    this.attachmentPreviewLoading = false; this.attachmentPreviewClosing = true;
    this.updateAttachmentScreen();
    this.attachmentPreviewFallback = undefined; this.attachmentPreviewSource = undefined;
    try {
      let windowRestored: boolean = true;
      try { await this.fullscreen.exit(); } catch (_) { windowRestored = false; }
      // A rejected native release retains the descriptor and its verified
      // file; keeping this modal open gives the same owner an explicit retry.
      await this.mediaPlayback.dispose();
      const preview = this.attachmentPreview; this.attachmentPreview = undefined;
      this.attachmentPreviewFailure = windowRestored ? '' : this.t('播放器已关闭，窗口还未恢复。请重试关闭。');
      if (preview && this.attachmentFiles) {
        try { await this.releaseImageToken(preview.token); }
        catch (_) { if (this.pageAlive) { this.message = this.t('预览已关闭，临时文件清理尚未完成。'); } }
      }
      this.attachmentPreviewOpen = !windowRestored;
    } catch (_) {
      if (this.pageAlive) { this.attachmentPreviewFailure = this.t('媒体尚未完成关闭，文件已保留。请重试关闭。'); }
    } finally { this.attachmentPreviewClosing = false; }
    if (this.attachmentPreviewOpen) { return; }
    if (returnTileFocus && this.attachmentFocusOrigin) {
      this.attachmentFocusOrigin.closedEpoch = epoch;
      this.restoreAttachmentFocus();
    } else { this.attachmentFocusOrigin = undefined; }
  }
  private restoreAttachmentFocus(): void {
    const origin = this.attachmentFocusOrigin;
    if (!origin || origin.closedEpoch === undefined || this.attachmentPreviewOpen || this.attachmentWorking) { return; }
    this.attachmentFocusOrigin = undefined;
    if (!this.pageAlive || !this.foreground) { return; }
    try {
      this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
        if (!this.pageAlive || !this.foreground || this.studioClosing || this.attachmentPreviewEpoch !== origin.closedEpoch) { return; }
        try {
          if (origin.sourceCurrent()) { this.getUIContext().getFocusController().requestFocus(origin.id); }
        } catch (_) { /* The original attachment may no longer be available. */ }
      }));
    } catch (_) { /* The source view may have unmounted before the frame request. */ }
  }
  private async openSystemAttachment(asset: AssetView, defaultApp: boolean, c?: CardView, review?: DraftRecord): Promise<void> {
    const files = this.attachmentFiles, opener = this.fileOpen;
    if (!files || !opener || !this.canUseAttachmentActions(asset, c, review, defaultApp ? 'default' : 'system', this.editorViewOwner)) { return; }
    const original = this.attachmentReadRequest(asset, c, review), route = this.topStudioDialog();
    const current = this.attachmentSourceCheck(original, asset, c, review);
    const visible = (): boolean => !this.studioClosing && this.foreground && this.topStudioDialog() === route && current();
    let candidate: VerifiedPreview | undefined = undefined;
    this.attachmentWorking = true;
    try {
      const verified = await files.previewFile(original, asset.name,
        (serialized: string, fd: number): Promise<string> => workbench.exportFd(serialized, fd), 'open', asset.byte_length, asset.sha256);
      candidate = verified;
      if (!visible() || this.busy || this.fileOpen !== opener) { return; }
      if ((defaultApp ? this.fileOpenState.can_open_default : this.fileOpenState.can_open_preview) &&
        await opener.open(verified, defaultApp)) { candidate = undefined; }
      else if (visible()) {
        const failure = this.t(defaultApp ? '文件打开操作未能开始，请重新选择附件。' : '已有系统预览窗口，请先结束查看。');
        if (review) { this.draftDrawerStatus = failure; }
        else { this.message = failure; }
      }
    } catch (error) {
      if (!visible()) { return; }
      if (review) { this.draftDrawerStatus = this.t('文件打开未完成。'); }
      else { this.message = this.t('文件打开未完成：') + this.t(error instanceof Error ? error.message : String(error)); }
    } finally {
      // Once adopted, an unknown system dispatch also owns the lease. Never
      // delete its bytes just because a UI route disappeared or await failed.
      if (candidate && !opener.owns(candidate)) { try { await files.releasePreview(candidate.token); } catch (_) {} }
      this.attachmentWorking = false;
      if (this.pageAlive && this.attachmentFiles === files) { this.previewCleanupPending = files.previewCleanupPending(); }
    }
  }

  private attachmentOpenMessage(message: string): string {
    const cleanup = ' 临时文件清理未完成，可明确重试。';
    return message.endsWith(cleanup) ? this.t(message.slice(0, -cleanup.length)) + this.t(cleanup) : this.t(message);
  }
  @Builder
  FileOpenEntries() {
    ForEach(this.fileOpenState.files, (entry: AttachmentOpenView) => {
      Column({ space: 5 }) {
        Text(entry.name).fontSize(12).fontColor(this.ink()).width('100%').maxLines(2)
        Text(this.attachmentOpenMessage(entry.message)).fontSize(11).fontColor(this.muted()).width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          if (!entry.default_app) {
            Button(this.t('关闭系统预览'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent())
              .backgroundColor(Color.Transparent).enabled(!this.fileOpenState.busy)
              .onClick(() => this.fileOpen?.close(entry.token)).id('attachment-system-close')
            Button(this.t('核对'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent())
              .backgroundColor(Color.Transparent).enabled(!this.fileOpenState.busy)
              .onClick(() => this.fileOpen?.reconcile(entry.token)).id('attachment-system-reconcile')
          }
          if (entry.can_finish) {
            Button(this.t('已结束查看，清理临时文件'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent())
              .backgroundColor(Color.Transparent).enabled(!this.fileOpenState.busy)
              .accessibilityText(this.t('已结束查看，清理临时文件') + ' · ' + entry.name)
              .onClick(() => this.fileOpen?.finishReadersClosed(entry.token))
              .id(this.fileOpenState.files.length === 1 ? 'attachment-system-finish' : 'attachment-system-finish:' + entry.token)
          }
        }.width('100%')
      }.width('100%').id('attachment-open-file:' + entry.token)
    }, (entry: AttachmentOpenView): string => entry.token + ':' + entry.can_finish.toString() + ':' + entry.message)
  }

  @Builder
  FileOpenNotice() {
    if (this.fileOpenState.phase !== 'idle' || this.fileOpenState.retained) {
      Column({ space: 8 }) {
        if (this.fileOpenState.phase !== 'idle' &&
          !this.fileOpenState.files.some((entry: AttachmentOpenView): boolean => entry.token === this.fileOpenState.notice_token)) {
          Text(this.fileOpenState.name).fontSize(12).fontColor(this.ink()).width('100%').maxLines(2)
          Text(this.attachmentOpenMessage(this.fileOpenState.message)).fontSize(11).fontColor(this.muted()).width('100%')
        }
        if (this.fileOpenState.files.length > 1) {
          Scroll() {
            Column({ space: 8 }) { this.FileOpenEntries() }.width('100%')
          }.width('100%').constraintSize({ maxHeight: 220 }).align(Alignment.TopStart)
            .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
            .id('attachment-open-files')
        } else {
          this.FileOpenEntries()
        }
      }.width('100%').padding(10).backgroundColor(alpha(this.accent(), .05)).borderRadius(this.round(10)).id('attachment-system-state')
    }
  }
  private async releaseImageToken(token: string): Promise<void> {
    const files = this.attachmentFiles;
    if (!files) { return; }
    try { await files.releasePreview(token); }
    finally { this.previewCleanupPending = files.previewCleanupPending(); }
  }
  private async retryImageCleanup(): Promise<void> {
    if (!this.attachmentFiles || this.previewCleanupWorking) { return; }
    this.previewCleanupWorking = true;
    try { await this.attachmentFiles.retryPreviewCleanup(); }
    catch (_) { this.message = '图片缓存尚未清理，请稍后重试。'; }
    finally { this.previewCleanupPending = this.attachmentFiles.previewCleanupPending(); this.previewCleanupWorking = false; }
  }
  @Builder
  PreviewCleanupNotice() {
    if (this.previewCleanupPending) {
      Row({ space: 8 }) {
        Text('预览临时文件未能清理').fontSize(11).fontColor(this.muted()).layoutWeight(1)
        Button('重试清理', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.previewCleanupWorking).onClick(() => this.retryImageCleanup()).id('preview-cleanup-retry')
      }.width('100%')
    }
  }
  private async keepDraftAndClose(announce: boolean = false): Promise<void> {
    if (this.businessWorking || this.businessPending()) { return; }
    const draft = this.editorDraft;
    if (!draft || this.rawFork || this.editorBoundary || !this.ownsEditorView(this.editorViewOwner)) { return; }
    this.editorBoundary = 'keep';
    try {
      if (!(await this.flushDraft())) { this.editorBoundary = ''; return; }
      draft.pauseWrites();
      if (!(await this.revokeEditorView(draft))) { return; }
      draft.resumeWrites();
      if (this.draftCaptureIncomplete || !(await this.flushDraft())) { this.editorBoundary = ''; this.remountEditorView(draft); return; }
      // Windows also journals an empty new card. Closing the dialog is quiet,
      // while the explicit Keep action can acknowledge a confirmed journal.
      const notice = announce && draft.confirmed ? '草稿已保留' : '';
      const owner = this.editorViewOwner;
      const library = this.libraryScope;
      this.dirty = false; this.editorOpen = false; this.message = notice;
      draft.dispose(); this.editorDraft = undefined; this.editorBoundary = '';
      this.taskEditId = ''; this.taskRenameText = ''; this.taskText = '';
      try { await this.loadDrafts(); }
      catch (_) {
        if (this.pageAlive && this.libraryScope === library && !this.editorOpen && !this.draftsOpen &&
          this.editorViewOwner === owner && this.message === notice) { this.message = '草稿列表未能刷新。'; }
      }
    } finally { if (!this.editorDraft || this.editorDraft === draft) { this.draftWorking = false; } }
  }
  private async closeSavedEditor(expected: DraftValues, epoch: number): Promise<boolean> {
    const draft = this.editorDraft;
    if (!draft || this.rawFork || this.editorBoundary || !this.ownsEditorView(this.editorViewOwner)) { return false; }
    if (this.draftCaptureIncomplete || this.editorInputEpoch !== epoch || !sameValues(draft.current, expected)) {
      if (!this.draftCaptureIncomplete) { await this.beginRawFork(); } return false;
    }
    this.editorBoundary = 'saved'; this.draftWorking = true;
    try {
      if (!(await this.flushDraft())) { this.editorBoundary = ''; return false; }
      draft.pauseWrites();
      if (!(await this.revokeEditorView(draft))) { return false; }
      draft.resumeWrites();
      if (this.draftCaptureIncomplete || this.editorInputEpoch !== epoch || !sameValues(draft.current, expected)) {
        this.editorBoundary = ''; const remounted = await this.remountEditorView(draft);
        this.message = '关闭期间有较新的输入，编辑器已保留；正在接续完整草稿。';
        if (remounted && !this.draftCaptureIncomplete) { await this.beginRawFork(); } return false;
      }
      if (!(await this.flushDraft())) { this.editorBoundary = ''; this.remountEditorView(draft); return false; }
      const retired = await this.retireDraft(expected);
      if (retired) { this.editorBoundary = ''; return true; }
      if (!this.draftRetirementUnknown) { this.editorBoundary = ''; this.remountEditorView(draft); }
      return false;
    } finally { this.draftWorking = false; }
  }
  private async retireDraft(expected?: DraftValues, reconcile: boolean = false): Promise<boolean> {
    const draft = this.editorDraft, record = draft?.confirmed;
    if (!this.editorViewRevoked || this.editorViewVisible || this.editorBoundaryDraft !== draft) {
      this.message = '编辑器尚未撤销，草稿清理未开始。'; return false;
    }
    if (this.draftRetiredIdentity && this.draftRetiredIdentity === draft?.scope.draft_id) { return false; }
    if (!draft || !record) { this.editorDraft?.dispose(); this.editorDraft = undefined; return true; }
    if (!reconcile && this.draftRetirementUnknown) { return false; }
    if (draft.saving || draft.unknown || draft.dirty || !sameValues(draft.current, record.values) ||
      (expected && !sameValues(draft.current, expected))) {
      this.message = '卡片已保存，后续输入的草稿仍保留。'; return false;
    }
    if (this.draftRetirement.length === 0) {
      const cmd = new Command(); cmd.action = 'draft_discard'; cmd.id = record.scope.card_id;
      cmd.draft_id = record.scope.draft_id; cmd.generation = record.generation; cmd.operation = util.generateRandomUUID(true);
      this.draftRetirement = JSON.stringify(cmd);
    }
    const editor = this.attachmentEditorIdentity, inputEpoch = this.editorInputEpoch, captured = copyValues(draft.current), original = this.draftRetirement;
    this.draftRetiring = true;
    try {
      const result = await workbench.send(original);
      if (!result.ok) {
        if (result.effect === 'not_committed' && !this.draftRetirementUnknown) { this.draftRetirement = ''; }
        else { this.draftRetirementUnknown = true; }
        this.message = '草稿清理未确认：' + result.error; return false;
      }
      if (result.drafts.length !== 1 || result.drafts[0].active || result.drafts[0].current_active ||
        result.drafts[0].scope.card_id !== record.scope.card_id || result.drafts[0].scope.draft_id !== record.scope.draft_id ||
        result.drafts[0].generation !== nextGeneration(record.generation) || result.drafts[0].current_generation !== result.drafts[0].generation) {
        throw new Error('草稿清理回执不匹配');
      }
      if (this.editorDraft !== draft || this.attachmentEditorIdentity !== editor || this.editorInputEpoch !== inputEpoch ||
        !sameValues(draft.current, captured) || this.draftCaptureIncomplete) {
        if (this.draftRetirement === original) { this.draftRetirement = ''; this.draftRetirementUnknown = false; }
        if (this.editorDraft === draft) {
          this.draftRetiredIdentity = record.scope.draft_id; this.draftConflict = true;
          this.draftStatus = '旧草稿已清理，较新的输入仅在当前编辑器中，尚未写入新草稿。'; this.message = this.draftStatus;
        }
        return false;
      }
      draft.dispose(); this.editorDraft = undefined; this.draftStatus = ''; this.draftConflict = false;
      this.draftRetirement = ''; this.draftRetirementUnknown = false;
      this.draftRecords = this.draftRecords.filter((r: DraftRecord) => r.scope.draft_id !== record.scope.draft_id);
      try { await this.loadDrafts(); } catch (_) { this.message = '草稿已清理，列表刷新失败，请重新打开工作区核对。'; }
      return this.editorDraft === undefined && this.attachmentEditorIdentity === editor && this.editorInputEpoch === inputEpoch;
    } catch (_) {
      this.draftRetirementUnknown = true; this.message = '草稿清理回复未确认，原操作已保留，请显式核对。'; return false;
    } finally { this.draftRetiring = false; }
  }
  private discardDraft(): void {
    if (this.businessWorking || this.businessPending()) { this.message = '原保存请求尚未完成，不能放弃所属草稿。'; return; }
    if (this.attachmentWorking || this.pasteWorking) { return; }
    if (this.busy || this.pending.length > 0 || this.draftWorking || this.editorDraft?.unknown || this.rawFork || this.rawForkWorking || this.editorBoundary) { return; }
    this.getUIContext().showAlertDialog({ title: this.t('放弃这份草稿？'), message: this.t('草稿中的文字将被丢弃，已保存卡片保持原样。'),
      primaryButton: { value: this.t('继续编辑'), action: () => {} },
      secondaryButton: { value: this.t('放弃草稿'), action: () => this.discardDraftConfirmed() } });
  }
  private async discardDraftConfirmed(): Promise<void> {
    if (this.businessWorking || this.businessPending()) { return; }
    const draft = this.editorDraft;
    if (this.draftCaptureIncomplete) { this.message = '完整输入尚未捕获，放弃未执行。'; return; }
    if (!draft || this.rawFork || this.editorBoundary || this.pending.length > 0) { return; }
    this.editorBoundary = 'discard';
    this.draftWorking = true;
    try {
      if (!(await this.flushDraft())) { this.editorBoundary = ''; return; }
      if (this.editorDraft !== draft || !this.ownsEditorView(this.editorViewOwner)) { return; }
      draft.pauseWrites();
      if (!(await this.revokeEditorView(draft))) { return; }
      if (this.draftCaptureIncomplete) {
        draft.resumeWrites(); this.editorBoundary = ''; this.remountEditorView(draft);
        this.message = '关闭期间的输入无法完整确认，放弃未执行；原事件仍保留，请完成输入后重试。'; return;
      }
      draft.resumeWrites();
      if (!(await this.flushDraft())) { this.editorBoundary = ''; this.remountEditorView(draft); return; }
      if (await this.retireDraft()) {
        if (this.captureRequest?.draftId === draft.scope.draft_id) { this.captureRequest = undefined; }
        this.dirty = false; this.taskText = ''; this.editorOpen = false; this.editorBoundary = '';
      }
      else if (!this.draftRetirementUnknown && this.editorDraft === draft) { this.editorBoundary = ''; this.remountEditorView(draft); }
    } catch (_) { this.message = '草稿放弃未确认，记录仍保留，请重新读取后核对。'; }
    finally { this.draftWorking = false; this.draftRetiring = false; }
  }
  private canRecoverDraftWrite(owner: string, pending: string): boolean {
    const draft = this.editorDraft;
    return !this.draftWorking && !!draft && draft.canInspectPending && !!pending && draft.pending === pending &&
      this.ownsEditorView(owner) && this.ready && this.foreground && this.topStudioDialog() === 'editor' &&
      !this.studioClosing && !this.draftRetiring && !this.draftRetirementUnknown &&
      !this.busy && !this.pending && !this.pasteWorking && !this.attachmentWorking && !this.fieldValidationWorking &&
      !this.editorBoundary && !this.rawFork && !this.rawForkWorking && !this.businessWorking && !this.businessPending() &&
      this.draftRetiredIdentity !== draft.scope.draft_id;
  }
  private async recoverDraftWrite(mode: 'check' | 'retry', owner: string, pending: string): Promise<void> {
    const draft = this.editorDraft, library = this.libraryScope;
    if (!draft || !this.canRecoverDraftWrite(owner, pending)) { return; }
    const previous = draft.scope;
    const current = (): boolean => this.editorDraft === draft && !draft.disposed &&
      this.libraryScope === library && this.ownsEditorView(owner);
    let failed = false;
    this.draftWorking = true;
    try {
      // Reconcile only this frozen journal write. New input and card Save remain independent.
      if (mode === 'check') { await draft.inspectPending(); }
      else { await draft.retry(); }
      if (current() && draft.scope.source_revision !== previous.source_revision) {
        this.draftSource = draft.scope.source;
        this.draftConflict = this.current()?.source !== this.draftSource;
      }
    } catch (_) { failed = true; }
    finally {
      this.draftWorking = false;
      if (current()) {
        this.draftChanged();
        if (failed && draft.unknown && draft.pending === pending && !draft.conflicted) {
          this.draftStatus = mode === 'check' ? '尚未确认原草稿，未重试写入。' : '草稿保存仍未确认，原请求已保留。';
        }
      }
    }
  }
  private async retryDraftRetirement(): Promise<void> {
    if (!this.draftRetirementUnknown || this.draftWorking || this.busy) { return; }
    this.draftWorking = true;
    try { if (await this.retireDraft(undefined, true)) { this.dirty = false; this.editorOpen = false; this.editorBoundary = ''; } }
    finally { this.draftWorking = false; }
  }
  private editorInputChanged(name: string, value: string, preview?: PreviewText): void {
    if (this.pageAlive && this.editorOpen && this.editorDraft && this.retirementCapture(name, value, preview)) { return; }
    if (!this.pageAlive || !this.editorOpen || !this.editorDraft || this.editorDraft.disposed || this.attachmentWorking || this.draftRetiring || this.draftRetirementUnknown || this.draftRestoreInput) { return; }
    const previous = name === 'title' ? this.title : name === 'description' ? this.description :
      name === 'hypothesis' ? this.hypothesis : name === 'conclusion' ? this.conclusion : this.taskText;
    if (name === 'title') { this.title = value; }
    else if (name === 'description') { this.description = value; }
    else if (name === 'hypothesis') { this.hypothesis = value; }
    else if (name === 'conclusion') { this.conclusion = value; }
    else { this.taskText = value; }
    if (name !== 'todos' && (previous !== value || (preview?.value.length ?? 0) > 0)) { this.dirty = true; }
    this.draftTextChanged(name, value, preview);
  }
  private select(c: CardView): void {
    this.openCardEditor(c);
  }
  private editorIdleForRead(): boolean {
    return !this.editorOpen && !this.dirty && !this.busy && !this.pending && !this.draftWorking &&
      !this.draftRetiring && !this.draftRetirementUnknown && !this.attachmentWorking && !this.pasteWorking &&
      !this.rawFork && !this.rawForkWorking && !this.editorBoundary && this.businessImportsReady();
  }
  private currentEditorCardComplete(card?: CardView): boolean {
    if (!card || !['v2', 'legacy'].includes(card.content_kind ?? '') || !validGeneration(card.revision) || card.revision === '0' ||
      typeof card.source !== 'string' || !/^(?:[0-9a-f]{2})+$/.test(card.source) ||
      [card.id, card.title, card.description, card.hypothesis, card.conclusion, card.category, card.stage, card.deleted_at]
        .some((value: string): boolean => typeof value !== 'string') ||
      typeof card.favorite !== 'boolean' || typeof card.deleted !== 'boolean' || !Array.isArray(card.tasks) || !Array.isArray(card.assets)) { return false; }
    return card.tasks.every((task: TaskView): boolean => typeof task.id === 'string' && task.id.length > 0 &&
      typeof task.text === 'string' && Number.isInteger(task.completion)) &&
      card.assets.every((asset: AssetView): boolean => typeof asset.id === 'string' && asset.id.length > 0 &&
        typeof asset.name === 'string' && typeof asset.kind === 'string' && typeof asset.media_type === 'string' &&
        typeof asset.byte_length === 'string' && typeof asset.sha256 === 'string');
  }
  private workspaceReplyCards(reply: Reply, id: string): CardView[] {
    if (!reply.workspace) { return reply.cards; }
    const card = reply.cards?.[0];
    if (reply.workspace.kind !== 'delta' || !Array.isArray(reply.cards) || reply.cards.length !== 1 || !card || card.id !== id ||
      !this.currentEditorCardComplete(card) ||
      (reply.receipt_revision !== '' && (reply.effect !== 'committed' || !validGeneration(reply.receipt_revision) ||
        this.taskRevisionLess(card.revision, reply.receipt_revision)))) {
      throw new Error('变更后的完整卡片尚未核对。');
    }
    return mergeWorkspaceCard(this.cards, card);
  }
  private setWorkspaceCards(cards: CardView[]): void {
    if (this.detailTaskStage) {
      const before = this.cards.find((card: CardView): boolean => card.id === this.detailTaskCard);
      const after = cards.find((card: CardView): boolean => card.id === this.detailTaskCard);
      if (!before || !after || before.category !== after.category || this.detailTaskStage === after.stage) {
        this.detailTaskStage = '';
      }
    }
    this.cards = cards;
  }
  private editorOpenCurrent(identity: string): boolean {
    return this.pageAlive && this.foreground && this.editorOpenIdentity === identity && this.editorIdleForRead() && !this.businessPending();
  }
  private releaseEditorRead(identity: string): void {
    // A closed detail may already have been reopened for the same card. Only
    // the read that acquired this slot may release it, never a later save.
    if (!identity || this.editorOpenIdentity !== identity) { return; }
    this.editorOpenIdentity = ''; this.businessWorking = false;
  }
  private async openCardEditor(c: CardView, proposal?: CodexProposal): Promise<void> {
    if (!this.builtinWritable) { return; }
    const detail = this.detailId, epoch = this.editorInputEpoch, library = this.libraryScope;
    const detailCurrent = (): boolean => this.detailId === detail && (!detail || (detail === c.id &&
      this.editorInputEpoch === epoch && !this.studioClosing && !this.attachmentPreviewClosing &&
      this.topStudioDialog() === 'detail' && this.detailPluginCard !== detail && !this.selectFieldMenu &&
      this.cards.find((item: CardView): boolean => item.id === detail)?.source === c.source));
    if (!detailCurrent()) { return; }
    if (this.businessWorking || this.businessPending()) { this.message = '请先核对原保存请求，当前编辑器仍保留。'; return; }
    if (!this.editorIdleForRead()) { this.message = '当前输入或文件步骤尚未完成，请先保留并核对。'; return; }
    if (this.editorOpen || this.busy || this.draftWorking || this.draftRetiring || this.draftRetirementUnknown || this.pending.length > 0) { return; }
    if (this.dirty) { this.message = '请先保存当前编辑，输入已保留。'; return; }
    if (this.cards.find((v: CardView) => v.id === c.id)?.source !== c.source || c.deleted) { return; }
    const identity = util.generateRandomUUID(true); this.editorOpenIdentity = identity; this.businessWorking = true;
    const originCurrent = (): boolean => this.libraryScope === library && detailCurrent() &&
      (!detail || this.editorOpenCurrent(identity)) && (!proposal || this.codexVisible());
    let recovered: DraftRecord | undefined = undefined;
    try {
      const read = new Command(); read.id = c.id;
      const reply = await workbench.send(JSON.stringify(read));
      if (!originCurrent()) { return; }
      if (!reply.ok || reply.error !== '' || !Array.isArray(reply.cards)) { throw new Error(reply.error || 'Current card read is incomplete'); }
      const card = reply.cards.find((value: CardView): boolean => value.id === c.id);
      if (proposal && (!card || card.deleted || card.source !== c.source)) { throw new Error('CodexOriginalChanged'); }
      if (!card || card.deleted || !this.currentEditorCardComplete(card)) {
        throw new Error('当前卡片的完整版本与任务来源尚未确认');
      }
      const command = new Command(); command.action = 'draft_list';
      const drafts = await workbench.send(JSON.stringify(command));
      if (!originCurrent()) { return; }
      if (!drafts.ok || drafts.error !== '' || !Array.isArray(drafts.drafts)) { throw new Error(drafts.error || 'Current draft list is incomplete'); }
      if (!this.editorOpenCurrent(identity)) { throw new Error('读取期间编辑归属已变化，未替换任何输入'); }
      recovered = drafts.drafts.find((record: DraftRecord): boolean => record.scope.card_id === card.id && record.active &&
        record.current_active && record.generation === record.current_generation);
      if (proposal && recovered) {
        recovered = undefined;
        throw new Error('CodexOriginalHasDraft');
      }
      if (recovered) { validateRecord(recovered, true); }
      this.setWorkspaceCards(this.workspaceReplyCards(reply, c.id)); this.draftRecords = drafts.drafts;
      if (!recovered) {
        let body = proposal?.body ?? card.description;
        if (proposal?.todos?.length) {
          const checklist = proposal.todos.map((text: string): string => '- [ ] ' + text).join('\n');
          body = body ? body + '\n\n' + checklist : checklist;
        }
        if (proposal) { this.dismissCompactCodex(); }
        this.detailId = ''; this.taskEditId = ''; this.taskText = ''; this.taskRenameText = '';
        this.previewBody = false; this.selected = card.id; this.title = card.title; this.description = card.description;
        this.hypothesis = card.hypothesis; this.conclusion = card.conclusion; this.category = card.category;
        this.dirty = false; this.editorOpen = true; this.message = ''; this.attachDraft(card);
        this.editorTitleFocusOwner = this.editorViewOwner;
        if (body !== card.description) {
          const suggested = new DraftTextValue();
          suggested.text = body;
          this.adoptExternalInput('description', suggested);
        }
      }
    } catch (error) {
      if (!originCurrent()) { return; }
      if (proposal) { throw error as Error; }
      this.message = '重新编辑未打开：' + String(error) + '。现有文字与任务未改变。';
      return;
    }
    finally { this.releaseEditorRead(identity); }
    if (recovered) { this.detailId = ''; this.restoreDraft(recovered); }
  }
  private editorMetadataReady(owner: string): boolean {
    return this.ownsEditorView(owner) && this.editorDraft?.scope.source_kind === 1 && !this.businessWorking &&
      !this.businessPending() && !this.rawFork && !this.rawForkWorking && !this.editorBoundary && !this.pasteWorking &&
      !this.draftWorking && !this.attachmentWorking && !this.draftRetiring && !this.draftRetirementUnknown && !this.draftRestoreInput;
  }
  private cardCategories(): string[] { return ['灵感', '进行中', '实验']; }
  private categoryOptionLabel(category: string): string {
    return this.t(category === '灵感' ? '灵感收件箱' : category === '进行中' ? '小项目' : category === '实验' ? '实验室' : category);
  }
  private categoryOptions(): StyledSelectOption[] {
    return this.cardCategories().map((category: string): StyledSelectOption =>
      ({ value: this.categoryOptionLabel(category), optionKey: category }));
  }
  private newDraftStage(category: string): string {
    return category === '进行中' ? '推进中' : category === '实验' ? '待验证' : '待整理';
  }
  private chooseDraftCategory(owner: string, index: number): void {
    const category = this.cardCategories()[index];
    if (!category || category === this.category || !this.editorMetadataReady(owner) || this.busy || this.pending) { return; }
    this.editorInputEpoch++;
    // The paste button remembers its target across blur. A hidden experiment
    // field keeps its draft and selection, but must no longer receive a paste.
    if (category !== '实验' && (this.lastDraftField === 'hypothesis' || this.lastDraftField === 'conclusion')) {
      this.leaseFocusChanged(owner, this.lastDraftField, false);
      this.lastDraftField = 'description';
    }
    this.category = category;
    this.dirty = true;
    this.editorValues.category = category;
    this.editorValues.stage = this.newDraftStage(category);
    this.editorDraft?.update(copyValues(this.editorValues));
  }
  private newCard(quick?: QuickCaptureRequest, proposal?: CodexProposal, proposedTitle: string = ''): boolean {
    if (!this.builtinWritable) { return false; }
    if (this.businessWorking || this.businessPending()) { this.message = '请先核对原保存请求，当前编辑器仍保留。'; return false; }
    if (this.editorOpen || this.busy || this.draftWorking || this.draftRetiring || this.draftRetirementUnknown || this.pending.length > 0) { return false; }
    if (this.dirty) { this.message = '请先保存当前编辑，输入已保留。'; return false; }
    this.rememberWorkbenchFocus();
    this.taskEditId = ''; this.taskText = proposal?.todos?.join('\n') ?? ''; this.taskRenameText = '';
    this.selected = ''; this.title = quick?.title ?? proposedTitle; this.description = proposal?.body ?? (quick ? '从一个小小的念头开始。' : '');
    this.hypothesis = ''; this.conclusion = '';
    this.category = this.cardCategories().includes(this.section) ? this.section : '灵感'; this.previewBody = false; this.editorOpen = true; this.message = '';
    this.attachDraft();
    const draftId = this.editorDraft!.scope.draft_id;
    if (quick) {
      quick.draftId = draftId;
      this.creationQuery = quick;
    } else {
      this.creationQuery = { library: this.libraryScope, queryEpoch: this.workspaceSelectionEpoch,
        section: this.section, filter: this.filter, search: this.search, draftId };
      this.editorTitleFocusOwner = this.editorViewOwner;
    }
    return true;
  }
  private codexLink(c: CardView): CodexLink {
    return { id: c.id, title: c.title || this.t('还没起名字的想法'), source: c.source };
  }
  private codexCardTitle(id: string): string | undefined {
    const card = this.cards.find((item: CardView): boolean => item.id === id && !item.deleted && !!item.source);
    return card ? card.title || this.t('还没起名字的想法') : undefined;
  }
  private codexCards(query: string): CodexReferenceChoice[] {
    const keyword = query.trim().toLowerCase();
    const untitled = this.t('还没起名字的想法');
    const matches: CodexReferenceChoice[] = [];
    for (const card of this.cards) {
      if (card.deleted || !card.source) { continue; }
      const title = card.title || untitled;
      if (title.toLowerCase().includes(keyword)) { matches.push({ id: card.id, title }); }
    }
    return matches;
  }
  private showCodex(card?: CardView): void {
    // A referenced card can also be opened from the conversation in Settings.
    const fromChat = card && this.settingsOpen && this.codexVisible() && this.foregroundSurfaceAvailable();
    if ((!this.workbenchShortcutAvailable() && !fromChat) || this.busy || this.pending ||
      (card && (this.codexInitial !== null || !this.canChangeCard(card)))) { return; }
    if (card) { this.codexInitial = { nonce: util.generateRandomUUID(true), link: this.codexLink(card) }; }
    const saveFace = !this.codexFace || !this.showAppearance;
    this.codexFace = true;
    this.showAppearance = true;
    if (this.viewportWidth < 1050 && !this.settingsOpen) { this.openSettings('设置', 'appearance-toggle'); }
    else if (this.viewportWidth >= 1050 && this.settingsOpen) { this.returnToCodexRail(); }
    if (saveFace) { this.persistAppearance(); }
  }
  private returnToCodexRail(): void {
    if (this.settingsReturnFocus) { this.settingsReturnFocus.id = 'codex-close'; }
    this.settingsOpen = false;
  }
  private canFlipToCodex(full: boolean): boolean {
    return !!this.codexWorkspace && !this.codexFace && !this.busy && !this.pending && !this.selectFieldMenu &&
      !this.settingsTransitionBusy && this.settingsOpen === full && this.appearancePaneActive(full) &&
      (full || (this.viewportWidth >= 1050 && this.showAppearance)) && this.foregroundSurfaceAvailable();
  }
  private flipToCodex(full: boolean): void {
    if (!this.canFlipToCodex(full)) { return; }
    this.getUIContext().getFocusController().clearFocus();
    this.codexFace = true;
    this.showAppearance = true;
    if (full && this.viewportWidth >= 1050) { this.returnToCodexRail(); }
    this.persistAppearance();
  }
  private pluginPageActive(): boolean {
    return !this.builtinConfiguring && this.settingsOpen && this.appearancePaneActive(true, '插件管理') && !this.settingsTransitionBusy &&
      !this.selectFieldMenu && !this.themeView?.preview && this.foregroundSurfaceAvailable();
  }
  private openPluginIo(): boolean {
    if (!this.pluginPageActive()) { return false; }
    this.openSettings('网络与文件访问', 'settings-link:网络与文件访问');
    return true;
  }
  private canOpenPluginCodex(): boolean {
    return !!this.codexWorkspace && !this.busy && !this.pending && !this.codexFace && this.pluginPageActive();
  }
  private openPluginCodex(): void {
    if (!this.canOpenPluginCodex()) { return; }
    this.getUIContext().getFocusController().clearFocus();
    this.codexFace = true;
    this.showAppearance = true;
    if (this.viewportWidth >= 1050) {
      this.returnToCodexRail();
    } else if (this.settingsRoutes.getAllPathName().length === 1) {
      // The device folded after a direct launch from the desktop rail.
      this.settingsDirectEntry = false;
      this.settingsPage = '设置';
      this.settingsShown = '';
      this.settingsFocus = 'codex-close';
      if (this.settingsReturnFocus) { this.settingsReturnFocus.id = 'appearance-toggle'; }
      this.settingsRoutes.clear(false);
      this.settingsRoutes.pushPath({ name: '设置' }, false);
    } else {
      this.settingsOpeners[this.settingsOpeners.length - 1] = 'codex-close';
      this.popSettings();
    }
    this.persistAppearance();
  }
  private dismissCompactCodex(): void {
    this.codexInitial = null;
    if (this.settingsOpen && this.settingsPage === '设置' && this.codexFace) { this.settingsOpen = false; }
  }
  private closeCodex(): void {
    if (!this.codexVisible() || !this.foregroundSurfaceAvailable()) { return; }
    this.getUIContext().getFocusController().clearFocus();
    this.codexInitial = null;
    this.rememberPaneFocus('workspace-codex');
    this.codexFace = false;
    this.persistAppearance();
  }
  private codexVisible(): boolean {
    if (this.settingsOpen || this.settingsPaneVisible) {
      return this.settingsOpen && this.settingsPaneVisible && this.settingsPage === '设置' && this.codexFace;
    }
    return this.viewportWidth >= 1050 && this.showAppearance && this.codexFace;
  }
  private async readCodexCard(id: string, owner?: CodexWorkspace): Promise<CardView | undefined> {
    if (!owner || this.codexWorkspace !== owner || !this.pageAlive || !this.ready || !this.foreground) { return undefined; }
    const command = new Command(); command.id = id;
    const result = await workbench.send(JSON.stringify(command));
    if (this.codexWorkspace !== owner || !this.pageAlive || !this.foreground) { return undefined; }
    const card = result.ok ? result.cards?.find((value: CardView): boolean => value.id === id) : undefined;
    return this.currentEditorCardComplete(card) && !card?.deleted ? card : undefined;
  }
  private async readCodexAsset(card: CardView, asset: AssetView, offset: number, imageBudget: number,
    owner?: CodexWorkspace): Promise<CodexAttachmentPage> {
    const files = this.attachmentFiles;
    if (!files || !owner || this.codexWorkspace !== owner || !this.pageAlive || !this.foreground) { throw new Error('CodexStopped'); }
    return readCodexAttachment(files, card, asset, offset, imageBudget);
  }
  private async reviewCodexDraft(turn: CodexTurn, proposal: CodexProposal, create: boolean): Promise<void> {
    if (!this.ready || !this.foreground || !this.codexVisible() || !this.editorIdleForRead() ||
      this.businessWorking || this.businessPending()) { throw new Error('CodexDraftUnavailable'); }
    if (create) {
      const title = (turn.references[0]?.title || turn.question).trim().split('\n')[0];
      if (!this.newCard(undefined, proposal, Array.from(title).slice(0, 60).join(''))) { throw new Error('CodexDraftUnavailable'); }
      this.dismissCompactCodex();
      return;
    }
    if (!canReviewCodexOriginal(turn)) { throw new Error('CodexDraftUnavailable'); }
    const reference = turn.references[0];
    const card = this.cards.find((item: CardView): boolean => item.id === reference.id && !item.deleted && item.source === reference.source);
    if (!card) { throw new Error('CodexOriginalChanged'); }
    await this.openCardEditor(card, proposal);
  }
  private command(action: string): Command {
    const c = this.current(); const cmd = new Command();
    cmd.action = action; cmd.id = c?.id ?? this.editorDraft?.scope.card_id ?? util.generateRandomUUID(true);
    cmd.source = (action === 'edit' && this.editorDraft) ? this.draftSource : c?.source ?? '';
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = Date.now().toString(); return cmd;
  }
  private async submit(cmd: Command, raw?: DraftValues, taskCard?: CardView, taskOwner: string = '', taskEpoch: number = -1,
    detailInput?: DetailTaskInput): Promise<void> {
    if (!this.builtinWritable) { this.message = '改动尚未保存。请在“插件与服务”中启用工作台插件，然后重试。'; return; }
    if (this.businessWorking || this.businessPending()) { this.message = '请先核对或完成原保存请求，当前输入仍保留。'; return; }
    if (cmd.action === 'create' || cmd.action === 'edit') { throw new Error('编辑器保存必须使用完整原请求日志'); }
    if (this.attachmentWorking || this.pasteWorking) { this.message = '文件或粘贴操作尚未完成，请稍候。'; return; }
    if (this.busy || this.pending.length > 0 || this.draftWorking || this.fieldValidationWorking || this.draftRetirementUnknown || this.rawFork || this.rawForkWorking || this.editorBoundary) { return; }
    if (this.taskEditId.length > 0 && cmd.action !== 'task_rename') { this.message = '请先保存或取消待办重命名'; return; }
    if (!detailInput && !this.inputReadyFor(cmd.action)) { this.message = '输入规则尚未确认，请完成输入或重新检查；原始草稿仍可保留。'; return; }
    const taskSnapshot: CardView | undefined = taskCard ? JSON.parse(JSON.stringify(taskCard)) as CardView : undefined;
    if ((cmd.action === 'task_toggle' || detailInput) && !taskSnapshot ||
      taskSnapshot && !this.canSubmitTask(cmd, taskSnapshot, taskOwner, taskEpoch, detailInput)) { return; }
    const draft = this.editorDraft, editor = this.attachmentEditorIdentity, inputEpoch = this.editorInputEpoch;
    const selected = this.selected, task = this.taskEditId, rename = copyText(this.taskRenameValue);
    const original = JSON.stringify(cmd), frozen = raw ? copyValues(raw) : (this.editorOpen ? draft?.current : undefined);
    const owned = (): boolean => this.pageAlive && this.foreground && this.editorDraft === draft && this.attachmentEditorIdentity === editor &&
      this.editorInputEpoch === inputEpoch && this.selected === selected && this.taskEditId === task && JSON.stringify(cmd) === original &&
      (!frozen || (!!draft && !draft.disposed && sameValues(frozen, draft.current))) &&
      (!taskSnapshot || this.taskCardCurrent(taskSnapshot, taskOwner, taskEpoch)) &&
      (!detailInput || this.detailTaskInputCurrent(detailInput, cmd));
    this.fieldValidationWorking = true;
    try {
      if (cmd.action === 'create' || cmd.action === 'edit') {
        if (!frozen || frozen.title.text !== cmd.title || frozen.description.text !== cmd.description ||
          frozen.hypothesis.text !== cmd.hypothesis || frozen.conclusion.text !== cmd.conclusion) { throw new Error('保存目标已变化，完整输入已保留。'); }
        if (cmd.action === 'create') {
          if (cmd.todos !== frozen.todos.text || frozen.todos.text.split('\n').length > 100) { throw new Error('待办原文或行数无法确认，完整草稿仍保留。'); }
          await this.fieldPolicy.requireTextValue('todos', frozen.todos, owned);
        } else if (cmd.todos !== '') { throw new Error('已有任务按各自身份保存，普通编辑不替换任务集合。'); }
        for (const name of ['title', 'description', 'hypothesis', 'conclusion']) {
          await this.fieldPolicy.requireTextValue(name, name === 'title' ? frozen.title : name === 'description' ? frozen.description :
            name === 'hypothesis' ? frozen.hypothesis : frozen.conclusion, owned);
        }
      } else if (detailInput) {
        const value = new DraftTextValue(); value.text = detailInput.text;
        await this.fieldPolicy.requireTextValue('todos', value, owned);
      } else if (cmd.action === 'task_add') {
        if (!frozen || frozen.todos.text.trim() !== cmd.text) { throw new Error('待办输入已变化，完整输入已保留。'); }
        await this.fieldPolicy.requireTextValue('todos', frozen.todos, owned);
      } else if (cmd.action === 'task_rename') {
        if (!task || task !== cmd.task_id || rename.text.trim() !== cmd.text) { throw new Error('重命名输入已变化，完整输入已保留。'); }
        await this.fieldPolicy.requireTextValue('todos', rename, owned);
      }
      if (!owned()) { throw new Error('保存目标已变化，完整输入已保留。'); }
      // Raw retention remains independent of business limits and preserves IME.
      if (this.editorOpen && !(await this.flushDraft())) { return; }
      if (!owned()) { throw new Error('保存目标已变化，完整输入已保留。'); }
    } catch (error) { if (this.pageAlive && this.attachmentEditorIdentity === editor && this.editorDraft === draft) { this.message = String(error); } return; }
    finally { this.fieldValidationWorking = false; }
    if (taskSnapshot && !this.canSubmitTask(cmd, taskSnapshot, taskOwner, taskEpoch, detailInput)) { return; }
    if ((cmd.action === 'create' || cmd.action === 'edit') && this.editorDraft?.confirmed) {
      const record = this.editorDraft.confirmed;
      cmd.draft_id = record.scope.draft_id; cmd.generation = record.generation; cmd.draft_operation = record.operation_id;
    }
    this.submittedRaw = frozen;
    this.submittedEditorTask = !!taskSnapshot && !!taskOwner;
    this.submittedTodoRevision = cmd.action === 'task_add' && !detailInput ? (this.inputRevisions.get('todos') ?? 0) : -1;
    this.submittedInputEpoch = inputEpoch; this.submittedEditor = editor; this.submittedDraft = draft;
    this.submittedRename = cmd.action === 'task_rename' ? copyText(rename) : undefined;
    this.submittedRenameEpoch = inputEpoch; this.submittedRenameEditor = editor;
    this.submittedTaskCard = taskSnapshot; this.submittedDetailTaskInput = detailInput;
    if (cmd.action === 'restore' && this.deleteNotice?.id === cmd.id && this.deleteNotice?.source === cmd.source) {
      this.clearDeleteNotice();
    }
    if (this.projectNotice || this.submittedProjectMove) { this.clearProjectMove(); }
    if (cmd.action === 'category' && cmd.category === '进行中' && !this.detailId && !this.searchComposing) {
      const c = this.cards.find((v: CardView): boolean => v.id === cmd.id && v.category === '灵感' && v.source === cmd.source);
      // The same inbox card can also be promoted from its Overview or Favorites menu.
      if (c && !c.deleted && (this.section === '灵感' || this.section === '概览' || (this.section === '收藏' && c.favorite))) {
        this.submittedProjectMove = { operation: cmd.operation, library: this.libraryScope, section: this.section,
          queryEpoch: this.workspaceSelectionEpoch,
          editorEpoch: this.editorInputEpoch, id: c.id, revision: c.revision, title: c.title, expires: 0 };
      }
    }
    this.pending = JSON.stringify(cmd); await this.retry();
  }
  private async retry(): Promise<void> {
    if (this.busy || this.pending.length === 0) { return; }
    const original = this.pending; const cmd = JSON.parse(original) as Command;
    const owner = this.editorViewOwner, selected = this.selected, detail = this.detailId, open = this.editorOpen;
    const replyDraft = this.editorDraft, replyIdentity = this.attachmentEditorIdentity, replyEpoch = this.editorInputEpoch;
    const taskCard = this.submittedTaskCard;
    const boundTask = cmd.action === 'task_toggle' || !!taskCard;
    const editorTask = open && !!taskCard;
    if (taskCard && (editorTask !== this.submittedEditorTask || editorTask && replyDraft !== this.submittedDraft)) { return; }
    const taskDraft = editorTask && replyDraft && !replyDraft.writesPaused ? replyDraft : undefined;
    const capturedInput = editorTask && (cmd.action === 'task_add' || cmd.action === 'task_rename');
    const detailInput = this.submittedDetailTaskInput;
    const acceptsTaskReply = (): boolean => !boundTask || this.taskReplyCurrent(original, cmd.id, owner, selected, detail,
      open, replyDraft, replyIdentity, capturedInput ? undefined : replyEpoch);
    if (!acceptsTaskReply()) { return; }
    let closeDeletedDetail = false;
    this.busy = true;
    try {
      if (taskDraft) {
        taskDraft.pauseWrites();
        if (taskDraft.saving) { await taskDraft.settleIssued(); }
        if (!acceptsTaskReply()) { return; }
      }
      const result = await workbench.send(original);
      if (!acceptsTaskReply()) { return; }
      if (!result.ok) {
        if (result.effect === 'not_committed' && (!boundTask || this.taskNoCommit(result))) {
          this.submittedProjectMove = undefined;
          this.pending = ''; this.submittedRaw = undefined; this.submittedRename = undefined; this.submittedTaskCard = undefined;
          this.submittedDetailTaskInput = undefined; this.message = `未提交：${result.error}。请修正后再保存，输入已保留。`;
        } else { this.message = `保存未确认：${result.error}。原请求与当前输入均已保留。`; }
        return;
      }
      if (boundTask && !this.taskReceipt(cmd, result)) { throw new Error('原任务操作回执未确认。'); }
      if (editorTask && this.draftCaptureIncomplete) {
        // Keep the accepted operation available for exact replay until the
        // editor can publish all fields with the task's successor source.
        this.message = '输入法预编辑位置无法确认，请完成输入后保留草稿。'; return;
      }
      const deletion = confirmedCardDeletion(cmd, result);
      this.setWorkspaceCards(this.workspaceReplyCards(result, cmd.id)); this.pending = '';
      this.submittedTaskCard = undefined; this.submittedDetailTaskInput = undefined;
      if (detailInput) { this.finishDetailTaskInput(detailInput); }
      if (!open && (cmd.action === 'stage' || cmd.action === 'task_complete_all') && this.detailTaskCard === cmd.id) { this.detailTaskStage = ''; }
      const unchangedRaw = !this.draftCaptureIncomplete &&
        this.submittedInputEpoch === this.editorInputEpoch && this.submittedEditor === this.attachmentEditorIdentity && this.submittedDraft === this.editorDraft &&
        (!this.submittedRaw || !this.editorDraft || sameValues(this.editorDraft.current, this.submittedRaw));
      if ((cmd.action === 'create' || cmd.action === 'edit') &&
          this.submittedEditor === this.attachmentEditorIdentity && this.submittedDraft === this.editorDraft) {
        this.selected = cmd.id;
        const values = this.editorDraft?.current ?? this.editorValues;
        this.dirty = values.title.text !== cmd.title || values.description.text !== cmd.description ||
          values.hypothesis.text !== cmd.hypothesis || values.conclusion.text !== cmd.conclusion ||
          (cmd.action === 'create' && values.todos.text !== cmd.todos);
      }
      const todoRaw = this.editorDraft?.current.todos ?? this.editorValues.todos;
      const submittedTodo = this.submittedRaw?.todos;
      // Body edits during task_add are independent. Consume only the exact
      // task field, including its selection and revision (even for A→B→A).
      if (editorTask && cmd.action === 'task_add' && submittedTodo && this.taskText === submittedTodo.text &&
        this.submittedEditor === owner && samePasteTarget(todoRaw, submittedTodo) &&
        this.directInputCurrent(this.submittedEditor, 'todos', this.submittedTodoRevision, submittedTodo)) {
        this.taskText = ''; this.draftTextChanged('todos', '');
        if (this.editorFieldFocused(owner, 'todos')) { this.leaseFocusChanged(owner, 'todos', false); }
        if (this.lastDraftField === 'todos') { this.lastDraftField = 'description'; }
      }
      if (cmd.action === 'task_rename' && this.selected === cmd.id && this.taskEditId === cmd.task_id &&
        this.taskRenameText.trim() === cmd.text && this.submittedRename &&
        this.submittedRenameEditor === this.attachmentEditorIdentity && this.submittedRenameEpoch === this.editorInputEpoch &&
        this.taskRenameValue.composing_start === -1 && this.taskRenameValue.composing_end === -1 &&
        samePasteTarget(this.submittedRename, this.taskRenameValue)) { this.finishEditorTaskRename(); }
      this.message = '';
      const completionValues = this.editorDraft?.current;
      // Ordinary body/favorite/stage commands do not consume pending todo text.
      // Keep its raw journal until an explicit task submission or handoff.
      const consumedInput = unchangedRaw && (cmd.action === 'create' ? !!completionValues && completionValues.todos.text === cmd.todos :
        (completionValues?.todos.text.length ?? 0) === 0);
      if (editorTask) {
        if (taskDraft && taskCard && !this.draftCaptureIncomplete) {
          taskDraft.resumeWrites();
          await this.continueTaskDraft(taskDraft, owner, taskCard, cmd, result.receipt_revision);
        }
      } else if ((cmd.action === 'create' || cmd.action === 'edit') && !this.dirty && consumedInput) {
        // A business receipt does not certify later raw input. Retire only the
        // exact latest confirmed draft; otherwise keep the independent draft.
        if (completionValues && await this.closeSavedEditor(completionValues, this.submittedInputEpoch)) { this.editorOpen = false; }
      } else if (this.editorOpen && !this.dirty && consumedInput && this.taskEditId.length === 0) {
        // Preserve the original source bytes. A business-source continuation
        // is a separate contract, never a string-only attachDraft rebase.
        if (this.submittedDraft === this.editorDraft && this.submittedEditor === this.attachmentEditorIdentity) { await this.beginRawFork(); }
      } else if ((cmd.action === 'create' || cmd.action === 'edit') && this.editorOpen && !this.draftCaptureIncomplete &&
        this.submittedDraft === this.editorDraft && this.submittedEditor === this.attachmentEditorIdentity) {
        await this.beginRawFork();
      }
      const draft = this.editorOpen ? this.editorDraft : undefined;
      if (draft) {
        const record = this.cards.find((c: CardView) => c.id === draft.scope.card_id);
        this.draftConflict = this.draftRetiredIdentity === draft.scope.draft_id ||
          (draft.scope.source_kind === 0 ? record?.revision !== draft.scope.source_revision : !!record);
        if (this.draftConflict) { this.message = this.draftRetiredIdentity === draft.scope.draft_id ? this.draftStatus :
          '卡片已保存，较新的草稿输入仍保留。原卡片已变化，请核对后处理。'; }
      }
      this.submittedRaw = undefined; this.submittedRename = undefined;
      if (deletion && this.pageAlive) {
        this.showDeleteNotice(deletion);
        closeDeletedDetail = detail === deletion.id && this.detailId === detail;
      }
      if (this.submittedProjectMove) { this.confirmProjectMove(cmd, result); }
    } catch (_) {
      if (acceptsTaskReply()) {
        this.message = '回复未确认。请用原请求核对，不会创建新的操作。';
      }
    }
    finally {
      if (taskDraft && !taskDraft.disposed && taskDraft.writesPaused) { taskDraft.resumeWrites(); }
      this.busy = false;
      if (closeDeletedDetail && this.pageAlive && this.detailId === detail) { this.closeDetail(); }
    }
  }
  private async prepareDraftImages(record: DraftRecord, current: () => boolean): Promise<DraftTextValue | undefined> {
    const body = record.values.description;
    const command = new Command(); command.action = 'markdown_image_spans'; command.text = body.text;
    const reply = await workbench.send(JSON.stringify(command));
    if (!current() || !reply.ok || reply.effect !== 'not_committed' || !reply.markdown_image_spans) {
      throw new Error('DraftImageSnapshot');
    }
    const next = rebindDraftImages(body, record.assets, reply.markdown_image_spans);
    if (next.text === body.text) { return undefined; }
    await this.fieldPolicy.requireTextValue('description', next, current);
    return next;
  }
  private async save(): Promise<void> {
    if (!this.builtinWritable) { this.message = '改动尚未保存。请在“插件与服务”中启用工作台插件，然后重试。'; return; }
    if (this.attachmentWorking || this.pasteWorking || !this.businessImportsReady()) { this.message = '请先确认文件或粘贴操作，完整输入仍保留。'; return; }
    if (!this.ready || this.busy || this.businessWorking || this.businessPending() || this.pending || this.rawFork ||
      this.rawForkWorking || this.editorBoundary || this.draftWorking || this.fieldValidationWorking || this.draftConflict ||
      this.draftCaptureIncomplete || this.draftRetirementUnknown || !this.ownsEditorView(this.editorViewOwner)) { return; }
    if (this.taskEditId.length > 0) { this.message = '请先保存或取消待办重命名'; return; }
    if (this.title.trim().length === 0) { this.showRequiredEditorTitle(); return; }
    const draft = this.editorDraft;
    if (!draft || draft.unknown || draft.conflicted || draft.disposed || draft.writesPaused) { return; }
    const owner = this.editorViewOwner, identity = this.attachmentEditorIdentity;
    let epoch = this.editorInputEpoch, values = draft.current;
    const mode = this.ownedTodosBaseline ? 'continued_todos' : draft.scope.source_kind === 1 ? 'create' : this.editorBusinessMode;
    if (mode !== 'create' && mode !== 'continued_todos' && mode !== 'current_v2' && mode !== 'edit') {
      this.message = '当前完整版本来源尚未确认，请保留草稿并重新读取卡片。'; return;
    }
    const quick = mode === 'create' && this.captureRequest?.draftId === draft.scope.draft_id ? this.captureRequest : undefined;
    if (!this.inputReadyFor(mode === 'create' ? 'create' : 'edit', !!quick && this.quickCapturePhase === 'saving')) {
      this.message = '请先完成文字输入或规则检查，草稿仍保留。'; return;
    }
    if ((mode === 'edit' || mode === 'current_v2') && values.todos.text.length > 0) { this.message = this.recoveredTaskHint(); return; }
    this.businessWorking = true; this.fieldValidationWorking = true;
    let binding: BusinessEditorBinding | undefined = undefined;
    try {
      // An unchanged source0 editor still needs an actual publication. Opening
      // alone is read-only; this is the user's explicit Save action.
      let publication = await draft.ensureConfirmed();
      const current = (): boolean => this.ownsEditorView(owner) && this.editorDraft === draft &&
        identity === this.attachmentEditorIdentity && epoch === this.editorInputEpoch && !this.draftCaptureIncomplete &&
        sameValues(values, draft.current) && sameValues(publication.values, values) && this.businessImportsReady();
      if (!current()) { throw new Error('保存前输入已变化，完整草稿仍保留。'); }
      // Published cards keep IDs and display names only. Rebind confirmed
      // Windows image aliases in the journal before freezing the save intent.
      if (/attachment:/i.test(values.description.text) &&
        values.assets.some((item: AssetSelection): boolean => item.aliases.length > 0)) {
        let rebound: DraftTextValue | undefined;
        try { rebound = await this.prepareDraftImages(publication, current); }
        catch (error) {
          if (current()) {
            this.message = (error as Error).message === 'DraftImageAmbiguous' ?
              '多张图片使用了相同的旧引用，请重新插入对应图片。' : '无法核对正文中的图片引用，请检查后再保存。';
          }
          return;
        }
        if (!current() || !sameValues(this.editorValues, values)) { throw new Error('保存前输入已变化，完整草稿仍保留。'); }
        if (rebound) {
          this.adoptExternalInput('description', rebound);
          this.draftSelectionPending.add('description'); this.updateMarkdown();
          epoch = this.editorInputEpoch; values = draft.current;
          publication = await draft.ensureConfirmed();
          if (!current() || !samePasteTarget(values.description, rebound)) {
            throw new Error('保存前输入已变化，完整草稿仍保留。');
          }
        }
      }
      if ((mode === 'create' || mode === 'continued_todos') && values.todos.text.split('\n').length > 100) {
        throw new Error('待办超过 100 行，完整草稿已保留，请调整后再保存');
      }
      draft.pauseWrites();
      binding = new BusinessEditorBinding(draft, identity, owner, epoch, values, publication);
      const business = new EditorBusinessFields(); business.action = mode === 'create' ? 'create' : 'edit';
      business.id = draft.scope.card_id; business.operation = util.generateRandomUUID(true); business.source = draft.scope.source;
      business.title = values.title.text; business.description = values.description.text; business.hypothesis = values.hypothesis.text;
      business.conclusion = values.conclusion.text; business.todos = values.todos.text; business.category = values.category; business.stage = values.stage;
      if (mode === 'create') {
        if (values.initial_favorite !== undefined) { business.favorite = values.initial_favorite; }
        business.color = defaultCardColor;
        // Freeze once with this request. A retry or recovery sends its saved bytes.
        business.created_at_unix_ms = Date.now().toString();
      }
      const hooks = this.businessHooks(binding), prepareOperation = util.generateRandomUUID(true);
      const session = mode === 'continued_todos' && this.ownedTodosBaseline ?
        await this.ownedTodosBaseline.continueTodos(business, publication, prepareOperation, hooks) :
        await EditorBusinessSessionCoordinator.prepare(mode, business, publication, prepareOperation, hooks);
      this.businessSession = session; this.businessBinding = binding; this.businessRecoveryIdentity = '';
      this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined;
      await session.prepareIntent();
      await session.issueIntent();
      await session.loadTransport();
      await session.save();
      await this.finishBusinessInput(session, binding);
    } catch (error) {
      const session = this.businessSession;
      // A known rejected first prepare has no durable intent to reconcile.
      // Release only this proposal, keeping the complete draft and all Unknown
      // requests intact so another explicit Save can try again.
      if (binding && this.businessBinding === binding && session?.phase === 'unprepared' &&
        !session.pendingNative && !session.pendingRead && !session.committed && !session.businessUnknown) {
        this.businessSession = undefined; this.businessBinding = undefined;
      }
      this.message = '保存尚未完成：' + String(error) + '。完整输入及已派发的原请求仍保留。';
    } finally {
      if (!this.businessHandoff && !draft.disposed && draft.writesPaused) { draft.resumeWrites(); }
      this.businessWorking = false; this.fieldValidationWorking = false; this.businessChanged();
      try { await this.loadBusinessIntents(); } catch (_) { /* Existing request remains available for explicit reconciliation. */ }
    }
  }
  private businessPending(): boolean { return !!this.businessSession && this.businessSession.phase !== 'closed'; }
  private businessImportsReady(): boolean {
    const selected = new Set((this.editorDraft?.current.assets ?? []).map((asset: AssetSelection): string => asset.asset_id));
    return !this.attachmentPending && this.pendingSpools.length === 0 && !this.attachmentWorking && !this.pasteWorking &&
      !this.importRecords.some((record: ImportRecord): boolean => record.phase === 'pending' || record.phase === 'unknown' ||
        record.phase === 'ready' && !selected.has(record.asset_id));
  }
  private businessCurrent(binding: BusinessEditorBinding): boolean {
    return this.pageAlive && this.foreground && this.editorOpen && this.editorDraft === binding.liveDraft &&
      !binding.liveDraft.disposed && binding.identity === this.attachmentEditorIdentity && binding.owner === this.editorViewOwner;
  }
  private businessParentMatches(binding: BusinessEditorBinding): boolean {
    if (!binding.parent) { return false; }
    const scope = binding.parent.scope, original = binding.publication.scope;
    return scope.card_id === original.card_id && scope.draft_id === original.draft_id &&
      scope.source_kind === original.source_kind && scope.source_revision === original.source_revision && scope.source === original.source;
  }
  private businessUnchanged(binding: BusinessEditorBinding): boolean {
    return !!binding.parent && this.businessCurrent(binding) && this.businessParentMatches(binding) && !this.draftCaptureIncomplete &&
      this.editorInputEpoch === binding.epoch && binding.liveDraft === binding.parent && sameValues(binding.values, binding.parent.current);
  }
  private businessExact(binding: BusinessEditorBinding): boolean {
    return this.businessUnchanged(binding) && this.ownsEditorView(binding.owner);
  }
  private businessHooks(binding?: BusinessEditorBinding, recovery: string = ''): EditorBusinessSessionHooks {
    const parent = binding?.parent;
    return { fields: this.fieldPolicy, changed: (): void => this.businessChanged(),
      isCurrent: (): boolean => binding ? this.businessCurrent(binding) : this.pageAlive && this.businessRecoveryIdentity === recovery,
      isExact: (): boolean => !!binding && this.businessExact(binding),
      parentReady: (): boolean => !!binding && !!parent && this.businessParentMatches(binding) && parent.writesPaused && !parent.disposed &&
        !parent.saving && !parent.unknown && !parent.conflicted &&
        parent.confirmed?.generation === binding.publication.generation &&
        parent.confirmed?.request_sha256 === binding.publication.request_sha256 && sameValues(parent.current, binding.publication.values),
      send: (wire: string): Promise<EditorBusinessSessionReply> => {
        // Admission is synchronous into the one existing Workbench tail. Only
        // afterwards may parent debounce writes enqueue a newer raw generation.
        const queued = workbench.send(wire) as Promise<EditorBusinessSessionReply>;
        if ((JSON.parse(wire) as Command).action === 'editor_save' && parent &&
          !parent.disposed && parent.writesPaused) { parent.resumeWrites(); }
        return queued;
      } };
  }
  private businessChanged(): void {
    const session = this.businessSession;
    if (!session) { this.businessStatus = ''; return; }
    if (session.view?.close_disposition === 'handoff_cancelled') { this.businessStatus = this.t('交接已取消'); return; }
    if (session.view?.close_disposition === 'abandoned_issued') { this.businessStatus = this.t('旧编辑已放弃'); return; }
    if (session.view?.close_disposition === 'acknowledged_saved') { this.businessStatus = this.t('保存已确认'); return; }
    this.businessStatus = this.businessHandoff?.unknown ? '卡片已保存，草稿接续或关闭尚未确认；请核对原步骤，完整输入仍保留。' :
      session.qualified ? '卡片已确认保存；草稿关闭或后续输入接续以各自回执为准。' :
      session.committed ? '已收到保存事实，完整结果尚待核对；当前输入仍保留。' :
      session.unknown ? '原保存请求尚未确认，可核对或继续同一请求；较新的输入仍保留。' :
      session.phase === 'prepared' ? '原请求已保留，尚未签发保存；可继续或取消此请求。' :
      session.phase === 'closed' ? '原请求已完成关闭。' : '原请求已保留，保存尚未完成。';
  }
  private async loadBusinessIntents(more: boolean = false): Promise<void> {
    if (!this.ready || more && !this.businessNext) { return; }
    try {
      const page = await EditorBusinessSessionCoordinator.discover(more ? this.businessNext : '', 16, '', this.businessHooks());
      const retained = more ? this.businessIntents : [];
      this.businessIntents = retained.concat(page.intents); this.businessNext = page.nextAfter; this.businessListError = '';
    } catch (error) { this.businessListError = '保存请求列表未读完：' + String(error); }
  }
  private async restoreBusinessIntent(view: EditorIntentView): Promise<void> {
    if (this.businessWorking || this.busy || this.pending || this.businessPending()) { return; }
    this.businessWorking = true; const recovery = view.proof.intent_id;
    this.businessRecoveryIdentity = recovery;
    try {
      const binding = this.editorDraft && this.ownsEditorView(this.editorViewOwner) &&
        this.editorDraft.scope.card_id === view.card_id && this.editorDraft.confirmed ?
        new BusinessEditorBinding(this.editorDraft, this.attachmentEditorIdentity, this.editorViewOwner,
          this.editorInputEpoch, this.editorDraft.current, this.editorDraft.confirmed) : undefined;
      const session = await EditorBusinessSessionCoordinator.restore(view.proof, this.businessHooks(binding, recovery));
      if (this.businessRecoveryIdentity !== recovery || !this.pageAlive) { return; }
      this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined;
      if (binding) { binding.publication = session.publication; binding.values = copyValues(session.publication.values); }
      this.businessBinding = binding && this.businessParentMatches(binding) ? binding : undefined; this.businessSession = session;
      this.message = '已读取原请求。请明确选择核对或继续保存，读取本身不会提交。';
      if (this.editorOpen) { this.draftsOpen = false; }
    } catch (error) { this.message = '原请求未读完整：' + String(error) + '。可从列表重新读取，未派发保存。'; }
    finally { this.businessWorking = false; this.businessChanged(); }
  }
  private async reconcileBusiness(action: string): Promise<void> {
    let session = this.businessSession; const binding = this.businessBinding;
    if (!session || this.businessWorking || session.saving || this.busy || this.pending || this.attachmentWorking || this.pasteWorking) { return; }
    this.businessWorking = true;
    try {
      if (action === 'native') {
        if (session.pendingNative === 'prepare') { await session.retryPrepare(); }
        else if (session.pendingNative === 'issue') { await session.retryIssue(); }
        else if (session.pendingNative === 'cancel') { await session.retryCancel(); }
        else if (session.pendingRead) { await session.retryRead(); }
        else if (!session.transportReady && session.phase === 'issued') { await session.loadTransport(); }
      } else if (action === 'cancel') {
        await session.cancelPrepared(util.generateRandomUUID(true));
      } else if (action === 'issue') {
        if (!binding?.parent) { throw new Error('请先恢复此请求所属的完整父草稿，才能签发原请求。'); }
        binding.parent.pauseWrites(); await session.issueIntent(); await session.loadTransport();
      } else if (action === 'inspect') {
        if (!session.transportReady && session.phase === 'issued') { await session.loadTransport(); }
        if (session.inspectionUnknown) { await session.retryInspect(); } else { await session.inspect(); }
        await this.finishBusinessInput(session, binding);
      } else if (action === 'save') {
        const proof = session.proof;
        if (session.committed) { throw new Error('已收到提交事实，请核对完整结果或完成草稿接续，不重建保存会话。'); }
        if (!proof || session.phase !== 'issued' || session.pendingNative || session.pendingRead) { throw new Error('请先核对原请求签发与完整传输。'); }
        // Explicitly restore immutable native authority, including issued S1
        // before its first send when newer S2 has already arrived. No current
        // card/raw reconstruction and no new business operation is permitted.
        if (!session.businessUnknown) {
          session = await EditorBusinessSessionCoordinator.restore(proof, this.businessHooks(binding, this.businessRecoveryIdentity));
          this.businessSession = session;
        }
        await session.retrySave(); await this.finishBusinessInput(session, binding);
      }
    } catch (error) { this.message = '原请求尚未完成：' + String(error) + '。当前输入仍保留。'; }
    finally {
      if (!this.businessHandoff && binding?.parent && !binding.parent.disposed && binding.parent.writesPaused) { binding.parent.resumeWrites(); }
      this.businessWorking = false; this.businessChanged(); await this.loadBusinessIntents();
    }
  }
  private async resumeBusinessEditor(): Promise<void> {
    const session = this.businessSession, proof = session?.proof;
    if (!session || !proof || this.businessWorking || this.editorOpen || this.busy || this.pending) { return; }
    const record = this.draftRecords.find((value: DraftRecord): boolean =>
      value.scope.draft_id === session.publication.scope.draft_id && value.active && value.current_active &&
      value.current_generation === value.generation);
    if (!record && session.phase !== 'prepared' && session.phase !== 'issued') { await this.recoverCurrentBusinessChild(); return; }
    if (!record) { this.message = '原草稿当前归属未找到，请先核对保存或接续结果。没有从卡片重建输入。'; return; }
    this.businessWorking = true;
    try {
      this.openDraftRecord(record);
      const draft = this.editorDraft;
      if (!draft) { return; }
      const binding = new BusinessEditorBinding(draft, this.attachmentEditorIdentity, this.editorViewOwner,
        this.editorInputEpoch, session.publication.values, session.publication);
      if (this.editorDraft !== draft || this.attachmentEditorIdentity !== binding.identity) { return; }
      const sessionHooks = this.businessHooks(binding);
      const ownerHooks: EditorBusinessSessionOwnerHooks = { changed: sessionHooks.changed, isCurrent: sessionHooks.isCurrent,
        isExact: sessionHooks.isExact, parentReady: sessionHooks.parentReady };
      session.rebindOwner(ownerHooks);
      this.businessBinding = binding;
      this.message = '已恢复当前完整草稿，原保存请求仍独立保留。请选择核对或继续原请求。';
    } catch (error) { this.message = '原保存请求恢复未完成：' + String(error) + '。草稿和原请求仍保留。'; }
    finally { this.businessWorking = false; this.businessChanged(); }
  }
  private businessRecoveryCurrent(identity: string): boolean {
    if (!this.pageAlive || !this.foreground || this.businessRecoveryIdentity !== identity) { return false; }
    return this.editorOpen ? !!this.businessBinding && this.businessCurrent(this.businessBinding) : this.editorIdleForRead();
  }
  private businessOwnsTodos(session: EditorBusinessSessionCoordinator): boolean {
    if (!session.qualified) { return false; }
    const original = JSON.parse(session.originalRequest) as EditorBusinessSubmission;
    return original.mode === 'create' || original.mode === 'continued_todos';
  }
  private businessRecoveryHooks(identity: string): EditorBusinessHandoffHooks {
    return { send: (wire: string): Promise<EditorBusinessHandoffReply> => workbench.send(wire) as Promise<EditorBusinessHandoffReply>,
      sendDraft: async (wire: string): Promise<DraftRecord> => {
        const reply = await workbench.send(wire);
        if (!reply.ok) { throw new DraftSaveFailure(reply.effect === 'not_committed', reply.error); }
        if (reply.drafts.length !== 1) { throw new Error('恢复子草稿的完整回执缺失'); } return reply.drafts[0];
      }, changed: (): void => { this.draftChanged(); this.businessChanged(); }, operation: (): string => util.generateRandomUUID(true),
      isCurrent: (): boolean => this.businessRecoveryCurrent(identity), isExact: (): boolean => false,
      importsReady: (): boolean => this.businessImportsReady(),
      childCurrent: (child: EditorDraftCoordinator): boolean => !!this.businessBinding &&
        this.businessRecoveryCurrent(identity) && this.businessBinding.liveDraft === child && this.editorDraft === child &&
        !this.draftCaptureIncomplete && this.ownsEditorView(this.editorViewOwner) };
  }
  private async recoverLinkedBusinessDraft(record: DraftRecord): Promise<void> {
    if (!record.business_link || this.businessWorking || this.businessPending() || !this.editorIdleForRead()) { return; }
    this.businessWorking = true; const identity = util.generateRandomUUID(true); this.businessRecoveryIdentity = identity;
    this.businessRecovery?.dispose(); this.businessRecovery = undefined; this.businessRecoverySession = undefined;
    try {
      const source = record.business_link.intent, proof = new EditorIntentProof();
      proof.intent_id = source.intent_id; proof.prepare_operation = source.prepare_operation; proof.generation = source.generation;
      proof.prepared_record_sha256 = source.prepared_record_sha256; proof.request_sha256 = source.request_sha256;
      const session = await EditorBusinessSessionCoordinator.restore(proof, this.businessHooks(undefined, identity));
      if (!this.businessRecoveryCurrent(identity)) { throw new Error('恢复归属已变化，未安装草稿'); }
      this.businessSession = session; this.businessBinding = undefined;
      await session.inspect();
      await this.prepareCurrentBusinessRecovery(session, identity, record.scope.draft_id);
    } catch (error) { this.message = '接续草稿恢复尚未完成：' + String(error) + '。原请求与完整草稿均保留。'; }
    finally { this.businessWorking = false; this.businessChanged(); }
  }
  private async recoverCurrentBusinessChild(): Promise<void> {
    const session = this.businessSession;
    if (!session || this.businessWorking || session.saving || !this.editorIdleForRead()) { return; }
    this.businessWorking = true;
    const identity = this.businessRecovery ? this.businessRecoveryIdentity : util.generateRandomUUID(true);
    this.businessRecoveryIdentity = identity;
    try {
      const owner: EditorBusinessSessionOwnerHooks = { changed: (): void => this.businessChanged(),
        isCurrent: (): boolean => this.businessRecoveryCurrent(identity), isExact: (): boolean => false, parentReady: (): boolean => false };
      session.rebindOwner(owner);
      if (!session.qualified) { if (session.inspectionUnknown) { await session.retryInspect(); } else { await session.inspect(); } }
      await this.prepareCurrentBusinessRecovery(session, identity);
    } catch (error) { this.message = '当前接续草稿尚未恢复：' + String(error) + '。已知保存事实和原步骤均保留。'; }
    finally { this.businessWorking = false; this.businessChanged(); }
  }
  private async prepareCurrentBusinessRecovery(session: EditorBusinessSessionCoordinator, identity: string, expectedDraft: string = ''): Promise<void> {
    const read = new Command(); read.id = session.publication.scope.card_id;
    const reply = await workbench.send(JSON.stringify(read));
    if (!reply.ok || reply.error !== '' || !Array.isArray(reply.cards)) { throw new Error(reply.error || '当前卡片完整读取未完成'); }
    if (!this.businessRecoveryCurrent(identity) || this.editorOpen) { throw new Error('当前恢复输入边界已变化'); }
    this.setWorkspaceCards(this.workspaceReplyCards(reply, read.id));
    if (!this.businessRecovery) {
      this.businessRecovery = new EditorBusinessRecoveryCoordinator(session, this.businessRecoveryHooks(identity),
        (): boolean => this.businessRecoveryCurrent(identity));
      this.businessRecoverySession = session;
    }
    if (this.businessRecoverySession !== session) { throw new Error('恢复准备属于另一份原请求，未替换已知事实'); }
    const recovery = this.businessRecovery;
    const value = recovery.ready ?? (recovery.pendingRead ? await recovery.retry() : await recovery.load());
    if (expectedDraft && value.record.scope.draft_id !== expectedDraft) { throw new Error('原草稿列表身份与固定接续计划不同'); }
    this.installRecoveredBusinessChild(session, recovery, value, identity);
  }
  private installRecoveredBusinessChild(session: EditorBusinessSessionCoordinator, recovery: EditorBusinessRecoveryCoordinator,
    value: EditorBusinessRecoveryReady, identity: string): void {
    const ready = recovery.ready;
    if (!this.businessRecoveryCurrent(identity) || this.editorOpen || this.businessRecovery !== recovery ||
      this.businessSession !== session || this.businessRecoverySession !== session || session.saving || !session.qualified ||
      !ready || ready.writer !== value.writer || ready.handoff !== value.handoff || value.handoff.saving ||
      JSON.stringify(copyRecord(ready.record)) !== JSON.stringify(copyRecord(value.record)) ||
      JSON.stringify(ready.parentReference) !== JSON.stringify(value.parentReference) ||
      value.writer.disposed || !value.writer.writesPaused || !sameValues(value.writer.current, value.record.values)) {
      throw new Error('安装前当前子草稿或界面归属已变化');
    }
    const record = value.record, card = this.cards.find((current: CardView): boolean => current.id === record.scope.card_id);
    validateRecord(record, true);
    if (card && !this.currentEditorCardComplete(card)) { throw new Error('当前卡片返回不完整，原完整草稿保留'); }
    const ownsTodos = this.businessOwnsTodos(session);
    const draft = recovery.claimWriter();
    if (draft !== value.writer) { throw new Error('恢复 writer 身份已变化，未安装另一份草稿'); }
    this.detailId = ''; this.selected = record.scope.card_id;
    this.title = record.values.title.text; this.description = record.values.description.text;
    this.hypothesis = record.values.hypothesis.text; this.conclusion = record.values.conclusion.text;
    this.category = record.values.category; this.taskText = record.values.todos.text;
    this.taskEditId = ''; this.taskRenameText = ''; this.previewBody = false; this.editorOpen = true;
    this.draftsOpen = false; this.draftReview = undefined;
    this.dirty = false; this.attachDraft(card, record, false, value.writer);
    const binding = new BusinessEditorBinding(undefined, this.attachmentEditorIdentity, this.editorViewOwner,
      this.editorInputEpoch, session.publication.values, session.publication, value.writer);
    this.businessBinding = binding; this.businessSession = session;
    const hooks = this.businessHooks(binding), owner: EditorBusinessSessionOwnerHooks = { changed: hooks.changed,
      isCurrent: hooks.isCurrent, isExact: hooks.isExact, parentReady: hooks.parentReady };
    session.rebindOwner(owner);
    this.ownedTodosBaseline = ownsTodos ? session : undefined;
    this.businessHandoff = value.handoff.closed ? undefined : value.handoff;
    this.businessCloseExact = false; this.businessHandoffCloseOperation = '';
    value.writer.resumeWrites(); this.bindInputRules(); this.draftChanged(); this.refreshFieldCounts();
    setTimeout(() => { if (this.editorDraft === draft) { this.draftRestoreInput = false; } }, 16);
    this.message = this.draftConflict ? '当前完整草稿已恢复，卡片来源另有变化；输入保留，请查看详情核对。' :
      this.businessHandoff ? '已恢复当前完整接续草稿。原退役或关闭步骤需明确核对，读取未提交卡片。' : '已恢复当前完整草稿，可继续编辑；原已关闭保存请求保持只读。';
  }
  private businessHandoffHooks(binding: BusinessEditorBinding, raw: DraftValues, epoch: number,
    closing: boolean = false): EditorBusinessHandoffHooks {
    const parent = binding.parent;
    return { send: (wire: string): Promise<EditorBusinessHandoffReply> => workbench.send(wire) as Promise<EditorBusinessHandoffReply>,
      sendDraft: async (wire: string): Promise<DraftRecord> => {
        const reply = await workbench.send(wire);
        if (!reply.ok) { throw new DraftSaveFailure(reply.effect === 'not_committed', reply.error); }
        if (reply.drafts.length !== 1) { throw new Error('接续草稿回执缺失'); } return reply.drafts[0];
      }, changed: (): void => { this.draftChanged(); this.businessChanged(); }, operation: (): string => util.generateRandomUUID(true),
      isCurrent: (): boolean => this.businessCurrent(binding),
      isExact: (): boolean => !!parent && this.businessCurrent(binding) && !this.draftCaptureIncomplete && this.editorInputEpoch === epoch &&
        binding.liveDraft === parent && sameValues(raw, parent.current) &&
        (closing ? this.businessUnchanged(binding) : this.ownsEditorView(binding.owner)),
      importsReady: (): boolean => this.businessImportsReady(),
      childCurrent: (child: EditorDraftCoordinator): boolean => this.businessCurrent(binding) && this.editorDraft === child &&
        binding.liveDraft === child && !this.draftCaptureIncomplete && this.ownsEditorView(binding.owner) };
  }
  private async finishBusinessInput(session: EditorBusinessSessionCoordinator, binding?: BusinessEditorBinding): Promise<void> {
    if (!session.qualified || !session.confirmed?.historical_card) {
      this.message = session.committed ? '保存已提交，完整历史结果仍需核对；当前输入保留。' : '保存结果尚未确认，原请求与输入保留。'; return;
    }
    if (!binding || !this.businessCurrent(binding)) {
      this.message = '原卡片已确认保存。结果属于原会话，请从原请求入口恢复草稿后处理。'; return;
    }
    if (this.businessHandoff) { await this.continueBusinessHandoff(session, binding); return; }
    const parent = binding.parent;
    if (!parent || !this.businessParentMatches(binding)) { throw new Error('原父草稿未安装，请从当前接续草稿入口核对'); }
    parent.pauseWrites(); await parent.settleIssued();
    if (parent.unknown || parent.conflicted || this.draftCaptureIncomplete || !this.businessImportsReady()) {
      throw new Error('请先核对草稿原操作或完整输入，已确认的业务保存不会重发');
    }
    if (session.phase !== 'issued') {
      // Restart reads the immutable native plan. It must never mint another
      // child, retirement or close operation for this already planned intent.
      const handoff = await EditorBusinessHandoffCoordinator.restore(session, parent,
        this.businessHandoffHooks(binding, parent.current, this.editorInputEpoch, true));
      this.businessHandoff = handoff; this.businessCloseExact = !handoff.originalHandoff;
      this.businessHandoffCloseOperation = '';
      this.message = '已读取原草稿接续或关闭步骤，请明确核对原步骤。当前输入仍保留。';
      return;
    }
    if (this.businessExact(binding) && session.mayConsume(parent.current)) {
      const close = EditorBusinessHandoffCoordinator.savedExact(session, parent, util.generateRandomUUID(true),
        util.generateRandomUUID(true), this.businessHandoffHooks(binding, binding.values, binding.epoch, true));
      this.editorBoundary = 'business-saved';
      if (!(await this.revokeEditorView(parent))) { this.editorBoundary = ''; return; }
      if (!this.businessUnchanged(binding)) {
        this.editorBoundary = '';
        const mounted = await this.remountEditorView(parent);
        binding.identity = this.attachmentEditorIdentity; binding.owner = this.editorViewOwner;
        if (!mounted || this.draftCaptureIncomplete) { throw new Error('关闭边界已有新输入，编辑器保留，未派发清理'); }
        // The discarded local close controller never dispatched. The own
        // qualified receipt remains and the fresh view continues complete S2.
      } else {
        this.businessHandoff = close; this.businessCloseExact = true;
        await close.close(); await this.finishBusinessClose(session, binding); return;
      }
    }
    if (!this.businessCurrent(binding) || !this.ownsEditorView(binding.owner)) { throw new Error('接续界面归属已变化'); }
    const card = session.confirmed.historical_card, scope = new DraftScope();
    scope.card_id = card.id; scope.draft_id = util.generateRandomUUID(true); scope.source_kind = 0;
    scope.source_revision = card.revision; scope.source = card.source;
    const latest = parent.current, cutoff = this.editorInputEpoch;
    const handoff = await EditorBusinessHandoffCoordinator.prepare(session, parent, scope, latest,
      util.generateRandomUUID(true), util.generateRandomUUID(true), util.generateRandomUUID(true), this.businessHandoffHooks(binding, latest, cutoff));
    this.businessHandoff = handoff; this.businessCloseExact = false; this.businessHandoffCloseOperation = util.generateRandomUUID(true);
    await handoff.begin(); await this.continueBusinessHandoff(session, binding);
  }
  private async continueBusinessHandoff(session: EditorBusinessSessionCoordinator, binding: BusinessEditorBinding): Promise<void> {
    const handoff = this.businessHandoff;
    if (!handoff || !this.businessCurrent(binding)) { return; }
    if (this.businessCloseExact) { if (handoff.closed) { await this.finishBusinessClose(session, binding); } return; }
    if (handoff.pendingNative || handoff.pendingRead || handoff.pendingHistory || handoff.conflicted) { throw new Error('接续原步骤需显式核对'); }
    const parent = binding.parent;
    if (parent && binding.liveDraft === parent) {
      const latest = parent.current, epoch = this.editorInputEpoch;
      const child = handoff.openChild(latest, (): boolean => this.businessCurrent(binding) && this.ownsEditorView(binding.owner) &&
        this.editorInputEpoch === epoch && !this.draftCaptureIncomplete && sameValues(latest, parent.current));
      // One synchronous writer/lease switch. Complete callbacks afterwards can
      // only update this child; neither the first ACK nor card strings replace S3.
      binding.liveDraft = child; this.editorDraft = child; this.editorValues = child.current; this.draftSource = child.scope.source;
      this.selected = child.scope.card_id;
      this.ownedTodosBaseline = this.businessOwnsTodos(session) ? session : undefined;
      this.editorBusinessMode = 'current_v2'; this.attachmentEditingValues = '';
      this.draftConflict = false; this.dirty = true; this.bindInputRules(); this.draftChanged(); this.refreshFieldCounts();
    }
    const child = binding.liveDraft;
    await child.ensureConfirmed();
    if (!this.businessCurrent(binding) || !this.ownsEditorView(binding.owner) || this.draftCaptureIncomplete || child.unknown || child.dirty) {
      throw new Error('接续后的最新输入尚未确认');
    }
    await handoff.loadRetirement();
    if (!handoff.retired) {
      if (!parent && this.businessRecovery?.parentHistory?.current_active === false) { await handoff.readRetirementHistory(); }
      else { await handoff.retire(); }
    }
    if (!this.businessHandoffCloseOperation) { this.businessHandoffCloseOperation = util.generateRandomUUID(true); }
    if (!handoff.closed) { await handoff.closeRetired(this.businessHandoffCloseOperation); }
    parent?.dispose(); this.businessHandoff = undefined; this.businessHandoffCloseOperation = '';
    this.completeCardCreation(binding.publication.scope.draft_id);
    this.message = '卡片已保存，较新的完整输入已接续为草稿，可继续编辑和保存。';
    await this.refreshAfterBusiness(binding.publication.scope.card_id);
  }
  private async finishBusinessClose(session: EditorBusinessSessionCoordinator, binding: BusinessEditorBinding): Promise<void> {
    if (!this.businessHandoff?.closed) { return; }
    if (!binding.parent) { throw new Error('准确关闭仅允许其真实原父草稿'); }
    if (this.businessUnchanged(binding) && this.editorViewRevoked && !this.editorViewVisible && this.editorBoundaryDraft === binding.parent) {
      binding.parent.dispose(); this.editorDraft = undefined; this.editorOpen = false; this.editorBoundary = '';
      this.dirty = false; this.taskText = ''; this.taskEditId = ''; this.taskRenameText = '';
      this.businessHandoff = undefined; this.businessCloseExact = false;
      this.completeCardCreation(binding.parent.scope.draft_id);
      this.message = '';
    } else {
      if (this.businessCurrent(binding)) { this.completeCardCreation(binding.parent.scope.draft_id); }
      this.draftRetiredIdentity = binding.parent.scope.draft_id; this.draftConflict = true;
      this.message = '原草稿关闭已确认，但界面出现了较新的输入，完整输入保留，尚未确认接续。';
    }
    await this.refreshAfterBusiness(binding.publication.scope.card_id);
  }
  private async refreshAfterBusiness(cardId: string): Promise<void> {
    try {
      const read = new Command(); read.id = cardId;
      const result = await workbench.send(JSON.stringify(read));
      if (!result.ok) { throw new Error(result.error); }
      this.setWorkspaceCards(this.workspaceReplyCards(result, cardId));
      this.workspaceConditionsChanged(); await this.loadDrafts();
    } catch (_) {
      const warning = '已确认的保存保持成立，列表刷新失败，请重新读取。';
      this.message = this.message ? this.message + ' ' + warning : warning;
    }
    await this.loadBusinessIntents(); this.businessChanged();
  }
  private async reconcileBusinessHandoff(): Promise<void> {
    const session = this.businessSession, binding = this.businessBinding, handoff = this.businessHandoff;
    if (!session || !binding || !handoff || this.businessWorking || handoff.saving || this.busy) { return; }
    this.businessWorking = true;
    try {
      if (this.businessCloseExact && !handoff.closed) {
        if (!binding.parent) { throw new Error('原准确关闭缺少真实父草稿，未派发清理'); }
        // Retrying a recovered exact close may retire its original publication.
        // Detach the owned editor only while it still contains exactly S1.
        if (!this.businessUnchanged(binding)) { throw new Error('原关闭步骤已有较新输入，请保留完整草稿并核对归属'); }
        if (!this.editorViewRevoked) {
          this.editorBoundary = 'business-saved';
          if (!(await this.revokeEditorView(binding.parent))) { this.editorBoundary = ''; return; }
        }
        if (!this.businessUnchanged(binding)) { throw new Error('关闭边界已有新输入，未派发原关闭步骤'); }
      }
      if (handoff.pendingHistory) { await handoff.retryHistory(); }
      else if (handoff.pendingRead) { await handoff.retryRead(); }
      else if (handoff.pendingNative === 'handoff') { await handoff.retry(); }
      else if (handoff.pendingNative === 'retirement') { await handoff.retryRetire(); }
      else if (handoff.pendingNative === 'close') { await handoff.retryClose(); }
      await this.continueBusinessHandoff(session, binding);
    } catch (error) { this.message = '草稿接续或关闭尚未完成：' + String(error) + '。原请求与完整输入均保留。'; }
    finally { this.businessWorking = false; this.businessChanged(); }
  }
  private mutate(action: string, task?: TaskView): void {
    // Completion=2 is a real unresolved state. Only the snapshot-bound task
    // entrypoint admits a direction, including normal 0/1 checkbox clicks.
    if (action === 'task_toggle') { this.message = '请使用原任务的明确状态操作。'; return; }
    if (this.taskEditId.length > 0 && action !== 'task_rename') { this.message = '请先保存或取消待办重命名'; return; }
    if (this.dirty && (action !== 'task_add' || !this.canResumeTaskInput())) { this.message = '请先保存正文编辑'; return; }
    const c = this.current(); if (!c) { return; }
    const cmd = this.command(action);
    if (action === 'restore' && (!c.deleted || deletionUndoRemaining(c.deleted_at, Number(cmd.now_ms)) === 0)) {
      this.message = '已超过共享核心的 8 秒撤销删除期限，卡片保持删除状态。'; return;
    }
    if (action === 'favorite') { cmd.flag = !c.favorite; }
    if (task) { cmd.task_id = task.id; }
    if (action === 'task_rename') {
      if (!task || task.id !== this.taskEditId || c.source !== this.taskRenameSource || this.taskRenameText.trim().length === 0) { return; }
      cmd.text = this.taskRenameText.trim();
    }
    if (action === 'task_add') {
      if (this.taskText.trim().length === 0) { return; }
      const raw = this.editorDraft?.current.todos ?? this.editorValues.todos;
      if (this.draftCaptureIncomplete || raw.text !== this.taskText || raw.composing_start !== -1 || raw.composing_end !== -1) {
        this.message = '请先完成待办文字输入，再添加待办；草稿输入已保留。'; return;
      }
      cmd.task_id = util.generateRandomUUID(true); cmd.text = this.taskText.trim();
    }
    if (this.editorOpen && (action === 'task_add' || action === 'task_rename')) {
      this.submit(cmd, undefined, c, this.editorViewOwner, this.editorInputEpoch);
    } else { this.submit(cmd); }
  }
  private canEditTasks(renameId: string = '', adding: boolean = false): boolean {
    if (!this.builtinWritable || this.businessWorking || this.businessPending()) { return false; }
    return this.ready && !this.rawFork && !this.rawForkWorking && !this.editorBoundary && !this.editorViewRevoked && !this.attachmentWorking && !this.pasteWorking && !this.fieldValidationWorking && !this.busy && !this.draftWorking && !this.draftConflict && !this.draftCaptureIncomplete && !this.editorDraft?.unknown && this.pending.length === 0 &&
      !!this.current() && !this.current()?.deleted && (adding ? this.canResumeTaskInput() : !this.dirty) && this.taskEditId === renameId;
  }
  private renameTask(task: TaskView): void {
    if (!this.canEditTasks()) { return; }
    this.taskEditId = task.id; this.taskRenameText = task.text; this.taskRenameValue = new DraftTextValue();
    this.taskRenameSource = this.current()?.source ?? '';
    this.taskRenameFocused = false; this.message = '';
    this.taskRenameOwner = util.generateRandomUUID(true);
    this.taskRenameFocus = this.taskRenameOwner;
    this.taskRenameValue.text = task.text; this.editorInputEpoch++; this.refreshFieldCount('taskRename');
    const revision = (this.inputRevisions.get('taskRename') ?? 0) + 1; this.inputRevisions.set('taskRename', revision);
    this.directInput.bind('taskRename', 'todos', this.directOwner('taskRename'), revision, copyText(this.taskRenameValue));
  }
  private canAddEditorTask(owner: string): boolean {
    const raw = this.editorValues.todos;
    const card = this.current();
    return !!card && this.taskCardCurrent(card, owner, this.editorInputEpoch) &&
      this.taskWriteReady(card, owner, '', true) && !!this.taskText.trim() &&
      raw.text === this.taskText && raw.composing_start === -1 && raw.composing_end === -1 && this.inputReadyFor('task_add');
  }
  private addEditorTask(owner: string): void {
    if (this.canAddEditorTask(owner)) { this.mutate('task_add'); }
  }
  private appearanceOwner(): string { return this.appearancePage + ':' + this.appearanceEpoch.toString(); }
  private appearanceOwned(owner: string): boolean { return this.pageAlive && this.foreground && this.appearanceOwner() === owner; }
  private async prepareLibraryAppearance(): Promise<void> {
    const scope = this.libraryScope;
    let seed: string | undefined;
    let scoped: boolean = false;
    let failed: boolean = false;
    try {
      const command = new Command(); command.action = 'library_appearance_read';
      const reply = await workbench.send(JSON.stringify(command));
      if (!reply.ok || (reply.library_scope ?? '') !== scope) { throw new Error('Library appearance unavailable'); }
      const snapshot = reply.appearance_snapshot;
      if (snapshot) {
        if (typeof snapshot.raw !== 'string' || typeof snapshot.scoped !== 'boolean') {
          throw new Error('Invalid appearance snapshot');
        }
        decodeAppearancePreferences(snapshot.raw);
        seed = snapshot.raw;
        scoped = snapshot.scoped;
      } else if (reply.library_appearance) {
        seed = windowsAppearanceSeed(reply.library_appearance);
        scoped = true;
      }
    } catch (_) { failed = true; }
    if (!this.pageAlive || this.libraryScope !== scope) { return; }
    const namespace = scope && (scoped || failed) ? appearancePreferenceName + '-' + scope : appearancePreferenceName;
    if (namespace !== this.appearanceNamespace || seed !== this.appearanceSeed || failed !== this.appearanceSeedFailed) {
      this.appearanceEpoch++;
      this.appearancePreferences?.dispose();
      this.appearancePreferences = undefined;
      this.appearanceView = new AppearancePreferenceView();
    }
    this.appearanceNamespace = namespace;
    this.appearanceSeed = seed;
    this.appearanceSeedFailed = failed;
  }
  private appearanceModel(): AppearancePreferences {
    if (!this.appearancePreferences) {
      const namespace = this.appearanceNamespace, seed = this.appearanceSeed, failed = this.appearanceSeedFailed;
      let store: preferences.Preferences | undefined;
      const open = (): preferences.Preferences => {
        if (!store) {
          const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
          store = preferences.getPreferencesSync(context, { name: namespace });
        }
        return store;
      };
      this.appearancePreferences = new AppearancePreferences({
        namespace,
        read: async (): Promise<string | undefined> => {
          const saved = open();
          if (!saved.hasSync(appearancePreferenceKey)) {
            if (failed) { throw new Error('Library appearance unavailable'); }
            return seed;
          }
          const raw = saved.getSync(appearancePreferenceKey, '');
          if (typeof raw !== 'string') { throw new Error('Stored appearance is not text'); }
          return raw;
        },
        put: async (raw: string): Promise<void> => { await open().put(appearancePreferenceKey, raw); },
        flush: async (): Promise<void> => { await open().flush(); }
      }, {
        owned: (): boolean => this.pageAlive && this.foreground,
        owner: (): string => this.appearanceOwner(),
        changed: (): void => { if (this.pageAlive && this.foreground) { this.refreshAppearanceState(); } }
      });
    }
    return this.appearancePreferences;
  }
  private async appearanceForBackup(): Promise<LibraryBackupAppearance | undefined> {
    const scope = this.libraryScope, owner = this.appearanceOwner();
    await this.appearanceOperation;
    if (!this.appearanceOwned(owner) || this.libraryScope !== scope) { throw new Error('LibraryBackupAppearanceChanged'); }
    const view = this.appearancePreferences?.view();
    if (!view?.current) { return undefined; }
    return { scope, raw: view.originalRaw ?? encodeAppearancePreferences(view.current, undefined) };
  }
  private refreshAppearanceState(): void {
    if (!this.pageAlive || !this.foreground || !this.appearancePreferences) { return; }
    this.appearanceView = this.appearancePreferences.view();
    this.appearanceStatus = this.appearanceInputError && this.appearanceView.state === 'ready' ?
      '当前外观输入尚未通过校验，未保存。' : appearancePreferenceStatus(this.appearanceView);
    this.textureVideo?.setPlaying(this.textureShouldPlay());
    this.syncTextureCanvas();
  }
  private waitAppearanceForeground(): void {
    const owner = this.appearanceOwner(), model = this.appearancePreferences, operation = this.appearanceOperation;
    // This foreground observes the actual existing operation's termination.
    // It refreshes status only; it never adopts a stale response or writes.
    operation.then((): void => {
      if (this.appearanceOwned(owner) && this.appearancePreferences === model) { this.refreshAppearanceState(); }
    });
  }
  private applyAppearance(v: AppearanceSnapshot): void {
    this.finishGlassPaint();
    const compass = this.colorCompass;
    if ((compass?.target === 'theme' && v.accent !== this.themeColor) ||
      (compass?.target === 'solid' && (v.solid !== this.solid || v.solidTint !== this.solidTint ||
        v.background !== this.canvasBackground || v.theme !== this.theme || v.lightness !== this.lightness ||
        v.accent !== this.themeColor || v.grayscale !== this.toneGray)) ||
      (compass?.target === 'canvas' && (v.canvasColor !== this.canvasColor || v.background !== this.canvasBackground)) ||
      (compass?.target === 'material' &&
        v.materials.find((material: MaterialChoice) => material.id === compass.material)?.color !==
          this.materials.find((material: MaterialChoice) => material.id === compass.material)?.color)) {
      this.revokeColorCompass();
    }
    this.theme = v.theme; this.mode = v.mode; this.glassOpacity = v.opacity; this.radius = v.radius;
    this.themeColor = v.accent; this.toneGray = v.grayscale; this.lightness = v.lightness;
    this.canvasBackground = v.background; this.solid = v.solid; this.solidTint = v.solidTint;
    this.canvasLiquid = v.canvasLiquid;
    this.canvasBlur = v.canvasBlur; this.canvasOpacity = v.canvasOpacity; this.canvasColor = v.canvasColor;
    this.texture = v.texture; this.mediaPlaying = v.mediaPlaying;
    this.legacyFontFamily = v.font;
    if (!this.fontView || this.fontView.revision === '0') { this.fontFamily = v.font; }
    this.followSystemLanguage = v.followSystemLanguage;
    this.locale = resolveUiLocale(v.followSystemLanguage ? 'system' : v.locale, this.systemLanguage);
    this.daily = v.daily; this.materials = v.materials; this.tipTexts = v.tipTexts;
    this.visualStyle = v.visualStyle; this.styleDepth = v.styleDepth;
    this.sidebarExpanded = v.sidebarExpanded; this.showAppearance = v.appearanceExpanded;
    this.codexFace = v.codexFace;
    this.dark = this.theme === '深色' || (this.theme === '自定义' && this.lightness < 46);
  }
  private async restoreAppearance(): Promise<void> {
    if (!this.pageAlive || !this.foreground) { return; }
    const owner = this.appearanceOwner(), input = this.appearanceInputRevision, model = this.appearanceModel();
    const operation = model.restore(); this.appearanceOperation = operation.then((): void => {}, (): void => {});
    const restored = await operation;
    if (!this.appearanceOwned(owner) || this.appearancePreferences !== model) { return; }
    const view = model.view();
    if (restored && view.current && view.candidateRevision === 0 && input === this.appearanceInputRevision && !this.appearanceInputError) {
      this.applyAppearance(view.current);
    }
    this.refreshAppearanceState();
  }
  private appearanceUiValue(): AppearanceSnapshot {
    const v = new AppearanceSnapshot();
    v.theme = this.theme; v.mode = this.mode; v.opacity = this.glassOpacity; v.radius = this.radius;
    v.accent = this.themeColor; v.grayscale = this.toneGray; v.lightness = this.lightness;
    v.background = this.canvasBackground; v.solid = this.solid; v.solidTint = this.solidTint;
    v.canvasLiquid = this.canvasLiquid;
    v.canvasBlur = this.canvasBlur; v.canvasOpacity = this.canvasOpacity; v.canvasColor = this.canvasColor;
    v.texture = this.texture; v.mediaPlaying = this.mediaPlaying;
    v.font = this.legacyFontFamily; v.locale = this.locale; v.followSystemLanguage = this.followSystemLanguage;
    v.daily = this.daily; v.materials = this.materials; v.tipTexts = this.tipTexts;
    v.visualStyle = this.visualStyle; v.styleDepth = this.styleDepth;
    v.sidebarExpanded = this.sidebarExpanded; v.appearanceExpanded = this.showAppearance;
    v.codexFace = this.codexFace;
    return v;
  }
  private previewAppearanceInput(): void {
    this.appearanceInputRevision++;
    const dark = this.theme === '深色' || (this.theme === '自定义' && this.lightness < 46);
    if (dark !== this.dark) { this.dark = dark; }
  }
  private persistAppearance(): void {
    if (!this.pageAlive || !this.foreground) { return; }
    const owner = this.appearanceOwner(), input = ++this.appearanceInputRevision;
    this.appearanceInputError = '';
    const model = this.appearanceModel();
    try {
      const candidate = validateAppearanceCandidate(this.appearanceUiValue());
      this.dark = this.theme === '深色' || (this.theme === '自定义' && this.lightness < 46);
      this.appearanceOperation = model.save(candidate).then((): void => {
        if (this.appearanceOwned(owner) && this.appearancePreferences === model) { this.refreshAppearanceState(); }
      }).catch((): void => {
        if (this.appearanceOwned(owner) && this.appearancePreferences === model && input === this.appearanceInputRevision) {
          this.appearanceInputError = '未保存'; this.refreshAppearanceState();
        }
      });
    } catch (_) { this.appearanceInputError = '未保存'; this.refreshAppearanceState(); }
  }
  private async recoverAppearance(): Promise<void> {
    if (!this.pageAlive || !this.foreground || !this.appearancePreferences || this.appearanceView.busy) { return; }
    if (this.appearanceSeedFailed) {
      await this.prepareLibraryAppearance();
      if (!this.appearanceSeedFailed) { await this.restoreAppearance(); }
      return;
    }
    const owner = this.appearanceOwner(), input = this.appearanceInputRevision, model = this.appearancePreferences;
    const operation = model.recover(); this.appearanceOperation = operation.then((): void => {}, (): void => {});
    const recovered = await operation;
    if (!this.appearanceOwned(owner) || this.appearancePreferences !== model) { return; }
    const view = model.view();
    if (recovered && view.current && !view.dirty && input === this.appearanceInputRevision && !this.appearanceInputError) {
      this.applyAppearance(view.current);
    }
    this.refreshAppearanceState();
  }
  private saveAppearancePreview(): void {
    if (this.appearanceView.state !== 'ready' || this.appearanceView.busy ||
      (!this.appearanceView.dirty && !this.appearanceInputError)) { return; }
    this.persistAppearance();
  }
  private backSettings(): void {
    if (!this.materialSaving && !this.builtinConfiguring) { this.popSettings(); }
  }
  private popSettings(): void {
    const pages = this.settingsRoutes.getAllPathName();
    this.selectFieldMenu = '';
    this.keyboardMenuAnchor = '';
    if (pages.length <= 1) {
      if (this.settingsPage === '设置' && this.codexFace) { this.codexInitial = null; }
      this.settingsOpen = false;
      return;
    }
    this.settingsFocus = this.settingsOpeners.pop() || 'settings-back';
    this.settingsShown = '';
    this.settingsPage = pages[pages.length - 2];
    this.settingsRoutes.pop(this.foreground && !this.textureMotionReduced);
  }
  private openSettings(page: string, opener?: string): void {
    if (this.settingsOpen && page === this.settingsPage) { return; }
    const nested = this.settingsOpen;
    if (nested) {
      this.rememberSettingsScroll();
      this.settingsOpeners.push(opener || 'settings-back');
    } else {
      this.rememberWorkspace();
      if (!this.settingsSurfaceVisible()) {
        this.settingsReturnFocus = { id: opener || this.workbenchFocusedId || 'appearance-toggle',
          library: this.libraryScope, route: this.paneRoute(), fallback: 'appearance-toggle' };
      }
      this.settingsOpeners = [];
      this.settingsDirectEntry = page !== '设置';
    }
    this.selectFieldMenu = '';
    this.keyboardMenuAnchor = '';
    this.settingsFocus = 'settings-back';
    if (page === '字体设置') {
      this.fontDraft = this.fontView.revision === '0' ? this.legacyFontFamily : this.fontView.choice.family;
      this.fontDraftEdited = false;
      this.fontDraftComposing = false;
      this.fontFieldFocused = false;
    }
    this.settingsPage = page;
    this.settingsOpen = true;
    if (nested) {
      this.settingsShown = '';
      this.settingsRoutes.pushPath({ name: page }, this.foreground && !this.textureMotionReduced);
    } else {
      const pages = this.settingsRoutes.getAllPathName();
      if (page !== '设置' || pages.length !== 1 || pages[0] !== page) {
        this.settingsShown = '';
        this.settingsRoutes.clear(false);
        this.settingsRoutes.pushPath({ name: page }, false);
      }
    }
  }

  private revokeFontRoute(): void {
    this.fontRouteEpoch++;
    const pickerReturn = this.fontPickerReturn;
    this.fontPickerReturn = undefined;
    pickerReturn?.(false);
  }

  private fontSettingsOpenChanged(): void {
    if (!this.settingsOpen) { this.revokeFontRoute(); }
    this.revokeTextureRoute();
    if (this.workspaceCovers || this.section === '收藏') { this.refreshWorkspaceCovers(); }
  }

  private revokeTextureRoute(): void {
    if (!this.showAppearance) { this.codexDropHovered = false; }
    this.textureRouteEpoch++;
    this.textureLinkOpen = false;
    const returned = this.texturePickerReturn;
    this.texturePickerReturn = undefined;
    returned?.(false);
  }

  private backgroundModeChanged(): void {
    this.revokeTextureRoute();
    this.textureImportFailed = false;
    this.syncTextureCanvas();
  }

  private textureShouldPlay(): boolean {
    return !this.themeOverridesMaterials() && this.foreground && !this.textureMotionReduced && this.canvasBackground === '纹理' &&
      this.appearanceView.current?.mediaPlaying === true;
  }

  private textureRouteOpen(): boolean {
    return !this.themeOverridesMaterials() && this.pageAlive && this.canvasBackground === '纹理' &&
      (this.settingsOpen ? this.settingsPage === '设置' : this.viewportWidth >= 1050 && this.showAppearance && !this.codexFace);
  }

  private canEditTexture(): boolean {
    return this.textureRouteOpen() && this.foreground && !this.textureImporting &&
      this.appearanceView.state === 'ready' && !this.appearanceView.busy;
  }

  private openTextureLink(): void {
    if (this.canEditTexture()) { this.textureLinkOpen = true; }
  }

  private applyTextureLink(source: OnlineTextureSource): void {
    if (!this.textureLinkOpen || !this.canEditTexture()) { return; }
    this.closeTextureLink(source);
  }

  private closeTextureLink(source?: OnlineTextureSource): void {
    if (!this.textureLinkOpen) { return; }
    const epoch = this.textureRouteEpoch;
    this.beginStudioExit('texture', () => {
      if (!this.pageAlive || !this.textureLinkOpen || epoch !== this.textureRouteEpoch || (source && !this.canEditTexture())) { return; }
      this.textureLinkOpen = false;
      this.releaseStudioInput();
      if (source) {
        this.textureImportFailed = false;
        this.texture = source;
        this.persistAppearance();
      }
    });
  }

  private async importTexture(): Promise<void> {
    const files = this.textureFiles;
    if (!files || !this.canEditTexture()) { return; }
    this.textureImporting = true;
    this.textureImportFailed = false;
    const epoch = this.textureRouteEpoch;
    const currentRoute = (): boolean => this.textureRouteEpoch === epoch && this.textureRouteOpen();
    let owner = this.appearanceOwner();
    const owns = (): boolean => currentRoute() && this.appearanceOwned(owner);
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const source = await files.pick(context, async (): Promise<boolean> => {
        if (!currentRoute()) { return false; }
        if (!this.foreground) {
          const returned = await new Promise<boolean>((resolve): void => { this.texturePickerReturn = resolve; });
          if (!returned) { return false; }
        }
        owner = this.appearanceOwner();
        return owns();
      }, owns);
      if (source && owns()) {
        this.texture = source;
        this.persistAppearance();
      }
    } catch (_) {
      if (owns()) { this.textureImportFailed = true; }
    } finally {
      if (this.pageAlive) { this.textureImporting = false; }
    }
  }

  private async syncTextureCanvas(): Promise<void> {
    const files = this.textureFiles;
    if (!files || !this.pageAlive) { return; }
    const source = this.canvasBackground === '纹理' && !this.themeOverridesMaterials() ? this.appearanceView.current?.texture : null;
    const linked = source ? onlineTexture(source) : undefined;
    const local = source && !linked ? source as TextureSource : undefined;
    const key = linked ? linked.kind + ':' + linked.url : local ? textureAssetName(local) + ':' + local.byteLength : '';
    if (key === this.textureKey || (source && !this.foreground)) { return; }
    this.textureKey = key;
    this.textureCanvas = undefined;
    this.textureVideo?.use(undefined);
    this.textureUnavailable = false;
    const token = ++this.textureLoad;
    if (!source) { return; }
    const owns = (): boolean => this.pageAlive && this.textureLoad === token;
    try {
      const uri = linked ? linked.url : await files.resolve(local as TextureSource, owns);
      if (!owns()) { return; }
      const view = new ResolvedTexture();
      view.uri = uri; view.kind = source.kind; view.token = token;
      view.byteLength = local?.byteLength ?? 0; view.online = !!linked;
      this.textureVideo?.use(view);
      this.textureCanvas = view;
    } catch (_) {
      if (owns()) { this.textureUnavailable = true; }
    }
  }

  private texturePlaybackFailed(token: number): void {
    if (this.textureCanvas?.token !== token) { return; }
    this.textureCanvas = undefined;
    this.textureUnavailable = true;
  }

  private refreshFont(): void {
    if (!this.fontFiles || !this.ready || !this.pageAlive || !this.foreground) { return; }
    const prior = this.fontView;
    const view = this.fontFiles.settings.view();
    this.fontView = view;
    this.fontFamily = view.revision === '0' ? this.legacyFontFamily : view.family;
    if (!view.busy && (view.revision !== prior.revision || prior.status === 'unloaded')) {
      this.fontDraft = view.revision === '0' ? this.legacyFontFamily : view.choice.family;
      this.fontDraftEdited = false;
      this.fontDraftComposing = false;
    }
    if (!view.busy && view.status === 'unloaded') { this.readFont(); }
  }

  private readFont(): void {
    const owner = this.appearanceOwner();
    this.fontFiles?.settings.restore((): boolean => this.ready && this.appearanceOwned(owner));
  }

  private fontRouteOwned(epoch: number): boolean {
    return this.pageAlive && this.ready && this.settingsOpen && this.settingsPage === '字体设置' && this.fontRouteEpoch === epoch;
  }

  private async loadSystemFontFamilies(): Promise<void> {
    const epoch = this.fontRouteEpoch;
    try {
      const families = await readSystemFontFamilies();
      if (this.fontRouteOwned(epoch)) { this.systemFontFamilies = families; }
    } catch (_) {
      if (this.fontRouteOwned(epoch)) {
        const fonts = this.getUIContext().getFont();
        const families = fonts.getSystemFontList().map((name: string): string => (fonts.getFontByName(name)?.family || name).trim());
        this.systemFontFamilies = Array.from(new Set<string>(['HarmonyOS Sans',
          ...families.filter((family: string): boolean => !!family && validFontFamily(family))]));
      }
    }
  }

  private canPickSystemFont(): boolean {
    return this.foregroundSurfaceAvailable() && this.fontRouteOwned(this.fontRouteEpoch) &&
      this.fontView.canChange && !this.fontDraftComposing;
  }

  private editFontDraft(value: string, preview?: PreviewText): void {
    if (!this.fontView.canChange || !this.foreground || !this.fontRouteOwned(this.fontRouteEpoch)) { return; }
    this.fontDraftComposing = !!preview?.value;
    if (!this.fontDraftComposing && value !== this.fontDraft) {
      this.fontDraft = value;
      this.fontDraftEdited = true;
    }
  }

  private fontDraftInvalid(): boolean {
    return !this.fontDraftComposing && !validFontFamily(this.fontDraft.trim());
  }

  private fontPreviewFamily(): string {
    return this.fontDraftEdited && !this.fontDraftInvalid() ? this.fontDraft.trim() || 'HarmonyOS Sans' :
      this.fontFamily || 'HarmonyOS Sans';
  }

  private async chooseFont(reset: boolean): Promise<void> {
    const files = this.fontFiles;
    if (!files || !this.canPickSystemFont() || (!reset && this.fontDraftInvalid())) { return; }
    const epoch = this.fontRouteEpoch;
    const owner = this.appearanceOwner();
    const owns = (): boolean => this.fontRouteOwned(epoch) && this.appearanceOwned(owner);
    const choice = new FontChoice();
    choice.family = reset ? '' : this.fontDraft.trim();
    await files.settings.change(async (): Promise<FontChoice> => choice, owns);
    if (!owns()) { return; }
    const saved = files.settings.view();
    if (!saved.busy && saved.status === 'ready' && !saved.choice.asset && saved.choice.family === choice.family) {
      this.fontDraft = saved.choice.family;
      this.fontDraftEdited = false;
      this.fontDraftComposing = false;
    }
  }

  private importFont(): void {
    const files = this.fontFiles;
    if (!files) { return; }
    const epoch = this.fontRouteEpoch;
    let owner = this.appearanceOwner();
    const owns = (): boolean => this.fontRouteOwned(epoch) && this.appearanceOwned(owner);
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    files.settings.change((): Promise<FontChoice | undefined> => files.pick(context, async (): Promise<boolean> => {
      if (!this.fontRouteOwned(epoch)) { return false; }
      if (!this.foreground) {
        const returned = await new Promise<boolean>((resolve): void => { this.fontPickerReturn = resolve; });
        if (!returned) { return false; }
      }
      if (!this.fontRouteOwned(epoch) || !this.foreground) { return false; }
      // Only this system picker return can rebind to its new foreground epoch.
      owner = this.appearanceOwner();
      return true;
    }, owns), owns);
  }

  private retryFont(): void {
    if (this.fontView.status === 'unknown') {
      const epoch = this.fontRouteEpoch;
      const owner = this.appearanceOwner();
      this.fontFiles?.settings.retry((): boolean => this.fontRouteOwned(epoch) && this.appearanceOwned(owner));
    } else {
      this.readFont();
    }
  }

  private currentFontLabel(): string {
    return this.fontView.choice.name || this.fontView.choice.family ||
      (this.fontView.revision === '0' ? this.legacyFontFamily : '') || this.t('默认字体');
  }

  private fontStatusText(): string {
    switch (this.fontView.status) {
      case 'unavailable': return this.t('已保存的字体不可用，暂时使用默认字体。');
      case 'read-failed': return this.t('无法完成操作，请刷新并核对记录。');
      case 'unknown': return this.t('有一项保存需要核对');
      case 'failed': return this.t('字体无法加载，请检查文件或重启应用后重试。');
      default: return '';
    }
  }
  private pageFilters(): string[] {
    if (this.section === '灵感') { return ['全部', '待整理', '已整理']; }
    if (this.section === '进行中') { return ['全部', '计划中', '推进中', '已完成']; }
    if (this.section === '实验') { return ['全部', '待验证', '验证中', '已记录']; }
    if (this.section === '收藏') { return ['全部', '图像', '音视频', '文件', '文字']; }
    if (this.section === '回收站') { return []; }
    return ['全部', '有待办', '含附件', '仅收藏'];
  }
  private applyThemeView(view: ThemeView): void {
    if (!this.pageAlive) { return; }
    const before = this.themeView.presentation?.entry;
    const after = view.presentation?.entry;
    if (before?.digest === after?.digest && before?.overrideMaterials === after?.overrideMaterials) {
      this.themeView = view;
      return;
    }
    this.animateGlass((): void => {
      this.themeView = view;
      if (this.colorCompass && !this.colorTargetAvailable(this.colorCompass.target)) { this.revokeColorCompass(); }
    });
    this.syncTextureCanvas();
  }
  private themePalette(): ThemeTokens | undefined {
    const theme = this.themeView?.presentation?.description;
    return this.dark ? theme?.dark : theme?.light;
  }
  private themeOverridesMaterials(): boolean {
    return this.themeView?.presentation?.entry.overrideMaterials === true;
  }
  private themeControlsReady(): boolean {
    return this.foreground && this.themeView.ready && !this.themeView.busy;
  }
  private removeTheme(entry: ThemeEntry): void {
    this.getUIContext().showAlertDialog({ title: this.t('移除主题？'), message: entry.name,
      primaryButton: { value: this.t('取消'), action: () => {} },
      secondaryButton: { value: this.t('移除'), action: () => {
        if (this.themeControlsReady() && !this.themeView.preview) { this.themeWorkbench?.change('theme_remove', entry); }
      } } });
  }
  private tone(color: string, amount: number = .08): string {
    const theme = this.themePalette();
    if (theme) { return mix(color, theme.accent, amount); }
    return themeTint(color, this.compassPreviewFor('theme') || this.themeColor, this.theme === '自定义' ? this.toneGray : undefined, amount);
  }
  private baseColor(): string {
    const theme = this.themePalette();
    if (theme) { return theme.background; }
    if (this.theme === '自定义') { const c = Math.round(this.lightness * 2.55).toString(16).padStart(2, '0'); return this.tone('#' + c + c + c, .04); }
    return this.tone(this.dark ? '#181720' : '#F9F8FC');
  }
  private solidTintColor(index: number): string {
    switch (index) {
      case 1: return this.dark ? '#282437' : '#E5DEF0';
      case 2: return this.dark ? '#20322D' : '#DDE9E2';
      case 3: return this.dark ? '#342923' : '#F0E3D8';
      default: return this.baseColor();
    }
  }
  private canvasBackgroundColorValue(): string {
    if (this.themeOverridesMaterials() || this.canvasBackground !== '纯色') { return this.baseColor(); }
    return this.solid || this.solidTintColor(this.solidTint);
  }
  private selectedSolidTint(index: number): boolean { return !this.solid && this.solidTint === index; }
  private chooseSolidTint(index: number, full: boolean): void {
    if (!this.appearancePaneActive(full) || !this.colorTargetAvailable('solid') ||
      this.colorCompass || this.selectedSolidTint(index)) { return; }
    this.animateGlass((): void => { this.solidTint = index; this.solid = ''; this.persistAppearance(); });
  }
  private canvasTint(): string {
    return this.compassPreviewFor('canvas') || this.canvasColor || this.surface();
  }
  private textureRefractionReady(texture: ResolvedTexture): boolean {
    if (texture.kind === 'video') { return this.textureVideoView.token === texture.token && this.textureVideoView.frame; }
    return this.textureImageReady === texture.token;
  }
  private canvasRefractionKey(): string {
    if (!this.canvasLiquid || !this.foreground || this.themeOverridesMaterials()) { return ''; }
    const base = this.canvasBackgroundColorValue();
    if (this.canvasBackground === '默认') {
      const theme = this.themePalette();
      return JSON.stringify([this.canvasBackground, base, this.dark, this.accent(), theme?.secondary ?? '',
        this.compassPreviewFor('theme') || this.themeColor, this.theme, this.toneGray, this.modeFor() === '超透']);
    }
    if (this.canvasBackground === '纹理') {
      const texture = this.textureCanvas;
      if (texture && !this.textureRefractionReady(texture)) { return ''; }
      return JSON.stringify([this.canvasBackground, base, this.dark, this.ink(), texture?.token ?? -1]);
    }
    return '';
  }
  private surface(): string {
    return this.themePalette()?.surface ?? (this.theme === '自定义'
      ? mix(this.baseColor(), this.dark ? '#FFFFFF' : '#000000', this.dark ? .065 : .015) : this.tone(this.dark ? '#292634' : '#FFFFFF'));
  }
  private material(id: string): MaterialChoice | undefined {
    return this.themeOverridesMaterials() ? undefined : resolveMaterial(this.materials, id);
  }
  private bareTipSurface(id: string): boolean {
    // Flutter chooses the widget before Glass applies the theme override.
    return (id === 'footer' || id === 'corner-tips') && !resolveMaterial(this.materials, id);
  }
  private depthFor(id: string = ''): number { const depth = this.material(id)?.depth ?? -1; return depth < 0 ? this.styleDepth : depth; }
  private surfaceShadow(id: string = '', style: string = this.visualStyle, depth: number = this.depthFor(id),
    mode: string = this.modeFor(id)): GlassShadowPaint | undefined {
    if (this.bareTipSurface(id)) { return undefined; }
    // The search Glass is recessed; _styleGlass removes its outer casts.
    if (id === 'search' && style !== 'flat') { return undefined; }
    const d = depth; const opacity = Math.min(1, d);
    switch (style) {
      case 'neumorphism': return { radius: 5, offsetX: 1.5 * d, offsetY: 1.5 * d,
        color: alpha(this.dark ? '#000000' : '#8A8299', (this.dark ? .24 : .12) * opacity), blurStyle: 'outer' };
      case 'paper':
      case 'industrial': return { radius: 1, offsetX: 0, offsetY: 2 * d,
        color: alpha(this.ink(), (this.dark ? .28 : .18) * opacity), blurStyle: 'outer' };
      case 'clay': return { radius: 4, offsetX: d, offsetY: 2 * d,
        color: alpha('#000000', (this.dark ? .28 : .13) * opacity), blurStyle: 'outer' };
      case 'fluent': return { radius: 4, offsetX: 0, offsetY: 1.5 * d,
        color: alpha('#000000', (this.dark ? .22 : .07) * opacity), blurStyle: 'outer' };
      case 'brutalist': return { radius: 0, offsetX: 2.5 * d, offsetY: 2.5 * d,
        color: alpha(this.ink(), (this.dark ? .48 : .65) * opacity), blurStyle: 'outer' };
      default: {
        // LiquidGlassMaterial supplies its optical rim, without the ordinary
        // frosted/clear BoxShadow. Explicit styles above still retain casts.
        if (mode === '液体玻璃') { return undefined; }
        const clear: boolean = mode === '超透';
        return { radius: clear ? 14 : 18, offsetX: 0, offsetY: clear ? 4 : 8,
          color: alpha(this.dark ? '#000000' : '#716386', clear ? .025 : .035), blurStyle: 'normal' };
      }
    }
  }
  private surfaceHighlight(id: string = '', depth: number = this.depthFor(id)): GlassShadowPaint | undefined {
    if (id === 'search' || this.bareTipSurface(id)) { return undefined; }
    const opacity: number = Math.min(1, depth);
    switch (this.visualStyle) {
      case 'neumorphism': return { radius: 5, offsetX: -1.5 * depth, offsetY: -1.5 * depth,
        color: alpha('#FFFFFF', (this.dark ? .09 : .26) * opacity), blurStyle: 'outer' };
      case 'clay': return { radius: 3, offsetX: -depth, offsetY: -1.5 * depth,
        color: alpha('#FFFFFF', (this.dark ? .08 : .26) * opacity), blurStyle: 'outer' };
      case 'industrial': return { radius: 0, offsetX: 0, offsetY: -depth,
        color: alpha('#FFFFFF', (this.dark ? .1 : .58) * opacity), blurStyle: 'outer' };
      default: return undefined;
    }
  }
  private modeFor(id: string = ''): string {
    if (this.themeOverridesMaterials()) { return '磨砂'; }
    const m = this.material(id); return m && m.mode !== '跟随主题' ? m.mode : this.mode;
  }
  private materialBlur(id: string = ''): number { return this.material(id)?.blur ?? (this.modeFor(id) === '磨砂' ? 22 : this.modeFor(id) === '超透' ? 1 : 5); }
  private backdropRadius(sigma: number): number {
    // Flutter passes sigma in logical pixels. ArkUI converts its physical
    // radius to sigma with radius * .57735 + .5 for a positive radius.
    const sigmaPx = this.getUIContext().vp2px(sigma);
    return Math.max(0, (sigmaPx - .5) / .57735);
  }
  private gradient(id: string = '', readable: boolean = false): LinearGradientOptions {
    return this.materialGradient(this.material(id), this.modeFor(id), readable);
  }
  private dialogGradient(): LinearGradientOptions {
    const tint = !this.themeOverridesMaterials() && this.canvasBackground === '纯色' ? this.canvasBackgroundColorValue() : this.surface();
    return this.materialGradient(undefined, this.modeFor(), true, tint);
  }
  private materialGradient(m: MaterialChoice | undefined, mode: string, readable: boolean = false,
    tint: string = this.themePalette() ? this.surface() : (m?.color || this.surface())): LinearGradientOptions {
    const opacity = this.themeOverridesMaterials() ? .95 : m ? Math.max(readable ? .8 : 0, m.opacity / 100) : this.glassOpacity / 100;
    if (m || mode === '磨砂') {
      const color = alpha(tint, opacity);
      return { direction: GradientDirection.RightBottom, colors: [[color, 0], [color, .5], [color, 1]] };
    }
    if (mode === '超透') {
      const top = readable ? .86 : this.dark ? .12 : .1, bottom = readable ? .8 : .025;
      return { direction: GradientDirection.RightBottom,
        colors: [[alpha(tint, top), 0], [alpha(tint, (top + bottom) / 2), .5], [alpha(tint, bottom), 1]] };
    }
    return { direction: GradientDirection.RightBottom, colors: [[alpha(tint, readable ? .88 : this.dark ? .4 : .25), 0], [alpha(tint, readable ? .82 : this.dark ? .24 : .09), .5], [alpha(tint, readable ? .88 : this.dark ? .34 : .18), 1]] };
  }
  private glassPaintTarget(id: string): GlassPaint {
    const component = id.startsWith('panel:') ? id.substring('panel:'.length) : '';
    const bare = this.bareTipSurface(component);
    const preview = id === 'preview' ? this.previewMaterial() : undefined;
    const mode = id === 'preview' ? this.previewMode() : this.modeFor(component);
    const depth = id === 'preview' ? this.previewDepth() : this.depthFor(component);
    let gradient: LinearGradientOptions;
    switch (id) {
      case 'dialog': gradient = this.dialogGradient(); break;
      case 'readable': gradient = this.gradient('', true); break;
      case 'preview': gradient = this.materialGradient(preview, mode); break;
      default: {
        if (bare) {
          const color = component === 'corner-tips' ? alpha(this.accent(), .065) : '#00000000';
          gradient = { direction: GradientDirection.RightBottom, colors: [[color, 0], [color, .5], [color, 1]] };
        } else { gradient = this.gradient(component); }
      }
    }
    const shadows: GlassShadowPaint[] = [];
    const light = this.surfaceHighlight(component, depth);
    const shade = this.surfaceShadow(component, this.visualStyle, depth, mode);
    if (light) { shadows.push(light); }
    if (shade) { shadows.push(shade); }
    return { blur: bare ? 0 : preview?.blur ?? this.materialBlur(component), gradient, shadows,
      radius: id === 'preview' ? this.previewRadius() : this.round(20, component),
      relief: reliefFrame(this.visualStyle, depth, this.dark, this.surface()),
      border: bare ? { width: 0, color: '#00000000' } : this.targetGlassBorder(mode),
      liquid: this.hasLiquidRim(component, mode) ? 1 : 0 };
  }
  private captureGlassPaint(): GlassPaintScene {
    const specific = new Map<string, GlassPaint>();
    for (const id of ['dialog', 'readable', 'panel:search', 'panel:footer', 'panel:corner-tips']) {
      specific.set(id, this.glassPaintTarget(id));
    }
    if (this.settingsPage.startsWith('材质 /')) { specific.set('preview', this.glassPaintTarget('preview')); }
    for (const item of this.materials) { specific.set('panel:' + item.id, this.glassPaintTarget('panel:' + item.id)); }
    if (specific.has('panel:summary')) {
      for (const id of summaryMaterialIds) { specific.set('panel:' + id, this.glassPaintTarget('panel:' + id)); }
    }
    return new GlassPaintScene(this.glassPaintTarget('panel:'), specific, this.inputAppearanceTarget());
  }
  private finishGlassPaint(): void {
    this.glassAnimator.cancel();
    this.glassFrom = undefined;
    this.glassTarget = undefined;
    this.glassProgress = 1;
  }
  private animateGlass(update: () => void): void {
    if (!this.liquidMotionEnabled()) { this.finishGlassPaint(); update(); return; }
    const before = this.captureGlassPaint();
    update();
    const target = this.captureGlassPaint();
    if (before.same(target)) { return; }
    this.glassFrom = this.glassFrom && this.glassTarget ? this.glassFrom.blend(this.glassTarget, this.glassProgress) : before;
    this.glassTarget = target;
    this.glassProgress = 0;
    this.glassAnimator.play(this.getUIContext(), (t: number): void => { this.glassProgress = t; },
      (): void => this.finishGlassPaint());
  }
  private glassPaint(id: string = 'panel:'): GlassPaint {
    const t = this.glassProgress;
    if (t < 1 && this.glassFrom && this.glassTarget && this.liquidMotionEnabled() &&
      (id !== 'preview' || this.glassTarget.specific.has(id))) {
      return blendGlassPaint(this.glassFrom.get(id), this.glassTarget.get(id), t);
    }
    return this.glassPaintTarget(id);
  }
  private glassCorner(base: number, paintId: string = 'panel:'): number {
    return base * this.glassPaint(paintId).radius / 20;
  }
  private canConfigureMaterial(id: string): boolean {
    return !this.themeOverridesMaterials() || tipComponentIds.includes(id);
  }
  private beginMaterial(id: string, opener?: string): void {
    if (!this.canConfigureMaterial(id)) { return; }
    const existing = this.materials.find((m: MaterialChoice) => m.id === id);
    const v = existing ? JSON.parse(JSON.stringify(existing)) as MaterialChoice : new MaterialChoice();
    if (!existing) {
      const preset = materialPreset(this.mode, this.glassOpacity);
      v.blur = preset.blur;
      v.opacity = preset.opacity;
      v.follow = this.materialSource(id);
    }
    v.id = id; this.materialDraft = v;
    this.materialBaseline = JSON.stringify(v);
    if (tipComponentIds.includes(id)) { this.loadTipDraft(this.tipTexts); }
    this.openSettings('材质 / ' + this.materialTitle(id), opener);
  }
  private pluginMaterialTitles(): Record<string, string> {
    return {
      'plugin-settings': '插件与服务', 'io:permissions': '网络与文件权限', 'io:ServiceManager': 'API 服务',
      'io:ServiceRunManager': '服务运行', 'io:HttpTaskManager': 'HTTP 任务', 'io:CredentialManager': '凭据',
      'io:EndpointManager': '出站端点', 'io:FileTaskManager': '文件读取与校验', 'io:DirectoryTaskManager': '目录读取',
      'io:FsWatchManager': '目录变化观察', 'plugin-tools': '工作台插件', 'plugin-library': '扩展插件', 'protection-backup': '内容保护'
    };
  }
  private materialTitle(id: string): string {
    if (id.startsWith('card:')) { return this.cards.find((c: CardView) => 'card:' + c.id === id)?.title ?? '卡片'; }
    if (summaryMaterialIds.includes(id)) { return this.t(id.substring('summary:'.length)) + ' · ' + this.t('概览'); }
    if (id === 'corner-tips') { return this.t('侧栏提示'); }
    const pluginTitles = this.pluginMaterialTitles();
    if (Object.keys(pluginTitles).includes(id)) { return this.t(pluginTitles[id]); }
    const ids = ['navigation', 'search', 'hero', 'appearance', 'daily', 'music', 'footer', 'quick-capture', 'summary', 'empty'];
    const names = ['侧边导航', '搜索框', '首页引导', '空间外观', '此刻的小事', '随身听', '底部提示与歌词', '快捷记录', '分区摘要', '没有找到匹配的想法'];
    return this.t(names[ids.indexOf(id)] ?? id);
  }
  private applyMaterial(): void {
    const tipSettings = tipComponentIds.includes(this.materialDraft.id);
    const overrides = this.themeOverridesMaterials();
    if (overrides && !tipSettings) { return; }
    const materialChanged = !overrides && (!tipSettings || this.materialBaseline !== JSON.stringify(this.materialDraft));
    let next = this.materials;
    try {
      if (materialChanged) {
        next = normalizeMaterials(this.previewMaterials());
        if (!canFollow(next, this.materialDraft.id, this.materialDraft.follow)) { throw new Error('Component material cycle'); }
      }
    }
    catch (_) { this.message = '材质无效或形成循环跟随，未应用。'; return; }
    if (tipSettings) {
      if (this.tipChanged || materialChanged) { this.saveTipSettings(next); }
      else { this.popSettings(); }
      return;
    }
    this.animateGlass((): void => { this.materials = next; this.persistAppearance(); });
    this.popSettings();
  }
  private loadTipDraft(texts: TipTexts): void {
    this.tipEpoch++;
    this.tipRevision++;
    this.tipDraft = workspaceTipItems(texts, this.materialDraft.id, this.locale).slice();
    this.tipCaption = texts.caption || this.t('慢一点，也是在向前。');
    this.useDefaultCaption = !texts.caption;
    this.tipChanged = false; this.useDefaultTips = false; this.tipSaveError = ''; this.tipFocused = '';
  }
  private resetTipDraft(): void {
    this.loadTipDraft(new TipTexts());
    this.tipChanged = true; this.useDefaultTips = true;
  }
  private tipSettingsRoute(page: string = this.settingsPage): boolean {
    return page.startsWith('材质 /') && tipComponentIds.includes(this.materialDraft.id);
  }
  private canEditTipDraft(epoch: number = this.tipEpoch): boolean {
    return this.pageAlive && this.foreground && this.settingsOpen && this.tipSettingsRoute() && epoch === this.tipEpoch && !this.materialSaving;
  }
  private tipRow(id: string): number { return this.tipDraft.findIndex((row: TipItem) => row.id === id); }
  private updateTipDraft(rows: TipItem[]): void {
    this.tipRevision++;
    this.tipDraft = rows; this.tipChanged = true; this.useDefaultTips = false; this.tipSaveError = '';
  }
  private editTipText(id: string, text: string, epoch: number): void {
    if (!this.canEditTipDraft(epoch) || this.tipFocused !== id) { return; }
    const value = text.replace(/[\r\n]+/g, ' ');
    if (id === 'caption') {
      if (value === this.tipCaption) { return; }
      this.tipRevision++;
      this.tipCaption = value; this.useDefaultCaption = false; this.tipChanged = true; this.tipSaveError = '';
      return;
    }
    const index = this.tipRow(id);
    if (index < 0 || value === this.tipDraft[index].text) { return; }
    this.updateTipDraft(this.tipDraft.map((item: TipItem): TipItem => {
      return item.id === id ? { id: id, text: value } : item;
    }));
  }
  private addTip(epoch: number): string {
    if (!this.canEditTipDraft(epoch) || this.tipDraft.length >= maxTipItems) { return ''; }
    const row: TipItem = { id: 'daily:' + util.generateRandomUUID(true).replace(/-/g, ''), text: '' };
    this.updateTipDraft([...this.tipDraft, row]);
    return row.id;
  }
  private moveTip(id: string, delta: number, epoch: number): void {
    if (!this.canEditTipDraft(epoch)) { return; }
    const next = moveTipItem(this.tipDraft, id, this.tipRow(id) + delta);
    if (next !== this.tipDraft) { this.updateTipDraft(next); }
  }
  private removeTip(id: string, epoch: number): void {
    if (!this.canEditTipDraft(epoch) || this.tipRow(id) < 0) { return; }
    if (this.tipFocused === id) { this.tipFocused = ''; }
    this.updateTipDraft(this.tipDraft.filter((item: TipItem) => item.id !== id));
  }
  private reorderTip(source: string, target: string, after: boolean, epoch: number, revision: number): void {
    if (!this.canEditTipDraft(epoch) || this.tipRevision !== revision) { return; }
    const rows = moveTipRelative(this.tipDraft, source, target, after);
    if (rows !== this.tipDraft) { this.updateTipDraft(rows); }
  }
  private tipTooLong(): boolean {
    return this.tipChanged && tipTextOverflow(this.tipDraft, this.materialDraft.id === 'daily', this.tipCaption);
  }
  private canApplyTipSettings(): boolean {
    return this.canEditTipDraft() && !this.tipTooLong() && this.appearanceView.state === 'ready' && !this.appearanceView.busy;
  }
  private async saveTipSettings(materials: MaterialChoice[]): Promise<void> {
    if (!this.canApplyTipSettings()) { return; }
    const id = this.materialDraft.id;
    const owner = this.appearanceOwner();
    try {
      const proposed = this.appearanceUiValue();
      proposed.materials = materials;
      if (this.tipChanged) {
        proposed.tipTexts = replaceWorkspaceTips(this.tipTexts, id, this.useDefaultTips ? [] : this.tipDraft,
          this.useDefaultCaption ? '' : this.tipCaption);
        if (id === 'daily') {
          const active = workspaceTipItems(proposed.tipTexts, 'daily', this.locale).map((item: TipItem) => item.id);
          proposed.daily = tipCompletion(this.daily, active);
        }
      }
      const candidate = validateAppearanceCandidate(proposed);
      this.materialSaving = true; this.tipSaveError = '';
      this.appearanceInputRevision++;
      const operation = this.appearanceModel().save(candidate);
      this.appearanceOperation = operation.then((): void => {}, (): void => {});
      const saved = await operation;
      if (!saved || !this.appearanceOwned(owner)) { throw new Error('Tip save was not confirmed'); }
      this.appearanceInputError = '';
      this.applyAppearance(candidate);
      this.popSettings();
    } catch (_) {
      if (this.pageAlive) {
        this.tipSaveError = '保存未确认，编辑内容仍保留。每处最多 100 条、16000 字符。';
      }
    } finally {
      if (this.pageAlive) { this.materialSaving = false; this.refreshAppearanceState(); }
    }
  }
  private setMaterialValue(field: string, value: number, inheritRadius: boolean = false): void {
    if (!this.editingOwnMaterial()) { return; }
    const v = JSON.parse(JSON.stringify(this.materialDraft)) as MaterialChoice;
    if (field === 'blur') { v.blur = value; }
    else if (field === 'opacity') { v.opacity = value; }
    else if (field === 'depth') { v.depth = value; }
    else { v.radius = value; v.inheritRadius = inheritRadius; }
    this.animateGlass((): void => { this.materialDraft = v; });
  }
  private cardAction(c: CardView, action: string, value: string = ''): void {
    if (!this.canChangeCard(c)) { return; }
    const cmd = new Command(); cmd.action = action; cmd.id = c.id; cmd.source = c.source;
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = Date.now().toString();
    if (action === 'stage') { cmd.stage = value; }
    if (action === 'category') {
      cmd.category = value || '进行中';
      cmd.stage = cmd.category === '进行中' ? '计划中' : cmd.category === '实验' ? '待验证' : '待整理';
    }
    this.submit(cmd);
  }
  private canChangeCard(c: CardView): boolean {
    return this.builtinWritable && this.pageAlive && this.ready && !this.editorOpen && !this.busy && !this.draftWorking && !this.draftRetiring &&
      !this.draftRetirementUnknown && !this.attachmentWorking && !this.pasteWorking && !this.dirty && !c.deleted && this.pending.length === 0 &&
      this.cards.find((v: CardView): boolean => v.id === c.id)?.source === c.source;
  }
  private openDetail(c: CardView): void {
    if (!this.pageAlive || this.editorOpen || this.busy || this.pending || this.dirty ||
      this.cards.find((v: CardView): boolean => v.id === c.id)?.source !== c.source) { return; }
    this.rememberWorkbenchFocus();
    if (this.detailId !== c.id) {
      this.detailPluginCard = ''; this.detailOffset = 0; this.editorInputEpoch++; this.bindDetailTasks(c.id);
    }
    this.selected = c.id; this.detailId = c.id; this.message = ''; this.updateMarkdown();
  }
  private closeDetail(afterClose?: () => void): void {
    if (this.busy || !this.detailId) { return; }
    if (this.editorOpenIdentity) { this.releaseEditorRead(this.editorOpenIdentity); }
    const card = this.detailId;
    this.beginStudioExit('detail', () => {
      if (!this.pageAlive || this.busy || this.detailId !== card) { return; }
      this.editorInputEpoch++; this.finishSavedTaskDrag();
      // Losing foreground can invalidate a task reply before it sets a message.
      // Keep the workspace's original-request action reachable after dismissal.
      if (this.pending && !this.message) { this.message = '操作结果尚未确认。请核对原记录，不要重复操作。'; }
      this.detailPluginCard = ''; this.detailId = ''; this.selected = ''; this.updateMarkdown();
      afterClose?.();
    });
  }
  private canAskCodexFromDetail(card: CardView): boolean {
    return this.detailId === card.id && this.detailPluginCard !== card.id && this.foreground && !this.studioClosing &&
      this.codexInitial === null && !!card.source && this.canChangeCard(card);
  }
  private askCodexFromDetail(card: CardView): void {
    if (!this.canAskCodexFromDetail(card)) { return; }
    const id = card.id, source = card.source;
    this.closeDetail((): void => {
      const current = this.cards.find((item: CardView): boolean => item.id === id && item.source === source);
      if (current) { this.showCodex(current); }
    });
  }
  private toggleDetailPlugin(c: CardView): void {
    if (!this.canChangeCard(c) || this.detailId !== c.id) { return; }
    if (this.editorOpenIdentity) { this.releaseEditorRead(this.editorOpenIdentity); }
    const opening = this.detailPluginCard !== c.id;
    if (opening) { this.detailBeforePluginOffset = this.detailOffset; }
    this.detailPluginCard = opening ? c.id : '';
    const mode = this.detailPluginCard;
    const offset = opening ? 0 : this.detailBeforePluginOffset;
    setTimeout(() => {
      if (this.pageAlive && this.detailId === c.id && this.detailPluginCard === mode) {
        this.detailScroller.scrollTo({ xOffset: 0, yOffset: offset });
      }
    }, 16);
  }
  private async refreshPluginCard(cardId: string): Promise<void> {
    const read = new Command(); read.id = cardId;
    const result = await workbench.send(JSON.stringify(read));
    if (!result.ok) { throw new Error('PluginCardRefreshFailed'); }
    if (!this.pageAlive) { return; }
    this.setWorkspaceCards(this.workspaceReplyCards(result, cardId));
    this.workspaceConditionsChanged();
  }
  private deleteCard(c: CardView): void {
    if (!this.canChangeCard(c)) { return; }
    this.getUIContext().showAlertDialog({ title: this.t('移入回收站'),
      message: this.t('删除“{title}”？删除后 8 秒内可撤销。').replace('{title}', (): string => c.title),
      primaryButton: { value: this.t('取消'), action: () => {} }, secondaryButton: { value: this.t('移入回收站'), action: () => {
        if (this.canChangeCard(c)) { this.cardAction(c, 'delete'); }
      } } });
  }
  private copyCard(c: CardView, library: string, detailEpoch?: number): void {
    if (!this.pageAlive || !this.ready || this.libraryScope !== library) { return; }
    if (detailEpoch === undefined) {
      // The menu already checked its section and query. A list card need not be selected.
      if (!this.workbenchShortcutAvailable()) { return; }
    } else if (!this.canSelectDetailText() || this.attachmentPreviewClosing || this.selectFieldMenu ||
      this.workbenchMenuOpen() || this.detailId !== c.id || this.selected !== c.id || this.editorInputEpoch !== detailEpoch) { return; }
    const card = this.cards.find((value: CardView): boolean => value.id === c.id);
    if (!card || card.source !== c.source || card.revision !== c.revision || card.deleted !== c.deleted ||
      card.title !== c.title || card.description !== c.description) { return; }
    this.message = this.t(writeLocalPlainText(card.title + '\n\n' + card.description) ? '已复制卡片文字' : '卡片文字未能复制，请重试。');
  }
  private hasVersionedTasks(c: CardView): boolean {
    // Legacy denotes migration origin, not necessarily the current storage format.
    if (c.content_kind === 'legacy') { return c.format_version === 2; }
    return c.content_kind === 'v2' && (c.format_version === undefined || c.format_version === 2);
  }
  private taskCardComplete(c: CardView): boolean {
    return this.currentEditorCardComplete(c) && c.id.length > 0 && new Set<string>(c.tasks.map((task: TaskView): string => task.id)).size === c.tasks.length &&
      c.tasks.every((task: TaskView): boolean => [0, 1, 2].includes(task.completion));
  }
  private sameTaskRows(left: TaskView[], right: TaskView[]): boolean {
    return left.length === right.length && left.every((task: TaskView, index: number): boolean =>
      task.id === right[index].id && task.text === right[index].text && task.completion === right[index].completion);
  }
  private taskCardCurrent(c: CardView, owner: string, epoch: number): boolean {
    if (!this.pageAlive || !this.foreground || epoch !== this.editorInputEpoch || this.selected !== c.id || c.deleted || !this.hasVersionedTasks(c) ||
      !this.taskCardComplete(c)) { return false; }
    const candidates = this.cards.filter((value: CardView): boolean => value.id === c.id);
    if (candidates.length !== 1) { return false; }
    const actual = candidates[0];
    if (!this.taskCardComplete(actual) || !this.hasVersionedTasks(actual) || actual.content_kind !== c.content_kind ||
      actual.source !== c.source || actual.revision !== c.revision || actual.deleted ||
      actual.category !== c.category || actual.stage !== c.stage || !this.sameTaskRows(c.tasks, actual.tasks)) { return false; }
    return owner ? this.editorOpen && this.ownsEditorView(owner) : !this.editorOpen && this.detailId === c.id && this.studioClosing !== 'detail';
  }
  private taskContextCurrent(c: CardView, task: TaskView, owner: string, epoch: number): boolean {
    if (!this.taskCardCurrent(c, owner, epoch)) { return false; }
    const rendered = c.tasks.find((value: TaskView): boolean => value.id === task.id);
    return !!rendered && rendered.completion === task.completion && rendered.text === task.text;
  }
  private taskWriteReady(c: CardView, owner: string, renameId: string = '', adding: boolean = false): boolean {
    return !this.businessWorking && !this.businessPending() &&
      !this.rawFork && !this.rawForkWorking && !this.editorBoundary && !this.fieldValidationWorking &&
      !this.draftRetiring && !this.draftRetirementUnknown && !this.draftRestoreInput && this.taskEditId === renameId &&
      !this.draftCaptureIncomplete && !this.editorDraft?.unknown && !this.draftConflict &&
      (!owner || !!this.editorDraft && !this.editorDraft.disposed && !this.editorDraft.conflicted && !this.editorDraft.writesPaused &&
        this.draftRetiredIdentity !== this.editorDraft.scope.draft_id) &&
      (owner ? this.canEditTasks(renameId, adding) : this.canChangeCard(c));
  }
  private canTaskAction(c: CardView, task: TaskView, owner: string, epoch: number): boolean {
    return (owner !== '' || !this.detailTaskRename) && this.taskContextCurrent(c, task, owner, epoch) && this.taskWriteReady(c, owner);
  }
  private canSubmitTask(cmd: Command, c: CardView, owner: string, epoch: number, detailInput?: DetailTaskInput): boolean {
    const renameId = owner && cmd.action === 'task_rename' ? cmd.task_id : '';
    return cmd.id === c.id && cmd.source === c.source && this.taskCardCurrent(c, owner, epoch) &&
      this.taskWriteReady(c, owner, renameId, cmd.action === 'task_add') &&
      (detailInput ? !owner && this.detailTaskInputCurrent(detailInput, cmd) : (owner !== '' || !this.detailTaskRename)) &&
      this.taskExpectedRows(c, cmd) !== undefined;
  }
  private taskStages(category: string): string[] {
    return category === '进行中' ? ['计划中', '推进中', '已完成'] : category === '实验' ? ['待验证', '验证中', '已记录'] : ['待整理', '已整理'];
  }
  private stageOptions(category: string): StyledSelectOption[] {
    return this.taskStages(category).map((stage: string): StyledSelectOption => ({ value: this.t(stage), optionKey: stage }));
  }
  private chooseCardStage(c: CardView, index: number): void {
    const stage = this.taskStages(c.category)[index];
    if (stage && stage !== c.stage) { this.cardAction(c, 'stage', stage); }
  }
  private cardStageItems(c: CardView): MenuElement[] {
    return this.taskStages(c.category).map((stage: string, index: number): MenuElement =>
      this.menuItem(stage, () => this.canChangeCard(c), () => this.chooseCardStage(c, index)));
  }
  private taskExpectedRows(c: CardView, cmd: Command): TaskView[] | undefined {
    const rows = c.tasks;
    const target = rows.find((task: TaskView): boolean => task.id === cmd.task_id);
    switch (cmd.action) {
      case 'task_add':
        if (target || !cmd.task_id || !cmd.text.trim() || rows.length >= 128) { return undefined; }
        return [...rows, { id: cmd.task_id, text: cmd.text, completion: 0 }];
      case 'task_rename':
        if (!target || !cmd.text.trim()) { return undefined; }
        return rows.map((task: TaskView): TaskView => task === target ? { id: task.id, text: cmd.text, completion: task.completion } : task);
      case 'task_toggle':
        if (!target || typeof cmd.flag !== 'boolean') { return undefined; }
        return rows.map((task: TaskView): TaskView => task === target ? { id: task.id, text: task.text, completion: cmd.flag ? 1 : 0 } : task);
      case 'task_remove':
        return target ? rows.filter((task: TaskView): boolean => task.id !== cmd.task_id) : undefined;
      case 'task_reorder':
        if (cmd.order.length !== rows.length || new Set<string>(cmd.order).size !== rows.length ||
          !cmd.order.every((id: string): boolean => rows.some((task: TaskView): boolean => task.id === id))) { return undefined; }
        return cmd.order.map((id: string): TaskView => rows.find((task: TaskView): boolean => task.id === id)!);
      case 'task_complete_all':
        return this.taskStages(c.category).includes(cmd.stage) ? rows.map((task: TaskView): TaskView => ({ id: task.id, text: task.text, completion: 1 })) : undefined;
      case 'stage':
        return this.taskStages(c.category).includes(cmd.stage) ? rows : undefined;
      default: return undefined;
    }
  }
  private async taskAction(c: CardView, task: TaskView, complete: boolean | undefined, owner: string, epoch: number): Promise<void> {
    if (!this.canTaskAction(c, task, owner, epoch)) { return; }
    if (complete === undefined && task.completion === 2) { this.message = this.t('旧版同名待办的完成状态无法确定，请分别确认。'); return; }
    if (complete !== undefined && typeof complete !== 'boolean') { return; }
    const cmd = new Command(); cmd.action = 'task_toggle'; cmd.id = c.id; cmd.source = c.source; cmd.task_id = task.id;
    cmd.flag = complete === undefined ? task.completion === 0 : complete;
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = Date.now().toString();
    await this.submit(cmd, undefined, c, owner, epoch);
  }
  private detailTask(c: CardView, task: TaskView, epoch: number): Promise<void> {
    return this.taskAction(c, task, undefined, '', epoch);
  }
  private taskNoCommit(reply: Reply): boolean {
    return reply.ok === false && typeof reply.error === 'string' && reply.error.length > 0 &&
      reply.effect === 'not_committed' && reply.receipt_revision === '';
  }
  private taskReplyCurrent(original: string, target: string, owner: string, selected: string, detail: string, open: boolean,
    draft: EditorDraftCoordinator | undefined, identity: string, epoch: number | undefined): boolean {
    return this.pageAlive && this.foreground && this.pending === original && this.selected === selected && this.detailId === detail &&
      this.editorOpen === open && this.editorDraft === draft && this.attachmentEditorIdentity === identity &&
      (epoch === undefined || this.editorInputEpoch === epoch) &&
      (!selected || selected === target) && (!detail || detail === target) && (!open || selected === target) &&
      (!open || this.ownsEditorView(owner));
  }
  private taskRevisionLess(left: string, right: string): boolean {
    return left.length < right.length || left.length === right.length && left < right;
  }
  private taskReceipt(cmd: Command, reply: Reply): boolean {
    const original = this.submittedTaskCard;
    if (!original || !this.taskCardComplete(original) || !this.hasVersionedTasks(original) || cmd.id !== original.id || cmd.source !== original.source ||
      reply.ok !== true || reply.error !== '' || reply.effect !== 'committed' || typeof reply.receipt_revision !== 'string' ||
      !validGeneration(reply.receipt_revision) || reply.receipt_revision === '0' || !Array.isArray(reply.cards) ||
      !reply.cards.every((card: CardView): boolean => this.taskCardComplete(card)) ||
      new Set<string>(reply.cards.map((card: CardView): string => card.id)).size !== reply.cards.length) { return false; }
    const current = reply.cards.find((card: CardView): boolean => card.id === cmd.id);
    const expected = this.taskExpectedRows(original, cmd);
    if (!expected || !current || !this.hasVersionedTasks(current) || current.content_kind !== original.content_kind || current.source === original.source ||
      !this.taskRevisionLess(original.revision, reply.receipt_revision) || this.taskRevisionLess(current.revision, reply.receipt_revision)) { return false; }
    // Core's receipt may be historical while self.cards() is the latest view.
    // Accept that view as returned, including a removed task or later decision.
    if (current.revision !== reply.receipt_revision) { return true; }
    const stage = cmd.action === 'stage' || cmd.action === 'task_complete_all' ? cmd.stage : original.stage;
    return !current.deleted && current.category === original.category && current.stage === stage && this.sameTaskRows(current.tasks, expected);
  }
  private async continueTaskDraft(draft: EditorDraftCoordinator, owner: string, before: CardView, command: Command,
    receipt: string): Promise<void> {
    const after = this.current(), scope = draft.scope;
    if (this.editorDraft !== draft || !this.ownsEditorView(owner) || !after || after.id !== before.id ||
      scope.card_id !== before.id || scope.source !== before.source || scope.source_revision !== before.revision ||
      after.revision !== receipt || after.revision !== nextGeneration(before.revision) ||
      after.title !== before.title || after.description !== before.description || after.hypothesis !== before.hypothesis ||
      after.conclusion !== before.conclusion || after.favorite !== before.favorite || after.deleted_at !== before.deleted_at ||
      JSON.stringify(after.assets) !== JSON.stringify(before.assets)) { return; }
    if (this.editorValues.stage === before.stage && after.stage !== before.stage) {
      this.editorValues.stage = after.stage; draft.update(copyValues(this.editorValues));
    }
    try {
      await draft.followTask(after.revision, after.source, command.operation);
      if (this.editorDraft === draft && this.ownsEditorView(owner)) { this.draftSource = draft.scope.source; }
    } catch (_) {
      // The task receipt is already accepted. An uncertain draft reply is
      // reconciled through the draft writer's original frozen request.
    }
  }
  private bindDetailTasks(cardId: string): void {
    const previous = this.detailTaskCard === cardId ? this.detailTaskAdd : undefined;
    const rename = this.detailTaskCard === cardId ? this.detailTaskRename : undefined;
    this.detailTaskStage = '';
    this.detailTaskCard = cardId;
    this.detailTaskAdd = { incarnation: ++this.detailTaskIncarnation, taskId: '', source: '', text: previous?.text ?? '', composing: false };
    this.detailTaskRename = rename ? { incarnation: ++this.detailTaskIncarnation, taskId: rename.taskId, source: rename.source,
      text: rename.text, composing: false } : undefined;
  }
  private detailTaskReady(c: CardView, epoch: number): boolean {
    return !this.detailTaskRename && this.taskCardCurrent(c, '', epoch) && this.taskWriteReady(c, '');
  }
  private beginDetailTaskRename(c: CardView, task: TaskView, epoch: number): void {
    if (!this.canTaskAction(c, task, '', epoch)) { return; }
    const incarnation = ++this.detailTaskIncarnation;
    this.taskRenameFocus = incarnation.toString();
    this.taskRenameFocused = false; this.message = '';
    this.detailTaskRename = { incarnation, taskId: task.id, source: c.source, text: task.text, composing: false };
  }
  private activeTaskRenameToken(): string {
    if (this.editorOpen) { return this.taskEditId ? this.taskRenameOwner : ''; }
    return this.detailId && this.detailTaskRename ? this.detailTaskRename.incarnation.toString() : '';
  }
  private editorTaskRenameEditable(owner: string, token: string): boolean {
    return this.ownsEditorView(owner) && this.activeTaskRenameToken() === token &&
      this.current()?.source === this.taskRenameSource && !this.busy && !this.pending && !this.attachmentWorking && !this.pasteWorking;
  }
  private canSaveEditorTaskRename(owner: string, token: string): boolean {
    const task = this.current()?.tasks.find((row: TaskView): boolean => row.id === this.taskEditId);
    const text = this.taskRenameText.trim();
    return !!task && this.editorTaskRenameEditable(owner, token) && this.canEditTasks(task.id) &&
      !!text && text !== task.text && this.taskRenameValue.composing_start === -1 &&
      this.taskRenameValue.composing_end === -1 && this.inputReadyFor('task_rename');
  }
  private saveEditorTaskRename(owner: string, token: string): void {
    if (this.canSaveEditorTaskRename(owner, token)) {
      this.mutate('task_rename', this.current()?.tasks.find((row: TaskView): boolean => row.id === this.taskEditId));
    }
  }
  private finishEditorTaskRename(): void {
    const task = this.taskEditId;
    this.taskEditId = ''; this.taskRenameText = ''; this.taskRenameSource = '';
    this.restoreTaskRenameFocus(task, this.editorViewOwner);
  }
  private cancelTaskRename(token: string = this.activeTaskRenameToken()): void {
    if (!token || token !== this.activeTaskRenameToken() || this.busy || this.pending) { return; }
    if (this.editorOpen) { this.finishEditorTaskRename(); }
    else if (this.detailTaskRename) {
      const task = this.detailTaskRename.taskId;
      this.detailTaskRename = undefined;
      this.restoreTaskRenameFocus(task, '');
    }
  }
  private restoreTaskRenameFocus(task: string, owner: string): void {
    const card = this.current()?.id;
    const route: StudioDialogKind = owner ? 'editor' : 'detail';
    this.taskRenameFocused = false; this.taskRenameFocus = '';
    this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
      if (!this.pageAlive || !this.foreground || this.topStudioDialog() !== route || this.studioClosing ||
        this.current()?.id !== card || (owner ? !this.ownsEditorView(owner) : this.detailId !== card)) { return; }
      try { this.getUIContext().getFocusController().requestFocus((owner ? 'editor-task-rename:' : 'detail-task-rename:') + task); }
      catch (_) { /* The task row may have moved outside the viewport. */ }
    }));
  }
  private focusTaskRename(field: string, token: string, admitted: () => boolean): void {
    if (this.taskRenameFocus !== token) { return; }
    setTimeout((): void => {
      if (this.taskRenameFocus !== token) { return; }
      this.taskRenameFocus = '';
      if (!this.foreground || !admitted()) { return; }
      try { this.getUIContext().getFocusController().requestFocus(field); }
      catch (_) { /* The rename field can be closed before focus is granted. */ }
    }, 16);
  }
  private detailTaskTextChanged(cardId: string, input: DetailTaskInput, text: string, preview?: PreviewText): void {
    const active = input.taskId ? this.detailTaskRename : this.detailTaskAdd;
    if (!active || !this.pageAlive || !this.foreground || this.editorOpen || this.studioClosing === 'detail' ||
      this.detailId !== cardId || this.detailTaskCard !== cardId || input.incarnation !== active.incarnation) { return; }
    const composing = (preview?.value ?? '').length > 0;
    if (active.text === text && active.composing === composing) { return; }
    const next: DetailTaskInput = { incarnation: active.incarnation, taskId: active.taskId, source: active.source, text, composing };
    if (active.taskId) { this.detailTaskRename = next; } else { this.detailTaskAdd = next; }
  }
  private detailTaskInputCurrent(input: DetailTaskInput, cmd: Command): boolean {
    return this.detailTaskCard === cmd.id && !input.composing && input.text.trim() === cmd.text &&
      (input.taskId ? cmd.action === 'task_rename' && this.detailTaskRename === input && cmd.task_id === input.taskId && cmd.source === input.source :
        cmd.action === 'task_add' && this.detailTaskAdd === input && !this.detailTaskRename);
  }
  private finishDetailTaskInput(input: DetailTaskInput): void {
    if (!input.taskId && this.detailTaskAdd === input) {
      this.detailTaskAdd = { incarnation: ++this.detailTaskIncarnation, taskId: '', source: '', text: '', composing: false };
    } else if (input.taskId && this.detailTaskRename === input) {
      this.detailTaskRename = undefined; this.restoreTaskRenameFocus(input.taskId, '');
    }
  }
  private taskCommandForCard(c: CardView, action: string): Command {
    const cmd = new Command(); cmd.action = action; cmd.id = c.id; cmd.source = c.source;
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = Date.now().toString();
    return cmd;
  }
  private async submitDetailTaskText(c: CardView, captured: DetailTaskInput, epoch: number): Promise<void> {
    const input = this.activeDetailTaskInput(captured);
    if (!input || !this.detailTaskCanSave(c, captured, epoch)) { return; }
    const cmd = this.taskCommandForCard(c, input.taskId ? 'task_rename' : 'task_add');
    cmd.task_id = input.taskId || util.generateRandomUUID(true); cmd.text = input.text.trim();
    await this.submit(cmd, undefined, c, '', epoch, input);
  }
  private detailTaskStageValue(c: CardView): string {
    return this.detailTaskCard === c.id && this.taskStages(c.category).includes(this.detailTaskStage) ? this.detailTaskStage : c.stage;
  }
  private chooseDetailTaskStage(c: CardView, epoch: number, stage: string): void {
    if (this.detailTaskReady(c, epoch) && this.taskStages(c.category).includes(stage)) {
      this.detailTaskStage = stage === c.stage ? '' : stage;
    }
  }
  private async saveDetailTaskStage(c: CardView, epoch: number): Promise<void> {
    const stage = this.detailTaskStageValue(c);
    if (!this.detailTaskReady(c, epoch) || stage === c.stage) { return; }
    const cmd = this.taskCommandForCard(c, 'stage'); cmd.stage = stage;
    await this.submit(cmd, undefined, c, '', epoch);
  }
  private openTaskConfirmation(c: CardView, owner: string, epoch: number, task?: TaskView): void {
    if (this.studioClosing || this.topStudioDialog() !== (owner ? 'editor' : 'detail') ||
      task && !this.taskContextCurrent(c, task, owner, epoch)) { return; }
    const cmd = this.taskCommandForCard(c, task ? 'task_remove' : 'task_complete_all');
    cmd.task_id = task?.id ?? '';
    cmd.stage = task ? '' : owner ? c.stage : this.detailTaskStageValue(c);
    if (this.canSubmitTask(cmd, c, owner, epoch)) {
      this.taskConfirmation = { command: cmd, card: c, owner, epoch, taskText: task?.text ?? '' };
    }
  }
  private taskConfirmationMessage(request: TaskConfirmation): string {
    if (request.command.action === 'task_remove') {
      return this.t('删除待办“{task}”？').replace('{task}', (): string => request.taskText);
    }
    return this.t('将所有待办标为完成，并将阶段设为“{stage}”？')
      .replace('{stage}', (): string => this.t(request.command.stage));
  }
  private canConfirmTaskChange(request: TaskConfirmation): boolean {
    return this.taskConfirmation === request && this.topStudioDialog() === 'task-confirmation' &&
      this.canSubmitTask(request.command, request.card, request.owner, request.epoch) &&
      (request.owner !== '' || request.command.action === 'task_remove' ||
        this.detailTaskStageValue(request.card) === request.command.stage);
  }
  private taskConfirmationKey(event: KeyEvent, request: TaskConfirmation, fromAccept: boolean): boolean {
    const activate = event.keyCode === KeyCode.KEYCODE_ENTER || event.keyCode === KeyCode.KEYCODE_NUMPAD_ENTER ||
      event.keyCode === KeyCode.KEYCODE_SPACE;
    if ((!activate && event.keyCode !== KeyCode.KEYCODE_TAB) || this.taskConfirmation !== request ||
      this.topStudioDialog() !== 'task-confirmation') { return false; }
    if (event.type === KeyType.Down && !this.studioClosing) {
      if (activate) { this.finishTaskConfirmation(request, fromAccept); return true; }
      const target = fromAccept || !this.canConfirmTaskChange(request) ? 'task-confirmation-cancel' : 'task-confirmation-accept';
      try { this.getUIContext().getFocusController().requestFocus(target); }
      catch (_) { /* The modal can leave the viewport before the key is handled. */ }
    }
    return true;
  }
  private finishTaskConfirmation(request: TaskConfirmation | undefined, confirm: boolean): void {
    if (!request || this.taskConfirmation !== request || this.studioClosing || this.topStudioDialog() !== 'task-confirmation') { return; }
    this.beginStudioExit('task-confirmation', (): void => { this.applyTaskConfirmation(request, confirm); });
  }
  private async applyTaskConfirmation(request: TaskConfirmation, confirm: boolean): Promise<void> {
    if (this.taskConfirmation !== request) { return; }
    const submit = confirm && this.canConfirmTaskChange(request);
    this.taskConfirmation = undefined;
    if (submit) { await this.submit(request.command, undefined, request.card, request.owner, request.epoch); }
    if (!this.pageAlive || !this.foreground) { return; }
    const taskId = request.command.task_id;
    const prefix = request.owner ? 'editor' : 'detail';
    let focusId = prefix + '-task-complete-all';
    if (taskId) {
      focusId = this.current()?.tasks.some((task: TaskView): boolean => task.id === taskId)
        ? prefix + '-task-remove:' + taskId : request.owner ? 'draft-todos' : 'detail-task-add-input';
    }
    const epoch = this.editorInputEpoch;
    this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
      if (!this.pageAlive || !this.foreground || this.studioClosing || this.topStudioDialog() !== prefix ||
        this.editorInputEpoch !== epoch || this.current()?.id !== request.card.id || request.owner && !this.ownsEditorView(request.owner)) { return; }
      try { this.getUIContext().getFocusController().requestFocus(focusId); }
      catch (_) { /* A changed card or viewport can remove the original control. */ }
    }));
  }
  private async submitTaskOrder(c: CardView, order: string[], owner: string, epoch: number): Promise<void> {
    if (order.every((id: string, index: number): boolean => id === c.tasks[index]?.id)) { return; }
    const cmd = this.taskCommandForCard(c, 'task_reorder'); cmd.order = order;
    await this.submit(cmd, undefined, c, owner, epoch);
  }
  private copyTask(c: CardView, task: TaskView, owner: string, epoch: number): void {
    if (!this.taskMenuCurrent(c, task, owner, epoch)) { return; }
    if (!writeLocalPlainText(task.text)) { this.message = this.t('复制失败'); }
  }
  private renderedTaskEpoch(owner: string, epoch: number): number {
    // The live editor can receive a caret event after the task row mounts.
    return owner ? this.editorInputEpoch : epoch;
  }
  private taskMenuAnchor(c: CardView, task: TaskView, owner: string): string {
    return 'saved-task:' + JSON.stringify([owner, c.id, c.revision, task.id]);
  }
  private taskMenuCurrent(c: CardView, task: TaskView, owner: string, epoch: number): boolean {
    return !this.studioClosing && !this.attachmentPreviewClosing && !this.selectFieldMenu && !this.savedTaskDrag &&
      this.topStudioDialog() === (owner ? 'editor' : 'detail') && this.taskContextCurrent(c, task, owner, epoch);
  }
  private showTaskMenu(event: KeyEvent, c: CardView, task: TaskView, owner: string, epoch: number): boolean {
    return this.contextMenuKey(event) && this.openSavedTaskMenu(c, task, owner, epoch);
  }
  private openSavedTaskMenu(c: CardView, task: TaskView, owner: string, epoch: number): boolean {
    if (this.keyboardMenuAnchor || !this.taskMenuCurrent(c, task, owner, this.renderedTaskEpoch(owner, epoch))) { return false; }
    this.keyboardMenuAnchor = this.taskMenuAnchor(c, task, owner);
    return true;
  }
  private taskMenu(c: CardView, task: TaskView, owner: string, epoch: number, liveEditorInput: boolean = false): ActionMenuEntry[] {
    if (!this.hasVersionedTasks(c) || c.deleted) { return []; }
    const library = this.libraryScope;
    const inputEpoch = (): number => liveEditorInput ? this.renderedTaskEpoch(owner, epoch) : epoch;
    const current = (): boolean => this.libraryScope === library && this.taskMenuCurrent(c, task, owner, inputEpoch()) &&
      (!this.keyboardMenuAnchor || this.keyboardMenuAnchor === this.taskMenuAnchor(c, task, owner));
    // Compare the full card only once per menu build, then recheck at selection time.
    const present = current(), writable = present && this.taskWriteReady(c, owner);
    const option = (label: string, glyph: number, run: () => void, available: boolean = true, copy: boolean = false): ActionMenuEntry => {
      const enabled = available && (copy ? present : writable);
      return { value: this.t(label), glyph, enabled, action: (): void => {
        if (enabled && current() && (copy || this.taskWriteReady(c, owner))) {
          this.keyboardMenuDismissed(this.taskMenuAnchor(c, task, owner));
          run();
        }
      } };
    };
    const items: ActionMenuEntry[] = [];
    if (task.completion === 2 || task.completion === 0) {
      items.push(option('确认已完成', 0xe15a, (): void => { this.taskAction(c, task, true, owner, inputEpoch()); }));
    }
    if (task.completion === 2 || task.completion === 1) {
      items.push(option('确认未完成', 0xef53, (): void => { this.taskAction(c, task, false, owner, inputEpoch()); }));
    }
    items.push(option('重命名', 0xf00d, (): void => this.openTaskRename(c, task, owner, inputEpoch())));
    items.push(option('复制', 0xef7f, (): void => { this.copyTask(c, task, owner, inputEpoch()); }, true, true));
    items.push(option('上移', 0xe0a0, (): void => this.moveSelectedTask(c, task, owner, inputEpoch(), -1), c.tasks[0]?.id !== task.id));
    items.push(option('下移', 0xe097, (): void => this.moveSelectedTask(c, task, owner, inputEpoch(), 1),
      c.tasks[c.tasks.length - 1]?.id !== task.id));
    items.push(option('删除', 0xe1bb, (): void => this.removeSelectedTask(c, task, owner, inputEpoch())));
    return items;
  }
  private openTaskRename(c: CardView, task: TaskView, owner: string, epoch: number): void {
    if (!this.canTaskAction(c, task, owner, epoch)) { return; }
    if (owner) { this.renameTask(task); } else { this.beginDetailTaskRename(c, task, epoch); }
  }
  private moveSelectedTask(c: CardView, task: TaskView, owner: string, epoch: number, delta: number): void {
    if (!this.canTaskAction(c, task, owner, epoch)) { return; }
    const order = c.tasks.map((row: TaskView): string => row.id);
    const index = order.indexOf(task.id), destination = index + delta;
    if (index < 0 || destination < 0 || destination >= order.length) { return; }
    order.splice(index, 1); order.splice(destination, 0, task.id);
    this.submitTaskOrder(c, order, owner, epoch);
  }
  private removeSelectedTask(c: CardView, task: TaskView, owner: string, epoch: number): void {
    this.openTaskConfirmation(c, owner, epoch, task);
  }
  private startSavedTaskDrag(c: CardView, task: TaskView, owner: string): DragItemInfo {
    this.finishSavedTaskDrag();
    // A selection callback can run after this row is built. The drag owns
    // the exact current editor and card revision from the start of the gesture.
    const epoch = this.editorInputEpoch;
    if (c.tasks.length < 2 || !this.canTaskAction(c, task, owner, epoch)) { return {}; }
    const nonce = util.generateRandomUUID(true);
    this.savedTaskDrag = { card: c, task, owner, epoch, nonce };
    return { extraInfo: nonce, builder: (): void => { this.DragPreview(task.text); } };
  }
  private ownsSavedTaskDrag(held: SavedTaskDrag): boolean {
    return this.savedTaskDrag === held && this.canTaskAction(held.card, held.task, held.owner, held.epoch);
  }
  private matchingSavedTaskDrag(owner: string, extra: string | undefined): SavedTaskDrag | undefined {
    const held = this.savedTaskDrag;
    return held && held.owner === owner && dragPayloadMatches(extra, held.nonce) && this.ownsSavedTaskDrag(held)
      ? held : undefined;
  }
  private savedTaskRowId(task: TaskView, owner: string): string { return (owner ? 'editor-task-row:' : 'detail-task-row:') + task.id; }
  private savedTaskViewport(owner: string): string { return owner ? 'editor-scroll' : 'detail-scroll'; }
  private rememberSavedTaskRow(id: string, visible: boolean): void {
    if (visible) { this.visibleSavedTaskRows.add(id); }
    else { this.visibleSavedTaskRows.delete(id); }
  }
  private savedTaskInsertionAt(held: SavedTaskDrag, point: CardDragPoint,
    viewport: CardDragBounds | undefined): DragInsertion | undefined {
    if (!viewport || !cardDropSide(point, viewport)) { return undefined; }
    for (const task of held.card.tasks) {
      const id = this.savedTaskRowId(task, held.owner);
      if (task.id === held.task.id || !this.visibleSavedTaskRows.has(id)) { continue; }
      const bounds = this.dragBounds(id);
      const side = bounds ? cardDropSide(point, bounds) : undefined;
      if (side) { return { target: task.id, side }; }
    }
    return undefined;
  }
  private showSavedTaskInsertion(insertion: DragInsertion | undefined): void {
    if (this.savedTaskInsertion?.target !== insertion?.target || this.savedTaskInsertion?.side !== insertion?.side) {
      this.savedTaskInsertion = insertion;
    }
  }
  private hoverSavedTasks(owner: string, event: DragEvent, extra: string | undefined): void {
    if (!this.savedTaskDrag) { return; }
    const held = this.matchingSavedTaskDrag(owner, extra);
    if (!held) { event.setResult(DragResult.DROP_DISABLED); return; }
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    held.point = point;
    const viewport = this.dragBounds(this.savedTaskViewport(owner));
    const insertion = this.savedTaskInsertionAt(held, point, viewport);
    this.showSavedTaskInsertion(insertion);
    // Keep the scroll viewport eligible while rows move under the pointer.
    // The drop handler validates the current row and rejects gaps.
    event.setResult(DragResult.DROP_ENABLED);
    event.dragBehavior = DragBehavior.MOVE;
    if (viewport && cardDragScrollDelta(point, viewport) && this.savedTaskDragTimer === -1) {
      this.savedTaskDragTimer = setInterval((): void => this.scrollHeldTask(held), 16);
    }
  }
  private scrollHeldTask(held: SavedTaskDrag): void {
    if (this.savedTaskDrag !== held) { return; }
    if (!this.ownsSavedTaskDrag(held)) { this.finishSavedTaskDrag(); return; }
    const scroller = held.owner ? this.editorScroller : this.detailScroller;
    if (!this.scrollAtDragEdge(held.point, this.savedTaskViewport(held.owner), scroller)) { this.stopSavedTaskDragScroll(); }
  }
  private savedTasksScrolled(owner: string): void {
    const held = this.savedTaskDrag;
    if (held?.owner !== owner) { return; }
    if (!this.ownsSavedTaskDrag(held)) { this.finishSavedTaskDrag(); return; }
    if (held.point) {
      this.showSavedTaskInsertion(this.savedTaskInsertionAt(held, held.point, this.dragBounds(this.savedTaskViewport(owner))));
    }
  }
  private dropSavedTasks(owner: string, event: DragEvent, extra: string | undefined): void {
    if (!this.savedTaskDrag) { return; }
    const held = this.matchingSavedTaskDrag(owner, extra);
    if (!held) { event.setResult(DragResult.DRAG_FAILED); return; }
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    const insertion = this.savedTaskInsertionAt(held, point, this.dragBounds(this.savedTaskViewport(owner)));
    event.setResult(insertion ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
    this.finishSavedTaskDrag();
    if (insertion) {
      const order = held.card.tasks.map((task: TaskView): string => task.id);
      this.submitTaskOrder(held.card, moveRelative(order, held.task.id, insertion.target, insertion.side === 'after'), owner, held.epoch);
    }
  }
  private stopSavedTaskDragScroll(): void {
    if (this.savedTaskDragTimer !== -1) { clearInterval(this.savedTaskDragTimer); this.savedTaskDragTimer = -1; }
  }
  private leaveSavedTaskViewport(owner: string): void {
    const held = this.savedTaskDrag;
    if (held?.owner !== owner) { return; }
    held.point = undefined;
    this.showSavedTaskInsertion(undefined);
    this.stopSavedTaskDragScroll();
  }
  private finishSavedTaskDrag(): void {
    if (!this.savedTaskDrag) { return; }
    this.leaveSavedTaskViewport(this.savedTaskDrag.owner);
    this.savedTaskDrag = undefined;
  }
  private detailTaskInputEnabled(c: CardView, input: DetailTaskInput, epoch: number): boolean {
    return this.taskCardCurrent(c, '', epoch) && this.taskWriteReady(c, '') &&
      (input.taskId ? input.source === c.source && this.detailTaskRename?.incarnation === input.incarnation :
        !this.detailTaskRename && this.detailTaskAdd?.incarnation === input.incarnation && c.tasks.length < 128);
  }
  private activeDetailTaskInput(input: DetailTaskInput): DetailTaskInput | undefined {
    const active = input.taskId ? this.detailTaskRename : this.detailTaskAdd;
    return active?.incarnation === input.incarnation ? active : undefined;
  }
  private detailTaskCanSave(c: CardView, input: DetailTaskInput, epoch: number): boolean {
    const active = this.activeDetailTaskInput(input);
    if (!active || active.composing || !active.text.trim() || !this.detailTaskInputEnabled(c, input, epoch)) { return false; }
    return !input.taskId || c.tasks.some((task: TaskView): boolean => task.id === input.taskId && task.text !== active.text.trim());
  }
  private taskProgress(c: CardView): string {
    const done = c.tasks.filter((task: TaskView): boolean => task.completion === 1).length;
    const unknown = c.tasks.filter((task: TaskView): boolean => task.completion === 2).length;
    return this.t('已完成 {complete} · 未完成 {incomplete} · 待确认 {ambiguous}')
      .replace('{complete}', done.toString()).replace('{incomplete}', (c.tasks.length - done - unknown).toString()).replace('{ambiguous}', unknown.toString());
  }
  private savedTaskControlId(owner: string, action: string, taskId: string): string {
    const prefix = owner ? 'editor-task' : 'detail-task';
    return prefix + (action ? '-' + action : '') + ':' + taskId;
  }
  private lastSavedTaskControl(c: CardView, owner: string, epoch: number,
    task: TaskView | undefined = c.tasks[c.tasks.length - 1]): string {
    if (!task || !this.hasVersionedTasks(c) || c.deleted) { return ''; }
    const decision = task.completion === 2 && this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch));
    return this.savedTaskControlId(owner, decision ? 'incomplete' : 'menu', task.id);
  }
  private previousSavedTaskControl(c: CardView, task: TaskView, owner: string, epoch: number): string {
    const index = c.tasks.findIndex((row: TaskView): boolean => row.id === task.id);
    return index > 0 ? this.lastSavedTaskControl(c, owner, epoch, c.tasks[index - 1]) : '';
  }
  private nextSavedTaskControl(c: CardView, task: TaskView, owner: string, epoch: number): string {
    const index = c.tasks.findIndex((row: TaskView): boolean => row.id === task.id);
    if (index < 0) { return ''; }
    const next = c.tasks[index + 1];
    if (next) {
      const editable = this.canTaskAction(c, next, owner, this.renderedTaskEpoch(owner, epoch));
      const action = editable ? (next.completion === 2 ? 'rename' : '') : 'menu';
      return this.savedTaskControlId(owner, action, next.id);
    }
    if (owner) {
      if (this.editorTextEnabled('todos')) { return 'draft-todos'; }
      return this.canEditTasks() ? 'editor-task-complete-all' : '';
    }
    if (this.detailTaskAdd && this.detailTaskInputEnabled(c, this.detailTaskAdd, epoch)) { return 'detail-task-add-input'; }
    if (this.detailTaskReady(c, epoch)) { return 'detail-stage'; }
    return this.pending && !this.busy ? 'detail-task-retry' : 'detail-copy';
  }
  private savedTaskTabOrder(c: CardView, task: TaskView, owner: string, epoch: number, action: string): FocusMovement {
    const controls: string[] = [];
    const editable = this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch));
    if (editable) {
      if (task.completion !== 2) { controls.push(''); }
      controls.push('rename');
      if (c.tasks[0]?.id !== task.id) { controls.push('up'); }
      if (c.tasks[c.tasks.length - 1]?.id !== task.id) { controls.push('down'); }
      controls.push('remove');
    }
    controls.push('menu');
    if (editable && task.completion === 2) { controls.push('complete', 'incomplete'); }
    const index = controls.indexOf(action);
    if (index < 0) { return {}; }
    return {
      backward: index > 0 ? this.savedTaskControlId(owner, controls[index - 1], task.id) :
        this.previousSavedTaskControl(c, task, owner, epoch),
      forward: index + 1 < controls.length ? this.savedTaskControlId(owner, controls[index + 1], task.id) :
        this.nextSavedTaskControl(c, task, owner, epoch)
    };
  }
  private detailStagePreviousControl(c: CardView, epoch: number): string {
    const input = this.detailTaskAdd;
    if (input && this.detailTaskInputEnabled(c, input, epoch)) {
      return this.detailTaskCanSave(c, input, epoch) ? 'detail-task-add' : 'detail-task-add-input';
    }
    return this.lastSavedTaskControl(c, '', epoch);
  }
  @Builder
  SavedTaskRow(c: CardView, task: TaskView, owner: string, epoch: number) {
    Stack() {
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          if (this.hasVersionedTasks(c) && !c.deleted) {
            Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf6e3, 19, () => this.muted()) }
              .width(36).height(40).padding(0).backgroundColor(Color.Transparent)
              .id(this.savedTaskControlId(owner, 'drag', task.id)).accessibilityText(this.t('拖拽排序') + '：' + task.text)
              .bindTips(this.t('拖拽排序'))
              .tabIndex(-1)
              .enabled(c.tasks.length > 1 && this.canTaskAction(c, task, owner, this.editorInputEpoch))
              .draggable(c.tasks.length > 1 && this.canTaskAction(c, task, owner, this.editorInputEpoch))
              .onDragStart((): DragItemInfo => this.startSavedTaskDrag(c, task, owner))
              .onDragEnd((): void => this.finishSavedTaskDrag())
          }
          this.TaskCompletionControl(c, task, owner, epoch)
          Text(task.text).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.ink()).layoutWeight(1)
            .copyOption(CopyOptions.LocalDevice)
        }.width('100%')
        if (this.hasVersionedTasks(c) && !c.deleted) {
          this.SavedTaskActions(c, task, owner, epoch)
          this.TaskPendingDecision(c, task, owner, epoch)
        }
      }.width('100%')
      if (this.savedTaskInsertion?.target === task.id && this.savedTaskDrag?.owner === owner) {
        this.ReorderGuide(owner ? 'editor-task-insert:' : 'detail-task-insert:', this.savedTaskInsertion!)
      }
    }.width('100%').id(this.savedTaskRowId(task, owner))
      .onKeyEvent((event: KeyEvent) => this.showTaskMenu(event, c, task, owner, epoch))
      .bindContextMenuByResponseType(this.ActionMenu(this.savedTaskRowId(task, owner), this.taskMenu(c, task, owner, epoch, true)),
        ResponseType.RightClick, this.workbenchMenuOptions(this.taskMenuAnchor(c, task, owner)))
      .bindMenu(this.keyboardMenuAnchor === this.taskMenuAnchor(c, task, owner),
        this.ActionMenu(this.savedTaskRowId(task, owner), this.taskMenu(c, task, owner, epoch, true)),
        this.workbenchMenuOptions(this.taskMenuAnchor(c, task, owner), Placement.BottomLeft))
      .onVisibleAreaChange([0], (visible: boolean): void => this.rememberSavedTaskRow(this.savedTaskRowId(task, owner), visible))
      .onDisAppear((): void => {
        this.keyboardMenuDismissed(this.taskMenuAnchor(c, task, owner));
        this.rememberSavedTaskRow(this.savedTaskRowId(task, owner), false);
      })
  }
  @Builder
  private SavedTaskAction(icon: number, action: string, label: string, task: TaskView, owner: string, enabled: () => boolean,
    run: () => void, tabOrder: () => FocusMovement) {
    Button({ type: ButtonType.Normal }) { this.Glyph(() => icon, 19, () => this.muted()) }
      .width(36).height(36).padding(0).backgroundColor(Color.Transparent).borderRadius(this.round(8))
      .id(this.savedTaskControlId(owner, action, task.id))
      .accessibilityText(this.t(label) + '：' + task.text).bindTips(this.t(label)).enabled(enabled())
      .nextFocus(tabOrder())
      .focusBox(this.appearanceFocusBox()).onClick(run)
  }
  @Builder
  private SavedTaskActions(c: CardView, task: TaskView, owner: string, epoch: number) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
      this.SavedTaskAction(0xf00d, 'rename', '重命名', task, owner,
        () => this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)),
        () => this.openTaskRename(c, task, owner, this.renderedTaskEpoch(owner, epoch)),
        (): FocusMovement => this.savedTaskTabOrder(c, task, owner, epoch, 'rename'))
      this.SavedTaskAction(0xe0a0, 'up', '上移', task, owner,
        () => this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)) && c.tasks[0]?.id !== task.id,
        () => this.moveSelectedTask(c, task, owner, this.renderedTaskEpoch(owner, epoch), -1),
        (): FocusMovement => this.savedTaskTabOrder(c, task, owner, epoch, 'up'))
      this.SavedTaskAction(0xe097, 'down', '下移', task, owner,
        () => this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)) && c.tasks[c.tasks.length - 1]?.id !== task.id,
        () => this.moveSelectedTask(c, task, owner, this.renderedTaskEpoch(owner, epoch), 1),
        (): FocusMovement => this.savedTaskTabOrder(c, task, owner, epoch, 'down'))
      this.SavedTaskAction(0xe1bb, 'remove', '移除待办', task, owner,
        () => this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)),
        () => this.removeSelectedTask(c, task, owner, this.renderedTaskEpoch(owner, epoch)),
        (): FocusMovement => this.savedTaskTabOrder(c, task, owner, epoch, 'remove'))
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xe402, 20, () => this.muted()) }
        .width(36).height(36).padding(0)
        .backgroundColor(Color.Transparent).borderRadius(this.round(8)).focusBox(this.appearanceFocusBox())
        .id(this.savedTaskControlId(owner, 'menu', task.id)).accessibilityText(this.t('待办操作') + '：' + task.text)
        .bindTips(this.t('待办操作'))
        .enabled(this.taskContextCurrent(c, task, owner, this.renderedTaskEpoch(owner, epoch)))
        .nextFocus(this.savedTaskTabOrder(c, task, owner, epoch, 'menu'))
        .onClick((): void => { this.openSavedTaskMenu(c, task, owner, epoch); })
    }.width('100%')
  }
  @Builder
  DetailTaskAddField(c: CardView, input: DetailTaskInput, epoch: number) {
    Column({ space: 6 }) {
      TaskAddInput({ fieldId: 'detail-task-add-input', theme: this.inputAppearance(), value: this.activeDetailTaskInput(input)?.text ?? '',
        label: this.t('待办内容'), fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(),
        controlEnabled: this.detailTaskInputEnabled(c, input, epoch), hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
        tabOrder: { backward: this.lastSavedTaskControl(c, '', epoch),
          forward: this.detailTaskCanSave(c, input, epoch) ? 'detail-task-add' : 'detail-stage' },
        onInput: (text: string, preview?: PreviewText): void => this.detailTaskTextChanged(c.id, input, text, preview),
        onSubmit: (): void => { this.submitDetailTaskText(c, input, epoch); } })
      Button(this.t('添加待办'), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(14).height(44).fontColor(this.accent()).backgroundColor(Color.Transparent).focusBox(this.appearanceFocusBox())
        .alignSelf(ItemAlign.End).id('detail-task-add').enabled(this.detailTaskCanSave(c, input, epoch))
        .nextFocus({ backward: 'detail-task-add-input', forward: 'detail-stage' })
        .onClick((): void => { this.submitDetailTaskText(c, input, epoch); })
    }.width('100%')
  }
  @Builder
  private TaskRenameInput(form: TaskRenameForm) {
    TextInput({ text: form.value(), placeholder: this.t('待办内容'), controller: this.taskRenameController })
      .id(form.fieldId).accessibilityText(this.t('待办内容'))
      .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.ink())
      .height(44).width('100%').backgroundColor(Color.Transparent).enableKeyboardOnFocus(false)
      .customKeyboard(this.workspaceUsesHardwareKeyboard() ? HardwareKeyboard : undefined)
      .enterKeyType(EnterKeyType.Done).enabled(form.editable())
      .onChange((value: string, preview?: PreviewText): void => form.change(value, preview))
      .onFocus((): void => {
        if (this.activeTaskRenameToken() === form.token) { this.taskRenameFocused = true; form.focus(); }
      })
      .onBlur((): void => { if (this.activeTaskRenameToken() === form.token) { this.taskRenameFocused = false; } })
      .onSubmit((): void => form.save())
      .onAppear((): void => this.focusTaskRename(form.fieldId, form.token,
        (): boolean => this.topStudioDialog() === 'task-rename' && !this.studioClosing && form.editable()))
  }
  @Builder
  private TaskConfirmationPanel(request: TaskConfirmation) {
    Column() {
      Scroll() {
        Text(this.taskConfirmationMessage(request)).id('task-confirmation-message')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).lineHeight(20).fontColor(this.ink()).width('100%')
      }.width('100%').height(LayoutPolicy.wrapContent).scrollBar(BarState.Off)
        .constraintSize({ maxHeight: Math.max(24, this.studioDialogHeight() - 128) })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
        Button(this.t('取消'), { type: ButtonType.Normal }).id('task-confirmation-cancel')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).height(48).fontColor(this.accent())
          .borderRadius(this.round(10)).backgroundColor(Color.Transparent).focusBox(this.appearanceFocusBox())
          .defaultFocus(true).onClick((): void => this.finishTaskConfirmation(request, false))
          .onKeyPreIme((event: KeyEvent): boolean => this.taskConfirmationKey(event, request, false))
          .onAppear((): void => {
            this.getUIContext().postFrameCallback(new AfterLayoutFrame((): void => {
              if (!this.pageAlive || !this.foreground || this.taskConfirmation !== request || this.studioClosing ||
                this.topStudioDialog() !== 'task-confirmation') { return; }
              try { this.getUIContext().getFocusController().requestFocus('task-confirmation-cancel'); }
              catch (_) { /* The confirmation can close before focus is granted. */ }
            }));
          })
        Button(this.t(request.command.action === 'task_remove' ? '删除' : '收好'), { type: ButtonType.Normal })
          .id('task-confirmation-accept').fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).height(48)
          .fontColor(this.accent()).borderRadius(this.round(10)).backgroundColor(Color.Transparent).focusBox(this.appearanceFocusBox())
          .enabled(this.canConfirmTaskChange(request)).onClick((): void => this.finishTaskConfirmation(request, true))
          .onKeyPreIme((event: KeyEvent): boolean => this.taskConfirmationKey(event, request, true))
      }.width('100%').margin({ top: 24 })
    }.width(this.studioDialogWidth(360)).height(LayoutPolicy.wrapContent).padding({ left: 24, right: 24, top: 16, bottom: 24 })
      .backgroundColor(mix(this.surface(), this.accent(), this.dark ? .13 : .07)).borderRadius(28).clip(true)
      .focusScopeId('task-confirmation-scope', true, false).accessibilityRole(AccessibilityRoleType.ALERT_DIALOG)
      .onClick((): void => {}).id('task-confirmation-panel')
  }
  @Builder
  private TaskConfirmationDialogContent() {
    if (this.taskConfirmation) { this.TaskConfirmationPanel(this.taskConfirmation!) }
  }
  @Builder
  private TaskRenamePanel(form: TaskRenameForm) {
    Scroll() {
      Column({ space: 16 }) {
        Row({ space: 12 }) {
          Text(this.t('重命名')).id('task-rename-title')
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1)
          this.WorkspaceKeyboardToggle('task-rename-soft-keyboard', form.editable)
        }.width('100%')
        StyledInputFrame({ theme: this.inputAppearance(), focused: this.taskRenameFocused, controlEnabled: form.editable(),
          content: (): void => { this.TaskRenameInput(form); } }).width('100%')
        if (this.editorOpen) { this.FieldCounter('taskRename') }
        if (this.message) {
          Text(this.t(this.message)).fontSize(12).fontColor(this.muted()).width('100%').id('task-rename-status')
        }
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
          space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
          Button(this.t('取消'), { type: ButtonType.Normal }).id(form.buttonPrefix + '-cancel')
            .fontSize(12).height(38).fontColor(this.muted()).backgroundColor(Color.Transparent)
            .enabled(!this.busy && !this.pending).onClick((): void => this.cancelTaskRename(form.token))
          if (this.pending && !this.busy) {
            Button(this.t('核对'), { type: ButtonType.Normal }).id('task-rename-retry')
              .fontSize(12).height(38).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .onClick((): void => { this.retry(); })
          }
          Button(this.t('完成'), { type: ButtonType.Normal }).id(form.buttonPrefix + '-save')
            .fontSize(12).height(38).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(form.canSave()).onClick((): void => form.save())
        }.width('100%')
      }.width('100%').padding(24)
    }.height(LayoutPolicy.wrapContent).width(this.studioDialogWidth(360))
      .constraintSize({ maxHeight: this.studioDialogHeight() }).scrollBar(BarState.Off)
      .studioSurface().overlay(this.Rim('', 28, 'task-rename-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('task-rename-panel', 28, area))
      .onClick((): void => {}).id('task-rename-panel')
  }
  @Builder
  private TaskRenameDialogContent() {
    if (this.editorOpen) {
      ForEach([this.taskRenameOwner], (token: string) => {
        this.EditorTaskRenamePanel(this.editorViewOwner, this.taskEditId, token)
      }, (token: string): string => token)
    } else if (this.detailTaskRename && this.current()) {
      ForEach([this.current()!], (card: CardView) => {
        ForEach([this.detailTaskRename!], (input: DetailTaskInput) => {
          this.DetailTaskRenamePanel(card, input, this.editorInputEpoch)
        }, (input: DetailTaskInput): string => input.incarnation.toString())
      }, (card: CardView): string => card.source)
    }
  }
  @Builder
  private EditorTaskRenamePanel(owner: string, task: string, token: string) {
    this.TaskRenamePanel({
      fieldId: 'editor-task-rename-input', buttonPrefix: 'editor-task-rename', token: token,
      value: (): string => this.taskRenameText,
      editable: (): boolean => this.editorTaskRenameEditable(owner, token),
      canSave: (): boolean => this.canSaveEditorTaskRename(owner, token),
      change: (text: string, preview?: PreviewText): void => this.leaseTaskRenameChanged(owner, task, token, text, preview),
      focus: (): void => this.leaseTaskRenameFocus(owner, task, token),
      save: (): void => this.saveEditorTaskRename(owner, token)
    })
  }
  @Builder
  private DetailTaskRenamePanel(card: CardView, input: DetailTaskInput, epoch: number) {
    this.TaskRenamePanel({
      fieldId: 'detail-task-rename-input', buttonPrefix: 'detail-task-rename', token: input.incarnation.toString(),
      value: (): string => this.activeDetailTaskInput(input)?.text ?? '',
      editable: (): boolean => this.detailTaskInputEnabled(card, input, epoch),
      canSave: (): boolean => this.detailTaskCanSave(card, input, epoch),
      change: (text: string, preview?: PreviewText): void => this.detailTaskTextChanged(card.id, input, text, preview),
      focus: (): void => {},
      save: (): void => { this.submitDetailTaskText(card, input, epoch); }
    })
  }
  @Builder
  DetailTaskPanel(c: CardView, epoch: number) {
    Column({ space: 8 }) {
      if (c.format_version === 1) {
        Text(this.t('小小的进展 · {done}/{total}').replace('{done}', c.tasks.filter((t: TaskView) => t.completion === 1).length.toString())
          .replace('{total}', c.tasks.length.toString())).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(14).lineHeight(20).fontColor(this.ink()).width('100%').id('detail-task-progress')
        Text(this.t('旧版待办仍按文字匹配，升级后可分别管理同名条目。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(13).lineHeight(20).fontColor(this.muted()).width('100%')
        ForEach(c.tasks, (task: TaskView) => {
          Row({ space: 8 }) {
            this.Glyph(() => task.completion === 1 ? 0xf635 : 0xef53, 18, () => this.muted())
            Text(task.text).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.ink()).layoutWeight(1)
              .copyOption(CopyOptions.LocalDevice)
          }.width('100%').accessibilityGroup(true).accessibilityChecked(task.completion === 1)
        }, (_task: TaskView, index: number) => index.toString())
      } else {
        Text(this.taskProgress(c)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(20)
          .fontColor(this.ink()).width('100%').id('detail-task-progress')
        ForEach(c.tasks, (task: TaskView) => { this.SavedTaskRow(c, task, '', epoch) }, (task: TaskView): string => task.id + ':' + task.completion)
      }
      if (!c.deleted && this.hasVersionedTasks(c)) {
        if (this.detailTaskAdd) {
          ForEach([this.detailTaskAdd], (input: DetailTaskInput) => { this.DetailTaskAddField(c, input, epoch) },
            (input: DetailTaskInput): string => input.incarnation.toString())
        }
        this.CardStageField(c, (): string => this.detailTaskStageValue(c), (): boolean => this.detailTaskReady(c, epoch),
          (index: number): void => this.chooseDetailTaskStage(c, epoch, this.taskStages(c.category)[index]),
          (): FocusMovement => ({ backward: this.detailStagePreviousControl(c, epoch), forward: this.detailTaskStageValue(c) !== c.stage
            ? 'detail-task-stage-save' : this.taskStages(c.category).includes(this.detailTaskStageValue(c)) ? 'detail-task-complete-all' : 'detail-copy' }))
        Button(this.t('仅修改阶段'), { type: ButtonType.Normal }).width('100%')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).height(44).focusBox(this.appearanceFocusBox())
          .fontColor(this.accent()).backgroundColor(Color.Transparent)
          .id('detail-task-stage-save').enabled(this.detailTaskReady(c, epoch) && this.detailTaskStageValue(c) !== c.stage)
          .nextFocus({ backward: 'detail-stage', forward: 'detail-task-complete-all' })
          .onClick((): void => { this.saveDetailTaskStage(c, epoch); })
        Button(this.t('全部勾选并设置阶段'), { type: ButtonType.Normal }).width('100%')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).height(44).focusBox(this.appearanceFocusBox())
          .fontColor(this.accent()).backgroundColor(Color.Transparent).id('detail-task-complete-all')
          .enabled(this.detailTaskReady(c, epoch) && this.taskStages(c.category).includes(this.detailTaskStageValue(c)))
          .nextFocus({ backward: this.detailTaskStageValue(c) !== c.stage ? 'detail-task-stage-save' : 'detail-stage', forward: 'detail-copy' })
          .onClick((): void => this.openTaskConfirmation(c, '', epoch))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  TaskCompletionControl(c: CardView, task: TaskView, owner: string, epoch: number) {
    if (task.completion === 0 || task.completion === 1) {
      StyledCheckbox({ checked: task.completion === 1, controlEnabled: this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)),
        theme: this.inputAppearance(), muted: this.muted() }) {
        Checkbox({ name: task.id, group: owner ? 'editor-tasks' : 'detail-tasks' }).select(task.completion === 1)
          .width(36).height(40).padding(0).selectedColor(Color.Transparent).unselectedColor(Color.Transparent)
          .mark({ strokeColor: Color.Transparent }).focusBox(this.appearanceFocusBox())
          .id(this.savedTaskControlId(owner, '', task.id)).accessibilityText(task.text)
          .nextFocus(this.savedTaskTabOrder(c, task, owner, epoch, ''))
          .enabled(this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)))
          .onChange((value: boolean) => this.taskAction(c, task, value, owner, this.renderedTaskEpoch(owner, epoch)))
      }
    } else {
      Text(String.fromCodePoint(0xe30b)).fontFamily('MorrowIcons').fontSize(20).fontColor(this.muted()).width(36).textAlign(TextAlign.Center)
        .id((owner ? 'editor-task-pending:' : 'detail-task-pending:') + task.id)
        .accessibilityText((task.completion === 2 ? this.t('旧版同名待办的完成状态无法确定，请分别确认。') : '任务状态待核对：') + task.text)
    }
  }
  @Builder
  TaskPendingDecision(c: CardView, task: TaskView, owner: string, epoch: number) {
    if (task.completion === 2) {
      Column({ space: 4 }) {
        Text(this.t('旧版同名待办的完成状态无法确定，请分别确认。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted()).width('100%')
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
          Button(this.t('确认已完成'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .id(this.savedTaskControlId(owner, 'complete', task.id))
            .accessibilityText(this.t('确认已完成') + '：' + task.text)
            .enabled(this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)))
            .nextFocus(this.savedTaskTabOrder(c, task, owner, epoch, 'complete'))
            .onClick(() => this.taskAction(c, task, true, owner, this.renderedTaskEpoch(owner, epoch)))
          Button(this.t('确认未完成'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .id(this.savedTaskControlId(owner, 'incomplete', task.id))
            .accessibilityText(this.t('确认未完成') + '：' + task.text)
            .enabled(this.canTaskAction(c, task, owner, this.renderedTaskEpoch(owner, epoch)))
            .nextFocus(this.savedTaskTabOrder(c, task, owner, epoch, 'incomplete'))
            .onClick(() => this.taskAction(c, task, false, owner, this.renderedTaskEpoch(owner, epoch)))
        }.width('100%')
      }.width('100%').padding({ left: 32, bottom: 4 })
    }
  }
  private pageCards(): CardView[] {
    return this.cards.filter((c: CardView): boolean => !c.deleted && (this.section === '概览' ||
      (this.section === '收藏' ? c.favorite : c.category === this.section)));
  }
  private cardViewToken(): string {
    return JSON.stringify([this.section, this.filter, this.search, this.sort, this.contentGeneration.toString(),
      this.orderRevision.toString(), this.queryPhase, this.queryIds.join(','), this.queryRefreshing.toString()]);
  }
  private canOrderCards(): boolean {
    return this.canSelectSort() && !!cardOrderPage(this.section) && this.builtinWritable &&
      this.queryPhase === 'ready' && !this.queryRefreshing && !this.searchComposing;
  }
  private sortLabel(): string {
    const page = cardOrderPage(this.section);
    return this.orderRevision >= 0 && page && this.cardOrder.manual(page) ? '自定义顺序' : this.sort;
  }
  private localizedSort(value: string): string {
    if (value === '默认顺序' && this.section !== '回收站') { return this.t('最近添加'); }
    return this.t(value === '标题' ? '标题排序' : value);
  }
  private canSelectSort(): boolean {
    // Personal sort preferences are available even before the query has results.
    return this.pageAlive && this.foreground && this.ready && (this.section === '回收站' || !!cardOrderPage(this.section)) &&
      !this.busy && !this.pending && !this.editorOpen && !this.detailId && !this.draftsOpen && !this.settingsSurfaceVisible() &&
      !this.orderWorking && !this.cardOrder.busy && !this.cardOrder.loading && !this.cardOrder.disposed;
  }
  private restoreCardOrder(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const suffix = this.libraryScope ? '-' + this.libraryScope : '';
      this.orderStore = preferences.getPreferencesSync(context, { name: 'studio-card-order-development' + suffix });
      this.cardOrder.restore();
    } catch (_) { this.orderError = '卡片顺序设置未能读取'; }
  }
  private async selectCardSort(value: string): Promise<void> {
    if (!this.canSelectSort()) { return; }
    const section = this.section; const page = cardOrderPage(section); const scope = this.libraryScope;
    const prior = this.sort; const manual = value === '自定义顺序';
    if (!page && manual) { return; }
    this.sort = manual ? '默认顺序' : value;
    if (!page) { return; }
    try {
      if (await this.cardOrder.select(page, manual)) { return; }
    } catch (_) {
      if (this.pageAlive && this.libraryScope === scope) { this.message = '卡片顺序未能保存：' + this.cardOrder.error; }
    }
    if (this.pageAlive && this.libraryScope === scope && this.section === section) { this.sort = prior; }
  }
  private canNudge(c: CardView, delta: number): boolean {
    const index = this.workspaceCards.indexOf(this.section, c.id);
    return this.canOrderCards() && this.canChangeCard(c) && index >= 0 &&
      index + delta >= 0 && index + delta < this.workspaceCards.totalCount();
  }
  private async moveCard(c: CardView, target: string, after: boolean, token: string, revision: number): Promise<void> {
    if (!this.canOrderCards() || !this.canChangeCard(c) || token !== this.cardViewToken() || revision !== this.cardOrder.revision) { return; }
    const page = cardOrderPage(this.section); if (!page) { return; }
    try {
      // A drag or nudge enables manual order on this page only. Other pages keep their query sort.
      const saved = await this.cardOrder.move(page, c.id, target, after,
        this.pageCards().map((v: CardView): string => v.id), this.visibleCards().map((v: CardView): string => v.id), revision, token);
      if (!saved && this.cardOrder.error && this.pageAlive) { this.message = '卡片顺序未能保存：' + this.cardOrder.error; }
    } catch (_) { if (this.pageAlive) { this.message = '卡片顺序未能保存：' + this.cardOrder.error; } }
  }
  private nudgeCard(c: CardView, delta: number): void {
    if (!this.canNudge(c, delta)) { return; }
    const index = this.workspaceCards.indexOf(this.section, c.id);
    const target = this.workspaceCards.getData(index + delta);
    this.moveCard(c, target.card.id, delta > 0, this.cardViewToken(), this.cardOrder.revision);
  }
  private beginCardDrag(c: CardView): DragItemInfo {
    this.endCardDrag();
    if (!this.canOrderCards() || !this.canChangeCard(c)) { return {}; }
    this.heldCard = new CardDrag(c, this.cardViewToken(), this.cardOrder.revision, util.generateRandomUUID(true));
    this.dragSource = c.id;
    return { extraInfo: this.heldCard.nonce, builder: (): void => { this.DragPreview(c.title); } };
  }
  private ownsCardDrag(held: CardDrag): boolean {
    return this.heldCard === held && this.canOrderCards() && this.canChangeCard(held.card) &&
      held.token === this.cardViewToken() && held.revision === this.cardOrder.revision;
  }
  private matchingCardDrag(extra: string | undefined): CardDrag | undefined {
    const held = this.heldCard;
    return held && dragPayloadMatches(extra, held.nonce) && this.ownsCardDrag(held) ? held : undefined;
  }
  private codexDropCard(event: DragEvent, extra: string | undefined): CardDrag | undefined {
    if (this.viewportWidth < 1050 || !this.showAppearance || !this.workbenchShortcutAvailable() || this.codexInitial) { return undefined; }
    const held = this.matchingCardDrag(extra);
    if (!held) { return undefined; }
    const bounds = this.dragBounds('codex-drop-target');
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    return bounds && cardDropSide(point, bounds) ? held : undefined;
  }
  private hoverCodexDrop(event: DragEvent, extra: string | undefined): void {
    this.codexDropHovered = this.codexDropCard(event, extra) !== undefined;
    event.setResult(this.codexDropHovered ? DragResult.DROP_ENABLED : DragResult.DROP_DISABLED);
    if (this.codexDropHovered) {
      this.leaveWorkspaceDrag();
      event.dragBehavior = DragBehavior.COPY;
    }
  }
  private dropCodexCard(event: DragEvent, extra: string | undefined): void {
    const held = this.codexDropCard(event, extra);
    this.codexDropHovered = false;
    if (!held) { event.setResult(DragResult.DRAG_FAILED); return; }
    this.endCardDrag();
    this.showCodex(held.card);
    event.setResult(DragResult.DRAG_SUCCESSFUL);
  }
  private dragBounds(id: string): CardDragBounds | undefined {
    return componentDragBounds(this.getUIContext(), id);
  }
  private scrollAtDragEdge(point: CardDragPoint | undefined, viewportId: string, scroller: Scroller): boolean {
    const viewport = this.dragBounds(viewportId);
    const delta = point && viewport ? cardDragScrollDelta(point, viewport) : 0;
    if (!delta || (delta > 0 && scroller.isAtEnd()) || (delta < 0 && scroller.currentOffset().yOffset <= 0)) { return false; }
    scroller.scrollBy(0, delta);
    return true;
  }
  private rememberCardNode(item: WorkspaceCard, visible: boolean): void {
    const saved = this.visibleCardNodes.get(item.key);
    if (visible && saved !== item) { this.visibleCardNodes.set(item.key, item); }
    else if (!visible && saved === item) {
      this.visibleCardNodes.delete(item.key);
      item.favoriteSwap?.cancel();
    }
    else { return; }
    if (this.section === '收藏') { this.refreshWorkspaceCovers(); }
  }
  private refreshWorkspaceCovers(): void {
    const files = this.attachmentFiles;
    if (!files || !this.pageAlive || !this.foreground || this.settingsOpen || this.section !== '收藏') {
      if (this.workspaceCoverTimer !== -1) { clearTimeout(this.workspaceCoverTimer); this.workspaceCoverTimer = -1; }
      this.workspaceCovers?.update([]);
      return;
    }
    if (this.workspaceCoverTimer !== -1) { return; }
    this.workspaceCoverTimer = setTimeout((): void => {
      this.workspaceCoverTimer = -1;
      const visible = this.visibleCards().filter((card: CardView): boolean => this.visibleCardNodes.has('收藏:' + card.id));
      const targets = cardCoverTargets(visible, ATTACHMENT_EXPORT_LIMIT,
        (asset: AssetView, card: CardView): string => this.attachmentReadRequest(asset, card));
      if (targets.length > 0 && !this.workspaceCovers) {
        this.workspaceCovers = new VerifiedImages(
          (target: ImageReadTarget): Promise<ImageLease> => files.previewFile(target.request, target.name,
            (serialized: string, fd: number): Promise<string> => workbench.exportFd(serialized, fd), 'cover',
            target.byte_length, target.sha256),
          (token: string): Promise<void> => this.releaseImageToken(token),
          (): void => { this.workspaceCoverViews = this.workspaceCovers?.views() ?? []; });
      }
      this.workspaceCovers?.update(targets);
    }, 16);
  }
  private readyWorkspaceCovers(card: CardView): VerifiedImageView[] {
    if (this.section !== '收藏' || card.deleted) { return []; }
    return this.workspaceCoverViews.filter((view: VerifiedImageView): boolean => view.phase === 'ready' && view.id === cardCoverKey(card));
  }
  private workspaceInsertion(held: CardDrag, point: CardDragPoint, viewport: CardDragBounds | undefined): DragInsertion | undefined {
    if (!viewport || !cardDropSide(point, viewport)) { return undefined; }
    for (const item of this.visibleCardNodes.values()) {
      const card = item.card;
      if (item.key !== this.section + ':' + card.id || card.id === held.card.id || card.deleted) { continue; }
      const bounds = this.dragBounds('workspace-card:' + card.id);
      const side = bounds ? cardDropSide(point, bounds) : undefined;
      if (side && this.canChangeCard(card)) { return { target: card.id, side }; }
    }
    return undefined;
  }
  private showCardInsertion(insertion: DragInsertion | undefined): void {
    if (this.cardInsertion?.target !== insertion?.target || this.cardInsertion?.side !== insertion?.side) {
      this.cardInsertion = insertion;
    }
  }
  private hoverWorkspace(event: DragEvent, extra: string | undefined): void {
    const held = this.matchingCardDrag(extra);
    if (!held) { event.setResult(DragResult.DROP_DISABLED); return; }
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    this.cardDragPoint = point;
    const viewport = this.dragBounds('workspace-scroll');
    const insertion = this.workspaceInsertion(held, point, viewport);
    this.showCardInsertion(insertion);
    event.setResult(insertion ? DragResult.DROP_ENABLED : DragResult.DROP_DISABLED);
    if (insertion) { event.dragBehavior = DragBehavior.MOVE; }
    if (viewport && cardDragScrollDelta(point, viewport) !== 0 && this.cardDragTimer === -1) {
      this.cardDragTimer = setInterval((): void => this.scrollHeldCard(held), 16);
    }
  }
  private scrollHeldCard(held: CardDrag): void {
    if (!this.ownsCardDrag(held)) { this.endCardDrag(); return; }
    if (!this.scrollAtDragEdge(this.cardDragPoint, 'workspace-scroll', this.workspaceScroller)) {
      this.stopCardDragScroll();
    }
  }
  private workspaceScrolled(): void {
    this.rememberWorkspace();
    const held = this.heldCard, point = this.cardDragPoint;
    if (held && point && this.ownsCardDrag(held)) {
      this.showCardInsertion(this.workspaceInsertion(held, point, this.dragBounds('workspace-scroll')));
    }
  }
  private dropWorkspace(event: DragEvent, extra: string | undefined): void {
    const held = this.matchingCardDrag(extra);
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    const insertion = held ? this.workspaceInsertion(held, point, this.dragBounds('workspace-scroll')) : undefined;
    event.setResult(insertion ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
    this.endCardDrag();
    if (held && insertion) {
      this.moveCard(held.card, insertion.target, insertion.side === 'after', held.token, held.revision);
    }
  }
  private stopCardDragScroll(): void {
    if (this.cardDragTimer !== -1) { clearInterval(this.cardDragTimer); this.cardDragTimer = -1; }
  }
  private leaveWorkspaceDrag(): void {
    this.cardDragPoint = undefined;
    this.showCardInsertion(undefined);
    this.stopCardDragScroll();
  }
  private endCardDrag(): void {
    this.leaveWorkspaceDrag();
    this.heldCard = undefined;
    this.dragSource = '';
    this.codexDropHovered = false;
  }
  // The snackbar can be dismissed or replaced while one or more cards still
  // have time left. Invalidate all undo surfaces at the next actual deadline.
  private refreshUndoWindows(times: string[] = this.undoTimes): void {
    if (this.undoExpiryTimer >= 0) { clearTimeout(this.undoExpiryTimer); this.undoExpiryTimer = -1; }
    if (!this.pageAlive) { return; }
    const now = Date.now();
    const active: string[] = [];
    let delay = 0;
    for (const timestamp of times) {
      const remaining = deletionUndoRemaining(timestamp, now);
      if (remaining === 0) { continue; }
      active.push(timestamp);
      if (delay === 0 || remaining < delay) { delay = remaining; }
    }
    if (active.length || this.undoTimes.length) { this.undoTimes = active; }
    if (delay === 0) { return; }
    const timer = setTimeout((): void => {
      if (this.undoExpiryTimer !== timer || !this.pageAlive) { return; }
      this.undoExpiryTimer = -1;
      this.refreshUndoWindows();
    }, delay);
    this.undoExpiryTimer = timer;
  }
  private undoOpen(c: CardView): boolean {
    // Read observable time for ArkUI, then revalidate even before a delayed timer fires.
    return c.deleted && this.undoTimes.includes(c.deleted_at) &&
      deletionUndoRemaining(c.deleted_at, Date.now()) > 0;
  }
  private editorDeletionAction(c: CardView, owner: string): void {
    const current = this.current();
    if (!this.foreground || !this.ownsEditorView(owner) || !current || current.id !== c.id || current.source !== c.source ||
      current.deleted !== c.deleted || (c.deleted && (!this.undoOpen(c) || current.deleted_at !== c.deleted_at))) { return; }
    this.mutate(c.deleted ? 'restore' : 'delete');
  }
  private clearProjectMove(): void {
    if (this.projectNoticeTimer >= 0) { clearTimeout(this.projectNoticeTimer); this.projectNoticeTimer = -1; }
    this.projectNotice = null;
    this.submittedProjectMove = undefined;
  }
  private confirmProjectMove(cmd: Command, reply: Reply): void {
    const move = this.submittedProjectMove;
    this.submittedProjectMove = undefined;
    if (!move || cmd.operation !== move.operation || cmd.action !== 'category' || cmd.category !== '进行中' ||
      cmd.id !== move.id || !reply.ok || reply.error !== '' || reply.effect !== 'committed' ||
      !validGeneration(reply.receipt_revision) || !this.taskRevisionLess(move.revision, reply.receipt_revision) ||
      this.message || this.deleteNotice || !this.projectMoveCurrent(move)) { return; }
    const card = reply.cards.find((c: CardView): boolean => c.id === move.id);
    if (!card || card.deleted || card.category !== '进行中' || card.revision !== reply.receipt_revision) { return; }
    move.revision = card.revision;
    move.expires = Date.now() + 4000;
    this.projectNotice = move;
    this.projectNoticeTimer = setTimeout((): void => {
      if (this.projectNotice?.operation === move.operation) { this.clearProjectMove(); }
    }, 4000);
  }
  private projectMoveCurrent(move: ProjectMove): boolean {
    return this.libraryScope === move.library && this.workspaceSelectionEpoch === move.queryEpoch &&
      this.editorInputEpoch === move.editorEpoch && this.section === move.section && !this.searchComposing &&
      !this.settingsTransitionBusy && this.workbenchShortcutAvailable();
  }
  private projectMoveVisible(move: ProjectMove): boolean {
    return this.projectNotice?.operation === move.operation && this.projectMoveCurrent(move) &&
      !this.busy && !this.pending && !this.deleteNotice && !this.message && Date.now() < move.expires &&
      this.cards.some((card: CardView): boolean => card.id === move.id && !card.deleted &&
        card.revision === move.revision && card.category === '进行中');
  }
  private viewMovedProject(move: ProjectMove): void {
    if (!this.projectMoveVisible(move) || this.workbenchMenuOpen() || this.keyboardMenuAnchor) { return; }
    this.clearProjectMove();
    this.navigate('进行中');
  }
  private clearDeleteNotice(): void {
    if (this.deleteNoticeTimer >= 0) { clearTimeout(this.deleteNoticeTimer); this.deleteNoticeTimer = -1; }
    this.deleteNotice = null;
  }
  private showDeleteNotice(deletion: CardDeletion): void {
    this.clearDeleteNotice();
    this.message = '';
    this.deleteNotice = deletion;
    const remaining = deletionUndoRemaining(deletion.deletedAt, Date.now());
    this.deleteNoticeTimer = setTimeout((): void => {
      if (this.deleteNotice?.source === deletion.source) { this.clearDeleteNotice(); }
    }, remaining || 3000);
  }
  private undoDeletion(deletion: CardDeletion): void {
    if (!this.workbenchShortcutAvailable() || this.busy || this.pending ||
      this.deleteNotice?.id !== deletion.id || this.deleteNotice?.source !== deletion.source) { return; }
    const current = this.cards.find((card: CardView): boolean => card.id === deletion.id);
    if (current && (!current.deleted || current.source !== deletion.source || current.deleted_at !== deletion.deletedAt)) {
      this.clearDeleteNotice(); return;
    }
    this.submitRestore(deletion.id, deletion.source, deletion.deletedAt);
  }
  private restoreDeleted(c: CardView): void {
    const current = this.cards.find((v: CardView) => v.id === c.id);
    if (!this.pageAlive || !this.foreground || !this.undoOpen(c) || this.busy || this.pending || this.editorOpen ||
      !current?.deleted || current.source !== c.source || current.deleted_at !== c.deleted_at) { return; }
    this.submitRestore(c.id, c.source, c.deleted_at);
  }
  private submitRestore(id: string, source: string, deletedAt: string): void {
    if (!this.builtinWritable) { return; }
    const now = Date.now();
    if (deletionUndoRemaining(deletedAt, now) === 0) {
      if (this.deleteNotice?.id === id && this.deleteNotice?.source === source) { this.clearDeleteNotice(); }
      this.message = '已超过共享核心的 8 秒撤销删除期限，卡片保持删除状态。'; return;
    }
    const cmd = new Command(); cmd.action = 'restore'; cmd.id = id; cmd.source = source;
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = now.toString(); this.submit(cmd);
  }
  @Builder
  UndoDeleteButton(deletion: CardDeletion) {
    if (deletionUndoRemaining(deletion.deletedAt, Date.now()) > 0) {
      Button(this.t('撤销'), { type: ButtonType.Normal }).id('workspace-undo-delete')
        .fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent())
        .enabled(this.builtinWritable && !this.busy && this.workbenchShortcutAvailable()).onClick(() => this.undoDeletion(deletion))
    }
  }
  // The layer belongs above the blurred fill so the blur never samples the rim itself.
  @Builder
  Rim(id: string = '', base: number = 20, layoutId: string = id, visible: boolean = true, animate: boolean = true) {
    Stack() {
      if (visible) {
        GlassShadows({ panelWidth: this.surfaceAreas[layoutId + ':' + base]?.[0] ?? 0,
          panelHeight: this.surfaceAreas[layoutId + ':' + base]?.[1] ?? 0, corner: this.glassCorner(base, 'panel:' + id),
          shadows: this.glassPaint('panel:' + id).shadows })
        // Only the search Glass has an inset. The material highlights use the outer cast above.
        if (id === 'search') { RecessedGlassRelief({ frame: this.glassPaint('panel:' + id).relief, depthMultiplier: -1,
          radius: this.glassCorner(base, 'panel:' + id) }) }
        GlassMaterialRim({ dark: this.dark, radius: this.glassCorner(base, 'panel:' + id), intensity: this.glassPaint('panel:' + id).liquid,
          motion: animate && this.liquidMotionEnabled(),
          onOptics: (x: number, y: number, press: number): void => this.dialogOptics.move(layoutId, x, y, press) })
      }
    }.width(visible ? this.surfaceAreas[layoutId + ':' + base]?.[0] ?? 0 : 0)
      .height(visible ? this.surfaceAreas[layoutId + ':' + base]?.[1] ?? 0 : 0)
      // ArkUI requires a transparent hit test on the outermost overlay node.
      .clip(false).hitTestBehavior(HitTestMode.Transparent)
  }
  private hasLiquidRim(id: string, mode: string = this.modeFor(id)): boolean {
    return mode === '液体玻璃' && !this.bareTipSurface(id);
  }
  private rimHitTest(paintId: string): HitTestMode {
    return this.liquidMotionEnabled() && this.glassPaint(paintId).liquid > .001 ? HitTestMode.Transparent : HitTestMode.None;
  }
  private liquidMotionEnabled(): boolean {
    return this.pageAlive && this.foreground && !this.textureMotionReduced && !this.settingsTransitionBusy;
  }
  private rememberSurface(id: string, base: number, area: Area): void {
    const key = id + ':' + base; const w = Number(area.width); const h = Number(area.height);
    const prior = this.surfaceAreas[key];
    if (prior && Math.abs(prior[0] - w) < .1 && Math.abs(prior[1] - h) < .1) { return; }
    // Overlay percentages resolve against the padded content box. Use the
    // actual panel bounds so relief and liquid rims trace the outside edge.
    const next: Record<string, number[]> = {};
    Object.keys(this.surfaceAreas).forEach((k: string) => { next[k] = this.surfaceAreas[k]; });
    next[key] = [w, h]; this.surfaceAreas = next;
  }

  private ink(): string {
    return this.themePalette()?.ink ?? this.tone(this.theme === '自定义' ? (this.dark ? '#FFFFFF' : '#000000') : this.dark ? '#F0EDF8' : '#302D43');
  }
  private muted(): string {
    return this.themePalette()?.muted ?? (this.theme === '自定义' ? mix(this.ink(), this.baseColor(), .12) : this.tone(this.dark ? '#B4AEC5' : '#777184'));
  }
  private accent(): string {
    const theme = this.themePalette();
    if (theme) { return theme.accent; }
    const custom = this.compassPreviewFor('theme') || this.themeColor;
    if (!custom) { return this.tone(this.dark ? '#C0AFFA' : '#7662BA', 0); }
    const selected = this.tone(custom, 0); const base = this.baseColor();
    if (contrast(selected, base) >= 4.5) { return selected; }
    const target = onAccent(base);
    let low = 0; let high = 1;
    for (let i = 0; i < 12; i++) { const mid = (low + high) / 2; if (contrast(mix(selected, target, mid), base) >= 4.5) { high = mid; } else { low = mid; } }
    return mix(selected, target, high);
  }
  private glass(): string { return '#00FFFFFF'; }
  private line(): string { return this.themePalette()?.line ?? alpha(this.ink(), this.dark ? .13 : .075); }
  private glassEdge(): string {
    const theme = this.themePalette();
    if (theme) { return theme.line; }
    if (this.mode === '超透') { return alpha(mix(this.surface(), '#FFFFFF', .75), this.dark ? .28 : .50); }
    const tint: string = this.canvasBackground === '纯色' ? this.canvasBackgroundColorValue() : this.surface();
    return alpha(mix(tint, this.ink(), .18), .32 * Math.max(.2, Math.min(1, this.glassOpacity / 100)));
  }
  private glassBorder(id: string = ''): GlassBorderPaint {
    return this.glassPaint('panel:' + id).border;
  }
  private targetGlassBorder(mode: string): GlassBorderPaint {
    switch (this.visualStyle) {
      case 'neumorphism': return { width: 1, color: alpha('#FFFFFF', this.dark ? .13 : .58) };
      case 'clay': return { width: 1, color: alpha('#FFFFFF', this.dark ? .1 : .58) };
      case 'paper':
      case 'industrial': return { width: 1, color: alpha(this.ink(), this.dark ? .28 : .18) };
      case 'brutalist': return { width: 1.8, color: alpha(this.ink(), .65) };
      case 'flat': return mode === '液体玻璃' ? { width: 1.6, color: '#00000000' } : { width: 1, color: this.glassEdge() };
      default: return { width: 1, color: this.glassEdge() };
    }
  }
  private styleEdgeWidth(): number { return this.visualStyle === 'brutalist' ? 1.8 : 1; }
  private round(value: number, id: string = ''): number {
    return value * this.surfaceRadius(this.material(id)) / 20;
  }
  private surfaceRadius(local?: MaterialChoice): number {
    const radius = this.themeOverridesMaterials() ? this.themePalette()?.radius ?? this.radius : this.radius;
    return local && !local.inheritRadius ? local.radius : radius * styleRadiusScale(this.visualStyle);
  }
  private label(section: string): string {
    return this.t(section === '灵感' ? '灵感收件箱' : section === '进行中' ? '小项目' : section === '实验' ? '实验室' : section === '收藏' ? '已收藏' : section);
  }
  private icon(section: string): number {
    return section === '概览' ? 0xf7c4 : section === '灵感' ? 0xf126 : section === '进行中' ? 0xf77d : section === '实验' ? 0xf33d : section === '收藏' ? 0xf5cf : 0xf696;
  }
  private summaryIcon(section: string): number {
    return section === '进行中' ? 0xe2a4 : section === '收藏' ? 0xeee5 : this.icon(section);
  }
  private navigate(section: string): void {
    if (this.workbenchFocusedId === 'workbench-search' || this.workbenchFocusedId === 'quick-capture-input') {
      this.getUIContext().getFocusController().clearFocus();
    }
    this.rememberWorkspace();
    const changed = section !== this.section;
    if (changed) {
      this.cancelWorkspaceRestore();
      this.queryNeedsRestore = section !== '回收站';
    }
    this.section = section; this.filter = '全部';
    this.restoreWorkspace();
    if (changed) { this.revealWorkspace(); }
  }
  private stopWorkspaceReveal(): void {
    const animator = this.workspaceRevealAnimator;
    this.workspaceRevealAnimator = undefined;
    this.workspaceRevealOpacity = 1;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* The view can detach during cancellation. */ }
    }
  }
  private revealWorkspace(): void {
    this.stopWorkspaceReveal();
    if (!this.pageAlive || !this.animateWorkspacePanels()) { return; }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 180, easing: 'linear', delay: 0, begin: 0, end: 1,
        fill: 'none', direction: 'normal', iterations: 1
      });
      this.workspaceRevealAnimator = animator;
      this.workspaceRevealOpacity = 0;
      animator.onFrame = (progress: number): void => {
        if (this.workspaceRevealAnimator === animator) { this.workspaceRevealOpacity = progress; }
      };
      const finish = (): void => {
        if (this.workspaceRevealAnimator !== animator) { return; }
        this.workspaceRevealAnimator = undefined;
        this.workspaceRevealOpacity = 1;
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) { this.stopWorkspaceReveal(); }
  }
  private animateWorkspacePanels(): boolean {
    return this.foreground && !this.textureMotionReduced && !this.settingsOpen && !this.settingsTransitionBusy;
  }
  private toggleSidebar(): void {
    this.sidebarExpanded = !this.sidebarExpanded;
    this.hoveredSection = '';
    this.persistAppearance();
  }
  private toggleAppearancePanel(): void {
    if (this.viewportWidth < 1050) { this.openSettings('设置', 'appearance-toggle'); return; }
    this.showAppearance = !this.showAppearance;
    this.persistAppearance();
  }
  private closeEditor(announce: boolean = false): void {
    if (this.quickCapturePhase === 'saving') { return; }
    if (this.businessWorking || this.businessPending()) { this.message = '请先核对原保存请求，完整编辑器仍保留。'; return; }
    if (this.attachmentWorking || this.pasteWorking) { this.message = '文件或粘贴操作尚未完成，请稍候。'; return; }
    if (this.busy || this.pending.length > 0 || this.draftWorking || this.draftRetirementUnknown || this.rawFork || this.rawForkWorking || this.editorBoundary) { this.message = '操作尚未确认，当前输入已保留。'; return; }
    if (this.taskEditId.length > 0) { this.message = '请先保存或取消待办重命名'; return; }
    this.keepDraftAndClose(announce);
  }
  private favoriteCard(c: CardView): void {
    if (!this.canChangeCard(c)) { return; }
    const cmd = new Command(); cmd.action = 'favorite'; cmd.id = c.id; cmd.source = c.source;
    cmd.operation = util.generateRandomUUID(true); cmd.now_ms = Date.now().toString(); cmd.flag = !c.favorite;
    this.submit(cmd);
  }
  private captureChanged(text: string, preview?: PreviewText): void {
    const composing = !!preview?.value.length;
    if (text !== this.capture || composing !== this.captureComposing) { this.captureEpoch++; }
    this.capture = text; this.captureComposing = composing;
  }
  private canCaptureIdea(): boolean {
    return this.builtinWritable && !this.quickCapturePhase && !this.captureComposing && this.capture.trim().length > 0 &&
      this.canUseSurfaceAction(false) && !this.dirty && !this.draftWorking && !this.draftRetiring && !this.draftRetirementUnknown;
  }
  private captureInputMatches(request: QuickCaptureRequest): boolean {
    return !this.captureComposing && this.captureEpoch === request.epoch && this.capture === request.input;
  }
  private async captureIdea(): Promise<void> {
    if (!this.canCaptureIdea()) { return; }
    const previous = this.captureRequest;
    if (previous && this.captureInputMatches(previous) &&
      this.draftRecords.some((record: DraftRecord): boolean => record.scope.draft_id === previous.draftId)) {
      this.message = '这条快捷记录已保留在草稿中，请从草稿继续。'; return;
    }
    const quick: QuickCaptureRequest = { input: this.capture, title: this.capture.trim(), epoch: this.captureEpoch,
      library: this.libraryScope, queryEpoch: this.workspaceSelectionEpoch,
      section: this.section, filter: this.filter, search: this.search, draftId: '' };
    const current = (): boolean => this.canUseSurfaceAction(false) && this.libraryScope === quick.library &&
      this.section === quick.section && this.captureInputMatches(quick);
    this.quickCapturePhase = 'checking'; this.message = '';
    try {
      // Check before allocating a new draft. The normal save path still
      // validates the entire publication and retains its exact request.
      await this.fieldPolicy.requireField('title', quick.title, current);
      if (!current()) { return; }
      this.quickCapturePhase = 'saving';
      if (!this.newCard(quick)) { return; }
      const draft = this.editorDraft!;
      this.captureRequest = quick;
      const owner = this.editorViewOwner;
      const mounted = this.ownsEditorView(owner) || await new Promise<boolean>((resolve: (ready: boolean) => void): void => {
        this.editorMountResolve = resolve;
      });
      if (mounted && this.foreground && this.editorDraft === draft && this.ownsEditorView(owner)) { await this.save(); }
    } catch (error) {
      if (current() || this.pageAlive && this.captureRequest === quick) { this.message = String(error); }
    } finally {
      this.quickCapturePhase = '';
      if (this.pageAlive && this.editorOpen && this.captureRequest === quick) {
        if (!this.message) { this.message = '快捷记录尚未保存，输入仍在编辑器中。'; }
        this.loadImports();
      }
    }
  }
  private completeCardCreation(draftId: string): void {
    const quick = this.captureRequest;
    if (quick && quick.draftId === draftId && quick.library === this.libraryScope) {
      this.captureRequest = undefined;
      if (this.captureInputMatches(quick)) { this.captureChanged(''); }
    }
    const query = this.creationQuery;
    if (!query || query.draftId !== draftId) { return; }
    this.creationQuery = undefined;
    // Clear only the query that opened this creation. Edits, restored drafts and
    // searches entered again while the original save was in flight keep their view.
    if (this.pageAlive && this.foreground && this.libraryScope === query.library &&
      this.workspaceSelectionEpoch === query.queryEpoch && this.section === query.section &&
      !this.searchComposing && this.search === query.search && this.filter === query.filter) {
      this.filter = '全部'; this.clearWorkspaceSearch();
    }
  }
  private menuItem(label: string, allowed: () => boolean, action: () => void): MenuElement {
    const enabled = allowed();
    return {
      value: this.t(label),
      enabled,
      action: () => {
        if (enabled && allowed()) {
          this.keyboardMenuAnchor = '';
          action();
        }
      }
    };
  }
  private actionItem(label: string, glyph: number, allowed: () => boolean, action: () => void): ActionMenuEntry {
    const item = this.menuItem(label, allowed, action);
    return { value: item.value, glyph, enabled: item.enabled, action: item.action };
  }
  private editorRecoveryAvailable(): boolean {
    return this.workbenchShortcutAvailable() && !this.busy && !this.pending && !this.businessWorking &&
      !this.draftActionBusy && !this.attachmentWorking;
  }
  private editorRecoveryMenu(): MenuElement[] {
    const allowed = (): boolean => this.editorRecoveryAvailable();
    const open = (action: () => void): (() => void) => (): void => {
      action();
      if (this.draftsOpen || this.importDecisionOpen) { this.rememberPaneFocus('workspace-drafts'); }
    };
    return [
      this.menuItem('保留的草稿', allowed, open(() => this.openDrafts())),
      this.menuItem('待核对编辑', allowed, open(() => this.openDrafts('edits'))),
      this.menuItem('核对附件放弃决定', allowed, open(() => this.openImportDecisions())),
      this.menuItem('草稿交接恢复', allowed, open(() => this.openDrafts('handoffs')))
    ];
  }
  private workbenchNavigationItems(): MenuElement[] {
    return ['概览', '灵感', '进行中', '实验', '收藏', '回收站'].map((section: string): MenuElement => ({
      value: this.label(section),
      action: (): void => {
        if (this.workbenchShortcutAvailable()) { this.keyboardMenuAnchor = ''; this.navigate(section); }
      }
    }));
  }
  private workbenchMenuOptions(anchor: string, placement?: Placement): MenuOptions {
    return { placement, showInSubWindow: false, backgroundColor: this.surface(), backgroundBlurStyle: BlurStyle.NONE,
      onWillDisappear: (): void => this.keyboardMenuDismissed(anchor) };
  }
  private cardContextMenuOptions(c: CardView): ContextMenuOptions {
    const anchor = 'card-context:' + c.id;
    const options = this.workbenchMenuOptions(anchor);
    options.onWillAppear = (): void => this.openWorkbenchMenu(anchor);
    return options;
  }
  private surfaceContextMenuOptions(id: string, settingsHome: boolean = false): ContextMenuOptions {
    const anchor = 'surface-context:' + id;
    const options = this.workbenchMenuOptions(anchor);
    options.onWillAppear = (): void => {
      if (!this.keyboardMenuAnchor && this.contextMenuAvailable(settingsHome)) { this.keyboardMenuAnchor = anchor; }
    };
    return options;
  }
  private initialWorkbenchMenuItem(items: MenuElement[], selected: string): number {
    const current = items.findIndex((item: MenuElement): boolean => item.enabled !== false && item.value === selected);
    return current >= 0 ? current : items.findIndex((item: MenuElement): boolean => item.enabled !== false);
  }
  @Builder
  private WorkbenchMenu(anchor: string, items: MenuElement[], selected: string = '') {
    Menu() {
      ForEach(items, (item: MenuElement, index: number) => {
        MenuItem({ content: item.value }).height(48).enabled(item.enabled !== false)
          .id('menu-option:' + anchor + ':' + index)
          .defaultFocus(index === this.initialWorkbenchMenuItem(items, selected))
          .selectIcon(selected.length > 0).selected(item.value === selected)
          .contentFont({ size: 14, family: this.fontFamily || 'HarmonyOS Sans' })
          .contentFontColor(this.ink()).onClick((): void => { item.action(); })
      }, (item: MenuElement): string => String(item.value))
    }.radius(this.round(12)).backgroundColor(this.surface())
  }
  private canUseSurfaceAction(settingsHome: boolean): boolean {
    return this.contextMenuAvailable(settingsHome) && !this.busy && !this.pending && !this.businessWorking && !this.businessPending();
  }
  private dailyTipIds(): string[] {
    return this.tipTexts.daily.length ? this.tipTexts.daily.map((row: TipItem) => row.id) : defaultDailyTipIds;
  }
  private dailyTipText(id: string): string {
    return this.tipTexts.daily.find((row: TipItem) => row.id === id)?.text ?? this.t(id);
  }
  private tipLines(id: string): string[] {
    return workspaceTipItems(this.tipTexts, id, this.locale).map((row: TipItem) => row.text);
  }
  private canChangeDaily(settingsHome: boolean, id?: string): boolean {
    return this.builtinWritable && this.canUseSurfaceAction(settingsHome) && !this.settingsTransitionBusy &&
      (settingsHome || (this.showAppearance && !this.codexFace)) &&
      (id === undefined || this.dailyTipIds().includes(id));
  }
  private setDailyCompletion(ids: string[], complete: boolean, settingsHome: boolean): void {
    if (!this.canChangeDaily(settingsHome)) { return; }
    const active = this.dailyTipIds();
    const selected = ids.filter((id: string) => active.includes(id) && this.daily.includes(id) !== complete);
    if (selected.length === 0) { return; }
    const retained = tipCompletion(this.daily, active).filter((id: string) => !selected.includes(id));
    this.daily = complete ? [...retained, ...selected] : retained;
    this.persistAppearance();
  }
  private dailyTaskMenu(id: string, settingsHome: boolean): ActionMenuEntry[] {
    const complete = !this.daily.includes(id);
    return [this.actionItem(complete ? '确认已完成' : '确认未完成', complete ? 0xe15a : 0xef53,
      () => this.canChangeDaily(settingsHome, id) && this.daily.includes(id) !== complete,
      () => this.setDailyCompletion([id], complete, settingsHome))];
  }
  @Builder
  private ActionLabel(item: ActionMenuEntry) {
    Row({ space: 12 }) {
      this.Glyph(() => item.glyph, 18, () => this.ink())
      Text(item.value).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontColor(this.ink())
        .wordBreak(WordBreak.BREAK_WORD).constraintSize({ maxWidth: Math.min(226, this.viewportWidth - 108) })
    }.padding({ left: 12, right: 12, top: 8, bottom: 8 }).constraintSize({ minHeight: 48 })
      .opacity(item.enabled === false ? .38 : 1)
  }
  @Builder
  private ActionMenu(anchor: string, items: ActionMenuEntry[]) {
    Menu() {
      ForEach(items, (item: ActionMenuEntry, index: number) => {
        MenuItem(this.ActionLabel(item)).enabled(item.enabled !== false)
          .id('menu-option:' + anchor + ':' + index).accessibilityText(String(item.value))
          .defaultFocus(index === this.initialWorkbenchMenuItem(items, ''))
          .onClick((): void => { item.action(); })
      }, (item: ActionMenuEntry, index: number): string =>
        index.toString() + ':' + item.glyph + ':' + String(item.value) + ':' + String(item.enabled))
    }.radius(this.round(12)).backgroundColor(this.surface())
  }
  private surfaceMenu(id: string, settingsHome: boolean = false): ActionMenuEntry[] {
    const section = this.section, library = this.libraryScope;
    const summary = summaryMaterialIds.includes(id);
    const sameSection = (): boolean => library === this.libraryScope && section === this.section &&
      (!summary || summaryMaterialId(this.section) === id);
    const current = (): boolean => sameSection() && this.contextMenuAvailable(settingsHome);
    const writable = (): boolean => this.builtinWritable && sameSection() && this.canUseSurfaceAction(settingsHome);
    const items: ActionMenuEntry[] = [];
    if (id === 'navigation') {
      for (const page of ['概览', '灵感', '进行中', '实验', '收藏', '回收站']) {
        items.push(this.actionItem(this.label(page), 0xf090, current, () => this.navigate(page)));
      }
    }
    if (id === 'hero' || id === 'empty' || summary) {
      items.push(this.actionItem('新建灵感', 0xe047, writable, () => { this.newCard(); }));
    }
    if (id === 'search' || summary) {
      items.push(this.actionItem('清空搜索', 0xe568, () => current() && (this.search.length > 0 || this.searchComposing),
        () => this.clearWorkspaceSearch()));
    }
    if (id === 'quick') {
      items.push(this.actionItem('新建灵感', 0xf22e, () => writable() && this.canCaptureIdea(), () => { this.captureIdea(); }));
    }
    if (id === 'daily') {
      const dailyWritable = (): boolean => sameSection() && this.canChangeDaily(settingsHome);
      items.push(this.actionItem('确认已完成', 0xe1f7, dailyWritable, () => this.setDailyCompletion(this.dailyTipIds(), true, settingsHome)));
      items.push(this.actionItem('确认未完成', 0xe531, dailyWritable, () => this.setDailyCompletion(this.dailyTipIds(), false, settingsHome)));
    }
    if (id === 'footer') {
      const show = !this.musicView.library.show_lyrics;
      items.push(this.actionItem('底部显示歌词', show ? 0xf06f9 : 0xe156,
        () => writable() && this.musicView.canWrite && show !== this.musicView.library.show_lyrics,
        () => { this.musicAction('lyrics_toggle', '', show ? 1 : 0); }));
    }
    // Keep the existing keyboard/menu anchor separate from Flutter's persisted component ID.
    const materialId = id === 'quick' ? 'quick-capture' : id;
    if (this.canConfigureMaterial(materialId)) {
      items.push(this.actionItem('组件与卡片 · 独立设置', 0xe683,
        () => writable() && this.canConfigureMaterial(materialId), () => this.beginMaterial(materialId)));
    }
    return items;
  }
  @Builder
  Glyph(code: () => number, size: number = 19, color: () => string = () => '#777184') {
    Text(String.fromCodePoint(code())).fontFamily('MorrowIcons').fontSize(size).fontColor(color())
      .width(size).height(size).textAlign(TextAlign.Center).accessibilityLevel('no')
  }
  @Builder
  Navigation() {
    Scroll() {
      Column() {
        Column() {
          Row({ space: 11 }) {
            Row() { this.Glyph(() => 0xf55c, 23, () => onAccent(this.accent())) }
              .width(32).height(32).justifyContent(FlexAlign.Center).backgroundColor(this.accent()).borderRadius(this.round(10.88))
            Text('Morrow').fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(23).minFontSize(15).maxFontSize(23)
              .fontWeight(600).fontColor(this.ink()).letterSpacing(-1).maxLines(1).layoutWeight(1)
          }.width('100%').padding({ left: 12 })
          Text(this.t('杂事有序，奇想自由。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).letterSpacing(1)
            .fontColor(this.muted()).width('100%').padding({ left: 13 }).margin({ top: 9, bottom: 42 })
          Text(this.t('我的空间')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).letterSpacing(1.5)
            .fontColor(this.muted()).width('100%').padding({ left: 13, bottom: 14 })
          ForEach(['概览', '灵感', '进行中', '实验'], (section: string) => { this.NavigationItem(section) })
          Divider().color(this.line()).strokeWidth(1).margin({ left: 12, right: 12, top: 14, bottom: 14 })
          this.NavigationItem('收藏')
          this.NavigationItem('回收站')
        }.width('100%')
        Column({ space: 22 }) {
          this.CornerTip()
          Row({ space: 10 }) {
            Text('D').fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.accent()).width(34).height(34)
              .textAlign(TextAlign.Center).backgroundColor(alpha(this.accent(), .13)).borderRadius(17)
            Column({ space: 3 }) {
              Text(this.t('个人工作台')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.ink())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.t('杂事有序，奇想自由。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            this.Glyph(() => 0xe402, 17, () => this.muted())
          }.width('100%')
        }.width('100%').padding({ top: 10 })
      }.width('100%').constraintSize({ minHeight: this.sidebarHeight }).justifyContent(FlexAlign.SpaceBetween)
        .padding({ left: 16, right: 16, top: 26, bottom: 16 })
    }.scrollBar(BarState.Off).align(Alignment.TopStart).height('100%').width(this.viewportWidth >= 1050 ? 208 : 176)
      .backgroundColor(this.glass()).backdropBlur(this.backdropRadius(this.glassPaint('panel:navigation').blur))
      .linearGradient(this.glassPaint('panel:navigation').gradient)
      .overlay(this.Rim('navigation', 26))
      .onAreaChange((_, area: Area) => {
        this.sidebarHeight = Number(area.height);
        this.rememberSurface('navigation', 26, area);
      })
      .borderRadius(this.glassCorner(26, 'panel:navigation')).border(this.glassBorder('navigation'))
      .id('component-menu-navigation').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'navigation'))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:navigation', this.surfaceMenu('navigation')),
        ResponseType.RightClick, this.surfaceContextMenuOptions('navigation'))
      .bindMenu(this.keyboardMenuAnchor === 'navigation',
        this.ActionMenu('navigation', this.surfaceMenu('navigation')), this.workbenchMenuOptions('navigation', Placement.BottomLeft))
  }
  @Builder
  NavigationItem(section: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 11 }) {
        this.Glyph(() => this.icon(section), 18, () => this.section === section ? this.accent() : this.muted())
        Text(this.label(section)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontWeight(this.section === section ? 600 : 400)
          .fontColor(this.section === section ? this.accent() : this.muted()).layoutWeight(1)
        if (section === '灵感') {
          Text(this.cards.filter((c: CardView) => !c.deleted && c.category === '灵感').length.toString())
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
        }
      }.width('100%').padding({ left: 12, right: 12, top: 13, bottom: 13 })
    }.padding(0).width('100%').height(undefined).margin({ bottom: 5 }).borderRadius(this.round(12))
      .backgroundColor(this.section === section ? alpha(this.accent(), .13) :
        this.hoveredSection === section ? alpha(this.accent(), .065) : Color.Transparent)
      .animation({ duration: this.animateWorkspacePanels() ? 220 : 0, curve: Curve.EaseInOut })
      .overlay(this.AppearanceControlRelief('nav:' + section, this.section === section ? -1 : 0, this.round(12)))
      .onAreaChange((_, area: Area) => this.rememberSurface('control:nav:' + section, 0, area))
      .id('nav:' + section).accessibilityText(this.label(section)).accessibilitySelected(this.section === section)
      .focusBox(this.appearanceFocusBox()).onClick(() => this.navigate(section))
      .onHover((hovered: boolean) => {
        if (hovered) { this.hoveredSection = section; }
        else if (this.hoveredSection === section) { this.hoveredSection = ''; }
      })
  }
  @Builder
  CornerTip() {
    Column({ space: 9 }) {
      this.Glyph(() => 0xf02af, 23, () => this.accent())
      RotatingTip({ lines: this.tipLines('corner-tips'), rotationEnabled: this.sidebarExpanded && this.workbenchShortcutAvailable() && !this.textureMotionReduced,
        family: this.fontFamily || 'HarmonyOS Sans', textSize: 10, textLineHeight: 18, color: this.muted() })
    }.alignItems(HorizontalAlign.Start).padding(14).width('100%').borderRadius(this.glassCorner(16, 'panel:corner-tips'))
      .backgroundColor(this.glass()).linearGradient(this.glassPaint('panel:corner-tips').gradient)
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:corner-tips').blur)).overlay(this.Rim('corner-tips', 16))
      .onAreaChange((_, area: Area) => this.rememberSurface('corner-tips', 16, area))
      .border(this.glassBorder('corner-tips'))
      .id('component-menu-corner-tips').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'corner-tips'))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:corner-tips', this.surfaceMenu('corner-tips')),
        ResponseType.RightClick, this.surfaceContextMenuOptions('corner-tips'))
      .bindMenu(this.keyboardMenuAnchor === 'corner-tips',
        this.ActionMenu('corner-tips', this.surfaceMenu('corner-tips')), this.workbenchMenuOptions('corner-tips', Placement.BottomLeft))
  }
  @Builder
  Header() {
    Row({ space: 8 }) {
      if (this.viewportWidth < 760) {
        Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf8b6, 24, () => this.ink()) }
          .width(40).height(38).padding(0).backgroundColor(Color.Transparent).accessibilityText(this.t('导航')).id('workspace-navigation')
          .bindTips(this.t('导航')).focusOnTouch(true).enabled(this.workbenchShortcutAvailable())
          .onClick((): void => this.openWorkbenchMenu('workbench-menu:navigation'))
          .bindMenu(this.keyboardMenuAnchor === 'workbench-menu:navigation',
            this.WorkbenchMenu('workbench-menu:navigation', this.workbenchNavigationItems()),
            this.workbenchMenuOptions('workbench-menu:navigation', Placement.BottomLeft))
      } else {
        Button({ type: ButtonType.Normal }) {
          Row() { this.Glyph(() => 0xf63a, 19, () => this.muted()) }
            .rotate({ angle: this.sidebarExpanded ? 0 : 180 }).animation({ duration: this.animateWorkspacePanels() ? 340 : 0 })
        }.width(40).height(38).padding(0).backgroundColor(Color.Transparent).id('sidebar-toggle')
          .accessibilityText(this.t(this.sidebarExpanded ? '收起侧边栏' : '展开侧边栏'))
          .bindTips(this.t(this.sidebarExpanded ? '收起侧边栏' : '展开侧边栏')).onClick(() => this.toggleSidebar())
        Flex({ alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(9) } }) {
          this.Glyph(() => 0xf3bd, 16, () => this.muted())
          Text(this.t('工作台')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted())
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          Text('/').fontSize(11).fontColor(this.muted()).flexShrink(0)
          Text(this.label(this.section)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.ink())
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        }.layoutWeight(1)
      }
      Row({ space: 8 }) {
        this.Glyph(() => 0xe567,  17, () => this.muted())
        TextInput({ controller: this.workspaceSearchController, text: this.search, placeholder: this.t('搜索你的奇思妙想…') })
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).placeholderFont({ size: 11 }).fontColor(this.ink())
          .caretColor(this.accent()).selectedBackgroundColor(alpha(this.accent(), .22))
          .placeholderColor(this.muted()).backgroundColor(Color.Transparent).padding(0).height(38).layoutWeight(1)
          .id('workbench-search').enableKeyboardOnFocus(this.workspaceInputAutoKeyboard())
          .customKeyboard(this.workspaceUsesHardwareKeyboard() ? HardwareKeyboard : undefined)
          .onFocus(() => this.trackWorkbenchFocus('workbench-search', true))
          .onBlur(() => this.trackWorkbenchFocus('workbench-search', false))
          .onKeyPreIme((event: KeyEvent) => this.showKeyboardMenu(event, 'search'))
          .onChange((value: string, preview?: PreviewText) => this.workspaceSearchChanged(value, preview))
        if (this.search.length === 0 && !this.searchComposing) {
          Text(this.t('Ctrl K')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted())
        } else {
          Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xe16a, 14, () => this.muted()) }
            .width(32).height(32).padding(0).backgroundColor(Color.Transparent)
            .id('workbench-clear-search').accessibilityText(this.t('清空搜索')).bindTips(this.t('清空搜索')).onClick(() => this.clearWorkspaceSearch())
        }
      }.padding({ left: 12, right: 12 }).height(38).width(this.viewportWidth >= 760 ? 246 : undefined)
        .layoutWeight(this.viewportWidth >= 760 ? 0 : 1).borderRadius(this.glassCorner(12, 'panel:search')).backgroundColor(this.glass())
        .backdropBlur(this.backdropRadius(this.glassPaint('panel:search').blur))
        .linearGradient(this.glassPaint('panel:search').gradient).overlay(this.Rim('search', 12))
        .onAreaChange((_, area: Area) => this.rememberSurface('search', 12, area))
        .border(this.glassBorder('search'))
        .id('component-menu-search').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'search'))
        .bindContextMenuByResponseType(this.ActionMenu('surface-context:search', this.surfaceMenu('search')),
          ResponseType.RightClick, this.surfaceContextMenuOptions('search'))
        .bindMenu(this.keyboardMenuAnchor === 'search',
          this.ActionMenu('search', this.surfaceMenu('search')), this.workbenchMenuOptions('search', Placement.BottomLeft))
      this.WorkspaceKeyboardToggle('workspace-soft-keyboard', () => this.workbenchShortcutAvailable())
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf7ef, 19, () => this.muted()) }
        .width(40).height(38).backgroundColor(Color.Transparent).id('workspace-drafts').focusOnTouch(true)
        .accessibilityText(this.t('待核对编辑')).bindTips(this.t('待核对编辑')).enabled(this.editorRecoveryAvailable())
        .onClick((): void => { if (this.editorRecoveryAvailable()) { this.openWorkbenchMenu('editor-recovery'); } })
        .bindMenu(this.keyboardMenuAnchor === 'editor-recovery',
          this.WorkbenchMenu('editor-recovery', this.editorRecoveryMenu()),
          this.workbenchMenuOptions('editor-recovery', Placement.BottomRight))
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf0258,  19, () => this.muted()) }
        .width(40).height(38).backgroundColor(Color.Transparent).id('appearance-toggle')
        .accessibilityText(this.t(this.viewportWidth >= 1050 && this.showAppearance ? '收起外观设置' : '显示外观设置'))
        .bindTips(this.t(this.viewportWidth >= 1050 && this.showAppearance ? '收起外观设置' : '显示外观设置'))
        .onClick(() => this.toggleAppearancePanel())
    }.width('100%').height(40)
      .keyboardShortcut('k', [ModifierKey.CTRL], () => this.focusWorkbenchSearch())
      .keyboardShortcut('n', [ModifierKey.CTRL], () => this.newCardFromShortcut())
  }
  private greetingActionLimit(): number {
    // Keep room for the headline even with a long translation or a large font.
    return Math.max(86, this.contentWidth * .42);
  }
  private greetingTitle(): string {
    if (this.section !== '概览') { return this.label(this.section); }
    const title = this.t('让想法，自由生长。');
    if (this.locale !== 'zh') { return title; }
    // Balanced CJK wrapping can split 自由. Prefer the comma when the full
    // headline doesn't fit beside the button (30 padding + 17 icon + 7 gap).
    const context = this.getUIContext();
    const measure = context.getMeasureUtils();
    const family = this.fontFamily || 'HarmonyOS Sans';
    const label = context.px2vp(measure.measureText({ textContent: this.t('新建灵感'), fontFamily: family, fontSize: 11 }));
    const width = context.px2vp(measure.measureText({
      textContent: title, fontFamily: family, fontSize: 27, fontWeight: 600, letterSpacing: -.7
    }));
    const available = this.contentWidth - Math.min(this.greetingActionLimit(), 54 + Math.ceil(label)) - 12;
    return width > available ? title.replace('，', '，\n') : title;
  }
  @Builder
  Greeting() {
    Row({ space: 12 }) {
      Column() {
        Text(this.t('A LITTLE SPACE FOR BIG IDEAS')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).letterSpacing(2).fontColor(this.accent())
        Text(this.greetingTitle()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(27).lineHeight('35.1fp')
          .wordBreak(WordBreak.BREAK_WORD).lineBreakStrategy(LineBreakStrategy.BALANCED).fontWeight(600).letterSpacing(-.7)
          .fontColor(this.ink()).margin({ top: 9 }).id('workspace-headline')
          .accessibilityText(this.section === '概览' ? this.t('让想法，自由生长。') : this.label(this.section))
        Text(this.t('收纳日常的零碎，也留住灵光一闪。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.muted()).margin({ top: 8 })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button({ type: ButtonType.Normal }) {
        Row({ space: 7 }) {
          this.Glyph(() => 0xe047, 17, () => onAccent(this.accent()))
          Text(this.t('新建灵感')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(onAccent(this.accent()))
            .wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
        }.hitTestBehavior(HitTestMode.None)
      }.id('workspace-new-card').height(LayoutPolicy.wrapContent).constraintSize({ maxWidth: this.greetingActionLimit() })
        .padding({ left: 15, right: 15, top: 17, bottom: 17 }).borderRadius(this.round(12)).backgroundColor(this.accent())
        .accessibilityText(this.t('新建灵感')).focusBox(this.appearanceFocusBox())
        .onFocus(() => this.trackWorkbenchFocus('workspace-new-card', true)).onBlur(() => this.trackWorkbenchFocus('workspace-new-card', false))
        .enabled(this.builtinWritable && this.ready && !this.busy).onClick(() => this.newCard())
    }.width('100%')
  }
  private heroTrailingInset(): number {
    if (this.themeView.presentation) { return 25; }
    // The orb extends about 100 vp left of its center, which sits 1 or
    // 126 vp from the right. Let translated text wrap before the rings.
    // Keep 220 vp for copy where possible, even with a narrow split view.
    return Math.max(25, Math.min(this.contentWidth - 25 - 220, this.contentWidth < 520 ? 102 : 227));
  }
  @Builder
  Hero() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.End }) {
        if (this.themeView.presentation) {
          ForEach([this.themeView.presentation], (theme: ThemePresentation) => {
            if (theme.artwork && theme.description.artwork) {
              ThemeArtwork({ picture: theme.artwork, sourceWidth: theme.description.artwork.width,
                sourceHeight: theme.description.artwork.height }).id('theme-hero-artwork')
                .width(this.contentWidth < 520 ? '100%' : Math.min(this.contentWidth * .57, 381))
                .height('100%').opacity(this.contentWidth < 520 ? .18 : 1)
            }
          }, (theme: ThemePresentation): string => theme.entry.digest)
        } else {
          IdeaOrb({ themeColor: this.compassPreviewFor('theme') || this.themeColor, toneGray: this.theme === '自定义' ? this.toneGray : undefined,
            accent: this.accent() }).id('hero-orb')
            .position({ right: this.contentWidth < 520 ? -145 : -20, top: 0 }).opacity(this.contentWidth < 520 ? .24 : 1)
        }
      }.width('100%').height(Math.max(this.themeView.presentation ? 254 : 214, this.heroContentHeight))
        .borderRadius(this.glassCorner(23, 'panel:hero')).clip(true).hitTestBehavior(HitTestMode.None)
      Column() {
        Row({ space: 7 }) {
          Circle().width(5).height(5).fill(this.accent())
          Text(this.themeView.presentation?.description.caption[this.locale] ??
            this.themeView.presentation?.description.caption['en'] ?? this.t('让可能性发生'))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(8).letterSpacing(1.6).fontColor(this.accent())
            .wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
        }
        Text(this.t('还没成形，也没关系。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(21).fontWeight(FontWeight.Medium).fontColor(this.ink()).margin({ top: 20 })
        Text(this.t('一个念头、一件小事、一个「万一呢」。\n这里是它们开始的地方。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).lineHeight(20.35).fontColor(this.muted()).margin({ top: 10 })
        Button({ type: ButtonType.Normal }) {
          Row({ space: 10 }) {
            Text(this.t('记录此刻的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
              .fontWeight(600).fontColor(this.accent()).wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
            this.Glyph(() => 0xf57a, 15, () => this.accent())
          }.hitTestBehavior(HitTestMode.None)
        }.id('hero-capture').accessibilityText(this.t('记录此刻的想法'))
          .backgroundColor(Color.Transparent).borderRadius(this.round(8)).height(LayoutPolicy.wrapContent)
          .padding({ top: 5, bottom: 5, left: 0, right: 0 }).margin({ top: 20 }).focusBox(this.appearanceFocusBox())
          .onFocus(() => this.trackWorkbenchFocus('hero-capture', true)).onBlur(() => this.trackWorkbenchFocus('hero-capture', false))
          .enabled(this.builtinWritable && this.ready && !this.busy).onClick(() => this.newCard())
      }.alignItems(HorizontalAlign.Start).padding({ top: 25, bottom: 25, left: 25, right: this.heroTrailingInset() })
        .width('100%').height(LayoutPolicy.wrapContent)
        .onAreaChange((_, area: Area): void => {
          const height = Number(area.height);
          if (Number.isFinite(height) && height > 0 && height !== this.heroContentHeight) { this.heroContentHeight = height; }
        })
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: this.themeView.presentation ? 254 : 214 })
      .borderRadius(this.glassCorner(23, 'panel:hero'))
      .backgroundColor(this.glass()).backdropBlur(this.backdropRadius(this.glassPaint('panel:hero').blur))
      .linearGradient(this.glassPaint('panel:hero').gradient)
      .overlay(this.Rim('hero', 23))
      .onAreaChange((_, area: Area) => this.rememberSurface('hero', 23, area))
      .border(this.glassBorder('hero'))
      .id('component-menu-hero').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'hero'))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:hero', this.surfaceMenu('hero')),
        ResponseType.RightClick, this.surfaceContextMenuOptions('hero'))
      .bindMenu(this.keyboardMenuAnchor === 'hero',
        this.ActionMenu('hero', this.surfaceMenu('hero')), this.workbenchMenuOptions('hero', Placement.BottomLeft))
  }
  private introText(): string {
    return this.section === '灵感' ? '先接住，再整理。把值得继续的念头转成小项目。' :
      this.section === '进行中' ? '用清单推动进展。每一个完成的小步，都在靠近结果。' :
      this.section === '实验' ? '从一个假设开始，保留尝试、观察和意外发现。' :
      this.section === '收藏' ? '喜欢的文字、图像与文件，集中收在这里。' : '删除后 8 秒内，可在卡片中撤销。';
  }
  private statLabel(completed: boolean): string {
    if (this.section === '灵感') { return completed ? '已经整理' : '等待整理'; }
    if (this.section === '进行中') { return completed ? '已经完成' : '正在推进'; }
    if (this.section === '实验') { return completed ? '已有记录' : '等待验证'; }
    return completed ? '收藏附件' : '收藏记录';
  }
  private statCount(completed: boolean): number {
    if (this.section === '收藏' && completed) {
      return this.cards.reduce((total: number, c: CardView) => !c.deleted && c.favorite ? total + c.assets.length : total, 0);
    }
    return this.cards.filter((c: CardView) => {
      if (c.deleted) { return false; }
      if (this.section === '收藏') { return c.favorite; }
      if (c.category !== this.section) { return false; }
      if (this.section === '实验') { return completed ? c.conclusion.length > 0 : c.stage === '待验证'; }
      const done = c.stage === (this.section === '灵感' ? '已整理' : '已完成');
      return completed ? done : !done;
    }).length;
  }
  @Builder
  PageIntro(id: string) {
    Column({ space: 18 }) {
      Row({ space: 16 }) {
        this.Glyph(() => this.summaryIcon(this.section), 28, () => this.accent())
        Text(this.t(this.introText())).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(21.6).fontColor(this.muted()).layoutWeight(1)
      }.width('100%')
      if (this.section !== '回收站') {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(24), cross: LengthMetrics.vp(10) } }) {
          Text(`${this.t(this.statLabel(false))}  ${this.statCount(false)}`).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink())
          Text(`${this.t(this.statLabel(true))}  ${this.statCount(true)}`).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink())
        }.width('100%')
      }
    }.alignItems(HorizontalAlign.Start).padding(22).width('100%').backgroundColor(this.glass())
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:' + id).blur)).linearGradient(this.glassPaint('panel:' + id).gradient)
      .overlay(this.Rim(id))
      .onAreaChange((_, area: Area) => this.rememberSurface(id, 20, area))
      .borderRadius(this.glassCorner(20, 'panel:' + id)).border(this.glassBorder(id))
      .id('component-menu-summary').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, id))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:' + id, this.surfaceMenu(id)),
        ResponseType.RightClick, this.surfaceContextMenuOptions(id))
      .bindMenu(this.keyboardMenuAnchor === id,
        this.ActionMenu(id, this.surfaceMenu(id)), this.workbenchMenuOptions(id, Placement.BottomLeft))
  }
  private cardSortItems(): MenuElement[] {
    const section = this.section; const scope = this.libraryScope;
    return ['自定义顺序', '默认顺序', '收藏优先', '标题'].map((value: string): MenuElement =>
      this.menuItem(this.localizedSort(value), () => this.section === section && this.libraryScope === scope &&
        this.canSelectSort() && (value !== '自定义顺序' || !!cardOrderPage(section)),
        () => { this.selectCardSort(value); }));
  }
  private cardSortTip(): string {
    const hint = this.canOrderCards() ? this.t('长按卡片可拖拽排序') : this.localizedSort(this.sortLabel());
    return this.t('排序') + ' · ' + hint;
  }
  @Builder
  private CollectionFilterRelief(filter: string) {
    if (this.filter === filter) {
      RecessedGlassRelief({ frame: this.glassPaint().relief, depthMultiplier: -.8, radius: this.glassCorner(8) })
    }
  }
  @Builder
  CollectionHeader() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(12) } }) {
      Row({ space: 8 }) {
        Text(this.section === '概览' ? this.t('最近的念头') : this.label(this.section)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(15).fontWeight(600).fontColor(this.ink())
        Text(this.section !== '回收站' && this.queryPhase !== 'ready' && !this.queryRefreshing ? '…' :
          this.visibleCards().length.toString().padStart(2, '0')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(10).fontColor(this.muted()).id('workspace-result-count')
      }
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(4), cross: LengthMetrics.vp(4) } }) {
        ForEach(this.pageFilters(), (f: string) => {
          Button(this.t(f), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(10).fontWeight(FontWeight.Normal).fontColor(this.filter === f ? this.accent() : this.muted())
            .height(28).padding({ left: 11, right: 11 }).margin({ left: 4 }).borderRadius(this.glassCorner(8))
            .backgroundColor(this.filter === f ? alpha(this.accent(), .13) : Color.Transparent)
            .animation({ duration: this.animateWorkspacePanels() ? 200 : 0, curve: Curve.Linear })
            .overlay(this.CollectionFilterRelief(f)).focusBox(this.appearanceFocusBox())
            .id('workspace-filter:' + f).accessibilitySelected(this.filter === f)
            .onClick(() => { this.filter = f; })
        }, (f: string) => f)
      }.width(LayoutPolicy.wrapContent).id('workspace-filters')
    }.width('100%').margin({ bottom: 6 }).id('workspace-collection-header')
    Row({ space: 8 }) {
      if (this.orderWorking) { Text(this.t('正在保存顺序…')).fontSize(10).fontColor(this.muted()) }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 5 }) {
          this.Glyph(() => this.sortLabel() === '自定义顺序' ? 0xf6e3 : 0xf01a8, 13, () => this.muted())
          Text(this.localizedSort(this.sortLabel())).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(10).fontColor(this.muted())
        }
      }.padding(6).height(28).backgroundColor(Color.Transparent).id('card-sort').enabled(this.canSelectSort()).focusOnTouch(true)
        .accessibilityText(this.t('排序') + ' · ' + this.localizedSort(this.sortLabel()))
        .bindTips(this.cardSortTip())
        .onClick((): void => { if (this.canSelectSort()) { this.openWorkbenchMenu('workbench-menu:sort'); } })
        .bindMenu(this.keyboardMenuAnchor === 'workbench-menu:sort',
          this.WorkbenchMenu('workbench-menu:sort', this.cardSortItems(), this.localizedSort(this.sortLabel())),
          this.workbenchMenuOptions('workbench-menu:sort', Placement.BottomRight))
    }.width('100%').justifyContent(FlexAlign.End)
    if (this.orderError) { Text(this.t('卡片顺序未能保存') + ' · ' + this.t(this.orderError)).fontSize(11).fontColor(this.muted()).width('100%') }
    if (this.sortLabel() === '自定义顺序' && this.canOrderCards()) {
      Text(this.t('长按卡片可拖拽排序')).fontSize(10).fontColor(this.muted()).width('100%')
    }
  }
  @Builder
  DragPreview(label: string) {
    ReorderPreview(label, this.fontFamily || 'HarmonyOS Sans', this.ink(), this.accent(), this.surface(), this.round(14))
  }
  @Builder
  ReorderGuide(prefix: string, insertion: DragInsertion) {
    ReorderLine(prefix + insertion.side + ':' + insertion.target, insertion.side, this.accent())
  }
  private cardFavoriteLabel(c: CardView): string {
    const title = c.title?.trim() || this.t('还没起名字的想法');
    return this.t(c.favorite ? '取消收藏 {title}' : '收藏 {title}').split('{title}').join(title);
  }
  private cardMenu(c: CardView): ActionMenuEntry[] {
    const section = this.section, library = this.libraryScope;
    const current = (): boolean => section === this.section && library === this.libraryScope &&
      this.workbenchShortcutAvailable() && !this.workspaceQueryPending() && this.workspaceCards.indexOf(section, c.id) !== -1 &&
      this.cards.some((card: CardView): boolean => card.id === c.id && card.source === c.source &&
        card.revision === c.revision && card.deleted === c.deleted);
    const writable = (): boolean => this.builtinWritable && current();
    const canChange = (): boolean => writable() && this.canChangeCard(c);
    const items: ActionMenuEntry[] = [this.actionItem('查看', 0xe45c, current, () => this.openDetail(c))];
    if (!c.deleted) {
      items.push(this.actionItem('前移卡片', 0xe0a0, () => writable() && this.canNudge(c, -1), () => this.nudgeCard(c, -1)),
        this.actionItem('后移卡片', 0xe097, () => writable() && this.canNudge(c, 1), () => this.nudgeCard(c, 1)),
        this.actionItem('编辑', 0xf00d, canChange, () => { this.select(c); }));
    }
    items.push(this.actionItem('复制', 0xef7f, current, () => { this.copyCard(c, library); }));
    if (!c.deleted) {
      if (c.category === '灵感') {
        items.push(this.actionItem('转为项目', 0xe20a, canChange, () => this.cardAction(c, 'category')));
      }
      items.push(this.actionItem('删除', 0xe1bb, canChange, () => this.deleteCard(c)),
        this.actionItem(this.cardFavoriteLabel(c), c.favorite ? 0xeee4 : 0xeee0, canChange, () => this.favoriteCard(c)));
      const materialId = 'card:' + c.id;
      if (this.canConfigureMaterial(materialId)) {
        items.push(this.actionItem('组件与卡片 · 独立设置', 0xe683,
          () => writable() && this.canUseSurfaceAction(false) && this.canConfigureMaterial(materialId),
          () => this.beginMaterial(materialId, 'card-menu:' + c.id)));
      }
      items.push(this.actionItem('引用到 Codex', 0xe380, canChange, () => this.showCodex(c)));
    } else if (this.undoOpen(c)) {
      items.push(this.actionItem('撤销删除（8秒内）', 0xe68c, () => writable() && !this.busy && !this.pending &&
        this.undoOpen(c), () => this.restoreDeleted(c)));
    }
    items.push(this.actionItem('复制卡片 ID', 0xe640, current, () => {
      this.message = this.t(writeLocalPlainText(c.id) ? '已复制卡片 ID' : '卡片 ID 未能复制，请重试。');
    }));
    return items;
  }
  private overviewBadge(c: CardView): CardBadgePaint {
    const custom = this.compassPreviewFor('theme') || this.themeColor;
    return cardBadgePaint(c.color, this.dark, this.themePalette()?.secondary, custom ? this.accent() : undefined,
      this.theme === '自定义' ? this.toneGray : undefined);
  }
  @Builder
  IdeaCard(c: CardView, placement: WorkspaceCard) {
    Column() {
      Row() {
        Row() { this.Glyph(() => cardGlyph(c.icon), 19, () => this.overviewBadge(c).icon) }.justifyContent(FlexAlign.Center)
          .width(34).height(34).backgroundColor(this.overviewBadge(c).iconBackground).borderRadius(this.round(11))
        Blank()
        this.CardMore(c)
        Button({ type: ButtonType.Normal }) {
          FavoriteMark({ favorite: c.favorite, revision: c.revision, swap: placement.favoriteSwap,
            active: this.liquidMotionEnabled() && this.workbenchShortcutAvailable() && !this.workspaceQueryPending(),
            selectedColor: this.accent(), idleColor: alpha(this.muted(), .5) })
        }.width(32).height(32).padding(0).backgroundColor(Color.Transparent).id('card-favorite:' + c.id)
          .accessibilityText(this.cardFavoriteLabel(c)).accessibilitySelected(c.favorite)
          .bindTips(this.cardFavoriteLabel(c))
          .enabled(this.canChangeCard(c)).onClick(() => this.favoriteCard(c))
      }.width('100%')
      this.CardTitle(c, 14, 1, 14)
      Text(c.description).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).lineHeight(19.8).fontColor(this.muted())
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 8 })
      if (c.assets.length > 0) {
        Text(cardAttachmentLabel(c.assets, this.t('附件 {count} · {name}'))).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(10).fontColor(this.accent()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%').margin({ top: 10 }).id('card-attachment-hint:' + c.id)
      }
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween,
        space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(12) } }) {
        Text(this.t(c.category)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.overviewBadge(c).category)
          .padding({ left: 7, right: 7, top: 4, bottom: 4 }).backgroundColor(this.overviewBadge(c).categoryBackground)
          .borderRadius(this.round(5))
        if (cardCreationMillis(c.created_at_unix_ms) !== undefined) {
          CardCreationTime({ created: cardCreationMillis(c.created_at_unix_ms)!, locale: this.locale,
            labelId: 'card-time:' + c.id, family: this.fontFamily || 'HarmonyOS Sans', muted: this.muted(),
            active: this.foreground && !this.settingsPaneVisible && !this.workspaceQueryPending() &&
              !this.detailId && !this.editorOpen })
        } else {
          Text(this.t(c.stage)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted())
        }
      }.width('100%').margin({ top: 19 })
      if (this.section !== '概览' && c.tasks.length > 0) {
        Text(`待办  ${c.tasks.filter((t: TaskView) => t.completion === 1).length} / ${c.tasks.length}`).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted()).margin({ top: 12 })
      }
    }.alignItems(HorizontalAlign.Start).padding({ left: 19, right: 13, top: 16, bottom: 17 }).width('100%')
      .backgroundColor(this.glass()).backdropBlur(this.backdropRadius(this.glassPaint('panel:card:' + c.id).blur))
      .linearGradient(this.glassPaint('panel:card:' + c.id).gradient)
      .overlay(this.Rim('card:' + c.id, 19))
      .onAreaChange((_, area: Area) => this.rememberSurface('card:' + c.id, 19, area))
      .borderRadius(this.glassCorner(19, 'panel:card:' + c.id)).border(this.glassBorder('card:' + c.id))
      .id('card-context:' + c.id).focusable(true).onClick(() => this.openDetail(c))
      .onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'card:' + c.id))
      .bindContextMenuByResponseType(this.ActionMenu('card-context:' + c.id, this.cardMenu(c)),
        ResponseType.RightClick, this.cardContextMenuOptions(c))
      .bindMenu(this.keyboardMenuAnchor === 'card:' + c.id, this.ActionMenu('card:' + c.id, this.cardMenu(c)),
        this.workbenchMenuOptions('card:' + c.id, Placement.BottomLeft))
  }
  @Builder
  WorkspaceHeader() {
    Column() {
      this.Greeting()
      Column() {
        if (this.section === '概览') { this.Hero() }
        else { ForEach([summaryMaterialId(this.section)], (id: string) => { this.PageIntro(id) }, (id: string) => id) }
      }.width('100%').margin({ top: 24, bottom: 28 })
      this.CollectionHeader()
    }.width('100%').padding({ bottom: 16 })
  }
  @Builder
  WorkspaceStatus() {
    if (this.workspaceQueryPending() || this.queryPhase === 'failed') {
      Column({ space: 12 }) {
        if (this.queryPhase === 'loading') {
          WorkspaceQueryProgress({ accent: this.accent(),
            animate: this.foreground && !this.settingsPaneVisible && !this.searchComposing && !this.textureMotionReduced })
          Text(this.t('正在筛选…')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.muted())
            .id('query-loading')
        } else {
          Text(this.t(this.queryCapacity ? '查询历史容量已满' : this.queryTerminal ? '此次筛选已终止' : '尚未确认筛选结果'))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.muted())
            .id('query-error')
          if (this.queryCapacity) {
            Text(this.t('已有内容已保留。此版本尚不支持清理查询历史。'))
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.muted())
              .textAlign(TextAlign.Center).padding({ left: 16, right: 16 })
          }
          Button(this.t(this.queryCapacity ? '重新检查' : this.queryTerminal ? '重新筛选' : '重试筛选'), { type: ButtonType.Normal })
            .fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .id('query-retry').onClick(() => this.queries.retry())
        }
      }.width('100%').height(160).justifyContent(FlexAlign.Center).backgroundColor(this.glass())
        .borderRadius(this.glassCorner(20, 'panel:query-status')).backdropBlur(this.backdropRadius(this.glassPaint('panel:query-status').blur))
        .linearGradient(this.glassPaint('panel:query-status').gradient)
        .overlay(this.Rim('query-status', 20))
        .onAreaChange((_, area: Area) => this.rememberSurface('query-status', 20, area))
        .border(this.glassBorder('query-status'))
    } else if (this.visibleCards().length === 0) {
      Column({ space: 12 }) {
        this.Glyph(() => 0xf013c, 24, () => this.muted())
        Text(this.t('这里还没有匹配的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.muted()).id('query-empty')
        Button(this.t('查看全部'), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent).id('workbench-show-all')
          .onClick(() => { this.clearWorkspaceSearch(); this.navigate('概览'); })
      }.width('100%').height(160).justifyContent(FlexAlign.Center).backgroundColor(this.glass()).borderRadius(this.glassCorner(20, 'panel:empty'))
        .backdropBlur(this.backdropRadius(this.glassPaint('panel:empty').blur)).linearGradient(this.glassPaint('panel:empty').gradient)
        .overlay(this.Rim('empty', 20))
        .onAreaChange((_, area: Area) => this.rememberSurface('empty', 20, area))
        .border(this.glassBorder('empty'))
        .id('component-menu-empty').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'empty'))
        .bindContextMenuByResponseType(this.ActionMenu('surface-context:empty', this.surfaceMenu('empty')),
          ResponseType.RightClick, this.surfaceContextMenuOptions('empty'))
        .bindMenu(this.keyboardMenuAnchor === 'empty',
          this.ActionMenu('empty', this.surfaceMenu('empty')), this.workbenchMenuOptions('empty', Placement.BottomLeft))
    }
  }
  // The dock and its top gap share Flutter's 94 vp tail with Quick Capture.
  private workspaceFooterInset(): number {
    return this.workspaceKeyboardVisible ? 0 : 8 + this.workspaceFooterHeight;
  }
  private quickCaptureBottom(): number {
    return Math.max(0, 94 - this.workspaceFooterInset());
  }
  @Builder
  WorkspaceFooter() {
    Column() {
      Row() {
        this.Glyph(() => 0xf030f, 22, () => this.accent())
        Blank().width(10).flexGrow(0)
        TextInput({ text: this.capture, placeholder: this.t('脑海中闪过了什么？') })
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).placeholderFont({ size: 11 })
          .fontColor(this.ink()).placeholderColor(this.muted()).caretColor(this.accent())
          .selectedBackgroundColor(alpha(this.accent(), .22))
          .padding(0).height(48).backgroundColor(Color.Transparent).layoutWeight(1).id('quick-capture-input')
          .focusable(!this.settingsOpen && !this.settingsTransitionBusy)
          .enableKeyboardOnFocus(this.workspaceInputAutoKeyboard())
          .customKeyboard(this.workspaceUsesHardwareKeyboard() ? HardwareKeyboard : undefined)
          .onFocus(() => this.trackWorkbenchFocus('quick-capture-input', true))
          .onBlur(() => this.trackWorkbenchFocus('quick-capture-input', false))
          .onKeyPreIme((event: KeyEvent) => this.showKeyboardMenu(event, 'quick'))
          .onChange((s: string, preview?: PreviewText) => this.captureChanged(s, preview)).onSubmit(() => { this.captureIdea(); })
        Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf57e, 18, () => this.accent()) }
          .width(48).height(48).padding(0).borderRadius(this.glassCorner(12)).backgroundColor(Color.Transparent)
          .focusBox(this.appearanceFocusBox()).accessibilityText(this.t('记录灵感')).bindTips(this.t('记录灵感'))
          .id('quick-capture-save').enabled(this.canCaptureIdea()).onClick(() => { this.captureIdea(); })
      }.padding({ left: 16, right: 9, top: 8, bottom: 8 }).width('100%').backgroundColor(this.glass())
        .backdropBlur(this.backdropRadius(this.glassPaint('panel:quick-capture').blur)).linearGradient(this.glassPaint('panel:quick-capture').gradient)
        .overlay(this.Rim('quick-capture', 17))
        .onAreaChange((_, area: Area) => this.rememberSurface('quick-capture', 17, area))
        .borderRadius(this.glassCorner(17, 'panel:quick-capture')).border(this.glassBorder('quick-capture'))
        .margin({ top: 22, bottom: this.quickCaptureBottom() })
        .id('component-menu-quick').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'quick'))
        .bindContextMenuByResponseType(this.ActionMenu('surface-context:quick', this.surfaceMenu('quick')),
          ResponseType.RightClick, this.surfaceContextMenuOptions('quick'))
        .bindMenu(this.keyboardMenuAnchor === 'quick',
          this.ActionMenu('quick', this.surfaceMenu('quick')), this.workbenchMenuOptions('quick', Placement.BottomLeft))
    }.width('100%')
  }
  @Builder
  WorkspaceCardContent(card: CardView, placement: WorkspaceCard) {
    SurfaceInteraction({ identity: placement.key, surfaceId: 'card-motion:' + card.id,
      radius: this.glassCorner(this.section === '概览' ? 19 : 20, 'panel:card:' + card.id),
      active: this.liquidMotionEnabled() && this.workbenchShortcutAvailable() && !this.workspaceQueryPending() &&
        !this.dragSource && !this.workbenchMenuOpen(),
      content: (): void => { this.WorkspaceCardBody(card, placement) } })
  }
  @Builder
  private WorkspaceCardBody(card: CardView, placement: WorkspaceCard) {
    if (this.section === '概览') { this.IdeaCard(card, placement) }
    else { this.SpecializedCard(card, placement) }
  }
  @Builder
  WorkspaceLeading() {
    Column() {
      this.WorkspaceHeader()
      if (!this.workspaceQueryPending()) { this.WorkspaceStatus() }
    }.width('100%')
  }
  @Builder
  private WorkspaceViewport() {
    // Both scroll areas end above the dock. Focus, drag and visible-area tests
    // must see the same viewport as the user, even when the dock is transparent.
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll(this.workspaceScroller) {
        // Keep the waterfall directly under Scroll so it measures the end of both columns.
        LazyVWaterFlowLayout() {
          LazyForEach(this.workspaceCards, (item: WorkspaceCard) => {
            Stack() {
              WorkspaceCardSlot({ value: item, content: this.WorkspaceCardContent.bind(this) })
              if (this.cardInsertion?.target === item.card.id) {
                this.ReorderGuide('card-insert:', this.cardInsertion!)
              }
            }.width('100%').opacity(this.dragSource === item.card.id ? .55 : 1).id('workspace-card:' + item.card.id)
              .draggable(this.canChangeCard(item.card) && this.canOrderCards())
              .onDragStart((): DragItemInfo => this.beginCardDrag(item.card))
              .onDragEnd((): void => this.endCardDrag())
              .onVisibleAreaChange([0], (visible: boolean): void => this.rememberCardNode(item, visible))
              .onDisAppear((): void => this.rememberCardNode(item, false))
          }, (item: WorkspaceCard) => item.key)
        }.columnsTemplate((this.section === '概览' && this.contentWidth >= 460) || (this.section === '进行中' && this.contentWidth >= 660) ? '1fr 1fr' : '1fr')
          .columnsGap(LengthMetrics.vp(14)).rowsGap(LengthMetrics.vp(14)).width('100%')
          .header(this.WorkspaceLeading()).footer(this.WorkspaceFooter())
      }.scrollBar(BarState.Off).width('100%').height('100%').clip(true).align(Alignment.TopStart)
        .id(this.workspaceQueryPending() ? 'workspace-results' : 'workspace-scroll')
        .opacity(this.workspaceQueryPending() ? 0 : this.workspaceRevealOpacity).enabled(!this.workspaceQueryPending())
        .accessibilityLevel(this.workspaceQueryPending() ? 'no-hide-descendants' : 'auto')
        .hitTestBehavior(this.workspaceQueryPending() ? HitTestMode.None : HitTestMode.Default)
        .onAppear(() => this.restoreWorkspace()).onDidScroll((): void => this.workspaceScrolled())
        // Scrolling and the drop target outlive the lazy source card.
        .onDragEnter((event: DragEvent, extra?: string): void => this.hoverWorkspace(event, extra))
        .onDragMove((event: DragEvent, extra?: string): void => this.hoverWorkspace(event, extra))
        .onDragLeave((): void => this.leaveWorkspaceDrag())
        .onDrop((event: DragEvent, extra?: string): void => this.dropWorkspace(event, extra))
        .onDisAppear((): void => this.endCardDrag())
      if (this.workspaceQueryPending()) {
        // The shorter waiting view can clamp independently while the results stay laid out.
        Scroll() {
          Column() {
            this.WorkspaceHeader()
            this.WorkspaceStatus()
            this.WorkspaceFooter()
          }.width('100%')
        }.initialOffset({ xOffset: 0, yOffset: this.workspaceOffsets.get(this.section) ?? 0 })
          .scrollBar(BarState.Off).width('100%').height('100%').clip(true).align(Alignment.TopStart).id('workspace-scroll')
          .opacity(this.workspaceRevealOpacity)
      }
    }.layoutWeight(1).width('100%')
  }
  @Builder
  Workspace() {
    Column() {
      this.WorkspaceViewport()
      this.WorkspaceFooterOverlay()
    }.layoutWeight(1).height('100%').onAreaChange((_, area: Area) => { this.contentWidth = Number(area.width); })
      .onAppear((): void => { this.watchWorkspaceKeyboard(); })
      .onDisAppear(() => this.stopWorkspaceKeyboard())
  }
  @Builder
  WorkspaceFooterOverlay() {
    MusicFooterContent({ view: this.musicView, callbacks: this.musicCallbacks, fontFamily: this.fontFamily,
      locale: this.locale, accent: this.accent(), muted: this.muted(), tipLines: this.tipLines('footer'),
      rotateTips: this.workbenchShortcutAvailable() && !this.textureMotionReduced && !this.workspaceKeyboardVisible })
      .width('100%').margin({ top: 8 }).borderRadius(this.glassCorner(14, 'panel:footer'))
      .visibility(this.workspaceKeyboardVisible ? Visibility.None : Visibility.Visible)
      .enabled(!this.workspaceKeyboardVisible)
      .accessibilityLevel(this.workspaceKeyboardVisible ? 'no-hide-descendants' : 'auto')
      .linearGradient(this.glassPaint('panel:footer').gradient)
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:footer').blur)).overlay(this.Rim('footer', 14))
      .onAreaChange((_, area: Area): void => {
        const height = Number(area.height);
        if (Number.isFinite(height) && height > 0 && height !== this.workspaceFooterHeight) { this.workspaceFooterHeight = height; }
        this.rememberSurface('footer', 14, area);
      })
      .border(this.glassBorder('footer'))
      .hitTestBehavior(this.workspaceKeyboardVisible ? HitTestMode.None : HitTestMode.Default)
      .id('component-menu-footer').focusable(true).onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'footer'))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:footer', this.surfaceMenu('footer')),
        ResponseType.RightClick, this.surfaceContextMenuOptions('footer'))
      .bindMenu(this.keyboardMenuAnchor === 'footer',
        this.ActionMenu('footer', this.surfaceMenu('footer')), this.workbenchMenuOptions('footer', Placement.BottomLeft))
  }
  private cardStageLabel(c: CardView): string {
    const title = c.title?.trim() || this.t('还没起名字的想法');
    return this.t('修改状态 {title}').split('{title}').join(title);
  }
  @Builder
  StageMenu(c: CardView) {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(this.t(c.stage)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.accent())
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 112 })
        this.Glyph(() => 0xe246, 16, () => this.accent())
      }
    }.height(34).padding(0).backgroundColor(Color.Transparent).id('card-stage:' + c.id)
      .accessibilityText(this.cardStageLabel(c)).bindTips(this.cardStageLabel(c))
      .enabled(this.canChangeCard(c)).focusOnTouch(true)
      .onClick((): void => { if (this.canChangeCard(c)) { this.openWorkbenchMenu('workbench-menu:stage:' + c.id); } })
      .bindMenu(this.keyboardMenuAnchor === 'workbench-menu:stage:' + c.id,
        this.WorkbenchMenu('workbench-menu:stage:' + c.id, this.cardStageItems(c), this.t(c.stage)),
        this.workbenchMenuOptions('workbench-menu:stage:' + c.id, Placement.BottomLeft))
  }
  @Builder
  CardMore(c: CardView) {
    Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf8d9, 18, () => this.muted()) }
      .width(34).height(34).padding(0).backgroundColor(Color.Transparent)
      .id('card-menu:' + c.id).accessibilityText(this.t('卡片操作') + ' · ' + c.title).focusOnTouch(true)
      .bindTips(this.t('卡片操作'))
      .onClick((): void => this.openWorkbenchMenu('workbench-menu:card:' + c.id))
      .bindMenu(this.keyboardMenuAnchor === 'workbench-menu:card:' + c.id,
        this.ActionMenu('workbench-menu:card:' + c.id, this.cardMenu(c)),
        this.workbenchMenuOptions('workbench-menu:card:' + c.id, Placement.BottomRight))
  }
  @Builder
  Bookmark(c: CardView) {
    Button({ type: ButtonType.Normal }) { this.Glyph(() => c.favorite ? 0xf5d1 : 0xf5cf,  18, () => this.accent()) }
      .width(34).height(34).backgroundColor(Color.Transparent).id('card-favorite:' + c.id)
      .accessibilityText(this.cardFavoriteLabel(c)).accessibilitySelected(c.favorite)
      .bindTips(this.cardFavoriteLabel(c))
      .enabled(this.canChangeCard(c)).onClick(() => this.favoriteCard(c))
  }
  @Builder
  CardTitle(c: CardView, size: number = 15, lines: number = 2, top: number = 0) {
    Button({ type: ButtonType.Normal }) {
      Text(c.title || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(size).fontWeight(600).fontColor(this.ink()).maxLines(lines).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').textAlign(TextAlign.Start)
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 0 }).padding(0)
      .backgroundColor(Color.Transparent).margin({ top: top }).id('card-open:' + c.id)
      .accessibilityText(c.title || this.t('还没起名字的想法'))
      .onFocus(() => this.trackWorkbenchFocus('card-open:' + c.id, true))
      .onBlur(() => this.trackWorkbenchFocus('card-open:' + c.id, false))
      .onClick(() => this.openDetail(c))
  }
  @Builder
  CardAttachmentHint(c: CardView) {
    if (c.assets.length > 0) {
      Row({ space: 4 }) {
        this.Glyph(() => 0xe0b1, 14, () => this.accent())
        Text(cardAttachmentLabel(c.assets, this.t('{count} 个附件 · {name}'))).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(10).fontColor(this.accent()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1).id('card-attachment-hint:' + c.id)
      }.width('100%').margin({ top: 12 })
    }
  }
  @Builder
  WorkspaceCardCover(c: CardView) {
    Stack() {
      if (this.readyWorkspaceCovers(c).length > 0) {
        ForEach(this.readyWorkspaceCovers(c), (cover: VerifiedImageView) => {
          Image(cover.uri).width(56).height(56).objectFit(ImageFit.Cover).autoResize(true).draggable(false)
            .id('workspace-cover-image:' + c.id)
            .onError((): void => this.workspaceCovers?.decodeFailed(cover.id, cover.path))
        }, (cover: VerifiedImageView): string => cover.uri)
      } else if (!c.deleted && firstCardImage(c.assets)) {
        Row() { this.Glyph(() => 0xf554, 30, () => this.accent()) }.width(56).height(56).justifyContent(FlexAlign.Center)
          .linearGradient({ colors: [[alpha(this.accent(), .4), 0], [alpha(this.surface(), .25), 1]] })
      } else {
        Row() { this.Glyph(() => c.assets.length === 0 ? 0xe44c : 0xf05ff, 25, () => this.accent()) }
          .width(56).height(56).justifyContent(FlexAlign.Center).backgroundColor(alpha(this.accent(), .12))
      }
    }.width(56).height(56).borderRadius(this.round(12)).clip(true).hitTestBehavior(HitTestMode.None)
      .id('workspace-cover:' + c.id)
  }
  @Builder
  SpecializedCard(c: CardView, placement: WorkspaceCard) {
    Column() {
      if (this.section === '收藏' || this.section === '回收站') {
        Row({ space: 14 }) {
          this.WorkspaceCardCover(c)
          Column() {
            this.CardTitle(c)
            Text(c.description).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(20.4).fontColor(this.muted())
              .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 8 })
            this.CardAttachmentHint(c)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Column() {
            if (!c.deleted) { this.Bookmark(c) }
            this.CardMore(c)
          }
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        if (this.section === '实验') {
          Row() {
            ExperimentNumber({ placement: placement, fontFamily: this.fontFamily || 'HarmonyOS Sans', accent: this.accent() })
            Blank(); this.StageMenu(c); this.CardMore(c); this.Bookmark(c)
          }.width('100%').margin({ bottom: 8 })
          this.CardTitle(c)
        } else {
          Row() {
            Row({ space: this.section === '进行中' ? 10 : 12 }) {
              this.Glyph(() => this.section === '进行中' ? 0xe2a4 : 0xf126, this.section === '进行中' ? 20 : 19, () => this.accent())
              Column() { this.CardTitle(c) }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.layoutWeight(1)
            this.CardMore(c)
            this.Bookmark(c)
          }.width('100%')
        }
        Text(c.description).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(20.4).fontColor(this.muted()).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 8 })
        if (this.section === '灵感') {
          this.CardAttachmentHint(c)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                this.Glyph(() => c.stage === '已整理' ? 0xe159 : 0xef53, 16, () => this.accent())
                Text(this.t(c.stage === '已整理' ? '已整理' : '标记已整理')).fontSize(12).fontColor(this.accent())
                  .fontFamily(this.fontFamily || 'HarmonyOS Sans').wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
              }.hitTestBehavior(HitTestMode.None)
            }.id('inbox-organize:' + c.id).height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 36, maxWidth: '100%' })
              .padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor(Color.Transparent)
              .accessibilityText(this.t(c.stage === '已整理' ? '已整理' : '标记已整理')).accessibilitySelected(c.stage === '已整理')
              .enabled(this.canChangeCard(c)).onClick(() => this.cardAction(c, 'stage', c.stage === '已整理' ? '待整理' : '已整理'))
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                this.Glyph(() => 0xe09b, 16, () => this.accent())
                Text(this.t('转为项目')).fontSize(12).fontColor(this.accent())
                  .fontFamily(this.fontFamily || 'HarmonyOS Sans').wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
              }.hitTestBehavior(HitTestMode.None)
            }.id('inbox-promote:' + c.id).height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 36, maxWidth: '100%' })
              .padding({ left: 12, right: 12, top: 6, bottom: 6 }).accessibilityText(this.t('转为项目'))
              .backgroundColor(Color.Transparent).border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
              .enabled(this.canChangeCard(c)).onClick(() => this.cardAction(c, 'category'))
          }.width('100%').margin({ top: 12 })
        }
        if (this.section === '进行中') {
          Row({ space: 8 }) {
            this.StageMenu(c)
            Text(this.taskProgress(c)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
              .fontSize(11).fontColor(this.muted()).textAlign(TextAlign.End).layoutWeight(1)
          }.width('100%').margin({ top: 12, bottom: 8 })
          Progress({ value: c.tasks.filter((t: TaskView) => t.completion === 1).length, total: Math.max(1, c.tasks.length), type: ProgressType.Linear })
            .color(this.accent()).backgroundColor(this.line()).style({ strokeWidth: 5 }).width('100%').margin({ bottom: 12 })
          if (c.tasks.length === 0) {
            Button({ type: ButtonType.Normal }) {
              Text(this.t('打开项目，编辑下一步')).fontSize(12).fontColor(this.accent())
                .fontFamily(this.fontFamily || 'HarmonyOS Sans').wordBreak(WordBreak.BREAK_WORD).textAlign(TextAlign.Start)
                .hitTestBehavior(HitTestMode.None)
            }.id('project-next-step:' + c.id).height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 36, maxWidth: '100%' })
              .backgroundColor(Color.Transparent).padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .accessibilityText(this.t('打开项目，编辑下一步')).onClick(() => this.openDetail(c))
          }
          ForEach(c.tasks.slice(0, 3), (task: TaskView) => {
            Row({ space: 8 }) {
              this.Glyph(() => task.completion === 1 ? 0xe15a : task.completion === 2 ? 0xe30b : 0xef53, 16, () => this.accent())
              Text(task.text).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            }.width('100%').padding({ top: 7, bottom: 7 }).id('project-task-preview:' + c.id + ':' + task.id)
          }, (task: TaskView) => task.id + ':' + task.completion)
          if (c.tasks.length > 3) {
            Text(this.t('另有 {count} 步，打开查看').replace('{count}', (c.tasks.length - 3).toString()))
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
          }
          this.CardAttachmentHint(c)
        }
        if (this.section === '实验') {
          Divider().color(this.line()).margin({ top: 14, bottom: 14 })
          Text(this.t('假设 / 想试什么')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.accent())
          Text(c.hypothesis || this.t('打开记录，写下这次想验证的问题。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(12).lineHeight(20.4).fontColor(this.ink()).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 6 })
          Text(this.t('观察 / 留下发现')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.accent()).margin({ top: 16 })
          Text(c.conclusion || this.t('结果还未发生，过程也值得记录。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(12).lineHeight(20.4).fontColor(this.muted()).maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 6 })
          this.CardAttachmentHint(c)
        }
      }
    }.alignItems(HorizontalAlign.Start).padding(18).width('100%').borderRadius(this.glassCorner(20, 'panel:card:' + c.id))
      .backgroundColor(Color.Transparent).backdropBlur(this.backdropRadius(this.glassPaint('panel:card:' + c.id).blur))
      .linearGradient(this.glassPaint('panel:card:' + c.id).gradient)
      .border(this.glassBorder('card:' + c.id)).overlay(this.Rim('card:' + c.id))
      .onAreaChange((_, area: Area) => this.rememberSurface('card:' + c.id, 20, area))
      .id('card-context:' + c.id).focusable(true).onClick(() => this.openDetail(c))
      .onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'card:' + c.id))
      .bindContextMenuByResponseType(this.ActionMenu('card-context:' + c.id, this.cardMenu(c)),
        ResponseType.RightClick, this.cardContextMenuOptions(c))
      .bindMenu(this.keyboardMenuAnchor === 'card:' + c.id, this.ActionMenu('card:' + c.id, this.cardMenu(c)),
        this.workbenchMenuOptions('card:' + c.id, Placement.BottomLeft))
  }
  @Builder
  SettingLabel(text: string, value: () => string = () => '') {
    Row({ space: 6 }) {
      Text(this.t(text)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
        .layoutWeight(1).wordBreak(WordBreak.BREAK_WORD)
      Text(value()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.accent())
    }.width('100%')
  }
  private appearancePaneActive(full: boolean, page: string = '设置'): boolean {
    return full ? this.settingsPaneVisible && this.settingsPage === page : !this.settingsPaneVisible;
  }
  private appearanceControlId(id: string, full: boolean, page: string = '设置'): string {
    return this.appearancePaneActive(full, page) ? id : 'offstage:' + (full ? page : 'rail') + ':' + id;
  }
  private appearanceSurfaceId(id: string, full: boolean): string {
    return full ? id : 'rail-' + id;
  }
  @Builder
  SettingsSlider(id: string, label: string, value: () => number, max: number, change: (v: number) => void,
    options: SettingsSliderOptions = {}) {
    AppearanceSlider({ sliderId: options.fullPane === undefined ? id : this.appearanceControlId(id, options.fullPane),
      label: this.t(label), value: value(), min: options.min ?? 0, max: max,
      step: options.step ?? 1, compact: options.compact ?? false, tight: options.tight ?? false,
      visualStyle: this.visualStyle, depth: this.styleDepth, dark: this.dark, surface: this.surface(), ink: this.ink(),
      accent: this.accent(), motion: this.liquidMotionEnabled() &&
        (options.fullPane === undefined || this.appearancePaneActive(options.fullPane)),
      acceptInput: (options.acceptInput?.() ?? true) &&
        (options.fullPane === undefined || this.appearancePaneActive(options.fullPane)),
      onPreview: (v: number): void => {
        if (options.save) { this.animateGlass((): void => { change(v); this.previewAppearanceInput(); }); }
        else { change(v); }
      },
      onCommit: (): void => { if (options.save) { this.persistAppearance(); } } })
  }
  private appearanceFocusBox(): FocusBoxStyle {
    return { margin: LengthMetrics.vp(-1), strokeWidth: LengthMetrics.vp(1.5), strokeColor: ColorMetrics.resourceColor(this.accent()) };
  }
  @Builder
  private FontSettingsLink(full: boolean) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        this.Glyph(() => 0xf096, 24, () => this.ink())
        Text(this.t('字体')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(16).fontColor(this.ink()).layoutWeight(1)
        this.Glyph(() => 0xe15f, 24, () => this.muted())
      }.width('100%')
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 56 }).padding(0)
      .margin({ top: 12 }).backgroundColor(Color.Transparent).borderRadius(this.round(10)).focusBox(this.appearanceFocusBox())
      .id(this.appearanceControlId('settings-link:字体设置', full)).accessibilityText(this.t('字体'))
      .onClick(() => this.openSettings('字体设置', 'settings-link:字体设置'))
  }
  @Builder
  private PluginSettingsButton(full: boolean) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        this.Glyph(() => 0xf03f, 24, () => this.accent())
        Column({ space: 2 }) {
          Text(this.t('插件与服务')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(16)
            .lineHeight(24).fontColor(this.ink()).width('100%')
          Text(this.t('内置工具、扩展插件、网络与文件访问、内容保护')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(14).lineHeight(20).fontColor(this.muted()).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        this.Glyph(() => 0xe15f, 24, () => this.muted())
      }.width('100%')
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 96 })
      .padding({ left: 20, right: 20, top: 12, bottom: 12 }).backgroundColor(Color.Transparent)
      .borderRadius(this.glassCorner(20, 'panel:plugin-settings')).focusBox(this.appearanceFocusBox())
      .id(this.appearanceControlId('settings-link:插件管理', full)).accessibilityText(this.t('插件与服务'))
      .accessibilityDescription(this.t('内置工具、扩展插件、网络与文件访问、内容保护'))
      .onClick(() => {
        if (this.appearancePaneActive(full) && this.settingsOpen === full && !this.settingsTransitionBusy &&
          !this.codexFace && this.foregroundSurfaceAvailable()) {
          this.openSettings('插件管理', 'settings-link:插件管理');
        }
      })
  }

  @Builder
  private PluginSettingsLink(full: boolean) {
    SettingsGlassPanel({ paint: this.glassPaint('panel:plugin-settings'),
      blurRadius: this.backdropRadius(this.glassPaint('panel:plugin-settings').blur),
      corner: this.glassCorner(20, 'panel:plugin-settings'), dark: this.dark,
      motion: this.appearancePaneActive(full) && this.liquidMotionEnabled(),
      panelId: this.appearanceControlId('plugin-settings-surface', full), content: (): void => { this.PluginSettingsButton(full) } })
  }
  @State private railModeWidth: number = 0;
  @State private settingsModeWidth: number = 0;
  private glassModeWidth(index: number, full: boolean): Length {
    const width = full ? this.settingsModeWidth : this.railModeWidth;
    if (width <= 0) { return 'calc((100% - 17vp) / 3)'; }
    // Reserve two 8 vp gaps and one vp for device-pixel rounding.
    const available = Math.floor(width) - 17;
    const context = this.getUIContext();
    const measure = context.getMeasureUtils();
    const needed = (text: string): number => {
      const pixels = measure.measureText({
        textContent: text, fontFamily: this.fontFamily || 'HarmonyOS Sans', fontSize: 11
      });
      // Horizontal padding and border cost 8 vp. Leave a small glyph margin.
      return Math.max(48, Math.ceil(context.px2vp(pixels)) + 9);
    };
    const titles = [this.t('磨砂'), this.t('超透'), this.t('液体玻璃')];
    const widths = titles.map(needed);
    if (widths[0] + widths[1] + widths[2] > available) {
      // Allow breaks between words before resorting to full-width options.
      titles.forEach((title: string, i: number) => {
        if (title.includes(' ')) {
          widths[i] = title.split(' ').reduce((max: number, word: string) => Math.max(max, needed(word)), 0);
        }
      });
    }
    const total = widths[0] + widths[1] + widths[2];
    if (total > available) { return '100%'; }
    // Keep the Flutter thirds whenever they fit. A wider title can borrow
    // unused space while every other button keeps its own minimum.
    const largest = Math.max(widths[0], widths[1], widths[2]);
    const smallest = Math.min(widths[0], widths[1], widths[2]);
    const share = Math.min(available / 3, (available - largest) / 2, smallest + available - total);
    return Math.max(widths[index], share);
  }
  @Builder
  ModeButtons(full: boolean) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
      ForEach(['磨砂', '超透', '液体玻璃'], (mode: string, index: number) => {
        Button({ type: ButtonType.Normal }) {
          Column({ space: 5 }) {
            this.Glyph(() => mode === '磨砂' ? 0xf5c9 : mode === '超透' ? 0xf0695 : 0xe374, 15,
              () => this.mode === mode ? this.accent() : this.muted())
            Text(this.t(mode)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).textAlign(TextAlign.Center)
              .id((full ? 'appearance-mode-label-' : 'rail-mode-label-') + index.toString())
              .fontColor(this.mode === mode ? this.accent() : this.muted())
          }.width('100%').hitTestBehavior(HitTestMode.None)
        }.width(this.glassModeWidth(index, full)).height(LayoutPolicy.wrapContent)
          .constraintSize({ minHeight: 56 }).borderRadius(this.round(10))
          .padding({ left: 3, right: 3, top: 8, bottom: 8 })
          .id((full ? 'appearance-mode-' : 'rail-mode-') + index.toString())
          .accessibilityText(this.t(mode)).accessibilitySelected(this.mode === mode).focusBox(this.appearanceFocusBox())
          .backgroundColor(this.mode === mode ? alpha(this.accent(), .14) : alpha(this.surface(), .12))
          .border({ width: 1, color: this.mode === mode ? alpha(this.accent(), .5) : this.line(), radius: this.round(10) })
          .overlay(this.AppearanceControlRelief((full ? 'mode-' : 'rail-mode-') + index.toString(),
            this.mode === mode ? -.9 : .6, this.round(10)))
          .onAreaChange((_, area: Area) => this.rememberSurface((full ? 'control:mode-' : 'control:rail-mode-') + index.toString(), 0, area))
          .onClick(() => this.animateGlass((): void => { this.mode = mode; this.persistAppearance(); }))
      })
    }.width('100%').onSizeChange((_previous: SizeOptions, size: SizeOptions): void => {
      if (full) { this.settingsModeWidth = Number(size.width); }
      else { this.railModeWidth = Number(size.width); }
    })
  }
  private visualStyleTitle(): string {
    const index = visualStyles.indexOf(this.visualStyle);
    const name = this.t(visualStyleLabels[Math.max(0, index)]) + (index > 1 ? ' · ' + this.t('实验性') : '');
    const theme = this.themeView.presentation?.entry.name;
    return theme ? theme + ' + ' + name : name;
  }
  @Builder
  private AppearanceControlRelief(id: string, depth: number, radius: number) {
    SurfaceRelief({ panelWidth: this.surfaceAreas['control:' + id + ':0']?.[0] ?? 0,
      panelHeight: this.surfaceAreas['control:' + id + ':0']?.[1] ?? 0, radius,
      frame: reliefFrame(this.visualStyle, this.styleDepth * depth, this.dark, this.surface()),
      animate: this.animateWorkspacePanels() })
  }
  private chooseVisualStyle(style: string, full: boolean): void {
    try { this.getUIContext().getFocusController().requestFocus(full ? 'visual-style-toggle' : 'rail-visual-style-toggle'); }
    catch (_) { /* The settings surface may already be closing. */ }
    this.animateGlass((): void => {
      this.visualStyle = style; this.stylePickerOpen = false; this.persistAppearance();
    });
  }
  @Builder
  StylePicker(full: boolean) {
    Column({ space: 12 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 12 }) {
          this.Glyph(() => 0xf3f6, 19, () => this.accent())
          Column({ space: 4 }) {
            Text(this.t('界面风格')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontWeight(600).fontColor(this.ink())
            Text(this.visualStyleTitle()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).id(full ? 'visual-style-current' : 'rail-visual-style-current')
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Row() { this.Glyph(() => 0xe246, 20, () => this.muted()) }
            .rotate({ angle: this.stylePickerOpen ? 180 : 0 })
            .animation({ duration: this.textureMotionReduced ? 0 : 220 })
        }.width('100%')
      }.padding({ top: 13, bottom: 13, left: 12, right: 12 }).width('100%').height(LayoutPolicy.wrapContent)
        .backgroundColor(Color.Transparent).borderRadius(this.round(13))
        .id(full ? 'visual-style-toggle' : 'rail-visual-style-toggle').accessibilityText(this.t('界面风格') + ' · ' + this.visualStyleTitle())
        .focusOnTouch(true).focusBox(this.appearanceFocusBox())
        .overlay(this.AppearanceControlRelief(full ? 'style-toggle' : 'rail-style-toggle', this.stylePickerOpen ? -.55 : .55, this.round(13)))
        .onAreaChange((_, area: Area) => this.rememberSurface(full ? 'control:style-toggle' : 'control:rail-style-toggle', 0, area))
        .onClick(() => { this.stylePickerOpen = !this.stylePickerOpen; })
      CollapsiblePanel({ expanded: this.stylePickerOpen, vertical: true,
        animate: this.appearancePaneActive(full) && this.animateWorkspacePanels(),
        panelId: full ? 'visual-style-options' : 'rail-visual-style-options', content: (): void => { this.VisualStyleOptions(full); } })
      if (this.visualStyle !== 'flat') {
        this.SettingLabel('立体深度', () => Math.round(this.styleDepth * 100) + '%')
        this.SettingsSlider('style-depth', '立体深度', () => this.styleDepth * 100, 200,
          (v: number) => { this.styleDepth = v / 100; }, { step: 2, save: true, fullPane: full })
        Text(this.t('调整浮起与下沉的强度，不改变玻璃透明度。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted()).width('100%')
        Button(this.t('恢复 100%'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .onClick(() => { this.styleDepth = 1; this.persistAppearance(); })
      }
    }.width('100%').margin({ top: 23 }).onAreaChange((_, area: Area) => {
      const visible = Number(area.width) >= 314;
      if (full) { this.styleSwatchesVisible = visible; }
      else { this.railStyleSwatchesVisible = visible; }
    })
  }
  @Builder
  private VisualStyleOptions(full: boolean) {
    Column({ space: 14 }) {
      this.ThemeSettings(full)
      ForEach(visualStyles, (style: string, i: number) => {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 12 }) {
            if (full ? this.styleSwatchesVisible : this.railStyleSwatchesVisible) {
              VisualStyleSwatch({ style, outerRadius: this.round(12), palette: { background: this.baseColor(),
                surface: this.surface(), ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
                dark: this.dark, inheritedRadius: this.round(8) } })
            }
            Column({ space: 4 }) {
              Text(this.t(visualStyleLabels[i])).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontWeight(600).fontColor(this.ink())
              if (i > 1) { Text(this.t('实验性')).fontSize(10).fontWeight(600).fontColor(this.accent()) }
              Text(this.t(['轻盈边界，清晰层次', '柔和双向光影，细腻浮雕触感', '哑光纸面、细边框与克制的层次', '圆润造型与柔和隆起的色彩', '半透明层次与强调色线条', '硬朗边角、醒目边框与错位阴影', '金属质感面板、紧凑控件与利落线条'][i]))
                .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).lineHeight(15).fontColor(this.muted())
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            this.Glyph(() => this.visualStyle === style ? 0xf635 : 0xef53, 18,
              () => this.visualStyle === style ? this.accent() : this.muted())
          }.width('100%')
        }.padding(12).width('100%').height(LayoutPolicy.wrapContent)
          .backgroundColor(alpha(this.accent(), this.visualStyle === style ? .055 : .015))
          .borderRadius(this.round(13)).border({ width: 1, color: this.visualStyle === style ? alpha(this.accent(), .4) : this.line(), radius: this.round(13) })
          .id((full ? 'visual-style-' : 'rail-visual-style-') + style).accessibilitySelected(this.visualStyle === style)
          .focusBox(this.appearanceFocusBox())
          .overlay(this.AppearanceControlRelief((full ? 'style-' : 'rail-style-') + style,
            this.visualStyle === style ? -1 : .7, this.round(13)))
          .onAreaChange((_, area: Area) => this.rememberSurface((full ? 'control:style-' : 'control:rail-style-') + style, 0, area))
          .onClick(() => this.chooseVisualStyle(style, full))
      }, (style: string): string => style)
    }.width('100%')
  }
  @Builder
  ThemePluginRow(entry: ThemeEntry, full: boolean, page: string) {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          this.Glyph(() => this.themeView.active === entry.id ? 0xe15a : 0xf24f, 18, () => this.accent())
          Text(entry.name).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.ink())
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        }.width('100%')
      }.layoutWeight(1).constraintSize({ minHeight: 38 }).padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(this.themeView.active === entry.id ? alpha(this.accent(), .12) : Color.Transparent)
        .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
        .id(this.appearanceControlId('theme-plugin:' + entry.id, full, page)).accessibilityText(entry.name)
        .enabled(this.themeControlsReady() && !this.themeView.preview && this.themeView.active !== entry.id)
        .onClick((): void => { this.themeWorkbench?.activate(entry); })
      Button(this.t('移除'), { type: ButtonType.Normal })
        .id(this.appearanceControlId('theme-plugin-remove:' + entry.id, full, page)).height(36).fontSize(11).fontColor(this.muted()).backgroundColor(Color.Transparent)
        .enabled(this.themeControlsReady() && !this.themeView.preview).onClick((): void => this.removeTheme(entry))
    }.width('100%')
    if (this.themeView.active === entry.id) {
      StyledSwitch({ controlId: this.appearanceControlId('theme-plugin-full-override', full, page), checked: entry.overrideMaterials,
        controlEnabled: this.themeControlsReady() && !this.themeView.preview,
        theme: this.inputAppearance(), ink: this.ink(), muted: this.muted(), paletteBackground: this.baseColor(),
        title: this.t('主题材质与背景'), detail: this.t('关闭时沿用自选材质和背景。'),
        fontFamily: this.fontFamily, titleSize: 11, tile: true, motion: this.appearancePaneActive(full, page) && this.liquidMotionEnabled(),
        onChange: (value: boolean): void => {
          if (this.themeControlsReady() && !this.themeView.preview &&
            this.themeView.active === entry.id && value !== entry.overrideMaterials) {
            this.themeWorkbench?.change('theme_override', entry, value);
          }
        } })
      Button(this.t('停用主题'), { type: ButtonType.Normal })
        .id(this.appearanceControlId('theme-plugin-deactivate', full, page)).width('100%').height(36)
        .fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
        .enabled(this.themeControlsReady() && !this.themeView.preview)
        .onClick((): void => { this.themeWorkbench?.change('theme_deactivate', entry); })
    }
  }
  @Builder
  ThemeSettings(full: boolean, page: string = '设置') {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(this.t('主题插件')).fontSize(11).fontWeight(FontWeight.Medium)
          .fontColor(this.ink()).layoutWeight(1)
        Button(this.t('导入主题'), { type: ButtonType.Normal }).id(this.appearanceControlId('theme-import', full, page))
          .height(36).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
          .enabled(this.themeControlsReady() && !this.themeView.preview).onClick((): void => { this.themeWorkbench?.choose(); })
      }.width('100%')
      if (this.themeView.preview) {
        Column({ space: 6 }) {
          Text(this.themeView.preview.name + ' · ' + this.themeView.preview.version).id(this.appearanceControlId('theme-import-preview', full, page))
            .fontSize(11).fontColor(this.ink()).width('100%')
          Row({ space: 8 }) {
            Button(this.t('取消'), { type: ButtonType.Normal }).id(this.appearanceControlId('theme-import-cancel', full, page)).layoutWeight(1).height(36)
              .fontSize(11).fontColor(this.muted()).backgroundColor(Color.Transparent)
              .enabled(this.themeControlsReady()).onClick((): void => { this.themeWorkbench?.cancel(); })
            Button(this.t('确认导入'), { type: ButtonType.Normal }).id(this.appearanceControlId('theme-import-confirm', full, page))
              .layoutWeight(1).height(36).fontSize(11).fontColor(this.accent()).backgroundColor(alpha(this.accent(), .12))
              .enabled(this.themeControlsReady()).onClick((): void => { this.themeWorkbench?.install(); })
          }.width('100%')
        }.width('100%').padding(8).border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
      }
      ForEach(this.themeView.entries, (entry: ThemeEntry) => { this.ThemePluginRow(entry, full, page) },
        (entry: ThemeEntry): string => entry.id + ':' + entry.digest + ':' + entry.overrideMaterials.toString())
      if (this.themeView.busy) { LoadingProgress().width(19).height(19).color(this.accent()).enableLoading(this.appearancePaneActive(full, page)) }
      if (this.themeView.error) {
        Row({ space: 8 }) {
          Text(this.t(this.themeView.error))
            .id(this.appearanceControlId('theme-plugin-error', full, page)).fontSize(11).fontColor(this.muted()).layoutWeight(1)
          Button(this.t('刷新'), { type: ButtonType.Normal }).id(this.appearanceControlId('theme-refresh', full, page))
            .height(36).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(this.foreground && !this.themeView.busy).onClick((): void => { this.themeWorkbench?.refresh(); })
        }.width('100%')
      }
    }.alignItems(HorizontalAlign.Start).width('100%').margin({ top: 8 })
  }
  private appearanceIconWidth(full: boolean): number {
    if (full) { return 40; }
    // Keep the Flutter icon cell unless the title needs its decorative insets.
    // The side panel includes a 24 vp gutter and a padded, bordered glass panel.
    const context = this.getUIContext();
    const width = context.getMeasureUtils().measureText({
      textContent: this.t('空间外观'), fontFamily: this.fontFamily || 'HarmonyOS Sans', fontSize: 13, fontWeight: 600
    });
    const available = this.sidePanelWidth() - 24 - 2 * (19 + 1);
    const actions = (this.codexWorkspace ? 54 : 100) + 40;
    return Math.max(16, Math.min(40, available - actions - 2 * 8 - Math.ceil(context.px2vp(width)) - 1));
  }
  @Builder
  private AppearanceHeading(full: boolean) {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
      Row({ space: 8 }) {
        Row() { this.Glyph(() => 0xf0258, 16, () => this.ink()) }
          .width(this.appearanceIconWidth(full)).height(40).justifyContent(FlexAlign.Center)
          .id(this.appearanceControlId('appearance-heading-icon', full)).accessibilityLevel('no-hide-descendants')
        Text(this.t('空间外观')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontWeight(600)
          .fontColor(this.ink()).flexShrink(1).id(this.appearanceControlId('appearance-heading-title', full))
      }.width(LayoutPolicy.wrapContent)
      Row() {
        if (this.codexWorkspace) {
          Button('Codex', { type: ButtonType.Normal }).id(this.appearanceControlId('workspace-codex', full))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .width(54).height(40).padding(0).focusBox(this.appearanceFocusBox())
            .accessibilityText(this.t('翻到 Codex 对话')).bindTips(this.t('翻到 Codex 对话')).enabled(this.canFlipToCodex(full))
            .onAppear((): void => {
              if (this.appearancePaneActive(full) && this.paneFocusOrigin?.id === 'workspace-codex') { this.restorePaneFocus(); }
            })
            .onClick((): void => this.flipToCodex(full))
        } else {
          Text(this.t('打造你的风格')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(7).letterSpacing(1)
            .fontColor(this.muted()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 100 })
        }
        if (!full) {
          Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xe45b, 16, () => this.muted()) }
            .width(40).height(40).padding(0).backgroundColor(Color.Transparent).id('settings-expand')
            .focusBox(this.appearanceFocusBox())
            .accessibilityText(this.t('展开完整设置')).bindTips(this.t('展开完整设置'))
            .onClick(() => this.openSettings('设置', 'settings-expand'))
        }
      }.width(LayoutPolicy.wrapContent)
    }.width('100%').id(this.appearanceControlId('appearance-heading', full))
  }
  @Builder
  Appearance(full: boolean = false) {
    Column() {
      this.AppearanceHeading(full)
      this.StylePicker(full)
      StyledSelectField({ theme: this.inputAppearance(), label: this.t('界面语言'), value: this.languageName(this.languageChoice()),
        options: uiLanguageChoices.map((choice: string): StyledSelectOption => ({ value: this.languageName(choice), optionKey: choice })),
        selectedKey: this.languageChoice(), fieldId: this.appearanceControlId('appearance-language', full),
        fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(),
        controlEnabled: this.appearancePaneActive(full) && this.canPickLanguage(),
        menuOpen: this.appearancePaneActive(full) && this.selectFieldMenu === 'appearance-language',
        onChoose: (index: number): void => {
          if (this.appearancePaneActive(full) && this.canPickLanguage()) { this.selectLanguage(index); }
        },
        onMenuChanged: (visible: boolean): void => {
          if (this.appearancePaneActive(full)) { this.selectFieldMenuChanged('appearance-language', visible); }
        } })
        .margin({ top: 16 })
      this.FontSettingsLink(full)
      if (!this.themeOverridesMaterials()) { this.AppearanceGlass(full) }
      else { this.ComponentSettingsLink(full) }
      this.AppearanceTone(full)
      if (!this.themeOverridesMaterials()) { this.AppearanceCanvas(full) }
      this.AppearanceState(full)
    }.alignItems(HorizontalAlign.Start).padding(19).width('100%').borderRadius(this.glassCorner(22, 'panel:appearance'))
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:appearance').blur)).linearGradient(this.glassPaint('panel:appearance').gradient)
      .overlay(this.Rim('appearance', 22, this.appearanceSurfaceId('appearance', full), true, this.appearancePaneActive(full)))
      .onAreaChange((_, area: Area) => this.rememberSurface(this.appearanceSurfaceId('appearance', full), 22, area))
      .border(this.glassBorder('appearance'))
  }
  @Builder
  private ComponentSettingsLink(full: boolean) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 8 }) {
        this.Glyph(() => 0xf0258, 16, () => this.accent())
        Text(this.t('组件与卡片 · 独立设置')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
          .fontColor(this.accent()).textAlign(TextAlign.Center).flexShrink(1)
      }.justifyContent(FlexAlign.Center)
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 38 }).padding(8)
      .accessibilityText(this.t('组件与卡片 · 独立设置')).backgroundColor(Color.Transparent)
      .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(11) }).margin({ top: 16, bottom: 14 })
      .id(this.appearanceControlId('component-settings', full)).focusBox(this.appearanceFocusBox())
      .onClick(() => this.openSettings('组件与卡片', 'component-settings'))
  }
  @Builder
  private AppearanceGlass(full: boolean) {
    Column() {
      Column({ space: 10 }) { this.SettingLabel('玻璃质感'); this.ModeButtons(full) }.width('100%').margin({ top: 18 })
      if (this.mode === '磨砂') {
        Column() {
          this.SettingLabel('磨砂不透明度', () => `${Math.round(this.glassOpacity)}%`)
          this.SettingsSlider('frosted-opacity', '磨砂不透明度', () => this.glassOpacity, 100,
            (v: number) => { this.glassOpacity = v; }, { min: 20, compact: true, tight: true, save: true, fullPane: full })
          Row() { Text(this.t('20% · 轻盈')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted()); Blank(); Text(this.t('100% · 纯粹')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted()) }.width('100%')
        }.width('100%').margin({ top: 16 })
      }
      this.ComponentSettingsLink(full)
      Stack() {
        Circle().width(58).height(58).fill(this.tone('#A18AC7', .6)).position({ x: 20, y: 13 })
        Circle().width(70).height(70).fill(this.tone('#DBC1A6', .6)).position({ right: 24, bottom: -10 })
        Column({ space: 5 }) {
          this.Glyph(() => this.mode === '超透' ? 0xf0695 : 0xf5c9, 19, () => this.ink())
          AppearancePreview({ title: this.t(this.mode), dark: this.dark, active: this.appearancePaneActive(full) })
        }
          .id(this.appearanceControlId('glass-sample', full))
          .justifyContent(FlexAlign.Center).width(140).constraintSize({ maxWidth: '100%' }).height(68).borderRadius(this.glassCorner(13))
          .backdropBlur(this.backdropRadius(this.glassPaint().blur)).linearGradient(this.glassPaint().gradient)
          .overlay(this.Rim('', 13, this.appearanceSurfaceId('preview', full), true, this.appearancePaneActive(full)))
          .onAreaChange((_, area: Area) => this.rememberSurface(this.appearanceSurfaceId('preview', full), 13, area))
      }.height(108).width('100%').borderRadius(this.round(14)).clip(true)
        .linearGradient({ direction: GradientDirection.RightBottom, colors: [
          [this.tone(this.dark ? '#424260' : '#D9E5DB', .6), 0],
          [this.tone(this.dark ? '#736381' : '#D6C3E5', .6), .5],
          [this.tone(this.dark ? '#343E45' : '#EDDED6', .6), 1]] })
      Text(this.t(this.mode === '磨砂' ? '柔化背景，让思绪安静地浮现。' : this.mode === '超透' ? '通透轻盈，让光与色彩穿过界面。' : '光沿着边缘流动，折射出轻盈层次。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted()).margin({ top: 10 }).width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  private appearanceTone(): string { return this.themePalette() ? (this.dark ? '深色' : '白色') : this.theme; }
  private themeColorCaption(): string {
    const value = this.compassPreviewFor('theme') || this.themeColor;
    return value ? this.t('{color} · 全局控件').replace('{color}', value.toUpperCase()) : this.t('默认主题色 · 全局控件');
  }
  private canvasCaption(): string {
    switch (this.canvasBackground) {
      case '默认': return this.t('流动的光晕，为灵感留一点色彩。');
      case '纯色': return this.t('一张安静的纯色画布。');
      case '纹理': return this.t('细密的纸感网点，让空间多一点触感。');
      default: return this.t('透明度和染色仅作用于应用画布，底色跟随主题。');
    }
  }
  @Builder
  private ToneLegend(id: string, left: string, right: string, full: boolean) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
      Text(this.t(left)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
        .wordBreak(WordBreak.BREAK_WORD).id(this.appearanceControlId(id + '-low', full))
      Text(this.t(right)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
        .wordBreak(WordBreak.BREAK_WORD).id(this.appearanceControlId(id + '-high', full))
    }.width('100%')
  }
  @Builder
  private AppearanceTone(full: boolean) {
    Column() {
      Column({ space: 12 }) {
        this.SettingLabel('主题色调')
        Row() {
          ForEach(this.themePalette() ? ['白色', '深色'] : ['白色', '自定义', '深色'], (theme: string) => {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 7 }) {
                Stack() {
                  Circle().width(31).height(31).fill(theme === '白色' ? '#FAFAFC' : theme === '自定义' ? '#CFD1DA' : '#302E3E')
                    .stroke('#22888899').strokeWidth(1)
                  if (this.appearanceTone() === theme) {
                    this.Glyph(() => 0xe156, 15, () => theme === '深色' ? '#FFFFFF' : '#746095')
                  }
                  SurfaceRelief({ panelWidth: 40, panelHeight: 40, radius: 24, animate: this.animateWorkspacePanels(),
                    frame: reliefFrame(this.visualStyle, this.styleDepth * (this.appearanceTone() === theme ? -1 : .65),
                      this.dark, this.surface()) })
                }.width(40).height(40).borderRadius(20)
                  .border({ width: 1.5, color: this.appearanceTone() === theme ? this.accent() : Color.Transparent })
                  .id(this.appearanceControlId('appearance-tone-chip:' + theme, full))
                Text(this.t(theme)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10)
                  .fontColor(this.appearanceTone() === theme ? this.accent() : this.muted()).textAlign(TextAlign.Center)
                  .wordBreak(WordBreak.BREAK_WORD)
              }.width('100%')
            }.layoutWeight(1).height(LayoutPolicy.wrapContent).padding({ top: 4, bottom: 4 }).borderRadius(this.round(10))
              .backgroundColor(Color.Transparent).id((full ? 'appearance-tone:' : 'rail-tone:') + theme)
              .accessibilityText(this.t(theme)).accessibilitySelected(this.appearanceTone() === theme).focusBox(this.appearanceFocusBox())
              .onClick(() => this.animateGlass((): void => { this.showTone = false; this.theme = theme; this.persistAppearance(); }))
          }, (theme: string): string => theme)
        }.width('100%')
        if (!this.themePalette()) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 8 }) {
              this.Glyph(() => 0xf24f, 16, () => this.accent())
              Text(this.t('主题色彩色罗盘')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
                .fontColor(this.accent()).textAlign(TextAlign.Center).flexShrink(1).wordBreak(WordBreak.BREAK_WORD)
            }.width('100%').justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None)
          }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 38 }).padding(8)
            .backgroundColor(Color.Transparent).accessibilityText(this.t('主题色彩色罗盘'))
            .id(this.appearanceControlId('theme-color-compass', full)).enabled(this.colorTargetAvailable('theme'))
            .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(11) })
            .onClick(() => this.openColorCompass('theme', 'theme-color-compass'))
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
            space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
            Text(this.themeColorCaption()).fontFamily(this.fontFamily || 'HarmonyOS Sans')
              .fontSize(10).fontColor(this.muted()).wordBreak(WordBreak.BREAK_WORD)
              .id(this.appearanceControlId('theme-color-value', full))
            Button({ type: ButtonType.Normal }) {
              Text(this.t('恢复默认')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
                .fontColor(this.themeColor ? this.accent() : this.muted()).wordBreak(WordBreak.BREAK_WORD)
                .textAlign(TextAlign.Center).hitTestBehavior(HitTestMode.None)
            }.height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 36, maxWidth: '100%' })
              .backgroundColor(Color.Transparent).padding({ left: 8, right: 8, top: 6, bottom: 6 })
              .id(this.appearanceControlId('theme-color-reset', full)).accessibilityText(this.t('恢复默认'))
              .enabled(!!this.themeColor && this.colorTargetAvailable('theme'))
              .onClick(() => this.animateGlass((): void => { this.themeColor = ''; this.persistAppearance(); }))
          }.width('100%')
        }
      }.width('100%').margin({ top: 22 })
      if (!this.themePalette() && this.theme === '自定义') {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 8 }) {
            Text(this.t(this.showTone ? '收起自定义色调' : '调整自定义色调'))
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent())
              .wordBreak(WordBreak.BREAK_WORD).layoutWeight(1)
            Row() { this.Glyph(() => 0xe246, 18, () => this.accent()) }
              .rotate({ angle: this.showTone ? 180 : 0 }).animation({ duration: this.animateWorkspacePanels() ? 200 : 0 })
          }.width('100%').hitTestBehavior(HitTestMode.None)
        }.height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 40 }).width('100%')
          .backgroundColor(Color.Transparent).padding({ top: 12, bottom: 12, left: 8, right: 8 })
          .id(this.appearanceControlId('custom-tone-toggle', full)).accessibilitySelected(this.showTone)
          .accessibilityText(this.t(this.showTone ? '收起自定义色调' : '调整自定义色调'))
          .onClick(() => { this.showTone = !this.showTone; })
        if (this.showTone) {
          this.SettingLabel('主题灰度', () => `${Math.round(this.toneGray)}%`)
          this.SettingsSlider('theme-grayscale', '主题灰度', () => this.toneGray, 100,
            (v: number) => { this.toneGray = v; }, { save: true, fullPane: full })
          this.ToneLegend('theme-grayscale', '保留原色', '黑白灰', full)
          Divider().color(this.line()).margin({ top: 14, bottom: 14 })
          this.SettingLabel('自定义明暗', () => `${Math.round(this.lightness)}%`)
          this.SettingsSlider('theme-lightness', '自定义明暗', () => this.lightness, 100,
            (v: number) => { this.lightness = v; }, { save: true, fullPane: full })
          this.ToneLegend('theme-lightness', '深黑', '亮白', full)
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  private AppearanceCanvas(full: boolean) {
    Column() {
      Divider().color(this.line()).margin({ top: 14, bottom: 14 })
      this.SettingLabel('圆角', () => `${Math.round(this.radius)} / 32`)
      this.SettingsSlider('corner-radius', '圆角', () => this.radius, 32,
        (v: number) => { this.radius = v; }, { save: true, fullPane: full })
      Text(this.t('拖至 0 即为方角')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted()).width('100%')
      Divider().color(this.line()).margin({ top: 12, bottom: 12 })
      this.SettingLabel('背景画布')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(['默认', '纯色', '纹理', '透明'], (bg: string, index: number) => {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 7 }) {
              this.Glyph(() => bg === '默认' ? 0xf7ba : bg === '纹理' ? 0xf7bc : bg === '透明' ? 0xf156 : 0xef53, 14,
                () => this.canvasBackground === bg ? this.accent() : this.muted())
              Text(this.t(bg)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10)
                .fontColor(this.canvasBackground === bg ? this.accent() : this.muted()).textAlign(TextAlign.Center)
                .flexShrink(1).wordBreak(WordBreak.BREAK_WORD).id(this.appearanceControlId('canvas-label-' + index.toString(), full))
            }.justifyContent(FlexAlign.Center).width('100%').hitTestBehavior(HitTestMode.None)
          }.width('48%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 38 })
            .padding({ left: 6, right: 6, top: 8, bottom: 8 }).margin({ top: 8 }).borderRadius(this.round(10))
            .id((full ? 'appearance-background-' : 'rail-background-') + index.toString())
            .accessibilityText(this.t(bg)).accessibilitySelected(this.canvasBackground === bg).focusBox(this.appearanceFocusBox())
            .backgroundColor(this.canvasBackground === bg ? alpha(this.accent(), .14) : Color.Transparent)
            .border({ width: 1, color: this.canvasBackground === bg ? alpha(this.accent(), .5) : this.line(), radius: this.round(10) })
            .overlay(this.AppearanceControlRelief((full ? 'background-' : 'rail-background-') + index.toString(),
              this.canvasBackground === bg ? -.9 : .6, this.round(10)))
            .onAreaChange((_, area: Area) =>
              this.rememberSurface((full ? 'control:background-' : 'control:rail-background-') + index.toString(), 0, area))
            .onClick(() => this.animateGlass((): void => { this.canvasBackground = bg; this.persistAppearance(); }))
        })
      }.width('100%').margin({ top: 2 })
      StyledSwitch({ controlId: this.appearanceControlId('canvas-liquid-toggle', full), checked: this.canvasLiquid,
        theme: this.inputAppearance(), ink: this.ink(), muted: this.muted(), paletteBackground: this.baseColor(),
        title: this.t('液体玻璃效果'), detail: this.t('独立于背景类型，四种画布均可开启'),
        fontFamily: this.fontFamily, tile: true, motion: this.appearancePaneActive(full) && this.liquidMotionEnabled(),
        onChange: (value: boolean): void => { this.canvasLiquid = value; this.persistAppearance(); } })
        .margin({ top: 16, bottom: 12 })
      if (this.canvasBackground === '纯色') {
        Row() {
          ForEach(['跟随主题', '淡紫', '鼠尾草', '暖沙'], (name: string, index: number) => {
            Button({ type: ButtonType.Circle }) {
              Stack() {
                Circle().width(28).height(28).fill(this.solidTintColor(index))
                  .stroke(this.selectedSolidTint(index) ? this.accent() : this.line()).strokeWidth(1.5)
                if (this.selectedSolidTint(index)) {
                  this.Glyph(() => 0xe156, 13, () => this.ink())
                }
              }.hitTestBehavior(HitTestMode.None)
            }.id(this.appearanceControlId('tint-' + index.toString(), full))
              .width(38).height(38).padding(0).backgroundColor(Color.Transparent)
              .accessibilityText(this.t(name)).accessibilitySelected(this.selectedSolidTint(index))
              .bindTips(this.t(name)).focusBox(this.appearanceFocusBox())
              .onClick(() => this.chooseSolidTint(index, full))
          })
        }.justifyContent(FlexAlign.SpaceAround).width('100%').margin({ top: 12, bottom: 12 })
        Button({ type: ButtonType.Normal }) {
          Row({ space: 8 }) {
            this.Glyph(() => 0xf24f, 16, () => this.accent())
            Text(this.solid ? this.solid.toUpperCase() : this.t('调色罗盘 · 自定义'))
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.accent())
              .textAlign(TextAlign.Center).flexShrink(1)
          }.justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None)
        }.id(this.appearanceControlId('solid-color-compass', full))
          .accessibilityText(this.t('调色罗盘 · 自定义') + (this.solid ? ' ' + this.solid.toUpperCase() : ''))
          .bindTips(this.t('调色罗盘 · 自定义')).focusBox(this.appearanceFocusBox())
          .width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 38 }).padding(8)
          .backgroundColor(Color.Transparent).border({ color: this.line(), width: this.styleEdgeWidth(), radius: this.round(11) })
          .enabled(this.colorTargetAvailable('solid'))
          .onClick(() => this.openColorCompass('solid', 'solid-color-compass'))
      }
      if (this.canvasBackground === '透明') {
        this.SettingLabel('磨砂效果', () => `${Math.round(this.canvasBlur * 2.5)}%`)
        this.SettingsSlider('canvas-blur', '磨砂效果', () => this.canvasBlur, 40,
          (v: number) => { this.canvasBlur = v; }, { step: .4, compact: true, save: true, fullPane: full })
        this.SettingLabel('染色不透明度', () => `${Math.round(this.canvasOpacity)}%`)
        this.SettingsSlider('canvas-opacity', '染色不透明度', () => this.canvasOpacity, 100,
          (v: number) => { this.canvasOpacity = v; }, { compact: true, save: true, fullPane: full })
        this.SurfaceColorButton('canvas', this.appearanceControlId('canvas-color-compass', full), () => this.accent())
      }
      if (this.canvasBackground === '纹理') {
        this.TextureSettings(full)
      }
      if (this.textureVideoView.failed || this.textureVideoView.soundError) {
        Row({ space: 8 }) {
          Text(this.t(this.textureVideoView.failed ? '无法完成操作，请刷新并核对记录。' : '声音状态未能确认，请重试。'))
            .id(this.appearanceControlId('texture-sound-error', full)).fontSize(11).fontColor(this.muted()).layoutWeight(1)
          if (this.textureVideoView.failed) {
            Button(this.t('重试'), { type: ButtonType.Normal }).id(this.appearanceControlId('texture-video-retry', full)).fontSize(11)
              .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(this.foreground && !this.textureVideoView.busy)
              .onClick((): void => this.textureVideo?.retry())
          }
        }.width('100%')
      }
      if (this.canvasBackground !== '纹理' || !this.appearanceView.current?.texture) {
        Text(this.canvasCaption()).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(9).lineHeight(14.4).fontColor(this.muted()).margin({ top: 10 }).width('100%')
          .wordBreak(WordBreak.BREAK_WORD).id(this.appearanceControlId('canvas-detail', full))
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
  @Builder
  AppearanceState(full: boolean = false, page: string = '设置') {
    Column({ space: 8 }) {
      Text(this.t(this.appearanceStatus)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted()).width('100%')
        .wordBreak(WordBreak.BREAK_WORD).id(this.appearanceControlId('appearance-status', full, page))
      if (this.appearanceView.state === 'read-failed' || this.appearanceView.state === 'write-unknown') {
        Button(this.t('重新读取并核对'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.appearanceView.busy).id(this.appearanceControlId('appearance-recover', full, page))
          .onClick(() => this.recoverAppearance())
      }
      if (!this.tipSettingsRoute(page) && this.appearanceView.state === 'ready' && (this.appearanceView.dirty || this.appearanceInputError.length > 0)) {
        Button(this.t('保存当前外观'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.appearanceView.busy).id(this.appearanceControlId('appearance-save-preview', full, page))
          .onClick(() => this.saveAppearancePreview())
      }
    }.alignItems(HorizontalAlign.Start).width('100%').margin({ top: 13 })
      .id(this.appearanceControlId('appearance-state', full, page))
  }
  @Builder
  TextureSettings(full: boolean) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button(this.t('本地素材'), { type: ButtonType.Normal }).layoutWeight(1).height(36).fontSize(11)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).id(this.appearanceControlId('texture-file', full))
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
          .enabled(this.canEditTexture()).onClick((): void => { this.importTexture(); })
        Button(this.t('网络采集'), { type: ButtonType.Normal }).layoutWeight(1).height(36).fontSize(11)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).id(this.appearanceControlId('texture-link', full))
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(10) })
          .enabled(this.canEditTexture()).onClick((): void => this.openTextureLink())
      }.width('100%')
      if (this.textureImporting) { LoadingProgress().width(22).height(22).color(this.accent()).enableLoading(this.appearancePaneActive(full)) }
      if (this.appearanceView.current?.texture) {
        Text(this.appearanceView.current?.texture?.name || '').id(this.appearanceControlId('texture-name', full)).width('100%')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink()).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 12 }) {
          if (this.appearanceView.current?.texture?.kind !== 'image') {
            Button(this.t(this.appearanceView.current?.mediaPlaying ? '暂停' : '播放'), { type: ButtonType.Normal })
              .id(this.appearanceControlId('texture-play', full)).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(this.canEditTexture()).onClick((): void => {
                this.mediaPlaying = this.appearanceView.current?.mediaPlaying !== true;
                this.persistAppearance();
              })
          }
          Button(this.t('使用内置纹理'), { type: ButtonType.Normal }).id(this.appearanceControlId('texture-reset', full)).fontSize(11)
            .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(this.canEditTexture())
            .onClick((): void => { this.texture = null; this.textureImportFailed = false; this.persistAppearance(); })
        }.width('100%')
        if (this.textureVideoView.hasAudio) {
          Row({ space: 8 }) {
            Text(this.t('播放背景声音')).fontSize(11).fontColor(this.ink()).layoutWeight(1)
            StyledSwitch({ controlId: this.appearanceControlId('texture-sound', full), checked: this.textureVideoView.sound,
              controlEnabled: this.canEditTexture() && !this.textureVideoView.busy,
              theme: this.inputAppearance(), ink: this.ink(), muted: this.muted(), paletteBackground: this.baseColor(),
              title: this.t('播放背景声音'), motion: this.appearancePaneActive(full) && this.liquidMotionEnabled(),
              onChange: (value: boolean): void => this.textureVideo?.setSound(value) })
          }.width('100%')
        }
      } else {
        Text(this.t('图片 / GIF ≤ 25 MB，视频 ≤ 150 MB')).fontSize(10).fontColor(this.muted()).width('100%')
      }
      if (this.textureImportFailed || this.textureUnavailable) {
        Text(this.t(this.textureImportFailed ? '素材导入失败，请检查文件与可用存储空间。' : '无法完成操作，请刷新并核对记录。'))
          .id(this.appearanceControlId('texture-error', full)).fontSize(11).fontColor(this.muted()).width('100%')
      }
      if (this.textureUnavailable) {
        Button(this.t('重试'), { type: ButtonType.Normal }).id(this.appearanceControlId('texture-retry', full)).fontSize(11)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(this.canEditTexture())
          .onClick((): void => { this.textureKey = ''; this.syncTextureCanvas(); })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  private DailyTaskMark(id: string, settingsHome: boolean) {
    Stack() {
      ForEach([false, true], (checked: boolean) => {
        Text(String.fromCodePoint(checked ? 0xf635 : 0xef53)).fontFamily('MorrowIcons').fontSize(16)
          .fontColor(alpha(this.accent(), checked ? .9 : .4)).width(16).height(16).textAlign(TextAlign.Center)
          .opacity(this.daily.includes(id) === checked ? 1 : 0)
          .scale({ x: this.daily.includes(id) === checked ? 1 : .9, y: this.daily.includes(id) === checked ? 1 : .9 })
          .animation({ duration: this.animateDaily(settingsHome) ? 220 : 0, curve: this.dailySwapCurve })
      }, (checked: boolean) => checked ? 'done' : 'open')
      SurfaceRelief({ panelWidth: 16, panelHeight: 16, radius: 8, animate: this.animateDaily(settingsHome),
        frame: reliefFrame(this.visualStyle, this.styleDepth * (this.daily.includes(id) ? -.7 : .45), this.dark, this.surface()) })
    }.width(16).height(16).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
  private animateDaily(settingsHome: boolean): boolean {
    return this.foreground && !this.textureMotionReduced && !this.settingsTransitionBusy && this.appearancePaneActive(settingsHome);
  }
  @Builder
  DailyPanel(settingsHome: boolean = false) {
    Column() {
      Row({ space: 7 }) {
        this.Glyph(() => 0xeedd, 17, () => this.accent())
        Text(this.t('此刻的小事')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontWeight(600).fontColor(this.ink())
      }.width('100%').margin({ bottom: 17 })
      ForEach(this.dailyTipIds(), (s: string) => {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 9 }) {
            this.DailyTaskMark(s, settingsHome)
            Text(this.dailyTipText(s)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted())
              .decoration({ type: this.daily.includes(s) ? TextDecorationType.LineThrough : TextDecorationType.None }).layoutWeight(1)
          }.width('100%').padding({ top: 9, bottom: 9 })
        }.width('100%').height(LayoutPolicy.wrapContent).padding(0).backgroundColor(Color.Transparent).borderRadius(this.round(7))
          .focusBox(this.appearanceFocusBox()).accessibilityRole(AccessibilityRoleType.CHECKBOX)
          .accessibilityChecked(this.daily.includes(s)).accessibilityText(this.dailyTipText(s))
          .enabled(this.canChangeDaily(settingsHome, s)).onClick(() => this.setDailyCompletion([s], !this.daily.includes(s), settingsHome))
          .id(this.appearanceControlId('component-menu-daily:' + s, settingsHome)).focusable(true)
          .onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'daily:' + s, settingsHome))
          .bindContextMenuByResponseType(this.ActionMenu('daily:' + s, this.dailyTaskMenu(s, settingsHome)),
            ResponseType.RightClick, this.workbenchMenuOptions('daily:' + s))
          .bindMenu(this.appearancePaneActive(settingsHome) && this.keyboardMenuAnchor === 'daily:' + s,
            this.ActionMenu('daily:' + s, this.dailyTaskMenu(s, settingsHome)), this.workbenchMenuOptions('daily:' + s))
          .onDisAppear(() => this.keyboardMenuDismissed('daily:' + s))
      }, (s: string) => s)
      Text(this.tipTexts.caption || this.t('慢一点，也是在向前。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(9).fontColor(this.muted()).width('100%').margin({ top: 9 })
    }.padding(19).width('100%').borderRadius(this.glassCorner(22, 'panel:daily'))
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:daily').blur)).linearGradient(this.glassPaint('panel:daily').gradient)
      .overlay(this.Rim('daily', 22, this.appearanceSurfaceId('daily', settingsHome), true, this.appearancePaneActive(settingsHome)))
      .onAreaChange((_, area: Area) => this.rememberSurface(this.appearanceSurfaceId('daily', settingsHome), 22, area))
      .border(this.glassBorder('daily')).id(this.appearanceControlId('component-menu-daily', settingsHome)).focusable(true)
      .onKeyEvent((event: KeyEvent) => this.showKeyboardMenu(event, 'daily', settingsHome))
      .bindContextMenuByResponseType(this.ActionMenu('surface-context:daily', this.surfaceMenu('daily', settingsHome)),
        ResponseType.RightClick, this.surfaceContextMenuOptions('daily', settingsHome))
      .bindMenu(this.appearancePaneActive(settingsHome) && this.keyboardMenuAnchor === 'daily',
        this.ActionMenu('daily', this.surfaceMenu('daily', settingsHome)), this.workbenchMenuOptions('daily', Placement.BottomLeft))
  }
  @Builder
  private MusicPanelSurface(settingsHome: boolean = false) {
    SurfaceInteraction({ identity: this.appearanceSurfaceId('music', settingsHome),
      surfaceId: this.appearanceControlId('music-motion', settingsHome), radius: this.glassCorner(22, 'panel:music'),
      active: this.appearancePaneActive(settingsHome) && this.liquidMotionEnabled() && this.contextMenuAvailable(settingsHome) &&
        !this.dragSource && !this.musicDraggingFrom && (settingsHome || (this.showAppearance && !this.codexFace)),
      content: (): void => { this.MusicPanel(settingsHome) } })
  }
  @Builder
  MusicPanel(settingsHome: boolean = false) {
    MusicPanelContent({ view: this.musicView, callbacks: this.musicCallbacks, fontFamily: this.fontFamily,
      locale: this.locale, ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(), dark: this.dark, surface: this.surface(),
      style: this.visualStyle, depth: this.styleDepth, radiusScale: this.glassCorner(20) / 20, relief: this.glassPaint().relief,
      paletteBackground: this.baseColor(), surfaceActive: this.appearancePaneActive(settingsHome),
      motion: this.appearancePaneActive(settingsHome) && this.liquidMotionEnabled(),
      onDragging: (dragging: boolean): void => {
        const owner = this.appearanceSurfaceId('music', settingsHome);
        if (dragging || this.musicDraggingFrom === owner) { this.musicDraggingFrom = dragging ? owner : ''; }
      },
      extraMenu: (): ActionMenuEntry[] => this.surfaceMenu('music', settingsHome),
      renderMenu: (anchor: string, items: ActionMenuEntry[]): void => { this.ActionMenu(anchor, items); } })
      .padding(16).width('100%').borderRadius(this.glassCorner(22, 'panel:music'))
      .backdropBlur(this.backdropRadius(this.glassPaint('panel:music').blur))
      .linearGradient(this.glassPaint('panel:music').gradient)
      .overlay(this.Rim('music', 22, this.appearanceSurfaceId('music', settingsHome), true, this.appearancePaneActive(settingsHome)))
      .onAreaChange((_, area: Area) => this.rememberSurface(this.appearanceSurfaceId('music', settingsHome), 22, area))
      .border(this.glassBorder('music'))
  }
  @Builder
  Quote() {
    Column({ space: 10 }) {
      Text(this.t('“')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(42).fontColor(alpha(this.accent(), .4))
      Text(this.t('所有有趣的东西，\n都始于一点点好奇。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(22.8).fontColor(this.muted())
      Text(this.t('保持好奇，做你自己。')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(9).fontColor(this.muted())
    }.alignItems(HorizontalAlign.Start).padding({ left: 17, right: 17, top: 8, bottom: 8 }).width('100%')
  }

  private t(value: string): string { return uiText(value, this.locale); }
  private languageChoice(): string { return this.followSystemLanguage ? 'system' : this.locale; }
  private languageName(choice: string): string {
    return choice === 'system' ? this.t('跟随系统') : uiLanguageNames[choice];
  }
  private canPickLanguage(): boolean {
    return this.foregroundSurfaceAvailable() && (this.settingsSurfaceVisible() ? this.settingsPage === '设置' :
      this.viewportWidth >= 1050 && this.showAppearance && !this.codexFace);
  }
  private systemLanguageChanged(): void {
    if (this.followSystemLanguage) { this.locale = resolveUiLocale('system', this.systemLanguage); }
  }
  private selectLanguage(index: number): void {
    const choice = uiLanguageChoices[index];
    if (!choice || choice === this.languageChoice()) { return; }
    this.followSystemLanguage = choice === 'system';
    this.locale = resolveUiLocale(choice, this.systemLanguage);
    this.persistAppearance();
  }
  private changeMaterial(field: string, value: string): void {
    const v = JSON.parse(JSON.stringify(this.materialDraft)) as MaterialChoice;
    if (field === 'mode') {
      if (this.materialSaving || !this.editingOwnMaterial() || !materialModes.includes(value)) { return; }
      v.mode = value;
      if (value !== '跟随主题') {
        const preset = materialPreset(value, this.glassOpacity);
        v.blur = preset.blur;
        v.opacity = preset.opacity;
      }
    } else if (field === 'enabled') { v.enabled = value === 'true'; }
    else if (field === 'follow') {
      if (!canFollow(this.materials, v.id, value)) { return; }
      v.follow = value;
    } else { v.color = value; }
    this.animateGlass((): void => { this.materialDraft = v; });
  }
  private materialIds(): string[] {
    const legacySummary = this.materials.some((m: MaterialChoice) => m.follow === 'summary') ? ['summary'] : [];
    return Array.from(new Set<string>(['navigation', 'corner-tips', 'search', 'hero', 'quick-capture', 'appearance',
      ...Object.keys(this.pluginMaterialTitles()), 'daily', 'music', 'footer', 'empty', ...summaryMaterialIds, ...legacySummary,
      ...this.cards.filter((c: CardView) => !c.deleted).map((c: CardView) => 'card:' + c.id), ...this.materials.map((m: MaterialChoice) => m.id)]));
  }
  private materialCatalogIds(): string[] {
    return this.themeOverridesMaterials() ? tipComponentIds : this.materialIds();
  }
  private canPickMaterialSource(component: string): boolean {
    return this.foregroundSurfaceAvailable() && this.settingsOpen && this.settingsPage.startsWith('材质 /') &&
      this.materialDraft.id === component && !this.materialSaving;
  }
  private materialSourceOptions(component: string): StyledSelectOption[] {
    const sources = Array.from(new Set<string>(['', ...this.materialIds(), this.materialDraft.follow]))
      .filter((id: string): boolean => id !== component);
    const blocked = blockedMaterialSources(this.materials, component, sources);
    const cardTitles = new Map<string, string>();
    for (const card of this.cards) { cardTitles.set('card:' + card.id, card.title); }
    return sources.map((id: string): StyledSelectOption => {
      const name = id ? (cardTitles.get(id) ?? this.materialTitle(id)) : this.t('主题或自身设置');
      const disabled = blocked.has(id);
      return { value: disabled ? name + ' · ' + this.t('会形成循环') : name, optionKey: id, disabled };
    });
  }
  private previewMaterials(): MaterialChoice[] {
    return [...this.materials.filter((m: MaterialChoice) => m.id !== this.materialDraft.id), this.materialDraft];
  }
  private previewMaterial(): MaterialChoice | undefined { return resolveMaterial(this.previewMaterials(), this.materialDraft.id); }
  private editingOwnMaterial(): boolean { return this.materialDraft.enabled && this.materialDraft.follow.length === 0; }
  private previewRadius(): number { return this.surfaceRadius(this.previewMaterial()); }
  private previewDepth(): number { const depth = this.previewMaterial()?.depth ?? -1; return depth < 0 ? this.styleDepth : depth; }
  private previewMode(): string { const m = this.previewMaterial(); return m && m.mode !== '跟随主题' ? m.mode : this.mode; }
  private materialSource(id: string): string {
    const saved = this.materials.find((m: MaterialChoice) => m.id === id);
    return saved?.follow ?? (summaryMaterialIds.includes(id) && this.material(id) ? 'summary' : '');
  }
  private followDescription(id: string): string {
    if (this.themeOverridesMaterials()) { return this.t(id === 'footer' ? '透明浮层（默认）' : '跟随主题'); }
    const follow = this.materialSource(id);
    if (follow) { return this.t('跟随：{name}').replace('{name}', (): string => this.materialTitle(follow)); }
    if (this.material(id)) { return this.t('独立材质'); }
    return this.t(id === 'footer' ? '透明浮层（默认）' : '跟随主题');
  }
  private materialFollowLabel(): string {
    const chain = materialFollowChain(this.previewMaterials(), this.materialDraft.id);
    if (chain.length === 0) { return this.t('可跟随其他组件；解除跟随后恢复自己的设置。'); }
    const path = chain.map((id: string): string => this.materialTitle(id)).join(' → ');
    return this.t('跟随链：{path}').replace('{path}', (): string => path);
  }
  private colorTargetAvailable(target: ColorCompassTarget): boolean {
    if (target === 'solid') { return !this.themeOverridesMaterials() && this.canvasBackground === '纯色'; }
    if (target === 'canvas') { return !this.themeOverridesMaterials() && this.canvasBackground === '透明'; }
    if (this.themePalette()) { return false; }
    return target === 'theme' || (this.settingsOpen && this.settingsPage.startsWith('材质 /') &&
      this.editingOwnMaterial() && !this.materialSaving);
  }
  private openColorCompass(target: ColorCompassTarget, opener: string): void {
    if (!this.foregroundSurfaceAvailable() || !this.colorTargetAvailable(target)) { return; }
    const color = target === 'theme' ? this.themeColor || this.accent() :
      target === 'solid' ? this.canvasBackgroundColorValue() : target === 'canvas' ? this.canvasTint() :
        this.materialDraft.color || this.surface();
    this.compassColor = hsvFromHex(color);
    this.compassHex = hexFromHsv(this.compassColor);
    this.compassHexInvalid = false;
    this.compassHexComposing = false;
    this.compassHexFocused = false;
    this.compassRevoked = false;
    this.rememberPaneFocus(opener);
    this.colorCompass = { target: target, route: this.paneRoute(), material: target === 'material' ? this.materialDraft.id : '' };
  }
  private colorCompassEditable(): boolean {
    const session = this.colorCompass;
    return !!session && this.pageAlive && this.foreground && !this.studioClosing && !this.compassRevoked &&
      this.paneRoute() === session.route && this.colorTargetAvailable(session.target) &&
      (session.target !== 'material' || this.materialDraft.id === session.material);
  }
  private revokeColorCompass(): void {
    this.compassRevoked = true;
    this.compassPreview = '';
  }
  private compassPreviewFor(target: ColorCompassTarget): string {
    return this.colorCompass?.target === target ? this.compassPreview : '';
  }
  private selectCompassColor(color: CompassColor): void {
    if (!this.colorCompassEditable()) { return; }
    this.compassColor = color;
    this.compassHex = hexFromHsv(color);
    this.compassHexInvalid = false;
    this.compassHexComposing = false;
    const target = this.colorCompass?.target;
    if ((target === 'theme' || target === 'canvas') && this.compassPreview !== this.compassHex) {
      if (target === 'theme') { this.finishGlassPaint(); }
      this.compassPreview = this.compassHex;
    }
  }
  private editCompassHex(value: string, preview?: PreviewText): void {
    if (!this.colorCompassEditable()) { return; }
    this.compassHex = value;
    this.compassHexComposing = !!preview?.value;
    this.compassHexInvalid = false;
  }
  private submitCompassHex(apply: boolean): void {
    if (!this.colorCompassEditable() || this.compassHexComposing) { return; }
    const value = parseCompassHex(this.compassHex);
    if (!value) { this.compassHexInvalid = true; return; }
    if (apply) { this.closeColorCompass(value); }
    else { this.selectCompassColor(hsvFromHex(value)); }
  }
  private closeColorCompass(value?: string): void {
    const session = this.colorCompass;
    if (!session || this.studioClosing) { return; }
    this.beginStudioExit('color-compass', () => {
      if (this.colorCompass !== session) { return; }
      const selected = this.colorCompassEditable() ? value : undefined;
      if (!this.pageAlive || !this.foreground) {
        this.colorCompass = undefined;
        this.compassPreview = '';
        return;
      }
      if (session.target === 'material') {
        this.colorCompass = undefined;
        if (selected) { this.changeMaterial('color', selected); }
        return;
      }
      if (!selected && !this.compassPreview) { this.colorCompass = undefined; return; }
      this.animateGlass((): void => {
        this.colorCompass = undefined;
        this.compassPreview = '';
        if (!selected) { return; }
        if (session.target === 'theme') { this.themeColor = selected; }
        else if (session.target === 'solid') { this.solid = selected; }
        else { this.canvasColor = selected; }
      });
      if (selected) { this.persistAppearance(); }
    });
    this.releaseStudioInput();
  }
  @Builder
  private SurfaceColorButton(target: ColorCompassTarget, id: string, iconColor: () => string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 8 }) {
        this.Glyph(() => 0xf24f, 16, iconColor)
        Text(this.t('调色罗盘 · 自定义')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.accent())
      }.justifyContent(FlexAlign.Center)
    }.width('100%').height(38).backgroundColor(Color.Transparent)
      .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(11) })
      .id(id).enabled(this.colorTargetAvailable(target)).onClick(() => this.openColorCompass(target, id))
  }
  @Builder
  private MaterialListButton(id: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        Column({ space: 2 }) {
          Text(this.materialTitle(id)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(16).fontColor(this.ink()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.followDescription(id)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(14).fontColor(this.muted()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Row() { this.Glyph(() => 0xf63a, 24, () => this.muted()) }.rotate({ angle: 180 })
      }.width('100%')
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 72 })
      .padding({ left: 20, right: 20, top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
      .borderRadius(this.glassCorner(16)).focusBox(this.appearanceFocusBox()).id('component-entry:' + id)
      .onClick(() => this.beginMaterial(id, 'component-entry:' + id))
  }
  @Builder
  private MaterialList() {
    List({ space: 20, scroller: this.materialListScroller }) {
      ListItem() {
        Text(this.t('为组件或单张卡片设置独立材质；未开启自定义时跟随空间外观。'))
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(22.4).fontColor(this.muted()).width('100%')
      }
      Repeat<string>(this.materialCatalogIds())
        .each((entry: RepeatItem<string>) => {
          ListItem() {
            SettingsGlassPanel({ paint: this.glassPaint(), blurRadius: this.backdropRadius(this.glassPaint().blur),
              corner: this.glassCorner(16), dark: this.dark, motion: this.appearancePaneActive(true, '组件与卡片') && this.liquidMotionEnabled(),
              panelId: 'component-surface:' + entry.item, content: (): void => { this.MaterialListButton(entry.item) } })
          }
        })
        .key((id: string): string => id)
        .virtualScroll({ reusable: false })
      ListItem() { this.AppearanceState(true, '组件与卡片') }
    }.layoutWeight(1).width('100%').scrollBar(BarState.Off).contentEndOffset(20).cachedCount(2)
      .id(this.appearanceControlId('settings-scroll', true, '组件与卡片'))
      .onDidScroll(() => this.rememberSettingsScroll('组件与卡片'))
      .onScrollIndex((first: number) => this.materialListIndexChanged(first))
  }
  @Builder
  TipSettings() {
    WorkspaceTipEditor({
      epoch: this.tipEpoch, revision: this.tipRevision, rows: this.tipDraft, caption: this.tipCaption,
      daily: this.materialDraft.id === 'daily', active: this.settingsPaneVisible && this.canEditTipDraft(),
      accent: this.accent(), ink: this.ink(), muted: this.muted(), surface: this.surface(), dark: this.dark,
      radius: this.round(18), line: this.line(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale,
      motion: !this.textureMotionReduced, hardware: this.workspaceUsesHardwareKeyboard(), scroller: this.tipScroller,
      owns: (epoch: number, revision: number): boolean => this.settingsPaneVisible &&
        this.canEditTipDraft(epoch) && this.tipRevision === revision,
      append: (epoch: number): string => this.addTip(epoch),
      reset: (epoch: number): void => { if (this.canEditTipDraft(epoch)) { this.resetTipDraft(); } },
      edit: (id: string, text: string, epoch: number): void => this.editTipText(id, text, epoch),
      focus: (id: string, epoch: number): void => { if (this.canEditTipDraft(epoch)) { this.tipFocused = id; } },
      move: (id: string, delta: number, epoch: number): void => this.moveTip(id, delta, epoch),
      remove: (id: string, epoch: number): void => this.removeTip(id, epoch),
      reorder: (source: string, target: string, after: boolean, epoch: number, revision: number): void =>
        this.reorderTip(source, target, after, epoch, revision)
    })
  }
  @Builder
  TipSettingsFooter(page: string) {
    Column({ space: 8 }) {
      if (this.tipTooLong() || this.tipSaveError) {
        Text(this.t(this.tipTooLong() ? '已超出 16000 字符，请缩短内容后再应用。' : this.tipSaveError))
          .id('tip-save-error').fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink()).width('100%')
      }
      if (this.appearanceView.state !== 'ready' || this.appearanceView.busy) { this.AppearanceState(true, page) }
      Row({ space: 8 }) {
        Button(this.t('取消'), { type: ButtonType.Capsule }).fontSize(13).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').id('tip-cancel').enabled(!this.materialSaving).onClick(() => this.backSettings())
        Blank()
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 8 }) {
            this.Glyph(() => this.materialSaving ? 0xf800 : 0xf636, 18, () => onAccent(this.accent()))
            Text(this.t(this.materialSaving ? '正在保存' : '保存设置')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
              .fontSize(13).fontColor(onAccent(this.accent())).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          }
        }.height(40).padding({ left: 18, right: 18 }).backgroundColor(this.accent()).constraintSize({ maxWidth: '68%' })
          .accessibilityText(this.t(this.materialSaving ? '正在保存' : '保存设置')).id('tip-apply')
          .enabled(this.canApplyTipSettings()).onClick(() => this.applyMaterial())
      }.width('100%')
    }.width('100%').padding(12).margin({ top: 10, bottom: 10 }).borderRadius(this.round(18))
      .backdropBlur(this.backdropRadius(this.glassPaint('readable').blur)).linearGradient(this.glassPaint('readable').gradient)
  }
  @Builder
  private MaterialPreviewLabel() {
    Column({ space: 10 }) {
      this.Glyph(() => 0xeea9, 23, () => this.accent())
      Text(this.t('材质预览')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontColor(this.ink())
      Text(this.materialTitle(this.materialDraft.id)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13)
        .fontColor(this.muted()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
    }.width('100%').padding(12).justifyContent(FlexAlign.Center)
  }
  @Builder
  private MaterialPreview() {
    Stack() {
      if (this.materialDraft.id === 'footer' && !this.previewMaterial()) {
        this.MaterialPreviewLabel()
      } else {
        Column() { this.MaterialPreviewLabel() }
          .width('100%').height('100%').justifyContent(FlexAlign.Center)
          .borderRadius(this.glassCorner(20, 'preview')).backdropBlur(this.backdropRadius(this.glassPaint('preview').blur))
          .linearGradient(this.glassPaint('preview').gradient).border(this.glassPaint('preview').border)
          .overlay(this.DraftRim()).id('component-preview-glass')
          .onAreaChange((_, area: Area) => this.rememberSurface('material-preview', 0, area))
      }
    }.width('100%').height(210).padding(20).borderRadius(this.round(20)).id('component-preview')
      .linearGradient({ direction: GradientDirection.Right, colors: [[alpha(this.accent(), .35), 0], [this.baseColor(), 1]] })
  }
  @Builder
  private MaterialSource(component: string) {
    Column({ space: 10 }) {
      StyledSelectField({ theme: this.inputAppearance(), label: this.t('材质来源'),
        value: this.materialDraft.follow ? this.materialTitle(this.materialDraft.follow) : this.t('主题或自身设置'),
        options: this.materialSourceOptions(component), selectedKey: this.materialDraft.follow,
        fieldId: 'component-follow-source', fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(),
        controlEnabled: this.canPickMaterialSource(component), menuOpen: this.selectFieldMenu === 'component-follow-source',
        onChoose: (_index: number, option: StyledSelectOption): void => {
          const source = option.optionKey;
          if (source !== undefined && source !== this.materialDraft.follow && this.canPickMaterialSource(component)) {
            this.changeMaterial('follow', source);
          }
        },
        onMenuChanged: (visible: boolean): void => this.selectFieldMenuChanged('component-follow-source', visible) })
      Text(this.materialFollowLabel())
        .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(18).fontColor(this.muted())
        .width('100%').id('component-follow-chain')
    }.width('100%')
  }
  @Builder
  private MaterialPreviewSection(tipSettings: boolean) {
    Column({ space: 16 }) {
      this.MaterialPreview()
      this.MaterialSource(this.materialDraft.id)
      StyledSwitch({ controlId: 'component-custom-toggle', checked: this.materialDraft.enabled,
        controlEnabled: this.materialDraft.follow.length === 0 && !this.materialSaving,
        theme: this.inputAppearance(), ink: this.ink(), muted: this.muted(), paletteBackground: this.baseColor(),
        title: this.t('使用自定义材质'),
        detail: this.t(this.materialDraft.id === 'footer' ? '关闭时保持透明浮层；开启后使用下方材质。自定义参数会保留。' :
          '关闭后跟随主题，保留本项自定义参数'),
        fontFamily: this.fontFamily, titleSize: 14, detailSize: 12, tile: true, motion: this.liquidMotionEnabled(),
        onChange: (value: boolean): void => {
          if (!this.materialSaving && this.materialDraft.follow.length === 0) { this.changeMaterial('enabled', value.toString()); }
        } })
      Column({ space: 8 }) {
        if (!tipSettings) {
          Button(this.t('应用到此组件'), { type: ButtonType.Normal }).id('component-apply').width('100%').height(44)
            .fontSize(13).borderRadius(this.round(11)).backgroundColor(this.accent())
            .fontColor(this.dark ? '#302D43' : '#FFFFFF').onClick(() => this.applyMaterial())
        }
        Button(this.t('重置为跟随主题'), { type: ButtonType.Normal }).id('component-reset').width('100%').height(44)
          .fontSize(13).backgroundColor(Color.Transparent).fontColor(this.accent())
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(11) })
          .onClick(() => this.animateGlass((): void => {
            const choice = new MaterialChoice();
            choice.id = this.materialDraft.id;
            this.materialDraft = choice;
          }))
        if (!tipSettings) {
          Button(this.t('取消'), { type: ButtonType.Normal }).id('component-cancel').width('100%').height(44)
            .fontSize(13).borderRadius(this.round(11)).backgroundColor(Color.Transparent).fontColor(this.accent())
            .onClick(() => this.backSettings())
        }
      }.width('100%')
    }.padding(24).width('100%')
  }
  @Builder
  private MaterialModeRelief(mode: string) {
    if (this.visualStyle === 'neumorphism' && this.styleDepth > 0) {
      RecessedGlassRelief({ style: this.visualStyle, depth: this.styleDepth, dark: this.dark, radius: 20,
        choiceSelected: this.materialDraft.mode === mode, controlEnabled: this.editingOwnMaterial() && !this.materialSaving })
        .width(this.surfaceAreas['control:component-mode:' + mode + ':0']?.[0] ?? 0).height(40)
        .hitTestBehavior(HitTestMode.None)
    }
  }
  @Builder
  private MaterialModeChips() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
      ForEach(materialModes, (mode: string, index: number) => {
        Button(this.materialDraft.mode === mode ? this.t('✓') + ' ' + this.t(mode) : this.t(mode),
          { type: ButtonType.Normal }).id('component-mode-' + index).accessibilityText(this.t(mode))
          .accessibilitySelected(this.materialDraft.mode === mode).fontSize(13).height(40).padding({ left: 14, right: 14 })
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').focusBox(this.appearanceFocusBox())
          .fontColor(this.materialDraft.mode === mode ? this.accent() : this.ink())
          .backgroundColor(this.materialDraft.mode === mode ? alpha(this.accent(), .15) : Color.Transparent)
          .border({ width: this.styleEdgeWidth(), color: this.materialDraft.mode === mode ? Color.Transparent : this.line(),
            radius: this.visualStyle === 'neumorphism' ? 20 : this.round(11) })
          .overlay(this.MaterialModeRelief(mode))
          .onAreaChange((_, area: Area) => this.rememberSurface('control:component-mode:' + mode, 0, area))
          .enabled(this.editingOwnMaterial() && !this.materialSaving)
          .onClick(() => this.changeMaterial('mode', mode))
      }, (mode: string): string => mode)
    }.width('100%').id('component-mode-choices')
  }
  @Builder
  private MaterialParameters() {
    Column({ space: 14 }) {
      Text(this.t('玻璃质感')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14)
        .fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%')
      Column({ space: 14 }) {
        this.MaterialModeChips()
        this.SettingLabel('模糊', () => Math.round(this.materialDraft.blur * 2.5) + '%')
        this.SettingsSlider('component-blur', '模糊', () => this.materialDraft.blur, 40,
          (v: number) => this.setMaterialValue('blur', v), { step: .4, acceptInput: () => this.editingOwnMaterial() })
        this.SettingLabel('不透明度', () => Math.round(this.materialDraft.opacity) + '%')
        this.SettingsSlider('component-opacity', '不透明度', () => this.materialDraft.opacity, 100,
          (v: number) => this.setMaterialValue('opacity', v), { acceptInput: () => this.editingOwnMaterial() })
        if (this.visualStyle !== 'flat') {
          this.SettingLabel('立体深度', () => Math.round(this.previewDepth() * 100) + '%')
          this.SettingsSlider('component-style-depth', '立体深度', () => this.previewDepth() * 100, 200,
            (v: number) => this.setMaterialValue('depth', v / 100), { step: 2, acceptInput: () => this.editingOwnMaterial() })
          Row() {
            Button(this.t('跟随主题'), { type: ButtonType.Normal }).id('component-depth-inherit')
              .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(this.editingOwnMaterial() && this.materialDraft.depth >= 0).onClick(() => this.setMaterialValue('depth', -1))
          }.width('100%').justifyContent(FlexAlign.End)
        }
        this.SettingLabel('圆角', () => Math.round((this.materialDraft.inheritRadius ? this.radius : this.materialDraft.radius) / 32 * 100) + '%')
        this.SettingsSlider('component-radius', '圆角', () => this.materialDraft.inheritRadius ? this.radius : this.materialDraft.radius, 32,
          (v: number) => this.setMaterialValue('radius', v), { step: .32, acceptInput: () => this.editingOwnMaterial() })
        Row() {
          Button(this.t('跟随主题'), { type: ButtonType.Normal }).id('component-radius-inherit')
            .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(this.editingOwnMaterial() && !this.materialDraft.inheritRadius)
            .onClick(() => this.setMaterialValue('radius', this.radius, true))
        }.width('100%').justifyContent(FlexAlign.End)
        if (!this.themePalette()) {
          this.SurfaceColorButton('material', 'material-color-compass', () => this.materialDraft.color || this.accent())
          Button(this.t('使用主题染色'), { type: ButtonType.Normal }).id('component-color-inherit')
            .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(this.colorTargetAvailable('material') && this.materialDraft.color.length > 0)
            .onClick(() => this.changeMaterial('color', ''))
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
        .enabled(this.editingOwnMaterial()).opacity(this.editingOwnMaterial() ? 1 : .45)
    }.alignItems(HorizontalAlign.Start).padding(24).width('100%')
  }
  @Builder
  private MaterialEditor(page: string) {
    Column({ space: 20 }) {
      SettingsGlassPanel({ paint: this.glassPaint(), blurRadius: this.backdropRadius(this.glassPaint().blur),
        corner: this.glassCorner(20), dark: this.dark, motion: this.liquidMotionEnabled(),
        panelId: 'material-preview-settings', content: (): void => { this.MaterialPreviewSection(this.tipSettingsRoute(page)) } })
      SettingsGlassPanel({ paint: this.glassPaint(), blurRadius: this.backdropRadius(this.glassPaint().blur),
        corner: this.glassCorner(20), dark: this.dark, motion: this.liquidMotionEnabled(),
        panelId: 'material-parameters-settings', content: (): void => { this.MaterialParameters() } })
    }.width('100%').enabled(!this.materialSaving)
  }
  @Builder
  DraftRim() {
    Stack() {
      GlassShadows({ panelWidth: this.surfaceAreas['material-preview:0']?.[0] ?? 0,
        panelHeight: this.surfaceAreas['material-preview:0']?.[1] ?? 0, corner: this.glassCorner(20, 'preview'),
        shadows: this.glassPaint('preview').shadows })
      GlassMaterialRim({ dark: this.dark, radius: this.glassCorner(20, 'preview'), intensity: this.glassPaint('preview').liquid,
        motion: this.liquidMotionEnabled() })
    }.width(this.surfaceAreas['material-preview:0']?.[0] ?? 0).height(this.surfaceAreas['material-preview:0']?.[1] ?? 0)
      .clip(false).hitTestBehavior(this.rimHitTest('preview'))
  }
  @Builder
  private FontFamilyInput() {
    TextInput({ text: this.fontDraft, placeholder: this.fontFieldFocused ? 'HarmonyOS Sans' : this.t('系统字体名称') })
      .id('font-family').accessibilityText(this.t('系统字体名称'))
      .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontColor(this.ink())
      .placeholderFont({ size: 13, family: this.fontFamily || 'HarmonyOS Sans' }).placeholderColor(this.muted())
      .height(54).padding({ left: 14, right: 14, top: 0, bottom: 0 }).width('100%')
      .backgroundColor(Color.Transparent).focusBox({ strokeWidth: LengthMetrics.vp(0) })
      .caretColor(this.accent()).selectedBackgroundColor(alpha(this.accent(), .22))
      .maxLength(128).enabled(this.fontView.canChange).enterKeyType(EnterKeyType.Done)
      .onFocus(() => { this.fontFieldFocused = true; })
      .onBlur(() => { this.fontFieldFocused = false; this.fontDraftComposing = false; })
      .onChange((value: string, preview?: PreviewText): void => this.editFontDraft(value, preview))
      .onSubmit(() => this.chooseFont(false))
  }

  @Builder
  private FontFamilyField() {
    Stack({ alignContent: Alignment.TopStart }) {
      StyledInputFrame({ theme: this.inputAppearance(), controlEnabled: this.fontView.canChange,
        focused: this.fontFieldFocused, errorColor: this.fontDraftInvalid() ? (this.dark ? '#FFB4AB' : '#BA1A1A') : '',
        labelGapStart: 10, labelGapWidth: (this.fontFieldFocused || this.fontDraft.length > 0) ? this.fontLabelWidth : 0,
        content: (): void => { this.FontFamilyInput() } })
        .width('100%').margin({ top: 8 })
      if (this.fontFieldFocused || this.fontDraft.length > 0) {
        Text(this.t('系统字体名称')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(16)
          .fontColor(this.fontFieldFocused ? this.accent() : this.muted())
          .width(LayoutPolicy.wrapContent).constraintSize({ maxWidth: '90%' }).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 4, right: 4 }).position({ x: 10, y: 0 })
          .onAreaChange((_, area: Area) => { this.fontLabelWidth = Number(area.width); })
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width('100%')
  }

  @Builder
  FontSettings() {
    Column({ space: 16 }) {
      Text(this.currentFontLabel()).id('font-current').fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(16)
        .fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%')
      this.FontFamilyField()
      if (this.fontDraftInvalid()) {
        Text(this.t('字体名称最多 128 字节，且不能包含控制字符。')).id('font-family-error')
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.dark ? '#FFB4AB' : '#BA1A1A').width('100%')
      }
      StyledSelectField({ theme: this.inputAppearance(), label: this.t('选择系统字体'),
        value: this.fontDraft.trim() || this.t('默认字体'),
        options: [{ value: this.t('默认字体'), optionKey: '' },
          ...this.systemFontFamilies.map((family: string): StyledSelectOption => ({ value: family, optionKey: family }))],
        selectedKey: this.fontDraft.trim(), fieldId: 'font-system', fontFamily: this.fontFamily || 'HarmonyOS Sans',
        ink: this.ink(), muted: this.muted(), controlEnabled: this.canPickSystemFont(), menuOpen: this.selectFieldMenu === 'font-system',
        onChoose: (_index: number, option: StyledSelectOption): void => {
          if (this.canPickSystemFont()) {
            this.editFontDraft(option.optionKey);
            this.fontDraftEdited = true;
          }
        },
        onMenuChanged: (visible: boolean): void => this.selectFieldMenuChanged('font-system', visible) })
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(12) } }) {
        Button(this.t('应用字体'), { type: ButtonType.Capsule }).id('font-apply').height(40).padding({ left: 20, right: 20 })
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14)
          .fontColor(this.dark ? '#302D43' : '#FFFFFF').backgroundColor(this.accent()).focusBox(this.appearanceFocusBox())
          .enabled(this.canPickSystemFont() && !this.fontDraftInvalid()).onClick(() => this.chooseFont(false))
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 8 }) {
            this.Glyph(() => 0xe0b1, 18, () => this.accent())
            Text(this.t('导入字体文件')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontColor(this.accent())
          }
        }.id('font-import').height(40).padding({ left: 16, right: 16 }).backgroundColor(Color.Transparent)
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(20) }).focusBox(this.appearanceFocusBox())
          .accessibilityText(this.t('导入字体文件')).enabled(this.canPickSystemFont()).onClick(() => this.importFont())
        Button(this.t('恢复默认'), { type: ButtonType.Capsule }).id('font-reset').height(40).padding({ left: 14, right: 14 })
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontColor(this.accent())
          .backgroundColor(Color.Transparent).focusBox(this.appearanceFocusBox())
          .enabled(this.canPickSystemFont()).onClick(() => this.chooseFont(true))
      }.width('100%')
      Text(this.t('支持 TTF / OTF，最大 20 MiB。未安装的系统字体会自动回退。'))
        .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.muted()).lineHeight(21).width('100%')
      Text('Morrow · Aa 123\n中文 · 日本語 · 한국어 · Русский').id('font-preview')
        .fontFamily(this.fontPreviewFamily()).fontSize(22).lineHeight(35).fontColor(this.ink())
        .width('100%').margin({ top: 8 })
      if (this.fontView.busy) {
        Progress({ value: 0, type: ProgressType.Linear }).id('font-working').width('100%').height(3).color(this.accent())
          .style({ enableScanEffect: true })
      } else if (this.fontStatusText()) {
        Text(this.fontStatusText()).id('font-status').fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(12).lineHeight(20).fontColor(this.muted()).width('100%')
        if (['unknown', 'read-failed', 'unavailable'].includes(this.fontView.status)) {
          Button(this.t(this.fontView.status === 'unknown' ? '核对原保存' : '重试'), { type: ButtonType.Normal })
            .id('font-retry').fontSize(12).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontColor(this.accent()).backgroundColor(Color.Transparent).onClick(() => this.retryFont())
        }
      }
    }.alignItems(HorizontalAlign.Start).padding({ top: 16, bottom: 16 }).width('100%')
      .onAppear(() => this.loadSystemFontFamilies())
  }
  @Builder
  private CompassHexField() {
    Row() {
      TextInput({ text: this.compassHex, placeholder: '#8E7CC3' }).id('color-compass-hex')
        .accessibilityText(this.t('HEX 色值')).enableKeyboardOnFocus(false).enterKeyType(EnterKeyType.Done)
        .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(16).fontColor(this.ink())
        .backgroundColor(Color.Transparent).height(46).padding(0).layoutWeight(1)
        .enabled(this.colorCompassEditable())
        .onFocus((): void => { this.compassHexFocused = true; })
        .onBlur((): void => { this.compassHexFocused = false; })
        .onChange((value: string, preview?: PreviewText): void => this.editCompassHex(value, preview))
        .onSubmit(() => this.submitCompassHex(false))
      Button('✓', { type: ButtonType.Normal }).width(40).height(40).padding(0).fontSize(18)
        .fontColor(this.accent()).backgroundColor(Color.Transparent)
        .accessibilityText(this.t('预览色值')).id('color-compass-preview')
        .enabled(this.colorCompassEditable() && !this.compassHexComposing)
        .onClick(() => this.submitCompassHex(false))
    }.width('100%').padding({ left: 12, right: 4 })
  }
  private colorCompassTitle(): string {
    const target = this.colorCompass;
    switch (target?.target) {
      case 'theme': return this.t('主题色彩色罗盘');
      case 'canvas': return this.t('画布染色罗盘');
      case 'material': return this.materialTitle(target.material) + ' · ' + this.t('自定义颜色');
      default: return this.t('给空间一点颜色');
    }
  }
  @Builder
  private ColorCompassPanel() {
    Flex({ direction: FlexDirection.Column, alignItems: ItemAlign.Stretch }) {
      Column() {
        this.StudioHeader(0xf24f, this.colorCompassTitle(),
          'color-compass-title', 'color-compass-close', () => '关闭', () => !this.studioClosing,
          () => this.closeColorCompass())
      }.width('100%').flexShrink(0)
      Scroll() {
        Column({ space: 10 }) {
          Text(this.t(this.compassRevoked ? '外观已更新，请重新打开色彩罗盘。' : '拖动罗盘选取色相与饱和度，再调整明暗。也可以直接输入色值。'))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted()).lineHeight(19)
            .width('100%').margin({ top: 12, bottom: 4 })
          ColorWheel({ color: this.compassColor, diameter: Math.min(232, Math.max(22, this.studioDialogWidth(460) - 52)),
            acceptInput: this.colorCompassEditable(), label: this.t('色彩罗盘'),
            onPick: (color: CompassColor): void => this.selectCompassColor(color) })
          Row({ space: 10 }) {
            this.Glyph(() => 0xeef9, 17, () => this.muted())
            Row() {
              this.SettingsSlider('color-brightness', '明度', () => this.compassColor.value * 100, 100,
                (value: number) => this.selectCompassColor({
                  hue: this.compassColor.hue, saturation: this.compassColor.saturation, value: value / 100
                }), { step: 100 / 255 })
            }.layoutWeight(1).enabled(this.colorCompassEditable())
            Text(Math.round(this.compassColor.value * 100) + '%').id('color-compass-brightness-value')
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted()).width(40).textAlign(TextAlign.End)
          }.width('100%')
          Row({ space: 14 }) {
            Rect().width(54).height(54).radius(16).fill(hexFromHsv(this.compassColor)).stroke(this.line()).strokeWidth(1)
              .id('color-compass-swatch').accessibilityText(hexFromHsv(this.compassColor))
            Column({ space: 4 }) {
              Text(this.t('HEX 色值')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted()).width('100%')
              StyledInputFrame({ theme: this.inputAppearance(), focused: this.compassHexFocused,
                controlEnabled: this.colorCompassEditable(), content: (): void => { this.CompassHexField(); } }).width('100%')
              if (this.compassHexInvalid) {
                Text(this.t('请输入 6 位十六进制色值')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
                  .fontColor(this.accent()).id('color-compass-invalid').width('100%')
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%').margin({ bottom: 2 })
        }.width('100%')
      }.height(LayoutPolicy.wrapContent).flexShrink(1).width('100%').scrollBar(BarState.Off).id('color-compass-scroll')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
        Button(this.t('取消'), { type: ButtonType.Normal }).id('color-compass-cancel').fontSize(12).height(38)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).onClick(() => this.closeColorCompass())
        Button(this.t('应用颜色'), { type: ButtonType.Normal }).id('color-compass-apply').fontSize(12).height(38)
          .borderRadius(this.round(11)).fontColor(this.dark ? '#302D43' : '#FFFFFF').backgroundColor(this.accent())
          .enabled(this.colorCompassEditable() && !this.compassHexComposing)
          .onClick(() => this.submitCompassHex(true))
      }.width('100%').flexShrink(0).margin({ top: 14 })
    }.height(LayoutPolicy.wrapContent).padding(24).width(this.studioDialogWidth(460))
      .constraintSize({ maxHeight: this.studioDialogHeight() }).backdropBlur(this.backdropRadius(this.glassPaint('dialog').blur))
      .linearGradient(this.glassPaint('dialog').gradient).borderRadius(this.glassCorner(28, 'dialog')).border(this.glassBorder())
      .overlay(this.Rim('', 28, 'color-compass-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('color-compass-panel', 28, area))
      .onClick((): void => {}).id('color-compass-panel')
  }
  @Builder
  private SettingsPage(page: string) {
    SettingsDestination({ active: this.appearancePaneActive(true, page),
      content: (): void => { this.Settings(page); },
      onShown: (): void => { this.settingsDestinationShown(page); },
      onBack: (): boolean => this.appearancePaneActive(true, page) ? this.onBackPress() : this.settingsOpen })
  }
  @Builder
  private SettingsNavigation() {
    Navigation(this.settingsRoutes) {}
      .hideNavBar(true).mode(NavigationMode.Stack).backgroundColor(Color.Transparent)
      .width('100%').height('100%').navDestination(this.SettingsPage)
  }
  private settingsTitle(page: string): string {
    if (page.startsWith('材质 /')) { return this.materialTitle(this.materialDraft.id); }
    return this.t(page === '插件管理' ? '插件与服务' : page === '字体设置' ? '字体' : page);
  }
  private ioPanelStyles(): Record<string, IoPanelStyle> {
    const styles: Record<string, IoPanelStyle> = {};
    const motion = this.appearancePaneActive(true, '网络与文件访问') && this.liquidMotionEnabled();
    for (const id of Object.keys(this.pluginMaterialTitles())) {
      if (!id.startsWith('io:')) { continue; }
      const paint = this.glassPaint('panel:' + id);
      styles[id.substring(3)] = { paint, blurRadius: this.backdropRadius(paint.blur), dark: this.dark, motion };
    }
    return styles;
  }
  @Builder
  private BuiltinPluginPanel(page: string) {
    Column() {
      BuiltinPluginTools({ foreground: this.foreground && this.appearancePaneActive(true, page),
        libraryScope: this.libraryScope, ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
        radius: this.round(11), fontFamily: this.fontFamily || 'HarmonyOS Sans', locale: this.locale,
        useSystemKeyboard: this.viewportWidth < 1050,
        onWritable: (value: boolean): void => this.setBuiltinWritable(value),
        onConfiguring: (busy: boolean): void => { this.builtinConfiguring = busy; } })
    }.width('100%').padding(19)
  }

  @Builder
  private PluginLibraryPanel(page: string) {
    Column({ space: 12 }) {
      PluginLibrary({ libraryScope: this.libraryScope, changesWatch: this.changesWatch,
        changeFieldsUseSystemKeyboard: this.viewportWidth < 1050, allowIo: this.pluginPageActive(),
        onOpenIo: (): boolean => this.openPluginIo(),
        foreground: this.foreground && this.appearancePaneActive(true, page), locale: this.locale, ink: this.ink(),
        muted: this.muted(), accent: this.accent(), line: this.line(), surface: this.surface(),
        radius: this.round(11), fontFamily: this.fontFamily || 'HarmonyOS Sans' })
      Divider().color(this.line())
      this.ThemeSettings(true, page)
    }.width('100%').padding(19)
  }

  @Builder
  private ProtectionPanel(page: string) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        this.Glyph(() => 0xf0343, 16, () => this.ink())
        Text(this.t('内容保护')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13)
          .fontWeight(600).fontColor(this.ink()).layoutWeight(1)
      }.width('100%')
      LibraryProtection({ foreground: this.foreground && this.appearancePaneActive(true, page),
        locale: this.locale, ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
        edgeWidth: this.styleEdgeWidth(), controlRadius: this.round(12), fontFamily: this.fontFamily || 'HarmonyOS Sans',
        appearanceForBackup: (): Promise<LibraryBackupAppearance | undefined> => this.appearanceForBackup() })
    }.width('100%').padding(19)
  }

  @Builder
  private PluginSettings(page: string) {
    if (this.codexWorkspace) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 16 }) {
          this.Glyph(() => 0xf04f6, 24, () => this.ink())
          Text(this.t('Codex 交互卡片')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(16)
            .fontColor(this.ink()).layoutWeight(1)
        }.width('100%')
      }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 56 })
        .padding({ left: 16, right: 16, top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
        .focusBox(this.appearanceFocusBox()).accessibilityText(this.t('Codex 交互卡片'))
        .id('plugin-codex-open').enabled(this.canOpenPluginCodex()).onClick(() => this.openPluginCodex())
    }
    SettingsGlassPanel({ paint: this.glassPaint('panel:plugin-tools'),
      blurRadius: this.backdropRadius(this.glassPaint('panel:plugin-tools').blur),
      corner: this.glassCorner(20, 'panel:plugin-tools'), dark: this.dark,
      motion: this.appearancePaneActive(true, page) && this.liquidMotionEnabled(),
      panelId: 'plugin-tools-surface', content: (): void => { this.BuiltinPluginPanel(page) } })
    SettingsGlassPanel({ paint: this.glassPaint('panel:plugin-library'),
      blurRadius: this.backdropRadius(this.glassPaint('panel:plugin-library').blur),
      corner: this.glassCorner(20, 'panel:plugin-library'), dark: this.dark,
      motion: this.appearancePaneActive(true, page) && this.liquidMotionEnabled(),
      panelId: 'plugin-library-surface', content: (): void => { this.PluginLibraryPanel(page) } })
    SettingsGlassPanel({ paint: this.glassPaint('panel:protection-backup'),
      blurRadius: this.backdropRadius(this.glassPaint('panel:protection-backup').blur),
      corner: this.glassCorner(20, 'panel:protection-backup'), dark: this.dark,
      motion: this.appearancePaneActive(true, page) && this.liquidMotionEnabled(),
      panelId: 'protection-backup', content: (): void => { this.ProtectionPanel(page) } })
  }
  @Builder
  Settings(page: string) {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xe092, 24, () => this.ink()) }
            .width(48).height(48).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText(this.t(page === '设置' ? '返回工作台' : '返回'))
            .id(this.appearanceControlId('settings-back', true, page)).enabled(!this.builtinConfiguring).onClick(() => this.backSettings())
          Text(this.settingsTitle(page)).id(this.appearanceControlId('settings-title', true, page))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(18).fontColor(this.ink()).fontWeight(600)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        }.width('100%').padding({ top: 12, bottom: 12 })
        if (page === '组件与卡片') {
          this.MaterialList()
        } else if (page === '设置' && this.settingsPaneVisible && this.settingsPage === page && this.codexFace) {
          if (this.assistantReceiptVisible()) {
            Row({ space: 8 }) {
              this.WorkspaceNoticeContent(true)
            }.width('100%').padding({ left: 12, right: 12, top: 4, bottom: 4 }).flexShrink(0)
              .backgroundColor(this.surface()).borderRadius(this.round(12)).id('codex-workspace-receipt')
          }
          Column() {
            this.CodexBody(this.codexWorkspace)
          }.width('100%').layoutWeight(1).id('codex-settings-panel')
        } else {
          Scroll(page === '设置' ? this.settingsRootScroller : this.tipSettingsRoute(page) ? this.tipScroller : undefined) {
            Column({ space: 20 }) {
              if (page === '设置') {
                this.Appearance(true)
                this.PluginSettingsLink(true)
                this.DailyPanel(true)
                if (!this.textureVideoView.audible) { this.MusicPanelSurface(true) }
              } else if (page === '插件管理') {
                this.PluginSettings(page)
              } else if (page === '网络与文件访问') {
                PluginLibrary({ ioMode: true, libraryScope: this.libraryScope, ioPanels: this.ioPanelStyles(),
                  foreground: this.foreground && this.appearancePaneActive(true, page), locale: this.locale, ink: this.ink(),
                  muted: this.muted(), accent: this.accent(), line: this.line(), surface: this.surface(),
                  radius: this.round(12), fontFamily: this.fontFamily || 'HarmonyOS Sans' })
              } else if (page.startsWith('材质 /')) {
                if (this.tipSettingsRoute(page)) {
                  SettingsGlassPanel({ paint: this.glassPaint(), blurRadius: this.backdropRadius(this.glassPaint().blur),
                    corner: this.glassCorner(20), dark: this.dark,
                    motion: this.appearancePaneActive(true, page) && this.liquidMotionEnabled(),
                    panelId: 'material-tips-settings', content: (): void => { this.TipSettings() } })
                }
                if (!this.themeOverridesMaterials()) { this.MaterialEditor(page) }
                else if (!this.tipSettingsRoute(page)) {
                  Text(this.t('当前主题接管材质。关闭「主题材质与背景」后可继续编辑，原设置和草稿已保留。'))
                    .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(22).fontColor(this.muted()).width('100%')
                }
              }
              else if (page === '字体设置') { this.FontSettings() }
              if (page !== '设置' && page !== '插件管理' && page !== '网络与文件访问' &&
                !this.tipSettingsRoute(page)) {
                this.AppearanceState(true, page)
              }
            }.padding({ bottom: 20 }).width('100%')
          }.layoutWeight(1).scrollBar(BarState.Off).width('100%').align(Alignment.TopStart)
            .id(this.appearanceControlId('settings-scroll', true, page)).onDidScroll(() => this.rememberSettingsScroll(page))
        }
        if (this.tipSettingsRoute(page)) { this.TipSettingsFooter(page) }
      }.width('100%').constraintSize({ maxWidth: 920 }).height('100%')
    }.width('100%').height('100%')
      .padding({ left: this.viewportWidth >= 600 ? 24 : 12, right: this.viewportWidth >= 600 ? 24 : 12 })
  }

  private studioDialogHeight(): number { return Math.max(160, Math.min(760, this.viewportHeight - 40)); }
  private studioDialogWidth(cap: number): number { return Math.min(cap, Math.max(1, this.viewportWidth - 40)); }
  private compactStudioDialog(): boolean { return this.studioDialogWidth(460) < 360; }
  private studioActionPadding(preferred: number = 16): Padding {
    const inset = this.compactStudioDialog() ? 10 : preferred;
    return { left: inset, right: inset };
  }
  private studioBarrierColor(): string { return alpha('#000000', this.canvasBackground === '纹理' ? .12 : .20); }
  private studioDialogsAnimate(): boolean { return this.pageAlive && this.foreground && !this.textureMotionReduced; }
  private dialogRefractionChanged(stage: StudioDialogStage): void {
    if (!this.pageAlive) { return; }
    const versions = this.dialogRefractionVersions.slice();
    versions[stage] = (versions[stage] ?? 0) + 1;
    this.dialogRefractionVersions = versions;
  }
  private draftRefractionTarget(): string {
    if (this.handoffRecoveryOpen) { return 'draft-handoff-panel'; }
    if (this.saveRecoveryOpen) { return 'editor-save-recovery-panel'; }
    if (this.draftHistoryOpen) { return 'draft-history-panel'; }
    return this.draftReview ? 'draft-review-panel' : 'draft-list-panel';
  }
  private dialogRefractionKey(stage: StudioDialogStage = StudioDialogStage.Primary): string {
    if (!this.pageAlive || !this.foreground || !this.ready || this.settingsTransitionBusy ||
      this.glassProgress < 1 || this.glassPaint('dialog').liquid <= .001) { return ''; }
    const texture = this.canvasBackground === '纹理' && !this.themeOverridesMaterials() ? this.textureCanvas : undefined;
    if (texture && !this.textureRefractionReady(texture)) { return ''; }
    return JSON.stringify([this.cardViewToken(), this.dark, this.accent(), this.locale, this.fontFamily, this.visualStyle,
      this.canvasBackground, this.canvasBackgroundColorValue(), this.canvasTint(), this.canvasBlur, this.canvasOpacity,
      this.canvasRefractionKey(), texture?.token ?? -1, this.viewportWidth, this.viewportHeight,
      this.dialogRefractionVersions.slice(0, stage).join(',')]);
  }
  private lyricsDialogBodyHeight(): number {
    // Reserve space for the shared heading, subtitle, actions and surface padding.
    return Math.max(32, this.studioDialogHeight() - 244);
  }
  private attachmentPreviewIsMedia(): boolean { return ['audio', 'video'].includes(this.attachmentPreviewKind); }
  private attachmentPreviewIsDocument(): boolean { return ['pdf', 'docx', 'xlsx'].includes(this.attachmentPreviewKind); }
  private attachmentPreviewWidth(): number {
    return this.studioDialogWidth(this.attachmentPreviewIsDocument() ? 820 : 460);
  }
  private attachmentPreviewContentWidth(): number {
    if (this.mediaFullscreen) { return Math.max(1, this.viewportWidth); }
    const edge = this.glassBorder().width;
    return Math.max(1, this.attachmentPreviewWidth() - 48 - (typeof edge === 'number' ? edge * 2 : 0));
  }
  private attachmentPreviewCanvasHeight(): number {
    const preferred = this.attachmentPreviewPreferredHeight();
    if (this.mediaFullscreen) { return Math.max(1, preferred); }
    const frame = this.attachmentPreviewFrameHeight < 0 ? preferred : Math.min(preferred, this.attachmentPreviewFrameHeight);
    return Math.max(1, frame - this.attachmentImageControlHeight());
  }
  private attachmentImageControlHeight(): number {
    if (this.attachmentPreviewIsMedia()) { return 0; }
    return this.attachmentPreviewKind === 'pdf' ? 40 + pdfPageControlsHeight : 40;
  }
  private attachmentPreviewPreferredHeight(): number {
    if (this.mediaFullscreen) { return this.viewportHeight; }
    const canvas = this.attachmentPreviewIsDocument() ? Math.max(160, this.studioDialogHeight() - 252) : 320;
    return canvas + this.attachmentImageControlHeight();
  }
  private resizeAttachmentPreview(height: number): void {
    const measured = Math.floor(height);
    if (Number.isFinite(measured) && measured >= 0 && measured !== this.attachmentPreviewFrameHeight) {
      this.attachmentPreviewFrameHeight = measured;
    }
  }
  private attachmentPreviewCloseLabel(): string {
    if (this.attachmentPreviewClosing) { return '正在关闭…'; }
    if (this.mediaView.phase === 'cleanup_failed' || this.fullscreenState.phase === 'restore_failed') { return '重试关闭'; }
    return '关闭';
  }
  private releaseStudioInput(): void {
    if (!this.foreground) { return; }
    // The editor lease has already stopped admitting events before this releases its IME session.
    try { inputMethod.getController().stopInputSession().catch((): void => {}); } catch (_) {}
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_) {}
  }
  private beginStudioExit(kind: string, finish: () => void): void {
    if (this.studioClosing) { return; }
    if (!this.studioDialogsAnimate()) { finish(); return; }
    this.studioExitFinish = finish;
    this.studioClosing = kind;
  }
  private finishStudioExit(kind: string): void {
    if (this.studioClosing !== kind) { return; }
    const finish = this.studioExitFinish;
    this.studioExitFinish = undefined;
    this.studioClosing = '';
    finish?.();
  }
  private inputAppearanceTarget(): InputAppearance {
    return { style: this.visualStyle, depth: this.styleDepth, dark: this.dark, radius: this.round(13),
      surface: this.surface(), accent: this.accent(), line: this.line() };
  }
  private inputAppearance(): InputAppearance {
    const t = this.glassProgress;
    if (t < 1 && this.glassFrom && this.glassTarget && this.liquidMotionEnabled()) {
      return blendInputAppearance(this.glassFrom.input, this.glassTarget.input, t);
    }
    return this.inputAppearanceTarget();
  }

  private selectFieldMenuChanged(id: string, visible: boolean): void {
    if (!visible) {
      if (this.selectFieldMenu === id) { this.selectFieldMenu = ''; }
      return;
    }
    if (id === 'appearance-language') {
      if (this.canPickLanguage()) { this.selectFieldMenu = id; }
    } else if (id === 'font-system') {
      if (this.canPickSystemFont()) { this.selectFieldMenu = id; }
    } else if (id === 'component-follow-source') {
      if (this.canPickMaterialSource(this.materialDraft.id)) { this.selectFieldMenu = id; }
    } else if (!this.studioClosing && this.topStudioDialog() === (id === 'draft-category' ? 'editor' : 'detail')) {
      this.selectFieldMenu = id;
    }
  }

  @Builder
  private CardCategoryField(category: () => string, id: string, enabled: () => boolean, select: (index: number) => void) {
    StyledSelectField({ theme: this.inputAppearance(), label: this.t('放在哪里'), value: this.categoryOptionLabel(category()),
      options: this.categoryOptions(), selectedKey: category(), fieldId: id,
      fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(),
      controlEnabled: enabled(), onChoose: select, menuOpen: this.selectFieldMenu === id,
      onMenuChanged: (visible: boolean): void => this.selectFieldMenuChanged(id, visible) })
  }

  @Builder
  private CardStageField(card: CardView, stage: () => string, enabled: () => boolean, select: (index: number) => void,
    tabOrder: () => FocusMovement = (): FocusMovement => ({})) {
    StyledSelectField({ theme: this.inputAppearance(), label: this.t('项目阶段'), value: this.t(stage()),
      options: this.stageOptions(card.category), selectedKey: stage(), fieldId: 'detail-stage',
      fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(),
      controlEnabled: enabled(), tabOrder: tabOrder(), onChoose: select, menuOpen: this.selectFieldMenu === 'detail-stage',
      onMenuChanged: (visible: boolean): void => this.selectFieldMenuChanged('detail-stage', visible) })
  }
  private editorFieldFocused(owner: string, name: string): boolean {
    return !!owner && this.editorFieldFocus?.owner === owner && this.editorFieldFocus?.name === name;
  }
  private editorTextEnabled(field: string): boolean {
    return !this.attachmentWorking && (!this.pasteWorking || this.focusedPasteField === field) &&
      !this.draftRetiring && !this.draftRetirementUnknown;
  }

  @Styles
  studioSurface() {
    .backdropBlur(this.backdropRadius(this.glassPaint('dialog').blur)).linearGradient(this.glassPaint('dialog').gradient)
    .borderRadius(this.glassCorner(28, 'dialog'))
    .border(this.glassBorder())
  }

  @Builder
  private WorkspaceKeyboardToggle(buttonId: string, available: () => boolean) {
    if (buttonId && this.viewportWidth >= 1050) {
      Button({ type: ButtonType.Normal }) {
        this.Glyph(() => this.workspaceSoftKeyboard ? 0xe359 : 0xe351, 19,
          () => this.workspaceSoftKeyboard ? this.accent() : this.muted())
      }.id(buttonId).width(36).height(38).padding(0).focusOnTouch(true)
        .backgroundColor(Color.Transparent).focusBox(this.appearanceFocusBox())
        .accessibilityText(this.t(this.workspaceSoftKeyboard ? '停用软键盘' : '启用软键盘'))
        .bindTips(this.t(this.workspaceSoftKeyboard ? '停用软键盘' : '启用软键盘'))
        .enabled(available()).onClick(() => this.toggleWorkspaceSoftKeyboard(buttonId, available()))
    }
  }

  @Builder
  StudioHeader(icon: number, title: string, titleId: string, closeId: string, closeText: () => string,
    canClose: () => boolean, close: () => void, keyboardId: string = '') {
    Row({ space: this.compactStudioDialog() ? 6 : 12 }) {
      Row() { this.Glyph(() => icon, 21, () => this.accent()) }.width(38).height(38).justifyContent(FlexAlign.Center)
        .backgroundColor(alpha(this.accent(), .15)).borderRadius(this.round(13))
      Column({ space: 5 }) {
        Text(this.t('MORROW / A LITTLE POSSIBILITY')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(8)
          .letterSpacing(this.compactStudioDialog() ? 0.5 : 1).fontColor(this.muted())
        if (titleId === 'detail-title') {
          // Keep the complete title reachable even in a narrow read-only dialog.
          Scroll() {
            Text(title).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(20).fontWeight(600).fontColor(this.ink())
              .lineBreakStrategy(LineBreakStrategy.BALANCED).width('100%').id(titleId)
              .copyOption(this.canSelectDetailText() ? CopyOptions.LocalDevice : CopyOptions.None)
              .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE).focusOnTouch(true)
              .focusBox({ strokeWidth: LengthMetrics.vp(0) })
              .caretColor(this.accent()).selectedBackgroundColor(alpha(this.accent(), .22))
              .onWillCopy((selected: string): boolean =>
                this.canSelectDetailText() && selected.length > 0 && !writeLocalPlainText(selected))
          }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ maxHeight: Math.max(48, this.studioDialogHeight() * .24) })
            .scrollBar(BarState.Auto).align(Alignment.TopStart).id('detail-title-scroll')
        } else {
          Text(title).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(20).fontWeight(600).fontColor(this.ink())
            .lineBreakStrategy(LineBreakStrategy.BALANCED).maxLines(3).width('100%').textOverflow({ overflow: TextOverflow.Ellipsis }).id(titleId)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      this.WorkspaceKeyboardToggle(keyboardId, () => this.foreground && !this.studioClosing && canClose())
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf647, 18, () => this.muted()) }
        .width(48).height(48).padding(0).backgroundColor(Color.Transparent).accessibilityText(this.t(closeText()))
        .id(closeId).enabled(canClose()).onClick(close)
    }.width('100%')
  }

  @Builder
  StudioSubtitle(text: string) {
    Text(this.t(text)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).lineHeight(18.7).fontColor(this.muted())
      .width('100%').margin({ top: 12, bottom: 22 })
  }

  @Builder
  private AttachmentWindowFailure(fullscreen: boolean) {
    if (this.fullscreenState.error) {
      Text(this.t(this.fullscreenState.error)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
        .fontColor(fullscreen ? Color.White : this.muted()).width(fullscreen ? undefined : '100%')
        .id('attachment-fullscreen-failure')
    }
  }
  @Builder
  AttachmentPreviewPanel() {
    Flex({ direction: FlexDirection.Column, alignItems: ItemAlign.Stretch }) {
      if (!this.mediaFullscreen) {
        Column() {
          this.StudioHeader(0xeea9, this.attachmentPreview?.name || this.attachmentPreviewTitle || this.t('本地附件预览'),
            'attachment-preview-title', 'attachment-preview-header-close', () => '关闭', () => !this.attachmentPreviewExiting(),
            () => this.requestAttachmentPreviewClose())
          this.StudioSubtitle('本地附件预览')
        }.width('100%').flexShrink(0)
      }
      // Keep the existing media component and surface while the window changes
      // size so fullscreen does not interrupt playback or reset the position.
      Stack() {
        if (this.attachmentPreviewIsMedia()) {
          AttachmentMediaPreview({ view: this.mediaView, loading: this.attachmentPreviewLoading, failure: this.t(this.attachmentPreviewFailure),
            contentWidth: this.attachmentPreviewContentWidth(), contentHeight: this.attachmentPreviewCanvasHeight(),
            ink: this.ink(), muted: this.muted(), accent: this.accent(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale,
            fullscreen: this.mediaFullscreen,
            onToggle: (token: string): void => { this.toggleAttachmentMedia(token); },
            onSeek: (value: number, token: string): void => {
              if (!this.attachmentPreviewExiting() && token === this.mediaView.token) { this.mediaPlayback.seek(value, token); }
            },
            onSurface: (token: string, id: string): void => this.mediaPlayback.setSurface(token, id),
            onSurfaceGone: (token: string, id: string): void => this.mediaPlayback.clearSurface(token, id),
            onBackground: (token: string): void => { if (token) { this.mediaPlayback.pauseForBackground(token); } },
            onFullscreen: (token: string): void => { this.switchMediaFullscreen(token); } })
        } else if (this.attachmentPreviewKind === 'pdf') {
          AttachmentPdfPreview({ preview: this.attachmentPreview, loading: this.attachmentPreviewLoading, failure: this.t(this.attachmentPreviewFailure),
            foreground: this.foreground && !this.attachmentPreviewExiting(), motionEnabled: !this.textureMotionReduced,
            contentWidth: this.attachmentPreviewContentWidth(), contentHeight: this.attachmentPreviewCanvasHeight(),
            ink: this.ink(), muted: this.muted(), accent: this.accent(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale })
        } else if (this.attachmentPreviewKind === 'docx') {
          AttachmentDocxPreview({ preview: this.attachmentPreview, loading: this.attachmentPreviewLoading,
            failure: this.t(this.attachmentPreviewFailure), foreground: this.foreground && !this.attachmentPreviewExiting(),
            contentWidth: this.attachmentPreviewContentWidth(), contentHeight: this.attachmentPreviewCanvasHeight(),
            ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
            family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale })
        } else if (this.attachmentPreviewKind === 'xlsx') {
          AttachmentXlsxPreview({ preview: this.attachmentPreview, loading: this.attachmentPreviewLoading,
            failure: this.t(this.attachmentPreviewFailure), foreground: this.foreground && !this.attachmentPreviewExiting(),
            contentWidth: this.attachmentPreviewContentWidth(), contentHeight: this.attachmentPreviewCanvasHeight(),
            ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
            family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale })
        } else {
          AttachmentImagePreview({ preview: this.attachmentPreview, loading: this.attachmentPreviewLoading, failure: this.t(this.attachmentPreviewFailure),
            foreground: this.foreground && !this.attachmentPreviewExiting(), motionEnabled: !this.textureMotionReduced,
            contentWidth: this.attachmentPreviewContentWidth(), contentHeight: this.attachmentPreviewCanvasHeight(),
            ink: this.ink(), muted: this.muted(), accent: this.accent(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale })
        }
        if (this.mediaFullscreen && (this.fullscreenState.error || this.attachmentPreviewFailure ||
          this.mediaView.phase === 'failed' || this.mediaView.phase === 'cleanup_failed')) {
          Column({ space: 8 }) {
            this.AttachmentWindowFailure(true)
            Button(this.t('退出全屏'), { type: ButtonType.Normal }).fontSize(12).fontColor(Color.White)
              .backgroundColor('#66000000').height(40).id('attachment-fullscreen-retry')
              .enabled(!this.fullscreenState.busy && !this.attachmentPreviewClosing)
              .onClick((): void => { this.exitMediaFullscreen(); })
          }.width('100%').padding(18).alignItems(HorizontalAlign.End).position({ x: 0, y: 0 })
            .hitTestBehavior(HitTestMode.Transparent)
        }
      }.width(this.attachmentPreviewContentWidth()).height(this.attachmentPreviewPreferredHeight()).flexShrink(1).clip(true)
        .id('attachment-preview-content').onAreaChange((_, area: Area) => {
          if (!this.mediaFullscreen) { this.resizeAttachmentPreview(Number(area.height)); }
        })
      if (!this.mediaFullscreen) {
        Column() {
          this.AttachmentWindowFailure(false)
          Divider().color(this.line()).margin({ top: 20, bottom: 16 })
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, space: { main: LengthMetrics.vp(8) } }) {
            if (this.attachmentPreviewIsDocument() || this.mediaView.phase === 'failed' && this.attachmentPreviewFallback) {
              Button(this.t('使用默认应用打开'), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
                .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).height(40)
                .id('attachment-preview-system-open').enabled(this.canOpenPreviewExternally())
                .onClick(() => this.requestAttachmentFallback())
            }
            Button(this.t(this.attachmentPreviewCloseLabel()), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
              .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).height(40)
              .enabled(!this.attachmentPreviewExiting()).onClick(() => this.requestAttachmentPreviewClose()).id('attachment-preview-close')
          }.width('100%')
        }.width('100%').flexShrink(0)
      }
    }.height(this.mediaFullscreen ? '100%' : LayoutPolicy.wrapContent).padding(this.mediaFullscreen ? 0 : 24)
      .width(this.mediaFullscreen ? this.viewportWidth : this.attachmentPreviewWidth())
      .constraintSize({ maxHeight: this.mediaFullscreen ? this.viewportHeight : this.studioDialogHeight() })
      .backdropBlur(this.mediaFullscreen ? 0 : this.backdropRadius(this.glassPaint('dialog').blur))
      .linearGradient(this.mediaFullscreen ? { colors: [[Color.Black, 0], [Color.Black, 1]] } : this.glassPaint('dialog').gradient)
      .borderRadius(this.mediaFullscreen ? 0 : this.glassCorner(28, 'dialog'))
      .border(this.mediaFullscreen ? { width: 0, color: Color.Transparent } : this.glassBorder())
      .overlay(this.Rim('', 28, 'attachment-preview-panel', !this.mediaFullscreen))
      .onAreaChange((_, area: Area) => this.rememberSurface('attachment-preview-panel', 28, area))
      .onClick((): void => {}).id('attachment-preview-panel')
  }

  private attachmentOperation(asset: AssetView, action: string): string {
    if (action !== 'primary') { return action; }
    return attachmentPreviewable(asset) ? 'preview' : attachmentOpenBlocked(asset.name) ? 'save' : 'default';
  }
  private canUseAttachmentActions(asset: AssetView, card?: CardView, review?: DraftRecord, action: string = 'primary',
    owner: string = ''): boolean {
    if (!this.pageAlive || !this.ready || !this.foreground || this.busy || this.attachmentWorking || this.studioClosing ||
      this.attachmentPreviewOpen || this.attachmentPreviewClosing || (card && review)) { return false; }
    const operation = this.attachmentOperation(asset, action);
    const route = this.topStudioDialog();
    if (card) {
      if (route !== 'detail' || this.detailId !== card.id || (operation === 'save' && this.pending)) { return false; }
    } else if (review) {
      if (route !== 'drafts' || !this.draftActionsAvailable()) { return false; }
    } else {
      if (route !== 'editor' || !this.ownsEditorView(owner) || !this.editorDraft || this.editorDraft.disposed ||
        this.editorBoundary || !this.editorAssets.some((row: AssetView): boolean => this.sameAttachment(asset, row))) { return false; }
      if (operation !== 'preview' && !this.canImportAttachment()) { return false; }
      if (operation === 'remove') {
        // Removing an unconfirmed selection must still be possible without a readable pin.
        return this.editorDraft.current.assets.some((selection: AssetSelection): boolean => selection.asset_id === asset.id);
      }
    }
    if (!this.attachmentFiles) { return false; }
    if (operation === 'default' || operation === 'system') {
      if (!this.fileOpen || attachmentOpenBlocked(asset.name) ||
        !(operation === 'default' ? this.fileOpenState.can_open_default : this.fileOpenState.can_open_preview)) { return false; }
    } else if (operation === 'insert') {
      if (card || review || this.fieldValidationWorking || this.draftRestoreInput ||
        (asset.kind !== 'image' && asset.kind !== 'gif')) { return false; }
    } else if (operation !== 'save' && !(operation === 'preview' && attachmentPreviewable(asset))) {
      return false;
    }
    // Validate the same source as the native read without serializing the card for each button.
    try { this.attachmentReadCommand(asset, card, review); return true; }
    catch (_) { return false; }
  }
  private async insertDraftImage(asset: AssetView, owner: string): Promise<void> {
    const draft = this.editorDraft;
    if (!draft || !this.canUseAttachmentActions(asset, undefined, undefined, 'insert', owner)) { return; }
    const epoch = this.editorInputEpoch, values = draft.current;
    const current = (): boolean => this.pageAlive && this.foreground && this.ownsEditorView(owner) &&
      this.editorDraft === draft && !draft.disposed && this.editorInputEpoch === epoch &&
      this.canImportAttachment() && this.topStudioDialog() === 'editor' &&
      sameValues(values, draft.current) && sameValues(values, this.editorValues);
    if (!current()) { return; }
    this.fieldValidationWorking = true;
    try {
      const link = draftImageLink(asset.id, this.editorAssets, this.t('图片'));
      const next = await insertPasteChecked(values.description, link, 'description', this.fieldPolicy, current);
      if (!current()) { return; }
      this.attachmentReadCommand(asset);
      this.message = '';
      this.adoptExternalInput('description', next); this.draftSelectionPending.add('description');
      this.setBodyPreview(true); this.updateMarkdown();
      if (this.bodyInputVisible()) { this.restoreSelection('description'); }
      await draft.flush();
    } catch (error) {
      if (this.editorDraft === draft && this.ownsEditorView(owner)) {
        this.message = (error as Error).message === 'DraftImageIdentity' ?
          '图片附件尚未得到准确保存回执，正文未插入。' : (error as Error).message;
      }
    } finally { this.fieldValidationWorking = false; }
  }
  private async activateAttachment(asset: AssetView, card?: CardView, review?: DraftRecord, action: string = 'primary',
    owner: string = ''): Promise<void> {
    if (!card && !review && !this.ownsEditorView(owner)) { return; }
    const operation = this.attachmentOperation(asset, action);
    if (operation === 'save') { await this.saveAttachmentCopy(asset, card, review, owner); }
    else if (operation === 'preview') { await this.previewAttachment(asset, card, review, true); }
    else if (operation === 'default' || operation === 'system') {
      await this.openSystemAttachment(asset, operation === 'default', card, review);
    } else if (operation === 'remove' && !card && !review) { this.removeEditorAsset(asset, owner); }
  }

  private attachmentTileActionId(asset: AssetView, card?: CardView, review?: DraftRecord): string {
    const prefix = review ? 'draft-review-asset-' : card ? 'attachment-' : 'draft-asset-';
    return prefix + (attachmentPreviewable(asset) ? 'preview:' : 'open:') + asset.id;
  }

  private attachmentName(asset: AssetView): string {
    return !asset.sha256 && asset.name === '附件信息待核对' ? this.t(asset.name) : asset.name;
  }
  private attachmentCaption(asset: AssetView): string {
    if (!asset.sha256) { return this.t('附件信息待核对'); }
    const operation = this.attachmentOperation(asset, 'primary');
    const label = operation === 'preview' ? '点击预览' : operation === 'save' ? '另存附件' : '使用默认应用打开';
    return attachmentDetails(asset) + ' · ' + this.t(label);
  }
  private attachmentSystemPreview(asset: AssetView): boolean {
    return (!attachmentPreviewable(asset) || ['pdf', 'docx', 'xlsx'].includes(attachmentPreviewKind(asset))) &&
      !attachmentOpenBlocked(asset.name);
  }
  private stackAttachmentActions(asset: AssetView, card?: CardView, review?: DraftRecord): boolean {
    const cap = card ? (this.detailPluginCard === card.id ? 668 : 460) : 820;
    const content = this.studioDialogWidth(cap) - 48 - 2;
    const count = 1 + (this.attachmentSystemPreview(asset) ? 1 : 0) +
      (!card && !review ? (asset.kind === 'image' || asset.kind === 'gif' ? 2 : 1) : 0);
    const context = this.getUIContext();
    // Reserve space for the icon, label insets and 44 vp action targets before laying out text.
    const textWidth = content - (10 + 24 + 12 + 6) - count * (44 + 2) - 4;
    return textWidth < Math.max(156, context.px2vp(context.fp2px(156)));
  }

  @Builder
  private AttachmentPrimary(asset: AssetView, card?: CardView, review?: DraftRecord, owner: string = '') {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        this.Glyph(() => attachmentIcon(asset), 24, () => this.accent())
        Column({ space: 4 }) {
          Text(this.attachmentName(asset)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.ink())
            .wordBreak(WordBreak.BREAK_WORD).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          if (asset.sha256 || asset.name !== '附件信息待核对') {
            Text(this.attachmentCaption(asset)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
              .fontSize(10).fontColor(this.muted()).wordBreak(WordBreak.BREAK_WORD).width('100%')
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%')
    }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 10, right: 6, top: 8, bottom: 8 })
      .backgroundColor(Color.Transparent).borderRadius(this.round(12))
      .id(this.attachmentTileActionId(asset, card, review))
      .accessibilityText(this.attachmentName(asset) + (asset.sha256 ? ' · ' + this.attachmentCaption(asset) : ''))
      .enabled(this.canUseAttachmentActions(asset, card, review, 'primary', owner))
      .onClick(() => { this.activateAttachment(asset, card, review, 'primary', owner); })
  }

  @Builder
  private AttachmentControls(asset: AssetView, card?: CardView, review?: DraftRecord, owner: string = '') {
    if (!card && !review && (asset.kind === 'image' || asset.kind === 'gif')) {
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf120, 18, () => this.accent()) }
        .backgroundColor(Color.Transparent).padding(0).width(44).height(44).borderRadius(this.round(10))
        .id('draft-asset-insert:' + asset.id).accessibilityText(this.t('插入正文') + ' · ' + this.attachmentName(asset))
        .bindTips(this.t('插入正文')).enabled(this.canUseAttachmentActions(asset, card, review, 'insert', owner))
        .onClick(() => { this.insertDraftImage(asset, owner); })
    }
    if (this.attachmentSystemPreview(asset)) {
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf4a1, 18, () => this.accent()) }
        .backgroundColor(Color.Transparent).padding(0).width(44).height(44).borderRadius(this.round(10))
        .id('attachment-system-preview:' + asset.id).accessibilityText(this.t('系统预览') + ' · ' + this.attachmentName(asset))
        .bindTips(this.t('系统预览'))
        .enabled(this.canUseAttachmentActions(asset, card, review, 'system', owner))
        .onClick(() => { this.activateAttachment(asset, card, review, 'system', owner); })
    }
    Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xeff2, 18, () => this.accent()) }
      .backgroundColor(Color.Transparent).padding(0).width(44).height(44).borderRadius(this.round(10))
      .id((review ? 'draft-review-asset-export:' : card ? 'attachment-export:' : 'draft-asset-export:') + asset.id)
      .accessibilityText(this.t('另存附件') + ' · ' + this.attachmentName(asset))
      .bindTips(this.t('另存附件'))
      .enabled(this.canUseAttachmentActions(asset, card, review, 'save', owner))
      .onClick(() => { this.activateAttachment(asset, card, review, 'save', owner); })
    if (!card && !review) {
      Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xe16a, 18, () => this.muted()) }
        .backgroundColor(Color.Transparent).padding(0).width(44).height(44).borderRadius(this.round(10))
        .id('draft-asset-remove:' + asset.id).accessibilityText(this.t('移除附件') + ' · ' + this.attachmentName(asset))
        .bindTips(this.t('移除附件'))
        .enabled(this.canUseAttachmentActions(asset, card, review, 'remove', owner))
        .onClick(() => { this.activateAttachment(asset, card, review, 'remove', owner); })
    }
  }

  @Builder
  AttachmentTile(asset: AssetView, card?: CardView, review?: DraftRecord, owner: string = '') {
    Column() {
      if (this.stackAttachmentActions(asset, card, review)) {
        this.AttachmentPrimary(asset, card, review, owner)
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, space: { main: LengthMetrics.vp(2) } }) {
          this.AttachmentControls(asset, card, review, owner)
        }.width('100%').padding({ right: 4 })
      } else {
        Row({ space: 2 }) {
          Column() { this.AttachmentPrimary(asset, card, review, owner) }.layoutWeight(1)
          this.AttachmentControls(asset, card, review, owner)
        }.width('100%').padding({ right: 4 })
      }
    }.width('100%').backgroundColor(alpha(this.surface(), .16)).borderRadius(this.round(12))
      .border({ width: 1, color: this.line(), radius: this.round(12) })
      .id((review ? 'draft-review-asset:' : card ? 'saved-asset:' : 'draft-asset:') + asset.id)
  }
  @Builder
  SavedAttachments(card: CardView) {
    if (card.assets.length > 0) {
      Column({ space: 8 }) {
        Text(this.t('附件 · {count}').replace('{count}', card.assets.length.toString()))
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent()).width('100%')
        ForEach(card.assets, (asset: AssetView) => { this.AttachmentTile(asset, card) },
          (asset: AssetView): string => JSON.stringify([card.id, card.revision, asset.id]))
      }.width('100%')
    }
  }
  @Styles
  studioAction() {
    .height(40).constraintSize({ minWidth: 48 }).padding(this.studioActionPadding())
  }
  @Builder
  private DetailCopy(card: CardView, library: string, epoch: number) {
    Button(this.t('复制'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
      .studioAction().borderRadius(this.round(10)).onClick(() => this.copyCard(card, library, epoch)).id('detail-copy')
      .nextFocus(this.pending && !this.busy ? { backward: 'detail-task-retry', forward: 'detail-done' } : {})
  }
  private canSelectDetailText(): boolean {
    return this.foreground && this.topStudioDialog() === 'detail' && !this.studioClosing;
  }
  @Builder
  private DetailExperimentField(label: string, value: string, emptyText: string, fieldId: string) {
    Column() {
      Text(this.t(label)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(14).lineHeight(20).fontColor(this.accent()).width('100%').id(fieldId + '-label')
      Text(value || this.t(emptyText)).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(14).lineHeight(20).fontColor(this.ink()).width('100%').id(fieldId)
        .copyOption(this.canSelectDetailText() ? CopyOptions.LocalDevice : CopyOptions.None)
        .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE).focusOnTouch(true)
        .focusBox({ strokeWidth: LengthMetrics.vp(0) })
        .caretColor(this.accent()).selectedBackgroundColor(alpha(this.accent(), .22))
        .onWillCopy((selected: string): boolean =>
          this.canSelectDetailText() && selected.length > 0 && !writeLocalPlainText(selected))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  Detail(c: CardView) {
    Flex({ direction: FlexDirection.Column, alignItems: ItemAlign.Stretch }) {
      Column() {
        this.StudioHeader(cardGlyph(c.icon), c.title || this.t('还没起名字的想法'), 'detail-title',
          'detail-close', () => '关闭详情', () => !this.busy, () => this.closeDetail(),
          !c.deleted && this.hasVersionedTasks(c) && this.detailPluginCard !== c.id ? 'detail-soft-keyboard' : '')
        if (!this.compactDetailReceipt()) {
          this.StudioSubtitle(this.detailPluginCard === c.id ? '插件任务' : '留住细节，让下一步更清楚。')
        }
      }.width('100%').flexShrink(0)
      Scroll(this.detailScroller) {
        Column({ space: 18 }) {
          if (this.detailPluginCard === c.id) {
            PluginCardTasks({ cardId: c.id, cardRevision: c.revision, cardTitle: c.title, assets: c.assets,
              locale: this.locale, active: this.foreground && this.canChangeCard(c),
              palette: { ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
                radius: this.round(11), fontFamily: this.fontFamily || 'HarmonyOS Sans' },
              onCommitted: (cardId: string): Promise<void> => this.refreshPluginCard(cardId) })
          } else {
            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween,
              space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(4) } }) {
              Text(this.t(c.category)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent())
              if (cardCreationMillis(c.created_at_unix_ms) !== undefined) {
                CardCreationTime({ created: cardCreationMillis(c.created_at_unix_ms)!, full: true,
                  active: this.foreground, locale: this.locale, labelId: 'detail-created-at',
                  family: this.fontFamily || 'HarmonyOS Sans', muted: this.muted() })
              }
            }.width('100%')
            this.PreviewCleanupNotice()
            this.FileOpenNotice()
            if (this.markdownLoading) { Text(this.t('正在生成预览…')).fontSize(12).fontColor(this.muted()) }
            if (this.markdownError) {
              Text(this.t('预览暂不可用') + ' · ' + this.t(this.markdownError)).fontSize(12).fontColor(this.muted())
              Button(this.t('重新生成预览'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).onClick(() => this.markdown.retry())
              this.MarkdownSource(c.description, this.canSelectDetailText(), 'detail-markdown-source')
            }
            MarkdownPreview({ document: this.markdownDoc, codeRadius: this.round(12), ink: this.ink(), muted: this.muted(), accent: this.accent(),
              line: this.line(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale,
              selectionEnabled: this.canSelectDetailText(),
              attachments: this.markdownAssets, images: this.markdownImages,
              openImage: (id: string): void => this.openInlineImage(id),
              retryImage: (id: string): void => this.inlineImages.retry(id),
              imageError: (id: string, path: string): void => this.inlineImages.decodeFailed(id, path),
              openLink: (href: string): void => { this.openMarkdownLink(href); } })
            this.SavedAttachments(c)
            if (c.category === '实验') {
              Column({ space: 12 }) {
                this.DetailExperimentField('假设', c.hypothesis, '还没有写下假设', 'detail-hypothesis')
                this.DetailExperimentField('观察与结论', c.conclusion, '等待一次新的发现', 'detail-conclusion')
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
            if (!c.deleted) {
              this.CardCategoryField((): string => c.category, 'detail-category', (): boolean => this.canChangeCard(c),
                (index: number): void => {
                  const value = this.cardCategories()[index];
                  if (value && value !== c.category) { this.cardAction(c, 'category', value); }
              })
              if (!this.hasVersionedTasks(c)) {
                this.CardStageField(c, (): string => c.stage, (): boolean => this.canChangeCard(c),
                  (index: number): void => this.chooseCardStage(c, index))
              }
            }
            if (c.tasks.length > 0 || (this.hasVersionedTasks(c) && !c.deleted)) {
              ForEach([this.editorInputEpoch], (epoch: number) => {
                this.DetailTaskPanel(c, epoch)
              }, (epoch: number): string => c.id + ':' + c.revision + ':' + epoch.toString())
            }
            if (c.deleted) {
              Text(this.t(this.undoOpen(c) ? '这张卡片已移入回收站，删除后 8 秒内可以撤销。' :
                '已超过共享核心的 8 秒撤销删除期限，卡片保持删除状态。')).fontSize(12).fontColor(this.muted()).width('100%')
                .id('detail-delete-status')
            }
            if (!c.deleted) { this.DetailUtilityActions(c) }
          }
        }.alignItems(HorizontalAlign.Start).width('100%')
      }.height(LayoutPolicy.wrapContent).flexShrink(1).width('100%').scrollBar(BarState.Off)
        .align(Alignment.TopStart).id('detail-scroll')
        .onDidScroll(() => { this.detailOffset = this.detailScroller.currentOffset().yOffset; this.savedTasksScrolled(''); })
        .onDragEnter((event: DragEvent, extra?: string): void => this.hoverSavedTasks('', event, extra))
        .onDragMove((event: DragEvent, extra?: string): void => this.hoverSavedTasks('', event, extra))
        .onDragLeave((): void => this.leaveSavedTaskViewport(''))
        .onDrop((event: DragEvent, extra?: string): void => this.dropSavedTasks('', event, extra))
        .onDisAppear((): void => { if (this.savedTaskDrag?.owner === '') { this.finishSavedTaskDrag(); } })
        .onAppear(() => {
          const offset = this.detailOffset;
          setTimeout(() => { if (this.pageAlive && this.detailId === c.id) { this.detailScroller.scrollTo({ xOffset: 0, yOffset: offset }); } }, 16);
        })
      this.DetailFooter(c)
    }.height(LayoutPolicy.wrapContent).padding(24).width(this.studioDialogWidth(this.detailPluginCard === c.id ? 668 : 460))
      .constraintSize({ maxHeight: this.studioDialogHeight() })
      .studioSurface().overlay(this.Rim('', 28, 'card-detail'))
      .onAreaChange((_, area: Area) => this.rememberSurface('card-detail', 28, area)).id('card-detail')
  }

  @Builder
  private DetailUtilityActions(c: CardView) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
      this.DetailCopy(c, this.libraryScope, this.editorInputEpoch)
      Button(this.t('插件任务'), { type: ButtonType.Normal })
        .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
        .id('detail-plugin-tasks').enabled(this.canChangeCard(c)).onClick(() => this.toggleDetailPlugin(c))
      Button(this.t(c.favorite ? '取消收藏' : '收藏'), { type: ButtonType.Normal })
        .id('detail-favorite').accessibilityText(this.cardFavoriteLabel(c)).accessibilitySelected(c.favorite)
        .bindTips(this.cardFavoriteLabel(c))
        .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
        .enabled(this.canChangeCard(c)).onClick(() => this.favoriteCard(c))
    }.width('100%').id('detail-utility-actions')
  }

  private detailReceiptText(): string {
    // The rename dialog has its own status and Check button.
    if (this.detailTaskRename || this.busy) { return ''; }
    const message = this.t(this.message);
    if (!this.pending || this.message.startsWith('保存未确认：')) { return message; }
    const warning = this.t('操作结果尚未确认。请核对原记录，不要重复操作。');
    if (!message || message === warning || this.message === '回复未确认。请用原请求核对，不会创建新的操作。') { return warning; }
    // Copy and other read-only actions can replace the shared message.
    return warning + ' ' + message;
  }
  private compactDetailReceipt(): boolean {
    return (this.workspaceKeyboardVisible || this.studioDialogHeight() < 480) && !!this.detailReceiptText();
  }
  private canRetryDetail(c: CardView, original: string): boolean {
    if (!this.pageAlive || !this.ready || !this.canSelectDetailText() || this.attachmentPreviewClosing ||
      this.selectFieldMenu || this.workbenchMenuOpen() || this.busy || !original || this.pending !== original ||
      this.detailId !== c.id || this.selected !== c.id) { return false; }
    try { return (JSON.parse(original) as Command).id === c.id; } catch (_) { return false; }
  }
  @Builder
  private DetailReceipt(c: CardView) {
    Row({ space: 8 }) {
      Scroll() {
        Text(this.detailReceiptText()).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(12).lineHeight(20).fontColor(this.ink()).width('100%').wordBreak(WordBreak.BREAK_WORD).id('detail-message')
      }.height(LayoutPolicy.wrapContent).layoutWeight(1).constraintSize({ maxHeight: this.compactDetailReceipt() ? 40 : 80 })
        .align(Alignment.TopStart).scrollBar(BarState.Auto).id('detail-message-scroll')
      if (this.pending) { this.DetailRetry(c, this.pending) }
    }.width('100%').margin({ bottom: this.compactDetailReceipt() ? 4 : 8 }).id('detail-receipt')
  }
  @Builder
  private DetailRetry(c: CardView, original: string) {
    Button(this.t('核对'), { type: ButtonType.Normal }).id('detail-task-retry')
      .fontSize(12).fontColor(this.accent()).backgroundColor(alpha(this.accent(), .12)).studioAction().borderRadius(this.round(12))
      .accessibilityDescription(this.detailReceiptText())
      .nextFocus({ backward: this.lastSavedTaskControl(c, '', this.editorInputEpoch) || 'detail-close', forward: 'detail-copy' })
      .enabled(this.canRetryDetail(c, original))
      .onClick((): void => { if (this.canRetryDetail(c, original)) { this.retry(); } })
  }
  @Builder
  private DetailFooter(c: CardView) {
    Column() {
      Divider().color(this.line()).margin({ top: this.compactDetailReceipt() ? 4 : 20, bottom: this.compactDetailReceipt() ? 4 : 16 })
      if (this.detailReceiptText()) { this.DetailReceipt(c) }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        if (this.detailPluginCard === c.id) {
          this.DetailCopy(c, this.libraryScope, this.editorInputEpoch)
          Button(this.t('返回详情'), { type: ButtonType.Normal })
            .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
            .id('detail-plugin-tasks-back').enabled(this.canChangeCard(c)).onClick(() => this.toggleDetailPlugin(c))
        } else if (c.deleted) {
          this.DetailCopy(c, this.libraryScope, this.editorInputEpoch)
          if (this.undoOpen(c)) {
            Button(this.t('撤销删除（8秒内）'), { type: ButtonType.Normal }).id('detail-undo-delete')
              .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
              .enabled(this.builtinWritable && !this.busy && !this.pending).onClick(() => this.restoreDeleted(c))
          }
        } else if (!this.pending || !this.compactDetailReceipt()) {
          Button(this.locale.startsWith('zh') ? '问 Codex' : 'Ask Codex', { type: ButtonType.Normal }).id('detail-codex')
            .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
            .enabled(this.canAskCodexFromDetail(c)).onClick(() => this.askCodexFromDetail(c))
          Button(this.t('删除'), { type: ButtonType.Normal }).id('detail-delete')
            .fontSize(12).fontColor(this.dark ? '#FFB4AB' : '#BA1A1A').backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
            .enabled(this.canChangeCard(c)).onClick(() => this.deleteCard(c))
          Button(this.t('编辑'), { type: ButtonType.Normal })
            .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).studioAction().borderRadius(this.round(10))
            .enabled(this.canChangeCard(c)).id('detail-edit').onClick(() => this.select(c))
        }
        Button(this.t('完成'), { type: ButtonType.Normal }).id('detail-done').fontSize(12).fontColor(this.ink())
          .backgroundColor(alpha(this.accent(), .12)).studioAction().borderRadius(this.round(12))
          .nextFocus(this.pending && !this.busy ? { backward: 'detail-copy' } : {})
          .enabled(!this.busy).onClick(() => this.closeDetail())
      }.width('100%').id('detail-primary-actions')
    }.width('100%').flexShrink(0)
  }
  @Builder
  private MarkdownSource(source: string, selectable: boolean, fieldId: string) {
    Text(source).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).lineHeight(23.4)
      .fontColor(this.ink()).width('100%').wordBreak(WordBreak.BREAK_WORD)
      .copyOption(selectable ? CopyOptions.LocalDevice : CopyOptions.None).id(fieldId)
  }
  @Builder
  BodyPreview(review?: DraftRecord) {
    Scroll() {
      Column({ space: 7 }) {
        if (!(review ? review.values.description.text : this.description).trim()) {
          Text(this.t('预览会显示在这里')).fontSize(13).fontColor(this.muted()).id('markdown-preview-empty')
        }
        if (this.markdownLoading) { Text(this.t('正在生成预览…')).fontSize(12).fontColor(this.muted()) }
        if (this.markdownError) {
          Text(this.t('预览暂不可用') + ' · ' + this.t(this.markdownError)).fontSize(12).fontColor(this.muted())
          Button(this.t('重新生成预览'), { type: ButtonType.Normal }).fontSize(12).backgroundColor(Color.Transparent).fontColor(this.accent()).onClick(() => this.markdown.retry())
          this.MarkdownSource(review ? review.values.description.text : this.description,
            review ? this.canUseReviewBody(review) : this.foreground && this.topStudioDialog() === 'editor' && !this.studioClosing,
            review ? 'draft-review-markdown-source' : 'editor-markdown-source')
        }
        MarkdownPreview({ document: this.markdownDoc, codeRadius: this.round(12), ink: this.ink(), muted: this.muted(), accent: this.accent(),
          line: this.line(), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale,
          selectionEnabled: review ? this.canUseReviewBody(review) :
            this.foreground && this.topStudioDialog() === 'editor' && !this.studioClosing,
          attachments: this.markdownAssets, images: this.markdownImages,
          openImage: (id: string): void => this.openInlineImage(id, review),
          retryImage: (id: string): void => this.inlineImages.retry(id),
          imageError: (id: string, path: string): void => this.inlineImages.decodeFailed(id, path),
          openLink: (href: string): void => { this.openMarkdownLink(href, false, review); } })
      }.alignItems(HorizontalAlign.Start).width('100%')
    }.height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 160, maxHeight: 350 }).width('100%')
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
      .scrollBar(BarState.Off).align(Alignment.TopStart).id(review ? 'draft-review-preview' : 'markdown-preview')
  }
  private bodyPreviewPress: BodyPreviewPress | undefined = undefined;
  private readonly bodyInputInset: number = 18; // Flutter theme padding (14) plus the Material 3 input gap (4).
  private bodyPreviewCanSplit(): boolean { return this.studioDialogWidth(820) - 80 >= 590; }
  private bodyInputVisible(): boolean { return !this.previewBody || this.bodyPreviewCanSplit(); }
  private rememberBodyPreviewPress(owner: string, source: SourceType): void {
    this.bodyPreviewPress = undefined;
    if (!this.ownsEditorView(owner) || this.previewBody || this.bodyPreviewCanSplit() ||
      !this.draftFocusedFields.has('description')) { return; }
    const value = copyText(this.draftField('description'));
    if (value.selection_base >= 0 && value.selection_extent >= 0 && value.selection_base !== value.selection_extent) {
      this.bodyPreviewPress = { owner, source, value };
    }
  }
  private toggleBodyPreview(owner: string, source: SourceType): void {
    const press = this.bodyPreviewPress;
    this.bodyPreviewPress = undefined;
    if (!this.ownsEditorView(owner)) { return; }
    if (press?.owner === owner && press.source === source && !this.previewBody && !this.bodyPreviewCanSplit()) {
      // Touching the preview button dismisses the native selection overlay before onClick.
      const current = copyText(this.draftField('description'));
      if (current.selection_base === current.selection_extent) {
        current.selection_base = press.value.selection_base; current.selection_extent = press.value.selection_extent;
        if (samePasteTarget(current, press.value)) {
          this.draftSelectionChanged('description', current.selection_base, current.selection_extent);
        }
      }
    }
    this.setBodyPreview(!this.previewBody);
  }
  private dismissHiddenBodyFocus(): void {
    if (this.editorOpen && this.foreground && !this.bodyInputVisible() && this.draftFocusedFields.has('description')) {
      this.draftSelectionPending.add('description');
      // ArkUI can collapse the selection as it clears focus, before onBlur.
      this.blurDraftField('description');
      this.getUIContext().getFocusController().clearFocus();
    }
  }
  private setBodyPreview(visible: boolean): void {
    this.previewBody = visible;
    this.dismissHiddenBodyFocus();
  }
  @Builder
  private EditorBodyInput(owner: string) {
    EditorTextField({ value: this.description, placeholder: this.t('写下思路，或粘贴一段内容…\n\n支持 # 标题、列表、表格和代码块'),
      controller: this.descriptionController, fieldId: 'draft-description', label: this.t('正文 · Markdown'), singleLine: false,
      minLines: 4, maxLines: 8, horizontalInset: this.bodyInputInset, verticalInset: 15,
      fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(), accent: this.accent(),
      editingEnabled: this.editorTextEnabled('description'), hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
      onNativeInteraction: (): void => this.interruptFocusedBodyPaste(owner),
      onKeyDown: (event: KeyEvent): boolean => this.pasteFromKeyboard(owner, 'description', event),
      onTextPaste: (text: string): boolean => this.pasteBodyTable(owner, text),
      onNativeTextPasted: (value: string): void => this.previewFocusedPaste(owner, value),
      onText: (value: string, preview?: PreviewText): void => this.leaseTextChanged(owner, 'description', value, preview),
      onRange: (start: number, end: number): void => this.leaseSelectionChanged(owner, 'description', start, end),
      onFieldFocus: (focused: boolean, restore?: RestoreDocumentSelection): void =>
        this.leaseFocusChanged(owner, 'description', focused, restore),
      onUncaptured: (event: string): void => this.leaseUncaptured(owner, 'description', event) })
  }
  @Builder
  BodyInput(owner: string) {
    StyledInputFrame({ theme: this.inputAppearance(), focused: this.editorFieldFocused(owner, 'description'),
      controlEnabled: this.editorTextEnabled('description'), content: (): void => { this.EditorBodyInput(owner); } }).width('100%')
    this.FieldCounter('description', this.bodyInputInset)
  }
  @Builder
  FieldCounter(name: string, horizontalInset: number = 0) {
    Text(this.fieldCountLabel(name)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10).fontColor(this.muted())
      .width('100%').textAlign(TextAlign.End).padding({ left: horizontalInset, right: horizontalInset }).id('field-count:' + name)
  }
  @Builder
  BusinessNotice() {
    if (this.businessStatus.length > 0) {
      Column({ space: 8 }) {
        Text(this.businessStatus).fontSize(11).fontColor(this.muted()).width('100%')
        if ((this.businessSession || this.businessHandoff) &&
          !['handoff_cancelled', 'abandoned_issued', 'acknowledged_saved'].includes(this.businessSession?.view?.close_disposition ?? '')) {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            if (!this.editorOpen) {
              Button('恢复原草稿', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking).onClick(() => this.resumeBusinessEditor()).id('business-recover-editor')
              if (this.businessSession?.phase !== 'prepared' && this.businessSession?.phase !== 'issued') {
                Button(this.businessRecovery?.pendingRead ? '核对原恢复读取' : '恢复当前接续草稿', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                  .enabled(!this.businessWorking).onClick(() => this.recoverCurrentBusinessChild()).id('business-recover-current-child')
              }
            }
            if (this.businessHandoff) {
              Button('核对草稿接续或关闭', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking).onClick(() => this.reconcileBusinessHandoff()).id('business-handoff-reconcile')
            } else if (this.businessSession?.pendingNative || this.businessSession?.pendingRead ||
              this.businessSession?.phase === 'issued' && !this.businessSession?.transportReady) {
              Button('核对原步骤', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking).onClick(() => this.reconcileBusiness('native')).id('business-reconcile-native')
            } else if (this.businessSession?.phase === 'prepared') {
              Button('继续原请求', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking && this.editorOpen).onClick(() => this.reconcileBusiness('issue')).id('business-issue')
              Button('取消尚未签发的请求', { type: ButtonType.Normal }).fontSize(11).fontColor(this.muted()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking).onClick(() => this.reconcileBusiness('cancel')).id('business-cancel-prepared')
            } else {
              Button('核对保存结果', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .enabled(!this.businessWorking).onClick(() => this.reconcileBusiness('inspect')).id('business-inspect')
              if (!this.businessSession?.committed) {
                Button('继续原保存请求', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                  .enabled(!this.businessWorking).onClick(() => this.reconcileBusiness('save')).id('business-retry-save')
              }
            }
          }.width('100%')
        }
      }.width('100%').padding(10).backgroundColor('#0B7662BA').borderRadius(this.round(10)).id('business-request-notice')
    }
  }
  @Builder
  Drafts() {
    Column({ space: 16 }) {
      Column({ space: 8 }) {
        Text(this.t('保留的草稿')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(20)
          .fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%').id('draft-list-title')
        Text(this.t(this.draftDrawerStatus || '查看草稿不会继续上次保存。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(12).fontColor(this.draftDrawerStatus ? this.accent() : this.muted()).width('100%').id('draft-archive-status')
      }.width('100%')
      Scroll() {
        Column({ space: 12 }) {
          this.BusinessNotice()
          ForEach(this.draftReviewRetirements.filter((attempt: DraftReviewRetirement): boolean => attempt.library === this.libraryScope),
            (attempt: DraftReviewRetirement) => {
              Row({ space: 8 }) {
                Text(attempt.record.values.title.text || this.t('还没起名字的想法')).fontSize(12).fontColor(this.ink())
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                this.ReviewRetirementCheck(attempt, 'draft-list-retirement:' + attempt.record.scope.draft_id)
              }.width('100%')
            }, (attempt: DraftReviewRetirement): string => attempt.operation)
          if (!this.draftActionBusy && !this.draftDrawerStatus && this.draftRecords.length === 0) {
            Text(this.t('没有已保存的草稿。')).fontSize(13).fontColor(this.muted()).padding(24)
          }
          ForEach(this.draftRecords, (record: DraftRecord) => {
            Column({ space: 8 }) {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 12 }) {
                  Column({ space: 6 }) {
                    Text(record.values.title.text || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
                      .fontSize(15).fontColor(this.ink()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                    if (record.values.description.text) {
                      Text(record.values.description.text).fontSize(12).fontColor(this.muted()).maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                    }
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  this.Glyph(() => 0xf4a1, 19, () => this.accent())
                }.width('100%')
              }.width('100%').constraintSize({ minHeight: 44 }).padding(0).backgroundColor(Color.Transparent)
                .accessibilityText(this.t('查看草稿') + ' · ' + (record.values.title.text || this.t('还没起名字的想法')))
                .enabled(this.draftActionsAvailable() && this.activeDraftSnapshot(record))
                .onClick(() => this.inspectDraft(record)).id('draft-review:' + record.scope.draft_id)
              Row() {
                Text(this.t(record.windows_recovered_copy ? 'Windows 恢复副本' : record.scope.source_kind === 1 ? '新想法' : '继续修改'))
                  .fontSize(10).fontColor(this.muted()).layoutWeight(1)
                Button(this.t('导出草稿'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
                  .enabled(this.canExportDraft(record)).onClick(() => this.exportDraft(record)).id('draft-export:' + record.scope.draft_id)
                Button(this.t('恢复编辑'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
                  .enabled(this.draftActionsAvailable() && this.activeDraftSnapshot(record) && !this.pendingReviewRetirement(record))
                  .onClick(() => this.inspectDraft(record, true))
              }.width('100%')
            }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 12, right: 12, top: 10, bottom: 6 })
              .backgroundColor(alpha(this.accent(), .045)).borderRadius(this.round(14))
              .id('draft-row:' + record.scope.draft_id)
          }, (record: DraftRecord) => record.scope.draft_id + ':' + record.generation)
          this.DraftRelatedActions()
        }.width('100%')
      }.layoutWeight(1).width('100%').scrollBar(BarState.Auto).align(Alignment.TopStart)
        .enabled(!this.draftActionBusy && !this.studioClosing).id('draft-list-scroll')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
        Button(this.t('草稿历史'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.draftActionsAvailable()).onClick(() => this.openDraftHistory()).id('draft-list-history')
        Button(this.t('刷新列表'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.draftActionsAvailable()).onClick(() => this.refreshDraftList()).id('draft-list-refresh')
        Button(this.t('关闭'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.draftActionBusy && !this.studioClosing).onClick(() => this.closeDrafts()).id('draft-list-close')
      }.width('100%').id('draft-list-actions')
    }.padding(24).width(this.studioDialogWidth(648)).height(Math.min(576, this.studioDialogHeight()))
      .backdropBlur(this.backdropRadius(this.glassPaint('dialog').blur)).linearGradient(this.glassPaint('dialog').gradient)
      .borderRadius(this.glassCorner(24, 'dialog'))
      .overlay(this.Rim('', 24, 'draft-list-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('draft-list-panel', 24, area))
      .border(this.glassBorder()).onClick((): void => {}).id('draft-list-panel')
  }

  @Builder
  private DraftRelatedActions() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      Button(this.t('待核对编辑'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
        .enabled(this.draftActionsAvailable()).onClick(() => this.openSaveRecovery()).id('draft-list-save-recovery')
      Button(this.t('草稿交接恢复'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
        .enabled(this.draftActionsAvailable()).onClick(() => this.openHandoffRecovery()).id('draft-list-handoff')
      Button(this.t('核对附件放弃决定'), { type: ButtonType.Normal }).studioAction().fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
        .enabled(this.canOpenImportDecisions()).onClick(() => this.openImportDecisions()).id('draft-list-import-decisions')
    }.width('100%')
    if (this.businessListError.length > 0) { Text(this.businessListError).fontSize(11).fontColor(this.muted()) }
    if (this.businessIntents.length > 0) {
      Text(this.t('原保存请求')).fontSize(14).fontColor(this.ink()).width('100%').id('business-intents-title')
      ForEach(this.businessIntents, (intent: EditorIntentView) => {
        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Text(this.cards.find((card: CardView): boolean => card.id === intent.card_id)?.title || this.t('未完成的想法'))
              .fontSize(12).fontColor(this.ink()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.t(intent.phase === 'closed' ? '已结束，可查看原记录' : '请求已保留，点击读取不会提交'))
              .fontSize(10).fontColor(this.muted())
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Button(this.t('读取原请求'), { type: ButtonType.Normal }).studioAction().fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!this.businessWorking && !this.businessPending()).onClick(() => this.restoreBusinessIntent(intent))
            .id('business-intent-read:' + intent.proof.intent_id)
        }.padding(12).width('100%').backgroundColor(alpha(this.accent(), .045)).borderRadius(this.round(12))
      }, (intent: EditorIntentView): string => intent.proof.intent_id + ':' + intent.current_generation)
      if (this.businessNext.length > 0) {
        Button(this.t('读取更多原请求'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.businessWorking).onClick(() => this.loadBusinessIntents(true)).id('business-intents-more')
      }
    }
  }
  @Builder
  DraftsSurface() {
    if (this.handoffRecoveryOpen) {
      this.HandoffRecoveryPanel()
    } else if (this.saveRecoveryOpen) {
      this.SaveRecoveryPanel()
    } else if (this.draftHistoryOpen) {
      this.DraftHistoryPanel()
    } else if (this.draftReview) {
      this.DraftReviewPanel(this.draftReview)
    } else {
      this.Drafts()
    }
  }
  @Builder
  DraftReviewField(label: string, value: string, fieldId: string) {
    if (value.length > 0) {
      Column({ space: 7 }) {
        Text(this.t(label)).fontSize(12).fontColor(this.accent()).width('100%')
        Text(value).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(23)
          .fontColor(this.ink()).copyOption(CopyOptions.LocalDevice).width('100%').id(fieldId)
      }.width('100%')
    }
  }
  @Builder
  DraftHistoryRows() {
    Scroll() {
      Column({ space: 8 }) {
        if (this.draftHistoryPage && this.draftHistoryPage.rows.length === 0) {
          Text(this.t('没有草稿历史。')).fontSize(13).fontColor(this.muted()).width('100%')
        }
        ForEach(this.draftHistoryPage?.rows ?? [], (row: DraftHistoryRow) => {
          Button({ type: ButtonType.Normal }) {
            Column({ space: 6 }) {
              Text(row.title || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text((row.windows_history ? 'Windows · ' : '') + this.t(row.archive_operation ? '已归档' : '已停用'))
                .fontSize(11).fontColor(this.accent()).width('100%')
                .id('draft-history-row-status:' + row.draft_id)
              if (row.preview) {
                Text(row.preview).fontSize(11).fontColor(this.muted()).maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
          }.width('100%').padding(12)
            .backgroundColor(alpha(this.accent(), this.draftHistorySelected && sameDraftHistoryProof(this.draftHistorySelected, row) ? .16 : .05))
            .borderRadius(this.round(12)).enabled(this.draftActionsAvailable()).onClick(() => this.selectDraftHistory(row))
            .id('draft-history-row:' + row.draft_id)
        }, (row: DraftHistoryRow): string => row.card_id + ':' + row.draft_id + ':' + row.generation + ':' +
          row.request_sha256 + ':' + row.archive_operation)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('draft-history-scroll')
  }
  @Builder
  DraftHistoryDetails(record: DraftRecord) {
    Scroll() {
      Column({ space: 15 }) {
        Text(record.values.title.text || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
          .width('100%').id('draft-history-name')
        Text((record.windows_history ? 'Windows · ' : '') + this.t(this.draftHistorySelected?.archive_operation ? '已归档' : '已停用') + ' · ' +
          this.t(record.values.category) + ' · ' + this.t(record.values.stage))
          .fontSize(12).fontColor(this.accent()).width('100%').id('draft-history-detail-status')
        this.DraftReviewField('正文 · Markdown', record.values.description.text, 'draft-history-description')
        this.DraftReviewField('假设 / 想试什么', record.values.hypothesis.text, 'draft-history-hypothesis')
        this.DraftReviewField('观察 / 留下发现', record.values.conclusion.text, 'draft-history-conclusion')
        this.DraftReviewField('待办', record.values.todos.text, 'draft-history-todos')
        if (record.assets.length) {
          Text(this.t('附件 · {count}').replace('{count}', record.assets.length.toString())).fontSize(12).fontColor(this.accent()).width('100%')
          ForEach(record.assets, (pin: StoredAsset) => {
            Text(pin.display_name + ' · ' + attachmentSize(pin.byte_length)).fontSize(12).fontColor(this.ink())
              .copyOption(CopyOptions.LocalDevice).width('100%')
          }, (pin: StoredAsset): string => pin.selection.asset_id)
        }
        if (this.draftHistoryBlocked) {
          Text(this.t('请先处理草稿的附件或原保存请求，再归档。')).fontSize(12).fontColor(this.muted()).width('100%')
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('draft-history-detail-scroll')
  }
  @Builder
  DraftHistoryPanel() {
    Column({ space: 12 }) {
      this.StudioHeader(0xf4a1, this.t('草稿历史'), 'draft-history-title', 'draft-history-close',
        () => this.draftHistorySelected && !this.draftHistorySplit() ? '返回历史列表' : '返回草稿列表',
        () => this.draftActionsAvailable(), () => this.closeDrafts())
      if (this.draftHistoryPage) {
        Text(this.t('日常记录 {current}/256 · 已归档 {archived}/4096')
          .replace('{current}', String(this.draftHistoryPage.daily_count)).replace('{archived}', String(this.draftHistoryPage.archived_count)))
          .fontSize(12).fontColor(this.muted()).width('100%').id('draft-history-capacity')
      }
      if (this.draftActionBusy) {
        LoadingProgress().width(20).height(20).color(this.accent()).id('draft-history-busy')
      }
      if (this.draftHistoryNotice) {
        Text(this.t(this.draftHistoryNotice)).fontSize(12).fontColor(this.accent()).width('100%').id('draft-history-notice')
      }
      if (this.pendingDraftArchive() && !this.draftActionBusy) {
        Button(this.t('核对归档结果') + ' · ' + (this.pendingDraftArchive()?.row.title || this.t('还没起名字的想法')),
          { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(alpha(this.accent(), .08))
          .borderRadius(this.round(12)).constraintSize({ maxWidth: '100%' }).enabled(this.draftActionsAvailable())
          .onClick(() => this.refreshDraftHistory(this.draftHistoryCursor, this.pendingDraftArchive()?.row))
          .id('draft-history-check')
      }
      Row({ space: 20 }) {
        if (this.draftHistorySplit() || !this.draftHistoryRecord) {
          Column() { this.DraftHistoryRows() }.layoutWeight(1).height('100%')
        }
        if (this.draftHistoryRecord) {
          Column() {
            // Each detail builder renders one immutable snapshot and owns its scroll position.
            ForEach([this.draftHistoryRecord], (record: DraftRecord) => {
              this.DraftHistoryDetails(record)
            }, (record: DraftRecord): string =>
              record.scope.card_id + ':' + record.scope.draft_id + ':' + record.generation + ':' + record.request_sha256)
          }.layoutWeight(1).height('100%')
        }
      }.layoutWeight(1).width('100%').alignItems(VerticalAlign.Top)
      if (this.draftHistorySplit() || !this.draftHistoryRecord) {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(4) } }) {
          Button(this.t('第一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!!this.draftHistoryCursor && this.draftActionsAvailable()).onClick(() => this.refreshDraftHistory(''))
            .id('draft-history-first')
          Button(this.t('下一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!!this.draftHistoryPage?.next_cursor && this.draftActionsAvailable())
            .onClick(() => this.refreshDraftHistory(this.draftHistoryPage?.next_cursor ?? '')).id('draft-history-next')
        }.width('100%')
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, space: { main: LengthMetrics.vp(8) } }) {
        if (this.draftHistorySelected) {
          Button(this.t('导出历史记录'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!!this.attachmentFiles && !this.draftHistoryStale && !this.pendingDraftArchive(this.draftHistorySelected) &&
              this.draftActionsAvailable()).onClick(() => this.exportDraftHistory()).id('draft-history-export')
          Button(this.t('归档此记录'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent())
            .backgroundColor(alpha(this.accent(), .14)).borderRadius(this.round(12))
            .enabled(!this.draftHistorySelected.archive_operation && !this.draftHistoryBlocked && !this.draftHistoryStale &&
              !this.pendingDraftArchive(this.draftHistorySelected) && this.draftActionsAvailable())
            .onClick(() => this.archiveDraftHistory()).id('draft-history-archive')
        }
        Button(this.t(this.draftHistorySplit() ? '刷新列表' : '刷新'), { type: ButtonType.Normal })
          .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.draftActionsAvailable()).onClick(() => this.refreshDraftHistory(this.draftHistoryCursor)).id('draft-history-refresh')
      }.width('100%').id('draft-history-actions')
    }.padding(24).width(this.studioDialogWidth(760)).height(Math.min(620, this.studioDialogHeight()))
      .studioSurface().overlay(this.Rim('', 28, 'draft-history-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('draft-history-panel', 28, area))
      .onClick((): void => {}).id('draft-history-panel')
  }
  @Builder
  HandoffRecoveryList() {
    Scroll() {
      Column({ space: 8 }) {
        if (this.handoffRecoveryPage && this.handoffRecoveryPage.rows.length === 0) {
          Text(this.t('没有待查看的交接记录')).fontSize(13).fontColor(this.muted()).width('100%')
        }
        ForEach(this.handoffRecoveryPage?.rows ?? [], (row: HandoffRow) => {
          Button({ type: ButtonType.Normal }) {
            Column({ space: 6 }) {
              Text(row.title || row.card_id).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.t(handoffStatusLabel(row.status))).fontSize(12).fontColor(this.accent()).width('100%')
            }.width('100%').alignItems(HorizontalAlign.Start)
          }.width('100%').padding(12).borderRadius(this.round(12))
            .backgroundColor(alpha(this.accent(), this.handoffRecoveryDetail?.row.proof.intent_id === row.proof.intent_id ? .16 : .05))
            .accessibilityText(this.t('查看与核对') + ' · ' + (row.title || row.card_id) + ' · ' + this.t(handoffStatusLabel(row.status)))
            .enabled(this.draftActionsAvailable()).onClick(() => this.selectHandoffRecovery(row))
            .id('draft-handoff-row:' + row.proof.intent_id)
        }, (row: HandoffRow): string => row.proof.intent_id + ':' + row.status)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('draft-handoff-list')
  }
  @Builder
  HandoffRecoveryDetails(detail: HandoffDetail) {
    Scroll() {
      Column({ space: 14 }) {
        Text(detail.values.title.text || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
          .width('100%').id('draft-handoff-name')
        Text(this.t(handoffStatusLabel(detail.row.status))).fontSize(13).fontColor(this.accent())
          .width('100%').id('draft-handoff-status')
        this.DraftReviewField('正文 · Markdown', detail.values.description.text, 'draft-handoff-description')
        this.DraftReviewField('假设 / 想试什么', detail.values.hypothesis.text, 'draft-handoff-hypothesis')
        this.DraftReviewField('观察 / 留下发现', detail.values.conclusion.text, 'draft-handoff-conclusion')
        this.DraftReviewField('待办', detail.values.todos.text, 'draft-handoff-todos')
        this.DraftReviewField('放在哪里', this.t(detail.values.category), 'draft-handoff-category')
        this.DraftReviewField('项目阶段', this.t(detail.values.stage), 'draft-handoff-stage')
        if (detail.asset_names.length > 0) {
          Text(this.t('已固定附件')).fontSize(12).fontColor(this.accent()).width('100%')
          ForEach(detail.asset_names, (asset: string) => {
            Text(asset).fontSize(12).fontColor(this.ink()).width('100%').copyOption(CopyOptions.LocalDevice)
          }, (asset: string, index: number): string => asset + ':' + index.toString())
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('draft-handoff-detail')
  }
  @Builder
  HandoffRecoveryPanel() {
    Column({ space: 12 }) {
      this.StudioHeader(0xf4a1, this.t('草稿交接恢复'), 'draft-handoff-title', 'draft-handoff-back',
        () => this.saveRecoveryOpen ? '返回' :
          (this.handoffRecoveryDetail && !this.handoffRecoverySplit() ? '返回历史列表' : this.draftRecoveryBackLabel()),
        () => this.draftActionsAvailable(), () => this.closeDrafts())
      if (this.draftActionBusy) {
        LoadingProgress().width(20).height(20).color(this.accent()).id('draft-handoff-busy')
      }
      if (this.handoffRecoveryNotice) {
        Text(this.t(this.handoffRecoveryNotice)).fontSize(12).fontColor(this.accent()).width('100%').id('draft-handoff-notice')
      }
      Row({ space: 18 }) {
        if (!this.saveRecoveryOpen && (this.handoffRecoverySplit() || !this.handoffRecoveryDetail)) {
          Column() { this.HandoffRecoveryList() }.layoutWeight(1).height('100%')
        }
        if (this.handoffRecoveryDetail) {
          Column() {
            ForEach([this.handoffRecoveryDetail], (detail: HandoffDetail) => {
              this.HandoffRecoveryDetails(detail)
            }, (detail: HandoffDetail): string => detail.observed)
          }.layoutWeight(1).height('100%')
        }
      }.layoutWeight(1).width('100%').alignItems(VerticalAlign.Top)
      Row({ space: 4 }) {
        if (!this.saveRecoveryOpen && (this.handoffRecoverySplit() || !this.handoffRecoveryDetail)) {
          Button(this.t('第一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!!this.handoffRecoveryAfter && this.draftActionsAvailable()).onClick(() => this.refreshHandoffRecovery(''))
            .id('draft-handoff-first')
          Button(this.t('下一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!!this.handoffRecoveryPage?.next_after && this.draftActionsAvailable())
            .onClick(() => this.refreshHandoffRecovery(this.handoffRecoveryPage?.next_after ?? '')).id('draft-handoff-next')
        }
        Blank()
        Button(this.t(this.saveRecoveryOpen ? '刷新' : '刷新列表'), { type: ButtonType.Normal })
          .fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.draftActionsAvailable())
          .onClick(() => this.refreshHandoffRecovery(this.handoffRecoveryAfter, true)).id('draft-handoff-refresh')
      }.width('100%')
      if (this.handoffRecoveryDetail && handoffSteps(this.handoffRecoveryDetail).length > 0) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
          ForEach(handoffSteps(this.handoffRecoveryDetail), (step: HandoffStep) => {
            Button(this.t(handoffActionLabel(step)), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent())
              .backgroundColor(step === 'cancel' ? Color.Transparent : alpha(this.accent(), .14)).borderRadius(this.round(12))
              .enabled(!!this.handoffRecoveryDetail && this.canActOnHandoff(this.handoffRecoveryDetail, step))
              .onClick(() => {
                const detail = this.handoffRecoveryDetail;
                if (detail) { this.confirmHandoffRecovery(detail, step); }
              }).id('draft-handoff-action:' + step)
          }, (step: HandoffStep): string => step)
        }.width('100%')
      }
    }.padding(24).width(this.studioDialogWidth(668)).height(Math.min(620, this.studioDialogHeight()))
      .studioSurface().overlay(this.Rim('', 28, 'draft-handoff-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('draft-handoff-panel', 28, area))
      .onClick((): void => {}).id('draft-handoff-panel')
  }
  @Builder
  SaveRecoveryRows() {
    Scroll() {
      Column({ space: 8 }) {
        if (this.saveRecoveryPage && this.saveRecoveryPage.rows.length === 0) {
          Text(this.t('没有需要核对的持久编辑提案。')).fontSize(13).fontColor(this.muted()).width('100%')
        }
        ForEach(this.saveRecoveryPage?.rows ?? [], (row: SaveRecoveryRow) => {
          Button({ type: ButtonType.Normal }) {
            Column({ space: 6 }) {
              Text(row.title || row.card_id).fontFamily(this.fontFamily || 'HarmonyOS Sans')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink())
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.t(saveRecoveryStatusLabel(row.status))).fontSize(12).fontColor(this.accent()).width('100%')
            }.width('100%').alignItems(HorizontalAlign.Start)
          }.width('100%').padding(12).borderRadius(this.round(12)).backgroundColor(alpha(this.accent(), .05))
            .accessibilityText(this.t('查看与核对') + ' · ' + (row.title || row.card_id) + ' · ' + this.t(saveRecoveryStatusLabel(row.status)))
            .enabled(this.draftActionsAvailable()).onClick(() => this.selectSaveRecovery(row))
            .id('editor-save-recovery-row:' + row.proof.intent_id)
        }, (row: SaveRecoveryRow): string => row.proof.intent_id + ':' + row.status)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('editor-save-recovery-list')
  }
  @Builder
  SaveRecoveryPreview(detail: SaveRecoveryDetail) {
    Scroll() {
      Column({ space: 14 }) {
        Text(detail.values.title.text || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
          .width('100%').id('editor-save-recovery-name')
        Text(this.t(saveRecoveryStatusLabel(detail.row.status))).fontSize(13).fontColor(this.accent())
          .width('100%').id('editor-save-recovery-status')
        if (detail.current) {
          this.DraftReviewField('当前卡片', detail.current.title + (detail.current.deleted ? ' · ' + this.t('已删除') : ''), 'editor-save-recovery-current-title')
          Text(detail.current.description).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(23)
            .fontColor(this.ink()).copyOption(CopyOptions.LocalDevice).width('100%').id('editor-save-recovery-current-body')
        }
        if (!detail.current || detail.current.description !== detail.values.description.text) {
          this.DraftReviewField('原始草稿内容', detail.values.description.text, 'editor-save-recovery-original-body')
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('editor-save-recovery-detail')
  }
  @Builder
  SaveRecoveryPanel() {
    Column({ space: 12 }) {
      this.StudioHeader(0xf4a1, this.t('待核对编辑'), 'editor-save-recovery-title', 'editor-save-recovery-back',
        () => this.saveRecoveryDetail ? '返回待核对列表' : this.draftRecoveryBackLabel(),
        () => this.draftActionsAvailable(), () => this.closeDrafts())
      if (this.draftActionBusy) {
        LoadingProgress().width(20).height(20).color(this.accent()).id('editor-save-recovery-busy')
      }
      if (this.saveRecoveryNotice) {
        Text(this.t(this.saveRecoveryNotice)).fontSize(12).fontColor(this.accent()).width('100%').id('editor-save-recovery-notice')
      }
      if (this.saveRecoveryDetail) {
        ForEach([this.saveRecoveryDetail], (detail: SaveRecoveryDetail) => {
          this.SaveRecoveryPreview(detail)
        }, (detail: SaveRecoveryDetail): string => detail.observed)
      } else {
        this.SaveRecoveryRows()
      }
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.End }) {
        if (!this.saveRecoveryDetail) {
          if (this.saveRecoveryAfter) {
            Button(this.t('第一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(this.draftActionsAvailable()).onClick(() => this.refreshSaveRecovery('')).id('editor-save-recovery-first')
          }
          if (this.saveRecoveryPage?.next_after) {
            Button(this.t('下一页'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(this.draftActionsAvailable()).onClick(() => this.refreshSaveRecovery(this.saveRecoveryPage?.next_after ?? ''))
              .id('editor-save-recovery-next')
          }
        }
        Button(this.t('刷新列表'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.draftActionsAvailable()).onClick(() => this.refreshSaveRecovery(this.saveRecoveryAfter, this.saveRecoveryDetail?.row))
          .id('editor-save-recovery-refresh')
        if (this.saveRecoveryDetail?.row.status === 'handoff') {
          Button(this.t('草稿交接恢复'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent())
            .backgroundColor(alpha(this.accent(), .14)).borderRadius(this.round(12))
            .enabled(this.draftActionsAvailable()).onClick(() => this.openHandoffRecovery()).id('editor-save-recovery-handoff')
        }
        if (this.saveRecoveryDetail) {
          ForEach(saveRecoverySteps(this.saveRecoveryDetail), (step: SaveRecoveryStep) => {
            Button(this.t(saveRecoveryActionLabel(step, this.saveRecoveryDetail?.newer_draft ?? false)), { type: ButtonType.Normal })
              .fontSize(12).fontColor(this.accent())
              .backgroundColor(step === 'abandon' ? Color.Transparent : alpha(this.accent(), .14)).borderRadius(this.round(12))
              .enabled(!!this.saveRecoveryDetail && this.canActOnSaveRecovery(this.saveRecoveryDetail, step))
              .onClick(() => {
                const detail = this.saveRecoveryDetail;
                if (detail) { this.requestSaveRecoveryStep(detail, step); }
              }).id('editor-save-recovery-action:' + step)
          }, (step: SaveRecoveryStep): string => step + ':' + String(this.saveRecoveryDetail?.newer_draft ?? false))
        }
      }.width('100%')
    }.padding(24).width(this.studioDialogWidth(488)).height(Math.min(560, this.studioDialogHeight()))
      .studioSurface().overlay(this.Rim('', 28, 'editor-save-recovery-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('editor-save-recovery-panel', 28, area))
      .onClick((): void => {}).id('editor-save-recovery-panel')
  }
  @Builder
  private DraftReviewBody(record: DraftRecord) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        this.Glyph(() => 0xf0023, 18, () => this.accent())
        Text(this.t('正文 · Markdown')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1)
        Button({ type: ButtonType.Normal }) {
          this.Glyph(() => 0xf4a1, 19, () => this.previewReviewBody ? this.accent() : this.muted())
        }.width(32).height(32).padding(0).backgroundColor(Color.Transparent).id('draft-review-preview-toggle')
          .accessibilityText(this.t(this.previewReviewBody ? '隐藏预览' : '实时预览')).accessibilitySelected(this.previewReviewBody)
          .bindTips(this.t(this.previewReviewBody ? '隐藏预览' : '实时预览'))
          .enabled(this.canUseReviewBody(record)).onClick(() => this.toggleReviewBody(record))
      }.width('100%').constraintSize({ minHeight: 32 })
      Divider().color(this.line())
      Row({ space: this.previewReviewBody && this.bodyPreviewCanSplit() ? 24 : 0 }) {
        Scroll() {
          Text(record.values.description.text || this.t('写下思路，或粘贴一段内容…\n\n支持 # 标题、列表、表格和代码块'))
            .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).lineHeight(22.1)
            .fontColor(record.values.description.text ? this.ink() : this.muted()).width('100%')
            .copyOption(record.values.description.text && this.canUseReviewBody(record) ? CopyOptions.LocalDevice : CopyOptions.None)
            .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE).focusBox({ strokeWidth: LengthMetrics.vp(0) })
            .caretColor(this.accent()).selectedBackgroundColor(alpha(this.accent(), .22))
            .onWillCopy((selected: string): boolean => this.canUseReviewBody(record) && !!record.values.description.text &&
              selected.length > 0 && !writeLocalPlainText(selected))
            .id('draft-review-description')
        }.layoutWeight(1).height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 119, maxHeight: 207 })
          .padding({ top: 15, bottom: 15 }).align(Alignment.TopStart).scrollBar(BarState.Auto)
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          .visibility(!this.previewReviewBody || this.bodyPreviewCanSplit() ? Visibility.Visible : Visibility.None)
        if (this.previewReviewBody) {
          Column() { this.BodyPreview(record) }.layoutWeight(1).padding({ top: this.bodyPreviewCanSplit() ? 12 : 0 })
        }
      }.width('100%').alignItems(VerticalAlign.Top)
        .id(this.previewReviewBody && this.bodyPreviewCanSplit() ? 'draft-review-body-split' : 'draft-review-body-content')
    }.padding(16).width('100%').backgroundColor(alpha(this.ink(), .025)).borderRadius(this.round(16))
      .border({ width: 1, color: this.line() })
  }
  @Builder
  DraftReviewPanel(record: DraftRecord) {
    Flex({ direction: FlexDirection.Column, alignItems: ItemAlign.Stretch }) {
      Column() {
        this.StudioHeader(0xf4a1, this.t('保留的草稿'), 'draft-review-title', 'draft-review-close',
          () => '返回草稿列表', () => !this.draftActionBusy && !this.attachmentWorking && !this.studioClosing, () => this.closeDrafts())
        this.StudioSubtitle('只读查看已保存的输入和附件。')
      }.width('100%').flexShrink(0)
      Scroll() {
        Column({ space: 16 }) {
          Text(record.values.title.text || this.t('还没起名字的想法')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
            .fontSize(23).fontWeight(FontWeight.Medium).fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
            .width('100%').id('draft-review-name')
          this.DraftReviewBody(record)
          Text(this.t(record.values.category) + ' · ' + this.t(record.values.stage) +
            (record.values.initial_favorite ? ' · ' + this.t('已收藏') : ''))
            .fontSize(12).fontColor(this.accent()).width('100%').id('draft-review-classification')
          this.DraftReviewField('假设 / 想试什么', record.values.hypothesis.text, 'draft-review-hypothesis')
          this.DraftReviewField('观察 / 留下发现', record.values.conclusion.text, 'draft-review-conclusion')
          this.DraftReviewField('待办', record.values.todos.text, 'draft-review-todos')
          this.PreviewCleanupNotice()
          this.FileOpenNotice()
          if (record.assets.length > 0) {
            Text(this.t('附件 · {count}').replace('{count}', record.assets.length.toString()))
              .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent()).width('100%')
            ForEach(record.assets, (pin: StoredAsset) => {
              this.AttachmentTile(storedAssetView(pin), undefined, record)
            }, (pin: StoredAsset): string => JSON.stringify([record.scope.draft_id, record.generation, pin.selection.asset_id]))
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.height(LayoutPolicy.wrapContent).flexShrink(1)
        .width('100%').align(Alignment.TopStart).scrollBar(BarState.Off).id('draft-review-scroll')
      this.DraftReviewFooter(record)
    }.height(LayoutPolicy.wrapContent).padding(24).width(this.studioDialogWidth(820)).constraintSize({ maxHeight: this.studioDialogHeight() })
      .backdropBlur(this.backdropRadius(this.glassPaint('dialog').blur)).linearGradient(this.glassPaint('dialog').gradient)
      .borderRadius(this.glassCorner(28, 'dialog'))
      .overlay(this.Rim('', 28, 'draft-review-panel'))
      .border(this.glassBorder()).onAreaChange((_, area: Area) => this.rememberSurface('draft-review-panel', 28, area))
      .onClick((): void => {}).id('draft-review-panel')
  }

  @Builder
  private ReviewRetirementCheck(attempt: DraftReviewRetirement, id: string) {
    Button(this.t('核对原退役'), { type: ButtonType.Normal }).fontSize(12).height(40)
      .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(this.draftActionsAvailable())
      .onClick(() => this.inspectReviewedDraftRetirement(attempt)).id(id)
  }
  @Builder
  private DraftReviewFooter(record: DraftRecord) {
    Column() {
      if (this.draftDrawerStatus) {
        Text(this.t(this.draftDrawerStatus)).fontSize(12).fontColor(this.accent()).width('100%')
          .margin({ top: 12 }).id('draft-review-status')
      }
      Divider().color(this.line()).margin({ top: 16, bottom: 12 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        Button(this.t('导出草稿'), { type: ButtonType.Normal }).fontSize(12).height(40)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(this.canExportDraft(record))
          .onClick(() => this.exportDraft(record)).id('draft-review-export')
        if (this.pendingReviewRetirement(record)) {
          this.ReviewRetirementCheck(this.pendingReviewRetirement(record)!, 'draft-review-retirement-check')
        } else {
          Button(this.t('退役已存草稿'), { type: ButtonType.Normal }).fontSize(12).height(40)
            .fontColor(this.muted()).backgroundColor(Color.Transparent).enabled(this.canRetireReviewedDraft(record))
            .onClick(() => this.confirmReviewedDraftRetirement(record)).id('draft-review-retire')
        }
        Button(this.t('恢复编辑'), { type: ButtonType.Normal }).fontSize(12).height(40)
          .fontColor(this.accent()).backgroundColor(alpha(this.accent(), .14)).borderRadius(this.round(12))
          .enabled(this.draftActionsAvailable() && !this.pendingReviewRetirement(record))
          .onClick(() => this.inspectDraft(record, true)).id('draft-review-resume')
      }.width('100%').id('draft-review-actions')
    }.width('100%').flexShrink(0)
  }
  @Builder
  ImportDecisionPanel() {
    Column({ space: 12 }) {
      this.StudioHeader(0xeea9, this.t('核对附件放弃决定'), 'import-decisions-title', 'import-decisions-close',
        () => '关闭', () => !this.importDecisionBusy && !this.studioClosing, () => this.closeImportDecisions())
      if (this.importDecisionBusy) {
        LoadingProgress().width(20).height(20).color(this.accent()).id('import-decisions-busy')
      }
      if (this.importDecisionNotice) {
        Text(this.t(this.importDecisionNotice)).fontSize(12).fontColor(this.accent()).width('100%').id('import-decisions-notice')
      }
      Scroll() {
        Column({ space: 12 }) {
          if (!this.importDecisionBusy && !this.importDecisions.length && !this.importDecisionNotice) {
            Text(this.t('没有需要核对的附件决定。')).fontSize(13).fontColor(this.muted()).width('100%')
          }
          ForEach(this.importDecisions, (record: ImportDecision) => {
            Column({ space: 8 }) {
              Text(record.request.name).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).fontWeight(FontWeight.Medium)
                .fontColor(this.ink()).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.t(this.importDecisionStatus(record))).fontSize(12).fontColor(this.muted()).width('100%')
                .id('import-decision-status:' + record.operation)
              Row({ space: 6 }) {
                if (record.status === 'pending') {
                  Button(this.t('重试原放弃请求'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                    .enabled(!this.importDecisionBusy).onClick(() => this.actOnImportDecision(record, 'import_decision_commit'))
                    .id('import-decision-retry:' + record.operation)
                }
                if (record.cancellable) {
                  Button(this.t('取消放弃请求'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                    .enabled(!this.importDecisionBusy).onClick(() => this.confirmCancelImportDecision(record))
                    .id('import-decision-cancel:' + record.operation)
                }
                if (record.cleanup_pending) {
                  Button(this.t('核对清理'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
                    .enabled(!this.importDecisionBusy).onClick(() => this.actOnImportDecision(record, 'import_decision_cleanup'))
                    .id('import-decision-cleanup:' + record.operation)
                }
              }.width('100%')
            }.padding(12).width('100%').backgroundColor(alpha(this.accent(), .06)).borderRadius(this.round(12))
              .id('import-decision-row:' + record.operation)
          }, (record: ImportDecision): string => record.operation + ':' + record.status + ':' + String(record.cleanup_pending))
          if (this.importDecisionAfter) {
            Button(this.t('读取更多'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(!this.importDecisionBusy).onClick(() => this.refreshImportDecisions(true)).id('import-decisions-more')
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.height(LayoutPolicy.wrapContent).width('100%')
        .constraintSize({ maxHeight: Math.max(40, Math.min(460, this.studioDialogHeight() - 206)) })
        .scrollBar(BarState.Off).align(Alignment.TopStart).id('import-decisions-scroll')
      Row() {
        Button(this.t('刷新列表'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.importDecisionBusy).onClick(() => this.refreshImportDecisions()).id('import-decisions-refresh')
      }.width('100%').justifyContent(FlexAlign.End)
    }.padding(24).width(this.studioDialogWidth(420)).constraintSize({ maxHeight: this.studioDialogHeight() })
      .studioSurface().overlay(this.Rim('', 28, 'import-decisions-panel'))
      .onAreaChange((_, area: Area) => this.rememberSurface('import-decisions-panel', 28, area))
      .onClick((): void => {}).id('import-decisions-panel')
  }
  @Builder
  EditorAttachmentNotices() {
    Column({ space: 9 }) {
      this.PreviewCleanupNotice()
      this.FileOpenNotice()
      if (this.importRecords.length || this.pendingSpools.length) {
        Button(this.t('核对附件放弃决定'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(this.canOpenImportDecisions()).onClick(() => this.openImportDecisions()).id('editor-import-decisions')
      }
      if (this.attachmentSelectionState.busy || this.attachmentSelectionState.selected > 0 || this.attachmentSelectionState.error) {
        Row({ space: 8 }) {
          Text(this.t(this.attachmentSelectionState.busy ? '正在导入附件…' : this.attachmentSelectionState.error || '附件已保留在草稿中。'))
            .fontSize(11).fontColor(this.muted()).layoutWeight(1)
          if (this.attachmentSelectionState.total > 0) {
            Text(`${this.attachmentSelectionState.selected}/${this.attachmentSelectionState.total}`).fontSize(11).fontColor(this.accent())
          }
          if (this.attachmentSelectionState.busy) {
            Button(this.t('停止后续导入'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .onClick(() => this.attachmentSelection?.stop()).id('attachment-import-stop')
          }
        }.width('100%').padding(8).id('attachment-import-progress')
      }
      ForEach(this.importRecords.filter((item: ImportRecord): boolean => !this.editorAssets.some((asset: AssetView): boolean => asset.id === item.asset_id)), (item: ImportRecord) => {
        Column({ space: 7 }) {
          Text(item.request.name + ' · ' + attachmentSize(item.request.byte_length)).fontSize(12).fontColor(this.ink()).width('100%')
          Text(this.t(item.phase === 'retired' ? '导入已结束，清理待确认' : item.phase === 'ready' ?
            '已导入，尚未加入草稿' : item.bytes_retained ? '字节已保留，导入结果待核对' : '导入待完成'))
            .fontSize(10).fontColor(this.muted()).width('100%')
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10) } }) {
            if (item.phase === 'ready' && item.current_active) {
              Button(this.t('加入草稿'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent()).enabled(this.canImportAttachment()).onClick(() => this.selectPendingImport(item))
            }
            if (item.phase === 'retired') {
              Button(this.t('核对清理'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent()).enabled(this.canImportAttachment()).onClick(() => this.reconcileImports())
            } else {
              Button(this.t('放弃导入'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.muted()).enabled(this.canImportAttachment()).onClick(() => this.abandonImport(item))
            }
          }.width('100%')
        }.padding(10).backgroundColor('#0B7662BA').borderRadius(10).width('100%').id('pending-import:' + item.request.operation_id)
      }, (item: ImportRecord) => item.request.operation_id + ':' + item.phase)
      ForEach(this.pendingSpools, (spool: PreparedAttachment) => {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10) } }) {
          Text(spool.name + ' · ' + this.t(spool.original_request ? '原导入待核对' : '尚未开始导入')).fontSize(11).fontColor(this.muted()).width('100%')
          if (spool.original_request) {
            Button(this.t('核对导入'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent()).enabled(this.canImportAttachment()).onClick(() => this.retryAttachment(spool))
          } else {
            Button(this.t('取消准备'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.muted()).enabled(!this.attachmentWorking).onClick(() => this.cancelPrepared(spool))
          }
        }.width('100%')
      }, (spool: PreparedAttachment) => spool.spool_id)
      ForEach(this.attachmentDiagnostics, (issue: AttachmentRecoveryDiagnostic) => {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10) } }) {
          Text(this.t(issue.message)).fontSize(11).fontColor(this.muted()).width('100%')
          if (issue.requires_review) {
            Button(this.t('重新检查'), { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent())
              .enabled(!this.attachmentWorking).onClick(() => this.loadImports())
          }
        }.width('100%').id('attachment-recovery:' + issue.spool_id)
      }, (issue: AttachmentRecoveryDiagnostic) => issue.spool_id + ':' + issue.code)
      if (this.attachmentPending) {
        Button(this.t('核对附件清理'), { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(!this.attachmentWorking).onClick(() => this.retryAttachmentCleanup())
      }
    }.width('100%')
  }
  @Builder
  Editor(owner: string) {
    Column() {
      this.EditorContents(owner)
    }.width(this.studioDialogWidth(820)).constraintSize({ maxHeight: this.studioDialogHeight() })
      .studioSurface().overlay(this.Rim('', 28, 'studio-editor'))
      .onAreaChange((_, area: Area) => this.rememberSurface('studio-editor', 28, area)).id('studio-editor')
  }
  @Builder
  private ExperimentInput(owner: string, name: string, label: string, maxLines: number) {
    EditorTextField({ value: name === 'hypothesis' ? this.hypothesis : this.conclusion,
      controller: name === 'hypothesis' ? this.hypothesisController : this.conclusionController,
      fieldId: 'draft-' + name, label: this.t(label), singleLine: false, maxLines,
      fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(), accent: this.accent(),
      editingEnabled: this.editorTextEnabled(name), hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
      onKeyDown: (event: KeyEvent): boolean => this.pasteFromKeyboard(owner, name, event),
      onText: (value: string, preview?: PreviewText): void => this.leaseTextChanged(owner, name, value, preview),
      onRange: (start: number, end: number): void => this.leaseSelectionChanged(owner, name, start, end),
      onFieldFocus: (focused: boolean, restore?: RestoreDocumentSelection): void => {
        if (!focused || this.category === '实验') { this.leaseFocusChanged(owner, name, focused, restore); }
      },
      onUncaptured: (event: string): void => this.leaseUncaptured(owner, name, event) })
  }
  @Builder
  private ExperimentField(owner: string, name: string, label: string, maxLines: number) {
    Column({ space: 6 }) {
      Text(this.t(label)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.muted()).width('100%')
      StyledInputFrame({ theme: this.inputAppearance(), focused: this.editorFieldFocused(owner, name), controlEnabled: this.editorTextEnabled(name),
        content: (): void => { this.ExperimentInput(owner, name, label, maxLines); } }).width('100%')
      this.FieldCounter(name)
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
  @Builder
  private EditorTitleInput(owner: string) {
    EditorTextField({ value: this.title, label: this.t('标题'), placeholder: this.t('给它起个名字'), controller: this.titleController,
      fontFamily: this.fontFamily || 'HarmonyOS Sans', ink: this.ink(), muted: this.muted(), accent: this.accent(),
      editingEnabled: this.editorTextEnabled('title'), hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
      onKeyDown: (event: KeyEvent): boolean => this.pasteFromKeyboard(owner, 'title', event),
      onReady: (): void => this.focusFreshEditorTitle(owner),
      onText: (value: string, preview?: PreviewText): void => this.leaseTextChanged(owner, 'title', value, preview),
      onRange: (start: number, end: number): void => this.leaseSelectionChanged(owner, 'title', start, end),
      onFieldFocus: (focused: boolean, restore?: RestoreDocumentSelection): void =>
        this.leaseFocusChanged(owner, 'title', focused, restore),
      onUncaptured: (event: string): void => this.leaseUncaptured(owner, 'title', event) })
  }
  @Builder
  private EditorTitleField(owner: string) {
    Column({ space: 4 }) {
      StyledInputFrame({ theme: this.inputAppearance(), focused: this.editorFieldFocused(owner, 'title'),
        errorColor: this.editorTitleErrorColor(owner), controlEnabled: this.editorTextEnabled('title'),
        content: (): void => { this.EditorTitleInput(owner); } }).width('100%')
      Row({ space: 8 }) {
        if (this.editorTitleErrorColor(owner)) {
          Text(this.t('先写下你的想法吧')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12)
            .fontColor(this.editorTitleErrorColor(owner)).layoutWeight(1).id('editor-title-error')
        } else { Blank().layoutWeight(1) }
        Text(this.fieldCountLabel('title')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(10)
          .fontColor(this.muted()).id('field-count:title')
      }.width('100%').alignItems(VerticalAlign.Top).padding({ left: 16, right: 16 })
    }.width('100%')
  }
  @Builder
  private RecoveredTaskInput(owner: string) {
    Column({ space: 8 }) {
      if (this.hasRecoveredTaskInput()) {
        Text(this.recoveredTaskHint()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).lineHeight(20)
          .fontColor(this.ink()).width('100%').id('editor-recovered-task-hint')
      }
      TaskAddInput({ fieldId: 'draft-todos', controller: this.taskController, theme: this.inputAppearance(),
        value: this.taskText, label: this.t('待办内容'), fontFamily: this.fontFamily || 'HarmonyOS Sans',
        ink: this.ink(), muted: this.muted(), controlEnabled: this.editorTextEnabled('todos'),
        hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
        tabOrder: { forward: this.canAddEditorTask(owner) ? 'editor-task-add' : 'editor-keep-draft' },
        onKeyDown: (event: KeyEvent): boolean => this.pasteFromKeyboard(owner, 'todos', event),
        onInput: (text: string, preview?: PreviewText): void => {
          if (this.hasRecoveredTaskInput() || this.editorFieldFocused(owner, 'todos')) {
            this.leaseTextChanged(owner, 'todos', text, preview);
          }
        },
        onRange: (start: number, end: number): void => this.leaseSelectionChanged(owner, 'todos', start, end),
        onFieldFocus: (focused: boolean): void => {
          if (focused && !this.hasRecoveredTaskInput()) { return; }
          this.leaseFocusChanged(owner, 'todos', focused);
          if (!focused && this.ownsEditorView(owner) && !this.hasRecoveredTaskInput() && this.lastDraftField === 'todos') {
            this.lastDraftField = 'description';
          }
        },
        onSubmit: (): void => this.addEditorTask(owner) })
      this.FieldCounter('todos', 18)
      Button(this.t('添加待办'), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(14).height(44).fontColor(this.accent()).backgroundColor(Color.Transparent)
        .alignSelf(ItemAlign.End).id('editor-task-add').enabled(this.canAddEditorTask(owner))
        .focusBox(this.appearanceFocusBox()).nextFocus({ backward: 'draft-todos', forward: 'editor-keep-draft' })
        .onClick(() => this.addEditorTask(owner))
    }.width('100%').id('editor-recovered-task')
  }
  @Builder
  private EditorClipboardTools(owner: string) {
    Column({ space: 6 }) {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(12) } }) {
        PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Normal })
          .height(40).fontSize(13).fontColor(this.ink()).iconColor(this.ink())
          .backgroundColor(mix(this.surface(), this.accent(), this.dark ? .24 : .15))
          .padding({ left: 16, right: 16 }).borderRadius(this.round(12)).enabled(this.canPaste()).id('editor-paste')
          .onClick((_: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) { this.pasteContent(); }
            else { this.editorPasteNotice = this.t('剪贴板读取未获授权，请再次点击粘贴按钮。'); }
          })
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            this.Glyph(() => 0xe0b1, 16, () => this.accent())
            Text(this.t('导入文件')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).fontColor(this.accent())
          }
        }.height(40).padding({ left: 16, right: 16 }).backgroundColor(Color.Transparent)
          .border({ width: this.styleEdgeWidth(), color: this.line(), radius: this.round(12) })
          .enabled(this.canImportAttachment()).id('editor-import').onClick(() => this.importAttachment())
        Text(this.attachmentWorking ? this.t('正在处理附件…') : this.pasteWorking ? this.t('正在读取粘贴内容…') :
          this.t('粘贴至{target}').replace('{target}', (): string => this.t(this.pasteTargetName())))
          .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).lineHeight(18).fontColor(this.muted())
          .id('editor-clipboard-status')
      }.width('100%').id('editor-clipboard-actions')
      Text(this.t('支持 Markdown、Office 富文本与表格、截图和文件。最多 20 个附件，导入暂存区共用 64 MiB，含恢复记录。'))
        .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).lineHeight(18).fontColor(this.muted())
        .width('100%').id('editor-clipboard-support')
      if (this.editorPasteNotice && !this.pasteWorking) {
        Text(this.editorPasteNotice).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).lineHeight(19)
          .fontColor(this.accent()).width('100%').padding({ top: 4, bottom: 10 }).id('editor-paste-notice')
          .onVisibleAreaChange([0], (visible: boolean): void => this.pasteVisibilityChanged(owner, visible))
      }
      if (this.pasteWorking || this.attachmentWorking) {
        if (this.attachmentSelectionState.busy && this.attachmentSelectionState.total > 1) {
          Progress({ value: this.attachmentSelectionState.selected, total: this.attachmentSelectionState.total, type: ProgressType.Linear })
            .width('100%').height(4).color(this.accent()).backgroundColor(alpha(this.accent(), .18)).id('editor-import-bar')
        } else {
          WorkspaceQueryProgress({ accent: this.accent(), animate: this.foreground && !this.textureMotionReduced })
            .id('editor-clipboard-busy')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  EditorContents(owner: string) {
    Flex({ direction: FlexDirection.Column, alignItems: ItemAlign.Stretch }) {
      Column() {
        this.StudioHeader(0xeea9, this.t(this.selected.length > 0 ? '让想法更清晰' : '接住一个新想法'), 'editor-title',
          'editor-close', () => '关闭编辑器', () => !this.pasteWorking && !this.attachmentWorking, () => this.closeEditor(),
          'editor-soft-keyboard')
        this.StudioSubtitle('文字、表格、图片，先放在这里。让一个念头慢慢成形。')
      }.width('100%').padding({ left: 24, right: 24, top: 24 }).flexShrink(0)
      Scroll(this.editorScroller) {
        Column({ space: 16 }) {
          this.EditorTitleField(owner)
          this.EditorClipboardTools(owner)
          this.EditorAttachmentNotices()
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              this.Glyph(() => 0xf0023, 18, () => this.accent())
              Text(this.t('正文 · Markdown')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14)
                .fontWeight(600).fontColor(this.ink()).layoutWeight(1).id('editor-markdown-heading')
              Button({ type: ButtonType.Normal }) { this.Glyph(() => 0xf4a1,  19, () => this.previewBody ? this.accent() : this.muted()) }
                .width(32).height(32).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false).id('draft-preview-toggle')
                .accessibilityText(this.t(this.previewBody ? '隐藏预览' : '实时预览')).accessibilitySelected(this.previewBody)
                .bindTips(this.t(this.previewBody ? '隐藏预览' : '实时预览'))
                .enabled(!this.pasteWorking && !this.attachmentWorking)
                .onTouchIntercept((event: TouchEvent): HitTestMode => {
                  if (event.type === TouchType.Down) { this.rememberBodyPreviewPress(owner, event.source); }
                  return HitTestMode.Default;
                })
                .onTouch((event: TouchEvent): void => {
                  if (event.type === TouchType.Cancel && this.bodyPreviewPress?.owner === owner) { this.bodyPreviewPress = undefined; }
                })
                .onClick((event: ClickEvent) => this.toggleBodyPreview(owner, event.source))
            }.width('100%').constraintSize({ minHeight: 32 })
            Divider().color(this.line())
            Row({ space: this.previewBody && this.bodyPreviewCanSplit() ? 24 : 0 }) {
              Column() { this.BodyInput(owner) }.layoutWeight(1)
                .visibility(this.bodyInputVisible() ? Visibility.Visible : Visibility.None)
              if (this.previewBody) {
                Column() { this.BodyPreview() }.layoutWeight(1).padding({ top: this.bodyPreviewCanSplit() ? 12 : 0 })
              }
            }.width('100%').alignItems(VerticalAlign.Top).id(this.previewBody && this.bodyPreviewCanSplit() ? 'draft-body-split' : 'draft-body-content')
          }.padding(16).width('100%').backgroundColor(alpha(this.ink(), .025)).borderRadius(this.round(16)).border({ width: 1, color: this.line() })
          if (this.editorDraft?.scope.source_kind === 1) {
            this.CardCategoryField((): string => this.category, 'draft-category',
              (): boolean => this.editorMetadataReady(owner) && !this.busy && this.pending.length === 0,
              (index: number): void => this.chooseDraftCategory(owner, index))
          }
          if (this.editorAssets.length > 0) {
            Column({ space: 8 }) {
              Text(this.t('附件 · {count}').replace('{count}', this.editorAssets.length.toString()))
                .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent()).width('100%')
              ForEach(this.editorAssets, (asset: AssetView) => { this.AttachmentTile(asset, undefined, undefined, owner) },
                (asset: AssetView): string => JSON.stringify([owner, asset.id, asset.name, asset.kind, asset.sha256, asset.byte_length]))
            }.width('100%').id('draft-attachments')
          }
          if (this.category === '实验') {
            this.ExperimentField(owner, 'hypothesis', '想验证的假设', 4)
            this.ExperimentField(owner, 'conclusion', '观察、过程与结论', 5)
          }
          if (this.newCardTodos()) {
            EditorTodos({ ownerKey: owner, dark: this.dark, revision: this.todoInputRevision, source: this.todoInputValue, focusIntent: this.editorFocusIntent,
              editingEnabled: this.editorTextEnabled('todos') && !this.draftRestoreInput, hardwareKeyboard: this.workspaceUsesHardwareKeyboard(),
              dragViewportId: 'editor-scroll', dragEnabled: this.foreground, previewSurface: this.surface(),
              title: this.t('待办事项'), ink: this.ink(), muted: this.muted(), accent: this.accent(), surface: this.glass(),
              line: this.line(), radius: this.round(12), family: this.fontFamily || 'HarmonyOS Sans', locale: this.locale, controlInk: this.muted(),
              onCapture: (value: DraftTextValue, owner: string): number | undefined => this.ownsEditorView(owner) ? this.captureTodoRows(value, owner) : undefined,
              isCurrent: (owner: string, revision: number, value: DraftTextValue): boolean => this.ownsEditorView(owner) && this.todoRowsCurrent(owner, revision, value),
              count: async (text: string, owned: () => boolean): Promise<number> => {
                const count = await this.fieldPolicy.checkField('todos', text, owned);
                if (count.grapheme_count < 0) { throw new Error(count.error); } return count.grapheme_count;
              },
              format: (oldValue: DraftTextValue, newValue: DraftTextValue, remaining: number, owned: () => boolean) => this.inputPolicy.format('todos', oldValue, newValue, owned, remaining),
              onStatus: (status: EditorTodosStatus): void => { if (this.ownsEditorView(status.owner)) { this.todoRowsStatus(status); } },
              onUncaptured: (owner: string, _row: string, event: string): void => {
                this.leaseUncaptured(owner, 'todos', event);
              },
              onRowFocused: (owner: string, _row: string): void => {
                if (this.ownsEditorView(owner)) { this.editorFocusIntent++; this.lastDraftField = 'todos'; this.draftFocusedFields.clear(); this.draftFocusedFields.add('todos'); }
              },
              onRowKeyDown: (owner: string, event: KeyEvent, focused: () => boolean): boolean =>
                this.pasteFromKeyboard(owner, 'todos', event, focused),
              canRestorePasteFocus: (owner: string, revision: number): boolean => this.canRestoreTodoPasteFocus(owner, revision),
              onRevealRow: (owner: string, _row: string, element: string): void => { if (this.ownsEditorView(owner)) { this.revealTodoRow(owner, element); } },
              onScrollDrag: (owner: string, point: CardDragPoint): boolean =>
                this.foreground && this.ownsEditorView(owner) && this.scrollAtDragEdge(point, 'editor-scroll', this.editorScroller)
            })
          } else if (this.hasRecoveredTaskInput() || this.editorFieldFocused(owner, 'todos')) {
            this.RecoveredTaskInput(owner)
          }
          if (this.current()?.deleted && this.undoOpen(this.current()!)) {
            ForEach([this.current()!], (card: CardView) => {
              Button(this.t('撤销删除（8秒内）'), { type: ButtonType.Normal }).fontSize(11)
                .id('editor-undo-delete').fontColor(this.accent()).backgroundColor(Color.Transparent)
                .onClick(() => this.editorDeletionAction(card, owner))
                .enabled(this.builtinWritable && !this.pasteWorking && !this.attachmentWorking && !this.busy && this.pending.length === 0)
            }, (card: CardView): string => card.id + ':' + card.source)
          }
        }.padding({ left: 24, right: 24, bottom: 16 }).width('100%')
      }.height(LayoutPolicy.wrapContent).flexShrink(1).width('100%').scrollBar(BarState.Off).align(Alignment.TopStart).id('editor-scroll')
      this.EditorFooter()
    }.width('100%').height(LayoutPolicy.wrapContent).borderRadius(this.glassCorner(28, 'dialog')).clip(true)
  }

  @Builder
  private DraftWriteRecovery(owner: string, pending: string) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
      Button(this.t('检查草稿保存'), { type: ButtonType.Normal }).fontSize(12).studioAction().fontColor(this.accent())
        .backgroundColor(Color.Transparent).id('draft-write-check').enabled(this.canRecoverDraftWrite(owner, pending))
        .onClick(() => this.recoverDraftWrite('check', owner, pending))
      Button(this.t('重试草稿保存'), { type: ButtonType.Normal }).fontSize(12).studioAction().fontColor(this.accent())
        .backgroundColor(Color.Transparent).border({ width: 1, color: this.line(), radius: this.round(10) })
        .id('draft-write-retry').enabled(this.canRecoverDraftWrite(owner, pending))
        .onClick(() => this.recoverDraftWrite('retry', owner, pending))
    }.width('100%')
  }
  @Builder
  private EditorNotices() {
    Column() {
      if (this.pasteFooterVisible()) {
        Text(this.editorPasteNotice).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent())
          .padding({ left: 24, right: 24, bottom: 8 }).width('100%').id('editor-paste-footer')
      }
      if (this.inputRulesMessage.length > 0) {
        Row() {
          Text(this.inputRulesMessage).fontSize(11).fontColor(this.muted()).layoutWeight(1).id('editor-input-rule-status')
          Button('重新检查', { type: ButtonType.Normal }).fontSize(11).backgroundColor(Color.Transparent).fontColor(this.accent())
            .enabled(!this.busy && !this.draftRetiring && !this.draftWorking).onClick(() => this.retryInputRules())
        }.width('100%').padding({ left: 24, right: 24, bottom: 8 })
      }
      if (this.message.length > 0) {
        Text(this.t(this.message)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.accent())
          .padding({ left: 24, right: 24, bottom: 12 }).width('100%').id('editor-footer-message')
      }
      if (this.draftStatus.length > 0) {
        Column({ space: 6 }) {
          Text(this.t(this.draftStatus)).fontSize(10).fontColor(this.muted()).width('100%').id('draft-status')
          if (this.pendingDraftWrite && !this.rawFork && !this.businessPending()) {
            this.DraftWriteRecovery(this.editorViewOwner, this.pendingDraftWrite)
          }
        }.width('100%').padding({ left: 24, right: 24, bottom: 8 })
      }
      if (this.draftRetirementUnknown) {
        Button('核对草稿清理', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
          .enabled(!this.pasteWorking && !this.attachmentWorking && !this.draftWorking && !this.busy).onClick(() => this.retryDraftRetirement())
      }
      if (this.rawForkStatus) {
        Row() {
          Text(this.rawForkStatus).fontSize(10).fontColor(this.muted()).layoutWeight(1)
          if (this.rawForkAction && this.rawForkAction !== 'conflict') {
            Button('核对接续', { type: ButtonType.Normal }).fontSize(11).fontColor(this.accent()).backgroundColor(Color.Transparent)
              .enabled(!this.rawForkWorking && !this.busy).onClick(() => this.rawFork ? this.retryRawFork() : this.beginRawFork())
          }
        }.width('100%').padding({ left: 24, right: 24, bottom: 8 })
      }
      this.BusinessNotice()
    }.width('100%')
  }

  @Builder
  private EditorFooter() {
    Column() {
      if (this.pasteFooterVisible() || this.inputRulesMessage || this.message || this.draftStatus || this.draftRetirementUnknown ||
        this.rawForkStatus || this.businessStatus) {
        Scroll() {
          this.EditorNotices()
        }.height(LayoutPolicy.wrapContent).constraintSize({ maxHeight: 96 }).width('100%').align(Alignment.TopStart)
          .scrollBar(BarState.Auto).scrollBarColor(this.line()).id('editor-notices-scroll')
      }
      Divider().color(this.line())
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        Button(this.t('放弃草稿'), { type: ButtonType.Normal }).fontSize(10).studioAction().fontColor(this.muted()).backgroundColor(Color.Transparent)
          .enabled(this.pendingDraftWrite === undefined && !this.businessWorking && !this.businessPending() && !this.pasteWorking && !this.attachmentWorking && !this.busy && !this.draftWorking && !this.draftRetirementUnknown && this.pending.length === 0).onClick(() => this.discardDraft())
        Button(this.t('保留草稿'), { type: ButtonType.Normal }).fontSize(12).studioAction().fontColor(this.accent()).backgroundColor(Color.Transparent)
          .id('editor-keep-draft').enabled(!this.pasteWorking && !this.attachmentWorking).onClick(() => this.closeEditor(true))
        Button(this.t(this.busy ? '正在保存…' : '保存灵感'), { type: ButtonType.Normal }).fontSize(12).height(40)
          .constraintSize({ minWidth: 48 }).padding(this.studioActionPadding(22))
          .fontColor(onAccent(this.accent())).backgroundColor(this.accent()).borderRadius(this.round(10))
          .enabled(this.pendingDraftWrite === undefined && this.builtinWritable && this.ready && !this.businessWorking && !this.businessPending() && !this.pasteWorking && !this.attachmentWorking && !this.fieldValidationWorking && !this.busy && !this.draftWorking && !this.draftConflict && !this.draftCaptureIncomplete && !this.draftRetirementUnknown && this.pending.length === 0 && !this.current()?.deleted && !this.hasRecoveredTaskInput() && this.inputReadyFor(this.selected ? 'edit' : 'create')).onClick(() => this.save())
      }.padding({ left: 24, right: 24, top: 14, bottom: 14 }).width('100%').id('editor-actions')
      if (this.pending.length > 0 && !this.busy) {
        Button(this.t('使用原操作重试 / 核对')).fontSize(12).backgroundColor(this.accent()).margin({ bottom: 12 })
          .enabled(!this.pasteWorking && !this.attachmentWorking).onClick(() => this.retry())
      }
    }.width('100%').flexShrink(0)
  }
  @Builder
  private ReadOnlyNotice() {
    Row({ space: 10 }) {
      Text(this.t('内容库当前只读，请检查工作台插件以恢复编辑。')).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(13).lineHeight(20).lineBreakStrategy(LineBreakStrategy.BALANCED)
        .fontColor(this.ink()).layoutWeight(1).id('readonly-plugin-notice')
      Button(this.t('插件与服务'), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans')
        .fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent).borderRadius(this.round(11))
        .height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 40, maxWidth: '43%' })
        .padding({ left: 10, right: 10, top: 6, bottom: 6 }).id('readonly-plugin-settings')
        .enabled(!this.settingsOpen && !this.settingsTransitionBusy && !this.builtinConfiguring)
        .onClick((): void => this.openSettings('插件管理', 'readonly-plugin-settings'))
    }.padding({ left: 14, right: 6, top: 6, bottom: 6 }).width('100%').backgroundColor(this.surface()).borderRadius(this.round(14))
  }

  @Builder
  WorkspacePane() {
    Row() {
      if (this.viewportWidth >= 760) {
        CollapsiblePanel({ panelId: 'sidebar-panel', expanded: this.sidebarExpanded, animate: this.animateWorkspacePanels(),
          extent: this.viewportWidth >= 1050 ? 234 : 192, content: (): void => { this.Navigation(); } })
      }
      Column({ space: 22 }) {
        Column({ space: 12 }) {
          this.Header()
          if (!this.builtinWritable && this.ready && !this.builtinConfiguring) { this.ReadOnlyNotice() }
        }.width('100%')
        if (!this.editorOpen && !this.detailId) { this.FileOpenNotice() }
        Row() {
          this.Workspace()
          if (this.viewportWidth >= 1050) {
            CollapsiblePanel({ panelId: 'settings-side-panel', expanded: this.showAppearance,
              animate: this.animateWorkspacePanels(), extent: this.sidePanelWidth(),
              content: (): void => { this.WorkspaceSidePanel(); } })
          }
        }.layoutWeight(1).width('100%').alignItems(VerticalAlign.Top)
      }.layoutWeight(1).height('100%')
    }.padding(this.viewportWidth >= 1050 ? 24 : 12).width('100%').height('100%')
  }

  private sidePanelWidth(): number {
    return this.codexFace ? Math.min(480, Math.max(330, this.viewportWidth * .31)) : 276;
  }

  @Builder
  WorkspaceSidePanel() {
    Blank().width(24).flexGrow(0)
    Stack() {
      WorkspaceSideFaces({ codex: this.codexFace, animate: this.animateWorkspacePanels(),
        appearance: (): void => { this.WorkspaceAppearancePanel(); },
        assistant: (): void => { this.WorkspaceCodexPanel(); } })
      if (this.codexDropHovered) {
        Stack() {
          Text(this.t('松开以引用卡片')).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent())
            .padding({ left: 14, right: 14, top: 8, bottom: 8 }).borderRadius(18).backgroundColor(this.surface())
        }.width('100%').height('100%').borderRadius(18).border({ width: 2, color: this.accent() })
          .hitTestBehavior(HitTestMode.None).id('codex-drop-hint')
      }
    }.width(this.sidePanelWidth() - 24).height('100%').id('codex-drop-target')
      .onDragEnter((event: DragEvent, extra?: string): void => this.hoverCodexDrop(event, extra))
      .onDragMove((event: DragEvent, extra?: string): void => this.hoverCodexDrop(event, extra))
      .onDragLeave((): void => { this.codexDropHovered = false; })
      .onDrop((event: DragEvent, extra?: string): void => this.dropCodexCard(event, extra))
      .onDisAppear((): void => { this.codexDropHovered = false; })
  }

  @Builder
  WorkspaceAppearancePanel() {
    Scroll() {
      Column({ space: 20 }) {
        this.Appearance()
        this.PluginSettingsLink(false)
        this.DailyPanel()
        if (!this.textureVideoView.audible) { this.MusicPanelSurface() }
        this.Quote()
      }
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.TopStart).id('workspace-appearance-scroll')
  }
  @Builder
  WorkspaceCodexPanel() {
    Column() {
      if (!this.settingsPaneVisible) { this.CodexBody(this.codexWorkspace) }
    }.width('100%').height('100%').id('codex-workspace-rail')
  }
  @Builder
  CodexBody(owner?: CodexWorkspace) {
    CodexAssistant({ locale: this.locale, codeRadius: this.round(12), workspace: owner, openKeyboardOnFocus: this.viewportWidth < 1050, initial: this.codexInitial,
      ink: this.ink(), muted: this.muted(), accent: this.accent(),
      surface: this.surface(), line: this.line(), family: this.fontFamily || 'HarmonyOS Sans', inputTheme: this.inputAppearance(),
      active: this.pageAlive && this.foreground && this.ready && this.codexVisible() && !this.detailId &&
        !this.draftsOpen && !this.editorOpen && !this.attachmentPreviewOpen,
      cardListRevision: this.contentGeneration, currentCardTitle: (id: string): string | undefined => this.codexCardTitle(id),
      hasReferenceCards: this.cards.some((card: CardView): boolean => !card.deleted && !!card.source),
      findCards: (query: string): CodexReferenceChoice[] => this.codexCards(query),
      readCard: (id: string): Promise<CardView | undefined> => this.readCodexCard(id, owner),
      readAttachment: (card: CardView, asset: AssetView, offset: number, imageBudget: number): Promise<CodexAttachmentPage> =>
        this.readCodexAsset(card, asset, offset, imageBudget, owner),
      onOpenLink: (href: string): void => { this.openMarkdownLink(href, true); },
      onOpenCard: (id: string): void => {
        const card = this.cards.find((item: CardView): boolean => item.id === id && !item.deleted && !!item.source);
        if (card) { this.openDetail(card); }
      },
      onReviewDraft: (turn: CodexTurn, proposal: CodexProposal, create: boolean): Promise<void> => this.reviewCodexDraft(turn, proposal, create),
      onSetup: (): void => { this.openSettings('网络与文件访问', 'codex-connection'); },
      onLinkHandled: (nonce: string): void => { if (this.codexInitial?.nonce === nonce) { this.codexInitial = null; } },
      onClose: (): void => this.closeCodex() })
  }

  @Builder
  EditorLeaseContent(owner: string) {
    // The quick-capture lease owns an immutable publication, with no native
    // editor inputs mounted. A failed attempt reveals the same draft/writer.
    if (this.quickCapturePhase !== 'saving') { this.Editor(owner) }
  }

  @Builder
  CanvasGlass() {
    // The canvas uses the source's default window radius, independent of card style and radius.
    Stack() {
      if (this.canvasBackground !== '透明') {
        Rect().width('100%').height('100%').fill(Color.Transparent).backdropBlur(this.backdropRadius(5))
          .linearGradient(this.materialGradient(undefined, '液体玻璃')).hitTestBehavior(HitTestMode.None)
      }
      GlassRim({ dark: this.dark, radius: canvasLiquidRadius })
    }.width('100%').height('100%').borderRadius(canvasLiquidRadius).clip(true).hitTestBehavior(HitTestMode.None)
  }

  @Builder
  TextureLinkContents() {
    Scroll() {
      Column() {
        this.StudioHeader(0xe157, this.t('从外面带一点灵感'), 'texture-link-title', 'texture-link-close',
          () => '关闭', () => true, () => this.closeTextureLink())
        this.StudioSubtitle('粘贴图片、GIF 或视频的 HTTP / HTTPS 直链。网页分享链接需要先找到原始媒体地址。')
        TextureLinkDialog({ locale: this.locale, fontFamily: this.fontFamily, ink: this.ink(), muted: this.muted(),
          accent: this.accent(), line: this.line(), fieldFill: alpha(this.surface(), .13), radius: this.round(13),
          onCancel: (): void => this.closeTextureLink(),
          onApply: (source: OnlineTextureSource): void => this.applyTextureLink(source) })
      }.width('100%').padding(24)
    }.height('auto').width(this.studioDialogWidth(460)).scrollBar(BarState.Off)
      .constraintSize({ maxHeight: this.studioDialogHeight() })
      .studioSurface().overlay(this.Rim('', 28, 'texture-link-surface'))
      .onAreaChange((_, area: Area) => this.rememberSurface('texture-link-surface', 28, area)).id('texture-link-surface')
  }

  @Builder
  StudioEditorBody() {
    if (this.editorViewVisible) {
      ForEach([this.editorViewOwner], (owner: string) => {
        EditorViewLease({ owner: owner, content: (lease: string): void => { this.EditorLeaseContent(lease); },
          onMounted: (lease: string): void => this.editorLeaseMounted(lease),
          onRevoked: (lease: string): void => this.editorLeaseRevoked(lease) })
      }, (owner: string): string => owner)
    }
    if (this.quickCapturePhase === 'saving') {
      Text(this.t('正在保存…')).fontSize(12).fontColor(this.ink()).padding(14).backgroundColor(this.surface())
        .borderRadius(this.round(12)).id('quick-capture-progress')
    } else if (!this.editorViewVisible) {
      Column({ space: 12 }) {
        Text(this.draftRetirementUnknown ? '草稿清理尚未确认，原操作已保留。' : '正在确认编辑器关闭边界…').fontColor(this.ink())
        if (this.draftRetirementUnknown) {
          Button('核对草稿清理').enabled(!this.draftWorking && !this.busy).onClick(() => this.retryDraftRetirement())
        }
        if (this.businessHandoff) {
          Text(this.businessStatus).fontSize(12).fontColor(this.muted())
          Button('核对原保存后关闭').enabled(!this.businessWorking && !this.busy)
            .onClick(() => this.reconcileBusinessHandoff()).id('business-detached-reconcile')
        }
      }.padding(24).backgroundColor(this.surface()).borderRadius(this.round(20))
    }
  }

  @Builder
  StudioDetailBody() {
    ForEach(this.cards.filter((c: CardView): boolean => c.id === this.detailId), (c: CardView) => {
      this.Detail(c)
    }, (c: CardView): string => c.id + ':' + c.revision)
  }

  build() {
    WithTheme({ theme: { colors: { interactiveFocus: this.accent() } } }) {
      this.StudioRoot()
    }
  }

  private artworkDuration(): number {
    // A refraction snapshot must sample the settled source, not a partly
    // faded canvas. The media surface keeps its own playback lifecycle.
    return this.ready && this.liquidMotionEnabled() && !this.canvasLiquid && !this.colorCompass ? 360 : 0;
  }
  @Builder
  private CanvasArtwork() {
    if (this.themePalette() && (this.canvasBackground === '默认' || this.themeOverridesMaterials())) {
      Rect().width('100%').height('100%').fill(Color.Transparent).linearGradient({ direction: GradientDirection.RightBottom,
        colors: [[this.baseColor(), 0], [mix(this.baseColor(), this.themePalette()?.secondary ?? this.accent(), .05), 1]] })
        .hitTestBehavior(HitTestMode.None).id('theme-plugin-canvas')
        .transition(TransitionEffect.opacity(0).animation({ duration: this.artworkDuration(), curve: Curve.Linear }))
    } else if (this.canvasBackground === '默认') {
      AmbientBackdrop({ dark: this.dark, clear: this.modeFor() === '超透',
        themeColor: this.themePalette()?.accent ?? (this.compassPreviewFor('theme') || this.themeColor),
        toneGray: this.theme === '自定义' ? this.toneGray : undefined, accent: this.accent() })
        .transition(TransitionEffect.opacity(0).animation({ duration: this.artworkDuration(), curve: Curve.Linear }))
    }
    if (!this.themeOverridesMaterials() && this.canvasBackground === '纹理') {
      PaperBackdrop({ dark: this.dark, ink: this.ink() })
        .transition(TransitionEffect.opacity(0).animation({ duration: this.artworkDuration(), curve: Curve.Linear }))
      if (this.textureCanvas) {
        ForEach([this.textureCanvas], (view: ResolvedTexture) => {
          TextureBackdrop({ uri: view.uri, kind: view.kind, online: view.online, token: view.token,
            playing: this.textureShouldPlay(),
            frame: this.textureVideoView.token === view.token && this.textureVideoView.frame,
            videoRatio: this.textureVideoView.token === view.token ? this.textureVideoView.aspectRatio : 0,
            onSurface: (id: string): void => this.textureVideo?.setSurface(view.token, id),
            onSurfaceLost: (id: string): void => this.textureVideo?.clearSurface(view.token, id),
            onImageReady: (token: number): void => {
              if (this.textureCanvas?.token === token) { this.textureImageReady = token; }
            },
            onGifFrame: (token: number): void => {
              if (this.textureCanvas?.token !== token) { return; }
              if (this.textureImageReady !== token) { this.textureImageReady = token; }
              this.refractionMotion.frameChanged();
            },
            onFailure: (): void => this.texturePlaybackFailed(view.token) })
        }, (view: ResolvedTexture): string => view.token.toString())
      }
    }
  }

  @Builder
  private StudioUnderlay() {
    Stack() {
      CanvasBackdrop({ sampleKey: this.canvasRefractionKey(), fill: this.canvasBackgroundColorValue(),
        fillDuration: this.artworkDuration(), motion: this.refractionMotion,
        content: (): void => { this.CanvasArtwork(); } })
      if (!this.themeOverridesMaterials() && this.canvasBackground === '透明') {
        Rect().width('100%').height('100%').fill(Color.Transparent).backgroundColor(alpha(this.canvasTint(), this.canvasOpacity / 100))
          .animation({ duration: this.studioDialogsAnimate() ? 280 : 0 }).backdropBlur(this.canvasBlur)
          .hitTestBehavior(HitTestMode.None).id('transparent-canvas-tint')
      }
      if (!this.themeOverridesMaterials() && this.canvasLiquid) { this.CanvasGlass() }
      if (this.ready) {
        SettingsPageTransition({ showSettings: this.settingsOpen, animate: this.foreground && !this.textureMotionReduced,
          crossfade: this.settingsDirectEntry,
          focusEnabled: this.topStudioDialog() === '',
          workspace: (): void => { this.WorkspacePane(); },
          settings: (): void => { this.SettingsNavigation(); },
          onPaneChanged: (settingsVisible: boolean): void => { this.settingsPaneChanged(settingsVisible); },
          onFocusAvailable: (): void => { this.restorePaneFocus(); },
          onSwitching: (busy: boolean): void => { this.settingsTransitionBusy = busy; } })
      } else {
        Column() {
          Scroll() {
            Column({ space: 12 }) {
              this.Glyph(() => 0xf034d, 36, () => this.accent())
              Text(this.busy ? 'Morrow' : this.t('重新打开工作台'))
                .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(24).fontWeight(600).fontColor(this.ink())
              if (this.busy) {
                Text(this.locale.startsWith('zh') ? '正在打开工作区…' : 'Opening the workbench…')
                  .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(13).lineHeight(21).fontColor(this.muted())
              } else {
                LibraryProtection({ startup: true, startupMessage: this.message, foreground: this.foreground, locale: this.locale,
                  ink: this.ink(), muted: this.muted(), accent: this.accent(),
                  line: this.line(), edgeWidth: this.styleEdgeWidth(), controlRadius: this.round(12),
                  fontFamily: this.fontFamily || 'HarmonyOS Sans', onRetry: (): void => { this.start(); } })
              }
            }.alignItems(HorizontalAlign.Start).width('100%').padding(28)
              .backgroundColor(this.dark ? '#E5383348' : '#E5FFFFFF').borderRadius(28)
          }.width('90%').constraintSize({ maxWidth: 440, maxHeight: '92%' }).scrollBar(BarState.Off)
        }.justifyContent(FlexAlign.Center).width('100%').height('100%')
          .backgroundColor(this.dark ? '#242132' : '#F5F4FA').id('library-startup')
      }
    }.width('100%').height('100%').id(dialogRefractionSourceId)
  }

  @Builder
  private ProjectMoveFeedback(move: ProjectMove) {
    Text(this.t('「{title}」已放入小项目').replace('{title}', (): string => move.title || this.t('还没起名字的想法')))
      .fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.ink()).layoutWeight(1)
      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).id('workspace-project-moved')
    Button(this.t('查看'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent())
      .backgroundColor(Color.Transparent).studioAction().id('workspace-project-view')
      .onClick((): void => this.viewMovedProject(move))
    Button('×', { type: ButtonType.Normal }).fontSize(18).fontColor(this.muted()).backgroundColor(Color.Transparent)
      .padding(0).width(40).height(40).accessibilityText(this.t('关闭')).id('workspace-status-dismiss')
      .onClick((): void => { if (this.projectMoveVisible(move)) { this.clearProjectMove(); } })
  }
  @Builder
  private WorkspaceNoticeContent(assistant: boolean) {
    Scroll() {
      Text(this.workspaceNoticeText()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11)
        .lineHeight(18).fontColor(this.ink()).width('100%').wordBreak(WordBreak.BREAK_WORD)
    }.layoutWeight(1).height(LayoutPolicy.wrapContent).constraintSize({ maxHeight: assistant ? 54 : 72 })
      .align(Alignment.TopStart).scrollBar(BarState.Auto)
    if (this.pending) {
      this.WorkspaceReconcile(this.pending, assistant)
    } else {
      if (!assistant && this.deleteNotice && !this.message) { this.UndoDeleteButton(this.deleteNotice) }
      Button('×', { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(18)
        .fontColor(this.muted()).backgroundColor(Color.Transparent).padding(0).width(40).height(40)
        .accessibilityText(this.t('关闭')).id('workspace-status-dismiss')
        .onClick(() => {
          if (this.pending) { return; }
          if (this.message) { this.message = ''; }
          else { this.clearDeleteNotice(); }
        })
    }
  }

  private assistantReceiptVisible(): boolean {
    // Keep the assistant's input area free of the floating workspace notice.
    // A definite refusal after reconciliation must remain readable and dismissible.
    return this.ready && this.settingsPaneVisible && this.settingsOpen && this.settingsPage === '设置' &&
      this.codexFace && !this.detailId && !this.editorOpen && !this.draftsOpen &&
      (!!this.pending || this.message.startsWith('未提交：'));
  }
  private workspaceNoticeText(): string {
    if (this.pending) {
      return this.detailReceiptText() || this.t('操作结果尚未确认。请核对原记录，不要重复操作。');
    }
    return this.t(this.message) || this.t('已删除「{title}」').replace('{title}',
      (): string => this.deleteNotice?.title || this.t('还没起名字的想法'));
  }
  private canReconcileWorkspace(original: string, assistant: boolean): boolean {
    if (!original || this.pending !== original || this.busy || this.settingsTransitionBusy || this.selectFieldMenu ||
      this.keyboardMenuAnchor || !this.foregroundSurfaceAvailable()) { return false; }
    return assistant ? this.assistantReceiptVisible() : !(this.settingsPaneVisible && this.codexFace);
  }
  @Builder
  private WorkspaceReconcile(original: string, assistant: boolean) {
    Button(this.t('核对')).fontSize(11).backgroundColor(this.accent()).id('workspace-status-reconcile')
      .accessibilityDescription(this.workspaceNoticeText()).enabled(this.canReconcileWorkspace(original, assistant))
      .onClick((): void => { if (this.canReconcileWorkspace(original, assistant)) { this.retry(); } })
  }

  @Builder
  private StudioPrimaryScene() {
    Stack() {
      this.StudioUnderlay()
      if (this.draftsOpen) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'drafts',
          focusEnabled: this.topStudioDialog() === 'drafts',
          refractionKey: this.dialogRefractionKey(), refractionTarget: this.draftRefractionTarget(),
          refractionRadius: this.glassCorner(this.draftRefractionTarget() === 'draft-list-panel' ? 24 : 28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Primary),
          dimColor: this.studioBarrierColor(), content: (): void => { this.DraftsSurface(); },
          onDismiss: (): void => { this.closeDrafts(); },
          onExitComplete: (): void => { this.finishStudioExit('drafts'); } }).id('draft-list-dialog')
      } else if (this.editorOpen) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate() && this.quickCapturePhase !== 'saving',
          closing: this.studioClosing === 'editor',
          focusEnabled: this.topStudioDialog() === 'editor',
          dimColor: this.quickCapturePhase === 'saving' ? '#00000000' : this.studioBarrierColor(),
          refractionKey: this.quickCapturePhase === 'saving' ? '' : this.dialogRefractionKey(),
          refractionTarget: 'studio-editor', refractionRadius: this.glassCorner(28, 'dialog'), refractionLight: this.dialogOptics,
          refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Primary),
          content: (): void => { this.StudioEditorBody(); },
          onDismiss: (): void => { this.closeEditor(); },
          onExitComplete: (): void => { this.finishStudioExit('editor'); } })
      } else if (this.detailId) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'detail',
          focusEnabled: this.topStudioDialog() === 'detail',
          refractionKey: this.dialogRefractionKey(), refractionTarget: 'card-detail',
          refractionRadius: this.glassCorner(28, 'dialog'), refractionLight: this.dialogOptics,
          refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Primary),
          dimColor: this.studioBarrierColor(), content: (): void => { this.StudioDetailBody(); },
          onDismiss: (): void => { this.closeDetail(); },
          onExitComplete: (): void => { this.finishStudioExit('detail'); } })
      } else if (this.ready && !(this.settingsPaneVisible && this.codexFace) &&
        (this.message.length > 0 || this.deleteNotice || (this.pending && !this.busy) ||
          (this.projectNotice && this.projectMoveVisible(this.projectNotice)))) {
        Row({ space: 8 }) {
          if (this.projectNotice && this.projectMoveVisible(this.projectNotice)) {
            this.ProjectMoveFeedback(this.projectNotice)
          } else {
            this.WorkspaceNoticeContent(false)
          }
        }.padding(14).width('90%').backgroundColor(this.dark ? '#F5292634' : '#F5FFFFFF').borderRadius(this.round(12))
          .focusable(this.topStudioDialog() === '')
          .border({ width: this.styleEdgeWidth(), color: this.line() }).position({ x: '5%', y: Math.max(0, this.viewportHeight - 124) })
          .id('workspace-status-notice')
      }
    }.width('100%').height('100%').id('studio-primary-scene')
  }

  // Each sampling source ends immediately below the dialog that reads it.
  @Builder
  private StudioTaskScene() {
    Stack() {
      this.StudioPrimaryScene()
      if (this.activeTaskRenameToken()) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), focusEnabled: this.topStudioDialog() === 'task-rename',
          refractionKey: this.dialogRefractionKey(StudioDialogStage.TaskRename),
          refractionTarget: 'task-rename-panel',
          refractionSource: 'studio-primary-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.TaskRename),
          dimColor: this.studioBarrierColor(), content: (): void => { this.TaskRenameDialogContent(); },
          onDismiss: (): void => this.cancelTaskRename() }).id('task-rename-dialog')
      }
      if (this.taskConfirmation) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'task-confirmation',
          focusEnabled: this.topStudioDialog() === 'task-confirmation', dimColor: '#8A000000',
          content: (): void => { this.TaskConfirmationDialogContent(); },
          onDismiss: (): void => this.finishTaskConfirmation(this.taskConfirmation, false),
          onExitComplete: (): void => this.finishStudioExit('task-confirmation') }).id('task-confirmation-dialog')
      }
    }.width('100%').height('100%').id('studio-task-scene')
  }

  @Builder
  private StudioAttachmentScene() {
    Stack() {
      this.StudioTaskScene()
      if (this.attachmentPreviewOpen) {
        StudioDialogLayer({ animate: !this.mediaFullscreen && this.studioDialogsAnimate(),
          closing: this.attachmentPreviewExiting(),
          focusEnabled: this.topStudioDialog() === 'attachment',
          refractionKey: this.mediaFullscreen ? '' : this.dialogRefractionKey(StudioDialogStage.Attachment),
          refractionTarget: 'attachment-preview-panel',
          refractionSource: 'studio-task-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Attachment),
          dimColor: this.mediaFullscreen ? '#FF000000' : this.studioBarrierColor(),
          content: (): void => { this.AttachmentPreviewPanel(); },
          onDismiss: (): void => {
            if (this.mediaFullscreen) { this.exitMediaFullscreen(); }
            else { this.requestAttachmentPreviewClose(); }
          },
          onExitComplete: (): void => { this.finishStudioExit('attachment'); } }).id('attachment-preview-dialog')
      }
    }.width('100%').height('100%').id('studio-attachment-scene')
  }

  @Builder
  private StudioImportScene() {
    Stack() {
      this.StudioAttachmentScene()
      if (this.importDecisionOpen) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'import-decisions',
          focusEnabled: this.topStudioDialog() === 'import-decisions',
          refractionKey: this.dialogRefractionKey(StudioDialogStage.ImportDecisions),
          refractionTarget: 'import-decisions-panel',
          refractionSource: 'studio-attachment-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.ImportDecisions),
          dimColor: this.studioBarrierColor(), content: (): void => { this.ImportDecisionPanel(); },
          onDismiss: (): void => { this.closeImportDecisions(); },
          onExitComplete: (): void => { this.finishStudioExit('import-decisions'); } }).id('import-decisions-dialog')
      }
    }.width('100%').height('100%').id('studio-import-scene')
  }

  @Builder
  private StudioLyricsScene() {
    Stack() {
      this.StudioImportScene()
      if (this.musicView.lyricsOpen) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'lyrics',
          focusEnabled: this.topStudioDialog() === 'lyrics',
          refractionKey: this.dialogRefractionKey(StudioDialogStage.Lyrics),
          refractionTarget: 'music-lyrics-panel',
          refractionSource: 'studio-import-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Lyrics),
          dimColor: this.studioBarrierColor(), content: (): void => { this.MusicLyricsPanel('music-lyrics-panel'); },
          onDismiss: (): void => { this.requestMusicLyricsClose(); },
          onExitComplete: (): void => { this.finishStudioExit('lyrics'); } }).id('music-lyrics-dialog')
      }
    }.width('100%').height('100%').id('studio-lyrics-scene')
  }

  @Builder
  private StudioLyricsSearchScene() {
    Stack() {
      this.StudioLyricsScene()
      if (this.musicView.lyricsSearch || this.lyricsSearchExitView) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'lyrics-search',
          focusEnabled: this.topStudioDialog() === 'lyrics-search',
          refractionKey: this.dialogRefractionKey(StudioDialogStage.LyricsSearch),
          refractionTarget: 'music-lyrics-search-panel',
          refractionSource: 'studio-lyrics-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.LyricsSearch),
          dimColor: this.studioBarrierColor(), content: (): void => { this.MusicLyricsPanel('music-lyrics-search-panel'); },
          onDismiss: (): void => { this.requestMusicLyricsSearchClose(); },
          onExitComplete: (): void => { this.finishStudioExit('lyrics-search'); } }).id('music-lyrics-search-dialog')
      }
    }.width('100%').height('100%').id('studio-lyrics-search-scene')
  }

  @Builder
  private StudioTextureScene() {
    Stack() {
      this.StudioLyricsSearchScene()
      if (this.textureLinkOpen) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'texture',
          focusEnabled: this.topStudioDialog() === 'texture',
          refractionKey: this.dialogRefractionKey(StudioDialogStage.Texture),
          refractionTarget: 'texture-link-surface',
          refractionSource: 'studio-lyrics-search-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          onRefractionChanged: (): void => this.dialogRefractionChanged(StudioDialogStage.Texture),
          dimColor: this.studioBarrierColor(), content: (): void => { this.TextureLinkContents(); },
          onDismiss: (): void => { this.closeTextureLink(); },
          onExitComplete: (): void => { this.finishStudioExit('texture'); } }).id('texture-link-dialog')
      }
    }.width('100%').height('100%').id('studio-texture-scene')
  }

  @Builder
  private StudioRoot() {
    Stack() {
      this.StudioTextureScene()
      if (this.colorCompass) {
        StudioDialogLayer({ animate: this.studioDialogsAnimate(), closing: this.studioClosing === 'color-compass',
          focusEnabled: this.topStudioDialog() === 'color-compass', dimColor: this.studioBarrierColor(),
          refractionKey: this.dialogRefractionKey(StudioDialogStage.ColorCompass),
          refractionTarget: 'color-compass-panel',
          refractionSource: 'studio-texture-scene', refractionRadius: this.glassCorner(28, 'dialog'),
          refractionLight: this.dialogOptics, refractionMotion: this.refractionMotion,
          content: (): void => { this.ColorCompassPanel(); }, onDismiss: (): void => { this.closeColorCompass(); },
          onExitComplete: (): void => { this.finishStudioExit('color-compass'); } }).id('color-compass-dialog')
      }
    }.width('100%').height('100%')
      .keyboardShortcut(FunctionKey.ESC, [], () => this.escapeForegroundFromShortcut())
      .onAreaChange((_, area: Area) => {
        this.viewportWidth = Number(area.width);
        this.viewportHeight = Number(area.height);
        this.dismissHiddenBodyFocus();
        if (this.textureLinkOpen && !this.textureRouteOpen()) { this.textureLinkOpen = false; }
      })
  }
  @Builder
  MusicLyricsHeader(title: string, subtitle: string, search: boolean) {
    this.StudioHeader(0xeea9, title, search ? 'music-lyrics-search-title' : 'music-lyrics-title',
      search ? 'music-lyrics-search-header-close' : 'music-lyrics-header-close', () => '关闭', () => !this.studioClosing,
      () => { if (search) { this.requestMusicLyricsSearchClose(); } else { this.requestMusicLyricsClose(); } })
    this.StudioSubtitle(subtitle)
  }
  @Builder
  MusicLyricsPanel(panelId: string) {
    Stack() {
      Column() {
        if (panelId === 'music-lyrics-search-panel') {
          this.MusicLyricsHeader(this.t('查找歌词'), '按歌名和歌手查询 LRCLIB，选择对应版本。', true)
          MusicLyricsSearchDialog({ view: this.lyricsSearchExitView ?? this.musicView.lyricsSearch ?? this.inactiveLyricsSearch,
            fontFamily: this.fontFamily,
            locale: this.locale, ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(),
            inputTheme: this.inputAppearance(), bodyHeight: this.lyricsDialogBodyHeight(),
            onSearch: (title: string, artist: string): void => { this.searchMusicLyrics(title, artist); },
            onChoose: (id: string): void => {
              if (!this.studioClosing) { this.musicAction('lyrics_search_apply', id); }
            },
            onClose: (): void => { this.requestMusicLyricsSearchClose(); } })
        } else {
          LyricsDialogContent({ view: this.musicView, fontFamily: this.fontFamily, locale: this.locale,
            ink: this.ink(), muted: this.muted(), accent: this.accent(), line: this.line(), bodyHeight: this.lyricsDialogBodyHeight(),
            header: (title: string, subtitle: string): void => { this.MusicLyricsHeader(title, subtitle, false); },
            onClose: (): void => { this.requestMusicLyricsClose(); } })
        }
      }.padding(24).width(this.studioDialogWidth(460)).constraintSize({ maxHeight: this.studioDialogHeight() })
        .studioSurface().overlay(this.Rim('', 28, panelId)).onClick((): void => {})
        .onAreaChange((_, area: Area) => this.rememberSurface(panelId, 28, area)).id(panelId)
    }
  }
}
