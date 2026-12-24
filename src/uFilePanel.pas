unit uFilePanel;

interface

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, Winapi.ActiveX, Vcl.Graphics,
  {$ENDIF}
  System.IOUtils, System.SysUtils, System.Classes, System.Types, System.UITypes,
  System.Generics.Collections, System.Math, System.Math.Vectors, System.Masks, System.StrUtils,
  System.Rtti, System.SyncObjs, System.Messaging,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Objects, FMX.Layouts,
  FMX.StdCtrls, FMX.Graphics, FMX.Ani, FMX.Surfaces, FMX.Platform,
  FMX.TextLayout, FMX.Effects, FMX.ListBox,
  uFileModel, uThemeManager, uThumbCache, uIconCache, uMetaCache, uFolderSize,
  uAppSettings, UCoreEngine,
  uCustomScrollbar, uCustomTabs, uFluentChrome, uFluentEdit, uFilePreview,
  FileSelectionManager, uFileOps,
  uDirWatcher, uDriveBar, uNetworkPanel, uNetworkVfs, uLang, uLangBind
  {$IFDEF MSWINDOWS}, uWinFileDrag, uWinShellMenu, uClipboardImage, FMX.Platform.Win{$ENDIF};

procedure OpenFileWithDefaultApp(const APath: string);
procedure NotifyPreviewSaved(Sender: TObject);

type
  TFileDragDropHook = reference to function(const AScreen: TPointF;
    const APaths: TArray<string>): Boolean;

procedure RegisterFileDragDropHook(const AHook: TFileDragDropHook);
function FileDragIsActive: Boolean;
function PeekFileDragPaths: TArray<string>;

type
  TFilePanel = class;

  TQuickViewEvent = procedure(Sender: TObject; const APath: string) of object;
  TStatusViewEvent = procedure(Sender: TObject; AMode: TPanelViewMode) of object;
  TPathChangedEvent = procedure(Sender: TObject; const APath: string) of object;
  TRecycleActEvent = procedure(Sender: TObject; AEmpty: Boolean) of object;
  TPinDockEvent = procedure(Sender: TObject; const APath: string) of object;
  TPanelCopyMoveEvent = procedure(Sender: TObject; const ADest: string;
    const ASources: TArray<string>; AMove: Boolean; ASourcePanel: TFilePanel) of object;

  TDateColMode = (dcmHidden, dcmShort, dcmMed, dcmFull);

  TFileTab = record
    Path: string;
    ContainerLayout: TLayout;
    ScrollBox: TVertScrollBox;
    BgRect: TRectangle;
    PaintBox: TPaintBox;
    LastVisitedPath: string;
    History: TArray<string>;
    HistoryIndex: Integer;
    Scrollbar: TCustomFileScrollbar;
    Entries: uFileModel.TFileEntryList;
    SelectedIndices: TList<Integer>;
    AnchorIndex: Integer;
    ViewMode: TPanelViewMode;
    ZoomDetails: Integer;
    ZoomTiles: Integer;
    SortField: TSortField;
    SortAsc: Boolean;
    CursorIndex: Integer;
    CursorPath: string;
    Loaded: Boolean;
    Stale: Boolean;
    BranchView: Boolean;
    SearchView: Boolean;
    Watcher: TDirWatcher;
    Loading: Boolean;
    LoadQueued: Boolean;
    LoadGen: Integer;
    LoadTick: Cardinal;
    LoadSeen: Integer;
    LoadSeenWatch: Integer;
    Partial: Boolean;
    AutoRetryUsed: Boolean;
    LoadError: string;
    LoadThread: TThread;
    LoadPath: string;
    RefreshPending: Boolean;
    PendingSelect: string;
    PendingKeepSel: Boolean;
    { Очередь чтения не должна подменять «не хранить выделение» на True. }
    QueuedKeep: Boolean;
    PendingHoldScroll: Boolean;
    Offline: Boolean;
    WaitShared: Boolean;
    KeepLive: Boolean;
    { Обновление каталога наблюдателем: не прокручивать к курсору. }
    HoldScroll: Boolean;
    { Старт: корзина вже дочитана, LoadActiveTab не відкриває її вдруге. }
    StartupPrimed: Boolean;
    { Вже врахована у лічильнику стартових потоків корзини. }
    StartupAccounted: Boolean;
  end;

  TFilePanel = class(TLayout, ISelectionAdapter)
  private
    FCard: TRectangle;
    FChromeStack: TLayout;
    FPathAndHeader: TRectangle;
    FTabsBar: TCustomTabsBar;
    FDriveBar: TDriveBar;
    FNet: TNetworkSession;
    FNetBack: string;
    FLogonHold: Boolean;
    FSettings: TAppSettings;
    FNetBar: TRectangle;
    FNetSubnet: TFluentEdit;
    FNetAdd: TFluentEdit;
    FNetScan: TFluentButton;
    FNetStop: TFluentButton;
    FNetHistMenu: TFluentPopupMenu;
    FNetHistPath: string;
    FNetActPath: string;
    FNetActAddr: string;
    FNetActAlso: string;
    FNetActIp: string;
    FNetActName: string;
    FNetActMac: string;
    FNetActUnc: string;
    FNetActPage: string;
    FNetActDock: string;
    FNetActLetter: string;
    FNetActRestore: Boolean;
    FPendingNetHistMenu: Boolean;
    FTopBar: TRectangle;
    FBtnBack: TFluentButton;
    FBtnForward: TFluentButton;
    FHistorySilent: Boolean;
    FArcProbeGen: Integer;
    FCrumbsBox: THorzScrollBox;
    FCrumbsHost: TLayout;
    FPathEdit: TFluentEdit;
    FCrumbPaths: TStringList;
    FCrumbNames: TStringList;
    FCrumbEllipsis: TControl;
    FCrumbHideFrom: Integer;
    FCrumbHideTo: Integer;
    FCrumbKey: string;
    FCrumbContentW: Single;
    FCrumbBusy: Boolean;
    FCrumbMenu: TPopup;
    FCrumbMenuTimer: TTimer;
    FCrumbMenuAway: Integer;
    FCrumbHoverIdx: Integer;
    FEndingPathEdit: Boolean;
    FLongClickTimer: TTimer;
    FDragPollTimer: TTimer;
    FSelectScrollTimer: TTimer;
    FLongClickArmed: Boolean;
    FLongClickBtn: TMouseButton;
    FLongClickIdx: Integer;
    FLongClickPt: TPointF;
    FPendingRightSelect: Boolean;
    FSuppressSelectUntilUp: Boolean;
    FRenameEdit: TFluentEdit;
    FRenamePath: string;
    FRenameApplying: Boolean;
    FHeaderBar: TRectangle;
    FHeaderPaint: TPaintBox;
    FHoverIndex: Integer;
    FDragReady: Boolean;
    { Жест з неактивного вікна: MouseMove після активації кнопку вже не несе. }
    FDragFromInactive: Boolean;
    FWasInactive: Boolean;
    FActivateFromInactive: Boolean;
    FSawClickSinceActivate: Boolean;
    FFormActivateTick: UInt64;
    FDragStart: TPointF;
    FDragPaths: TArray<string>;
    FBandArmed: Boolean;
    FBandActive: Boolean;
    FBandCtrl: Boolean;
    FBandPressIdx: Integer;
    FBandAnchor: TPointF;
    FBandCurrent: TPointF;
    FBandBase: TArray<Integer>;
    FPendingClick: Boolean;
    FPendingClickIdx: Integer;
    FPendingClickShift: TShiftState;
    FExplorerMouse: Boolean;
    FMarkArmed: Boolean;
    FMarkActive: Boolean;
    FMarkRemove: Boolean;
    FMarkOrigin: Integer;
    FMarkAcc: TArray<Integer>;
    FPendingExplorerMenu: Boolean;
    FMenuAnchor: TPointF;
    FMenuAnchorOn: Boolean;
    FDropHighlightIndex: Integer;
    FDropTargetHot: Boolean;
    FThumbTimer: TTimer;
    FThumbGen: Integer;
    FThumbKey: string;
    FForceThumbOrder: Boolean;
    FThumbIconKey: string;
    FThumbDirty: Boolean;
    FThumbMoveTick: UInt64;
    { Останній зсув виду — вибіг коліщатка, не смуга і не стрибок. }
    FThumbFromWheel: Boolean;
    FWarmPath: string;
    FWarmTick: UInt64;
    FWarmDone: Boolean;
    { Прогрів став, бо кеш уже повний. Скрол дозволяє ще одну спробу. }
    FWarmFull: Boolean;
    FIconGen: Integer;
    FMetaGen: Integer;
    FFolderSizeGen: Integer;
    FShowFolderSizes: Boolean;
    FManualPaths: TStringList;
    FManualSig: string;
    FManualAwait: Boolean;
    FSizePaintDue: Boolean;
    FSizeSortPending: Boolean;
    { Включение показа из окна настроек: очередь ставит следующий тик, не клик. }
    FSizeModeDirty: Boolean;
    FSizePaintTick: UInt64;
    FSizeSortTick: UInt64;
    { Кадр, для которого видимые объёмы уже заказаны. Пустой — заказать снова. }
    FSizeKey: string;
    FSizeWarmPath: string;
    { Прогрёв соседей для этого кадра больше не находит папок. }
    FSizeWarmDone: Boolean;
    FDirChangeTimer: TTimer;
    FDirChangePaths: TStringList;
    FWatchRetryTimer: TTimer;
    FWatchRetryLeft: Integer;
    FWatchArmTick: Cardinal;
    FAnimTimer: TTimer;
    FAnimBmp: TBitmap;
    FAnimKind: TPanelAnim;
    FAnimTick: Cardinal;
    FAnimEnter: Boolean;
    FAnimHold: Boolean;
    FAnimPlaying: Boolean;
    FAnimCapture: Boolean;
    FWheelTimer: TTimer;
    FWheelTarget: Single;
    FWheelVel: Single;
    FWheelApplying: Boolean;
    FTabs: TList<TFileTab>;
    FActiveTabIndex: Integer;
    FColors: TThemeColors;
    FActive: Boolean;
    FLoadWatchTimer: TTimer;
    FNetPulseTimer: TTimer;
    FNetPulseBusy: Boolean;
    FNetListTimer: TTimer;
    FScrollTick: Cardinal;
    FRetryBtn: TFluentButton;
    FParentRetryRect: TRectF;
    FRefreshPending: Boolean;
    FKeepLiveNext: Boolean;
    FHoldScrollNext: Boolean;
    FSuppressKeepFocus: Integer;
    { Пока каталог обновляется сам: не возвращать вид к курсору. }
    FLockScroll: Boolean;
    FLockScrollY: Single;
    FLockGen: Integer;
    FRestoringScroll: Boolean;
    FApplyingList: Integer;
    FPendingCursorIndex: Integer;
    FPendingRenamePath: string;
    FHistoryClearSel: Boolean;
    FKeepSelPaths: TStringList;
    FKeepSelFocus: string;
    FOnQuickView: TQuickViewEvent;
    FOnPreviewActive: TNotifyEvent;
    FOnPathChanged: TPathChangedEvent;
    FOnRecycleAct: TRecycleActEvent;
    FOnPinDock: TPinDockEvent;
    FOnActivate: TNotifyEvent;
    FOnCursorChange: TNotifyEvent;
    FOnStatusView: TStatusViewEvent;
    FOnListReady: TNotifyEvent;
    FOnStatusChrome: TNotifyEvent;
    FOnDropCopyMove: TPanelCopyMoveEvent;
    FPreview: TFilePreview;
    FDestroying: Boolean;
    FShotJob: TObject;
    FPendingShot: string;
    FDeferDirLoad: Boolean;
    FWatchEnabled: Boolean;
    FListReadyFired: Boolean;
    { Перше читання звичайної папки вийшло порожнім, поки корзина ще тримала shell. }
    FStartupEmptyRetry: Boolean;
    FShowHiddenFiles: Boolean;
    FShowDriveBar: Boolean;
    FShowDriveHome: Boolean;
    FBtnHome: TFluentButton;
    FHomePop: TPopup;
    FHomeCard: TRectangle;
    FHomeScroll: TVertScrollBox;
    FHomeBar: TCustomFileScrollbar;
    FHomeList: TLayout;
    FHomeShadow: TShadowEffect;
    FHomeClosedAt: UInt64;
    FHomeMenuGuard: Boolean;
    FNameFilter: string;
    FFilterReady: Boolean;
    FFilterMap: TList<Integer>;
    FListFontSize: Integer;
    FColFs: Single;
    FColPad: Single;
    FColGap: Single;
    FColMinName: Single;
    FColTypeW: Single;
    FColSizeW: Single;
    FColThisPCSizeW: Single;
    FColDateFullW: Single;
    FColDateMedW: Single;
    FColDateShortW: Single;
    FColLayoutW: Single;
    FColShowType: Boolean;
    FColShowSize: Boolean;
    FColTwoLine: Boolean;
    FColThisPC: Boolean;
    FColNetMode: Integer;
    FColIpW: Single;
    FColNetKindW: Single;
    FColMacW: Single;
    FColShareW: Single;
    FColDateMode: TDateColMode;
    FColMeasure: TTextLayout;
    FNameLayout: TTextLayout;
    FDriveLast: TDictionary<string, string>;

    // Менеджер выделений
    FSelectionManager: TFileSelectionManager;

    // Статус-бар и элементы управления
    FFooterPanel: TRectangle;
    FStatusText: TText;
    FBtnDetails: TRectangle;
    FBtnTiles: TRectangle;
    FBtnQuickView: TRectangle;
    FBtnBranch: TRectangle;

    // Реализация интерфейса ISelectionAdapter
    function GetItemCount: Integer;
    function IsItemSelected(AIndex: Integer): Boolean;
    procedure SetItemSelected(AIndex: Integer; ASelected: Boolean);
    function SetSelectedIndices(const AIndices: TArray<Integer>): Boolean;
    function GetItemExtension(AIndex: Integer): string;
    function GetItemName(AIndex: Integer): string;
    function IsItemDirectory(AIndex: Integer): Boolean;
    function VisualToActual(AIndex: Integer; out AActual: Integer): Boolean;
    function VisualCount: Integer;
    function VisualFromActual(AActual: Integer): Integer;
    function EntryMatchesFilter(const AEntry: TFileEntry): Boolean;
    procedure CaptureFilterIdentity(APaths: TStringList; out AFocus: string);
    procedure RebuildFilterMap;
    procedure RestoreFilterIdentity(APaths: TStringList; const AFocus: string;
      AJump, ARebuild: Boolean);
    procedure SuspendNameFilter;
    procedure CommitNameFilter(AJump: Boolean);

    // Активные ссылки на данные текущей активной вкладки
    function GetCurrentEntries: uFileModel.TFileEntryList;
    function GetCurrentSelectedIndices: TList<Integer>;
    function GetCurrentViewMode: TPanelViewMode;
    procedure SetCurrentViewMode(Value: TPanelViewMode);
    function GetCurrentZoomPercent: Integer;
    procedure SetCurrentZoomPercent(Value: Integer);
    function GetCurrentSortField: TSortField;
    function GetCurrentSortAsc: Boolean;

    function GetIndexAt(X, Y: Single): Integer;

    procedure BuildChrome;
    procedure RebuildContent;
    function CurrentScrollBox: TVertScrollBox;
    function CurrentPaintBox: TPaintBox;
    function TileSize: Integer;
    function RowHeight: Integer;
    procedure GetTileLayout(AWidth: Single; out ACols, ATS: Integer;
      out ATileH, ASlotW, APadX: Single);
    procedure KeepFocusVisible;
    procedure LockScrollPosition;
    procedure RestoreScrollPosition;
    function GetCurrentPathImpl: string;
    function EntrySizeText(const AEntry: TFileEntry): string;
    function IsManualSizeRow(const AEntry: TFileEntry): Boolean;
    function ManualSizeCell(const AEntry: TFileEntry): string;
    function ManualStatusPhrase: string;
    procedure PollManualSize;
    function EntryAccountedSize(const AEntry: TFileEntry): Int64;
    procedure SyncFolderSizeRoot;
    function FolderSizeCandidate(const AEntry: TFileEntry): Boolean;
    function FolderSizeOrderRange(out AStart, AEnd: Integer): Boolean;
    procedure OrderVisibleFolderSizes;
    procedure OrderIdleFolderSizes(out AHold: Boolean);
    procedure QueueFolderSizes(AList: uFileModel.TFileEntryList);
    procedure ApplyShownFolderSizes;
    procedure FolderSizeWake;
    function ShowsParentRow(const APath: string): Boolean;
    function HasParentDirectory: Boolean;
    procedure SetShowDriveBar(AShow: Boolean);

    procedure NavigateToParent;


    procedure PaintBoxPaint(Sender: TObject; Canvas: TCanvas);
    function PathIsAncestor(const AParent, AChild: string): Boolean;
    procedure StopPanelAnim;
    procedure NoteFolderAnim(const AOld, ANew: string);
    function OrdinaryAnimPath(const APath: string): Boolean;
    function AnimHoldCovers: Boolean;
    procedure DrawAnimHold(Canvas: TCanvas; const AView: TRectF);
    procedure DropFolderHold;
    procedure PlayFolderAnim;
    function AnimProgress: Single;
    procedure DrawFolderAnimOverlay(Canvas: TCanvas; VPos, ViewH, W, AProgress: Single);
    procedure AnimTimerTick(Sender: TObject);
    procedure WheelTimerTick(Sender: TObject);
    procedure StopWheelGlide;
    function WheelGlideHeld: Boolean;
    procedure PaintBoxMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure PaintBoxMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure PaintBoxMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    function RightButtonHeld(const AShift: TShiftState): Boolean;
    function GetSelectIndexAt(X, Y: Single): Integer;
    procedure CapturePaintBoxMouse;
    procedure ReleasePaintBoxCapture;
    procedure EndRightPaint;
    procedure ApplyRightPaintMouse(X, Y: Single);
    procedure SelectScrollTimerTick(Sender: TObject);
    function LeftButtonHeld(const AShift: TShiftState): Boolean;
    function PaintCaptureHeld: Boolean;
    function PointerEndsGesture(const AScreen: TPointF): Boolean;
    function ListStride: Single;
    function OutsideScrollDelta(AViewY, AViewH: Single): Single;
    procedure SyncSelectScrollTimer(const ALocal: TPointF);
    procedure CollectBandHits(out AHits: TArray<Integer>);
    procedure ApplyBandSelection(APaint: Boolean);
    procedure ArmLeftBand(AIndex: Integer; const AShift: TShiftState; X, Y: Single);
    procedure ClearLeftGesture;
    procedure FinishLeftGesture(X, Y: Single);
    procedure ApplyPendingLeftClick;
    procedure ArmMarkGesture(X, Y: Single);
    procedure ActivateMarkGesture;
    procedure ApplyMarkSelection(APaint: Boolean);
    procedure FinishMarkGesture(X, Y: Single; AKeepClick: Boolean);
    procedure OpenExplorerItemMenu(AVisualIdx: Integer);
    procedure PaintBoxDblClick(Sender: TObject);
    procedure PanelMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; var Handled: Boolean);

    procedure DoAddTab(const APath: string; Activate: Boolean);
    procedure UpdatePathLabel;
    procedure RebuildBreadcrumbs;
    procedure CrumbsBoxResize(Sender: TObject);
    function HitCrumbIndex(AContentX: Single): Integer;
    procedure CrumbsMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure CrumbsMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure CrumbsMouseLeave(Sender: TObject);
    procedure SetCrumbHover(AIndex: Integer);
    procedure CloseCrumbSkipMenu;
    procedure ShowCrumbSkipMenu;
    procedure CrumbMenuTick(Sender: TObject);
    function CrumbPointerHot(ACtrl: TControl): Boolean;
    function CrumbMenuPointerHot: Boolean;
    procedure BeginPathEdit;
    procedure EndPathEdit(AApply: Boolean);
    procedure PathEditKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar;
      Shift: TShiftState);
    procedure PathEditSubmit(Sender: TObject);
    procedure PathEditExit(Sender: TObject);
    function NormalizePastedPath(const AText: string): string;
    procedure ApplyPathEditTheme;
    procedure EmptyAreaMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure LongClickTimerTick(Sender: TObject);
    procedure CancelLongClick;
    function VisualToEntry(AVisualIdx: Integer; out AEntry: TFileEntry): Boolean;
    function GetInlineRenameRect(AVisualIdx: Integer; out ARect: TRectF): Boolean;
    procedure BeginInlineRename(AVisualIdx: Integer);
    procedure EndInlineRename(AApply: Boolean);
    procedure RenameEditKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar;
      Shift: TShiftState);
    procedure RenameEditSubmit(Sender: TObject);
    procedure RenameEditExit(Sender: TObject);
    procedure ShowShellMenuForIndex(AVisualIdx: Integer);
    procedure GetColumnBounds(AContentWidth: Single;
      out NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single);
    procedure GetHeaderColumnBounds(AContentWidth: Single;
      out NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single);
    function DetailsFontSize: Single;
    function MeasureColText(const AText: string; ASize: Single): Single;
    procedure InvalidateColLayout;
    procedure EnsureColTemplates;
    function ColumnHeaderShift: Single;
    procedure RecalcColLayout(AContentWidth: Single);
    function FormatRowDate(const AEntry: TFileEntry): string;
    procedure DrawTrimmedText(Canvas: TCanvas; const ARect: TRectF;
      const AText: string; AColor: TAlphaColor; AOpacity: Single;
      AAlign: TTextAlign; ASize: Single;
      ATrim: TTextTrimming = TTextTrimming.Word);
    procedure ScrollBoxResize(Sender: TObject);
    procedure ScrollBoxApplyStyle(Sender: TObject);
    procedure ScrollBoxViewportPositionChange(Sender: TObject; const OldViewportPosition, NewViewportPosition: TPointF; const ContentSizeChanged: Boolean);
    procedure EnsureIndexVisible(AIndex: Integer);

    procedure BtnDetailsClick(Sender: TObject);
    procedure BtnTilesClick(Sender: TObject);
    procedure BtnQuickViewClick(Sender: TObject);
    procedure BtnBranchClick(Sender: TObject);
    function BranchButtonWanted: Boolean;
    procedure SyncStatusButtons;
    procedure PreviewCloseClick(Sender: TObject);
    procedure SyncPreviewList;
    procedure ApplyPreviewChrome;
    procedure PreviewDiskChanged(Sender: TObject);
    procedure NotifyCursorChange;
    procedure BtnBackClick(Sender: TObject);
    procedure BtnForwardClick(Sender: TObject);
    procedure RecordHistory(const APath: string);
    procedure HistoryGo(ADelta: Integer);
    procedure UpdateHistoryButtons;
    procedure StyleHistBtn(ABtn: TFluentButton; AEnabled: Boolean);
    procedure HeaderPaint(Sender: TObject; Canvas: TCanvas);
    procedure HeaderMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure ChromePointerDown(Sender: TObject);
    procedure PaintBoxMouseLeave(Sender: TObject);
    procedure IconBtnEnter(Sender: TObject);
    procedure IconBtnLeave(Sender: TObject);
    procedure UpdateViewButtons;
    procedure ApplyCardChrome;
    procedure UpdateChromeStackHeight;
    procedure LockChromeOrder;
    procedure DriveBarClick(Sender: TObject; const ARoot: string);
    procedure EnsureNetSession;
    procedure ShowNetBar(AOn: Boolean);
    procedure PublishNetworkList;
    procedure StoreNetPrefs;
    procedure NetSessionChanged(Sender: TObject);
    procedure NetListTick(Sender: TObject);
    procedure NetPrefsChanged(Sender: TObject);
    procedure NetScanClick(Sender: TObject);
    procedure NetStopClick(Sender: TObject);
    procedure NetAddSubmit(Sender: TObject);
    procedure SyncNetButtons;
    procedure NoteOpenedUnc(const APath: string);
    function NetEntryAt(AVisual: Integer; out AEntry: TFileEntry): Boolean;
    function NetHeadRow(AVisual: Integer): Boolean;
    function NetRecentHead(AVisual: Integer): Boolean;
    function NetRecentVisual(AVisual: Integer): Boolean;
    procedure ShowNetClearMenu;
    function ClassifyNetRow(const AEntry: TFileEntry): Integer;
    function ShowNetObjectMenu(AVisual: Integer): Boolean;
    function OpenBareRouter(const AEntry: TFileEntry): Boolean;
    function AskMapLetter(out ALetter: string; out ARestore: Boolean): Boolean;
    procedure StartNetJob(AKind: Integer);
    procedure CopyNetText(const AText: string);
    procedure NetOpenClick(Sender: TObject);
    procedure NetOpenUncClick(Sender: TObject);
    procedure NetPingClick(Sender: TObject);
    procedure NetCopyIpClick(Sender: TObject);
    procedure NetCopyNameClick(Sender: TObject);
    procedure NetCopyMacClick(Sender: TObject);
    procedure NetCopyPathClick(Sender: TObject);
    procedure NetDockClick(Sender: TObject);
    procedure NetMapClick(Sender: TObject);
    procedure NetUnmapClick(Sender: TObject);
    procedure NetPageClick(Sender: TObject);
    procedure NetPrnAddClick(Sender: TObject);
    procedure NetPrnQueueClick(Sender: TObject);
    procedure NetPrnDefaultClick(Sender: TObject);
    procedure NetPrnRemoveClick(Sender: TObject);
    procedure NetHistForgetClick(Sender: TObject);
    procedure NetHistClearClick(Sender: TObject);
    procedure ApplyNetHint(AVisual: Integer);
    function NetSkipDrag(AVisual: Integer): Boolean;
    function NetColKind: Integer;
    procedure OpenHomeFolder(const APath: string);
    procedure DriveBarContext(Sender: TObject; const ARoot: string);
    procedure ShowRootMenu(const ARoot: string; AX, AY: Integer);
    function DriveClickKey(const ARoot: string): string;
    procedure RememberDrivePath(const APath: string);
    function ResolveDriveTarget(const ARoot: string): string;
    procedure HandlePlacesChanged(Sender: TObject);
    procedure SetShowDriveHome(AShow: Boolean);
    procedure ApplyDriveHomeLayout;
    procedure EnsureDriveHomePop;
    procedure SyncHomeScroll;
    procedure HomeScrollResize(Sender: TObject);
    procedure HomeScrollViewport(Sender: TObject; const OldViewportPosition,
      NewViewportPosition: TPointF; const ContentSizeChanged: Boolean);
    procedure RebuildDriveHomeList;
    procedure AppendDriveHomeRow(AKind: Integer; const ACaption, APath: string;
      var AY: Single; ARowW: Single);
    function HomeFolderBitmap(const APath: string): FMX.Graphics.TBitmap;
    procedure RefreshHomeFolderIcons;
    function DriveHomeMaxBody: Single;
    procedure OpenDriveHome;
    procedure HomeClick(Sender: TObject);
    procedure HomePopClosed(Sender: TObject);
    procedure HomeRowMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure HomeRowEnter(Sender: TObject);
    procedure HomeRowLeave(Sender: TObject);
    procedure ShowHomeUnpin(ARow: TRectangle; AOn: Boolean);
    procedure HomeUnpinEnter(Sender: TObject);
    procedure HomeUnpinLeave(Sender: TObject);
    procedure HomeUnpinMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure HomePinMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure StyleHomeGlyph;
    function TabPathStillAvailable(const APath: string;
      const APlaces: TArray<TDriveInfo>): Boolean;
    procedure SyncDriveBar;
    procedure SetSort(AField: TSortField);
    procedure ResortActiveEntries(AFollowFocus: Boolean = True);
    procedure PaintItemChrome(Canvas: TCanvas; const R: TRectF;
      ARadius: Single; IsSelected, IsCursor: Boolean; AIndex: Integer;
      out ATextColor: TAlphaColor);
    function EntryRowOpacity(const AEntry: TFileEntry): Single;
    procedure DrawEntryIcon(Canvas: TCanvas; const AEntry: TFileEntry;
      const ARect: TRectF; AOpacity: Single);
    function IconSceneScale: Single;
    function CurrentIconTarget: Integer;

    procedure HandleTabChange(Sender: TObject; AIndex: Integer);
    procedure HandleTabClose(Sender: TObject; AIndex: Integer; var ACanClose: Boolean);
    procedure HandleTabAdd;
    procedure HandleTabReorder(Sender: TObject; AFromIndex, AToIndex: Integer);
    procedure HandleTabDragQuery(Sender: TObject; AIndex: Integer; var APath: string);
    procedure HandleTabDragOver(Sender: TObject; const Point: TPointF;
      var Operation: TDragOperation);
    procedure HandleTabDragDrop(Sender: TObject; const Point: TPointF);
    function PointOverTabBar(const AAbsPt: TPointF): Boolean;
    procedure AcceptForeignTab(const APath: string; AInsertBefore: Integer);

    procedure PanelKeyDownHandler(Sender: TObject; var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
    procedure ThumbTimerTick(Sender: TObject);
    procedure RefreshThumbs;
    procedure OrderVisibleThumbs;
    procedure OrderIdleThumbs(out AHold: Boolean);
    function ThumbOrderRange(out AStart, AEnd: Integer): Boolean;
    procedure DirChangeTimerTick(Sender: TObject);
    procedure WatchRetryTick(Sender: TObject);
    procedure ArmWatchRetry;
    procedure RetryPendingWatches;
    function FileListsEquivalent(A, B: uFileModel.TFileEntryList): Boolean;

    procedure BindDragEvents(AControl: TControl);
    procedure StartInternalDrag;
    procedure FileDragTrack;
    procedure FileDragEnd(AButton: TMouseButton; AShift: TShiftState);
    procedure StartOleExport;
    { SetDropHot / ApplyDrop — public для внешнего IDropTarget }
    procedure DragPollTimerTick(Sender: TObject);
    procedure FormActivateMsg(const Sender: TObject; const M: TMessage);
    function WindowJustActivated: Boolean;
    procedure ArmInactiveDrag;
    procedure PollInactiveDrag;
    function IsDragGiving: Boolean;
    function PointInOwnForm(const AScreen: TPointF): Boolean;
    function PanelAtScreen(const AScreen: TPointF): TFilePanel;
    function CollectDragFiles(const Data: TDragObject): TArray<string>;
    function ResolveDropPath(const ALocal: TPointF; out AHighlight: Integer): string;
    procedure PanelDragOver(Sender: TObject; const Data: TDragObject;
      const Point: TPointF; var Operation: TDragOperation);
    procedure PanelDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
    procedure PanelDragLeave(Sender: TObject);
    function LocalPointOnPaintBox(Sender: TObject; const Point: TPointF): TPointF;
    procedure ApplyTabState(AIndex: Integer; const AState: TTabState);
    procedure SaveTabCursor(AIndex: Integer);
    procedure RestoreTabCursor(AIndex: Integer);
    function PathFromVisualIndex(const Tab: TFileTab; AVisual: Integer): string;
    function IndexFromCursorPath(const Tab: TFileTab): Integer;
    procedure WatchTab(AIndex: Integer; AFromRetry: Boolean = False);
    function TabMatchesWatch(const ATabPath, AWatchPath: string): Boolean;
    procedure WatchCurrentPath;
    procedure HandleDirChange(const APath: string);
    procedure HandleDirWatchLost(Sender: TObject);
    procedure CaptureSelection(APaths: TStringList; out AFocus: string);
    procedure CaptureTabSelection(AIndex: Integer; APaths: TStringList; out AFocus: string);
    procedure RestoreTabSelection(AIndex: Integer; AEntries: uFileModel.TFileEntryList;
      APaths: TStringList; const AFocus: string; AApplyToManager: Boolean);
    procedure ApplyLoadedList(const APath: string; List: uFileModel.TFileEntryList;
      const ASelectPath: string; AKeepSel: Boolean;
      ASelPaths: TStringList; const AFocus: string; APartial: Boolean = False);
    procedure SetTabOffline(AIndex: Integer; const AMsg: string);
    procedure StopRemoteLoad(AIndex: Integer);
    procedure HoldInactiveRemote(AIndex: Integer);
    procedure NoteRemoteProgress(AIndex: Integer; ACount: Integer);
    procedure AppendRemoteChunk(AIndex: Integer; ASlice: uFileModel.TFileEntryList;
      ADone: Boolean; AShare: Boolean = True);
    procedure SharePathChunk(AOwnerIndex: Integer; const APath: string;
      ASlice: uFileModel.TFileEntryList; ADone: Boolean; const AError: string);
    procedure AcceptSharedChunk(AOwner: TFilePanel; AOwnerIndex: Integer;
      const APath: string; ASlice: uFileModel.TFileEntryList; ADone: Boolean;
      const AError: string);
    procedure SeedSharedRead(ATabIndex: Integer; const APath: string);
    procedure ResumeRemoteRead;
    function IndexOfLoadGen(AGen: Integer; const APath: string): Integer;
    function HitParentRetry(const ALocal: TPointF): Boolean;
    procedure ParentRemoteBits(out AStatus, ARetry: string; out AShowRetry: Boolean);
    procedure NetPulseTick(Sender: TObject);
    procedure ApplyNetPulse(ATabIndex: Integer; const APath: string;
      AWasOff, AOk: Boolean; ACode: DWORD);
    function WantRemoteThumbs: Boolean;
    procedure ProbeArchiveEnter(const APath, ASelectPath: string);
    procedure FinishArchiveEnter(AGen, ATab: Integer; const AFrom, APath, ASelect: string;
      AList: uFileModel.TFileEntryList; ASilent: Boolean);
    procedure FailArchiveEnter(AGen, ATab: Integer; const AFrom, AError: string;
      ASilent: Boolean; AHistRestore: Integer);
    procedure RevertUnopenedArchive(ATab: Integer; const APath, AError: string);
    procedure StartDirLoad(const APath, ASelectPath: string; AKeepSelection: Boolean);
    procedure StartDirLoadAt(ATabIndex: Integer; const APath, ASelectPath: string;
      AKeepSelection: Boolean);
    procedure AbandonTabLoad(ATabIndex: Integer);
    procedure SignalListReady;
    function AllowStartupListReady(const APath: string; ACount: Integer;
      AActive: Boolean): Boolean;
    procedure TrackStartupRecycle(AThr: TThread);
    procedure AccountStartupRecycle(AIndex: Integer; AThr: TThread);
    procedure StartupRecycleThreadDone(Sender: TObject);
    function ActiveLoadCount: Integer;
    function IndexOfLoadThread(AThr: TThread): Integer;
    procedure ContinueAfterLoad(ATabIndex: Integer);
    procedure PumpLoadQueue;
    procedure UpdateLoadChrome;
    procedure LoadWatchTick(Sender: TObject);
    procedure RetryLoadClick(Sender: TObject);
    procedure ApplyCursorAfterLoad(AList: uFileModel.TFileEntryList;
      const ASelectPath: string; AKeepSel: Boolean; const AKeepPath: string = '');

  protected
    function FindTarget(P: TPointF; const Data: TDragObject): IControl; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Single); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure UpdateStatusText;
    procedure CountCursorFolder;
    procedure ApplyNameFilter(const AMask: string);
    procedure ClearFilter;
    function HasFilter: Boolean;
    procedure ShowNotice(const AText: string);
    class function HitAtScreen(ARoot: TFmxObject; const AScreen: TPointF): TFilePanel; static;
    function TrackExternalDrop(const AScreen: TPointF; ABrowser: Boolean;
      out ADest: string): Boolean;
    procedure FinishBrowserFiles(const ADest: string; const AFiles: TArray<string>);
    procedure SetDropHot(AHot: Boolean);
    procedure ApplyDrop(const ADest: string; const ASources: TArray<string>;
      AMove: Boolean; ASourcePanel: TFilePanel);
    function CanDropBrowserDest(const ADest: string): Boolean;
    function CanDropTo(const ADest: string; const ASources: TArray<string>): Boolean;
    procedure Navigate(const APath: string; const ASelectPath: string = '');
    procedure Refresh(const ASelectPath: string = ''; AKeepSelection: Boolean = False);
    procedure ReloadTilePreviews;
    procedure ReloadRecycleTabs;
    procedure RefreshRecycleHomeIcon;
    procedure InvalidateFolderSizes;
    function PreviewEditKey(var Key: Word; Shift: TShiftState): Boolean;
    procedure InvalidateView;
    procedure AddTab(const APath: string = ''; const ASelectPath: string = '');
    procedure CloseCurrentTab;
    { Наступна або попередня вкладка. Той самий SelectTab, що клік. }
    procedure CycleTab(AForward: Boolean);
    procedure SetViewMode(AMode: TPanelViewMode);
    procedure ApplyTheme(const AColors: TThemeColors);
    procedure ApplyLanguage;
    procedure SetShowNetwork(AShow: Boolean);
    procedure SetShowHiddenFiles(AShow: Boolean);
    procedure SetShowFolderSizes(AShow: Boolean);
    procedure SetExplorerMouse(AExplorer: Boolean);
    procedure ApplyUiSettings(const ASettings: TAppSettings);
    procedure SetActive(AIsActive: Boolean);
    procedure MoveSelection(Delta: Integer; Shift: TShiftState = []);
    procedure MoveSelectionGrid(DeltaX, DeltaY: Integer; Shift: TShiftState = []);
    procedure OpenSelected;
    procedure GoBack;
    procedure ToggleBranchView;
    function IsBranchView: Boolean;
    function IsSearchView: Boolean;
    procedure ShowSearchHits(const ARoot: string; AList: uFileModel.TFileEntryList);
    procedure HistoryBack;
    procedure HistoryForward;
    function CanHistoryBack: Boolean;
    function CanHistoryForward: Boolean;
    procedure PanelonResize(Sender: TObject);
    procedure DeselectByPath(const APath: string);
    procedure ApplyLiveOp(const AInfo: TLiveOpInfo);
    function TryForgetNetworkRecent: Boolean;

    function SelectedEntry: TFileEntry;
    function HasSelection: Boolean;
    function HasMultiSelection: Boolean;
    procedure StartInlineRename;
    procedure CreateNewFolderInPlace;
    function IsInlineRenaming: Boolean;
    function SelectedEntries: TArray<TFileEntry>;
    function GetFocusedEntry(out AEntry: TFileEntry): Boolean;
    procedure ShowCursorContextMenu;
    function HandleSelectionKey(var AKey: Word; AShift: TShiftState): Boolean;
    function FocusByMask(const AMask: string): Boolean;
    procedure ClearSelection;
    procedure SelectAllItems;
    procedure InvertSelection;
    procedure SelectByWildcard(const AMask: string; ASelect: Boolean);
    procedure SelectSameExtension(ASelect: Boolean);
    procedure SelectFilesOnly;
    procedure SelectFoldersOnly;
    procedure CompareDirectories(AOther: TFilePanel);
    procedure CopySelectionToClipboard(ACut: Boolean = False);
    procedure HandlePaste;
    function IsPathEditing: Boolean;
    procedure CancelPathEdit;
    function DriveHomeEnabled: Boolean;
    function ToggleDriveHome: Boolean;
    procedure CloseDriveHome;
    function DriveHomeIsOpen: Boolean;
    function HitRecycleHome(const AScreen: TPointF): Boolean;
    function CollectDragPaths: TArray<string>;
    function FocusPathAfterRemove(const ARemoved: TArray<string>): string;
    procedure CaptureTabs(out AState: TSideState);
    procedure ArmFolderSizes;
    procedure CancelPendingIO;
    procedure RestoreTabs(const AState: TSideState);
    procedure LoadActiveTab;
    function HasRecycleTab: Boolean;
    { Лише вкладки Корзини. Звичайний диск і мережа тут не стартують. }
    procedure BeginStartupRecycleLoads;
    function TakeStartupEmptyRetry: Boolean;
    { Снять отложенную загрузку вкладок, не перечитывая текущую. }
    procedure ReleaseDeferredLoad;
    function LoadNextStaleTab: Boolean;
    procedure EnableDirWatch;
    procedure StartDeferredDrives;
    procedure AddSlowPlaces;
    procedure AllowTabShellIcons;

    property ViewMode: TPanelViewMode read GetCurrentViewMode write SetCurrentViewMode;
    property CurrentPath: string read GetCurrentPathImpl;
    property ZoomPercent: Integer read GetCurrentZoomPercent write SetCurrentZoomPercent;
    property SortField: TSortField read GetCurrentSortField;
    property SortAscending: Boolean read GetCurrentSortAsc;
    property OnActivate: TNotifyEvent read FOnActivate write FOnActivate;
    property OnQuickView: TQuickViewEvent read FOnQuickView write FOnQuickView;
    property OnPreviewActive: TNotifyEvent read FOnPreviewActive write FOnPreviewActive;
    property OnPathChanged: TPathChangedEvent read FOnPathChanged write FOnPathChanged;
    property OnRecycleAct: TRecycleActEvent read FOnRecycleAct write FOnRecycleAct;
    property OnPinDock: TPinDockEvent read FOnPinDock write FOnPinDock;
    property OnCursorChange: TNotifyEvent read FOnCursorChange write FOnCursorChange;
    property OnStatusView: TStatusViewEvent read FOnStatusView write FOnStatusView;
    property OnListReady: TNotifyEvent read FOnListReady write FOnListReady;
    property OnStatusChrome: TNotifyEvent read FOnStatusChrome write FOnStatusChrome;
    property OnDropCopyMove: TPanelCopyMoveEvent read FOnDropCopyMove write FOnDropCopyMove;
    function IsOffline: Boolean;
    function IsPreviewActive: Boolean;
    function PreviewWidthFloor: Single;
    function PreviewHasFocus: Boolean;
    function PreviewMediaSpace: Boolean;
    procedure ShowPreview(const APath: string);
    procedure HidePreview;
    procedure PreviewFile(const APath: string);

    procedure MoveHome(const AShift: TShiftState);
    procedure MoveEnd(const AShift: TShiftState);
    procedure MovePage(ADirection: Integer; const AShift: TShiftState);
    procedure ToggleCurrentAndMove(AMove: Boolean = True);
    function CardHost: TFmxObject;
    function FooterHost: TFmxObject;
    function FooterOffset: Single;
    function ViewButtonsLeft: Single;
    function StatusStripReserve: Single;
    function StatusCaption: string;
    procedure SetStatusRightInset(ARight: Single);
  end;

{ Перше завантаження після RestoreTabs. Поки ворота відкриті, друга панель
  не стартує: OnDone(nil) корзини ще не кінець читання. }
procedure BeginStartupRecycleGate(AOnIdle: TNotifyEvent);
procedure EndStartupRecycleGate;
function StartupRecycleHolds: Boolean;

implementation

uses
  uMapDriveDialog;

type
  TInAppFileDrag = record
    Active: Boolean;
    OleExport: Boolean;
    Consumed: Boolean;
    Source: TFilePanel;
    Hover: TFilePanel;
    Paths: TArray<string>;
    OleFiles: TArray<string>;
  end;

  TCrumbSkipPopup = class(TPopup)
  private
    FPanel: TFilePanel;
    FColors: TThemeColors;
    FHost: TRectangle;
    FList: TLayout;
    FShadow: TShadowEffect;
    FLayout: TTextLayout;
    FBodyW: Single;
    procedure ItemEnter(Sender: TObject);
    procedure ItemLeave(Sender: TObject);
    procedure ItemClick(Sender: TObject);
    procedure SyncSize;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ClearItems;
    procedure AddFolder(const ACaption, APath: string);
    procedure ApplyTheme(const AColors: TThemeColors);
    procedure PopupAt(const AScreen: TPointF);
    function ContainsScreen(const AScreen: TPointF): Boolean;
    property Panel: TFilePanel read FPanel write FPanel;
  end;

const
  CrumbSepTag = -1;
  CrumbEllipsisTag = -2;
  CrumbEllipsisChar = #$2026;
  CrumbMenuShadowL = 18;
  CrumbMenuShadowT = 14;
  CrumbMenuShadowR = 18;
  CrumbMenuShadowB = 22;

var
  GFileDrag: TInAppFileDrag;
  GFileDragDropHook: TFileDragDropHook;
  GFilePanels: TList<TFilePanel>;
  GHomeShellIcons: TDictionary<string, FMX.Graphics.TBitmap>;
  GHomeStayWnd: HWND;
  GHomeStayOld: Pointer;
  GStartupRecycleAlive: Integer;
  GStartupRecycleArming: Integer;
  GStartupRecycleWatch: Boolean;
  GStartupRecycleIdlePending: Boolean;
  GOnStartupRecycleIdle: TNotifyEvent;

procedure FireStartupRecycleIdle;
var
  Ev: TNotifyEvent;
begin
  if not GStartupRecycleIdlePending then
    Exit;
  if (GStartupRecycleAlive > 0) or (GStartupRecycleArming > 0) then
    Exit;
  GStartupRecycleIdlePending := False;
  GStartupRecycleWatch := False;
  Ev := GOnStartupRecycleIdle;
  GOnStartupRecycleIdle := nil;
  if Assigned(Ev) then
    Ev(nil);
end;

procedure NoteStartupRecycleFinished(ANotify: Boolean);
begin
  if GStartupRecycleAlive > 0 then
    Dec(GStartupRecycleAlive);
  if not ANotify then
  begin
    if GStartupRecycleAlive = 0 then
    begin
      GStartupRecycleIdlePending := False;
      GStartupRecycleWatch := False;
      GOnStartupRecycleIdle := nil;
    end;
    Exit;
  end;
  if (GStartupRecycleAlive = 0) and (GStartupRecycleArming = 0) and
     GStartupRecycleIdlePending then
    FireStartupRecycleIdle;
end;

procedure BeginStartupRecycleGate(AOnIdle: TNotifyEvent);
begin
  GOnStartupRecycleIdle := AOnIdle;
  GStartupRecycleWatch := True;
  GStartupRecycleIdlePending := True;
  Inc(GStartupRecycleArming);
end;

procedure EndStartupRecycleGate;
begin
  if GStartupRecycleArming > 0 then
    Dec(GStartupRecycleArming);
  if (GStartupRecycleAlive = 0) and GStartupRecycleIdlePending then
    FireStartupRecycleIdle;
end;

function StartupRecycleHolds: Boolean;
begin
  Result := GStartupRecycleIdlePending or (GStartupRecycleAlive > 0);
end;

function HomeShellIcon(const APath: string): FMX.Graphics.TBitmap;
var
  Key: string;
  Pixels: TBytes;
  W, H: Integer;
begin
  Result := nil;
  if APath = '' then
    Exit;
  Key := AnsiLowerCase(ExcludeTrailingPathDelimiter(APath));
  if Key = '' then
    Key := AnsiLowerCase(APath);
  if GHomeShellIcons = nil then
    GHomeShellIcons := TDictionary<string, FMX.Graphics.TBitmap>.Create;
  if GHomeShellIcons.TryGetValue(Key, Result) then
    Exit;
  Result := nil;
  { Тот же источник, что у иконок дока: desktop.ini, затем shell. }
  if not ExtractDockJumboRaw(APath, True, Pixels, W, H) then
    Exit;
  RawToFmxBitmap(Pixels, W, H, Result);
  if Assigned(Result) and (Result.Width > 0) then
    GHomeShellIcons.Add(Key, Result)
  else
    FreeAndNil(Result);
end;

const
  cThumbKeyIdle = #0;

type
  TNetPulseJob = class
    Panel: TFilePanel;
    Path: string;
    TabIdx: Integer;
    WasOff: Boolean;
    Ok: Boolean;
    Code: DWORD;
    procedure Apply;
  end;

  TNetUiJob = class
    Panel: TFilePanel;
    Kind: Integer;
    Unc: string;
    Letter: string;
    Addr: string;
    Also: string;
    Restore: Boolean;
    Ok: Boolean;
    Already: Boolean;
    Err: string;
    Code: DWORD;
    Asked: Boolean;
    procedure AskLogon;
    procedure Run;
    procedure Finish;
    procedure Start;
  end;

  TShotSaveJob = class
    Panel: TFilePanel;
    Dest: string;
    Bytes: TBytes;
    Ok: Boolean;
    procedure Execute;
    procedure Apply;
  end;

const
  MIN_ZOOM = 50;
  MAX_ZOOM = 250;
  MIN_TILE_ZOOM = 100;
  MAX_TILE_ZOOM = 250;
  ZOOM_STEP = 10;
  BASE_ROW_HEIGHT = 32;
  BASE_TILE_SIZE = 144;
  MIN_TILE_SIZE = 144;
  MAX_TILE_SIZE = 360;
  TILE_GAP = 10;
  TILE_TEXT_ZONE = 45;
  SCROLLBAR_RESERVE = 18;
  MAX_DIR_HISTORY = 80;
  { Колесо списку. Крок більший за док: ~3 рядки на щілину.
    Вибіг короткий, край без пружини. }
  WHEEL_SCALE = 0.60;
  WHEEL_FRICTION = 0.82;
  WHEEL_APPROACH = 0.075;
  WHEEL_VEL_KICK = 0.08;

function NormDirHistoryPath(const APath: string): string;
begin
  Result := Trim(APath);
  if Result = '' then
    Exit;
  if not IsVirtualShellPath(Result) then
  begin
    Result := ExcludeTrailingPathDelimiter(Result);
    if (Length(Result) = 2) and (Result[2] = ':') then
      Result := Result + PathDelim;
  end;
end;

function SameDirHistoryPath(const A, B: string): Boolean;
begin
  Result := SameText(NormDirHistoryPath(A), NormDirHistoryPath(B));
end;

function AdjustAlpha(AColor: TAlphaColor; AAlpha: Byte): TAlphaColor;
var
  Rec: TAlphaColorRec;
begin
  Rec.Color := AColor;
  Rec.A := AAlpha;
  Result := Rec.Color;
end;

procedure OpenFileWithDefaultApp(const APath: string);
begin
  if IsOfficeLockFile(APath) then
    Exit;
  {$IFDEF MSWINDOWS}
  ShellExecute(0, 'open', PChar(APath), nil, nil, SW_SHOWNORMAL);
  {$ENDIF}
end;

procedure RegisterFileDragDropHook(const AHook: TFileDragDropHook);
begin
  GFileDragDropHook := AHook;
end;

function FileDragIsActive: Boolean;
begin
  Result := GFileDrag.Active and not GFileDrag.OleExport;
end;

function PeekFileDragPaths: TArray<string>;
begin
  Result := Copy(GFileDrag.Paths);
end;

{ TFilePanel }

constructor TFilePanel.Create(AOwner: TComponent);
begin
  FDestroying := False;
  FDeferDirLoad := False;
  FWatchEnabled := False;
  FListReadyFired := False;
  FStartupEmptyRetry := False;
  inherited Create(AOwner);
  FTabs := TList<TFileTab>.Create;
  FActiveTabIndex := -1;
  FColors := GetThemeColors(atSystem);

  FSelectionManager := TFileSelectionManager.Create(Self);
  FPendingCursorIndex := 0;
  FHoverIndex := -1;
  FDropHighlightIndex := -2;
  FDropTargetHot := False;
  FShowHiddenFiles := False;
  FShowFolderSizes := True;
  FManualPaths := TStringList.Create;
  FManualPaths.CaseSensitive := False;
  FManualPaths.Duplicates := dupIgnore;
  FManualSig := '';
  FShowDriveBar := True;
  FShowDriveHome := False;
  FHomeClosedAt := 0;
  FNameFilter := '';
  FFilterReady := False;
  FFilterMap := TList<Integer>.Create;
  FListFontSize := 13;
  FColLayoutW := -1;
  FColFs := 0;
  FDriveLast := TDictionary<string, string>.Create;
  FDragReady := False;
  FDragFromInactive := False;
  FWasInactive := False;
  FActivateFromInactive := False;
  FSawClickSinceActivate := True;
  FFormActivateTick := 0;
  FBandArmed := False;
  FBandActive := False;
  FBandPressIdx := -1;
  FPendingClick := False;
  FExplorerMouse := False;
  FMarkArmed := False;
  FMarkActive := False;
  FMarkRemove := False;
  FMarkOrigin := -1;
  FPendingExplorerMenu := False;
  FPendingNetHistMenu := False;
  FCrumbPaths := TStringList.Create;
  FCrumbNames := TStringList.Create;
  FCrumbHideFrom := -1;
  FCrumbHideTo := -1;
  FThumbTimer := TTimer.Create(Self);
  FThumbTimer.Interval := 40;
  FThumbTimer.Enabled := False;
  FThumbTimer.OnTimer := ThumbTimerTick;
  FThumbKey := '';
  FThumbIconKey := '';
  FThumbDirty := False;
  FThumbMoveTick := 0;
  FThumbFromWheel := False;
  FWarmPath := '';
  FWarmTick := 0;
  FWarmDone := False;
  FWarmFull := False;
  if GFilePanels <> nil then
    GFilePanels.Add(Self);
  if Assigned(GlobalFolderSizes) then
    GlobalFolderSizes.Advise(Self,
      procedure
      begin
        FolderSizeWake;
      end);
  FDirChangePaths := TStringList.Create;
  FDirChangePaths.CaseSensitive := False;
  FDirChangePaths.Sorted := True;
  FDirChangePaths.Duplicates := dupIgnore;
  FDirChangeTimer := TTimer.Create(Self);
  FDirChangeTimer.Interval := 200;
  FDirChangeTimer.Enabled := False;
  FDirChangeTimer.OnTimer := DirChangeTimerTick;
  FWatchRetryTimer := TTimer.Create(Self);
  FWatchRetryTimer.Interval := 200;
  FWatchRetryTimer.Enabled := False;
  FWatchRetryTimer.OnTimer := WatchRetryTick;
  FWatchRetryLeft := 0;
  FWatchArmTick := 0;
  FAnimKind := paNone;
  FAnimTimer := TTimer.Create(Self);
  FAnimTimer.Interval := 16;
  FAnimTimer.Enabled := False;
  FAnimTimer.OnTimer := AnimTimerTick;
  FWheelTimer := TTimer.Create(Self);
  FWheelTimer.Interval := 16;
  FWheelTimer.Enabled := False;
  FWheelTimer.OnTimer := WheelTimerTick;
  FLoadWatchTimer := TTimer.Create(Self);
  FLoadWatchTimer.Interval := 400;
  FLoadWatchTimer.Enabled := False;
  FLoadWatchTimer.OnTimer := LoadWatchTick;
  FNetPulseTimer := TTimer.Create(Self);
  FNetPulseTimer.Interval := 10000;
  FNetPulseTimer.Enabled := False;
  FNetPulseTimer.OnTimer := NetPulseTick;
  FNetPulseBusy := False;
  FNetListTimer := TTimer.Create(Self);
  FNetListTimer.Interval := 120;
  FNetListTimer.Enabled := False;
  FNetListTimer.OnTimer := NetListTick;
  FKeepSelPaths := TStringList.Create;
  FKeepSelPaths.CaseSensitive := False;
  FLongClickTimer := TTimer.Create(Self);
  FLongClickTimer.Interval := 1000;
  FLongClickTimer.Enabled := False;
  FLongClickTimer.OnTimer := LongClickTimerTick;
  FDragPollTimer := TTimer.Create(Self);
  FDragPollTimer.Interval := 16;
  FDragPollTimer.Enabled := False;
  FDragPollTimer.OnTimer := DragPollTimerTick;
  {$IFDEF MSWINDOWS}
  TMessageManager.DefaultManager.SubscribeToMessage(TFormActivateMessage, FormActivateMsg);
  TMessageManager.DefaultManager.SubscribeToMessage(TFormDeactivateMessage, FormActivateMsg);
  {$ENDIF}
  FSelectScrollTimer := TTimer.Create(Self);
  FSelectScrollTimer.Interval := 45;
  FSelectScrollTimer.Enabled := False;
  FSelectScrollTimer.OnTimer := SelectScrollTimerTick;
  BuildChrome;
  FRetryBtn := TFluentButton.Create(Self);
  FRetryBtn.Setup(FCard, '', L('panel.retry'), fbkStandard, RetryLoadClick);
  TrButton(FRetryBtn, 'panel.retry');
  FRetryBtn.Visible := False;
  FRetryBtn.HitTest := True;
  FRetryBtn.Width := 128;
  FRetryBtn.Height := 32;
  CanFocus := True;
  TabStop := True;
  Self.OnKeyDown := PanelKeyDownHandler;
end;

destructor TFilePanel.Destroy;
begin
  FDestroying := True;
  {$IFDEF MSWINDOWS}
  TMessageManager.DefaultManager.Unsubscribe(TFormActivateMessage, FormActivateMsg);
  TMessageManager.DefaultManager.Unsubscribe(TFormDeactivateMessage, FormActivateMsg);
  {$ENDIF}
  StopPanelAnim;
  if Assigned(FWheelTimer) then
    FWheelTimer.Enabled := False;
  if GFilePanels <> nil then
    GFilePanels.Remove(Self);
  if Assigned(GlobalThumbCache) then
    GlobalThumbCache.ReleaseFocus(Self);
  if FNet <> nil then
  begin
    FNet.OnChange := nil;
    FNet.OnPrefs := nil;
    FreeAndNil(FNet);
  end;
  if Assigned(GlobalFolderSizes) then
  begin
    GlobalFolderSizes.Unadvise(Self);
    GlobalFolderSizes.NotePanelRoot(Self, '');
  end;
  if Assigned(FHomePop) then
  begin
    FHomePop.OnClosePopup := nil;
    if FHomePop.IsOpen then
      FHomePop.IsOpen := False;
  end;
  FreeAndNil(FHomeBar);
  FRefreshPending := False;
  if FShotJob <> nil then
  begin
    TShotSaveJob(FShotJob).Panel := nil;
    FShotJob := nil;
  end;
  if Assigned(FPreview) then
  begin
    FPreview.OnClose := nil;
    FPreview.ClearPreview;
  end;
  FreeAndNil(FManualPaths);
  FreeAndNil(FKeepSelPaths);
  FreeAndNil(FFilterMap);
  FreeAndNil(FColMeasure);
  FreeAndNil(FNameLayout);
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := False;
  if Assigned(FDirChangeTimer) then
    FDirChangeTimer.Enabled := False;
  if Assigned(FWatchRetryTimer) then
    FWatchRetryTimer.Enabled := False;
  if Assigned(FLoadWatchTimer) then
    FLoadWatchTimer.Enabled := False;
  if Assigned(FNetPulseTimer) then
    FNetPulseTimer.Enabled := False;
  if Assigned(FNetListTimer) then
    FNetListTimer.Enabled := False;
  if Assigned(FDragPollTimer) then
    FDragPollTimer.Enabled := False;
  if Assigned(FSelectScrollTimer) then
    FSelectScrollTimer.Enabled := False;
  if GFileDrag.Source = Self then
  begin
    GFileDrag.Active := False;
    GFileDrag.OleExport := False;
    GFileDrag.Source := nil;
    GFileDrag.Hover := nil;
    SetLength(GFileDrag.Paths, 0);
    SetLength(GFileDrag.OleFiles, 0);
  end;

  for var J := 0 to FTabs.Count - 1 do
    AbandonTabLoad(J);

  FreeAndNil(FSelectionManager);

  for var I := FTabs.Count - 1 downto 0 do
  begin
    var Tab := FTabs[I];
    if Assigned(Tab.Watcher) then
    begin
      Tab.Watcher.OnChange := nil;
      Tab.Watcher.OnLost := nil;
      FreeAndNil(Tab.Watcher);
    end;
    if Assigned(Tab.Scrollbar) then FreeAndNil(Tab.Scrollbar);
    if Assigned(Tab.Entries) then FreeAndNil(Tab.Entries);
    if Assigned(Tab.SelectedIndices) then FreeAndNil(Tab.SelectedIndices);
  end;

  FTabs.Clear;
  FreeAndNil(FTabs);
  FreeAndNil(FDirChangePaths);
  FreeAndNil(FTabsBar);
  if Assigned(FCrumbMenuTimer) then
    FCrumbMenuTimer.Enabled := False;
  if Assigned(FCrumbMenu) and FCrumbMenu.IsOpen then
    FCrumbMenu.IsOpen := False;
  FreeAndNil(FCrumbNames);
  FreeAndNil(FCrumbPaths);
  FreeAndNil(FDriveLast);

  inherited;
end;

{ Реализация ISelectionAdapter }

function TFilePanel.GetItemCount: Integer;
begin
  Result := VisualCount;
end;

function TFilePanel.IsItemSelected(AIndex: Integer): Boolean;
var
  SelIndices: TList<Integer>;
begin
  SelIndices := GetCurrentSelectedIndices;
  Result := Assigned(SelIndices) and SelIndices.Contains(AIndex);
end;

procedure TFilePanel.PanelKeyDownHandler(Sender: TObject; var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
begin
  if Assigned(FSelectionManager) then
  begin
    if FSelectionManager.KeyDown(Key, Shift) then
    begin
      Key := 0;
      UpdateStatusText;
    end;
  end;
end;

procedure TFilePanel.SetItemSelected(AIndex: Integer; ASelected: Boolean);
var
  SelIndices: TList<Integer>;
begin
if HasParentDirectory and (AIndex = 0) then Exit;
  SelIndices := GetCurrentSelectedIndices;
  if not Assigned(SelIndices) then Exit;

  if ASelected then
  begin
    if not SelIndices.Contains(AIndex) then
      SelIndices.Add(AIndex);
  end
  else
  begin
    SelIndices.Remove(AIndex);
  end;
end;

function TFilePanel.SetSelectedIndices(const AIndices: TArray<Integer>): Boolean;
var
  Sel: TList<Integer>;
  Want: TDictionary<Integer, Byte>;
  I, Idx, N: Integer;
begin
  Result := False;
  Sel := GetCurrentSelectedIndices;
  if not Assigned(Sel) then
    Exit;
  N := VisualCount;
  Want := TDictionary<Integer, Byte>.Create;
  try
    for I := 0 to High(AIndices) do
    begin
      Idx := AIndices[I];
      if (Idx < 0) or (Idx >= N) then
        Continue;
      if HasParentDirectory and (Idx = 0) then
        Continue;
      if not Want.ContainsKey(Idx) then
        Want.Add(Idx, 1);
    end;
    if Sel.Count = Want.Count then
    begin
      for I := 0 to Sel.Count - 1 do
        if not Want.ContainsKey(Sel[I]) then
        begin
          Result := True;
          Break;
        end;
      if not Result then
        Exit;
    end
    else
      Result := True;
    for I := Sel.Count - 1 downto 0 do
      if not Want.ContainsKey(Sel[I]) then
        Sel.Delete(I);
    for I := 0 to Sel.Count - 1 do
      Want.Remove(Sel[I]);
    for I := 0 to High(AIndices) do
      if Want.ContainsKey(AIndices[I]) then
      begin
        Sel.Add(AIndices[I]);
        Want.Remove(AIndices[I]);
      end;
  finally
    Want.Free;
  end;
end;

function TFilePanel.GetItemExtension(AIndex: Integer): string;
var
  Entries: uFileModel.TFileEntryList;
  ActualIndex: Integer;
begin
  Result := '';
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;
  if not VisualToActual(AIndex, ActualIndex) then Exit;
  Result := Entries[ActualIndex].Extension;
end;

function TFilePanel.VisualToActual(AIndex: Integer; out AActual: Integer): Boolean;
var
  Entries: uFileModel.TFileEntryList;
  Slot: Integer;
begin
  Result := False;
  AActual := -1;
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit;
  if FFilterReady then
  begin
    if HasParentDirectory then
    begin
      if AIndex <= 0 then
        Exit;
      Slot := AIndex - 1;
    end
    else
      Slot := AIndex;
    if (Slot < 0) or (Slot >= FFilterMap.Count) then
      Exit;
    AActual := FFilterMap[Slot];
  end
  else if HasParentDirectory then
  begin
    if AIndex <= 0 then
      Exit;
    AActual := AIndex - 1;
  end
  else
    AActual := AIndex;
  Result := (AActual >= 0) and (AActual < Entries.Count);
end;

function TFilePanel.VisualCount: Integer;
var
  Entries: uFileModel.TFileEntryList;
begin
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit(0);
  if FFilterReady then
    Result := FFilterMap.Count
  else
    Result := Entries.Count;
  if HasParentDirectory then
    Inc(Result);
end;

function TFilePanel.VisualFromActual(AActual: Integer): Integer;
var
  Slot: Integer;
begin
  Result := -1;
  if AActual < 0 then
    Exit;
  if FFilterReady then
  begin
    Slot := FFilterMap.IndexOf(AActual);
    if Slot < 0 then
      Exit;
    Result := Slot;
  end
  else
    Result := AActual;
  if HasParentDirectory then
    Inc(Result);
end;

function TFilePanel.EntryMatchesFilter(const AEntry: TFileEntry): Boolean;
var
  Needle: string;
begin
  if FNameFilter = '' then
    Exit(True);
  if (Pos('*', FNameFilter) > 0) or (Pos('?', FNameFilter) > 0) then
    Result := MatchesMask(AEntry.Name, FNameFilter) or
      ((AEntry.DisplayName <> '') and (AEntry.DisplayName <> AEntry.Name) and
       MatchesMask(AEntry.DisplayName, FNameFilter))
  else
  begin
    Needle := AnsiLowerCase(FNameFilter);
    Result := Pos(Needle, AnsiLowerCase(AEntry.Name)) > 0;
    if not Result and (AEntry.DisplayName <> '') then
      Result := Pos(Needle, AnsiLowerCase(AEntry.DisplayName)) > 0;
  end;
end;

procedure TFilePanel.CaptureFilterIdentity(APaths: TStringList; out AFocus: string);
var
  Sel: TList<Integer>;
  Entries: uFileModel.TFileEntryList;
  I, Actual, Vis: Integer;
begin
  AFocus := '';
  if APaths = nil then
    Exit;
  APaths.Clear;
  Entries := GetCurrentEntries;
  if Assigned(FSelectionManager) then
  begin
    Vis := FSelectionManager.CurrentIndex;
    if HasParentDirectory and (Vis = 0) then
      AFocus := #1
    else if VisualToActual(Vis, Actual) and Assigned(Entries) then
      AFocus := Entries[Actual].FullPath;
  end;
  Sel := GetCurrentSelectedIndices;
  if not Assigned(Sel) or not Assigned(Entries) then
    Exit;
  for I := 0 to Sel.Count - 1 do
    if VisualToActual(Sel[I], Actual) and (Entries[Actual].FullPath <> '') then
      APaths.Add(Entries[Actual].FullPath);
end;

procedure TFilePanel.RebuildFilterMap;
var
  Entries: uFileModel.TFileEntryList;
  I: Integer;
begin
  if FFilterMap = nil then
    FFilterMap := TList<Integer>.Create;
  FFilterMap.Clear;
  if FNameFilter = '' then
  begin
    FFilterReady := False;
    Exit;
  end;
  Entries := GetCurrentEntries;
  if Assigned(Entries) then
    for I := 0 to Entries.Count - 1 do
      if EntryMatchesFilter(Entries[I]) then
        FFilterMap.Add(I);
  FFilterReady := True;
end;

procedure TFilePanel.RestoreFilterIdentity(APaths: TStringList; const AFocus: string;
  AJump, ARebuild: Boolean);
var
  Entries: uFileModel.TFileEntryList;
  Sel: TList<Integer>;
  I, Vis, Idx: Integer;
begin
  Entries := GetCurrentEntries;
  Sel := GetCurrentSelectedIndices;
  if Assigned(Sel) then
    Sel.Clear;
  if Assigned(Sel) and Assigned(Entries) and Assigned(APaths) then
    for I := 0 to Entries.Count - 1 do
      if (Entries[I].FullPath <> '') and (APaths.IndexOf(Entries[I].FullPath) >= 0) then
      begin
        Vis := VisualFromActual(I);
        if Vis >= 0 then
          Sel.Add(Vis);
      end;

  Idx := 0;
  if AJump and FFilterReady then
  begin
    if HasParentDirectory and (FFilterMap.Count > 0) then
      Idx := 1
    else
      Idx := 0;
  end
  else if AFocus = #1 then
    Idx := 0
  else if (AFocus <> '') and Assigned(Entries) then
  begin
    Idx := -1;
    for I := 0 to Entries.Count - 1 do
      if SameText(Entries[I].FullPath, AFocus) then
      begin
        Idx := VisualFromActual(I);
        Break;
      end;
    if Idx < 0 then
    begin
      if HasParentDirectory and FFilterReady and (FFilterMap.Count > 0) then
        Idx := 1
      else
        Idx := 0;
    end;
  end
  else if Assigned(FSelectionManager) then
    Idx := FSelectionManager.CurrentIndex;

  if VisualCount <= 0 then
    Idx := 0
  else
    Idx := EnsureRange(Idx, 0, VisualCount - 1);

  if Assigned(FSelectionManager) then
  begin
    FSelectionManager.CurrentIndex := Idx;
    if AJump or (FSelectionManager.AnchorIndex < 0) or
       (FSelectionManager.AnchorIndex >= VisualCount) then
      FSelectionManager.AnchorIndex := Idx;
  end;

  if ARebuild then
  begin
    UpdateStatusText;
    RebuildContent;
    if Assigned(FSelectionManager) and (FSuppressKeepFocus = 0) then
      EnsureIndexVisible(FSelectionManager.CurrentIndex);
    InvalidateView;
  end;
end;

procedure TFilePanel.SuspendNameFilter;
var
  Paths: TStringList;
  Focus, Keep: string;
begin
  if not FFilterReady then
    Exit;
  Paths := TStringList.Create;
  Paths.CaseSensitive := False;
  try
    CaptureFilterIdentity(Paths, Focus);
    Keep := FNameFilter;
    FNameFilter := '';
    RebuildFilterMap;
    FNameFilter := Keep;
    RestoreFilterIdentity(Paths, Focus, False, False);
  finally
    Paths.Free;
  end;
end;

procedure TFilePanel.CommitNameFilter(AJump: Boolean);
var
  Paths: TStringList;
  Focus: string;
begin
  Paths := TStringList.Create;
  Paths.CaseSensitive := False;
  try
    CaptureFilterIdentity(Paths, Focus);
    RebuildFilterMap;
    RestoreFilterIdentity(Paths, Focus, AJump, True);
    FThumbKey := '';
    FWarmDone := False;
    FSizeKey := '';
    FSizeWarmDone := False;
    OrderVisibleThumbs;
    OrderVisibleFolderSizes;
  finally
    Paths.Free;
  end;
end;

procedure TFilePanel.ApplyNameFilter(const AMask: string);
var
  Jump: Boolean;
begin
  if AMask = '' then
  begin
    ClearFilter;
    Exit;
  end;
  Jump := FNameFilter <> AMask;
  FNameFilter := AMask;
  CommitNameFilter(Jump);
end;

procedure TFilePanel.ClearFilter;
begin
  if (FNameFilter = '') and not FFilterReady then
    Exit;
  FNameFilter := '';
  CommitNameFilter(False);
end;

function TFilePanel.HasFilter: Boolean;
begin
  Result := FNameFilter <> '';
end;

function TFilePanel.GetItemName(AIndex: Integer): string;
var
  Entries: uFileModel.TFileEntryList;
  Actual: Integer;
begin
  Result := '';
  if not VisualToActual(AIndex, Actual) then
    Exit;
  Entries := GetCurrentEntries;
  Result := Entries[Actual].Name;
end;

function TFilePanel.IsItemDirectory(AIndex: Integer): Boolean;
var
  Entries: uFileModel.TFileEntryList;
  Actual: Integer;
begin
  Result := False;
  if HasParentDirectory and (AIndex = 0) then
    Exit(True);
  if not VisualToActual(AIndex, Actual) then
    Exit;
  Entries := GetCurrentEntries;
  Result := Entries[Actual].IsDirectory;
end;

procedure TFilePanel.InvalidateView;
var
  PB: TPaintBox;
begin
  PB := CurrentPaintBox;
  if Assigned(PB) then
    PB.Repaint;
end;

{ Вспомогательные геттеры текущей вкладки }

function TFilePanel.GetCurrentEntries: uFileModel.TFileEntryList;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].Entries
  else
    Result := nil;
end;

function TFilePanel.GetCurrentSelectedIndices: TList<Integer>;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].SelectedIndices
  else
    Result := nil;
end;

function TFilePanel.GetCurrentViewMode: TPanelViewMode;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].ViewMode
  else
    Result := vmDetails;
end;

procedure TFilePanel.SetCurrentViewMode(Value: TPanelViewMode);
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    var Tab := FTabs[FActiveTabIndex];
    Tab.ViewMode := Value;
    FTabs[FActiveTabIndex] := Tab;
    InvalidateColLayout;
    RebuildContent;
    FThumbKey := '';
    RefreshThumbs;
    OrderVisibleFolderSizes;
  end;
end;

function TFilePanel.GetCurrentZoomPercent: Integer;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    if FTabs[FActiveTabIndex].ViewMode = vmDetails then
      Result := FTabs[FActiveTabIndex].ZoomDetails
    else
      Result := FTabs[FActiveTabIndex].ZoomTiles;
  end
  else
    Result := 100;
end;

procedure TFilePanel.SetCurrentZoomPercent(Value: Integer);
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    var Tab := FTabs[FActiveTabIndex];
    if Tab.ViewMode = vmDetails then
      Tab.ZoomDetails := EnsureRange(Value, MIN_ZOOM, MAX_ZOOM)
    else
      Tab.ZoomTiles := EnsureRange(Value, MIN_TILE_ZOOM, MAX_TILE_ZOOM);
    FTabs[FActiveTabIndex] := Tab;
    InvalidateColLayout;
    RebuildContent;
    if Tab.ViewMode = vmTiles then
    begin
      FThumbKey := '';
      RefreshThumbs;
    end;
    OrderVisibleFolderSizes;
  end;
end;

function TFilePanel.GetCurrentSortField: TSortField;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].SortField
  else
    Result := sfName;
end;

function TFilePanel.GetCurrentSortAsc: Boolean;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].SortAsc
  else
    Result := True;
end;

function TFilePanel.GetIndexAt(X, Y: Single): Integer;
var
  RH, TS, Cols: Integer;
  TileH, SlotW, PadX: Single;
  SB: TVertScrollBox;
  Entries: uFileModel.TFileEntryList;
  TotalCount: Integer;
begin
  Result := -1;
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;
  if TotalCount <= 0 then Exit;

  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    if RH <= 0 then
      Exit;
    Result := Floor(Y / RH);
    if (Result < 0) or (Result >= TotalCount) then
      Exit(-1);
    { Строка короче клиента: поле справа от неё — пустое, рамка стартует оттуда. }
    if (X < 6) or (X >= SB.Width - SCROLLBAR_RESERVE + 4) then
      Result := -1;
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    if (SlotW <= 0) or (TileH <= 0) or (TS <= 0) then
      Exit;
    var Col := Floor(X / SlotW);
    var RowIdx := Floor(Y / TileH);
    if (Col < 0) or (Col >= Cols) then
      Exit;
    Result := RowIdx * Cols + Col;
    if (Result < 0) or (Result >= TotalCount) then
      Exit(-1);
    var ItemL := Col * SlotW + PadX;
    var ItemT := RowIdx * TileH;
    if (X < ItemL) or (X >= ItemL + TS) or (Y < ItemT) or
       (Y >= ItemT + TS + TILE_TEXT_ZONE) then
      Result := -1;
  end;
end;

procedure TFilePanel.BuildChrome;
var
  ButtonsLayout: TLayout;
  FooterLine: TRectangle;

  function CreateIconButton(const AText: string; AOnClick: TNotifyEvent): TRectangle;
  begin
    Result := TRectangle.Create(Self);
    Result.Parent := ButtonsLayout;
    Result.Align := TAlignLayout.Left;
    Result.Width := 28;
    Result.Margins.Rect := TRectF.Create(2, 2, 0, 2);
    Result.XRadius := 5;
    Result.YRadius := 5;
    Result.Fill.Kind := TBrushKind.Solid;
    Result.Fill.Color := TAlphaColors.Null;
    Result.Stroke.Kind := TBrushKind.None;
    Result.Cursor := crHandPoint;
    Result.OnClick := AOnClick;
    Result.OnMouseEnter := IconBtnEnter;
    Result.OnMouseLeave := IconBtnLeave;

    var LText := TText.Create(Result);
    LText.Parent := Result;
    LText.Align := TAlignLayout.Client;
    LText.TextSettings.HorzAlign := TTextAlign.Center;
    LText.TextSettings.VertAlign := TTextAlign.Center;
    LText.Font.Family := FluentIconFamily;
    LText.Font.Size := 14;
    LText.TextSettings.FontColor := FColors.TextColor;
    LText.Text := AText;
    LText.HitTest := False;
  end;

begin
  Self.Align := TAlignLayout.Client;
  Self.Padding.Rect := TRectF.Create(4, 4, 4, 4);

  FCard := TRectangle.Create(Self);
  FCard.Parent := Self;
  FCard.Align := TAlignLayout.Client;
  FCard.XRadius := 10;
  FCard.YRadius := 10;
  FCard.Corners := AllCorners;
  FCard.Fill.Kind := TBrushKind.Solid;
  FCard.Fill.Color := TAlphaColors.Null;
  FCard.Stroke.Kind := TBrushKind.Solid;
  FCard.Stroke.Color := FColors.CardStroke;
  FCard.Stroke.Thickness := 1;
  FCard.ClipChildren := True;

  FFooterPanel := TRectangle.Create(Self);
  FFooterPanel.Parent := FCard;
  FFooterPanel.Align := TAlignLayout.Bottom;
  FFooterPanel.Height := 32;
  FFooterPanel.Fill.Kind := TBrushKind.Solid;
  FFooterPanel.Fill.Color := FColors.HeaderBackground;
  FFooterPanel.Stroke.Kind := TBrushKind.None;
  FFooterPanel.HitTest := True;

  FooterLine := TRectangle.Create(Self);
  FooterLine.Parent := FFooterPanel;
  FooterLine.Align := TAlignLayout.Top;
  FooterLine.Height := 1;
  FooterLine.Stroke.Kind := TBrushKind.None;
  FooterLine.Fill.Kind := TBrushKind.Solid;
  FooterLine.Fill.Color := FColors.DividerColor;
  FooterLine.HitTest := False;
  FooterLine.Tag := 1;

  FStatusText := TText.Create(Self);
  FStatusText.Parent := FFooterPanel;
  FStatusText.Align := TAlignLayout.Client;
  FStatusText.TextSettings.HorzAlign := TTextAlign.Leading;
  FStatusText.TextSettings.VertAlign := TTextAlign.Center;
  FStatusText.TextSettings.Font.Family := FluentFontFamily;
  FStatusText.TextSettings.Font.Size := 11;
  FStatusText.TextSettings.FontColor := FColors.SubTextColor;
  FStatusText.Margins.Rect :=  TRectF.Create(12, 0, 4, 0);
  FStatusText.HitTest := False;
  ApplyFluentText(FStatusText, 11, False);

  ButtonsLayout := TLayout.Create(Self);
  ButtonsLayout.Parent := FFooterPanel;
  ButtonsLayout.Align := TAlignLayout.Right;
  ButtonsLayout.Width := 96;
  ButtonsLayout.Margins.Rect := TRectF.Create(0, 2, 6, 2);

  FBtnBranch := CreateIconButton(#$E838, BtnBranchClick);
  FBtnBranch.Visible := False;
  FBtnTiles := CreateIconButton('', BtnTilesClick);
  FBtnDetails := CreateIconButton('', BtnDetailsClick);
  FBtnQuickView := CreateIconButton('', BtnQuickViewClick);
  TrHint(FBtnBranch, 'panel.hint.branch');
  TrHint(FBtnTiles, 'cmd.tiles');
  TrHint(FBtnDetails, 'cmd.details');
  TrHint(FBtnQuickView, 'cmd.quickview');


  FChromeStack := TLayout.Create(Self);
  FChromeStack.Parent := FCard;
  FChromeStack.Align := TAlignLayout.Top;

  FTabsBar := TCustomTabsBar.Create(FChromeStack);
  FTabsBar.OnTabChange := HandleTabChange;
  FTabsBar.OnTabClose := HandleTabClose;
  FTabsBar.OnTabAdd := HandleTabAdd;
  FTabsBar.OnTabReorder := HandleTabReorder;
  FTabsBar.OnTabDragQuery := HandleTabDragQuery;
  FTabsBar.OnPointerDown := ChromePointerDown;

  { Адрес + заголовок колонок — один блок. Заголовок всегда виден (и в плитках). }
  FPathAndHeader := TRectangle.Create(Self);
  FPathAndHeader.Parent := FChromeStack;
  FPathAndHeader.Align := TAlignLayout.Top;
  FPathAndHeader.Height := 50;
  FPathAndHeader.Margins.Rect := TRectF.Create(0, 0, 0, 0);
  FPathAndHeader.Padding.Rect := TRectF.Create(8, 2, 8, 2);
  FPathAndHeader.XRadius := 0;
  FPathAndHeader.YRadius := 0;
  FPathAndHeader.Fill.Kind := TBrushKind.Solid;
  FPathAndHeader.Fill.Color := FColors.HeaderBackground;
  FPathAndHeader.Stroke.Kind := TBrushKind.None;
  FPathAndHeader.ClipChildren := True;

  FTopBar := TRectangle.Create(Self);
  FTopBar.Parent := FPathAndHeader;
  { MostTop всегда выше Align.Top. Иначе скрытая полоса сети с Y=0
    при показе встаёт над строкой пути: FMX сортирует Top по координате. }
  FTopBar.Align := TAlignLayout.MostTop;
  FTopBar.Height := 22;
  FTopBar.Stroke.Kind := TBrushKind.None;
  FTopBar.Fill.Kind := TBrushKind.Solid;
  FTopBar.Fill.Color := TAlphaColors.Null;
  FTopBar.ShowHint := False;
  FTopBar.Hint := '';

  FBtnBack := TFluentButton.Create(Self);
  FBtnBack.Setup(FTopBar, '', '', fbkSubtle, BtnBackClick);
  FBtnBack.Align := TAlignLayout.Left;
  FBtnBack.Width := 28;
  FBtnBack.Margins.Rect := TRectF.Create(0, 1, 0, 1);
  TrHint(FBtnBack, 'panel.hint.back');
  FBtnBack.ApplyTheme(FColors);

  FBtnForward := TFluentButton.Create(Self);
  FBtnForward.Setup(FTopBar, '', '', fbkSubtle, BtnForwardClick);
  FBtnForward.Align := TAlignLayout.Left;
  FBtnForward.Width := 28;
  FBtnForward.Margins.Rect := TRectF.Create(0, 1, 2, 1);
  TrHint(FBtnForward, 'panel.hint.forward');
  FBtnForward.ApplyTheme(FColors);

  FBtnHome := TFluentButton.Create(Self);
  FBtnHome.Setup(FTopBar, #$E80F, '', fbkSubtle, HomeClick);
  FBtnHome.Align := TAlignLayout.Left;
  FBtnHome.Width := 28;
  FBtnHome.Margins.Rect := TRectF.Create(0, 1, 2, 1);
  TrHint(FBtnHome, 'panel.hint.home');
  FBtnHome.Visible := False;
  FBtnHome.ApplyTheme(FColors);
  StyleHomeGlyph;
  for var Hi := 0 to FBtnHome.ChildrenCount - 1 do
    for var Hj := 0 to FBtnHome.Children[Hi].ChildrenCount - 1 do
      if FBtnHome.Children[Hi].Children[Hj] is TText then
      begin
        TText(FBtnHome.Children[Hi].Children[Hj]).Font.Family := FluentIconFamily;
        TText(FBtnHome.Children[Hi].Children[Hj]).TextSettings.Font.Family :=
          FluentIconFamily;
      end;

  FCrumbsBox := THorzScrollBox.Create(Self);
  FCrumbsBox.Parent := FTopBar;
  FCrumbsBox.Align := TAlignLayout.Client;
  FCrumbsBox.ShowScrollBars := False;
  FCrumbsBox.Margins.Rect := TRectF.Create(4, 0, 6, 0);
  FCrumbsBox.HitTest := True;
  FCrumbsBox.ShowHint := False;
  FCrumbsBox.Hint := '';
  FCrumbsBox.OnMouseDown := CrumbsMouseDown;
  FCrumbsBox.OnMouseMove := CrumbsMouseMove;
  FCrumbsBox.OnMouseLeave := CrumbsMouseLeave;
  FCrumbsBox.OnResize := CrumbsBoxResize;
  FCrumbHoverIdx := -1;

  FCrumbsHost := TLayout.Create(Self);
  FCrumbsHost.Parent := FCrumbsBox;
  FCrumbsHost.Align := TAlignLayout.None;
  FCrumbsHost.HitTest := False;
  FCrumbsHost.ShowHint := False;
  FCrumbsHost.Hint := '';
  FCrumbsHost.ClipChildren := True;
  FCrumbsHost.Height := 22;

  FPathEdit := TFluentEdit.Create(Self);
  FPathEdit.Parent := FTopBar;
  FPathEdit.Align := TAlignLayout.Client;
  FPathEdit.Margins.Rect := TRectF.Create(2, 2, 4, 2);
  FPathEdit.Visible := False;
  FPathEdit.OnKeyDown := PathEditKeyDown;
  FPathEdit.OnSubmit := PathEditSubmit;
  FPathEdit.OnExit := PathEditExit;
  ApplyPathEditTheme;

  FHeaderBar := TRectangle.Create(Self);
  FHeaderBar.Parent := FPathAndHeader;
  FHeaderBar.Align := TAlignLayout.Client;
  FHeaderBar.Fill.Kind := TBrushKind.Solid;
  FHeaderBar.Fill.Color := FColors.HeaderBackground;
  FHeaderBar.Stroke.Kind := TBrushKind.None;

  FHeaderPaint := TPaintBox.Create(Self);
  FHeaderPaint.Parent := FHeaderBar;
  FHeaderPaint.Align := TAlignLayout.Client;
  FHeaderPaint.OnPaint := HeaderPaint;
  FHeaderPaint.OnMouseDown := HeaderMouseDown;
  FHeaderPaint.Cursor := crHandPoint;

  FNetBar := TRectangle.Create(Self);
  FNetBar.Parent := FPathAndHeader;
  FNetBar.Align := TAlignLayout.Top;
  FNetBar.Height := 34;
  FNetBar.Visible := False;
  FNetBar.Stroke.Kind := TBrushKind.None;
  FNetBar.Fill.Kind := TBrushKind.Solid;
  FNetBar.Fill.Color := TAlphaColors.Null;
  FNetBar.Position.Y := 28;
  FNetSubnet := TFluentEdit.Create(Self);
  FNetSubnet.Parent := FNetBar;
  FNetSubnet.Align := TAlignLayout.Left;
  FNetSubnet.Width := 168;
  FNetSubnet.Margins.Rect := TRectF.Create(0, 4, 0, 4);
  FNetSubnet.FillMode := fefSubtle;
  FNetSubnet.Placeholder := '192.168.0.1-254';
  FNetSubnet.OnSubmit := NetScanClick;
  FNetSubnet.ApplyTheme(FColors);
  FNetScan := CreateFluentButton(Self, FNetBar, #$E768, L('panel.net.scan'), fbkStandard, 168,
    NetScanClick);
  FNetScan.Align := TAlignLayout.Left;
  FNetScan.Margins.Rect := TRectF.Create(6, 4, 0, 4);
  FNetScan.Position.X := 200;
  FNetScan.ApplyTheme(FColors);
  FNetStop := CreateFluentButton(Self, FNetBar, #$E71A, L('panel.net.stop'), fbkSubtle, 96, NetStopClick);
  TrButton(FNetStop, 'panel.net.stop');
  FNetStop.Align := TAlignLayout.Left;
  FNetStop.Margins.Rect := TRectF.Create(6, 4, 6, 4);
  FNetStop.Position.X := 400;
  FNetStop.Enabled := False;
  FNetStop.ApplyTheme(FColors);
  FNetAdd := TFluentEdit.Create(Self);
  FNetAdd.Parent := FNetBar;
  FNetAdd.Align := TAlignLayout.Client;
  FNetAdd.Margins.Rect := TRectF.Create(0, 4, 0, 4);
  FNetAdd.FillMode := fefSubtle;
  TrPrompt(FNetAdd, 'panel.net.add');
  FNetAdd.OnSubmit := NetAddSubmit;
  FNetAdd.ApplyTheme(FColors);
  FNetSubnet.Align := TAlignLayout.None;
  FNetScan.Align := TAlignLayout.None;
  FNetStop.Align := TAlignLayout.None;
  FNetSubnet.Position.X := 0;
  FNetScan.Position.X := 200;
  FNetStop.Position.X := 400;
  FNetSubnet.Index := 0;
  FNetScan.Index := 1;
  FNetStop.Index := 2;
  FNetAdd.Index := 3;
  FNetSubnet.Align := TAlignLayout.Left;
  FNetScan.Align := TAlignLayout.Left;
  FNetStop.Align := TAlignLayout.Left;

  FDriveBar := TDriveBar.Create(Self);
  FDriveBar.Parent := FChromeStack;
  FDriveBar.Align := TAlignLayout.Top;
  FDriveBar.Margins.Rect := TRectF.Create(0, 0, 0, 0);
  FDriveBar.OnDriveClick := DriveBarClick;
  FDriveBar.OnDriveContext := DriveBarContext;
  FDriveBar.OnPlacesChanged := HandlePlacesChanged;
  FDriveBar.OnPointerDown := ChromePointerDown;
  FDriveBar.ApplyTheme(FColors);

  UpdateChromeStackHeight;
  LockChromeOrder;
  Self.OnMouseWheel := PanelMouseWheel;
  Self.OnResize := PanelonResize;
  BindDragEvents(Self);
  if Assigned(FCard) then
    BindDragEvents(FCard);
  if Assigned(FHeaderBar) then
    BindDragEvents(FHeaderBar);
  if Assigned(FHeaderPaint) then
    BindDragEvents(FHeaderPaint);
  if Assigned(FCrumbsBox) then
    BindDragEvents(FCrumbsBox);
  if Assigned(FFooterPanel) then
    BindDragEvents(FFooterPanel);

  FPreview := TFilePreview.Create(Self);
  FPreview.Parent := FCard;
  FPreview.Align := TAlignLayout.Client;
  FPreview.Visible := False;
  FPreview.ShowCloseButton := True;
  FPreview.OnClose := PreviewCloseClick;
  FPreview.OnDiskChanged := PreviewDiskChanged;
  FPreview.ApplyTheme(FColors);
  UpdateHistoryButtons;
  ApplyDriveHomeLayout;
end;

procedure TFilePanel.BtnDetailsClick(Sender: TObject);
begin
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if Assigned(FOnStatusView) then
    FOnStatusView(Self, vmDetails)
  else if ViewMode <> vmDetails then
    SetViewMode(vmDetails);
end;

procedure TFilePanel.BtnTilesClick(Sender: TObject);
begin
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if Assigned(FOnStatusView) then
    FOnStatusView(Self, vmTiles)
  else if ViewMode <> vmTiles then
    SetViewMode(vmTiles);
end;

procedure TFilePanel.BtnQuickViewClick(Sender: TObject);
var
  FocusedEntry: TFileEntry;
begin
  if Assigned(FOnQuickView) then
  begin
    if GetFocusedEntry(FocusedEntry) then
      FOnQuickView(Self, EntryViewPath(FocusedEntry))
    else
      FOnQuickView(Self, GetCurrentPathImpl);
  end;
end;

procedure TFilePanel.BtnBranchClick(Sender: TObject);
begin
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  ToggleBranchView;
end;

procedure NotifyPreviewSaved(Sender: TObject);
var
  Path: string;
  I: Integer;

  procedure Walk(AObj: TFmxObject);
  var
    J: Integer;
    Panel: TFilePanel;
    Dir: string;
  begin
    if AObj = nil then
      Exit;
    if AObj is TFilePanel then
    begin
      Panel := TFilePanel(AObj);
      Dir := ExtractFilePath(Path);
      if SameText(IncludeTrailingPathDelimiter(Dir),
                  IncludeTrailingPathDelimiter(Panel.CurrentPath)) then
      begin
        Panel.InvalidateView;
        if Assigned(Panel.FThumbTimer) then
          Panel.FThumbTimer.Enabled := True;
        Panel.Refresh(Path);
      end;
    end;
    for J := 0 to AObj.ChildrenCount - 1 do
      Walk(AObj.Children[J]);
  end;

begin
  if not (Sender is TFilePreview) then
    Exit;
  Path := TFilePreview(Sender).LastSavedPath;
  if Path = '' then
    Path := TFilePreview(Sender).FilePath;
  if Path = '' then
    Exit;
  for I := 0 to Screen.FormCount - 1 do
    Walk(Screen.Forms[I]);
end;

procedure TFilePanel.PreviewDiskChanged(Sender: TObject);
begin
  NotifyPreviewSaved(Sender);
end;

function TFilePanel.PreviewEditKey(var Key: Word; Shift: TShiftState): Boolean;
begin
  Result := Assigned(FPreview) and FPreview.Visible and
    (FPreview.HandleFontKey(Key, Shift) or FPreview.HandleImageKey(Key, Shift));
end;

procedure TFilePanel.PreviewCloseClick(Sender: TObject);
begin
  HidePreview;
end;

procedure TFilePanel.NotifyCursorChange;
begin
  if Assigned(FOnCursorChange) then
    FOnCursorChange(Self);
end;

function TFilePanel.IsPreviewActive: Boolean;
begin
  Result := Assigned(FPreview) and FPreview.Visible;
end;

function TFilePanel.PreviewWidthFloor: Single;
begin
  if IsPreviewActive then
    Result := MediaChromeMinWidth
  else
    Result := 0;
end;

function TFilePanel.PreviewHasFocus: Boolean;
begin
  Result := Assigned(FPreview) and FPreview.Visible and FPreview.HasKeyboardFocus;
end;

function TFilePanel.PreviewMediaSpace: Boolean;
begin
  Result := IsPreviewActive and FPreview.TryMediaSpace;
end;

procedure TFilePanel.SyncPreviewList;
var
  I: Integer;
begin
  { Полупрозрачный фон просмотра не должен смешиваться со списком.
    Список прячем: сквозь стекло виден только материал окна. }
  for I := 0 to FTabs.Count - 1 do
    if Assigned(FTabs[I].ContainerLayout) then
      FTabs[I].ContainerLayout.Visible :=
        (not IsPreviewActive) and (I = FActiveTabIndex);
end;

procedure TFilePanel.ApplyPreviewChrome;
begin
  { Только пока колонка открыта. Соседнюю панель и детей хрому не трогаем:
    диски и крошки остаются как их выставили свои настройки. }
  if not Assigned(FChromeStack) or not IsPreviewActive then
    Exit;
  FChromeStack.Visible := not (Assigned(FSettings) and FSettings.PreviewFill);
end;

procedure TFilePanel.ShowPreview(const APath: string);
var
  Was: Boolean;
begin
  if FPreview = nil then
    Exit;
  Was := FPreview.Visible;
  FPreview.Visible := True;
  FPreview.BringToFront;
  SyncPreviewList;
  ApplyPreviewChrome;
  FPreview.LoadFile(APath);
  UpdateViewButtons;
  if not Was and Assigned(FOnPreviewActive) then
    FOnPreviewActive(Self);
end;

procedure TFilePanel.HidePreview;
var
  Was: Boolean;
begin
  if FPreview = nil then
    Exit;
  Was := FPreview.Visible;
  FPreview.ClearPreview;
  FPreview.Visible := False;
  if Assigned(FChromeStack) then
    FChromeStack.Visible := True;
  SyncPreviewList;
  UpdateViewButtons;
  if Was and Assigned(FOnPreviewActive) then
    FOnPreviewActive(Self);
end;

procedure TFilePanel.PreviewFile(const APath: string);
begin
  if (FPreview = nil) or not FPreview.Visible then
    Exit;
  FPreview.LoadFile(APath);
end;

procedure TFilePanel.BtnBackClick(Sender: TObject);
begin
  HistoryBack;
end;

procedure TFilePanel.BtnForwardClick(Sender: TObject);
begin
  HistoryForward;
end;

procedure TFilePanel.IconBtnEnter(Sender: TObject);
begin
  if Sender is TRectangle then
    TRectangle(Sender).Fill.Color := FColors.ControlFillHover;
end;

procedure TFilePanel.IconBtnLeave(Sender: TObject);
begin
  UpdateViewButtons;
end;

procedure TFilePanel.UpdateViewButtons;

  procedure Mark(ABtn: TRectangle; AOn: Boolean);
  begin
    if not Assigned(ABtn) or ABtn.IsMouseOver then
      Exit;
    if AOn then
      ABtn.Fill.Color := FColors.AccentSubtle
    else
      ABtn.Fill.Color := TAlphaColors.Null;
  end;

begin
  Mark(FBtnDetails, ViewMode = vmDetails);
  Mark(FBtnTiles, ViewMode = vmTiles);
  Mark(FBtnQuickView, IsPreviewActive);
  Mark(FBtnBranch, IsBranchView);
end;

function TFilePanel.BranchButtonWanted: Boolean;
var
  Entries: uFileModel.TFileEntryList;
  Entry: TFileEntry;
  Path: string;
begin
  Path := GetCurrentPathImpl;
  if IsVibeNetworkPath(Path) or IsUncPath(Path) or IsRemotePath(Path) then
    Exit(False);
  { Розкрита гілка не містить рядків-папок. Ховає кнопку лише їх відсутність. }
  if IsBranchView then
    Exit(True);
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit(False);
  if not FTabs[FActiveTabIndex].Loaded then
  begin
    if Assigned(FBtnBranch) then
      Exit(FBtnBranch.Visible);
    Exit(False);
  end;
  Entries := FTabs[FActiveTabIndex].Entries;
  if not Assigned(Entries) then
    Exit(False);
  for Entry in Entries do
    if Entry.IsDirectory then
      Exit(True);
  Result := False;
end;

procedure TFilePanel.SyncStatusButtons;
var
  Box: TControl;
  N: Integer;
  W, OldW: Single;
  ShowBranch: Boolean;
begin
  if FDestroying then
    Exit;
  ShowBranch := BranchButtonWanted;
  UpdateViewButtons;
  if not (Assigned(FBtnDetails) and (FBtnDetails.Parent is TControl)) then
  begin
    if Assigned(FBtnBranch) then
      FBtnBranch.Visible := ShowBranch;
    Exit;
  end;
  Box := TControl(FBtnDetails.Parent);
  N := 0;
  if ShowBranch then
    Inc(N);
  if Assigned(FBtnTiles) and FBtnTiles.Visible then
    Inc(N);
  if Assigned(FBtnDetails) and FBtnDetails.Visible then
    Inc(N);
  if Assigned(FBtnQuickView) and FBtnQuickView.Visible then
    Inc(N);
  { 28 і ліве поле 2. Запас 6 лишає три кнопки на колишніх 96. }
  if N = 0 then
    W := 0
  else
    W := N * 30 + 6;
  OldW := Box.Width;
  if (not Assigned(FBtnBranch) or (FBtnBranch.Visible = ShowBranch)) and
     (Abs(OldW - W) <= 0.5) then
    Exit;
  Box.BeginUpdate;
  try
    if Assigned(FBtnBranch) then
      FBtnBranch.Visible := ShowBranch;
    Box.Width := W;
  finally
    Box.EndUpdate;
  end;
  if (Abs(OldW - W) > 0.5) and Assigned(FOnStatusChrome) then
    FOnStatusChrome(Self);
end;

procedure TFilePanel.LockChromeOrder;
begin
  { Align.Top: первый в списке — сверху. SendToBack в обратном порядке. }
  if Assigned(FPathAndHeader) then
    FPathAndHeader.SendToBack;
  if Assigned(FTabsBar) and Assigned(FTabsBar.Container) then
    FTabsBar.Container.SendToBack;
  if Assigned(FDriveBar) then
    FDriveBar.SendToBack;
end;

procedure TFilePanel.UpdateChromeStackHeight;
var
  H: Single;
begin
  if not Assigned(FChromeStack) then
    Exit;
  H := 0;
  if Assigned(FDriveBar) then
    H := H + FDriveBar.Height + FDriveBar.Margins.Top + FDriveBar.Margins.Bottom;
  if Assigned(FTabsBar) and Assigned(FTabsBar.Container) then
    H := H + FTabsBar.Container.Height;
  if Assigned(FPathAndHeader) then
    H := H + FPathAndHeader.Height + FPathAndHeader.Margins.Top +
      FPathAndHeader.Margins.Bottom;
  FChromeStack.Height := H;
  LockChromeOrder;
end;

function TFilePanel.DriveClickKey(const ARoot: string): string;
begin
  Result := DriveMemoryKey(ARoot);
  if Result = '' then
    Result := LowerCase(ExcludeTrailingPathDelimiter(ARoot));
end;

procedure TFilePanel.RememberDrivePath(const APath: string);
var
  Key, Best: string;
  Pair: TPair<string, string>;
begin
  if not Assigned(FDriveLast) then
    Exit;
  if (APath = '') or IsThisPCPath(APath) or IsVibeNetworkPath(APath) then
    Exit;
  Key := DriveMemoryKey(APath);
  if Key <> '' then
  begin
    FDriveLast.AddOrSetValue(Key, APath);
    Exit;
  end;
  Best := '';
  for Pair in FDriveLast do
    if (Pair.Key <> '') and
       (StartsText(IncludeTrailingPathDelimiter(Pair.Key), APath) or
        StartsText(IncludeTrailingPathDelimiter(APath), Pair.Key) or
        SameText(ExcludeTrailingPathDelimiter(Pair.Key),
          ExcludeTrailingPathDelimiter(APath))) then
      if Length(Pair.Key) > Length(Best) then
        Best := Pair.Key;
  if Best <> '' then
    FDriveLast.AddOrSetValue(Best, APath);
end;

function TFilePanel.ResolveDriveTarget(const ARoot: string): string;
var
  Key, Last, Walk: string;
begin
  Result := ARoot;
  if (ARoot = '') or not Assigned(FDriveLast) then
    Exit;
  Key := DriveClickKey(ARoot);
  if (Key = '') or not FDriveLast.TryGetValue(Key, Last) then
    Exit;
  Last := Trim(Last);
  if Last = '' then
    Exit;
  Walk := Last;
  while (Walk <> '') and not IsListablePath(Walk) do
  begin
    if SameText(ExcludeTrailingPathDelimiter(Walk),
         ExcludeTrailingPathDelimiter(ARoot)) then
      Break;
    Walk := ParentOfBrowsablePath(Walk);
  end;
  if (Walk <> '') and IsListablePath(Walk) then
    Result := Walk
  else if IsListablePath(ARoot) then
    Result := ARoot;
end;

function PanelWindow(APanel: TFilePanel): NativeUInt;
var
  Root: TFmxObject;
begin
  Result := 0;
  if APanel = nil then
    Exit;
  Root := APanel;
  while (Root <> nil) and not (Root is TCommonCustomForm) do
    Root := Root.Parent;
  {$IFDEF MSWINDOWS}
  if Root is TCommonCustomForm then
    Result := NativeUInt(FormToHWND(TCommonCustomForm(Root)));
  {$ENDIF}
end;

procedure TFilePanel.EnsureNetSession;
begin
  if FNet = nil then
  begin
    FNet := TNetworkSession.Create;
    FNet.OnChange := NetSessionChanged;
    FNet.OnPrefs := NetPrefsChanged;
    if FSettings <> nil then
      FNet.LoadPrefs(FSettings.NetworkLastSubnet, FSettings.NetworkHistory);
    if Assigned(FNetSubnet) and (FNetSubnet.Text = '') then
      FNetSubnet.Text := FNet.ResolvedSubnet;
  end;
  FNet.SetOwnerWindow(PanelWindow(Self));
end;

procedure TFilePanel.ShowNetBar(AOn: Boolean);
begin
  if not Assigned(FNetBar) or not Assigned(FPathAndHeader) then
    Exit;
  FNetBar.Visible := AOn;
  if AOn then
    FPathAndHeader.Height := 84
  else
    FPathAndHeader.Height := 50;
  UpdateChromeStackHeight;
  SyncNetButtons;
end;

procedure TFilePanel.SyncNetButtons;
var
  Busy: Boolean;
begin
  Busy := Assigned(FNet) and FNet.Scanning;
  if Assigned(FNetStop) then
    FNetStop.Enabled := Busy;
  if Assigned(FNetScan) then
  begin
    if Busy then
      FNetScan.SetCaption(L('panel.net.scanning'))
    else
      FNetScan.SetCaption(L('panel.net.scan'));
  end;
end;

procedure TFilePanel.StoreNetPrefs;
begin
  if (FSettings = nil) or (FNet = nil) or FDestroying then
    Exit;
  FSettings.NetworkLastSubnet := FNet.Subnet;
  FSettings.NetworkHistory := FNet.HistoryText;
  FSettings.SaveNetwork;
end;

procedure TFilePanel.NetPrefsChanged(Sender: TObject);
begin
  StoreNetPrefs;
end;

procedure TFilePanel.NetSessionChanged(Sender: TObject);
begin
  if FDestroying or not IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;
  { Кожен вузол і кожен рядок WNet інакше перебудовує список на UI. }
  if not Assigned(FNetListTimer) then
  begin
    PublishNetworkList;
    Exit;
  end;
  if FNetListTimer.Enabled then
    Exit;
  FNetListTimer.Interval := 120;
  FNetListTimer.Enabled := True;
end;

procedure TFilePanel.NetListTick(Sender: TObject);
begin
  if Assigned(FNetListTimer) then
    FNetListTimer.Enabled := False;
  if FDestroying or not IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;
  PublishNetworkList;
end;

procedure TFilePanel.NetScanClick(Sender: TObject);
var
  Range: string;
begin
  EnsureNetSession;
  Range := '';
  if Assigned(FNetSubnet) then
    Range := Trim(FNetSubnet.Text);
  if Range = '' then
  begin
    Range := FNet.ResolvedSubnet;
    if Assigned(FNetSubnet) then
      FNetSubnet.Text := Range;
  end;
  FNet.Scan(Range);
end;

procedure TFilePanel.NetStopClick(Sender: TObject);
begin
  if FNet <> nil then
    FNet.Stop;
end;

procedure TFilePanel.NetAddSubmit(Sender: TObject);
begin
  if (FNetAdd = nil) or (Trim(FNetAdd.Text) = '') then
    Exit;
  EnsureNetSession;
  FNet.AddAddress(Trim(FNetAdd.Text));
  FNetAdd.Text := '';
end;

procedure TFilePanel.NoteOpenedUnc(const APath: string);
begin
  if FDestroying or not IsUncPath(APath) or IsVibeNetworkPath(APath) then
    Exit;
  EnsureNetSession;
  if FNet <> nil then
    FNet.NoteOpened(APath);
end;

function TFilePanel.NetEntryAt(AVisual: Integer; out AEntry: TFileEntry): Boolean;
var
  Actual: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  Result := False;
  AEntry := Default(TFileEntry);
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit;
  if not VisualToActual(AVisual, Actual) then
    Exit;
  if (Actual < 0) or (Actual >= Entries.Count) then
    Exit;
  AEntry := Entries[Actual];
  Result := True;
end;

function TFilePanel.NetHeadRow(AVisual: Integer): Boolean;
var
  E: TFileEntry;
begin
  Result := NetEntryAt(AVisual, E) and SameText(E.IconKey, '#nethead');
end;

function TFilePanel.NetRecentHead(AVisual: Integer): Boolean;
var
  E: TFileEntry;
begin
  Result := NetEntryAt(AVisual, E) and SameText(E.FullPath, 'nethead://recent');
end;

function TFilePanel.NetRecentVisual(AVisual: Integer): Boolean;
var
  E: TFileEntry;
begin
  Result := IsVibeNetworkRoot(GetCurrentPathImpl) and (FNet <> nil) and
    NetEntryAt(AVisual, E) and FNet.IsRecentRow(E.FullPath);
end;

procedure TFilePanel.ShowNetClearMenu;
begin
  if FNetHistMenu = nil then
  begin
    FNetHistMenu := TFluentPopupMenu.Create(Self);
    FNetHistMenu.Parent := Self;
  end;
  FNetHistMenu.ClearItems;
  FNetHistMenu.AddItem(L('panel.net.clear'), '', NetHistClearClick);
  FNetHistMenu.ApplyTheme(FColors);
  FNetHistMenu.PopupAtCursor;
end;

procedure TFilePanel.NetHistForgetClick(Sender: TObject);
var
  Sel: TArray<TFileEntry>;
  I: Integer;
  InSel: Boolean;
begin
  if (FNet = nil) or (FNetHistPath = '') then
    Exit;
  InSel := False;
  Sel := SelectedEntries;
  for I := 0 to High(Sel) do
    if SameText(Sel[I].FullPath, FNetHistPath) and
       FNet.IsRecentRow(Sel[I].FullPath) then
    begin
      InSel := True;
      Break;
    end;
  if InSel then
    TryForgetNetworkRecent
  else
    FNet.Forget(FNetHistPath);
end;

procedure TFilePanel.NetHistClearClick(Sender: TObject);
begin
  if FNet <> nil then
    FNet.ClearHistory;
end;

procedure TFilePanel.ApplyNetHint(AVisual: Integer);
var
  E: TFileEntry;
  Lines: string;
  PB: TPaintBox;
begin
  PB := CurrentPaintBox;
  if PB = nil then
    Exit;
  Lines := '';
  if IsVibeNetworkPath(GetCurrentPathImpl) and NetEntryAt(AVisual, E) and
     not SameText(E.IconKey, '#nethead') then
  begin
    Lines := E.DisplayName;
    if E.DisplayType <> '' then
      Lines := Lines + sLineBreak + E.DisplayType;
    if E.DisplaySize <> '' then
      Lines := Lines + sLineBreak + E.DisplaySize;
    if E.DisplayDate <> '' then
      Lines := Lines + sLineBreak + E.DisplayDate;
    if (E.FullPath <> '') and not SameText(E.FullPath, E.DisplayName) then
      Lines := Lines + sLineBreak + E.FullPath;
  end;
  if PB.Hint <> Lines then
    PB.Hint := Lines;
  PB.ShowHint := Lines <> '';
end;

function TFilePanel.TryForgetNetworkRecent: Boolean;
var
  Sel: TArray<TFileEntry>;
  I: Integer;
begin
  Result := False;
  if (FNet = nil) or not IsVibeNetworkRoot(GetCurrentPathImpl) then
    Exit;
  Result := True;
  Sel := SelectedEntries;
  for I := 0 to High(Sel) do
    if FNet.IsRecentRow(Sel[I].FullPath) then
      FNet.Forget(Sel[I].FullPath);
end;

function TFilePanel.NetSkipDrag(AVisual: Integer): Boolean;
var
  E: TFileEntry;
begin
  Result := False;
  if not IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;
  if not NetEntryAt(AVisual, E) then
    Exit;
  Result := SameText(E.IconKey, '#nethead') or SameText(E.IconKey, '#computer') or
    SameText(E.IconKey, '#router') or SameText(E.IconKey, '#ftp') or
    (StartsText('#stock:', E.IconKey) and not IsUncPath(E.FullPath)) or
    StartsText('network://', E.FullPath) or StartsText('ftp://', E.FullPath) or
    StartsText('ftps://', E.FullPath) or StartsText('sftp://', E.FullPath) or
    StartsText('http://', E.FullPath) or StartsText('https://', E.FullPath);
end;

function TFilePanel.NetColKind: Integer;
var
  P: string;
begin
  Result := 0;
  P := GetCurrentPathImpl;
  if not IsVibeNetworkPath(P) then
    Exit;
  if IsVibeNetworkRoot(P) then
    Exit(1);
  if StartsText('ftp://', P) or StartsText('ftps://', P) or
     StartsText('sftp://', P) or StartsText('http://', P) or
     StartsText('https://', P) then
    Exit;
  Result := 2;
end;

procedure TFilePanel.PublishNetworkList;
var
  Entries: uFileModel.TFileEntryList;
  Tab: TFileTab;
  Saved, Path: string;
  Hit: TFileEntry;
  Sel: TList<Integer>;
begin
  if FDestroying or (FNet = nil) then
    Exit;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  Path := FTabs[FActiveTabIndex].Path;
  if not IsVibeNetworkPath(Path) then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  Entries := Tab.Entries;
  if Entries = nil then
  begin
    Entries := uFileModel.TFileEntryList.Create;
    Tab.Entries := Entries;
  end;
  Saved := '';
  if Assigned(FSelectionManager) and
     NetEntryAt(FSelectionManager.CurrentIndex, Hit) then
    Saved := Hit.FullPath;
  Entries.Clear;
  FNet.SetOwnerWindow(PanelWindow(Self));
  if IsVibeNetworkRoot(Path) then
  begin
    FNet.TouchClassic;
    FNet.FillRoot(Entries);
  end
  else
    FNet.FillBrowse(Entries);
  Tab.Loaded := True;
  Tab.Loading := False;
  Tab.Stale := False;
  Tab.Offline := False;
  Tab.LoadError := '';
  Tab.Partial := False;
  FTabs[FActiveTabIndex] := Tab;
  Sel := GetCurrentSelectedIndices;
  if Assigned(Sel) then
    Sel.Clear;
  if FNameFilter <> '' then
    RebuildFilterMap
  else
    FFilterReady := False;
  if Assigned(FSelectionManager) then
    FPendingCursorIndex := FSelectionManager.CurrentIndex;
  ApplyCursorAfterLoad(Entries, Saved, Saved = '');
  RebuildContent;
  KeepFocusVisible;
  UpdateStatusText;
  ShowNetBar(IsVibeNetworkRoot(Path));
  SyncNetButtons;
  if FWatchEnabled then
    WatchTab(FActiveTabIndex);
end;

procedure TFilePanel.DriveBarClick(Sender: TObject; const ARoot: string);
var
  Target, Key: string;
begin
  CancelPathEdit;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if ARoot = '' then
    Exit;
  if IsRemotePath(ARoot) and (not IsUncPath(ARoot)) and
     (not NetworkDriveConnected(ARoot)) then
  begin
    ShowNotice(L('panel.link.lost'));
    Exit;
  end;
  if SameText(ARoot, '\\') or SameText(ARoot, 'Network') or SameText(ARoot, 'Сеть') or
     (StartsText('::{', ARoot) and SameText(ARoot, NetworkFolderPath)) then
  begin
    Navigate('network://');
    Exit;
  end;
  Target := ResolveDriveTarget(ARoot);
  if not IsListablePath(Target) then
    Target := ARoot;
  if not IsListablePath(Target) then
    Exit;
  Navigate(Target);
  Key := DriveClickKey(ARoot);
  if (Key <> '') and Assigned(FDriveLast) then
    FDriveLast.AddOrSetValue(Key, Target);
end;

procedure TFilePanel.OpenHomeFolder(const APath: string);
begin
  CancelPathEdit;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if APath = '' then
    Exit;
  if IsRemotePath(APath) and (not IsUncPath(APath)) and
     (not NetworkDriveConnected(APath)) then
  begin
    ShowNotice(L('panel.link.lost'));
    Exit;
  end;
  if IsListablePath(APath) then
    Navigate(APath)
  else
    ShowNotice(L('panel.folder.missing'));
end;

function HomeStayWndProc(Wnd: HWND; Msg: UINT; WParam: WPARAM; LParam: LPARAM): LRESULT; stdcall;
begin
  if Msg = WM_CLOSE then
    Exit(0);
  if (Msg = WM_NCACTIVATE) and (WParam = 0) then
    Exit(1);
  if GHomeStayOld <> nil then
    Result := CallWindowProc(GHomeStayOld, Wnd, Msg, WParam, LParam)
  else
    Result := DefWindowProc(Wnd, Msg, WParam, LParam);
end;

procedure TFilePanel.ShowRootMenu(const ARoot: string; AX, AY: Integer);
{$IFDEF MSWINDOWS}
var
  Wnd: HWND;
  Verb: string;
  Files: TArray<string>;
  Stay: HWND;
  OldProc: Pointer;
  I: Integer;
  Pop: TCommonCustomForm;
begin
  if not FHomeMenuGuard and Assigned(FOnActivate) then
    FOnActivate(Self);
  if ARoot = '' then
    Exit;
  Wnd := 0;
  if Root is TCommonCustomForm then
    Wnd := FormToHWND(TCommonCustomForm(Root));
  SetLength(Files, 1);
  Files[0] := ARoot;
  Stay := 0;
  OldProc := nil;
  if FHomeMenuGuard and Assigned(FHomePop) and (GHomeStayWnd = 0) then
    for I := 0 to Screen.PopupFormCount - 1 do
    begin
      Pop := Screen.PopupForms[I];
      if (Pop <> nil) and (Pop.Owner = FHomePop) then
      begin
        Stay := FormToHWND(Pop);
        Break;
      end;
    end;
  if Stay <> 0 then
  begin
    OldProc := Pointer(SetWindowLongPtr(Stay, GWLP_WNDPROC, NativeInt(@HomeStayWndProc)));
    GHomeStayWnd := Stay;
    GHomeStayOld := OldProc;
  end;
  try
    ShowExplorerContextMenu(Wnd, Files, AX, AY, FColors.IsDark, Verb);
  finally
    if (Stay <> 0) and (OldProc <> nil) and IsWindow(Stay) then
      SetWindowLongPtr(Stay, GWLP_WNDPROC, NativeInt(OldProc));
    if GHomeStayWnd = Stay then
    begin
      GHomeStayWnd := 0;
      GHomeStayOld := nil;
    end;
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TFilePanel.DriveBarContext(Sender: TObject; const ARoot: string);
{$IFDEF MSWINDOWS}
var
  Pt: TPoint;
begin
  GetCursorPos(Pt);
  ShowRootMenu(ARoot, Pt.X, Pt.Y);
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TFilePanel.SyncDriveBar;
begin
  if Assigned(FDriveBar) then
    FDriveBar.SetActivePath(GetCurrentPathImpl);
end;

type
  TDriveHomePopup = class(TPopup)
  protected
    procedure ApplyStyle; override;
  end;

procedure TDriveHomePopup.ApplyStyle;
begin
  inherited;
  Padding.Rect := TRectF.Create(0, 0, 0, 0);
end;

function DriveHomeTitle(const AInfo: TDriveInfo): string;
var
  Name: string;
begin
  Name := DrivePlaceName(AInfo);
  if AInfo.Letter <> '' then
    Result := AInfo.Letter + ' ' + Name
  else
    Result := Name;
end;

function DriveHomeFree(const AInfo: TDriveInfo): string;
begin
  if AInfo.Kind in [dkNetHood, dkDevice, dkNetwork] then
    Exit('');
  if not AInfo.Ready then
    Exit(L('drive.nodisk'));
  if AInfo.TotalBytes <= 0 then
    Exit('');
  Result := Lf('drive.free', [FormatFileSize(AInfo.FreeBytes)]);
end;

procedure TFilePanel.SetShowDriveHome(AShow: Boolean);
begin
  if not AShow then
    CloseDriveHome;
  if (FShowDriveHome = AShow) and Assigned(FBtnHome) and
     (FBtnHome.Visible = AShow) then
    Exit;
  FShowDriveHome := AShow;
  ApplyDriveHomeLayout;
end;

procedure TFilePanel.ApplyDriveHomeLayout;
const
  BarOn = 30;
  HeadOn = 58;
  BarOff = 22;
  HeadOff = 50;
var
  Show: Boolean;
  BarH, HeadH: Single;
  Changed: Boolean;
begin
  Show := FShowDriveHome;
  if Assigned(FBtnHome) then
    FBtnHome.Visible := Show;
  if Show then
  begin
    BarH := BarOn;
    HeadH := HeadOn;
  end
  else
  begin
    BarH := BarOff;
    HeadH := HeadOff;
    if Assigned(FBtnHome) then
      FBtnHome.SetSelected(False);
  end;
  Changed := False;
  if Assigned(FTopBar) and (Abs(FTopBar.Height - BarH) > 0.5) then
  begin
    FTopBar.Height := BarH;
    Changed := True;
  end;
  if Assigned(FPathAndHeader) and (Abs(FPathAndHeader.Height - HeadH) > 0.5) then
  begin
    FPathAndHeader.Height := HeadH;
    Changed := True;
  end;
  if not Changed then
    Exit;
  Realign;
  if Assigned(FCrumbsHost) then
    FCrumbsHost.Height := BarH;
  UpdateChromeStackHeight;
  RebuildBreadcrumbs;
  if Assigned(FCrumbsHost) and (FCrumbsHost.Height < BarH) then
    FCrumbsHost.Height := BarH;
end;

procedure TFilePanel.EnsureDriveHomePop;
begin
  if Assigned(FHomePop) then
    Exit;
  FHomePop := TDriveHomePopup.Create(Self);
  FHomePop.Parent := Self;
  FHomePop.ClipChildren := False;
  FHomePop.Padding.Rect := TRectF.Create(0, 0, 0, 0);
  FHomePop.Placement := TPlacement.Bottom;
  FHomePop.OnClosePopup := HomePopClosed;

  FHomeCard := TRectangle.Create(Self);
  FHomeCard.Parent := FHomePop;
  FHomeCard.Align := TAlignLayout.Client;
  FHomeCard.Margins.Rect := TRectF.Create(18, 14, 18, 22);
  FHomeCard.XRadius := 8;
  FHomeCard.YRadius := 8;
  FHomeCard.Stroke.Kind := TBrushKind.Solid;
  FHomeCard.Stroke.Thickness := 1;
  FHomeCard.Fill.Kind := TBrushKind.Solid;
  FHomeCard.Fill.Color := FColors.CardBackground;
  FHomeCard.Stroke.Color := FColors.CardStroke;
  FHomeCard.Padding.Rect := TRectF.Create(8, 8, 8, 8);
  FHomeCard.ClipChildren := False;

  FHomeShadow := TShadowEffect.Create(FHomeCard);
  FHomeShadow.Parent := FHomeCard;
  ApplyFluentShadow(FHomeShadow, FColors.IsDark);

  FHomeScroll := TVertScrollBox.Create(Self);
  FHomeScroll.Parent := FHomeCard;
  FHomeScroll.Align := TAlignLayout.Client;
  FHomeScroll.ShowScrollBars := False;
  FHomeScroll.ShowSizeGrip := False;
  FHomeScroll.AniCalculations.AutoShowing := False;
  FHomeScroll.OnResize := HomeScrollResize;
  FHomeScroll.OnViewportPositionChange := HomeScrollViewport;
  FHomeBar := TCustomFileScrollbar.Create(FHomeCard, FHomeScroll);
  FHomeBar.ApplyTheme(FColors);

  FHomeList := TLayout.Create(Self);
  FHomeList.Parent := FHomeScroll;
  FHomeList.Align := TAlignLayout.None;
  FHomeList.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
  FHomeList.HitTest := False;
  FHomeList.SetBounds(0, 0, 260, 0);
end;

function TFilePanel.DriveHomeMaxBody: Single;
var
  FormH, Bottom, Space: Single;
begin
  Result := 360;
  if not (Root is TCommonCustomForm) or not Assigned(FBtnHome) then
    Exit;
  FormH := TCommonCustomForm(Root).ClientHeight;
  Bottom := FBtnHome.AbsoluteRect.Bottom;
  Space := FormH - Bottom - 8 - 14 - 22;
  if Space < 48 then
    Space := 48;
  Result := Space;
end;

function TFilePanel.HomeFolderBitmap(const APath: string): FMX.Graphics.TBitmap;
var
  Entry: TFileEntry;
  Name: string;
  Stock: FMX.Graphics.TBitmap;
begin
  Result := nil;
  if IsRecycleBinPath(APath) then
  begin
    GetFileIconBitmap(APath, True, Result);
    if Assigned(Result) and (Result.Width > 0) then
      Exit;
    FreeAndNil(Result);
  end;
  if IsVibeNetworkRoot(APath) or IsVibeNetworkPath(APath) or
     SameText(APath, NetworkFolderPath) then
  begin
    Stock := CachedStockIcon(SIID_MYNETWORK);
    if Assigned(Stock) and (Stock.Width > 0) then
    begin
      Result := FMX.Graphics.TBitmap.Create;
      Result.Assign(Stock);
    end;
    Exit;
  end;
  if IsRemotePath(APath) or IsUncPath(APath) or UiSkipNetworkTouch(APath) then
  begin
    if IsDriveRoot(APath) then
      GetNetworkDriveIconBitmap(Result, NetworkDriveConnected(APath))
    else
      GetNetworkFolderIconBitmap(Result);
    Exit;
  end;
  { Windows 10: кэш типов сразу отдаёт обычную папку и запоминает её.
    В доке те же папки читаются через ExtractDockJumboRaw. }
  if (APath <> '') and (WindowsVersion < 11) then
  begin
    Result := HomeShellIcon(APath);
    if Assigned(Result) and (Result.Width > 0) then
      Exit;
    Result := nil;
  end;
  if (APath = '') or not Assigned(GlobalIconCache) then
    Exit;
  Entry := Default(TFileEntry);
  Name := ExtractFileName(ExcludeTrailingPathDelimiter(APath));
  if Name = '' then
    Name := APath;
  Entry.FullPath := APath;
  Entry.Name := Name;
  Entry.IsDirectory := True;
  PrepareFileEntry(Entry);
  Result := GlobalIconCache.GetForPaint(Entry, SelectIconBucket(20), IconSceneScale);
end;

procedure TFilePanel.RefreshHomeFolderIcons;
var
  I, J: Integer;
  Row: TFmxObject;
  Img: TImage;
  Bmp: FMX.Graphics.TBitmap;
begin
  if not Assigned(FHomeList) then
    Exit;
  for I := 0 to FHomeList.ControlsCount - 1 do
  begin
    Row := FHomeList.Controls[I];
    if not (Row is TRectangle) or (TRectangle(Row).Tag <> 2) then
      Continue;
    Img := nil;
    for J := 0 to Row.ChildrenCount - 1 do
      if Row.Children[J] is TImage then
      begin
        Img := TImage(Row.Children[J]);
        Break;
      end;
    if Img = nil then
      Continue;
    Bmp := HomeFolderBitmap(TRectangle(Row).TagString);
    if Assigned(Bmp) and (Bmp.Width > 0) then
    begin
      Img.Bitmap.Assign(Bmp);
      Img.Visible := True;
    end;
  end;
end;

procedure TFilePanel.AppendDriveHomeRow(AKind: Integer; const ACaption, APath: string;
  var AY: Single; ARowW: Single);
const
  RowH = 40;
  SepH = 13;
var
  Row, Line, XBtn: TRectangle;
  Title, XCap: TText;
  Icon: TImage;
  Bmp: FMX.Graphics.TBitmap;
begin
  if not Assigned(FHomeList) then
    Exit;
  if AKind = 0 then
  begin
    Line := TRectangle.Create(FHomeList);
    Line.Parent := FHomeList;
    Line.Align := TAlignLayout.None;
    Line.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
    Line.SetBounds(8, AY + 6, Max(0, ARowW - 16), 1);
    Line.HitTest := False;
    Line.Stroke.Kind := TBrushKind.None;
    Line.Fill.Kind := TBrushKind.Solid;
    Line.Fill.Color := FColors.CardStroke;
    AY := AY + SepH;
    Exit;
  end;

  Row := TRectangle.Create(FHomeList);
  Row.Parent := FHomeList;
  Row.Align := TAlignLayout.None;
  Row.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
  Row.SetBounds(0, AY, ARowW, RowH);
  Row.XRadius := 4;
  Row.YRadius := 4;
  Row.Stroke.Kind := TBrushKind.Solid;
  Row.Stroke.Thickness := 1;
  Row.Fill.Kind := TBrushKind.Solid;
  Row.Fill.Color := TAlphaColors.Null;
  Row.Stroke.Color := TAlphaColors.Null;
  Row.HitTest := True;
  Row.Cursor := crHandPoint;
  Row.Tag := 2;
  Row.TagString := APath;
  Row.OnMouseUp := HomeRowMouseUp;
  Row.OnMouseEnter := HomeRowEnter;
  Row.OnMouseLeave := HomeRowLeave;

  Title := TText.Create(Row);
  Title.Parent := Row;
  Title.Align := TAlignLayout.Client;
  Title.HitTest := False;
  Title.WordWrap := False;
  Title.TextSettings.WordWrap := False;
  Title.TextSettings.Trimming := TTextTrimming.Character;
  Title.Margins.Rect := TRectF.Create(2, 0, 4, 0);
  ApplyFluentText(Title, 13, False);
  Title.TextSettings.FontColor := FColors.TextColor;
  Title.TextSettings.HorzAlign := TTextAlign.Leading;
  Title.TextSettings.VertAlign := TTextAlign.Center;
  Title.Text := ACaption;

  XBtn := TRectangle.Create(Row);
  XBtn.Parent := Row;
  XBtn.Align := TAlignLayout.Right;
  XBtn.Width := 22;
  XBtn.Margins.Rect := TRectF.Create(0, 9, 6, 9);
  XBtn.XRadius := 4;
  XBtn.YRadius := 4;
  XBtn.Stroke.Kind := TBrushKind.None;
  XBtn.Fill.Kind := TBrushKind.Solid;
  XBtn.Fill.Color := TAlphaColors.Null;
  XBtn.HitTest := True;
  XBtn.Visible := False;
  XBtn.Tag := 7;
  XBtn.Cursor := crHandPoint;
  TrHint(XBtn, 'panel.hint.unpin');
  XBtn.OnMouseEnter := HomeUnpinEnter;
  XBtn.OnMouseLeave := HomeUnpinLeave;
  XBtn.OnMouseUp := HomeUnpinMouseUp;
  XCap := TText.Create(XBtn);
  XCap.Parent := XBtn;
  XCap.Align := TAlignLayout.Client;
  XCap.HitTest := False;
  XCap.Text := #$E711;
  XCap.TextSettings.Font.Family := FluentIconFamily;
  XCap.TextSettings.Font.Size := 10;
  XCap.TextSettings.FontColor := FColors.SubTextColor;
  XCap.TextSettings.HorzAlign := TTextAlign.Center;
  XCap.TextSettings.VertAlign := TTextAlign.Center;
  if AKind = 3 then
  begin
    XBtn.Tag := 8;
    XBtn.OnMouseUp := HomePinMouseUp;
    TrHint(XBtn, 'bin.pin');
    XCap.Text := #$E718;
  end;

  Icon := TImage.Create(Row);
  Icon.Parent := Row;
  Icon.Align := TAlignLayout.Left;
  Icon.Width := 20;
  Icon.Margins.Rect := TRectF.Create(8, 8, 6, 8);
  Icon.WrapMode := TImageWrapMode.Fit;
  Icon.HitTest := False;
  Bmp := HomeFolderBitmap(APath);
  if Assigned(Bmp) and (Bmp.Width > 0) then
    Icon.Bitmap.Assign(Bmp)
  else if AKind = 3 then
  begin
    Icon.Visible := False;
    var Glyph := TText.Create(Row);
    Glyph.Parent := Row;
    Glyph.Align := TAlignLayout.Left;
    Glyph.Width := 22;
    Glyph.Margins.Rect := TRectF.Create(8, 0, 4, 0);
    Glyph.Text := #$E74D;
    Glyph.HitTest := False;
    Glyph.TextSettings.Font.Family := FluentIconFamily;
    Glyph.TextSettings.Font.Size := 16;
    Glyph.TextSettings.FontColor := FColors.TextColor;
    Glyph.TextSettings.HorzAlign := TTextAlign.Center;
    Glyph.TextSettings.VertAlign := TTextAlign.Center;
  end
  else
    Icon.Visible := False;
  AY := AY + RowH;
end;

procedure TFilePanel.RebuildDriveHomeList;
const
  BodyW = 280;
  RowH = 40;
  Pad = 8;
  ShadowL = 18;
  ShadowT = 14;
  ShadowR = 18;
  ShadowB = 22;
var
  I, N: Integer;
  Tile: TDriveTile;
  Info: TDriveInfo;
  Row: TRectangle;
  Icon: TImage;
  Glyph, Title, FreeTx: TText;
  FreeText: string;
  RowsH, BodyH, RowW, MaxBody, Y: Single;
  NeedScroll: Boolean;
  Home: TExplorerHome;
  P: Integer;
begin
  if not Assigned(FHomeList) or not Assigned(FDriveBar) or not Assigned(FHomePop) then
    Exit;
  while FHomeList.ControlsCount > 0 do
    FHomeList.Controls[0].Free;

  N := FDriveBar.PlaceCount;
  Home := ReadExplorerHome;
  RowsH := N * RowH;
  RowsH := RowsH + 13;
  if (Length(Home.Pinned) > 0) or (Length(Home.Frequent) > 0) then
  begin
    RowsH := RowsH + Length(Home.Pinned) * RowH;
    if Length(Home.Frequent) > 0 then
    begin
      if Length(Home.Pinned) > 0 then
        RowsH := RowsH + 13;
      RowsH := RowsH + Length(Home.Frequent) * RowH;
    end;
    RowsH := RowsH + 13;
  end;
  RowsH := RowsH + RowH;
  MaxBody := DriveHomeMaxBody;
  if RowsH + Pad * 2 > MaxBody then
  begin
    BodyH := MaxBody;
    NeedScroll := True;
  end
  else
  begin
    BodyH := RowsH + Pad * 2;
    if BodyH < RowH then
      BodyH := RowH;
    NeedScroll := False;
  end;
  RowW := BodyW - Pad * 2;
  if NeedScroll then
    RowW := RowW - 14;

  FHomePop.Width := BodyW + ShadowL + ShadowR;
  FHomePop.Height := BodyH + ShadowT + ShadowB;
  FHomeList.SetBounds(0, 0, RowW, RowsH);

  Y := 0;
  for I := 0 to N - 1 do
  begin
    Tile := FDriveBar.PlaceTile(I);
    if Tile = nil then
    begin
      Y := Y + RowH;
      Continue;
    end;
    Info := Tile.Info;
    Row := TRectangle.Create(FHomeList);
    Row.Parent := FHomeList;
    Row.Align := TAlignLayout.None;
    Row.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
    Row.SetBounds(0, Y, RowW, RowH);
    Y := Y + RowH;
    Row.XRadius := 4;
    Row.YRadius := 4;
    Row.Stroke.Kind := TBrushKind.Solid;
    Row.Stroke.Thickness := 1;
    Row.Fill.Kind := TBrushKind.Solid;
    Row.HitTest := True;
    Row.Cursor := crHandPoint;
    Row.TagString := Info.Root;
    Row.Hint := DrivePlaceHint(Info);
    Row.ShowHint := Row.Hint <> '';
    Row.OnMouseUp := HomeRowMouseUp;
    Row.OnMouseEnter := HomeRowEnter;
    Row.OnMouseLeave := HomeRowLeave;
    if Tile.IsActive then
    begin
      Row.Tag := 1;
      Row.Fill.Color := FColors.AccentSubtle;
      Row.Stroke.Color := FColors.SelectionColor;
    end
    else
    begin
      Row.Tag := 0;
      Row.Fill.Color := TAlphaColors.Null;
      Row.Stroke.Color := TAlphaColors.Null;
    end;

    Icon := TImage.Create(Row);
    Icon.Parent := Row;
    Icon.Align := TAlignLayout.Left;
    Icon.Width := 20;
    Icon.Margins.Rect := TRectF.Create(8, 8, 6, 8);
    Icon.WrapMode := TImageWrapMode.Fit;
    Icon.HitTest := False;
    Tile.AssignShellIcon(Icon.Bitmap);
    Icon.Visible := Icon.Bitmap.Width > 0;

    Glyph := TText.Create(Row);
    Glyph.Parent := Row;
    Glyph.Align := TAlignLayout.Left;
    Glyph.Width := 22;
    Glyph.Margins.Rect := TRectF.Create(8, 0, 4, 0);
    Glyph.Text := DriveKindIcon(Info.Kind);
    Glyph.Font.Family := FluentIconFamily;
    Glyph.Font.Size := 16;
    Glyph.TextSettings.Font.Family := FluentIconFamily;
    Glyph.TextSettings.Font.Size := 16;
    Glyph.TextSettings.FontColor := FColors.TextColor;
    Glyph.TextSettings.HorzAlign := TTextAlign.Center;
    Glyph.TextSettings.VertAlign := TTextAlign.Center;
    Glyph.HitTest := False;
    Glyph.Visible := not Icon.Visible;

    FreeText := DriveHomeFree(Info);
    FreeTx := TText.Create(Row);
    FreeTx.Parent := Row;
    FreeTx.Align := TAlignLayout.Right;
    FreeTx.HitTest := False;
    FreeTx.WordWrap := False;
    FreeTx.TextSettings.WordWrap := False;
    FreeTx.TextSettings.Trimming := TTextTrimming.Character;
    ApplyFluentText(FreeTx, 11, False);
    FreeTx.TextSettings.FontColor := FColors.SubTextColor;
    FreeTx.TextSettings.HorzAlign := TTextAlign.Trailing;
    FreeTx.TextSettings.VertAlign := TTextAlign.Center;
    FreeTx.Text := FreeText;
    FreeTx.Visible := FreeText <> '';
    if FreeTx.Visible then
    begin
      FreeTx.Width := 122;
      FreeTx.Margins.Rect := TRectF.Create(4, 0, 8, 0);
    end
    else
      FreeTx.Width := 0;

    Title := TText.Create(Row);
    Title.Parent := Row;
    Title.Align := TAlignLayout.Client;
    Title.HitTest := False;
    Title.WordWrap := False;
    Title.TextSettings.WordWrap := False;
    Title.TextSettings.Trimming := TTextTrimming.Character;
    Title.Margins.Rect := TRectF.Create(2, 0, 4, 0);
    ApplyFluentText(Title, 13, False);
    Title.TextSettings.FontColor := FColors.TextColor;
    Title.TextSettings.HorzAlign := TTextAlign.Leading;
    Title.TextSettings.VertAlign := TTextAlign.Center;
    Title.Text := DriveHomeTitle(Info);
  end;
  if (Length(Home.Pinned) > 0) or (Length(Home.Frequent) > 0) then
  begin
    AppendDriveHomeRow(0, '', '', Y, RowW);
    for P := 0 to High(Home.Pinned) do
      AppendDriveHomeRow(2, Home.Pinned[P].Caption, Home.Pinned[P].Path, Y, RowW);
    if Length(Home.Frequent) > 0 then
    begin
      if Length(Home.Pinned) > 0 then
        AppendDriveHomeRow(0, '', '', Y, RowW);
      for P := 0 to High(Home.Frequent) do
        AppendDriveHomeRow(2, Home.Frequent[P].Caption, Home.Frequent[P].Path, Y, RowW);
    end;
  end;
  AppendDriveHomeRow(0, '', '', Y, RowW);
  AppendDriveHomeRow(3, L('bin.title'), RecycleBinPath, Y, RowW);
  FHomeList.Height := Y;
  RefreshHomeFolderIcons;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True;
  if Assigned(FHomeScroll) then
  begin
    FHomeScroll.ViewportPosition := TPointF.Create(0, 0);
    FHomeScroll.InvalidateContentSize;
    FHomeScroll.RealignContent;
  end;
  SyncHomeScroll;
end;

procedure TFilePanel.SyncHomeScroll;
begin
  if Assigned(FHomeBar) then
    FHomeBar.UpdateThumb;
end;

procedure TFilePanel.HomeScrollResize(Sender: TObject);
begin
  SyncHomeScroll;
end;

procedure TFilePanel.HomeScrollViewport(Sender: TObject;
  const OldViewportPosition, NewViewportPosition: TPointF;
  const ContentSizeChanged: Boolean);
begin
  SyncHomeScroll;
end;

procedure TFilePanel.OpenDriveHome;
begin
  if not FShowDriveHome or not Assigned(FBtnHome) or not Assigned(FDriveBar) then
    Exit;
  EnsureDriveHomePop;
  if FDriveBar.PlaceCount = 0 then
    FDriveBar.PopulateLetters;
  SyncDriveBar;
  RebuildDriveHomeList;
  FBtnHome.SetSelected(True);
  FHomePop.PlacementTarget := FBtnHome;
  FHomePop.Placement := TPlacement.Bottom;
  FHomePop.HorizontalOffset := -18;
  FHomePop.VerticalOffset := -10;
  FHomePop.IsOpen := True;
end;

procedure TFilePanel.CloseDriveHome;
begin
  if FHomeMenuGuard then
    Exit;
  if Assigned(FBtnHome) then
    FBtnHome.SetSelected(False);
  if Assigned(FHomePop) and FHomePop.IsOpen then
    FHomePop.IsOpen := False;
end;

function TFilePanel.DriveHomeIsOpen: Boolean;
begin
  Result := Assigned(FHomePop) and FHomePop.IsOpen;
end;

function TFilePanel.DriveHomeEnabled: Boolean;
begin
  Result := FShowDriveHome;
end;

function TFilePanel.ToggleDriveHome: Boolean;
begin
  Result := FShowDriveHome and Assigned(FBtnHome);
  if not Result then
    Exit;
  if DriveHomeIsOpen then
    CloseDriveHome
  else
  begin
    if Assigned(FOnActivate) then
      FOnActivate(Self);
    if FShowDriveHome then
      OpenDriveHome;
  end;
end;

procedure TFilePanel.HomeClick(Sender: TObject);
begin
  {$IFDEF MSWINDOWS}
  if (FHomeClosedAt <> 0) and (GetTickCount64 - FHomeClosedAt < 300) then
    Exit;
  {$ENDIF}
  if IsPreviewActive then
    HidePreview;
  ToggleDriveHome;
end;

procedure TFilePanel.HomePopClosed(Sender: TObject);
begin
  {$IFDEF MSWINDOWS}
  FHomeClosedAt := GetTickCount64;
  {$ENDIF}
  if Assigned(FBtnHome) then
    FBtnHome.SetSelected(False);
end;

procedure TFilePanel.HomeRowMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  RootPath: string;
  Kind, SX, SY: Integer;
  Btn: TMouseButton;
  Spot: TPointF;
begin
  if not (Sender is TControl) then
    Exit;
  RootPath := TControl(Sender).TagString;
  Kind := TControl(Sender).Tag;
  Btn := Button;
  Spot := TControl(Sender).LocalToScreen(TPointF.Create(X, Y));
  SX := Round(Spot.X);
  SY := Round(Spot.Y);
  if Btn = TMouseButton.mbRight then
    FHomeMenuGuard := True;
  TThread.ForceQueue(nil,
    procedure
    begin
      if FDestroying then
      begin
        FHomeMenuGuard := False;
        Exit;
      end;
      if Btn = TMouseButton.mbRight then
      begin
        try
          ShowRootMenu(RootPath, SX, SY);
        finally
          FHomeMenuGuard := False;
        end;
      end
      else if Btn = TMouseButton.mbLeft then
      begin
        CloseDriveHome;
        if Kind = 2 then
          OpenHomeFolder(RootPath)
        else
          DriveBarClick(Self, RootPath);
      end;
    end);
end;

procedure TFilePanel.ShowHomeUnpin(ARow: TRectangle; AOn: Boolean);
var
  I: Integer;
  C: TFmxObject;
begin
  if ARow = nil then
    Exit;
  for I := 0 to ARow.ChildrenCount - 1 do
  begin
    C := ARow.Children[I];
    if (C is TControl) and ((TControl(C).Tag = 7) or (TControl(C).Tag = 8)) then
      TControl(C).Visible := AOn;
  end;
end;

function HomeRowStillHot(ARow: TControl): Boolean;
var
  P: TPointF;
begin
  Result := False;
  if ARow = nil then
    Exit;
  P := ARow.ScreenToLocal(Screen.MousePos);
  Result := ARow.LocalRect.Contains(P);
end;

procedure TFilePanel.HomeRowEnter(Sender: TObject);
var
  Row: TRectangle;
begin
  if not (Sender is TRectangle) then
    Exit;
  Row := TRectangle(Sender);
  if Row.Tag = 7 then
    Exit;
  Row.Fill.Color := FColors.ControlFillHover;
  Row.Stroke.Color := FColors.ControlStroke;
  if Row.Tag = 2 then
    ShowHomeUnpin(Row, True);
end;

procedure TFilePanel.HomeRowLeave(Sender: TObject);
var
  Row: TRectangle;
begin
  if not (Sender is TRectangle) then
    Exit;
  Row := TRectangle(Sender);
  if Row.Tag = 7 then
    Exit;
  if HomeRowStillHot(Row) then
    Exit;
  ShowHomeUnpin(Row, False);
  if Row.Tag = 1 then
  begin
    Row.Fill.Color := FColors.AccentSubtle;
    Row.Stroke.Color := FColors.SelectionColor;
  end
  else
  begin
    Row.Fill.Color := TAlphaColors.Null;
    Row.Stroke.Color := TAlphaColors.Null;
  end;
end;

procedure TFilePanel.HomeUnpinEnter(Sender: TObject);
var
  Btn: TRectangle;
  I: Integer;
begin
  if not (Sender is TRectangle) then
    Exit;
  Btn := TRectangle(Sender);
  Btn.Fill.Color := FColors.ControlStroke;
  for I := 0 to Btn.ChildrenCount - 1 do
    if Btn.Children[I] is TText then
      TText(Btn.Children[I]).TextSettings.FontColor := FColors.TextColor;
  if Btn.Parent is TRectangle then
    HomeRowEnter(Btn.Parent);
end;

procedure TFilePanel.HomeUnpinLeave(Sender: TObject);
var
  Btn: TRectangle;
  I: Integer;
begin
  if not (Sender is TRectangle) then
    Exit;
  Btn := TRectangle(Sender);
  Btn.Fill.Color := TAlphaColors.Null;
  for I := 0 to Btn.ChildrenCount - 1 do
    if Btn.Children[I] is TText then
      TText(Btn.Children[I]).TextSettings.FontColor := FColors.SubTextColor;
  if Btn.Parent is TRectangle then
    HomeRowLeave(Btn.Parent);
end;

procedure TFilePanel.HomeUnpinMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Path: string;
begin
  if Button <> TMouseButton.mbLeft then
    Exit;
  if not (Sender is TControl) or not (TControl(Sender).Parent is TRectangle) then
    Exit;
  Path := TRectangle(TControl(Sender).Parent).TagString;
  if Path = '' then
    Exit;
  TThread.ForceQueue(nil,
    procedure
    begin
      if FDestroying then
        Exit;
      if UnpinHomePlace(Path) and DriveHomeIsOpen then
        RebuildDriveHomeList;
    end);
end;

procedure TFilePanel.HomePinMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  if Button <> TMouseButton.mbLeft then
    Exit;
  TThread.ForceQueue(nil,
    procedure
    begin
      if FDestroying then
        Exit;
      if Assigned(FOnPinDock) then
        FOnPinDock(Self, RecycleBinPath);
    end);
end;

function TFilePanel.HitRecycleHome(const AScreen: TPointF): Boolean;
var
  I: Integer;
  C: TControl;
  P: TPointF;
begin
  Result := False;
  if not DriveHomeIsOpen or (FHomeList = nil) then
    Exit;
  for I := 0 to FHomeList.ControlsCount - 1 do
  begin
    if not (FHomeList.Controls[I] is TControl) then
      Continue;
    C := TControl(FHomeList.Controls[I]);
    if not IsRecycleBinPath(C.TagString) then
      Continue;
    P := C.ScreenToLocal(AScreen);
    if C.LocalRect.Contains(P) then
      Exit(True);
  end;
end;

function TFilePanel.TabPathStillAvailable(const APath: string;
  const APlaces: TArray<TDriveInfo>): Boolean;
var
  Drive: string;
  C: Char;
  Mask: DWORD;
  I: Integer;
  Root: string;
begin
  if (APath = '') or IsThisPCPath(APath) then
    Exit(True);
  { UNC и вкладка «Сеть» в списке мест не лежат. Пропажа сети их не уводит. }
  if IsUncPath(APath) or IsVibeNetworkPath(APath) then
    Exit(True);
  { Для shell-путей ExtractFileDrive ошибочно видит букву S. }
  if IsVirtualShellPath(APath) or IsPortableDevicePath(APath) then
  begin
    for I := 0 to High(APlaces) do
    begin
      Root := APlaces[I].Root;
      if Root = '' then
        Continue;
      if SameText(ExcludeTrailingPathDelimiter(Root), ExcludeTrailingPathDelimiter(APath)) then
        Exit(True);
      if StartsText(IncludeTrailingPathDelimiter(Root),
        IncludeTrailingPathDelimiter(APath)) then
        Exit(True);
    end;
    Exit(True);
  end;

  Drive := ExtractFileDrive(APath);
  if (Length(Drive) >= 2) and (Drive[2] = ':') and
     CharInSet(Drive[1], ['A'..'Z', 'a'..'z']) and
     (Length(APath) >= 2) and (APath[2] = ':') and
     CharInSet(APath[1], ['A'..'Z', 'a'..'z']) then
  begin
    C := UpCase(Drive[1]);
    if CharInSet(C, ['A'..'Z']) then
    begin
      {$IFDEF MSWINDOWS}
      Mask := GetLogicalDrives;
      Exit((Mask and (1 shl (Ord(C) - Ord('A')))) <> 0);
      {$ELSE}
      Exit(True);
      {$ENDIF}
    end;
  end;

  for I := 0 to High(APlaces) do
  begin
    Root := APlaces[I].Root;
    if Root = '' then
      Continue;
    if SameText(ExcludeTrailingPathDelimiter(Root), ExcludeTrailingPathDelimiter(APath)) then
      Exit(True);
    if StartsText(IncludeTrailingPathDelimiter(Root), IncludeTrailingPathDelimiter(APath)) then
      Exit(True);
  end;
  Result := False;
end;

procedure TFilePanel.HandlePlacesChanged(Sender: TObject);
var
  I: Integer;
  Tab: TFileTab;
  Places: TArray<TDriveInfo>;
  LeaveToComputer: Boolean;
  Caption: string;
begin
  if FDestroying then
    Exit;

  Places := CollectAllPlaces(True);
  LeaveToComputer := False;

  for I := 0 to FTabs.Count - 1 do
  begin
    if IsThisPCPath(FTabs[I].Path) then
    begin
      Tab := FTabs[I];
      Tab.Stale := True;
      FTabs[I] := Tab;
    end
    else if not TabPathStillAvailable(FTabs[I].Path, Places) then
    begin
      if I = FActiveTabIndex then
        LeaveToComputer := True
      else
      begin
        Tab := FTabs[I];
        Tab.Path := ComputerFolderPath;
        Tab.Loaded := False;
        Tab.Stale := True;
        Tab.CursorIndex := 0;
        Tab.CursorPath := '';
        FTabs[I] := Tab;
        Caption := DisplayNameForPath(Tab.Path);
        if Assigned(FTabsBar) then
          FTabsBar.SetTabInfo(I, Caption, Tab.Path);
      end;
    end;
  end;

  if LeaveToComputer then
    Navigate(ComputerFolderPath)
  else if IsThisPCPath(GetCurrentPathImpl) then
    Refresh('', True);

  SyncDriveBar;
  if DriveHomeIsOpen then
    RebuildDriveHomeList;
end;

function ItemPathAtVisual(APanel: TFilePanel; AIndex: Integer): string;
var
  Entry: TFileEntry;
begin
  Result := '';
  if APanel.VisualToEntry(AIndex, Entry) then
    Result := Entry.FullPath;
end;

function PrepareOleDragFiles(const APaths: TArray<string>): TArray<string>; forward;

function PathInList(const APath: string; const AList: TArray<string>): Boolean;
var
  S: string;
begin
  Result := False;
  if APath = '' then
    Exit;
  for S in AList do
    if SameText(S, APath) then
      Exit(True);
end;

procedure TFilePanel.PaintItemChrome(Canvas: TCanvas; const R: TRectF;
  ARadius: Single; IsSelected, IsCursor: Boolean; AIndex: Integer;
  out ATextColor: TAlphaColor);
var
  FocusRect: TRectF;
  Giving: Boolean;
begin
  ATextColor := FColors.TextColor;
  Giving := IsDragGiving and
    PathInList(ItemPathAtVisual(Self, AIndex), GFileDrag.Paths);

  if IsCursor and not IsSelected then
  begin
    Canvas.Fill.Color := FColors.SelectionColor;
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    ATextColor := FColors.OnAccentTextColor;
  end
  else if IsCursor and IsSelected then
  begin
    Canvas.Fill.Color := FColors.AccentSubtle;
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := FColors.SelectionColor;
    Canvas.Stroke.Thickness := 2;
    FocusRect := R;
    FocusRect.Inflate(-1, -1);
    Canvas.DrawRect(FocusRect, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    ATextColor := FColors.TextColor;
  end
  else if IsSelected then
  begin
    Canvas.Fill.Color := FColors.AccentSubtle;
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
  end
  else if AIndex = FHoverIndex then
  begin
    Canvas.Fill.Color := FColors.ItemHover;
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
  end;

  if Giving then
  begin
    Canvas.Fill.Color := ThemeAdjustAlpha(FColors.SelectionColor, $38);
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := FColors.SelectionColor;
    Canvas.Stroke.Thickness := 2;
    Canvas.Stroke.Dash := TStrokeDash.Dash;
    FocusRect := R;
    FocusRect.Inflate(-1, -1);
    Canvas.DrawRect(FocusRect, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    Canvas.Stroke.Dash := TStrokeDash.Solid;
  end;

  if FDropHighlightIndex = AIndex then
  begin
    Canvas.Fill.Color := ThemeAdjustAlpha(FColors.SelectionColor, $30);
    Canvas.FillRect(R, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := FColors.SelectionColor;
    Canvas.Stroke.Thickness := 2.5;
    Canvas.Stroke.Dash := TStrokeDash.Solid;
    FocusRect := R;
    FocusRect.Inflate(-1, -1);
    Canvas.DrawRect(FocusRect, ARadius, ARadius, AllCorners, AbsoluteOpacity);
  end;
end;

function TFilePanel.EntryRowOpacity(const AEntry: TFileEntry): Single;
begin
  Result := AbsoluteOpacity;
  if AEntry.IsDimmed then
    Result := Result * 0.45;
end;

function TFilePanel.IsOffline: Boolean;
begin
  Result := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    FTabs[FActiveTabIndex].Offline;
end;

function TFilePanel.IconSceneScale: Single;
begin
  Result := 1;
  if Assigned(Scene) then
    Result := Scene.GetSceneScale;
  if Result < 1 then
    Result := 1;
end;

function TFilePanel.CurrentIconTarget: Integer;
var
  RH, Side: Integer;
begin
  if ViewMode = vmDetails then
  begin
    Result := Round(22 * ZoomPercent / 100);
    RH := RowHeight;
    if Result > RH - 8 then
      Result := Max(14, RH - 4);
  end
  else
  begin
    Side := Round((TileSize - 12) * 0.72);
    if Side < 32 then
      Side := 32;
    Result := Side;
  end;
  if Result < 14 then
    Result := 14;
end;

procedure TFilePanel.DrawEntryIcon(Canvas: TCanvas; const AEntry: TFileEntry;
  const ARect: TRectF; AOpacity: Single);
var
  Bmp: FMX.Graphics.TBitmap;
  SrcW, SrcH, Dw, Dh, Fit: Single;
  Dest: TRectF;
  Target: Integer;
  Bucket: TIconBucket;
begin
  if SameText(AEntry.IconKey, '#nethead') then
    Exit;
  Bmp := nil;
  var StockId := 0;
  if StartsText('#stock:', AEntry.IconKey) then
    StockId := StrToIntDef(Copy(AEntry.IconKey, 8, 8), 0)
  else if SameText(AEntry.IconKey, '#computer') then
    StockId := 94
  else if SameText(AEntry.IconKey, '#router') then
    StockId := 103
  else if SameText(AEntry.IconKey, '#ftp') then
    StockId := 51;
  if StockId > 0 then
    Bmp := CachedStockIcon(StockId);
  if (StockId > 0) and (not Assigned(Bmp) or (Bmp.Width <= 0)) then
    Exit;
  if StockId > 0 then
  begin
    SrcW := Bmp.Width;
    SrcH := Bmp.Height;
    Fit := Min(ARect.Width / SrcW, ARect.Height / SrcH);
    if Fit > 1 then
      Fit := 1;
    Dw := SrcW * Fit;
    Dh := SrcH * Fit;
    Dest := TRectF.Create(
      ARect.Left + (ARect.Width - Dw) / 2,
      ARect.Top + (ARect.Height - Dh) / 2,
      ARect.Left + (ARect.Width - Dw) / 2 + Dw,
      ARect.Top + (ARect.Height - Dh) / 2 + Dh);
    Canvas.DrawBitmap(Bmp, Bmp.Bounds, Dest, AOpacity, False);
    Exit;
  end;
  if StartsText('#shell:', AEntry.IconKey) then
  begin
    Target := Max(1, Round(Min(ARect.Width, ARect.Height)));
    Bucket := SelectIconBucket(Target);
    if Assigned(GlobalIconCache) then
      Bmp := GlobalIconCache.GetForPaint(AEntry, Bucket, IconSceneScale);
    if not Assigned(Bmp) or (Bmp.Width <= 0) then
    begin
      StockId := StrToIntDef(Copy(AEntry.IconKey, 8, 6), 17);
      if StockId <= 0 then
        StockId := 17;
      Bmp := CachedStockIcon(StockId);
    end;
    if not Assigned(Bmp) or (Bmp.Width <= 0) then
      Exit;
    SrcW := Bmp.Width;
    SrcH := Bmp.Height;
    Fit := Min(ARect.Width / SrcW, ARect.Height / SrcH);
    if Fit > 1 then
      Fit := 1;
    Dw := SrcW * Fit;
    Dh := SrcH * Fit;
    Dest := TRectF.Create(
      ARect.Left + (ARect.Width - Dw) / 2,
      ARect.Top + (ARect.Height - Dh) / 2,
      ARect.Left + (ARect.Width - Dw) / 2 + Dw,
      ARect.Top + (ARect.Height - Dh) / 2 + Dh);
    Canvas.DrawBitmap(Bmp, Bmp.Bounds, Dest, AOpacity, False);
    Exit;
  end;
  Target := Max(1, Round(Min(ARect.Width, ARect.Height)));
  Bucket := SelectIconBucket(Target);
  if Assigned(GlobalIconCache) then
    Bmp := GlobalIconCache.GetForPaint(AEntry, Bucket, IconSceneScale);
  if Assigned(Bmp) and (Bmp.Width > 0) and (Bmp.Height > 0) then
  begin
    SrcW := Bmp.Width;
    SrcH := Bmp.Height;
    Fit := Min(ARect.Width / SrcW, ARect.Height / SrcH);
    if Fit > 1 then
      Fit := 1;
    Dw := SrcW * Fit;
    Dh := SrcH * Fit;
    Dest := TRectF.Create(
      ARect.Left + (ARect.Width - Dw) / 2,
      ARect.Top + (ARect.Height - Dh) / 2,
      ARect.Left + (ARect.Width - Dw) / 2 + Dw,
      ARect.Top + (ARect.Height - Dh) / 2 + Dh);
    Canvas.DrawBitmap(Bmp, Bmp.Bounds, Dest, AOpacity, False);
  end;
end;

function TFilePanel.IsDragGiving: Boolean;
begin
  Result := GFileDrag.Active and (GFileDrag.Source = Self);
end;

procedure TFilePanel.ApplyCardChrome;
begin
  if not Assigned(FCard) then
    Exit;
  FCard.Fill.Color := TAlphaColors.Null;
  FCard.Stroke.Kind := TBrushKind.Solid;
  FCard.Stroke.Dash := TStrokeDash.Solid;
  if FActive then
  begin
    FCard.Stroke.Color := ThemeAdjustAlpha(FColors.SelectionColor, $A0);
    FCard.Stroke.Thickness := 1.5;
  end
  else
  begin
    FCard.Stroke.Color := FColors.CardStroke;
    FCard.Stroke.Thickness := 1;
  end;
end;

procedure TFilePanel.SetSort(AField: TSortField);
var
  Tab: TFileTab;
begin
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  if IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;

  Tab := FTabs[FActiveTabIndex];
  if Tab.SortField = AField then
    Tab.SortAsc := not Tab.SortAsc
  else
  begin
    Tab.SortField := AField;
    Tab.SortAsc := True;
  end;
  FTabs[FActiveTabIndex] := Tab;
  FSizeSortPending := False;
  FSizeSortTick := 0;

  ResortActiveEntries;
end;

procedure TFilePanel.ResortActiveEntries(AFollowFocus: Boolean);
var
  Tab: TFileTab;
  SelectedPaths: TStringList;
  FocusedPath: string;
  Entries: uFileModel.TFileEntryList;
  Snap: Boolean;
begin
  if FDestroying then
    Exit;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  if IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;
  if Assigned(FRenameEdit) and FRenameEdit.Visible then
    Exit;

  Tab := FTabs[FActiveTabIndex];
  Entries := Tab.Entries;
  if not Assigned(Entries) then
    Exit;

  SelectedPaths := TStringList.Create;
  SelectedPaths.CaseSensitive := False;
  Snap := (Tab.SortField = sfSize) and Assigned(GlobalFolderSizes) and FolderSizesShown;
  if Snap then
    GlobalFolderSizes.BeginSortSnapshot;
  try
    CaptureFilterIdentity(SelectedPaths, FocusedPath);
    SortEntries(Entries, Tab.SortField, Tab.SortAsc);
    RebuildFilterMap;
    { Фоновый пересчёт не тянет курсор в видимую область — иначе список прыгает. }
    RestoreFilterIdentity(SelectedPaths, FocusedPath, False, AFollowFocus);
    if not AFollowFocus then
      InvalidateView;
  finally
    SelectedPaths.Free;
    if Snap then
      GlobalFolderSizes.EndSortSnapshot;
  end;

  if AFollowFocus and Assigned(FHeaderPaint) then
    FHeaderPaint.Repaint;
  FThumbKey := '';
  OrderVisibleThumbs;
  OrderVisibleFolderSizes;
end;

procedure TFilePanel.HeaderPaint(Sender: TObject; Canvas: TCanvas);
var
  W: Single;
  Arrow: string;

  procedure DrawCol(const ARect: TRectF; const ACaption: string; AField: TSortField);
  var
    LAlign: TTextAlign;
  begin
    if (ViewMode = vmTiles) or ((ViewMode = vmDetails) and FColTwoLine) then
      LAlign := TTextAlign.Center
    else if (FColNetMode = 1) and (AField = sfSize) then
      LAlign := TTextAlign.Leading
    else if (AField = sfSize) or (AField = sfDate) then
      LAlign := TTextAlign.Trailing
    else
      LAlign := TTextAlign.Leading;

    // Подсветка активной сортировки в режиме плиток (делаем как кнопку)   (ViewMode = vmTiles) and
   { if  (SortField = AField) then
    begin
      Canvas.Fill.Color := FColors.AccentSubtle;
      Canvas.FillRect(ARect, 4, 4, AllCorners, 1);
      Canvas.Fill.Color := FColors.TextColor;
    end
    else }
      Canvas.Fill.Color := FColors.SubTextColor;

    var Caption := ACaption;
    if (SortField = AField) and not IsVibeNetworkPath(GetCurrentPathImpl) then
      Caption := Caption + IfThen(SortAscending, ' ↑', ' ↓');

    { Center кладёт подпись оптически низко. Сдвиг rect на 3px поднимает
      «Имя / Тип / Размер / Дата» и стрелку сортировки вместе. }
    var TextR := ARect;
    TextR.Offset(0, -3);
    Canvas.FillText(TextR, Caption, False, 1, [], LAlign, TTextAlign.Center);
  end;


begin
  W := FHeaderBar.Width;
  Canvas.BeginScene;
  try
    { При альфе меньше $FF плашка уже есть у FPathAndHeader.
      Второй слой той же краски делает заголовок колонок плотнее строки пути. }
    if TAlphaColorRec(FColors.HeaderBackground).A >= 255 then
    begin
      Canvas.Fill.Color := FColors.HeaderBackground;
      Canvas.FillRect(TRectF.Create(0, 0, W, FHeaderBar.Height), 0, 0, [], 1);
    end;

    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := FColors.DividerColor;
    Canvas.Stroke.Thickness := 1;
    Canvas.DrawLine(TPointF.Create(0, FHeaderBar.Height - 0.5),
      TPointF.Create(W, FHeaderBar.Height - 0.5), 1);

    Canvas.Font.Family := FluentFontFamily;
    Canvas.Font.Size := 11;
    Canvas.Font.Style := [];
    Canvas.Fill.Color := FColors.SubTextColor;

    var NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR, Off, ListW: Single;
    ListW := W;
    Off := 0;
    if CurrentScrollBox <> nil then
    begin
      ListW := CurrentScrollBox.Width;
      Off := ColumnHeaderShift;
    end;
    GetHeaderColumnBounds(ListW, NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR);
    DrawCol(TRectF.Create(NameL - Off, 0, NameR - Off, FHeaderBar.Height), L('panel.col.name'), sfName);
    var TypeCap := L('panel.col.type');
    var SizeCap := L('panel.col.size');
    var DateCap := L('panel.col.date');
    var InBin := IsRecycleBinPath(GetCurrentPathImpl);
    if InBin then
    begin
      TypeCap := L('bin.col.from');
      DateCap := L('bin.col.deleted');
    end;
    if FColNetMode = 1 then
    begin
      TypeCap := 'IP';
      SizeCap := L('net.col.vendor');
      DateCap := L('net.col.mac');
    end;
    if (ViewMode = vmDetails) and FColTwoLine then
    begin
      if TypeR - TypeL > 4 then
        DrawCol(TRectF.Create(TypeL - Off, 0, TypeR - Off, FHeaderBar.Height), TypeCap, sfExt);
      if SizeR - SizeL > 4 then
      begin
        if IsThisPCPath(GetCurrentPathImpl) then
          DrawCol(TRectF.Create(SizeL - Off, 0, SizeR - Off, FHeaderBar.Height),
            L('panel.col.freeused'), sfSize)
        else
          DrawCol(TRectF.Create(SizeL - Off, 0, SizeR - Off, FHeaderBar.Height), SizeCap, sfSize);
      end;
      if (not IsThisPCPath(GetCurrentPathImpl)) and (FColDateMode <> dcmHidden) and
         (DateR - DateL > 4) then
        DrawCol(TRectF.Create(DateL - Off, 0, DateR - Off, FHeaderBar.Height), DateCap, sfDate);
    end
    else
    begin
      if FColShowType and (TypeR - TypeL > 4) then
        DrawCol(TRectF.Create(TypeL - Off, 0, TypeR - Off, FHeaderBar.Height), TypeCap, sfExt);
      if FColShowSize and (SizeR - SizeL > 4) then
      begin
        if IsThisPCPath(GetCurrentPathImpl) then
          DrawCol(TRectF.Create(SizeL - Off, 0, SizeR - Off, FHeaderBar.Height),
            L('panel.col.freeused'), sfSize)
        else
          DrawCol(TRectF.Create(SizeL - Off, 0, SizeR - Off, FHeaderBar.Height), SizeCap, sfSize);
      end;
      if (FColDateMode <> dcmHidden) and (DateR - DateL > 4) and
         (not IsThisPCPath(GetCurrentPathImpl)) then
        DrawCol(TRectF.Create(DateL - Off, 0, DateR - Off, FHeaderBar.Height), DateCap, sfDate);
    end;
  finally
    Canvas.EndScene;
  end;
end;

procedure TFilePanel.ChromePointerDown(Sender: TObject);
begin
  if IsPreviewActive then
    HidePreview;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
end;

procedure TFilePanel.HeaderMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  CancelPathEdit;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if Button <> TMouseButton.mbLeft then
    Exit;
  var NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR, Off, ListW, LX: Single;
  ListW := FHeaderBar.Width;
  Off := 0;
  if CurrentScrollBox <> nil then
  begin
    ListW := CurrentScrollBox.Width;
    Off := ColumnHeaderShift;
  end;
  GetHeaderColumnBounds(ListW, NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR);
  LX := X + Off;
  if (ViewMode = vmDetails) and FColTwoLine then
  begin
    if (not IsThisPCPath(GetCurrentPathImpl)) and (DateR - DateL > 4) and
       (LX >= DateL) then
      SetSort(sfDate)
    else if (SizeR - SizeL > 4) and (LX >= SizeL) then
      SetSort(sfSize)
    else if (TypeR - TypeL > 4) and (LX >= TypeL) then
      SetSort(sfExt)
    else
      SetSort(sfName);
    Exit;
  end;
  if (not IsThisPCPath(GetCurrentPathImpl)) and
     (FColDateMode <> dcmHidden) and (DateR - DateL > 4) and
     (LX >= DateL) then
    SetSort(sfDate)
  else if FColShowSize and (SizeR - SizeL > 4) and (LX >= SizeL) then
    SetSort(sfSize)
  else if FColShowType and (TypeR - TypeL > 4) and (LX >= TypeL) then
    SetSort(sfExt)
  else
    SetSort(sfName);
end;





procedure TFilePanel.ShowNotice(const AText: string);
begin
  if Assigned(FStatusText) then
    FStatusText.Text := AText;
end;

procedure TFilePanel.UpdateStatusText;
var
  FileCount, FolderCount: Integer;
  TotalSize: Int64;
  SelFileCount, SelFolderCount: Integer;
  SelTotalSize: Int64;
  Entries: uFileModel.TFileEntryList;
  SelectedIndicesRef: TList<Integer>;
  RealIdx: Integer;
  TotalText, SelText: string;
  UseRoot: Boolean;

  function RootSizeText: string;
  var
    Path: string;
    Bytes: Int64;
    Status: TFolderSizeStatus;
  begin
    Result := '';
    UseRoot := False;
    if not FShowFolderSizes or not Assigned(GlobalFolderSizes) or
       IsSearchView or IsBranchView or IsRecycleBinPath(GetCurrentPathImpl) then
      Exit;
    Path := GetCurrentPathImpl;
    if (Path = '') or IsRemotePath(Path) or IsPortableDevicePath(Path) then
      Exit;
    UseRoot := True;
    GlobalFolderSizes.Query(Path, 0, Bytes, Status);
    if Status = fssReady then
      Result := FormatFileSize(Bytes)
    else if Status = fssPartial then
      Result := FolderSizePartialMark
    else if Status = fssError then
    begin
      UseRoot := False;
      Result := '';
    end
    else
      Result := FolderSizePendingMark;
  end;

begin
  SyncStatusButtons;
  if Assigned(FDriveBar) and Assigned(FNet) then
    FDriveBar.SetNetworkLine(FNet.TileLine);
  if IsVibeNetworkPath(GetCurrentPathImpl) and Assigned(FNet) and Assigned(FStatusText) then
  begin
    FStatusText.Text := FNet.StatusText(GetCurrentPathImpl);
    FStatusText.WordWrap := False;
    FStatusText.TextSettings.Trimming := TTextTrimming.Word;
    FStatusText.Hint := FStatusText.Text;
    FStatusText.ShowHint := FStatusText.Text <> '';
    FStatusText.HitTest := FStatusText.ShowHint;
    Exit;
  end;
  if Assigned(FStatusText) and FStatusText.ShowHint then
  begin
    FStatusText.Hint := '';
    FStatusText.ShowHint := False;
    FStatusText.HitTest := False;
  end;
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    if FTabs[FActiveTabIndex].Loading and
       (IsRemotePath(FTabs[FActiveTabIndex].Path) or
        IsRecycleBinPath(FTabs[FActiveTabIndex].Path)) then
    begin
      if Assigned(FStatusText) then
      begin
        var N := FTabs[FActiveTabIndex].LoadSeen;
        if (N <= 0) and Assigned(FTabs[FActiveTabIndex].Entries) then
          N := FTabs[FActiveTabIndex].Entries.Count;
        if IsRecycleBinPath(FTabs[FActiveTabIndex].Path) then
          FStatusText.Text := Lf('bin.reading', [N])
        else
          FStatusText.Text := Lf('panel.status.netread', [N]);
      end;
      Exit;
    end;
  end;
  if Assigned(FStatusText) then
  begin
    if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
       (FTabs[FActiveTabIndex].LoadError = L('op.noaccess')) and
       not IsRemotePath(FTabs[FActiveTabIndex].Path) then
    begin
      Entries := GetCurrentEntries;
      if not Assigned(Entries) or (Entries.Count = 0) then
      begin
        FStatusText.Text := L('op.noaccess');
        Exit;
      end;
    end;
    var Phrase := ManualStatusPhrase;
    if Phrase <> '' then
    begin
      FStatusText.Text := Phrase;
      Exit;
    end;
  end;
  if FFilterReady and Assigned(FStatusText) then
  begin
    Entries := GetCurrentEntries;
    if Assigned(Entries) then
      FStatusText.Text := Lf('panel.status.filter', [FFilterMap.Count, Entries.Count])
    else
      FStatusText.Text := Lf('panel.status.filter', [FFilterMap.Count, 0]);
    Exit;
  end;
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  // 1. Считаем общие показатели для всей папки.
  //    Полный объём текущей папки — один обход, не сумма каждой вложенной.
  FileCount := 0;
  FolderCount := 0;
  TotalSize := 0;
  TotalText := RootSizeText;

  for var Entry in Entries do
  begin
    if Entry.IsDirectory then
      Inc(FolderCount)
    else
      Inc(FileCount);
    if not UseRoot then
      TotalSize := TotalSize + EntryAccountedSize(Entry);
  end;
  if not UseRoot then
    TotalText := FormatFileSize(TotalSize);

  if IsRecycleBinPath(GetCurrentPathImpl) then
  begin
    var BinItems, BinBytes: Int64;
    if QueryRecycleBin(BinItems, BinBytes) then
    begin
      TotalSize := BinBytes;
      TotalText := FormatFileSize(TotalSize);
    end;
  end;

  // 2. Считаем выделенные элементы
  SelFileCount := 0;
  SelFolderCount := 0;
  SelTotalSize := 0;

  SelectedIndicesRef := GetCurrentSelectedIndices;

  if Assigned(SelectedIndicesRef) and (SelectedIndicesRef.Count > 0) then
  begin
    for var VisualIdx in SelectedIndicesRef do
    begin
      // Корректируем визуальный индекс под индекс модели (если на первом месте "..");
      RealIdx := VisualIdx;
      if HasParentDirectory then
      begin
        if VisualIdx = 0 then Continue; // Элемент ".." не учитываем
        RealIdx := VisualIdx - 1;
      end;

      if (RealIdx >= 0) and (RealIdx < Entries.Count) then
      begin
        var Entry := Entries[RealIdx];
        if Entry.IsDirectory then
          Inc(SelFolderCount)
        else
          Inc(SelFileCount);
        SelTotalSize := SelTotalSize + EntryAccountedSize(Entry);
      end;
    end;
  end;

  // 3. Выводим результат
  if Assigned(FStatusText) then
  begin
    SelText := FormatFileSize(SelTotalSize);
    // Если реально выделен хотя бы 1 файл или 1 папка
    if (SelFileCount + SelFolderCount) > 0 then
    begin
      if IsSearchView then
        FStatusText.Text := Lf('panel.status.search.sel',
          [SelText, TotalText,
           SelFileCount + SelFolderCount, FileCount + FolderCount])
      else if IsBranchView then
        FStatusText.Text := Lf('panel.status.branch.sel',
          [SelText, TotalText,
           SelFileCount, FileCount])
      else
        FStatusText.Text := Lf('panel.status.sel',
          [SelText, TotalText,
           SelFileCount, FileCount,
           SelFolderCount, FolderCount]);
    end
    else if IsSearchView then
      FStatusText.Text := Lf('panel.status.search',
        [TotalText, FileCount + FolderCount])
    else if IsBranchView then
      FStatusText.Text := Lf('panel.status.branch',
        [TotalText, FileCount])
    else
      FStatusText.Text := Lf('panel.status.plain',
        [TotalText, FileCount, FolderCount]);
  end;
end;




procedure TFilePanel.ScrollBoxApplyStyle(Sender: TObject);
var
  Obj: TFmxObject;
  Box: TScrollBox;
begin
  if not (Sender is TScrollBox) then
    Exit;
  Box := TScrollBox(Sender);
  Obj := Box.FindStyleResource('background');
  if Obj is TRectangle then
  begin
    TRectangle(Obj).Fill.Kind := TBrushKind.None;
    TRectangle(Obj).Stroke.Kind := TBrushKind.None;
  end;
end;

procedure TFilePanel.ScrollBoxResize(Sender: TObject);
begin
  FColLayoutW := -1;
  RebuildContent;
  { Обновление каталога держит свой скролл. Смена размера окна — нет:
    файл под курсором остаётся в кадре, как при зуме. }
  if FLockScroll then
    RestoreScrollPosition
  else
    KeepFocusVisible;
  FThumbFromWheel := False;
  FThumbDirty := True;
  FThumbMoveTick := TThread.GetTickCount64;
  if Assigned(FThumbTimer) and not FDestroying then
    FThumbTimer.Enabled := True;
  if FShowFolderSizes and Assigned(GlobalFolderSizes) and not FDestroying then
    OrderVisibleFolderSizes;
  for var Tab in FTabs do
  begin
    if Tab.ScrollBox = Sender then
    begin
      Tab.Scrollbar.UpdateThumb;
      Break;
    end;
  end;
end;

procedure TFilePanel.ScrollBoxViewportPositionChange(Sender: TObject;
  const OldViewportPosition, NewViewportPosition: TPointF; const ContentSizeChanged: Boolean);
begin
  { Колесо само рухає вид. Клавіші, смуга і перетягування лишаються миттєвими. }
  if not FWheelApplying and Assigned(FWheelTimer) and FWheelTimer.Enabled then
  begin
    FWheelTarget := NewViewportPosition.Y;
    StopWheelGlide;
  end;
  { Сдвиг от пользователя снимает удержание. Сброс при перестройке списка — нет. }
  if not FRestoringScroll and (FApplyingList = 0) and not FWheelApplying then
  begin
    FLockScroll := False;
    Inc(FLockGen);
  end;
  FScrollTick := GetTickCount;
  { Вибіг коліщатка замовляє видимі одразу. Смуга і стрибок чекають, поки вид осяде. }
  FThumbFromWheel := FWheelApplying;
  FThumbDirty := True;
  FThumbMoveTick := TThread.GetTickCount64;
  if Assigned(GlobalThumbCache) and not GlobalThumbCache.ShuttingDown then
    GlobalThumbCache.CancelWarm;
  if FShowFolderSizes and Assigned(GlobalFolderSizes) and not FDestroying and
     (FApplyingList = 0) then
  begin
    GlobalFolderSizes.CancelWarm(Self);
    OrderVisibleFolderSizes;
  end;
  if FWarmFull then
  begin
    FWarmFull := False;
    FWarmDone := False;
  end;
  if (not FThumbFromWheel) and IsRemotePath(GetCurrentPathImpl) and
     (FThumbKey <> '') and (FThumbKey <> cThumbKeyIdle) and
     Assigned(GlobalThumbCache) and GlobalThumbCache.WorkersEnabled and
     not GlobalThumbCache.ShuttingDown then
  begin
    FThumbKey := cThumbKeyIdle;
    GlobalThumbCache.Focus(Self, nil, nil, 0);
  end;
  if Assigned(FThumbTimer) and not FDestroying then
    FThumbTimer.Enabled := True;
  if Assigned(FRenameEdit) and FRenameEdit.Visible then
    EndInlineRename(False);
  var PB := CurrentPaintBox;
  if Assigned(PB) then PB.Repaint;

  for var Tab in FTabs do
  begin
    if Tab.ScrollBox = Sender then
    begin
      Tab.Scrollbar.UpdateThumb;
      Break;
    end;
  end;
end;

function TFilePanel.GetCurrentPathImpl: string;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].Path
  else
    Result := '';
end;

function TFilePanel.EntrySizeText(const AEntry: TFileEntry): string;
var
  Arc, Inner, Parent: string;
begin
  if not AEntry.IsDirectory then
    Exit(AEntry.DisplaySize);
  if AEntry.FreeBytes > 0 then
    Exit(AEntry.DisplaySize);
  if IsManualSizeRow(AEntry) then
  begin
    Result := ManualSizeCell(AEntry);
    if (Result = FolderSizePendingMark) and Assigned(FThumbTimer) and not FDestroying then
      FThumbTimer.Enabled := True;
    Exit;
  end;
  if not FShowFolderSizes then
    Exit(FolderSizeDeniedMark);
  if (AEntry.FullPath = '') or ((AEntry.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) or
     IsVirtualShellPath(AEntry.FullPath) or IsThisPCPath(AEntry.FullPath) or
     IsDeviceNamespacePath(AEntry.FullPath) or IsPortableDevicePath(AEntry.FullPath) or
     SplitArchivePath(AEntry.FullPath, Arc, Inner) or not Assigned(GlobalFolderSizes) then
    Exit(FolderSizeDeniedMark);
  { Старый список ещё на экране, путь уже другой: не ставить обход и не писать <DIR>. }
  if not IsSearchView then
  begin
    Parent := ExcludeTrailingPathDelimiter(
      ExtractFilePath(ExcludeTrailingPathDelimiter(AEntry.FullPath)));
    if not SameDirHistoryPath(Parent, GetCurrentPathImpl) then
      Exit(AEntry.DisplaySize);
  end;
  if IsRemotePath(AEntry.FullPath) then
    Exit(FolderSizeDeniedMark);
  Result := GlobalFolderSizes.CellText(Self, AEntry.FullPath, AEntry.Modified, False);
  if (Result = FolderSizePendingMark) and Assigned(FThumbTimer) and not FDestroying then
    FThumbTimer.Enabled := True;
end;

function TFilePanel.IsManualSizeRow(const AEntry: TFileEntry): Boolean;
begin
  { Пока идёт ручной запрос — «…» у этих строк. Дальше локальный размер
    при включённом показе живёт как обычный. Сеть и выключенный показ
    оставляют число у папок, которые посчитал Alt+Enter. }
  Result := AEntry.IsDirectory and Assigned(FManualPaths) and
    (FManualPaths.IndexOf(ExcludeTrailingPathDelimiter(AEntry.FullPath)) >= 0) and
    (FManualAwait or (not FShowFolderSizes) or IsRemotePath(AEntry.FullPath));
end;

function TFilePanel.ManualSizeCell(const AEntry: TFileEntry): string;
var
  Status: TFolderSizeStatus;
  Bytes: Int64;
  HasSum: Boolean;
begin
  Result := FolderSizeDeniedMark;
  if not Assigned(GlobalFolderSizes) then
    Exit;
  GlobalFolderSizes.Peek(AEntry.FullPath, FManualAwait, Status, Bytes, HasSum);
  case Status of
    fssPending:
      Result := FolderSizePendingMark;
    fssReady:
      Result := FormatFileSize(Bytes);
    fssPartial:
      if HasSum then
        Result := FormatFileSize(Bytes)
      else
        Result := FolderSizePartialMark;
  else
    Result := FolderSizeDeniedMark;
  end;
end;

function TFilePanel.ManualStatusPhrase: string;
var
  Entry: TFileEntry;
  Status: TFolderSizeStatus;
  Bytes: Int64;
  HasSum: Boolean;
begin
  Result := '';
  if not Assigned(FManualPaths) or (FManualPaths.Count = 0) or
     not Assigned(GlobalFolderSizes) then
    Exit;
  if FManualAwait then
    Exit(L('panel.size.counting') + FolderSizePendingMark);
  if not GetFocusedEntry(Entry) or
     (FManualPaths.IndexOf(ExcludeTrailingPathDelimiter(Entry.FullPath)) < 0) then
    Exit;
  GlobalFolderSizes.Peek(Entry.FullPath, False, Status, Bytes, HasSum);
  if Status = fssNone then
    Exit;
  case Status of
    fssReady:
      Result := Lf('panel.size.value', [FormatFileSize(Bytes)]);
    fssPartial:
      if HasSum then
        Result := Lf('panel.size.partial', [FormatFileSize(Bytes)])
      else
        Result := L('panel.size.partialonly');
    fssError:
      Result := L('panel.size.denied');
  end;
end;

procedure TFilePanel.PollManualSize;
var
  I: Integer;
  Status: TFolderSizeStatus;
  Bytes: Int64;
  HasSum: Boolean;
  Pending: Boolean;
  Sig, Path: string;
begin
  if not Assigned(FManualPaths) or (FManualPaths.Count = 0) or
     not Assigned(GlobalFolderSizes) then
    Exit;
  Pending := False;
  Sig := '';
  for I := FManualPaths.Count - 1 downto 0 do
  begin
    Path := FManualPaths[I];
    GlobalFolderSizes.Peek(Path, True, Status, Bytes, HasSum);
    if Status = fssNone then
    begin
      FManualPaths.Delete(I);
      Continue;
    end;
    if Status = fssPending then
      Pending := True;
    Sig := Sig + #1 + Path + IntToStr(Ord(Status)) + IntToStr(Bytes);
  end;
  if Sig = FManualSig then
    Exit;
  FManualSig := Sig;
  FManualAwait := Pending;
  InvalidateView;
  UpdateStatusText;
end;

procedure TFilePanel.CountCursorFolder;
var
  Entry: TFileEntry;
  Arc, Inner: string;
  Status: TFolderSizeStatus;
  Entries: uFileModel.TFileEntryList;
  Paths: TStringList;
  Mods: TList<TDateTime>;
  I, Actual: Integer;
  One, Primary: string;
  Bytes: Int64;
  HasSum: Boolean;

  function BareUncRoot(const APath: string): Boolean;
  var
    S: string;
  begin
    S := ExcludeTrailingPathDelimiter(Trim(APath));
    if (Length(S) < 2) or (S[1] <> '\') or (S[2] <> '\') then
      Exit(False);
    Delete(S, 1, 2);
    Result := Pos('\', S) = 0;
  end;

  function SizeTarget(const E: TFileEntry): Boolean;
  begin
    Result := False;
    if not E.IsDirectory then
      Exit;
    if (E.FullPath = '') or (E.FreeBytes > 0) or BareUncRoot(E.FullPath) then
      Exit;
    if (E.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0 then
      Exit;
    if IsVirtualShellPath(E.FullPath) or IsThisPCPath(E.FullPath) or
       IsDeviceNamespacePath(E.FullPath) or IsPortableDevicePath(E.FullPath) or
       IsVibeNetworkPath(E.FullPath) or
       SplitArchivePath(E.FullPath, Arc, Inner) then
      Exit;
    Result := True;
  end;

begin
  if FDestroying or not Assigned(GlobalFolderSizes) or not Assigned(FManualPaths) then
    Exit;
  if FShowFolderSizes then
  begin
    if not GetFocusedEntry(Entry) or not SizeTarget(Entry) then
      Exit;
    One := ExcludeTrailingPathDelimiter(Entry.FullPath);
    FManualPaths.Clear;
    FManualPaths.Add(One);
    FManualSig := '';
    Status := GlobalFolderSizes.RequestOne(Self, Entry.FullPath, Entry.Modified);
    FManualAwait := Status = fssPending;
  end
  else
  begin
    Entries := GetCurrentEntries;
    if not Assigned(Entries) then
      Exit;
    Primary := '';
    if GetFocusedEntry(Entry) and SizeTarget(Entry) then
      Primary := ExcludeTrailingPathDelimiter(Entry.FullPath);
    Paths := TStringList.Create;
    Paths.CaseSensitive := False;
    Paths.Duplicates := dupIgnore;
    Mods := TList<TDateTime>.Create;
    try
      for I := 0 to VisualCount - 1 do
      begin
        if not VisualToActual(I, Actual) then
          Continue;
        if (Actual < 0) or (Actual >= Entries.Count) then
          Continue;
        Entry := Entries[Actual];
        if not SizeTarget(Entry) then
          Continue;
        One := ExcludeTrailingPathDelimiter(Entry.FullPath);
        if Paths.IndexOf(One) >= 0 then
          Continue;
        Paths.Add(One);
        Mods.Add(Entry.Modified);
      end;
      if Paths.Count = 0 then
        Exit;
      FManualPaths.Clear;
      FManualPaths.AddStrings(Paths);
      FManualSig := '';
      GlobalFolderSizes.RequestManualSet(Self, Paths.ToStringArray, Mods.ToArray, Primary);
    finally
      Paths.Free;
      Mods.Free;
    end;
    FManualAwait := False;
    for I := 0 to FManualPaths.Count - 1 do
    begin
      GlobalFolderSizes.Peek(FManualPaths[I], True, Status, Bytes, HasSum);
      if Status = fssPending then
        FManualAwait := True;
    end;
  end;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True;
  InvalidateView;
  UpdateStatusText;
end;

function TFilePanel.EntryAccountedSize(const AEntry: TFileEntry): Int64;
var
  Bytes: Int64;
  Arc, Inner: string;
begin
  if not AEntry.IsDirectory then
    Exit(AEntry.Size);
  { В сумму — только готовый обход. Том, ссылка, виртуальная папка и архив дают 0. }
  if not FShowFolderSizes or (AEntry.FreeBytes > 0) or (AEntry.FullPath = '') or
     IsDriveRoot(AEntry.FullPath) or
     ((AEntry.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) or
     IsVirtualShellPath(AEntry.FullPath) or IsThisPCPath(AEntry.FullPath) or
     IsDeviceNamespacePath(AEntry.FullPath) or IsPortableDevicePath(AEntry.FullPath) or
     SplitArchivePath(AEntry.FullPath, Arc, Inner) or
     IsRemotePath(AEntry.FullPath) then
    Exit(0);
  if FolderSizeReadyBytes(AEntry.FullPath, AEntry.Modified, Bytes) then
    Exit(Bytes);
  Result := 0;
end;

procedure TFilePanel.SyncFolderSizeRoot;
var
  P, Arc, Inner: string;
begin
  if FDestroying or not Assigned(GlobalFolderSizes) then
    Exit;
  if not FShowFolderSizes then
  begin
    GlobalFolderSizes.NotePanelRoot(Self, '');
    Exit;
  end;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
  begin
    GlobalFolderSizes.NotePanelRoot(Self, '');
    Exit;
  end;
  P := FTabs[FActiveTabIndex].Path;
  if IsVibeNetworkPath(P) or IsVirtualShellPath(P) or IsThisPCPath(P) or
     IsDeviceNamespacePath(P) or SplitArchivePath(P, Arc, Inner) then
    GlobalFolderSizes.NotePanelRoot(Self, '')
  else
    GlobalFolderSizes.NotePanelRoot(Self, P);
  { Повний обсяг у статусі — один обхід поточної папки, як запит її розміру
    з батьківської. Не сума кожної вкладеної. }
  if not IsSearchView and not IsBranchView and not IsRemotePath(P) and
     not UiSkipNetworkTouch(P) and
     not IsRecycleBinPath(P) and not IsVibeNetworkPath(P) and
     not IsVirtualShellPath(P) and not IsThisPCPath(P) and
     not IsDeviceNamespacePath(P) and not IsPortableDevicePath(P) and
     not SplitArchivePath(P, Arc, Inner) then
  begin
    GlobalFolderSizes.RequestHere(Self, P);
    if Assigned(FThumbTimer) then
      FThumbTimer.Enabled := True;
  end;
end;

function TFilePanel.FolderSizeCandidate(const AEntry: TFileEntry): Boolean;
var
  Arc, Inner: string;
begin
  Result := AEntry.IsDirectory and (AEntry.FreeBytes <= 0) and (AEntry.FullPath <> '') and
    ((AEntry.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) = 0) and
    not IsVirtualShellPath(AEntry.FullPath) and not IsThisPCPath(AEntry.FullPath) and
    not IsDeviceNamespacePath(AEntry.FullPath) and
    not IsPortableDevicePath(AEntry.FullPath) and
    not IsRemotePath(AEntry.FullPath) and
    not SplitArchivePath(AEntry.FullPath, Arc, Inner);
end;

function TFilePanel.FolderSizeOrderRange(out AStart, AEnd: Integer): Boolean;
var
  SB: TVertScrollBox;
  Cols, TS, Total: Integer;
  TileH, SlotW, PadX, VPos, ViewH, RH: Single;
begin
  AStart := 0;
  AEnd := -1;
  Result := False;
  if FDestroying then
    Exit;
  SB := CurrentScrollBox;
  if SB = nil then
    Exit;
  Total := VisualCount;
  Result := True;
  if Total <= 0 then
    Exit;
  VPos := SB.ViewportPosition.Y;
  ViewH := SB.Height;
  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    if RH <= 0 then
    begin
      Result := False;
      Exit;
    end;
    { Как прев’ю: видимі рядки і ще два знизу. }
    AStart := Max(0, Floor(VPos / RH));
    AEnd := Min(Total - 1, Ceil((VPos + ViewH) / RH) + 2);
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    if (Cols <= 0) or (TileH <= 0) or (TS <= 0) or (SlotW <= 0) or (PadX < -1) then
    begin
      Result := False;
      Exit;
    end;
    AStart := Max(0, Floor(VPos / TileH) * Cols);
    AEnd := Min(Total - 1, Ceil((VPos + ViewH) / TileH) * Cols + Cols * 2);
  end;
  if AEnd < AStart then
    AEnd := -1;
end;

procedure TFilePanel.OrderVisibleFolderSizes;
var
  Paths: TList<string>;
  Modified: TList<TDateTime>;
  Entries: uFileModel.TFileEntryList;
  Entry: TFileEntry;
  StartIdx, EndIdx, I, Actual: Integer;
  Key, Folder: string;
begin
  if FDestroying or not FShowFolderSizes or not Assigned(GlobalFolderSizes) then
    Exit;
  if not FolderSizeOrderRange(StartIdx, EndIdx) then
    Exit;
  Folder := ExcludeTrailingPathDelimiter(GetCurrentPathImpl);
  if not SameText(Folder, FSizeWarmPath) then
  begin
    FSizeWarmPath := Folder;
    FSizeWarmDone := False;
  end;
  Key := Folder + #1 + IntToStr(Ord(ViewMode)) + #1 + IntToStr(StartIdx) + #1 +
    IntToStr(EndIdx);
  Entries := GetCurrentEntries;
  if Assigned(Entries) and (EndIdx >= StartIdx) then
    for I := StartIdx to EndIdx do
    begin
      if not VisualToActual(I, Actual) then
        Continue;
      Key := Key + #1 + Entries[Actual].FullPath;
    end;
  if Key = FSizeKey then
    Exit;
  FSizeKey := Key;
  Paths := TList<string>.Create;
  Modified := TList<TDateTime>.Create;
  try
    if Assigned(Entries) and (EndIdx >= StartIdx) then
      for I := StartIdx to EndIdx do
      begin
        if not VisualToActual(I, Actual) then
          Continue;
        Entry := Entries[Actual];
        if not FolderSizeCandidate(Entry) then
          Continue;
        Paths.Add(Entry.FullPath);
        Modified.Add(Entry.Modified);
      end;
    GlobalFolderSizes.RequestFolders(Self, Paths.ToArray, Modified.ToArray);
  finally
    Paths.Free;
    Modified.Free;
  end;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True;
end;

procedure TFilePanel.OrderIdleFolderSizes(out AHold: Boolean);
const
  IdleMs = 400;
  MaxN = 100;
  NearRows = 4;
var
  Paths: TList<string>;
  Modified: TList<TDateTime>;
  Entries: uFileModel.TFileEntryList;
  Entry: TFileEntry;
  SB: TVertScrollBox;
  Cols, TS, Total, StartIdx, EndIdx, VisRow0, VisRow1, LastRow, Added, D, Row: Integer;
  TileH, SlotW, PadX: Single;
  NowTick: UInt64;

  procedure AddRow(ARow: Integer);
  var
    Base, C, Vis, Actual: Integer;
  begin
    if (ARow < 0) or (ARow > LastRow) or (Added >= MaxN) then
      Exit;
    Base := ARow * Cols;
    for C := 0 to Cols - 1 do
    begin
      if Added >= MaxN then
        Exit;
      Vis := Base + C;
      if Vis >= Total then
        Exit;
      if (EndIdx >= StartIdx) and (Vis >= StartIdx) and (Vis <= EndIdx) then
        Continue;
      if not VisualToActual(Vis, Actual) then
        Continue;
      Entry := Entries[Actual];
      if not FolderSizeCandidate(Entry) then
        Continue;
      if not GlobalFolderSizes.NeedsWalk(Entry.FullPath, Entry.Modified) then
        Continue;
      Paths.Add(Entry.FullPath);
      Modified.Add(Entry.Modified);
      Inc(Added);
    end;
  end;

begin
  AHold := False;
  if FDestroying or not FShowFolderSizes or not Assigned(GlobalFolderSizes) then
    Exit;
  if IsRemotePath(GetCurrentPathImpl) then
    Exit;
  if FSizeWarmDone then
    Exit;
  AHold := True;
  if FSizeKey = '' then
  begin
    OrderVisibleFolderSizes;
    if FSizeKey = '' then
      Exit;
  end;
  NowTick := TThread.GetTickCount64;
  if (FThumbMoveTick <> 0) and (NowTick - FThumbMoveTick < IdleMs) then
    Exit;
  if not GlobalFolderSizes.IdleForWarm then
    Exit;
  if not FolderSizeOrderRange(StartIdx, EndIdx) then
    Exit;
  SB := CurrentScrollBox;
  Entries := GetCurrentEntries;
  Total := VisualCount;
  if (SB = nil) or not Assigned(Entries) or (Total <= 0) or (EndIdx < StartIdx) then
  begin
    FSizeWarmDone := True;
    AHold := False;
    Exit;
  end;
  if ViewMode = vmDetails then
  begin
    if RowHeight <= 0 then
      Exit;
    Cols := 1;
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    if (Cols <= 0) or (TileH <= 0) or (TS <= 0) or (SlotW <= 0) or (PadX < -1) then
      Exit;
  end;
  VisRow0 := StartIdx div Cols;
  VisRow1 := EndIdx div Cols;
  LastRow := (Total - 1) div Cols;

  Paths := TList<string>.Create;
  Modified := TList<TDateTime>.Create;
  try
    Added := 0;
    for D := 1 to NearRows do
      AddRow(VisRow1 + D);
    for D := 1 to NearRows do
      AddRow(VisRow0 - D);
    Row := VisRow1 + NearRows + 1;
    while (Row <= LastRow) and (Added < MaxN) do
    begin
      AddRow(Row);
      Inc(Row);
    end;
    Row := VisRow0 - NearRows - 1;
    while (Row >= 0) and (Added < MaxN) do
    begin
      AddRow(Row);
      Dec(Row);
    end;
    if Added = 0 then
    begin
      FSizeWarmDone := True;
      AHold := False;
      Exit;
    end;
    GlobalFolderSizes.WarmFolders(Self, Paths.ToArray, Modified.ToArray);
  finally
    Paths.Free;
    Modified.Free;
  end;
end;

procedure TFilePanel.QueueFolderSizes(AList: uFileModel.TFileEntryList);
begin
  if FDestroying or not FShowFolderSizes or not Assigned(GlobalFolderSizes) or
     not Assigned(AList) or (AList.Count = 0) then
    Exit;
  { Новий список: видимі знову перші, навіть якщо індекси кадру збіглися.
    Прогрів попередньої папки в чергу нової не тягнемо. }
  FSizeKey := '';
  FSizeWarmDone := False;
  GlobalFolderSizes.CancelWarm(Self);
  OrderVisibleFolderSizes;
end;

procedure TFilePanel.ArmFolderSizes;
begin
  if FDestroying or not FShowFolderSizes then
    Exit;
  SyncFolderSizeRoot;
  QueueFolderSizes(GetCurrentEntries);
end;

procedure TFilePanel.CancelPendingIO;
var
  J: Integer;
begin
  if FNet <> nil then
    FNet.CancelJobs;
  for J := 0 to FTabs.Count - 1 do
    AbandonTabLoad(J);
end;

procedure TFilePanel.FolderSizeWake;
begin
  if FDestroying then
    Exit;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True;
end;

procedure TFilePanel.InvalidateFolderSizes;
begin
  if FDestroying or not Assigned(GlobalFolderSizes) then
    Exit;
  GlobalFolderSizes.InvalidateUnder(GetCurrentPathImpl);
end;

function TFilePanel.ShowsParentRow(const APath: string): Boolean;
begin
  if IsVibeNetworkPath(APath) then
    Exit(True);
  Result := ParentOfBrowsablePath(APath) <> '';
  if Result and IsDriveRoot(APath) and FShowDriveBar then
    Result := False;
end;

function TFilePanel.HasParentDirectory: Boolean;
begin
  Result := IsSearchView or ShowsParentRow(GetCurrentPathImpl);
end;

procedure TFilePanel.SetShowDriveBar(AShow: Boolean);
var
  I, J, Delta: Integer;
  Tab: TFileTab;
begin
  if Assigned(FDriveBar) then
  begin
    FDriveBar.Visible := AShow;
    if AShow then
      FDriveBar.Height := 56
    else
      FDriveBar.Height := 0;
  end;

  if FShowDriveBar = AShow then
    Exit;

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    SaveTabCursor(FActiveTabIndex);

  if AShow then
    Delta := -1
  else
    Delta := 1;
  FShowDriveBar := AShow;

  for I := 0 to FTabs.Count - 1 do
  begin
    if not IsDriveRoot(FTabs[I].Path) then
      Continue;
    Tab := FTabs[I];
    if Assigned(Tab.SelectedIndices) then
      for J := 0 to Tab.SelectedIndices.Count - 1 do
        if Delta < 0 then
          Tab.SelectedIndices[J] := Max(0, Tab.SelectedIndices[J] - 1)
        else
          Tab.SelectedIndices[J] := Tab.SelectedIndices[J] + 1;
    if Delta < 0 then
      Tab.CursorIndex := Max(0, Tab.CursorIndex - 1)
    else
      Inc(Tab.CursorIndex);
    if (Delta < 0) and (Tab.CursorPath = #1) then
      Tab.CursorPath := PathFromVisualIndex(Tab, Tab.CursorIndex);
    FTabs[I] := Tab;
  end;

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    RestoreTabCursor(FActiveTabIndex);
  RebuildContent;
  KeepFocusVisible;
end;

procedure TFilePanel.NavigateToParent;
var
  ParentPath, CurrentPath: string;
begin
  if FTabs.Count = 0 then Exit;
  CurrentPath := FTabs[FActiveTabIndex].Path;
  if IsVibeNetworkPath(CurrentPath) then
  begin
    ParentPath := VibeNetworkParent(CurrentPath);
    if ParentPath = '' then
    begin
      if (FNetBack <> '') and not IsVibeNetworkPath(FNetBack) and
         IsListablePath(FNetBack) then
        ParentPath := FNetBack
      else
        ParentPath := ComputerFolderPath;
    end;
    if ParentPath <> '' then
      Navigate(ParentPath, CurrentPath);
    Exit;
  end;
  ParentPath := ParentOfBrowsablePath(CurrentPath);
  if IsBrowsablePath(ParentPath) and (ParentPath <> CurrentPath) then
    Navigate(ParentPath, CurrentPath);
end;

procedure TFilePanel.UpdatePathLabel;
begin
  if Assigned(FPathEdit) and FPathEdit.Visible then
    Exit;
  RebuildBreadcrumbs;
end;

function TFilePanel.DetailsFontSize: Single;
begin
  Result := Max(11, Round(FListFontSize * ZoomPercent / 100));
end;

function TFilePanel.MeasureColText(const AText: string; ASize: Single): Single;
begin
  if FColMeasure = nil then
  begin
    FColMeasure := TTextLayoutManager.DefaultTextLayout.Create;
    FColMeasure.WordWrap := False;
  end;
  FColMeasure.BeginUpdate;
  try
    FColMeasure.Text := AText;
    FColMeasure.Font.Family := FluentFontFamily;
    FColMeasure.Font.Size := ASize;
    FColMeasure.Font.Style := [];
  finally
    FColMeasure.EndUpdate;
  end;
  Result := Ceil(FColMeasure.TextWidth);
end;

procedure TFilePanel.InvalidateColLayout;
begin
  FColFs := 0;
  FColLayoutW := -1;
end;

procedure TFilePanel.EnsureColTemplates;
var
  Fs, TypeW: Single;

  function Keep(APrev, ANew: Single): Single;
  begin
    { Повторный замер шрифта гуляет на пару пикселей и сдвигал колонки. }
    if (APrev > 0) and (Abs(ANew - APrev) < 4) then
      Result := APrev
    else
      Result := ANew;
  end;

begin
  Fs := DetailsFontSize;
  if (Abs(Fs - FColFs) < 0.05) and (FColSizeW > 0) then
    Exit;
  FColFs := Fs;
  FColPad := Max(8, Round(0.6 * Fs));
  FColGap := Max(8, Round(0.7 * Fs));
  FColMinName := Max(140, Round(18 * Fs));
  { Ширина не зависит от текущего списка: иначе колонка прыгает, когда позже
    находится более длинный тип. }
  { net.share сюда не входит: «Спільний ресурс» шире «Папка» и «JPEG»
    и отодвигает «Тип» к имени на обычном списке. Ширина шары — FColShareW. }
  TypeW := MeasureColText(L('model.folder'), Fs);
  TypeW := Max(TypeW, MeasureColText(L('panel.col.type'), Fs));
  TypeW := Max(TypeW, MeasureColText('JPEG', Fs));
  FColTypeW := Keep(FColTypeW, TypeW + FColPad);
  FColShareW := Keep(FColShareW,
    Max(MeasureColText(L('net.share'), Fs), MeasureColText(L('net.node'), Fs)) + FColPad);
  FColIpW := Keep(FColIpW, MeasureColText('255.255.255.255', Fs) + FColPad);
  FColNetKindW := Keep(FColNetKindW,
    Max(Max(MeasureColText('Raspberry Pi · SMB', Fs), MeasureColText(L('net.col.vendor'), Fs)),
      MeasureColText(L('net.share'), Fs)) + FColPad);
  FColMacW := Keep(FColMacW, MeasureColText('AA-BB-CC-DD-EE-FF', Fs) + FColPad);
  FColSizeW := Keep(FColSizeW,
    Max(MeasureColText(L('panel.col.size'), Fs), MeasureColText('999.99 Gb', Fs)) + FColPad);
  FColThisPCSizeW := Keep(FColThisPCSizeW,
    Max(MeasureColText(L('panel.col.freeused'), Fs),
      MeasureColText('999.99 Gb / 999.99 Gb', Fs)) + FColPad);
  FColDateFullW := Keep(FColDateFullW, MeasureColText('31.12.2026 23:59', Fs) + FColPad);
  FColDateMedW := Keep(FColDateMedW, MeasureColText('31.12.26 23:59', Fs) + FColPad);
  FColDateShortW := Keep(FColDateShortW, MeasureColText('31.12.26', Fs) + FColPad);
  FColLayoutW := -1;
end;

function TFilePanel.ColumnHeaderShift: Single;
begin
  { Заголовок внутри отступа адреса. AbsoluteRect на старте ещё 0 и потом
    сдвигал подписи влево. }
  Result := 0;
  if Assigned(FPathAndHeader) then
    Result := FPathAndHeader.Padding.Left;
end;

procedure TFilePanel.RecalcColLayout(AContentWidth: Single);
const
  TwoLineHyst = 10;
var
  W, SizeW, NameLeft, Need: Single;
  ThisPC, WasTwo: Boolean;

  function TypeLeft(ADateW: Single; AHasDate: Boolean): Single;
  var
    Right, SizeR, SizeL: Single;
  begin
    Right := W - 6;
    if not AHasDate then
      SizeR := Right
    else
      SizeR := Right - ADateW - FColGap;
    SizeL := SizeR - SizeW;
    Result := SizeL - FColGap - FColTypeW;
  end;

  function NameRoom(ADateW: Single; AHasDate: Boolean): Single;
  begin
    Result := TypeLeft(ADateW, AHasDate) - FColGap - NameLeft;
  end;

begin
  EnsureColTemplates;
  ThisPC := IsThisPCPath(GetCurrentPathImpl);
  var NetMode := NetColKind;
  WasTwo := FColTwoLine;
  if (Abs(AContentWidth - FColLayoutW) < 0.5) and (ThisPC = FColThisPC) and
     (NetMode = FColNetMode) then
    Exit;
  FColLayoutW := AContentWidth;
  FColThisPC := ThisPC;
  FColNetMode := NetMode;
  W := AContentWidth - SCROLLBAR_RESERVE;
  if ThisPC then
    SizeW := FColThisPCSizeW
  else if NetMode = 1 then
    SizeW := FColNetKindW
  else
    SizeW := FColSizeW;
  NameLeft := 6 + 14 + Round(22 * ZoomPercent / 100) + 16;
  FColShowType := True;
  FColShowSize := True;
  if NetMode = 1 then
  begin
    { IP стоит в колонке типа. Узкое имя уходит на вторую строку вместе с MAC. }
    FColDateMode := dcmFull;
    Need := Max(80, Round(FColMinName * 0.42));
    if WasTwo then
      Need := Need + TwoLineHyst;
    FColTwoLine := NameRoom(FColMacW, True) - (FColIpW - FColTypeW) < Need;
    Exit;
  end;
  if NetMode = 2 then
  begin
    FColShowSize := False;
    FColDateMode := dcmHidden;
    FColTwoLine := False;
    Exit;
  end;
  { Вторая строка только когда имя уже заметно уже минимума одной строки. }
  Need := Max(80, Round(FColMinName * 0.42));
  if WasTwo then
    Need := Need + TwoLineHyst;

  if ThisPC then
  begin
    FColDateMode := dcmHidden;
    FColTwoLine := NameRoom(0, False) < Need;
    Exit;
  end;

  if NameRoom(FColDateShortW, True) >= Need then
  begin
    FColTwoLine := False;
    if NameRoom(FColDateFullW, True) >= FColMinName then
      FColDateMode := dcmFull
    else if NameRoom(FColDateMedW, True) >= FColMinName then
      FColDateMode := dcmMed
    else
      FColDateMode := dcmShort;
  end
  else
  begin
    FColTwoLine := True;
    FColDateMode := dcmShort;
  end;
end;

function TFilePanel.FormatRowDate(const AEntry: TFileEntry): string;
begin
  Result := '';
  if FColNetMode = 1 then
    Exit(AEntry.DisplayDate);
  if AEntry.Modified <= 0 then
    Exit;
  case FColDateMode of
    dcmFull: Result := FormatDateTime('dd.mm.yyyy HH:nn', AEntry.Modified);
    dcmMed: Result := FormatDateTime('dd.mm.yy HH:nn', AEntry.Modified);
    dcmShort: Result := FormatDateTime('dd.mm.yy', AEntry.Modified);
  else
    Result := FormatDateTime('dd.mm.yyyy', AEntry.Modified);
  end;
end;

procedure TFilePanel.DrawTrimmedText(Canvas: TCanvas; const ARect: TRectF;
  const AText: string; AColor: TAlphaColor; AOpacity: Single;
  AAlign: TTextAlign; ASize: Single; ATrim: TTextTrimming);
begin
  if (AText = '') or (ARect.Width < 4) or (ARect.Height < 4) then
    Exit;
  if AOpacity < 0.99 then
  begin
    var Rec: TAlphaColorRec;
    Rec.Color := AColor;
    Rec.A := Max(0, Min(255, Round(Rec.A * AOpacity)));
    AColor := Rec.Color;
  end;
  if FNameLayout = nil then
    FNameLayout := TTextLayoutManager.DefaultTextLayout.Create;
  FNameLayout.BeginUpdate;
  try
    FNameLayout.Text := AText;
    FNameLayout.Font.Family := FluentFontFamily;
    FNameLayout.Font.Size := ASize;
    FNameLayout.Font.Style := [];
    FNameLayout.Color := AColor;
    FNameLayout.WordWrap := False;
    FNameLayout.Trimming := ATrim;
    FNameLayout.HorizontalAlign := AAlign;
    FNameLayout.VerticalAlign := TTextAlign.Center;
    FNameLayout.TopLeft := ARect.TopLeft;
    FNameLayout.MaxSize := TPointF.Create(ARect.Width, ARect.Height);
  finally
    FNameLayout.EndUpdate;
  end;
  FNameLayout.RenderLayout(Canvas);
end;

procedure TFilePanel.GetColumnBounds(AContentWidth: Single;
  out NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single);
var
  ER, StartX, NameW, TypeW, SizeW, DateW, Gap: Single;
  ThisPC: Boolean;
  FirstMeta: Single;
begin
  RecalcColLayout(AContentWidth);
  if ViewMode <> vmDetails then
  begin
    ThisPC := IsThisPCPath(GetCurrentPathImpl);
    if FColNetMode = 1 then
    begin
      NameW := 120;
      TypeW := 120;
      SizeW := 130;
      DateW := 0;
    end
    else if FColNetMode = 2 then
    begin
      NameW := 160;
      TypeW := 80;
      SizeW := 0;
      DateW := 0;
    end
    else if ThisPC then
    begin
      NameW := 80;
      TypeW := 80;
      SizeW := 180;
      DateW := 0;
    end
    else
    begin
      NameW := 80;
      TypeW := 80;
      SizeW := 80;
      DateW := 80;
    end;
    StartX := (AContentWidth - (NameW + TypeW + SizeW + DateW)) / 2;
    NameL := StartX;         NameR := NameL + NameW;
    TypeL := NameR;          TypeR := TypeL + TypeW;
    SizeL := TypeR;          SizeR := SizeL + SizeW;
    DateL := SizeR;          DateR := DateL + DateW;
    Exit;
  end;

  ER := AContentWidth - SCROLLBAR_RESERVE;
  Gap := FColGap;
  DateR := ER - 6;

  if FColDateMode = dcmHidden then
    DateL := DateR
  else
  begin
    if FColNetMode = 1 then
      DateW := FColMacW
    else
      case FColDateMode of
        dcmMed: DateW := FColDateMedW;
        dcmShort: DateW := FColDateShortW;
      else
        DateW := FColDateFullW;
      end;
    DateL := DateR - DateW;
  end;

  if FColShowSize then
  begin
    if FColNetMode = 1 then
      SizeW := FColNetKindW
    else if IsThisPCPath(GetCurrentPathImpl) then
      SizeW := FColThisPCSizeW
    else
      SizeW := FColSizeW;
    if FColDateMode = dcmHidden then
      SizeR := DateR
    else
      SizeR := DateL - Gap;
    SizeL := SizeR - SizeW;
  end
  else
  begin
    SizeR := DateL;
    SizeL := DateL;
  end;

  if FColShowType then
  begin
    TypeR := SizeL - Gap;
    if FColNetMode = 1 then
      TypeL := TypeR - FColIpW
    else if FColNetMode = 2 then
      TypeL := TypeR - Max(FColTypeW, FColShareW)
    else
      TypeL := TypeR - FColTypeW;
  end
  else
  begin
    TypeR := SizeL;
    TypeL := SizeL;
  end;

  FirstMeta := ER - 6;
  if FColShowType then
    FirstMeta := TypeL
  else if FColShowSize then
    FirstMeta := SizeL
  else if FColDateMode <> dcmHidden then
    FirstMeta := DateL;
  NameL := 20;
  NameR := FirstMeta - Gap;
  if NameR < NameL + 40 then
    NameR := ER - 6;
  if IsRecycleBinPath(GetCurrentPathImpl) and FColShowType and (TypeR > TypeL + 40) then
  begin
    var NameCap := FColMinName;
    if NameCap < 160 then
      NameCap := 160;
    if NameCap > 220 then
      NameCap := 220;
    if NameL + NameCap < TypeR - 80 then
    begin
      NameR := NameL + NameCap;
      TypeL := NameR + Gap;
    end;
  end;
end;

procedure TFilePanel.GetHeaderColumnBounds(AContentWidth: Single;
  out NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single);
var
  ER, Inner, UnitW, Pad: Single;
  Parts: Single;
begin
  RecalcColLayout(AContentWidth);
  { В корне сети колонки IP / производитель / MAC остаются на своих местах. }
  if (ViewMode <> vmDetails) or not FColTwoLine or (FColNetMode = 1) then
  begin
    GetColumnBounds(AContentWidth, NameL, NameR, TypeL, TypeR, SizeL, SizeR,
      DateL, DateR);
    Exit;
  end;

  ER := AContentWidth - SCROLLBAR_RESERVE;
  Pad := 8;
  Inner := ER - Pad * 2;
  if Inner < 40 then
    Inner := 40;
  if IsThisPCPath(GetCurrentPathImpl) then
    Parts := 3.4
  else
    Parts := 4.4;
  UnitW := Inner / Parts;
  NameL := Pad;
  NameR := NameL + UnitW * 1.4;
  TypeL := NameR;
  TypeR := TypeL + UnitW;
  SizeL := TypeR;
  SizeR := SizeL + UnitW;
  if IsThisPCPath(GetCurrentPathImpl) then
  begin
    DateL := SizeR;
    DateR := SizeR;
  end
  else
  begin
    DateL := SizeR;
    DateR := DateL + UnitW;
  end;
end;





procedure TFilePanel.ApplyPathEditTheme;
begin
  if not Assigned(FPathEdit) then
    Exit;
  FPathEdit.FillMode := fefTransparent;
  FPathEdit.ApplyTheme(FColors);
end;

constructor TCrumbSkipPopup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Placement := TPlacement.Absolute;
  ClipChildren := False;
  BorderWidth := 0;
  AniDuration := 0;
  ShowHint := False;
  Hint := '';
  FBodyW := 180;

  FHost := TRectangle.Create(Self);
  FHost.Parent := Self;
  FHost.Align := TAlignLayout.Client;
  FHost.Margins.Rect := TRectF.Create(CrumbMenuShadowL, CrumbMenuShadowT,
    CrumbMenuShadowR, CrumbMenuShadowB);
  FHost.XRadius := 8;
  FHost.YRadius := 8;
  FHost.Stroke.Kind := TBrushKind.Solid;
  FHost.Stroke.Thickness := 1;
  FHost.Fill.Kind := TBrushKind.Solid;
  FHost.Padding.Rect := TRectF.Create(6, 6, 6, 6);
  FHost.HitTest := True;
  FHost.ShowHint := False;
  FHost.Hint := '';

  FShadow := TShadowEffect.Create(FHost);
  FShadow.Parent := FHost;
  ApplyFluentShadow(FShadow, False);

  FList := TLayout.Create(Self);
  FList.Parent := FHost;
  FList.Align := TAlignLayout.Top;
  FList.Height := 0;
  FList.HitTest := False;
  FList.ShowHint := False;

  FLayout := TTextLayoutManager.DefaultTextLayout.Create;
  FLayout.Font.Family := FluentFontFamily;
  FLayout.Font.Size := 13;
  FLayout.WordWrap := False;
  SyncSize;
end;

destructor TCrumbSkipPopup.Destroy;
begin
  FPanel := nil;
  FreeAndNil(FLayout);
  inherited;
end;

procedure TCrumbSkipPopup.SyncSize;
begin
  Width := FBodyW + CrumbMenuShadowL + CrumbMenuShadowR;
  Height := FList.Height + 12 + CrumbMenuShadowT + CrumbMenuShadowB;
end;

procedure TCrumbSkipPopup.ClearItems;
begin
  while FList.ControlsCount > 0 do
    FList.Controls[0].Free;
  FList.Height := 0;
  FBodyW := 180;
  SyncSize;
end;

procedure TCrumbSkipPopup.AddFolder(const ACaption, APath: string);
var
  Row: TRectangle;
  Cap: TText;
  Need: Single;
begin
  FLayout.BeginUpdate;
  try
    FLayout.MaxSize := TPointF.Create(4000, 40);
    FLayout.Text := ACaption;
  finally
    FLayout.EndUpdate;
  end;
  Need := Ceil(FLayout.TextWidth) + 36;
  if Need > FBodyW then
    FBodyW := Need;
  if FBodyW > 420 then
    FBodyW := 420;

  Row := TRectangle.Create(Self);
  Row.Parent := FList;
  Row.Align := TAlignLayout.Top;
  Row.Height := 32;
  Row.XRadius := 6;
  Row.YRadius := 6;
  Row.Stroke.Kind := TBrushKind.None;
  Row.Fill.Kind := TBrushKind.Solid;
  Row.Fill.Color := TAlphaColors.Null;
  Row.HitTest := True;
  Row.ShowHint := False;
  Row.Hint := '';
  Row.Cursor := crHandPoint;
  Row.TagString := APath;
  Row.OnMouseEnter := ItemEnter;
  Row.OnMouseLeave := ItemLeave;
  Row.OnClick := ItemClick;

  Cap := TText.Create(Row);
  Cap.Parent := Row;
  Cap.Align := TAlignLayout.Client;
  Cap.Margins.Rect := TRectF.Create(10, 0, 8, 0);
  Cap.HitTest := False;
  Cap.ShowHint := False;
  Cap.Hint := '';
  Cap.Text := ACaption;
  ApplyFluentText(Cap, 13, False);
  Cap.TextSettings.HorzAlign := TTextAlign.Leading;
  Cap.TextSettings.VertAlign := TTextAlign.Center;
  Cap.TextSettings.Trimming := TTextTrimming.Character;
  Cap.TextSettings.WordWrap := False;
  Cap.TextSettings.FontColor := FColors.TextColor;

  FList.Height := FList.Height + 32;
  SyncSize;
end;

procedure TCrumbSkipPopup.ApplyTheme(const AColors: TThemeColors);
var
  I, J: Integer;
  Row: TRectangle;
begin
  FColors := AColors;
  if Assigned(FHost) then
  begin
    FHost.Fill.Color := AColors.CardBackground;
    FHost.Stroke.Color := AColors.CardStroke;
  end;
  ApplyFluentShadow(FShadow, AColors.IsDark);
  if not Assigned(FList) then
    Exit;
  for I := 0 to FList.ControlsCount - 1 do
  begin
    if not (FList.Controls[I] is TRectangle) then
      Continue;
    Row := TRectangle(FList.Controls[I]);
    Row.Fill.Color := TAlphaColors.Null;
    for J := 0 to Row.ControlsCount - 1 do
      if Row.Controls[J] is TText then
        TText(Row.Controls[J]).TextSettings.FontColor := AColors.TextColor;
  end;
end;

procedure TCrumbSkipPopup.ItemEnter(Sender: TObject);
begin
  if Sender is TRectangle then
    TRectangle(Sender).Fill.Color := FColors.ItemHover;
end;

procedure TCrumbSkipPopup.ItemLeave(Sender: TObject);
begin
  if Sender is TRectangle then
    TRectangle(Sender).Fill.Color := TAlphaColors.Null;
end;

procedure TCrumbSkipPopup.ItemClick(Sender: TObject);
var
  Path: string;
  Panel: TFilePanel;
begin
  Path := '';
  Panel := FPanel;
  if Sender is TRectangle then
    Path := TRectangle(Sender).TagString;
  IsOpen := False;
  TThread.ForceQueue(nil,
    procedure
    begin
      if (Panel = nil) or Panel.FDestroying or (Path = '') then
        Exit;
      if IsBrowsablePath(Path) then
        Panel.Navigate(Path);
    end);
end;

procedure TCrumbSkipPopup.PopupAt(const AScreen: TPointF);
begin
  PlacementTarget := nil;
  Placement := TPlacement.Absolute;
  PlacementRectangle.Rect := TRectF.Create(AScreen.X, AScreen.Y, AScreen.X, AScreen.Y);
  HorizontalOffset := 0;
  VerticalOffset := 0;
  IsOpen := True;
end;

function TCrumbSkipPopup.ContainsScreen(const AScreen: TPointF): Boolean;
var
  Form: TCommonCustomForm;
  P: TPointF;
begin
  Result := False;
  if (not IsOpen) or not (PopupForm is TCommonCustomForm) then
    Exit;
  Form := TCommonCustomForm(PopupForm);
  P := Form.ScreenToClient(AScreen);
  Result := (P.X >= 0) and (P.Y >= 0) and (P.X < Form.Width) and (P.Y < Form.Height);
end;

procedure TFilePanel.RebuildBreadcrumbs;
var
  Full, Drive, Rest, Name, Acc, Key: string;
  Slash, I, Tail, K: Integer;
  Names, Paths: TStringList;
  X, Avail: Single;
  Layout: TTextLayout;

  function Measure(const S: string): Single;
  begin
    Layout.BeginUpdate;
    try
      Layout.MaxSize := TPointF.Create(4000, 40);
      Layout.WordWrap := False;
      Layout.Text := S;
    finally
      Layout.EndUpdate;
    end;
    Result := Ceil(Layout.TextWidth) + 4;
  end;

  function SepW: Single;
  begin
    Result := Measure('>') + 2;
  end;

  function CrumbW(const S: string): Single;
  begin
    Result := Measure(S) + 10;
  end;

  function ChainW(AFrom, ATo: Integer; AEllipsis: Boolean): Single;
  var
    J: Integer;
  begin
    Result := 4 + CrumbW(Names[0]);
    if AEllipsis then
      Result := Result + SepW + CrumbW(CrumbEllipsisChar);
    for J := AFrom to ATo do
      Result := Result + SepW + CrumbW(Names[J]);
    Result := Result + 8;
  end;

  procedure AddChip(const AText, APath: string; AIndex: Integer);
  var
    Chip: TRectangle;
    Lbl: TText;
    W, H: Single;
    Sep: Boolean;
  begin
    Sep := AIndex = CrumbSepTag;
    if Sep then
      W := Measure(AText) + 2
    else
      W := Measure(AText) + 8;
    H := Max(FCrumbsHost.Height, 22);
    Chip := TRectangle.Create(FCrumbsHost);
    Chip.Parent := FCrumbsHost;
    Chip.Align := TAlignLayout.None;
    Chip.SetBounds(X, 0, W, H);
    Chip.Stroke.Kind := TBrushKind.None;
    Chip.Fill.Kind := TBrushKind.Solid;
    Chip.Fill.Color := TAlphaColors.Null;
    Chip.XRadius := 4;
    Chip.YRadius := 4;
    Chip.Tag := AIndex;
    Chip.TagString := APath;
    Chip.ShowHint := False;
    Chip.Hint := '';
    { HitTest выключен: FMX бьёт детей в обратном порядке. Клик и hover — по X. }
    Chip.HitTest := False;

    Lbl := TText.Create(Chip);
    Lbl.Parent := Chip;
    Lbl.Align := TAlignLayout.Client;
    Lbl.Text := AText;
    Lbl.HitTest := False;
    Lbl.ShowHint := False;
    Lbl.Hint := '';
    ApplyFluentText(Lbl, 14, True);
    Lbl.TextSettings.HorzAlign := TTextAlign.Center;
    Lbl.TextSettings.VertAlign := TTextAlign.Center;
    if Sep or not FActive then
      Lbl.TextSettings.FontColor := FColors.SubTextColor
    else
      Lbl.TextSettings.FontColor := FColors.TextColor;
    if Sep then
      X := X + W
    else
      X := X + W + 2;
    if AIndex = CrumbEllipsisTag then
      FCrumbEllipsis := Chip;
  end;

  procedure ApplyHostWidth(AClip: Boolean);
  var
    HostW, OldW: Single;
  begin
    OldW := FCrumbsHost.Width;
    HostW := FCrumbContentW;
    if HostW < 20 then
      HostW := 20;
    if AClip and Assigned(FCrumbsBox) and (FCrumbsBox.Width > 1) and
       (HostW > FCrumbsBox.Width) then
      HostW := FCrumbsBox.Width;
    FCrumbsHost.Align := TAlignLayout.None;
    FCrumbsHost.Position.Point := TPointF.Create(0, 0);
    if Assigned(FCrumbsBox) then
      FCrumbsHost.Height := Max(FCrumbsBox.Height, 22);
    FCrumbsHost.Width := HostW;
    if AClip and Assigned(FCrumbsBox) and
       ((FCrumbsBox.ViewportPosition.X <> 0) or
        (FCrumbsBox.ViewportPosition.Y <> 0)) then
      FCrumbsBox.ViewportPosition := TPointF.Create(0, 0);
    if Abs(HostW - OldW) > 0.5 then
      CloseCrumbSkipMenu;
  end;

  procedure ClearCrumbRow;
  begin
    CloseCrumbSkipMenu;
    FCrumbEllipsis := nil;
    while FCrumbsHost.ControlsCount > 0 do
      FCrumbsHost.Controls[0].Free;
    FCrumbPaths.Clear;
    if Assigned(FCrumbNames) then
      FCrumbNames.Clear;
    FCrumbHideFrom := -1;
    FCrumbHideTo := -1;
    FCrumbHoverIdx := -1;
    FCrumbKey := '';
    FCrumbContentW := 0;
    if Assigned(FCrumbsBox) then
      FCrumbsBox.Cursor := crDefault;
  end;

begin
  if FCrumbBusy or not Assigned(FCrumbsHost) or not Assigned(FCrumbPaths) or
     not Assigned(FCrumbNames) then
    Exit;
  FCrumbBusy := True;
  try
    Full := ExcludeTrailingPathDelimiter(GetCurrentPathImpl);
    if Full = '' then
    begin
      if (FCrumbsHost.ControlsCount > 0) or (FCrumbKey <> '') then
        ClearCrumbRow;
      Exit;
    end;
    if IsVibeNetworkPath(GetCurrentPathImpl) then
      Full := NormalizeVibeNetwork(GetCurrentPathImpl);

    Names := TStringList.Create;
    Paths := TStringList.Create;
    Layout := TTextLayoutManager.DefaultTextLayout.Create;
    Layout.Font.Family := FluentFontFamily;
    Layout.Font.Size := 14;
    Layout.Font.Style := [TFontStyle.fsBold];
    try
      Drive := ExtractFileDrive(Full);
      if IsVibeNetworkPath(Full) then
      begin
        Paths.Add('network://');
        Names.Add(L('drive.network'));
        if not IsVibeNetworkRoot(Full) then
        begin
          Paths.Add(Full);
          Name := VibeNetworkHost(Full);
          if Name = '' then
            Name := Full;
          Names.Add(Name);
        end;
      end
      else if IsVirtualShellPath(Full) then
      begin
        Acc := Full;
        while Acc <> '' do
        begin
          Paths.Insert(0, Acc);
          Name := DisplayNameForPath(Acc);
          if IsRecycleBinPath(Acc) then
            Name := L('bin.title');
          if Name = '' then
            Name := L('drive.device');
          Names.Insert(0, Name);
          if IsThisPCPath(Acc) then
            Break;
          Rest := ParentOfBrowsablePath(Acc);
          if (Rest = '') or SameText(Rest, Acc) then
            Break;
          Acc := Rest;
        end;
      end
      else if Drive = '' then
      begin
        Paths.Add(Full);
        Names.Add(Full);
      end
      else
      begin
        Acc := IncludeTrailingPathDelimiter(Drive);
        Paths.Add(Acc);
        Names.Add(Drive);

        Rest := Full;
        if StartsText(Acc, Rest) then
          Delete(Rest, 1, Length(Acc))
        else if StartsText(Drive, Rest) then
          Delete(Rest, 1, Length(Drive));
        if (Rest <> '') and (Rest[1] = '\') then
          Delete(Rest, 1, 1);

        while Rest <> '' do
        begin
          Slash := Pos('\', Rest);
          if Slash > 0 then
          begin
            Name := Copy(Rest, 1, Slash - 1);
            Delete(Rest, 1, Slash);
          end
          else
          begin
            Name := Rest;
            Rest := '';
          end;
          if Name = '' then
            Continue;
          Acc := IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(Acc)) + Name;
          Paths.Add(Acc);
          Names.Add(Name);
        end;
      end;

      if Names.Count = 0 then
      begin
        ClearCrumbRow;
        Exit;
      end;

      { Будь-який рядок крихт: середина зникає однією «…», корінь і хвіст лишаються. }
      Tail := -1;
      Avail := 0;
      if Assigned(FCrumbsBox) then
        Avail := FCrumbsBox.Width;
      if (Names.Count >= 3) and (Avail >= 8) and
         (ChainW(1, Names.Count - 1, False) > Avail) then
      begin
        Tail := 1;
        for K := Names.Count - 2 downto 1 do
          if ChainW(Names.Count - K, Names.Count - 1, True) <= Avail then
          begin
            Tail := K;
            Break;
          end;
      end;

      Key := IntToStr(Tail) + #10 + IntToStr(Ord(FActive)) + #10 +
        IntToHex(FColors.TextColor, 8) + IntToHex(FColors.SubTextColor, 8) + #10;
      if Assigned(FCrumbsBox) then
        Key := Key + IntToStr(Round(Max(FCrumbsBox.Height, 22) * 10));
      Key := Key + #10 + Paths.Text + #10 + Names.Text;
      if (Key = FCrumbKey) and (FCrumbsHost.ControlsCount > 0) then
      begin
        ApplyHostWidth(True);
        Exit;
      end;

      ClearCrumbRow;
      FCrumbPaths.Assign(Paths);
      FCrumbNames.Assign(Names);
      if Assigned(FCrumbsBox) then
        FCrumbsHost.Height := Max(FCrumbsBox.Height, 22);

      X := 4;
      if Tail < 0 then
      begin
        for I := 0 to Names.Count - 1 do
        begin
          if I > 0 then
            AddChip('>', '', CrumbSepTag);
          AddChip(Names[I], Paths[I], I);
        end;
      end
      else
      begin
        AddChip(Names[0], Paths[0], 0);
        AddChip('>', '', CrumbSepTag);
        AddChip(CrumbEllipsisChar, '', CrumbEllipsisTag);
        FCrumbHideFrom := 1;
        FCrumbHideTo := Names.Count - Tail - 1;
        for I := Names.Count - Tail to Names.Count - 1 do
        begin
          AddChip('>', '', CrumbSepTag);
          AddChip(Names[I], Paths[I], I);
        end;
      end;
      FCrumbContentW := X + 8;
      ApplyHostWidth(True);
      FCrumbKey := Key;
    finally
      Layout.Free;
      Names.Free;
      Paths.Free;
    end;
  finally
    FCrumbBusy := False;
  end;
end;

function TFilePanel.HitCrumbIndex(AContentX: Single): Integer;
var
  I, Idx: Integer;
  C: TControl;
begin
  Result := -1;
  if not Assigned(FCrumbsHost) then
    Exit;
  AContentX := AContentX - FCrumbsHost.Position.X;
  for I := 0 to FCrumbsHost.ControlsCount - 1 do
  begin
    C := FCrumbsHost.Controls[I];
    if (AContentX < C.Position.X) or (AContentX >= C.Position.X + C.Width) then
      Continue;
    Idx := C.Tag;
    if Idx = CrumbEllipsisTag then
      Exit(CrumbEllipsisTag);
    if (Idx >= 0) and (Idx < FCrumbPaths.Count) then
      Exit(Idx);
  end;
end;

procedure TFilePanel.CrumbsMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Idx: Integer;
  Target: string;
  ContentX: Single;
begin
  if IsPreviewActive then
    HidePreview;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if Button <> TMouseButton.mbLeft then
    Exit;

  ContentX := X;
  if Assigned(FCrumbsBox) then
    ContentX := X + FCrumbsBox.ViewportPosition.X;
  Idx := HitCrumbIndex(ContentX);
  { «…» відкривається наведенням. Клік по ній не переходить і не редагує рядок. }
  if Idx = CrumbEllipsisTag then
    Exit;
  if (Idx >= 0) and (Idx < FCrumbPaths.Count) then
  begin
    Target := FCrumbPaths[Idx];
    if (Target <> '') and IsBrowsablePath(Target) then
      Navigate(Target);
    Exit;
  end;
  BeginPathEdit;
end;

procedure TFilePanel.CrumbsMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
var
  ContentX: Single;
  Idx: Integer;
begin
  ContentX := X;
  if Assigned(FCrumbsBox) then
    ContentX := X + FCrumbsBox.ViewportPosition.X;
  Idx := HitCrumbIndex(ContentX);
  if Idx = CrumbEllipsisTag then
  begin
    SetCrumbHover(CrumbEllipsisTag);
    ShowCrumbSkipMenu;
  end
  else
  begin
    if Idx >= 0 then
      SetCrumbHover(Idx)
    else
      SetCrumbHover(-1);
    if Idx >= 0 then
      CloseCrumbSkipMenu;
  end;
end;

procedure TFilePanel.CrumbsMouseLeave(Sender: TObject);
begin
  SetCrumbHover(-1);
end;

procedure TFilePanel.SetCrumbHover(AIndex: Integer);
var
  I: Integer;
  C: TControl;
  Chip: TRectangle;
  Hot: Boolean;
begin
  if AIndex = FCrumbHoverIdx then
    Exit;
  Hot := (AIndex >= 0) or (AIndex = CrumbEllipsisTag);
  if Assigned(FCrumbsHost) then
    for I := 0 to FCrumbsHost.ControlsCount - 1 do
    begin
      C := FCrumbsHost.Controls[I];
      if not (C is TRectangle) then
        Continue;
      Chip := TRectangle(C);
      if Chip.Tag = FCrumbHoverIdx then
        Chip.Fill.Color := TAlphaColors.Null;
      if Hot and (Chip.Tag = AIndex) then
        Chip.Fill.Color := FColors.ItemHover;
    end;
  FCrumbHoverIdx := AIndex;
  if Assigned(FCrumbsBox) then
  begin
    if Hot then
      FCrumbsBox.Cursor := crHandPoint
    else
      FCrumbsBox.Cursor := crDefault;
  end;
end;

procedure TFilePanel.CloseCrumbSkipMenu;
begin
  FCrumbMenuAway := 0;
  if Assigned(FCrumbMenuTimer) then
    FCrumbMenuTimer.Enabled := False;
  if Assigned(FCrumbMenu) and FCrumbMenu.IsOpen then
    FCrumbMenu.IsOpen := False;
end;

function TFilePanel.CrumbPointerHot(ACtrl: TControl): Boolean;
var
  P: TPointF;
begin
  Result := False;
  if (ACtrl = nil) or (not ACtrl.Visible) then
    Exit;
  P := ACtrl.ScreenToLocal(Screen.MousePos);
  Result := ACtrl.LocalRect.Contains(P);
end;

function TFilePanel.CrumbMenuPointerHot: Boolean;
begin
  Result := (FCrumbMenu is TCrumbSkipPopup) and
    TCrumbSkipPopup(FCrumbMenu).ContainsScreen(Screen.MousePos);
end;

procedure TFilePanel.CrumbMenuTick(Sender: TObject);
begin
  if FDestroying or (FCrumbMenu = nil) or (not FCrumbMenu.IsOpen) then
  begin
    if Assigned(FCrumbMenuTimer) then
      FCrumbMenuTimer.Enabled := False;
    Exit;
  end;
  if CrumbPointerHot(FCrumbEllipsis) or CrumbMenuPointerHot then
    FCrumbMenuAway := 0
  else
  begin
    Inc(FCrumbMenuAway);
    if FCrumbMenuAway >= 3 then
      CloseCrumbSkipMenu;
  end;
end;

procedure TFilePanel.ShowCrumbSkipMenu;
var
  Menu: TCrumbSkipPopup;
  I: Integer;
  P: TPointF;
begin
  if FDestroying or (FCrumbEllipsis = nil) then
    Exit;
  if (FCrumbHideFrom < 0) or (FCrumbHideTo < FCrumbHideFrom) then
    Exit;
  if (FCrumbHideTo >= FCrumbPaths.Count) or (FCrumbHideTo >= FCrumbNames.Count) then
    Exit;
  if (FCrumbMenu <> nil) and FCrumbMenu.IsOpen then
    Exit;
  if FCrumbMenu = nil then
  begin
    Menu := TCrumbSkipPopup.Create(Self);
    Menu.Panel := Self;
    Menu.Parent := Self;
    FCrumbMenu := Menu;
  end
  else
    Menu := TCrumbSkipPopup(FCrumbMenu);
  if FCrumbMenuTimer = nil then
  begin
    FCrumbMenuTimer := TTimer.Create(Self);
    FCrumbMenuTimer.Interval := 60;
    FCrumbMenuTimer.Enabled := False;
    FCrumbMenuTimer.OnTimer := CrumbMenuTick;
  end;
  Menu.ApplyTheme(FColors);
  Menu.ClearItems;
  for I := FCrumbHideFrom to FCrumbHideTo do
    Menu.AddFolder(FCrumbNames[I], FCrumbPaths[I]);
  Menu.ApplyTheme(FColors);
  P := FCrumbEllipsis.LocalToScreen(TPointF.Create(0, FCrumbEllipsis.Height));
  FCrumbMenuAway := 0;
  Menu.PopupAt(P);
  FCrumbMenuTimer.Enabled := True;
end;

procedure TFilePanel.CrumbsBoxResize(Sender: TObject);
begin
  if FCrumbBusy or FDestroying then
    Exit;
  CloseCrumbSkipMenu;
  if Assigned(FPathEdit) and FPathEdit.Visible then
    Exit;
  RebuildBreadcrumbs;
end;

procedure TFilePanel.BeginPathEdit;
begin
  if not Assigned(FPathEdit) or not Assigned(FCrumbsBox) then
    Exit;
  CloseCrumbSkipMenu;
  FCrumbsBox.Visible := False;
  { Копія з рядка лишає повний шлях, не стиснений вигляд крихт. }
  FPathEdit.Text := GetCurrentPathImpl;
  FPathEdit.Visible := True;
  FPathEdit.SetFocus;
  FPathEdit.SelectAll;
end;

procedure TFilePanel.EndPathEdit(AApply: Boolean);
var
  Target, SelectPath: string;
begin
  if FEndingPathEdit or not Assigned(FPathEdit) or not FPathEdit.Visible then
    Exit;
  FEndingPathEdit := True;
  try
  Target := NormalizePastedPath(FPathEdit.Text);
  FPathEdit.Visible := False;
  if Assigned(FCrumbsBox) then
    FCrumbsBox.Visible := True;
  if AApply and (Target <> '') then
  begin
    SelectPath := '';
    if not UiSkipNetworkTouch(Target) and TFile.Exists(Target) then
    begin
      SelectPath := Target;
      Target := ExtractFilePath(Target);
    end
    else if UiSkipNetworkTouch(Target) and (ExtractFileExt(Target) <> '') and
            not IsDriveRoot(Target) then
    begin
      { Файл на шаре не проверяем Exists: это и есть зависание. }
      SelectPath := Target;
      Target := ExtractFilePath(Target);
      if Target = '' then
        Target := SelectPath;
    end;
    if IsBrowsablePath(Target) then
      Navigate(Target, SelectPath);
  end;
  RebuildBreadcrumbs;
  finally
    FEndingPathEdit := False;
  end;
end;

procedure TFilePanel.PathEditKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  if Key = vkReturn then
  begin
    EndPathEdit(True);
    Key := 0;
  end
  else if Key = vkEscape then
  begin
    EndPathEdit(False);
    Key := 0;
  end;
end;

procedure TFilePanel.PathEditSubmit(Sender: TObject);
begin
  EndPathEdit(True);
end;

procedure TFilePanel.PathEditExit(Sender: TObject);
begin
  EndPathEdit(False);
end;

function TFilePanel.NormalizePastedPath(const AText: string): string;
begin
  Result := Trim(AText);
  if (Length(Result) >= 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then
    Result := Copy(Result, 2, Length(Result) - 2);
  Result := StringReplace(Result, '/', '\', [rfReplaceAll]);
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function TFilePanel.IsPathEditing: Boolean;
begin
  Result := Assigned(FPathEdit) and FPathEdit.Visible and FPathEdit.IsFocused;
end;

procedure TFilePanel.CancelPathEdit;
begin
  EndPathEdit(False);
  EndInlineRename(False);
end;

procedure TFilePanel.EmptyAreaMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  CancelPathEdit;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if CanFocus then
    SetFocus;
end;

procedure TFilePanel.CopySelectionToClipboard(ACut: Boolean);
var
  Paths: TArray<string>;
  I: Integer;
  Arc, Inner, LocalDir: string;
begin
  if IsRecycleBinPath(GetCurrentPathImpl) then
  begin
    ShowNotice(L('bin.nocopy'));
    Exit;
  end;
  Paths := CollectDragPaths;
  if Length(Paths) = 0 then
    Exit;
  {$IFDEF MSWINDOWS}
  for I := 0 to High(Paths) do
    if SplitArchivePath(Paths[I], Arc, Inner) and (Inner <> '') then
    begin
      LocalDir := System.IOUtils.TPath.Combine(System.IOUtils.TPath.GetTempPath, 'TCClone');
      ForceDirectories(LocalDir);
      CopyPathSync(Paths[I], LocalDir);
      Paths[I] := System.IOUtils.TPath.Combine(LocalDir,
        ExtractFileName(ExcludeTrailingPathDelimiter(Paths[I])));
    end;
  CopyFilesToClipboard(Paths, ACut);
  {$ENDIF}
end;

procedure TShotSaveJob.Execute;
var
  FS: TFileStream;
begin
  Ok := False;
  try
    FS := TFileStream.Create(Dest, fmCreate);
    try
      if Length(Bytes) > 0 then
        FS.WriteBuffer(Bytes[0], Length(Bytes));
    finally
      FS.Free;
    end;
    Ok := True;
  except
    Ok := False;
    if (Dest <> '') and TFile.Exists(Dest) then
      try
        if TFile.GetSize(Dest) = 0 then
          TFile.Delete(Dest);
      except
      end;
  end;
  TThread.Queue(nil, Apply);
end;

procedure TShotSaveJob.Apply;
var
  P: TFilePanel;
  Folder: string;
begin
  P := Panel;
  try
    if (P <> nil) and (P.FShotJob = Self) then
      P.FShotJob := nil;
    if (P <> nil) and (not P.FDestroying) and SameText(P.FPendingShot, Dest) then
      P.FPendingShot := '';
    if (P = nil) or P.FDestroying then
      Exit;
    if not Ok then
    begin
      P.ShowNotice(L('panel.shot.fail'));
      Exit;
    end;
    Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(Dest));
    if SameText(ExcludeTrailingPathDelimiter(P.GetCurrentPathImpl), Folder) then
      P.Refresh(Dest);
  finally
    Free;
  end;
end;

function NextShotFile(const ADir, APending: string): string;
var
  Stamp, Base, Name, Full: string;
  N: Integer;
begin
  Stamp := FormatDateTime('yyyy-mm-dd hh-nn-ss', Now);
  Base := 'ScreenShot ' + Stamp;
  N := 1;
  repeat
    if N = 1 then
      Name := Base + '.png'
    else
      Name := Format('%s (%d).png', [Base, N]);
    Full := System.IOUtils.TPath.Combine(ADir, Name);
    Inc(N);
  until (not TFile.Exists(Full)) and (not SameText(Full, APending));
  Result := Full;
end;

procedure TFilePanel.HandlePaste;
var
  Files: TArray<string>;
  Cut: Boolean;
  TextPath, Target, SelectPath, Dir, Dest: string;
  Svc: IFMXClipboardService;
  Clip: TValue;
  Png: TBytes;
  Arc, Inner: string;
  Job: TShotSaveJob;
  FS: TFileStream;

  function FolderOk: Boolean;
  begin
    Result := False;
    Dir := GetCurrentPathImpl;
    if IsSearchView or IsOffline or IsThisPCPath(Dir) or IsVirtualShellPath(Dir) or
       IsPortableDevicePath(Dir) or IsDeviceNamespacePath(Dir) or
       SplitArchivePath(Dir, Arc, Inner) or
       ((not UiSkipNetworkTouch(Dir)) and (not TDirectory.Exists(Dir))) then
    begin
      ShowNotice(L('panel.paste.nowhere'));
      Exit;
    end;
    Result := True;
  end;

begin
  {$IFDEF MSWINDOWS}
  if TryGetClipboardFiles(Files, Cut) and (Length(Files) > 0) then
  begin
    ApplyDrop(GetCurrentPathImpl, Files, Cut, nil);
    Exit;
  end;
  if TryClipboardImagePng(Png) then
  begin
    if not FolderOk then
      Exit;
    Dest := NextShotFile(Dir, FPendingShot);
    FPendingShot := Dest;
    if IsRemotePath(Dir) then
    begin
      if FShotJob <> nil then
        TShotSaveJob(FShotJob).Panel := nil;
      Job := TShotSaveJob.Create;
      Job.Panel := Self;
      Job.Dest := Dest;
      Job.Bytes := Png;
      FShotJob := Job;
      TThread.CreateAnonymousThread(
        procedure
        begin
          Job.Execute;
        end).Start;
      Exit;
    end;
    try
      FS := TFileStream.Create(Dest, fmCreate);
      try
        FS.WriteBuffer(Png[0], Length(Png));
      finally
        FS.Free;
      end;
      FPendingShot := '';
      Refresh(Dest);
    except
      FPendingShot := '';
      if TFile.Exists(Dest) then
        try
          if TFile.GetSize(Dest) = 0 then
            TFile.Delete(Dest);
        except
        end;
      ShowNotice(L('panel.shot.fail'));
    end;
    Exit;
  end;
  {$ENDIF}

  TextPath := '';
  if TPlatformServices.Current.SupportsPlatformService(IFMXClipboardService, Svc) then
  begin
    Clip := Svc.GetClipboard;
    if not Clip.IsEmpty then
      TextPath := NormalizePastedPath(Clip.ToString);
  end;
  if TextPath = '' then
    Exit;

  if IsBrowsablePath(TextPath) then
    Navigate(TextPath)
  else if TFile.Exists(TextPath) then
  begin
    SelectPath := TextPath;
    Target := ExtractFilePath(TextPath);
    Navigate(Target, SelectPath);
  end
  else
  begin
    BeginPathEdit;
    if Assigned(FPathEdit) then
      FPathEdit.Text := TextPath;
  end;
end;

function TFilePanel.CurrentScrollBox: TVertScrollBox;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].ScrollBox
  else
    Result := nil;
end;

function TFilePanel.CurrentPaintBox: TPaintBox;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    Result := FTabs[FActiveTabIndex].PaintBox
  else
    Result := nil;
end;

function TFilePanel.TileSize: Integer;
begin
  Result := Round(BASE_TILE_SIZE * ZoomPercent / 100);
  if Result < MIN_TILE_SIZE then
    Result := MIN_TILE_SIZE;
  if Result > MAX_TILE_SIZE then
    Result := MAX_TILE_SIZE;
end;

function TFilePanel.RowHeight: Integer;
var
  SB: TVertScrollBox;
  W: Single;
begin
  Result := Round(BASE_ROW_HEIGHT * ZoomPercent / 100);
  if ViewMode <> vmDetails then
    Exit;
  SB := CurrentScrollBox;
  if Assigned(SB) then
    W := SB.Width
  else
    W := Width;
  RecalcColLayout(W);
  if FColTwoLine then
    Result := Round(Result * 1.9);
end;

procedure TFilePanel.GetTileLayout(AWidth: Single; out ACols, ATS: Integer;
  out ATileH, ASlotW, APadX: Single);
var
  Avail, MinSlot: Single;
begin
  ATS := TileSize;
  ATileH := ATS + TILE_TEXT_ZONE + TILE_GAP;
  MinSlot := ATS + TILE_GAP;
  Avail := AWidth;
  if Avail < MinSlot then
    Avail := MinSlot;
  ACols := Max(1, Trunc(Avail / MinSlot));
  ASlotW := Avail / ACols;
  APadX := (ASlotW - ATS) * 0.5;
end;

procedure TFilePanel.KeepFocusVisible;
begin
  if FLockScroll or (FSuppressKeepFocus > 0) or FDestroying or
     not Assigned(FSelectionManager) then
    Exit;
  if FSelectionManager.CurrentIndex >= 0 then
    EnsureIndexVisible(FSelectionManager.CurrentIndex);
end;

procedure TFilePanel.LockScrollPosition;
var
  SB: TVertScrollBox;
begin
  SB := CurrentScrollBox;
  if SB = nil then
    Exit;
  FLockScrollY := SB.ViewportPosition.Y;
  FLockScroll := True;
  Inc(FLockGen);
end;

procedure TFilePanel.RestoreScrollPosition;
var
  SB: TVertScrollBox;
  MaxV, Y: Single;
begin
  if not FLockScroll then
    Exit;
  SB := CurrentScrollBox;
  if SB = nil then
    Exit;
  MaxV := Max(0, SB.ContentBounds.Height - SB.Height);
  Y := EnsureRange(FLockScrollY, 0, MaxV);
  if Abs(SB.ViewportPosition.Y - Y) <= 0.5 then
    Exit;
  FRestoringScroll := True;
  try
    SB.ViewportPosition := TPointF.Create(SB.ViewportPosition.X, Y);
  finally
    FRestoringScroll := False;
  end;
end;

procedure TFilePanel.DoAddTab(const APath: string; Activate: Boolean);
var
  ContainerLayout: TLayout;
  SB: TVertScrollBox;
  PB: TPaintBox;
  BgRect: TRectangle;
  Tab: TFileTab;
  Target: string;
  CustomScrollbar: TCustomFileScrollbar;
  TabName: string;
  NewIdx: Integer;
begin
  Target := APath;
  if Trim(Target) = '' then
    Target := DefaultStartupDrive;
  if (Target = '') or (Target = '\') then
    Target := 'C:\';

  TabName := DisplayNameForPath(Target);
  if IsRecycleBinPath(Target) then
    TabName := L('bin.title');

  ContainerLayout := TLayout.Create(Self);
  if Assigned(FCard) then
    ContainerLayout.Parent := FCard
  else
    ContainerLayout.Parent := Self;
  ContainerLayout.Align := TAlignLayout.Client;
  ContainerLayout.Visible := False;

  SB := TVertScrollBox.Create(Self);
  SB.Parent := ContainerLayout;
  SB.Align := TAlignLayout.Client;
  SB.ShowScrollBars := False;
  SB.AniCalculations.AutoShowing := False;
  { Иначе после колеса/ползунка анимация через пару секунд возвращает
    вид к последней программной позиции — к файлу под курсором. }
  SB.AniCalculations.Animation := False;
  SB.AniCalculations.BoundsAnimation := False;
  SB.OnMouseWheel := PanelMouseWheel;
  SB.OnResize := ScrollBoxResize;
  SB.OnApplyStyleLookup := ScrollBoxApplyStyle;
  SB.OnViewportPositionChange := ScrollBoxViewportPositionChange;
  ScrollBoxApplyStyle(SB);
  SB.OnMouseDown := EmptyAreaMouseDown;
  ContainerLayout.OnMouseDown := EmptyAreaMouseDown;

  BgRect := TRectangle.Create(Self);
  BgRect.Parent := SB.Content;
  BgRect.Align := TAlignLayout.Client;
  BgRect.Fill.Kind := TBrushKind.Solid;
  { Список рисует фон сам. Вторая плашка той же альфы складывается и густеет. }
  if TAlphaColorRec(FColors.PanelBackground).A < 255 then
    BgRect.Fill.Color := TAlphaColors.Null
  else
    BgRect.Fill.Color := FColors.PanelBackground;
  BgRect.Stroke.Kind := TBrushKind.None;
  BgRect.HitTest := True;
  BgRect.OnMouseDown := EmptyAreaMouseDown;
  BindDragEvents(BgRect);

  PB := TPaintBox.Create(Self);
  PB.Parent := SB.Content;
  PB.Align := TAlignLayout.Top;
  PB.OnPaint := PaintBoxPaint;
  PB.OnMouseDown := PaintBoxMouseDown;
  PB.OnMouseMove := PaintBoxMouseMove;
  PB.OnMouseUp := PaintBoxMouseUp;
  PB.OnDblClick := PaintBoxDblClick;
  PB.OnMouseLeave := PaintBoxMouseLeave;
  PB.OnMouseWheel := PanelMouseWheel;
  BindDragEvents(PB);
  BindDragEvents(SB);
  BindDragEvents(ContainerLayout);

  CustomScrollbar := TCustomFileScrollbar.Create(ContainerLayout, SB);

  Tab.Path := Target;
  Tab.ContainerLayout := ContainerLayout;
  Tab.ScrollBox := SB;
  Tab.BgRect := BgRect;
  Tab.PaintBox := PB;
  Tab.LastVisitedPath := '';
  Tab.History := [NormDirHistoryPath(Target)];
  Tab.HistoryIndex := 0;
  Tab.Scrollbar := CustomScrollbar;

  Tab.Entries := uFileModel.TFileEntryList.Create;
  Tab.SelectedIndices := TList<Integer>.Create;
  Tab.AnchorIndex := 0;
  Tab.ViewMode := vmDetails;
  Tab.ZoomDetails := 100;
  Tab.ZoomTiles := 100;
  Tab.SortField := sfName;
  Tab.SortAsc := True;
  Tab.CursorIndex := 0;
  Tab.CursorPath := '';
  Tab.Loaded := False;
  Tab.Stale := False;
  Tab.BranchView := False;
  Tab.SearchView := False;
  Tab.Watcher := nil;
  Tab.Loading := False;
  Tab.LoadQueued := False;
  Tab.LoadGen := 0;
  Tab.LoadTick := 0;
  Tab.LoadError := '';
  Tab.LoadThread := nil;
  Tab.LoadPath := '';
  Tab.RefreshPending := False;
  Tab.PendingSelect := '';
  Tab.PendingKeepSel := False;
  Tab.QueuedKeep := False;
  Tab.Offline := False;
  Tab.Partial := False;
  Tab.AutoRetryUsed := False;
  Tab.LoadSeen := 0;
  Tab.LoadSeenWatch := 0;
  Tab.WaitShared := False;
  Tab.KeepLive := False;
  Tab.StartupPrimed := False;
  Tab.StartupAccounted := False;

  FTabs.Add(Tab);

  NewIdx := FTabsBar.AddTab(TabName, ContainerLayout, Target, Activate);

  if Activate then
  begin
    FActiveTabIndex := NewIdx;
    FTabsBar.ActiveIndex := NewIdx;
  end;

  CustomScrollbar.UpdateThumb;
end;

procedure TFilePanel.AddTab(const APath: string; const ASelectPath: string);
var
  P: string;
begin
  P := APath;
  if P = '' then
  begin
    if FTabs.Count > 0 then
      P := FTabs[FActiveTabIndex].Path
    else
      P := GetCurrentPathImpl;
  end;

  if (P = '') or not IsListablePath(P) then
    P := 'C:\';

  DoAddTab(P, True);
  Navigate(P, ASelectPath);
end;

procedure TFilePanel.CloseCurrentTab;
begin
  if FTabs.Count <= 1 then Exit;
  FTabsBar.RemoveTab(FActiveTabIndex);
end;

procedure TFilePanel.CycleTab(AForward: Boolean);
var
  N, Idx: Integer;
begin
  if not FActive or (FTabsBar = nil) then
    Exit;
  N := FTabsBar.TabCount;
  if N <= 1 then
    Exit;
  Idx := FTabsBar.ActiveIndex;
  if (Idx < 0) or (Idx >= N) then
    Idx := 0;
  if AForward then
  begin
    Inc(Idx);
    if Idx >= N then
      Idx := 0;
  end
  else
  begin
    Dec(Idx);
    if Idx < 0 then
      Idx := N - 1;
  end;
  if Idx = FTabsBar.ActiveIndex then
    Exit;
  FTabsBar.SelectTab(Idx);
end;

procedure TFilePanel.HandleTabChange(Sender: TObject; AIndex: Integer);
var
  Prev: Integer;
  NeedLoad: Boolean;
  Tab: TFileTab;
begin
  if IsPreviewActive then
    HidePreview;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then Exit;

  Prev := FActiveTabIndex;
  if (Prev >= 0) and (Prev < FTabs.Count) and (Prev <> AIndex) then
  begin
    StopWheelGlide;
    SuspendNameFilter;
    SaveTabCursor(Prev);
  end;

  FActiveTabIndex := AIndex;
  SyncPreviewList;

  RestoreTabCursor(AIndex);

  UpdatePathLabel;
  SyncDriveBar;

  Tab := FTabs[AIndex];
  if (Prev >= 0) and (Prev < FTabs.Count) and (Prev <> AIndex) and Assigned(FNet) then
  begin
    if IsVibeNetworkPath(FTabs[Prev].Path) and not IsVibeNetworkPath(Tab.Path) then
      FNet.CancelJobs
    else if IsVibeNetworkRoot(Tab.Path) and not IsVibeNetworkRoot(FTabs[Prev].Path) then
      FNet.CancelJobs;
  end;
  if FDeferDirLoad then
  begin
    Tab.Stale := True;
    Tab.Loaded := False;
    FTabs[AIndex] := Tab;
    UpdateHistoryButtons;
    NotifyCursorChange;
    Exit;
  end;
  NeedLoad := (not Tab.Loaded) or Tab.Stale or not Assigned(Tab.Entries);
  if IsRemotePath(Tab.Path) and (Tab.Offline or Tab.Partial) and Tab.Loaded then
    NeedLoad := False;
  if NeedLoad then
  begin
    Tab.Stale := False;
    FTabs[AIndex] := Tab;
    Refresh('', True);
  end
  else
  begin
    if IsVibeNetworkPath(Tab.Path) then
    begin
      EnsureNetSession;
      ShowNetBar(IsVibeNetworkRoot(Tab.Path));
      if IsVibeNetworkRoot(Tab.Path) or SameText(FNet.BrowsePath, Tab.Path) then
        PublishNetworkList
      else
        FNet.Browse(Tab.Path);
    end
    else if FNameFilter <> '' then
      CommitNameFilter(False)
    else
    begin
      RebuildContent;
      UpdateStatusText;
      KeepFocusVisible;
    end;
    QueueFolderSizes(Tab.Entries);
  end;
  if FWatchEnabled and (not Tab.Loading) and Tab.Loaded then
    WatchTab(AIndex);
  SyncFolderSizeRoot;
  UpdateLoadChrome;
  UpdateHistoryButtons;
  NotifyCursorChange;
  FThumbKey := '';
  if not NeedLoad then
    OrderVisibleThumbs
  else if Assigned(GlobalThumbCache) and GlobalThumbCache.WorkersEnabled and
          not GlobalThumbCache.ShuttingDown then
  begin
    FThumbKey := cThumbKeyIdle;
    GlobalThumbCache.Focus(Self, nil, nil, 0);
  end;
end;

procedure TFilePanel.HandleTabClose(Sender: TObject; AIndex: Integer; var ACanClose: Boolean);
var
  Tab: TFileTab;
begin
  if FTabs.Count <= 1 then
  begin
    ACanClose := False;
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    ACanClose := False;
    Exit;
  end;

  Tab := FTabs[AIndex];
  AbandonTabLoad(AIndex);
  Tab := FTabs[AIndex];
  if Assigned(Tab.Watcher) then
  begin
    Tab.Watcher.OnChange := nil;
    Tab.Watcher.OnLost := nil;
    FreeAndNil(Tab.Watcher);
  end;
  if Assigned(Tab.Scrollbar) then FreeAndNil(Tab.Scrollbar);
  if Assigned(Tab.ContainerLayout) then FreeAndNil(Tab.ContainerLayout);
  if Assigned(Tab.Entries) then FreeAndNil(Tab.Entries);
  if Assigned(Tab.SelectedIndices) then FreeAndNil(Tab.SelectedIndices);

  FTabs.Delete(AIndex);

  if AIndex = FActiveTabIndex then
    FActiveTabIndex := -1
  else if AIndex < FActiveTabIndex then
    Dec(FActiveTabIndex);

  ACanClose := True;
end;

procedure TFilePanel.HandleTabAdd;
begin
  AddTab(GetCurrentPathImpl);
end;

procedure TFilePanel.HandleTabReorder(Sender: TObject; AFromIndex, AToIndex: Integer);
var
  Tab: TFileTab;
begin
  if (AFromIndex < 0) or (AFromIndex >= FTabs.Count) then
    Exit;
  if (AToIndex < 0) or (AToIndex >= FTabs.Count) then
    Exit;
  if AFromIndex = AToIndex then
    Exit;

  Tab := FTabs[AFromIndex];
  FTabs.Delete(AFromIndex);
  FTabs.Insert(AToIndex, Tab);
  if Assigned(FTabsBar) then
    FActiveTabIndex := FTabsBar.ActiveIndex
  else
    FActiveTabIndex := AToIndex;

  SyncPreviewList;
end;

procedure TFilePanel.HandleTabDragQuery(Sender: TObject; AIndex: Integer; var APath: string);
begin
  if (AIndex >= 0) and (AIndex < FTabs.Count) then
    APath := FTabs[AIndex].Path;
end;

function TFilePanel.PointOverTabBar(const AAbsPt: TPointF): Boolean;
begin
  Result := Assigned(FTabsBar) and Assigned(FTabsBar.Container) and
    FTabsBar.Container.AbsoluteRect.Contains(AAbsPt);
end;

procedure TFilePanel.AcceptForeignTab(const APath: string; AInsertBefore: Integer);
var
  NewIdx: Integer;
begin
  AddTab(APath);
  NewIdx := FTabs.Count - 1;
  if (AInsertBefore >= 0) and (AInsertBefore < NewIdx) then
    FTabsBar.MoveTab(NewIdx, AInsertBefore);
  if Assigned(FOnActivate) then
    FOnActivate(Self);
end;

function TFilePanel.FindTarget(P: TPointF; const Data: TDragObject): IControl;
var
  LP: TPointF;
begin
  if IsTabDragActive and Visible then
  begin
    LP := P;
    if Scene <> nil then
      LP := Scene.ScreenToLocal(LP);
    if PointInObject(LP.X, LP.Y) then
      Exit(Self);
    Result := nil;
    Exit;
  end;
  Result := inherited FindTarget(P, Data);
end;

procedure TFilePanel.HandleTabDragOver(Sender: TObject; const Point: TPointF;
  var Operation: TDragOperation);
var
  AbsPt: TPointF;
  OverBar: Boolean;
begin
  Operation := TDragOperation.None;
  if not Assigned(FTabsBar) then
    Exit;

  if Sender is TControl then
    AbsPt := TControl(Sender).LocalToAbsolute(Point)
  else
    AbsPt := Point;

  OverBar := PointOverTabBar(AbsPt);
  if TabDragSourceIs(FTabsBar) then
  begin
    if OverBar then
    begin
      Operation := TDragOperation.Move;
      FTabsBar.ShowDropHint(FTabsBar.HitInsertIndex(AbsPt));
    end
    else
      FTabsBar.HideDropHint;
  end
  else
  begin
    Operation := TDragOperation.Move;
    if OverBar then
      FTabsBar.ShowDropHint(FTabsBar.HitInsertIndex(AbsPt))
    else
      FTabsBar.ShowDropHint(FTabsBar.TabCount);
  end;
end;

procedure TFilePanel.HandleTabDragDrop(Sender: TObject; const Point: TPointF);
var
  AbsPt: TPointF;
  Ins: Integer;
  OverBar, SameBar: Boolean;
  Path: string;
  SrcIdx: Integer;
  DestBar: TCustomTabsBar;
begin
  if not Assigned(FTabsBar) then
  begin
    ClearTabDrag;
    Exit;
  end;

  if Sender is TControl then
    AbsPt := TControl(Sender).LocalToAbsolute(Point)
  else
    AbsPt := Point;
  OverBar := PointOverTabBar(AbsPt);
  SameBar := TabDragSourceIs(FTabsBar);
  Path := TabDragPath;
  SrcIdx := TabDragSourceIndex;
  DestBar := FTabsBar;
  if OverBar then
    Ins := FTabsBar.HitInsertIndex(AbsPt)
  else
    Ins := -1;

  FTabsBar.HideDropHint;
  ClearTabDrag;

  { RebuildTabs освобождает TTabChrome, который ещё в стеке DoDragDrop — откладываем. }
  TThread.ForceQueue(nil,
    procedure
    begin
      if SameBar then
      begin
        if OverBar and Assigned(DestBar) then
          DestBar.MoveTab(SrcIdx, Ins);
      end
      else if Path <> '' then
        AcceptForeignTab(Path, Ins);
    end);
end;

function ShownArchiveError(const ARaw: string): string;
var
  Low: string;
begin
  Low := LowerCase(ARaw);
  { Слова архиватора, не подписи: password, парол, encrypted, шифр. }
  if (Pos('password', Low) > 0) or (Pos(#$043F#$0430#$0440#$043E#$043B, Low) > 0) or
     (Pos('encrypted', Low) > 0) or (Pos(#$0448#$0438#$0444#$0440, Low) > 0) then
    Exit(ARaw);
  if (ARaw = '') or (ARaw = L('arch.notarchive')) or
     (Pos('invalid zip', Low) > 0) or
     (Pos('error reading zip', Low) > 0) or
     (Pos('local header', Low) > 0) or
     (Pos('central header', Low) > 0) or
     (Pos('not an archive', Low) > 0) or
     (Pos('not archive', Low) > 0) or
     (Pos('cannot open the file as archive', Low) > 0) or
     (Pos('can not open the file as archive', Low) > 0) then
    Exit(L('arch.notarchive'));
  Result := ARaw;
end;

function ShouldProbeArchive(const ACurrent, ATarget: string): Boolean;
var
  Arc, Inner, Cur: string;
begin
  Result := False;
  if not SplitArchivePath(ATarget, Arc, Inner) or (Inner <> '') then
    Exit;
  Arc := ExcludeTrailingPathDelimiter(Arc);
  if not SameText(Arc, ExcludeTrailingPathDelimiter(ATarget)) then
    Exit;
  if SameDirHistoryPath(ACurrent, ATarget) then
    Exit;
  Cur := ExcludeTrailingPathDelimiter(ACurrent);
  if SameText(Cur, Arc) or StartsText(IncludeTrailingPathDelimiter(Arc), Cur) then
    Exit;
  Result := True;
end;

function HistorySlot(const AHistory: TArray<string>; APrefer: Integer;
  const APath: string): Integer;
var
  I, Best, Dist: Integer;
begin
  Result := -1;
  Best := MaxInt;
  for I := 0 to High(AHistory) do
    if SameDirHistoryPath(AHistory[I], APath) then
    begin
      Dist := Abs(I - APrefer);
      if Dist < Best then
      begin
        Best := Dist;
        Result := I;
      end;
    end;
end;

function ListInsideArchive(AList: uFileModel.TFileEntryList;
  const AArchive: string): Boolean;
var
  I: Integer;
  Prefix: string;
begin
  Result := False;
  if not Assigned(AList) or (AArchive = '') then
    Exit;
  Prefix := IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(AArchive));
  for I := 0 to AList.Count - 1 do
    if StartsText(Prefix, AList[I].FullPath) then
      Exit(True);
end;

function UnopenedArchiveRoot(const ATab: TFileTab; const APath: string): Boolean;
var
  Arc, Inner: string;
begin
  Result := False;
  if ATab.Loaded or not SameDirHistoryPath(ATab.Path, APath) then
    Exit;
  if not SplitArchivePath(APath, Arc, Inner) or (Inner <> '') then
    Exit;
  if not SameText(ExcludeTrailingPathDelimiter(Arc),
                  ExcludeTrailingPathDelimiter(APath)) then
    Exit;
  if ListInsideArchive(ATab.Entries, Arc) then
    Exit;
  Result := True;
end;

procedure TFilePanel.ProbeArchiveEnter(const APath, ASelectPath: string);
var
  Gen, TabIdx, HistRestore, Prefer: Integer;
  FromPath: string;
  Silent: Boolean;
  Tab: TFileTab;
begin
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  TabIdx := FActiveTabIndex;
  Tab := FTabs[TabIdx];
  FromPath := Tab.Path;
  Silent := FHistorySilent;
  Prefer := Tab.HistoryIndex;
  if Silent then
    HistRestore := HistorySlot(Tab.History, Prefer, FromPath)
  else
    HistRestore := -1;
  Inc(FArcProbeGen);
  Gen := FArcProbeGen;
  TThread.CreateAnonymousThread(
    procedure
    var
      List: uFileModel.TFileEntryList;
      Err: string;
      Ok: Boolean;
    begin
      List := uFileModel.TFileEntryList.Create;
      Ok := False;
      Err := '';
      try
        Ok := TryReadArchiveRoot(APath, List, Err);
      except
        on E: Exception do
        begin
          Ok := False;
          if Err = '' then
            Err := E.Message;
        end;
      end;
      TThread.Queue(nil,
        procedure
        begin
          if FDestroying then
          begin
            List.Free;
            Exit;
          end;
          if Ok then
            FinishArchiveEnter(Gen, TabIdx, FromPath, APath, ASelectPath, List,
              Silent)
          else
          begin
            List.Free;
            FailArchiveEnter(Gen, TabIdx, FromPath, ShownArchiveError(Err),
              Silent, HistRestore);
          end;
        end);
    end).Start;
end;

procedure TFilePanel.FinishArchiveEnter(AGen, ATab: Integer;
  const AFrom, APath, ASelect: string; AList: uFileModel.TFileEntryList;
  ASilent: Boolean);
var
  Tab: TFileTab;
begin
  if FDestroying or (AList = nil) or (AGen <> FArcProbeGen) or
     (ATab < 0) or (ATab >= FTabs.Count) or (FActiveTabIndex <> ATab) or
     not SameDirHistoryPath(FTabs[ATab].Path, AFrom) then
  begin
    AList.Free;
    Exit;
  end;
  EndInlineRename(False);
  if IsPreviewActive then
    HidePreview;
  if not SameDirHistoryPath(FTabs[ATab].Path, AFrom) then
  begin
    AList.Free;
    Exit;
  end;

  { Корень архива не проходит обычный Navigate: снимок ещё со старым списком. }
  NoteFolderAnim(AFrom, APath);

  Tab := FTabs[ATab];
  Tab.Path := APath;
  Tab.Loaded := False;
  Tab.Stale := False;
  Tab.BranchView := False;
  Tab.SearchView := False;
  Tab.LoadError := '';
  Tab.Offline := False;
  Tab.Partial := False;
  Tab.AutoRetryUsed := False;
  Tab.CursorIndex := 0;
  if ASelect <> '' then
    Tab.CursorPath := ASelect
  else
    Tab.CursorPath := '';
  FTabs[ATab] := Tab;
  FTabsBar.SetTabInfo(ATab, DisplayNameForPath(APath), APath);

  if Assigned(FSelectionManager) then
  begin
    var SelIndices := GetCurrentSelectedIndices;
    if Assigned(SelIndices) then
      SelIndices.Clear;
    FSelectionManager.ResetState(0);
  end;

  UpdatePathLabel;
  SyncDriveBar;
  RememberDrivePath(APath);
  if Assigned(FOnPathChanged) then
    FOnPathChanged(Self, APath);
  if not ASilent then
    RecordHistory(APath)
  else
    UpdateHistoryButtons;

  FPendingCursorIndex := 0;
  ApplyLoadedList(APath, AList, ASelect, False, nil, '', False);
  if FWatchEnabled then
    WatchTab(ATab);
end;

procedure TFilePanel.FailArchiveEnter(AGen, ATab: Integer;
  const AFrom, AError: string; ASilent: Boolean; AHistRestore: Integer);
var
  Tab: TFileTab;
begin
  if FDestroying or (AGen <> FArcProbeGen) then
    Exit;
  if (ATab < 0) or (ATab >= FTabs.Count) then
    Exit;
  if not SameDirHistoryPath(FTabs[ATab].Path, AFrom) then
    Exit;
  if ASilent and (AHistRestore >= 0) then
  begin
    Tab := FTabs[ATab];
    if AHistRestore <= High(Tab.History) then
    begin
      Tab.HistoryIndex := AHistRestore;
      FTabs[ATab] := Tab;
      if ATab = FActiveTabIndex then
        UpdateHistoryButtons;
    end;
  end;
  if (ATab = FActiveTabIndex) and (AError <> '') then
    ShowNotice(AError);
end;

procedure TFilePanel.RevertUnopenedArchive(ATab: Integer;
  const APath, AError: string);
var
  Parent, Notice: string;
  Tab: TFileTab;
  Slot: Integer;
begin
  if FDestroying or (ATab < 0) or (ATab >= FTabs.Count) then
    Exit;
  Notice := ShownArchiveError(AError);
  Parent := ParentOfBrowsablePath(APath);
  if (Parent = '') or SameDirHistoryPath(Parent, APath) then
  begin
    if (ATab = FActiveTabIndex) and (Notice <> '') then
      ShowNotice(Notice);
    Exit;
  end;
  Tab := FTabs[ATab];
  Tab.Path := Parent;
  Tab.LoadError := '';
  Tab.Offline := False;
  Tab.Partial := False;
  if (Tab.HistoryIndex >= 0) and (Tab.HistoryIndex <= High(Tab.History)) and
     SameDirHistoryPath(Tab.History[Tab.HistoryIndex], APath) then
  begin
    Slot := HistorySlot(Tab.History, Tab.HistoryIndex, Parent);
    if Slot >= 0 then
      Tab.HistoryIndex := Slot;
  end;
  Tab.CursorPath := APath;
  FTabs[ATab] := Tab;
  if ATab <> FActiveTabIndex then
    Exit;
  FTabsBar.SetTabInfo(ATab, DisplayNameForPath(Parent), Parent);
  UpdatePathLabel;
  SyncDriveBar;
  RememberDrivePath(Parent);
  UpdateHistoryButtons;
  if Assigned(FOnPathChanged) then
    FOnPathChanged(Self, Parent);
  Tab := FTabs[ATab];
  if Assigned(Tab.Entries) and (Tab.Entries.Count > 0) then
  begin
    ApplyCursorAfterLoad(Tab.Entries, APath, False);
    RebuildContent;
    KeepFocusVisible;
    InvalidateView;
  end;
  if Notice <> '' then
    ShowNotice(Notice);
end;

procedure TFilePanel.Navigate(const APath: string; const ASelectPath: string = '');
var
  TargetPath: string;
  SameDir: Boolean;
  CurEntries: uFileModel.TFileEntryList;
  OldPath: string;
begin
  OldPath := GetCurrentPathImpl;
  if IsVibeNetworkPath(APath) then
    TargetPath := NormalizeVibeNetwork(APath)
  else
  begin
    TargetPath := APath;
    if not IsListablePath(TargetPath) then
      TargetPath := 'C:\';
    if not IsListablePath(TargetPath) then
      Exit;
  end;
  if IsVibeNetworkRoot(TargetPath) and (OldPath <> '') and
     not IsVibeNetworkPath(OldPath) then
    FNetBack := OldPath;
  if Assigned(FNet) and not SameText(ExcludeTrailingPathDelimiter(OldPath),
     ExcludeTrailingPathDelimiter(TargetPath)) then
    FNet.CancelJobs;
  { Корень архива снаружи: путь и крошки только после чтения каталога. }
  if ShouldProbeArchive(GetCurrentPathImpl, TargetPath) then
  begin
    StopWheelGlide;
    ProbeArchiveEnter(TargetPath, ASelectPath);
    Exit;
  end;
  EndInlineRename(False);
  if IsPreviewActive then
    HidePreview;

  SameDir := SameDirHistoryPath(GetCurrentPathImpl, TargetPath);
  { Снимок до очистки сети и корзины. Та же папка, сортировка и обновление сюда не попадают. }
  if not SameDir then
  begin
    StopWheelGlide;
    NoteFolderAnim(OldPath, TargetPath);
  end;
  CurEntries := GetCurrentEntries;

  if FTabs.Count = 0 then
    DoAddTab(TargetPath, True)
  else if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    var Tab := FTabs[FActiveTabIndex];
    Tab.Path := TargetPath;
    Tab.Loaded := SameDir;
    Tab.Stale := False;
    Tab.BranchView := False;
    Tab.SearchView := False;
    Tab.LoadError := '';
    Tab.Offline := False;
    Tab.Partial := False;
    Tab.AutoRetryUsed := False;
    Tab.LoadSeen := 0;
    Tab.LoadSeenWatch := 0;
    Tab.CursorIndex := 0;
    if ASelectPath <> '' then
      Tab.CursorPath := ASelectPath
    else
      Tab.CursorPath := '';
    if (not SameDir) and Assigned(Tab.Entries) and
       (IsRemotePath(TargetPath) or UiSkipNetworkTouch(TargetPath) or
        IsRecycleBinPath(TargetPath)) then
      Tab.Entries.Clear;
    FTabs[FActiveTabIndex] := Tab;
    var TabCaption := DisplayNameForPath(TargetPath);
    if IsRecycleBinPath(TargetPath) then
      TabCaption := L('bin.title');
    FTabsBar.SetTabInfo(FActiveTabIndex, TabCaption, TargetPath);
  end;

  if Assigned(FSelectionManager) then
  begin
    var SelIndices := GetCurrentSelectedIndices;
    if Assigned(SelIndices) then SelIndices.Clear;
    FSelectionManager.ResetState(0);
  end;

  InvalidateView;

  UpdatePathLabel;
  SyncDriveBar;
  RememberDrivePath(TargetPath);

  if Assigned(FOnPathChanged) then
    FOnPathChanged(Self, TargetPath);

  if not FHistorySilent then
    RecordHistory(TargetPath)
  else
    UpdateHistoryButtons;

  Refresh(ASelectPath);
  { Та же папка: список уже на экране, не ждать перечитывания —
    иначе курсор остаётся на «..», пока поток не отбросит тот же listing. }
  if SameDir and (ASelectPath <> '') and Assigned(CurEntries) then
  begin
    ApplyCursorAfterLoad(CurEntries, ASelectPath, False);
    KeepFocusVisible;
    InvalidateView;
  end;
  if IsRemotePath(TargetPath) then
    UpdateLoadChrome;
  SyncFolderSizeRoot;
end;



procedure TFilePanel.ReloadTilePreviews;
var
  Path: string;
begin
  if FDestroying or (ViewMode <> vmTiles) then
    Exit;
  Path := GetCurrentPathImpl;
  FThumbKey := '';
  FWarmDone := False;
  FForceThumbOrder := True;
  if Assigned(GlobalThumbCache) and (Path <> '') and
     not GlobalThumbCache.ShuttingDown then
    GlobalThumbCache.InvalidateFolder(Path);
  InvalidateView;
end;

procedure TFilePanel.Refresh(const ASelectPath: string; AKeepSelection: Boolean);
var
  Path: string;
  Hold: Boolean;
begin
  Hold := FHoldScrollNext;
  FHoldScrollNext := False;
  if FDestroying then Exit;
  FLogonHold := False;
  if IsSearchView then
    Exit;

  Path := GetCurrentPathImpl;
  if IsVibeNetworkPath(Path) then
  begin
    AbandonTabLoad(FActiveTabIndex);
    EnsureNetSession;
    if IsVibeNetworkRoot(Path) then
    begin
      ShowNetBar(True);
      if Assigned(FNetSubnet) and (FNetSubnet.Text = '') then
        FNetSubnet.Text := FNet.ResolvedSubnet;
      PublishNetworkList;
    end
    else
    begin
      ShowNetBar(False);
      FNet.Browse(Path);
    end;
    Exit;
  end;
  ShowNetBar(False);
  if Assigned(FNet) then
    FNet.CancelJobs;
  if (Path = '') or (not IsListablePath(Path)) then Exit;

  if AKeepSelection then
  begin
    CaptureSelection(FKeepSelPaths, FKeepSelFocus);
    { Порожній знімок: лишається збережений шлях. «..» не підміняти чужим шляхом. }
    if (FKeepSelFocus = '') and (FActiveTabIndex >= 0) and
       (FActiveTabIndex < FTabs.Count) and
       (FTabs[FActiveTabIndex].CursorPath <> '') then
      FKeepSelFocus := FTabs[FActiveTabIndex].CursorPath;
  end
  else if Assigned(FKeepSelPaths) then
  begin
    FKeepSelPaths.Clear;
    FKeepSelFocus := '';
  end;

  if Assigned(FSelectionManager) then
    FPendingCursorIndex := FSelectionManager.CurrentIndex
  else
    FPendingCursorIndex := 0;

  if not Hold and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    var TClear := FTabs[FActiveTabIndex];
    if TClear.HoldScroll then
    begin
      TClear.HoldScroll := False;
      FTabs[FActiveTabIndex] := TClear;
    end;
  end;

  FHoldScrollNext := Hold;
  StartDirLoad(Path, ASelectPath, AKeepSelection);
end;

procedure TFilePanel.ReloadRecycleTabs;
var
  I: Integer;
  Tab: TFileTab;
begin
  if FDestroying then
    Exit;
  for I := 0 to FTabs.Count - 1 do
  begin
    if not IsRecycleBinPath(FTabs[I].Path) then
      Continue;
    AbandonTabLoad(I);
    Tab := FTabs[I];
    if Assigned(Tab.Entries) then
      Tab.Entries.Clear;
    { Номера группового выделения после смены списка помечали бы другие строки. }
    if Assigned(Tab.SelectedIndices) then
      Tab.SelectedIndices.Clear;
    Tab.PendingKeepSel := False;
    Tab.Loaded := False;
    Tab.LoadSeen := 0;
    Tab.LoadSeenWatch := 0;
    FTabs[I] := Tab;
    if I = FActiveTabIndex then
    begin
      UpdateStatusText;
      RebuildContent;
      InvalidateView;
    end;
    StartDirLoadAt(I, FTabs[I].Path, '', False);
  end;
end;

procedure TFilePanel.RefreshRecycleHomeIcon;
var
  I, J: Integer;
  Row: TFmxObject;
  Img: TImage;
  Bmp: FMX.Graphics.TBitmap;
begin
  if not Assigned(FHomeList) then
    Exit;
  for I := 0 to FHomeList.ControlsCount - 1 do
  begin
    Row := FHomeList.Controls[I];
    if not (Row is TRectangle) or (TRectangle(Row).Tag <> 2) then
      Continue;
    if not IsRecycleBinPath(TRectangle(Row).TagString) then
      Continue;
    Img := nil;
    for J := 0 to Row.ChildrenCount - 1 do
      if Row.Children[J] is TImage then
      begin
        Img := TImage(Row.Children[J]);
        Break;
      end;
    if Img = nil then
      Continue;
    Bmp := HomeFolderBitmap(TRectangle(Row).TagString);
    if Assigned(Bmp) and (Bmp.Width > 0) then
    begin
      Img.Bitmap.Assign(Bmp);
      Img.Visible := True;
    end;
  end;
end;

procedure TFilePanel.ApplyCursorAfterLoad(AList: uFileModel.TFileEntryList;
  const ASelectPath: string; AKeepSel: Boolean; const AKeepPath: string);
var
  I, Found, ScreenIndex, Total, Idx: Integer;
begin
  if not Assigned(FSelectionManager) then
    Exit;

  Total := 0;
  if Assigned(AList) then
    Total := AList.Count;
  if HasParentDirectory then
    Inc(Total);

  if ASelectPath <> '' then
  begin
    Found := -1;
    if Assigned(AList) then
    begin
      var ByName := (Pos('://', ASelectPath) = 0) and not IsUncPath(ASelectPath);
      for I := 0 to AList.Count - 1 do
        if SameText(AList[I].FullPath, ASelectPath) or
           SameText(ExcludeTrailingPathDelimiter(AList[I].FullPath),
                    ExcludeTrailingPathDelimiter(ASelectPath)) or
           (ByName and SameText(AList[I].Name,
             ExtractFileName(ExcludeTrailingPathDelimiter(ASelectPath)))) then
        begin
          Found := I;
          Break;
        end;
    end;
    if Found >= 0 then
    begin
      ScreenIndex := Found;
      if HasParentDirectory then
        Inc(ScreenIndex);
      FSelectionManager.ResetState(ScreenIndex);
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
        SaveTabCursor(FActiveTabIndex);
      Exit;
    end;
  end;

  { Оновлення тієї самої папки: курсор за шляхом. Індекс лише коли шляху немає. }
  if AKeepSel and (AKeepPath <> '') then
  begin
    if AKeepPath = #1 then
    begin
      FSelectionManager.CurrentIndex := 0;
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
        SaveTabCursor(FActiveTabIndex);
      Exit;
    end;
    Found := -1;
    if Assigned(AList) then
      for I := 0 to AList.Count - 1 do
        if SameText(AList[I].FullPath, AKeepPath) or
           SameText(ExcludeTrailingPathDelimiter(AList[I].FullPath),
                    ExcludeTrailingPathDelimiter(AKeepPath)) then
        begin
          Found := I;
          Break;
        end;
    if Found >= 0 then
    begin
      ScreenIndex := Found;
      if HasParentDirectory then
        Inc(ScreenIndex);
      FSelectionManager.CurrentIndex := ScreenIndex;
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
        SaveTabCursor(FActiveTabIndex);
      Exit;
    end;
  end;

  if AKeepSel then
    Idx := FSelectionManager.CurrentIndex
  else
    Idx := FPendingCursorIndex;
  if Idx < 0 then
    Idx := 0;
  if Total <= 0 then
    Idx := 0
  else if Idx >= Total then
    Idx := Total - 1;

  if AKeepSel then
    FSelectionManager.CurrentIndex := Idx
  else
    FSelectionManager.ResetState(Idx);

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    SaveTabCursor(FActiveTabIndex);
end;

function TFilePanel.ActiveLoadCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTabs.Count - 1 do
    if Assigned(FTabs[I].LoadThread) then
      Inc(Result);
end;

procedure TFilePanel.AbandonTabLoad(ATabIndex: Integer);
var
  Tab: TFileTab;
  T: TThread;
  WasGate: Boolean;
begin
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[ATabIndex];
  Inc(Tab.LoadGen);
  Tab.Loading := False;
  Tab.LoadQueued := False;
  Tab.RefreshPending := False;
  Tab.PendingHoldScroll := False;
  Tab.PendingSelect := '';
  Tab.PendingKeepSel := False;
  Tab.LoadPath := '';
  T := Tab.LoadThread;
  WasGate := Tab.StartupAccounted;
  if WasGate then
    Tab.StartupAccounted := False;
  Tab.LoadThread := nil;
  FTabs[ATabIndex] := Tab;
  if (T <> nil) and (T is TDirLoadThread) and TDirLoadThread(T).StartupGate then
  begin
    TDirLoadThread(T).StartupGate := False;
    WasGate := True;
  end;
  if WasGate then
    NoteStartupRecycleFinished(not FDestroying);
  if T = nil then
    Exit;
  T.OnTerminate := nil;
  T.Terminate;
  T.FreeOnTerminate := True;
end;

function TFilePanel.IndexOfLoadThread(AThr: TThread): Integer;
var
  I: Integer;
begin
  Result := -1;
  if AThr = nil then
    Exit;
  for I := 0 to FTabs.Count - 1 do
    if FTabs[I].LoadThread = AThr then
      Exit(I);
end;

procedure TFilePanel.ContinueAfterLoad(ATabIndex: Integer);
var
  Tab: TFileTab;
  Sel: string;
  Keep: Boolean;
begin
  if FDestroying then
    Exit;
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
  begin
    PumpLoadQueue;
    Exit;
  end;
  Tab := FTabs[ATabIndex];
  if Tab.RefreshPending or
     (FRefreshPending and (ATabIndex = FActiveTabIndex)) then
  begin
    Tab.RefreshPending := False;
    Sel := Tab.PendingSelect;
    Keep := Tab.PendingKeepSel;
    Tab.PendingSelect := '';
    Tab.PendingKeepSel := False;
    if Tab.PendingHoldScroll then
      FHoldScrollNext := True;
    Tab.PendingHoldScroll := False;
    FTabs[ATabIndex] := Tab;
    if ATabIndex = FActiveTabIndex then
      FRefreshPending := False;
    StartDirLoadAt(ATabIndex, Tab.Path, Sel, Keep);
  end
  else
    PumpLoadQueue;
end;

procedure TFilePanel.PumpLoadQueue;
var
  I: Integer;
  Tab: TFileTab;
begin
  if FDestroying then
    Exit;
  if ActiveLoadCount >= 3 then
    Exit;
  for I := 0 to FTabs.Count - 1 do
  begin
    Tab := FTabs[I];
    if Tab.LoadQueued then
    begin
      var KeepQ := Tab.QueuedKeep;
      Tab.LoadQueued := False;
      FTabs[I] := Tab;
      StartDirLoadAt(I, Tab.Path, '', KeepQ);
      if ActiveLoadCount >= 3 then
        Exit;
    end;
  end;
end;

procedure TFilePanel.UpdateLoadChrome;
var
  Tab: TFileTab;
  I: Integer;
  AnyRemote: Boolean;
  Busy: Boolean;
begin
  if FDestroying then
    Exit;
  AnyRemote := False;
  for I := 0 to FTabs.Count - 1 do
  begin
    Busy := (I = FActiveTabIndex) and FTabs[I].Loading and
      (IsRemotePath(FTabs[I].Path) or UiSkipNetworkTouch(FTabs[I].Path) or
       IsRecycleBinPath(FTabs[I].Path));
    if Assigned(FTabsBar) then
      FTabsBar.SetTabBusy(I, Busy);
    if Busy then
      AnyRemote := True;
  end;
  if Assigned(FLoadWatchTimer) then
    FLoadWatchTimer.Enabled := AnyRemote;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  if Tab.Loading and
     (IsRemotePath(Tab.Path) or IsRecycleBinPath(Tab.Path)) then
    UpdateStatusText;
  if Assigned(FNetPulseTimer) then
    FNetPulseTimer.Enabled := IsRemotePath(Tab.Path) and (not Tab.Loading);
  if Assigned(FRetryBtn) then
    FRetryBtn.Visible := False;
  InvalidateView;
end;

procedure TFilePanel.LoadWatchTick(Sender: TObject);
var
  I, N: Integer;
  Tab: TFileTab;
  NowTick: Cardinal;
  Changed: Boolean;
begin
  if FDestroying then
    Exit;
  Changed := False;
  NowTick := GetTickCount;
  for I := 0 to FTabs.Count - 1 do
  begin
    Tab := FTabs[I];
    if not Tab.Loading then
      Continue;
    if not IsRemotePath(Tab.Path) then
      Continue;
    if (NowTick - Tab.LoadTick) < 8000 then
      Continue;
    if Tab.LoadSeen > Tab.LoadSeenWatch then
    begin
      Tab.LoadSeenWatch := Tab.LoadSeen;
      FTabs[I] := Tab;
      Continue;
    end;
    N := 0;
    if Assigned(Tab.Entries) then
      N := Tab.Entries.Count;
    if N = 0 then
    begin
      Tab.Partial := False;
      Tab.Offline := True;
      Tab.LoadError := L('panel.link.lost');
    end
    else
    begin
      Tab.Partial := True;
      Tab.Offline := False;
      Tab.LoadError := '';
    end;
    Tab.Loading := False;
    Tab.LoadQueued := False;
    Tab.RefreshPending := False;
    FTabs[I] := Tab;
    Changed := True;
  end;
  if Changed then
    UpdateLoadChrome;
  PumpLoadQueue;
end;

procedure TFilePanel.RetryLoadClick(Sender: TObject);
begin
  ResumeRemoteRead;
end;

procedure TFilePanel.StopRemoteLoad(AIndex: Integer);
var
  Tab: TFileTab;
  T: TThread;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  Tab.Loading := False;
  Tab.LoadQueued := False;
  Tab.RefreshPending := False;
  T := Tab.LoadThread;
  Tab.LoadThread := nil;
  FTabs[AIndex] := Tab;
  if T = nil then
    Exit;
  T.OnTerminate := nil;
  T.Terminate;
  T.FreeOnTerminate := True;
end;

procedure TFilePanel.HoldInactiveRemote(AIndex: Integer);
var
  Tab: TFileTab;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  if AIndex = FActiveTabIndex then
    Exit;
  Tab := FTabs[AIndex];
  if not IsRemotePath(Tab.Path) then
    Exit;
  Tab.Loading := False;
  Tab.LoadQueued := False;
  Tab.RefreshPending := False;
  Tab.AutoRetryUsed := True;
  Tab.Loaded := True;
  Tab.Stale := False;
  Tab.PendingSelect := '';
  Tab.PendingKeepSel := False;
  FTabs[AIndex] := Tab;
end;

function TFilePanel.IndexOfLoadGen(AGen: Integer; const APath: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FTabs.Count - 1 do
    if (FTabs[I].LoadGen = AGen) and SameDirHistoryPath(FTabs[I].Path, APath) then
      Exit(I);
end;

procedure TFilePanel.NoteRemoteProgress(AIndex: Integer; ACount: Integer);
var
  Tab: TFileTab;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  Tab.LoadTick := GetTickCount;
  if ACount > Tab.LoadSeen then
    Tab.LoadSeen := ACount;
  FTabs[AIndex] := Tab;
  if AIndex = FActiveTabIndex then
    UpdateLoadChrome;
end;

procedure TFilePanel.SharePathChunk(AOwnerIndex: Integer; const APath: string;
  ASlice: uFileModel.TFileEntryList; ADone: Boolean; const AError: string);
var
  I: Integer;
  P: TFilePanel;
begin
  if (GFilePanels = nil) or (APath = '') then
    Exit;
  for I := 0 to GFilePanels.Count - 1 do
  begin
    P := GFilePanels[I];
    if (P = nil) or P.FDestroying then
      Continue;
    P.AcceptSharedChunk(Self, AOwnerIndex, APath, ASlice, ADone, AError);
  end;
end;

procedure TFilePanel.AcceptSharedChunk(AOwner: TFilePanel; AOwnerIndex: Integer;
  const APath: string; ASlice: uFileModel.TFileEntryList; ADone: Boolean;
  const AError: string);
var
  I, N: Integer;
  Tab: TFileTab;
  CopyList: uFileModel.TFileEntryList;
  E: TFileEntry;
begin
  if FDestroying or (APath = '') then
    Exit;
  for I := 0 to FTabs.Count - 1 do
  begin
    if (AOwner = Self) and (I = AOwnerIndex) then
      Continue;
    if not SameDirHistoryPath(FTabs[I].Path, APath) then
      Continue;
    Tab := FTabs[I];
    if not (Tab.WaitShared or Tab.Loading) then
      Continue;
    if AError <> '' then
    begin
      N := 0;
      if Assigned(Tab.Entries) then
        N := Tab.Entries.Count;
      Tab.Loading := False;
      Tab.LoadQueued := False;
      Tab.WaitShared := False;
      Tab.RefreshPending := False;
      if NetLogonPlain(AError) = L('op.noaccess') then
      begin
        Tab.LoadError := L('op.noaccess');
        Tab.Partial := True;
        Tab.Offline := False;
      end
      else if N > 0 then
      begin
        Tab.Partial := True;
        Tab.Offline := False;
        Tab.LoadError := '';
      end
      else
      begin
        Tab.Partial := False;
        Tab.Offline := True;
        Tab.LoadError := L('panel.link.lost');
      end;
      FTabs[I] := Tab;
      if I <> FActiveTabIndex then
        HoldInactiveRemote(I);
      if I = FActiveTabIndex then
      begin
        UpdateStatusText;
        UpdateLoadChrome;
      end;
      Continue;
    end;
    CopyList := nil;
    if Assigned(ASlice) and (ASlice.Count > 0) then
    begin
      CopyList := uFileModel.TFileEntryList.Create;
      for E in ASlice do
        CopyList.Add(E);
    end
    else if not ADone then
      Continue;
    Tab.WaitShared := False;
    FTabs[I] := Tab;
    AppendRemoteChunk(I, CopyList, ADone, False);
  end;
end;

procedure TFilePanel.SeedSharedRead(ATabIndex: Integer; const APath: string);
var
  P: TFilePanel;
  I: Integer;
  Src, CopyList: uFileModel.TFileEntryList;
  E: TFileEntry;
begin
  if FDestroying or (GFilePanels = nil) or (APath = '') then
    Exit;
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;
  Src := nil;
  for P in GFilePanels do
  begin
    if (P = nil) or P.FDestroying or (P.FTabs = nil) then
      Continue;
    for I := 0 to P.FTabs.Count - 1 do
    begin
      if (P = Self) and (I = ATabIndex) then
        Continue;
      if not Assigned(P.FTabs[I].Entries) or (P.FTabs[I].Entries.Count = 0) then
        Continue;
      if SameDirHistoryPath(P.FTabs[I].Path, APath) or
         SameDirHistoryPath(P.FTabs[I].LoadPath, APath) then
      begin
        Src := P.FTabs[I].Entries;
        Break;
      end;
    end;
    if Src <> nil then
      Break;
  end;
  if Src = nil then
    Exit;
  CopyList := uFileModel.TFileEntryList.Create;
  for E in Src do
    CopyList.Add(E);
  AppendRemoteChunk(ATabIndex, CopyList, False, False);
end;

procedure TFilePanel.AppendRemoteChunk(AIndex: Integer; ASlice: uFileModel.TFileEntryList;
  ADone: Boolean; AShare: Boolean);
var
  Tab: TFileTab;
  Seen: TDictionary<string, Boolean>;
  E: TFileEntry;
  I: Integer;
begin
  try
    if (AIndex < 0) or (AIndex >= FTabs.Count) or FDestroying then
      Exit;
    Tab := FTabs[AIndex];
    if Tab.Entries = nil then
    begin
      Tab.Entries := uFileModel.TFileEntryList.Create;
      FTabs[AIndex] := Tab;
    end;
    if Assigned(ASlice) and (ASlice.Count > 0) then
    begin
      Seen := TDictionary<string, Boolean>.Create;
      try
        for I := 0 to Tab.Entries.Count - 1 do
          Seen.AddOrSetValue(AnsiLowerCase(Tab.Entries[I].FullPath), True);
        for E in ASlice do
        begin
          if (E.FullPath <> '') and Seen.ContainsKey(AnsiLowerCase(E.FullPath)) then
            Continue;
          Tab.Entries.Add(E);
          if E.FullPath <> '' then
            Seen.AddOrSetValue(AnsiLowerCase(E.FullPath), True);
        end;
      finally
        Seen.Free;
      end;
      Tab.Offline := False;
    end;
    Tab.Loaded := True;
    Tab.Stale := False;
    Tab.LoadTick := GetTickCount;
    if Tab.Entries.Count > Tab.LoadSeen then
      Tab.LoadSeen := Tab.Entries.Count;
    if ADone then
    begin
      Tab.Loading := False;
      Tab.Partial := False;
      Tab.Offline := False;
      Tab.LoadError := '';
      Tab.LoadPath := '';
      if GStartupRecycleWatch and IsRecycleBinPath(Tab.Path) then
        Tab.StartupPrimed := True;
      if (AIndex = FActiveTabIndex) and (FNameFilter <> '') then
      begin
        var KeepPaths := TStringList.Create;
        var KeepFocus := '';
        try
          KeepPaths.CaseSensitive := False;
          CaptureFilterIdentity(KeepPaths, KeepFocus);
          SortEntries(Tab.Entries, Tab.SortField, Tab.SortAsc);
          FTabs[AIndex] := Tab;
          RebuildFilterMap;
          RestoreFilterIdentity(KeepPaths, KeepFocus, False, False);
        finally
          KeepPaths.Free;
        end;
      end
      else
        SortEntries(Tab.Entries, Tab.SortField, Tab.SortAsc);
    end
    else if IsRecycleBinPath(Tab.Path) and Assigned(Tab.Entries) then
      SortEntries(Tab.Entries, Tab.SortField, Tab.SortAsc);
    FTabs[AIndex] := Tab;
    if AIndex = FActiveTabIndex then
    begin
      if FAnimHold and (ADone or (Assigned(Tab.Entries) and (Tab.Entries.Count > 0))) then
        PlayFolderAnim;
      if FNameFilter <> '' then
        CommitNameFilter(False)
      else
      begin
        UpdateStatusText;
        RebuildContent;
      end;
      InvalidateView;
      if Assigned(FThumbTimer) and not FDestroying then
        FThumbTimer.Enabled := True;
      if ADone then
      begin
        NoteOpenedUnc(Tab.Path);
        if FWatchEnabled then
          WatchTab(AIndex);
        UpdateLoadChrome;
      end;
    end;
    if AShare then
      SharePathChunk(AIndex, Tab.Path, ASlice, ADone, '');
  finally
    if Assigned(ASlice) then
      ASlice.Free;
  end;
end;

procedure TFilePanel.ResumeRemoteRead;
var
  Tab: TFileTab;
begin
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  Tab.Partial := False;
  Tab.Offline := False;
  Tab.LoadError := '';
  Tab.AutoRetryUsed := False;
  FTabs[FActiveTabIndex] := Tab;
  FLogonHold := False;
  CaptureSelection(FKeepSelPaths, FKeepSelFocus);
  StartDirLoadAt(FActiveTabIndex, Tab.Path, '', True);
end;

function TFilePanel.HitParentRetry(const ALocal: TPointF): Boolean;
begin
  Result := (FParentRetryRect.Width > 4) and FParentRetryRect.Contains(ALocal);
end;

procedure TFilePanel.ParentRemoteBits(out AStatus, ARetry: string; out AShowRetry: Boolean);
var
  Tab: TFileTab;
  N: Integer;
begin
  AStatus := '';
  ARetry := L('panel.readmore');
  AShowRetry := False;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  if not IsRemotePath(Tab.Path) then
  begin
    if (Tab.LoadError = L('op.noaccess')) and
       (not Assigned(Tab.Entries) or (Tab.Entries.Count = 0)) then
      AStatus := L('op.noaccess');
    Exit;
  end;
  N := Tab.LoadSeen;
  if (N <= 0) and Assigned(Tab.Entries) then
    N := Tab.Entries.Count;
  if Tab.Loading then
  begin
    if N <= 0 then
      AStatus := L('panel.link.wait')
    else
      AStatus := Format('%d…', [N]);
  end
  else if Tab.Offline or Tab.Partial then
  begin
    AShowRetry := True;
    if (Tab.LoadError = L('op.noaccess')) and
       (not Assigned(Tab.Entries) or (Tab.Entries.Count = 0)) then
      AStatus := L('op.noaccess')
    else if Tab.Offline or (not Assigned(Tab.Entries) or (Tab.Entries.Count = 0)) then
      AStatus := L('panel.link.none')
    else
      AStatus := L('panel.link.broke');
  end;
end;

procedure TFilePanel.SetTabOffline(AIndex: Integer; const AMsg: string);
var
  Tab: TFileTab;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  Tab.Offline := True;
  Tab.Loading := False;
  if AMsg <> '' then
    Tab.LoadError := AMsg
  else
    Tab.LoadError := L('panel.link.lost');
  FTabs[AIndex] := Tab;
  Inc(FThumbGen);
  Inc(FIconGen);
  if AIndex = FActiveTabIndex then
    UpdateLoadChrome;
end;

function TFilePanel.WantRemoteThumbs: Boolean;
begin
  Result := False;
  if FDestroying or IsOffline then
    Exit;
  if (GetTickCount - FScrollTick) < 250 then
    Exit;
  Result := True;
end;

procedure TFilePanel.NetPulseTick(Sender: TObject);
var
  Path: string;
  TabIdx: Integer;
  WasOff: Boolean;
begin
  if FDestroying or FNetPulseBusy then
    Exit;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  if FTabs[FActiveTabIndex].Loading then
    Exit;
  if not IsRemotePath(FTabs[FActiveTabIndex].Path) then
  begin
    if Assigned(FNetPulseTimer) then
      FNetPulseTimer.Enabled := False;
    Exit;
  end;
  Path := FTabs[FActiveTabIndex].Path;
  TabIdx := FActiveTabIndex;
  WasOff := FTabs[TabIdx].Offline;
  FNetPulseBusy := True;
  var Job := TNetPulseJob.Create;
  Job.Panel := Self;
  Job.Path := Path;
  Job.TabIdx := TabIdx;
  Job.WasOff := WasOff;
  TThread.CreateAnonymousThread(
    procedure
    begin
      var Code: DWORD;
      Job.Ok := ProbeDirectoryOpen(Job.Path, 2500, Code);
      Job.Code := Code;
      TThread.Queue(nil, Job.Apply);
    end).Start;
end;

procedure TNetPulseJob.Apply;
begin
  try
    if Assigned(Panel) then
      Panel.ApplyNetPulse(TabIdx, Path, WasOff, Ok, Code);
  finally
    Free;
  end;
end;

function NetDottedIp(const AHost: string): Boolean;
var
  P: TArray<string>;
  I, N: Integer;
begin
  Result := False;
  P := Trim(AHost).Split(['.']);
  if Length(P) <> 4 then
    Exit;
  for I := 0 to High(P) do
  begin
    if P[I] = '' then
      Exit;
    N := StrToIntDef(P[I], -1);
    if (N < 0) or (N > 255) then
      Exit;
  end;
  Result := True;
end;

function NetLooksLikeMac(const S: string): Boolean;
var
  I, Dashes: Integer;
  C: Char;
begin
  Result := Length(S) = 17;
  if not Result then
    Exit;
  Dashes := 0;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if C = '-' then
    begin
      Inc(Dashes);
      if (I mod 3) <> 0 then
        Exit(False);
    end
    else if not CharInSet(C, ['0'..'9', 'A'..'F', 'a'..'f']) then
      Exit(False);
  end;
  Result := Dashes = 5;
end;

function NetRowHost(const APath: string): string;
var
  S: string;
  P: Integer;
begin
  Result := '';
  if IsVibeNetworkPath(APath) then
    Exit(VibeNetworkHost(APath));
  if IsUncPath(APath) then
  begin
    S := ExcludeTrailingPathDelimiter(Trim(APath));
    if Length(S) <= 2 then
      Exit;
    Delete(S, 1, 2);
    P := Pos('\', S);
    if P > 0 then
      Result := Copy(S, 1, P - 1)
    else
      Result := S;
    Exit;
  end;
  S := Trim(APath);
  P := Pos('://', S);
  if P <= 0 then
    Exit;
  Delete(S, 1, P + 2);
  P := Pos('@', S);
  if P > 0 then
    Delete(S, 1, P);
  P := Pos('/', S);
  if P > 0 then
    S := Copy(S, 1, P - 1);
  P := Pos('\', S);
  if P > 0 then
    S := Copy(S, 1, P - 1);
  if (S <> '') and (S[1] <> '[') then
  begin
    P := Pos(':', S);
    if P > 0 then
      S := Copy(S, 1, P - 1);
  end;
  Result := S;
end;

function NetShareLogonCode(ACode: DWORD): Boolean;
begin
  Result := False;
  if ACode = ERROR_ACCESS_DENIED then
    Exit(True);
  if ACode = ERROR_LOGON_FAILURE then
    Exit(True);
  if ACode = ERROR_INVALID_PASSWORD then
    Exit(True);
  if ACode = ERROR_SESSION_CREDENTIAL_CONFLICT then
    Exit(True);
end;

procedure TNetUiJob.AskLogon;
begin
  Asked := False;
  if Panel = nil then
    Exit;
  if Panel.FDestroying then
    Exit;
  Asked := PromptShareLogon(PanelWindow(Panel), Unc, Code);
end;

procedure TNetUiJob.Run;
var
  Up: Boolean;
  Target: string;
  Hr: HResult;
  Msg: TMsg;
begin
  Ok := False;
  Already := False;
  Code := 0;
  Err := '';
  Asked := False;
  try
    if Kind = 3 then
    begin
      Ok := True;
      Target := Addr;
      if not NetDottedIp(Target) and NetDottedIp(Also) then
        Target := Also;
      Up := ProbeHostAlive(Target);
      if Up then
        Err := 'up'
      else
        Err := 'down';
    end
    else if Kind = 1 then
    begin
      Ok := MapNetworkShare(Unc, Letter, Restore, Code);
      if not Ok then
        if NetShareLogonCode(Code) then
        begin
          TThread.Synchronize(nil, AskLogon);
          if Asked then
            Ok := MapNetworkShare(Unc, Letter, Restore, Code);
        end;
    end
    else if Kind = 2 then
      Ok := UnmapNetworkShare(Letter, Code)
    else if (Kind = 4) or (Kind = 5) or (Kind = 6) then
    begin
      Hr := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
      try
        PeekMessage(Msg, 0, 0, 0, PM_NOREMOVE);
        if Kind = 4 then
          Ok := ConnectPrinter(Unc, Already, Code)
        else if Kind = 5 then
          Ok := MakeDefaultPrinter(Unc, Code)
        else
          Ok := RemovePrinter(Unc, Code);
      finally
        if Hr = S_OK then
          CoUninitialize;
      end;
    end;
  finally
    TThread.Queue(nil, Finish);
  end;
end;

procedure TNetUiJob.Finish;
begin
  try
    if Panel = nil then
      Exit;
    if Panel.FDestroying then
      Exit;
    if Kind = 3 then
    begin
      if Ok and (Panel.FNet <> nil) then
        Panel.FNet.NotePing(Addr, Err, Also);
    end
    else if (Kind = 1) or (Kind = 2) then
    begin
      if Panel.FDriveBar <> nil then
        Panel.FDriveBar.Rebuild;
      if not Ok then
      begin
        if NetShareLogonCode(Code) and (not Asked) then
          Panel.ShowNotice(L('op.noaccess'))
        else if Code <> 0 then
          Panel.ShowNotice(HumanNetError(SysErrorMessage(Code)))
        else
          Panel.ShowNotice(L('op.noaccess'));
      end;
    end
    else if Kind = 4 then
    begin
      if Already then
        Panel.ShowNotice(L('panel.net.prn.exists'))
      else if not Ok then
      begin
        if Code <> 0 then
          Panel.ShowNotice(HumanNetError(SysErrorMessage(Code)))
        else
          Panel.ShowNotice(L('op.noaccess'));
      end;
    end
    else if (Kind = 5) or (Kind = 6) then
    begin
      if not Ok then
      begin
        if Code <> 0 then
          Panel.ShowNotice(HumanNetError(SysErrorMessage(Code)))
        else
          Panel.ShowNotice(L('op.noaccess'));
      end;
    end;
  finally
    Free;
  end;
end;

procedure TNetUiJob.Start;
begin
  TThread.CreateAnonymousThread(
    procedure
    begin
      Run;
    end).Start;
end;

procedure TFilePanel.ApplyNetPulse(ATabIndex: Integer; const APath: string;
  AWasOff, AOk: Boolean; ACode: DWORD);
var
  I: Integer;
  T: TFileTab;
begin
  FNetPulseBusy := False;
  if FDestroying or (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;
  if not SameDirHistoryPath(FTabs[ATabIndex].Path, APath) then
    Exit;
  if AOk then
    Exit;
  if (ACode = ERROR_ACCESS_DENIED) or (ACode = ERROR_LOGON_FAILURE) or
     (ACode = ERROR_INVALID_PASSWORD) or
     (ACode = ERROR_SESSION_CREDENTIAL_CONFLICT) or
     (ACode = ERROR_NETWORK_ACCESS_DENIED) then
  begin
    if not FTabs[ATabIndex].Offline then
    begin
      T := FTabs[ATabIndex];
      if T.LoadError = '' then
      begin
        T.Partial := True;
        T.Offline := False;
        T.LoadError := L('op.noaccess');
        FTabs[ATabIndex] := T;
        if ATabIndex = FActiveTabIndex then
          UpdateLoadChrome;
      end;
    end;
    Exit;
  end;
  if AWasOff then
    { Связь вернулась: список не перечитываем. };
  if not FTabs[ATabIndex].Offline then
    SetTabOffline(ATabIndex, L('panel.link.lost'));
  for I := 0 to FTabs.Count - 1 do
  begin
    if I = FActiveTabIndex then
      Continue;
    if not FTabs[I].Loading then
      Continue;
    if not (IsRemotePath(FTabs[I].Path) or UiSkipNetworkTouch(FTabs[I].Path)) then
      Continue;
    T := FTabs[I];
    T.Loading := False;
    T.LoadQueued := False;
    T.Offline := True;
    T.WaitShared := False;
    if T.LoadError = '' then
      T.LoadError := L('panel.link.lost');
    FTabs[I] := T;
    HoldInactiveRemote(I);
  end;
  UpdateLoadChrome;
end;

procedure TFilePanel.StartDirLoad(const APath, ASelectPath: string; AKeepSelection: Boolean);
begin
  StartDirLoadAt(FActiveTabIndex, APath, ASelectPath, AKeepSelection);
end;

procedure TFilePanel.StartDirLoadAt(ATabIndex: Integer; const APath, ASelectPath: string;
  AKeepSelection: Boolean);
var
  Path: string;
  KeepSel, HistClear, Branch, Remote: Boolean;
  CapturedPaths: TStringList;
  CapturedFocus: string;
  Tab: TFileTab;
  Gen, TabIdx: Integer;
  Thr: TThread;
begin
  if FDestroying then
    Exit;
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;
  Path := APath;
  Remote := IsRemotePath(Path);
  if not Remote and UiSkipNetworkTouch(Path) then
    Remote := True;
  if Remote and (not IsUncPath(Path)) and (not NetworkDriveConnected(Path)) then
  begin
    SetTabOffline(ATabIndex, L('panel.link.lost'));
    Exit;
  end;
  Tab := FTabs[ATabIndex];
  if FHoldScrollNext then
    Tab.HoldScroll := True;
  FHoldScrollNext := False;
  FTabs[ATabIndex] := Tab;
  if Remote and PathReadBusy(Path) then
  begin
    Tab.Loading := ATabIndex = FActiveTabIndex;
    Tab.WaitShared := True;
    Tab.Offline := False;
    Tab.LoadError := '';
    Tab.LoadQueued := False;
    FTabs[ATabIndex] := Tab;
    SeedSharedRead(ATabIndex, Path);
    if ATabIndex = FActiveTabIndex then
      UpdateLoadChrome;
    Exit;
  end;
  if Tab.LoadThread <> nil then
  begin
    { Сверять с путём ПОТОКА, не Tab.Path: Navigate уже подменяет Path. }
    if SameDirHistoryPath(Tab.LoadPath, Path) then
    begin
      if IsRecycleBinPath(Path) and GStartupRecycleWatch then
      begin
        AccountStartupRecycle(ATabIndex, Tab.LoadThread);
        Exit;
      end;
      if Remote then
      begin
        if ATabIndex = FActiveTabIndex then
        begin
          Tab.Loading := True;
          Tab.WaitShared := False;
          FTabs[ATabIndex] := Tab;
          UpdateLoadChrome;
        end;
        Exit;
      end;
      if FKeepLiveNext then
      begin
        Tab.KeepLive := True;
        FKeepLiveNext := False;
      end;
      Tab.RefreshPending := True;
      Tab.PendingHoldScroll := Tab.HoldScroll;
      if ASelectPath <> '' then
        Tab.PendingSelect := ASelectPath;
      Tab.PendingKeepSel := Tab.PendingKeepSel or AKeepSelection;
      if IsRecycleBinPath(Path) and not AKeepSelection then
      begin
        Tab.PendingKeepSel := False;
        if Assigned(Tab.SelectedIndices) then
          Tab.SelectedIndices.Clear;
      end;
      FTabs[ATabIndex] := Tab;
      Exit;
    end;
    AbandonTabLoad(ATabIndex);
    Tab := FTabs[ATabIndex];
  end;
  if (ActiveLoadCount >= 3) and (Tab.LoadThread = nil) then
  begin
    Tab.KeepLive := Tab.KeepLive or FKeepLiveNext;
    FKeepLiveNext := False;
    Tab.Loading := Remote or IsRecycleBinPath(Path);
    Tab.LoadQueued := True;
    Tab.QueuedKeep := AKeepSelection;
    if IsRecycleBinPath(Path) and not AKeepSelection and
       Assigned(Tab.SelectedIndices) then
      Tab.SelectedIndices.Clear;
    Tab.LoadError := '';
    Tab.Offline := False;
    FTabs[ATabIndex] := Tab;
    if IsRecycleBinPath(Path) then
      AccountStartupRecycle(ATabIndex, nil);
    if Remote or IsRecycleBinPath(Path) then
      UpdateLoadChrome;
    Exit;
  end;

  KeepSel := AKeepSelection;
  HistClear := FHistoryClearSel;
  FHistoryClearSel := False;

  Inc(Tab.LoadGen);
  Tab.Loading := Remote or IsRecycleBinPath(Path);
  Tab.LoadQueued := False;
  Tab.LoadError := '';
  Tab.Offline := False;
  Tab.WaitShared := False;
  Tab.KeepLive := Tab.KeepLive or FKeepLiveNext;
  FKeepLiveNext := False;
  Tab.Partial := False;
  Tab.LoadTick := GetTickCount;
  if Assigned(Tab.Entries) then
    Tab.LoadSeen := Tab.Entries.Count
  else
    Tab.LoadSeen := 0;
  Tab.LoadSeenWatch := Tab.LoadSeen;
  Tab.LoadPath := Path;
  Tab.RefreshPending := False;
  Gen := Tab.LoadGen;
  TabIdx := ATabIndex;
  FTabs[ATabIndex] := Tab;
  if IsRecycleBinPath(Path) then
  begin
    Tab := FTabs[ATabIndex];
    if Assigned(Tab.Entries) then
      Tab.Entries.Clear;
    Tab.Loaded := False;
    Tab.LoadSeen := 0;
    if not KeepSel and Assigned(Tab.SelectedIndices) then
      Tab.SelectedIndices.Clear;
    FTabs[ATabIndex] := Tab;
    if ATabIndex = FActiveTabIndex then
    begin
      UpdateStatusText;
      RebuildContent;
    end;
  end;
  if Remote or IsRecycleBinPath(Path) then
    UpdateLoadChrome;

  CapturedPaths := TStringList.Create;
  CapturedPaths.CaseSensitive := False;
  if KeepSel and Assigned(FKeepSelPaths) then
    CapturedPaths.Assign(FKeepSelPaths);
  CapturedFocus := FKeepSelFocus;
  Branch := Tab.BranchView and SameDirHistoryPath(Tab.Path, Path);

  Thr := nil;
  Thr := TDirLoadThread.Create(Path,
    procedure(List: uFileModel.TFileEntryList)
    var
      Applied: Boolean;
      Cur: TFileTab;
      Idx: Integer;
    begin
      Applied := False;
      try
      try
        if FDestroying or (csDestroying in ComponentState) then
        begin
          if Assigned(List) then
            List.Free;
          Exit;
        end;
        Idx := IndexOfLoadThread(Thr);
        if Idx < 0 then
          Idx := IndexOfLoadGen(Gen, Path);
        if Idx < 0 then
        begin
          if Assigned(List) then
            List.Free;
          PumpLoadQueue;
          Exit;
        end;
        TabIdx := Idx;
        Cur := FTabs[TabIdx];
        if (Cur.LoadGen <> Gen) or not SameDirHistoryPath(Cur.Path, Path) then
        begin
          if Assigned(List) then
            List.Free;
          Exit;
        end;
        if List = nil then
        begin
          Cur.LoadThread := nil;
          Cur.Loading := False;
          if Remote and (TabIdx <> FActiveTabIndex) and (Cur.Offline or Cur.Partial) then
          begin
            FTabs[TabIdx] := Cur;
            HoldInactiveRemote(TabIdx);
            UpdateLoadChrome;
            PumpLoadQueue;
            Exit;
          end;
          if Remote or IsRecycleBinPath(Path) then
          begin
            Cur.Partial := False;
            Cur.Offline := False;
            Cur.LoadError := '';
            if Assigned(Cur.Entries) and (Cur.Entries.Count > 0) then
              SortEntries(Cur.Entries, Cur.SortField, Cur.SortAsc);
          end;
          FTabs[TabIdx] := Cur;
          if IsRecycleBinPath(Path) and not KeepSel then
          begin
            Cur := FTabs[TabIdx];
            if Assigned(Cur.SelectedIndices) then
              Cur.SelectedIndices.Clear;
            FTabs[TabIdx] := Cur;
          end;
          if (Remote or IsRecycleBinPath(Path)) and (TabIdx = FActiveTabIndex) then
          begin
            if IsRecycleBinPath(Path) and Assigned(Cur.Entries) then
            begin
              if KeepSel then
                RestoreTabSelection(TabIdx, Cur.Entries, CapturedPaths, CapturedFocus, True)
              else if ASelectPath <> '' then
                ApplyCursorAfterLoad(Cur.Entries, ASelectPath, False);
            end;
            PlayFolderAnim;
            UpdateStatusText;
            RebuildContent;
            UpdateLoadChrome;
            if IsRecycleBinPath(Path) then
              RefreshThumbs;
          end
          else if (TabIdx = FActiveTabIndex) and OrdinaryAnimPath(Path) then
            DropFolderHold;
          { nil не замінює список. Корзина чекає виходу потоку: shell ще в finally.
            Мережа вже віддала останній chunk. Без сигналу права панель після
            старту лишається з відкладеним читанням. }
          ContinueAfterLoad(TabIdx);
          if (TabIdx = FActiveTabIndex) and not StartupRecycleHolds and
             (TabIdx < FTabs.Count) and FTabs[TabIdx].Loaded and
             not FTabs[TabIdx].Loading and
             ((IsRecycleBinPath(Path) and Thr.Finished) or
              (Remote and not IsRecycleBinPath(Path))) then
            SignalListReady;
          Exit;
        end;

        Cur.LoadThread := nil;
        Cur.Loading := False;
        Cur.LoadError := '';
        Cur.LoadPath := '';
        Cur.Offline := False;
        Cur.Partial := False;
        FTabs[TabIdx] := Cur;
        if Remote and Assigned(Cur.Entries) and (Cur.Entries.Count > 0) then
        begin
          AppendRemoteChunk(TabIdx, List, True);
          Applied := True;
        end
        else
        begin
          if Remote then
            SharePathChunk(TabIdx, Path, List, True, '');
          ApplyLoadedList(Path, List, ASelectPath, KeepSel, CapturedPaths, CapturedFocus, False);
        end;
        Applied := True;
        if FWatchEnabled then
          WatchTab(TabIdx);

        if HistClear and (FActiveTabIndex = TabIdx) then
        begin
          ClearSelection;
          Cur := FTabs[TabIdx];
          Cur.RefreshPending := False;
          Cur.PendingKeepSel := False;
          FTabs[TabIdx] := Cur;
        end;

        if (FPendingRenamePath <> '') and (ASelectPath <> '') and
           SameText(ExcludeTrailingPathDelimiter(FPendingRenamePath),
                    ExcludeTrailingPathDelimiter(ASelectPath)) and
           (FActiveTabIndex = TabIdx) then
        begin
          FPendingRenamePath := '';
          TThread.ForceQueue(nil,
            procedure
            begin
              if FDestroying or not Assigned(FSelectionManager) then
                Exit;
              EnsureIndexVisible(FSelectionManager.CurrentIndex);
              BeginInlineRename(FSelectionManager.CurrentIndex);
            end);
        end;
        if Remote then
          UpdateLoadChrome;
        ContinueAfterLoad(TabIdx);
      except
        if not Applied and Assigned(List) then
          List.Free;
      end;
      finally
        CapturedPaths.Free;
      end;
    end,
    procedure(AError: string)
    var
      Cur: TFileTab;
      Idx, N: Integer;
    begin
      CapturedPaths.Free;
      if FDestroying then
        Exit;
      Idx := IndexOfLoadThread(Thr);
      if Idx < 0 then
        Idx := IndexOfLoadGen(Gen, Path);
      if Idx < 0 then
      begin
        PumpLoadQueue;
        Exit;
      end;
      TabIdx := Idx;
      Cur := FTabs[TabIdx];
      Cur.LoadThread := nil;
      Cur.Loading := False;
      Cur.LoadPath := '';
      if (Cur.LoadGen = Gen) and SameDirHistoryPath(Cur.Path, Path) and
         (Remote or IsRemotePath(Path)) then
      begin
        N := 0;
        if Assigned(Cur.Entries) then
          N := Cur.Entries.Count;
        Cur.Loading := False;
        Cur.LoadQueued := False;
        Cur.RefreshPending := False;
        Cur.WaitShared := False;
        Cur.LoadError := '';
        if NetLogonPlain(AError) = L('op.noaccess') then
        begin
          var Code: Cardinal;
          if (not FLogonHold) and (TabIdx = FActiveTabIndex) and IsUncPath(Path) and
             NetLogonCodeOf(AError, Code) then
          begin
            FLogonHold := True;
            if PromptShareLogon(PanelWindow(Self), Path, Code) then
            begin
              FTabs[TabIdx] := Cur;
              StartDirLoadAt(TabIdx, Path, '', False);
              if Assigned(FOnListReady) and not FListReadyFired then
              begin
                FListReadyFired := True;
                FOnListReady(Self);
              end;
              UpdateLoadChrome;
              ContinueAfterLoad(TabIdx);
              Exit;
            end;
          end;
          Cur.LoadError := L('op.noaccess');
          Cur.Partial := True;
          Cur.Offline := False;
        end
        else if N > 0 then
        begin
          Cur.Partial := True;
          Cur.Offline := False;
        end
        else
        begin
          Cur.Partial := False;
          Cur.Offline := True;
          Cur.LoadError := L('panel.link.lost');
        end;
        FTabs[TabIdx] := Cur;
        if (TabIdx = FActiveTabIndex) and FAnimHold then
        begin
          PlayFolderAnim;
          RebuildContent;
        end;
        if TabIdx <> FActiveTabIndex then
          HoldInactiveRemote(TabIdx);
        SharePathChunk(TabIdx, Path, nil, True, AError);
      end
      else if not Remote then
      begin
        if AError = L('op.noaccess') then
        begin
          Cur.LoadError := L('op.noaccess');
          Cur.Offline := False;
          Cur.Partial := False;
          Cur.Loaded := True;
          if not Assigned(Cur.Entries) then
            Cur.Entries := uFileModel.TFileEntryList.Create
          else
            Cur.Entries.Clear;
          if Assigned(Cur.SelectedIndices) then
            Cur.SelectedIndices.Clear;
          if Assigned(Cur.Watcher) then
            Cur.Watcher.Stop;
          FTabs[TabIdx] := Cur;
          if TabIdx = FActiveTabIndex then
          begin
            if Assigned(FSelectionManager) then
              FSelectionManager.ResetState(0);
            PlayFolderAnim;
            UpdateStatusText;
            RebuildContent;
          end;
        end
        else
        begin
          Cur.LoadError := '';
          FTabs[TabIdx] := Cur;
          if UnopenedArchiveRoot(Cur, Path) then
            RevertUnopenedArchive(TabIdx, Path, AError);
          if (TabIdx = FActiveTabIndex) and OrdinaryAnimPath(Path) then
            DropFolderHold;
        end;
      end
      else
        FTabs[TabIdx] := Cur;
      if Assigned(FOnListReady) and not FListReadyFired then
      begin
        FListReadyFired := True;
        FOnListReady(Self);
      end;
      if Remote then
        UpdateLoadChrome;
      ContinueAfterLoad(TabIdx);
    end,
    FShowHiddenFiles, Branch,
    procedure(List: uFileModel.TFileEntryList; ADone: Boolean)
    var
      Idx: Integer;
    begin
      if FDestroying or (csDestroying in ComponentState) then
      begin
        if Assigned(List) then
          List.Free;
        Exit;
      end;
      Idx := IndexOfLoadGen(Gen, Path);
      if Idx < 0 then
      begin
        if Assigned(List) then
          List.Free;
        Exit;
      end;
      AppendRemoteChunk(Idx, List, ADone);
      if Remote and (Idx = FActiveTabIndex) then
        UpdateLoadChrome;
    end,
    procedure(ACount: Integer)
    var
      Idx: Integer;
    begin
      if FDestroying then
        Exit;
      Idx := IndexOfLoadGen(Gen, Path);
      if Idx < 0 then
        Exit;
      NoteRemoteProgress(Idx, ACount);
    end
  );
  Tab := FTabs[ATabIndex];
  if Remote and not TryClaimPathRead(Path, Thr) then
  begin
    TDirLoadThread(Thr).Discard := True;
    CapturedPaths.Free;
    Thr.Free;
    Tab.LoadThread := nil;
    Tab.LoadPath := '';
    Tab.Loading := ATabIndex = FActiveTabIndex;
    Tab.WaitShared := True;
    Tab.Offline := False;
    Tab.LoadError := '';
    FTabs[ATabIndex] := Tab;
    SeedSharedRead(ATabIndex, Path);
    if ATabIndex = FActiveTabIndex then
      UpdateLoadChrome;
    Exit;
  end;
  Tab.LoadThread := Thr;
  Tab.LoadPath := Path;
  Tab.Offline := False;
  Tab.WaitShared := False;
  FTabs[ATabIndex] := Tab;
  if IsRecycleBinPath(Path) then
    AccountStartupRecycle(ATabIndex, Thr);
  Thr.Start;
end;

procedure TFilePanel.RebuildContent;
var
  SB: TVertScrollBox;
  PB: TPaintBox;
  Cols: Integer;
  TileH, AvailW: Single;
  TotalCount: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  SB := CurrentScrollBox;
  PB := CurrentPaintBox;
  if (SB = nil) or (PB = nil) then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;

  if ViewMode = vmDetails then
  begin
    PB.Height := Max(TotalCount * RowHeight, SB.Height);
  end
  else
  begin
    var SlotW, PadX: Single;
    var TS: Integer;
    AvailW := Max(1, SB.Width - SCROLLBAR_RESERVE);
    GetTileLayout(AvailW, Cols, TS, TileH, SlotW, PadX);
    if TotalCount > 0 then
      PB.Height := Max(Ceil(TotalCount / Cols) * TileH, SB.Height)
    else
      PB.Height := SB.Height;
  end;
  PB.Repaint;

  UpdateChromeStackHeight;
  if Assigned(FHeaderPaint) then
    FHeaderPaint.Repaint;
  UpdateViewButtons;

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    FTabs[FActiveTabIndex].Scrollbar.UpdateThumb;
end;

function TFilePanel.PathIsAncestor(const AParent, AChild: string): Boolean;
var
  ParentPath, ChildPath: string;
begin
  ParentPath := ExcludeTrailingPathDelimiter(AParent);
  ChildPath := ExcludeTrailingPathDelimiter(AChild);
  if (ParentPath = '') or (ChildPath = '') or SameText(ParentPath, ChildPath) then
    Exit(False);
  Result := StartsText(IncludeTrailingPathDelimiter(ParentPath),
    IncludeTrailingPathDelimiter(ChildPath));
end;

procedure TFilePanel.StopPanelAnim;
begin
  FAnimPlaying := False;
  FAnimHold := False;
  FAnimCapture := False;
  if Assigned(FAnimTimer) then
    FAnimTimer.Enabled := False;
  FreeAndNil(FAnimBmp);
end;

function TFilePanel.OrdinaryAnimPath(const APath: string): Boolean;
begin
  Result := (APath <> '') and
    not IsVibeNetworkPath(APath) and
    not IsRecycleBinPath(APath) and
    not IsRemotePath(APath);
end;

function TFilePanel.AnimHoldCovers: Boolean;
var
  Tab: TFileTab;
begin
  Result := False;
  if FDestroying or FAnimCapture or not FAnimHold or FAnimPlaying then
    Exit;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  if not OrdinaryAnimPath(Tab.Path) then
    Exit;
  { Список уже у вкладці: малюємо його, навіть якщо тримання лишилось. }
  if Tab.Loaded and (Tab.LoadThread = nil) and not Tab.Loading then
    Exit;
  Result := True;
end;

procedure TFilePanel.DrawAnimHold(Canvas: TCanvas; const AView: TRectF);
var
  Src: TRectF;
begin
  if (Canvas = nil) or (AView.Width < 2) or (AView.Height < 2) then
    Exit;
  if (FAnimBmp <> nil) and (FAnimBmp.Width > 1) and (FAnimBmp.Height > 1) then
  begin
    Src := TRectF.Create(0, 0, FAnimBmp.Width, FAnimBmp.Height);
    Canvas.DrawBitmap(FAnimBmp, Src, AView, 1, False);
    Exit;
  end;
  Canvas.Font.Family := FluentFontFamily;
  Canvas.Font.Size := Max(14, Round(FListFontSize * ZoomPercent / 100));
  Canvas.Fill.Color := FColors.SubTextColor;
  Canvas.FillText(AView, '…', False, 1, [], TTextAlign.Center, TTextAlign.Center);
end;

procedure TFilePanel.DropFolderHold;
begin
  if not FAnimHold and not FAnimPlaying then
    Exit;
  StopPanelAnim;
  InvalidateView;
end;

procedure TFilePanel.NoteFolderAnim(const AOld, ANew: string);
var
  SB: TVertScrollBox;
  PB: TPaintBox;
  Bmp: TBitmap;
  W, H: Single;
  Kind: TPanelAnim;
begin
  if FDestroying then
    Exit;
  Kind := paNone;
  if Assigned(FSettings) then
    Kind := FSettings.PanelAnim;
  if Kind = paNone then
  begin
    StopPanelAnim;
    Exit;
  end;
  { Обрыв текущего кадра: в снимок попадает живой список, без наложений. }
  FAnimPlaying := False;
  if Assigned(FAnimTimer) then
    FAnimTimer.Enabled := False;
  FAnimKind := Kind;
  FAnimEnter := not PathIsAncestor(ANew, AOld);
  if VisualCount > 0 then
  begin
    SB := CurrentScrollBox;
    PB := CurrentPaintBox;
    W := 0;
    H := 0;
    if Assigned(SB) then
    begin
      W := SB.Width;
      H := SB.Height;
    end;
    if (PB = nil) or (W < 2) or (H < 2) then
      FAnimHold := FAnimBmp <> nil
    else
    begin
      Bmp := nil;
      FAnimCapture := True;
      try
        try
          Bmp := TBitmap.Create(Max(1, Round(W)), Max(1, Round(H)));
          PaintBoxPaint(PB, Bmp.Canvas);
        except
          FreeAndNil(Bmp);
        end;
      finally
        FAnimCapture := False;
      end;
      if Bmp <> nil then
      begin
        FreeAndNil(FAnimBmp);
        FAnimBmp := Bmp;
      end;
      FAnimHold := FAnimBmp <> nil;
    end;
  end
  else if FAnimBmp = nil then
    FAnimHold := False
  else
    FAnimHold := True;
  { Звичайний шлях тримає кадр і без знімка: інакше на екрані порожні Entries. }
  if OrdinaryAnimPath(ANew) then
    FAnimHold := True;
end;

procedure TFilePanel.PlayFolderAnim;
begin
  if not FAnimHold then
    Exit;
  if OrdinaryAnimPath(GetCurrentPathImpl) and
     ((FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) or
      not FTabs[FActiveTabIndex].Loaded) then
    Exit;
  FAnimHold := False;
  if FDestroying or (FAnimBmp = nil) or (FAnimKind = paNone) or
     not Assigned(FAnimTimer) then
  begin
    StopPanelAnim;
    Exit;
  end;
  FAnimPlaying := True;
  FAnimTick := GetTickCount;
  FAnimTimer.Enabled := True;
end;

function TFilePanel.AnimProgress: Single;
var
  Dur, Elapsed: Cardinal;
  T: Single;
begin
  if FAnimKind in [paShift, paScale] then
    Dur := 140
  else
    Dur := 120;
  Elapsed := GetTickCount - FAnimTick;
  if Elapsed >= Dur then
    Exit(1);
  T := Elapsed / Dur;
  Result := T * T * (3 - 2 * T);
end;

procedure TFilePanel.DrawFolderAnimOverlay(Canvas: TCanvas; VPos, ViewH, W, AProgress: Single);
var
  Op, SX, DW, DH, DX, DY, Shift: Single;
  Src, Dst: TRectF;
begin
  if (Canvas = nil) or (FAnimBmp = nil) or (FAnimBmp.Width < 1) or (FAnimBmp.Height < 1) then
    Exit;
  if AProgress < 0 then
    AProgress := 0
  else if AProgress > 1 then
    AProgress := 1;
  Src := TRectF.Create(0, 0, FAnimBmp.Width, FAnimBmp.Height);
  Dst := TRectF.Create(0, VPos, W, VPos + ViewH);
  Op := 1;
  case FAnimKind of
    paFade, paRise:
      Op := 1 - AProgress;
    paShift:
      begin
        if FAnimEnter then
          Shift := -AProgress * W
        else
          Shift := AProgress * W;
        Dst.Left := Dst.Left + Shift;
        Dst.Right := Dst.Right + Shift;
      end;
    paScale:
      begin
        Op := 1 - AProgress;
        SX := 1 - 0.06 * AProgress;
        DW := W * SX;
        DH := ViewH * SX;
        DX := (W - DW) * 0.5;
        DY := VPos + (ViewH - DH) * 0.5;
        Dst := TRectF.Create(DX, DY, DX + DW, DY + DH);
      end;
  else
    Exit;
  end;
  if Op <= 0.001 then
    Exit;
  Canvas.DrawBitmap(FAnimBmp, Src, Dst, Op, False);
end;

procedure TFilePanel.AnimTimerTick(Sender: TObject);
var
  Dur, Elapsed: Cardinal;
  PB: TPaintBox;
begin
  if FDestroying or not FAnimPlaying then
  begin
    if Assigned(FAnimTimer) then
      FAnimTimer.Enabled := False;
    Exit;
  end;
  if FAnimKind in [paShift, paScale] then
    Dur := 140
  else
    Dur := 120;
  Elapsed := GetTickCount - FAnimTick;
  PB := CurrentPaintBox;
  if Elapsed >= Dur then
  begin
    StopPanelAnim;
    if Assigned(PB) then
      PB.Repaint;
    Exit;
  end;
  if Assigned(PB) then
    PB.Repaint;
end;

procedure TFilePanel.StopWheelGlide;
begin
  FWheelVel := 0;
  if Assigned(FWheelTimer) then
    FWheelTimer.Enabled := False;
end;

function TFilePanel.WheelGlideHeld: Boolean;
begin
  Result := FBandActive or FMarkActive or GFileDrag.Active or
    (Assigned(FSelectionManager) and FSelectionManager.IsDragging);
end;

procedure TFilePanel.WheelTimerTick(Sender: TObject);
var
  SB: TVertScrollBox;
  MaxY, Y: Single;
  Arrived: Boolean;

  function Approach(var AValue: Single; const ATarget: Single): Boolean;
  begin
    AValue := AValue + (ATarget - AValue) * WHEEL_APPROACH;
    if Abs(ATarget - AValue) < 0.5 then
    begin
      AValue := ATarget;
      Result := True;
    end
    else
      Result := False;
  end;

begin
  SB := CurrentScrollBox;
  if FDestroying or (SB = nil) or not Assigned(FWheelTimer) or WheelGlideHeld then
  begin
    StopWheelGlide;
    Exit;
  end;
  MaxY := SB.ContentBounds.Height - SB.Height;
  if MaxY < 1 then
  begin
    StopWheelGlide;
    Exit;
  end;
  FWheelVel := FWheelVel * WHEEL_FRICTION;
  if Abs(FWheelVel) < 0.12 then
    FWheelVel := 0;
  FWheelTarget := FWheelTarget + FWheelVel;
  if FWheelTarget > MaxY then
  begin
    FWheelTarget := MaxY;
    FWheelVel := 0;
  end
  else if FWheelTarget < 0 then
  begin
    FWheelTarget := 0;
    FWheelVel := 0;
  end;
  Y := SB.ViewportPosition.Y;
  Arrived := Approach(Y, FWheelTarget);
  if Abs(SB.ViewportPosition.Y - Y) >= 0.05 then
  begin
    FWheelApplying := True;
    try
      SB.ViewportPosition := TPointF.Create(SB.ViewportPosition.X, Y);
    finally
      FWheelApplying := False;
    end;
  end;
  if Arrived and (FWheelVel = 0) then
    FWheelTimer.Enabled := False;
end;

procedure TFilePanel.PaintBoxPaint(Sender: TObject; Canvas: TCanvas);
var
  I, StartIdx, EndIdx: Integer;
  RH, TS, Cols: Integer;
  VPos, ViewH, W, AnimT: Single;
  SavedMx: TMatrix;
  SB: TVertScrollBox;
  Entry: TFileEntry;
  IsSelected, IsCursor: Boolean;
  R: TRectF;
  HasParent: Boolean;
  ActualIndex: Integer;
  TotalCount: Integer;
  EffectiveRight: Single;
  Entries: uFileModel.TFileEntryList;
  SelectedIndicesRef: TList<Integer>;

  function RowIsHead(AVisual: Integer): Boolean;
  var
    Actual: Integer;
  begin
    Result := False;
    if HasParent and (AVisual = 0) then
      Exit;
    if not Assigned(Entries) or not VisualToActual(AVisual, Actual) then
      Exit;
    if (Actual < 0) or (Actual >= Entries.Count) then
      Exit;
    Result := SameText(Entries[Actual].IconKey, '#nethead');
  end;

  procedure ForceHead(AVisual: Integer; var ASelected, ACursor: Boolean);
  begin
    if RowIsHead(AVisual) then
    begin
      ASelected := False;
      ACursor := False;
    end;
  end;

  procedure PaintHeadBand(const AR: TRectF; ARadius: Single; AVisual: Integer;
    var AColor: TAlphaColor);
  begin
    if not RowIsHead(AVisual) then
      Exit;
    Canvas.Fill.Color := FColors.ItemHover;
    Canvas.FillRect(AR, ARadius, ARadius, AllCorners, AbsoluteOpacity);
    AColor := FColors.TextColor;
  end;

begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  if AnimHoldCovers then
  begin
    VPos := SB.ViewportPosition.Y;
    ViewH := SB.Height;
    W := SB.Width;
    Canvas.BeginScene;
    try
      Canvas.Fill.Color := FColors.PanelBackground;
      Canvas.FillRect(TRectF.Create(0, VPos, W, VPos + ViewH), 0, 0, [], AbsoluteOpacity);
      DrawAnimHold(Canvas, TRectF.Create(0, VPos, W, VPos + ViewH));
    finally
      Canvas.EndScene;
    end;
    Exit;
  end;

  Entries := GetCurrentEntries;
  SelectedIndicesRef := GetCurrentSelectedIndices;
  if not Assigned(Entries) or not Assigned(SelectedIndicesRef) then Exit;

  VPos := SB.ViewportPosition.Y;
  ViewH := SB.Height;
  W := SB.Width;
  HasParent := HasParentDirectory;
  TotalCount := VisualCount;

  EffectiveRight := W - SCROLLBAR_RESERVE;

  FParentRetryRect := TRectF.Empty;
  AnimT := 0;
  SavedMx := TMatrix.Identity;
  Canvas.BeginScene;
  try
    SavedMx := Canvas.Matrix;
    if FAnimCapture then
      Canvas.SetMatrix(TMatrix.CreateTranslation(0, -VPos) * SavedMx)
    else if FAnimPlaying and (FAnimBmp <> nil) then
    begin
      AnimT := AnimProgress;
      case FAnimKind of
        paShift:
          if FAnimEnter then
            Canvas.SetMatrix(TMatrix.CreateTranslation((1 - AnimT) * W, 0) * SavedMx)
          else
            Canvas.SetMatrix(TMatrix.CreateTranslation(-(1 - AnimT) * W, 0) * SavedMx);
        paRise:
          Canvas.SetMatrix(TMatrix.CreateTranslation(0, (1 - AnimT) * 14) * SavedMx);
        paNone, paFade, paScale: ;
      end;
    end;
    Canvas.Fill.Color := FColors.PanelBackground;
    Canvas.FillRect(TRectF.Create(0, VPos, W, VPos + ViewH), 0, 0, [], AbsoluteOpacity);
    Canvas.Font.Family := FluentFontFamily;
    Canvas.Font.Size := Max(11, Round(FListFontSize * ZoomPercent / 100));
    Canvas.Font.Style := [];

    if ViewMode = vmDetails then
    begin
      RH := RowHeight;
      if RH <= 0 then Exit;
      StartIdx := Max(0, Floor(VPos / RH));
      EndIdx := Min(TotalCount - 1, Ceil((VPos + ViewH) / RH));

      var DetailsIconSize := Round(22 * ZoomPercent / 100);
      if DetailsIconSize > RH - 8 then
        DetailsIconSize := Max(14, RH - 4);
      var NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single;
      GetColumnBounds(W, NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR);
      var LineH := RH * 0.5;
      if FColTwoLine then
        DetailsIconSize := Min(DetailsIconSize, Max(14, Round(LineH - 4)));
      var TextLeft := 14 + DetailsIconSize + 16;
      NameL := Max(NameL, 6 + TextLeft);
      var Fs := DetailsFontSize;
      var MetaFs := Max(10, Round(Fs * 0.9));

      for I := StartIdx to EndIdx do
      begin
        IsSelected := SelectedIndicesRef.Contains(I);
        IsCursor := FActive and (I = FSelectionManager.CurrentIndex);
        R := TRectF.Create(6, I * RH + 1, EffectiveRight + 4, (I + 1) * RH - 2);

        var ItemTextColor: TAlphaColor;
        ForceHead(I, IsSelected, IsCursor);
        PaintItemChrome(Canvas, R, 5, IsSelected, IsCursor, I, ItemTextColor);
        PaintHeadBand(R, 5, I, ItemTextColor);
        Canvas.Fill.Color := ItemTextColor;
        Canvas.Font.Size := Fs;

        var IconTop := R.Top + (RH - DetailsIconSize) / 2;
        if FColTwoLine then
          IconTop := R.Top + (LineH - DetailsIconSize) / 2;

        if HasParent and (I = 0) then
        begin
          var IconRect := TRectF.Create(R.Left + 6, IconTop, R.Left + 6 + DetailsIconSize, IconTop + DetailsIconSize);
          Canvas.Font.Family := FluentIconFamily;
          Canvas.FillText(IconRect, '', False, 1, [], TTextAlign.Center, TTextAlign.Center);
          Canvas.Font.Family := FluentFontFamily;
          var NameRight := NameR;
          if FColTwoLine then
            NameRight := EffectiveRight - 10;
          var StL, StR: Single;
          var St, Retry: string;
          var ShowRetry: Boolean;
          ParentRemoteBits(St, Retry, ShowRetry);
          StR := EffectiveRight - 8;
          if (St <> '') or ShowRetry then
          begin
            var StatusTop := R.Top;
            var StatusBot := R.Bottom;
            if FColTwoLine then
            begin
              StatusTop := R.Top + LineH;
              StatusBot := R.Bottom;
            end;
            StL := StR - 140;
            if StL < NameL + 24 then
              StL := NameL + 24;
            NameRight := StL - 6;
            Canvas.Font.Size := MetaFs;
            DrawTrimmedText(Canvas, TRectF.Create(StL, StatusTop, StR, StatusBot),
              St, FColors.SubTextColor, 1, TTextAlign.Leading, MetaFs);
            if ShowRetry then
            begin
              var Tw := Canvas.TextWidth(St);
              var Rx := StL + Tw;
              if Rx < StL then
                Rx := StL;
              DrawTrimmedText(Canvas, TRectF.Create(Rx, StatusTop, StR, StatusBot),
                Retry, FColors.SelectionColor, 1, TTextAlign.Leading, MetaFs);
              FParentRetryRect := TRectF.Create(Rx, StatusTop, StR, StatusBot);
            end;
          end;
          if FColTwoLine then
            DrawTrimmedText(Canvas, TRectF.Create(NameL, R.Top, NameRight, R.Top + LineH),
              '..', ItemTextColor, 1, TTextAlign.Leading, Fs)
          else
            DrawTrimmedText(Canvas, TRectF.Create(NameL, R.Top, NameRight, R.Bottom),
              '..', ItemTextColor, 1, TTextAlign.Leading, Fs);
          Continue;
        end;

        if not VisualToActual(I, ActualIndex) then
          Continue;

        Entry := Entries[ActualIndex];
        var RowOp := EntryRowOpacity(Entry);
        var TypeText := Entry.DisplayType;
        if Entry.Origin <> '' then
          TypeText := Entry.Origin;

        var IconRect := TRectF.Create(R.Left + 14, IconTop, R.Left + 14 + DetailsIconSize, IconTop + DetailsIconSize);
        DrawEntryIcon(Canvas, Entry, IconRect, RowOp);

        if SameText(Entry.IconKey, '#nethead') then
        begin
          DrawTrimmedText(Canvas, TRectF.Create(NameL, R.Top, EffectiveRight - 8, R.Bottom),
            Entry.DisplayName, ItemTextColor, RowOp, TTextAlign.Leading, Fs,
            TTextTrimming.None);
          Continue;
        end;

        if FColTwoLine then
        begin
          DrawTrimmedText(Canvas, TRectF.Create(NameL, R.Top, EffectiveRight - 8, R.Top + LineH),
            Entry.DisplayName, ItemTextColor, RowOp, TTextAlign.Leading, Fs);
          var MetaTop := R.Top + LineH;
          Canvas.Fill.Color := FColors.SubTextColor;
          if TypeR - TypeL > 4 then
            DrawTrimmedText(Canvas, TRectF.Create(TypeL, MetaTop, TypeR, R.Bottom),
              TypeText, FColors.SubTextColor, RowOp, TTextAlign.Leading, MetaFs);
          if SizeR - SizeL > 4 then
            DrawTrimmedText(Canvas, TRectF.Create(SizeL, MetaTop, SizeR, R.Bottom),
              EntrySizeText(Entry), FColors.SubTextColor, RowOp, TTextAlign.Trailing, MetaFs);
          if (FColDateMode <> dcmHidden) and (DateR - DateL > 4) then
            DrawTrimmedText(Canvas, TRectF.Create(DateL, MetaTop, DateR, R.Bottom),
              FormatRowDate(Entry), FColors.SubTextColor, RowOp, TTextAlign.Trailing, MetaFs);
        end
        else
        begin
          DrawTrimmedText(Canvas, TRectF.Create(NameL, R.Top, NameR, R.Bottom),
            Entry.DisplayName, ItemTextColor, RowOp, TTextAlign.Leading, Fs);
          if IsCursor and not IsSelected then
            Canvas.Fill.Color := FColors.OnAccentTextColor
          else
            Canvas.Fill.Color := FColors.SubTextColor;
          if FColShowType then
            DrawTrimmedText(Canvas, TRectF.Create(TypeL, R.Top, TypeR, R.Bottom),
              TypeText, Canvas.Fill.Color, RowOp, TTextAlign.Leading, MetaFs);
          if FColShowSize then
          begin
            var SizeAlign := TTextAlign.Trailing;
            if FColNetMode = 1 then
              SizeAlign := TTextAlign.Leading;
            DrawTrimmedText(Canvas, TRectF.Create(SizeL, R.Top, SizeR, R.Bottom),
              EntrySizeText(Entry), Canvas.Fill.Color, RowOp, SizeAlign, MetaFs);
          end;
          if FColDateMode <> dcmHidden then
            DrawTrimmedText(Canvas, TRectF.Create(DateL, R.Top, DateR, R.Bottom),
              FormatRowDate(Entry), Canvas.Fill.Color, RowOp, TTextAlign.Trailing, MetaFs);
        end;
        Canvas.Font.Size := Fs;
      end;
    end
    else
    begin
      var TileH, SlotW, PadX: Single;
      GetTileLayout(Max(1, EffectiveRight), Cols, TS, TileH, SlotW, PadX);
      if Cols <= 0 then Cols := 1;
      Canvas.Font.Size := 12;

      RecalcColLayout(W);
      StartIdx := Max(0, Floor(VPos / TileH) * Cols);
      EndIdx := Min(TotalCount - 1, Ceil((VPos + ViewH) / TileH) * Cols + Cols);

      for I := StartIdx to EndIdx do
      begin
        IsSelected := SelectedIndicesRef.Contains(I);
        IsCursor := FActive and (I = FSelectionManager.CurrentIndex);
        var Col := I mod Cols;
        var RowIdx := I div Cols;
        var X := Col * SlotW + PadX;
        var Y := RowIdx * TileH;

        R := TRectF.Create(X, Y, X + TS, Y + TS + TILE_TEXT_ZONE);

        var ItemTextColor: TAlphaColor;
        ForceHead(I, IsSelected, IsCursor);
        PaintItemChrome(Canvas, R, 8, IsSelected, IsCursor, I, ItemTextColor);
        PaintHeadBand(R, 8, I, ItemTextColor);
        Canvas.Fill.Color := ItemTextColor;

        if HasParent and (I = 0) then
        begin
          var ThumbRect := TRectF.Create(R.Left + 6, R.Top + 6, R.Right - 6, R.Top + TS - 6);
          Canvas.Font.Family := FluentIconFamily;
          Canvas.FillText(ThumbRect, '', False, 1, [], TTextAlign.Center, TTextAlign.Center);
          Canvas.Font.Family := 'Segoe UI';
          var Line1Rect := TRectF.Create(R.Left + 6, R.Top + TS, R.Right - 6, R.Bottom - 4);
          var St, Retry: string;
          var ShowRetry: Boolean;
          ParentRemoteBits(St, Retry, ShowRetry);
          if ShowRetry then
          begin
            Canvas.FillText(Line1Rect, '..  ' + St + Retry, False, 1, [],
              TTextAlign.Center, TTextAlign.Center);
            FParentRetryRect := Line1Rect;
          end
          else if St <> '' then
            Canvas.FillText(Line1Rect, '..  ' + St, False, 1, [],
              TTextAlign.Center, TTextAlign.Center)
          else
            Canvas.FillText(Line1Rect, '..', False, 1, [], TTextAlign.Center, TTextAlign.Center);
          Continue;
        end;

        if not VisualToActual(I, ActualIndex) then
          Continue;

        Entry := Entries[ActualIndex];
        var RowOp := EntryRowOpacity(Entry);

        var ThumbRect := TRectF.Create(R.Left + 6, R.Top + 6, R.Right - 6, R.Top + TS - 6);
        var HasDrawn := False;
        var Thumb: FMX.Graphics.TBitmap;
        var WavePeaks: TArray<Single>;

        if IsCursor and Assigned(GlobalThumbCache) and
           GlobalThumbCache.TryGetPeaks(EntryViewPath(Entry), WavePeaks) then
        begin
          var Side := Min(ThumbRect.Width, ThumbRect.Height);
          var OriginX := ThumbRect.Left + (ThumbRect.Width - Side) / 2;
          var OriginY := ThumbRect.Top + (ThumbRect.Height - Side) / 2;
          var PeakN := Length(WavePeaks);
          var Slot := Side / PeakN;
          var Gap := Slot * 0.28;
          var BarW := Slot - Gap;
          var MaxH := Side * 0.72;
          var MinH := Side * (2 / 256);
          var PeakI: Integer;
          if BarW < 0.6 then
            BarW := 0.6;
          if MinH < 0.75 then
            MinH := 0.75;
          Canvas.Fill.Kind := TBrushKind.Solid;
          Canvas.Fill.Color := ItemTextColor;
          for PeakI := 0 to PeakN - 1 do
          begin
            var BarH := WavePeaks[PeakI] * MaxH;
            if BarH < MinH then
              BarH := MinH;
            var BarX := OriginX + PeakI * Slot + Gap * 0.5;
            var BarY := OriginY + (Side - BarH) * 0.5;
            Canvas.FillRect(TRectF.Create(BarX, BarY, BarX + BarW, BarY + BarH),
              0, 0, [], RowOp);
          end;
          HasDrawn := True;
        end;

        if (not HasDrawn) and Assigned(GlobalThumbCache) and
           GlobalThumbCache.TryGet(EntryViewPath(Entry), Thumb) and Assigned(Thumb) then
        begin
          var TargetW := ThumbRect.Width;
          var TargetH := ThumbRect.Height;
          var ImgW := Thumb.Width;
          var ImgH := Thumb.Height;

          if (ImgW > 0) and (ImgH > 0) then
          begin
            var Scale := Min(TargetW / ImgW, TargetH / ImgH);
            var DrawW := ImgW * Scale;
            var DrawH := ImgH * Scale;
            var DrawX := ThumbRect.Left + (TargetW - DrawW) / 2;
            var DrawY := ThumbRect.Top + (TargetH - DrawH) / 2;
            var FittedRect := TRectF.Create(DrawX, DrawY, DrawX + DrawW, DrawY + DrawH);

            Canvas.DrawBitmap(Thumb, Thumb.Bounds, FittedRect, RowOp, False);
          end
          else
            Canvas.DrawBitmap(Thumb, Thumb.Bounds, ThumbRect, RowOp, False);

          HasDrawn := True;
        end;

        if not HasDrawn then
        begin
          var IconSide := Min(ThumbRect.Width, ThumbRect.Height) * 0.72;
          if IconSide < 32 then
            IconSide := 32;
          var IconDrawRect := TRectF.Create(
            ThumbRect.Left + (ThumbRect.Width - IconSide) / 2,
            ThumbRect.Top + (ThumbRect.Height - IconSide) / 2,
            ThumbRect.Left + (ThumbRect.Width - IconSide) / 2 + IconSide,
            ThumbRect.Top + (ThumbRect.Height - IconSide) / 2 + IconSide
          );
          DrawEntryIcon(Canvas, Entry, IconDrawRect, RowOp);
        end;

        if SameText(Entry.IconKey, '#nethead') then
        begin
          DrawTrimmedText(Canvas,
            TRectF.Create(R.Left + 6, R.Top + TS, R.Right - 6, R.Bottom - 4),
            Entry.DisplayName, ItemTextColor, RowOp, TTextAlign.Leading, 12,
            TTextTrimming.None);
          Continue;
        end;

        var ExtStr: string;
        if IsRecycleBinPath(GetCurrentPathImpl) then
          ExtStr := Entry.DisplayType
        else if Entry.IsDirectory then
          ExtStr := ''
        else
          ExtStr := Entry.DisplayType;

        var ExtWidth := Canvas.TextWidth(ExtStr);
        var NameRect := TRectF.Create(R.Left + 6, R.Top + TS, R.Right - 6 - ExtWidth - 10, R.Top + TS + 20);
        DrawTrimmedText(Canvas, NameRect, Entry.DisplayName, ItemTextColor, RowOp,
          TTextAlign.Leading, 12);

        var ExtRect := TRectF.Create(R.Right - 6 - ExtWidth, R.Top + TS, R.Right - 6, R.Top + TS + 20);
        Canvas.FillText(ExtRect, ExtStr, False, RowOp, [], TTextAlign.Trailing, TTextAlign.Center);

        if IsCursor and not IsSelected then
          Canvas.Fill.Color := FColors.OnAccentTextColor
        else
          Canvas.Fill.Color := FColors.SubTextColor;
        var SizeStr := EntrySizeText(Entry);
        if FColNetMode = 1 then
          SizeStr := Trim(Entry.DisplayType + '  ' + Entry.DisplaySize + '  ' +
            Entry.DisplayDate)
        else if (FColNetMode = 2) and (Entry.DisplayType <> '') then
          SizeStr := Entry.DisplayType
        else if (SizeStr = '') and Entry.IsDirectory then
          SizeStr := L('model.folder');

        var ExtraStr := '';
        if (not Entry.IsDirectory) and Assigned(GlobalMetaCache) and
           not IsRemotePath(Entry.FullPath) then
        begin
          if not GlobalMetaCache.TryGet(Entry.FullPath, ExtraStr) then
          begin
            GlobalMetaCache.RequestAsync(Entry.FullPath);
            if Assigned(FThumbTimer) and not FDestroying then
              FThumbTimer.Enabled := True;
          end;
        end;
        var ExtraW: Single := 0;
        if ExtraStr <> '' then
          ExtraW := Canvas.TextWidth(ExtraStr) + 8;
        var Line2Rect := TRectF.Create(R.Left + 6, R.Top + TS + 20, R.Right - 6 - ExtraW, R.Bottom - 4);
        DrawTrimmedText(Canvas, Line2Rect, SizeStr, Canvas.Fill.Color, RowOp,
          TTextAlign.Leading, 12);
        if ExtraStr <> '' then
        begin
          var ExtraRect := TRectF.Create(R.Right - 6 - ExtraW + 4, R.Top + TS + 20, R.Right - 6, R.Bottom - 4);
          Canvas.FillText(ExtraRect, ExtraStr, False, RowOp, [], TTextAlign.Trailing, TTextAlign.Center);
        end;
      end;
    end;
    if FBandActive then
    begin
      var Band := TRectF.Create(
        Min(FBandAnchor.X, FBandCurrent.X), Min(FBandAnchor.Y, FBandCurrent.Y),
        Max(FBandAnchor.X, FBandCurrent.X), Max(FBandAnchor.Y, FBandCurrent.Y));
      var Clip := TRectF.Create(0, VPos, EffectiveRight, VPos + ViewH);
      var DrawR: TRectF;
      DrawR.Left := Max(Band.Left, Clip.Left);
      DrawR.Top := Max(Band.Top, Clip.Top);
      DrawR.Right := Min(Band.Right, Clip.Right);
      DrawR.Bottom := Min(Band.Bottom, Clip.Bottom);
      if DrawR.Width < 1 then
        DrawR.Right := DrawR.Left + 1;
      if DrawR.Height < 1 then
        DrawR.Bottom := DrawR.Top + 1;
      DrawR.Right := Min(DrawR.Right, Clip.Right);
      DrawR.Bottom := Min(DrawR.Bottom, Clip.Bottom);
      if (DrawR.Left < DrawR.Right) and (DrawR.Top < DrawR.Bottom) then
      begin
        Canvas.Fill.Kind := TBrushKind.Solid;
        Canvas.Fill.Color := ThemeAdjustAlpha(FColors.SelectionColor, $28);
        Canvas.FillRect(DrawR, 0, 0, [], 1);
        Canvas.Stroke.Kind := TBrushKind.Solid;
        Canvas.Stroke.Color := ThemeAdjustAlpha(FColors.SelectionColor, $A0);
        Canvas.Stroke.Thickness := 1;
        Canvas.Stroke.Dash := TStrokeDash.Solid;
        Canvas.DrawRect(DrawR, 0, 0, [], 1);
      end;
    end;
    if Assigned(FThumbTimer) and not FDestroying and
       ((Assigned(GlobalIconCache) and GlobalIconCache.HasWork) or
        (Assigned(GlobalFolderSizes) and GlobalFolderSizes.HasWork)) then
      FThumbTimer.Enabled := True;
  finally
    if FAnimPlaying and (FAnimBmp <> nil) and not FAnimCapture then
    begin
      Canvas.SetMatrix(SavedMx);
      DrawFolderAnimOverlay(Canvas, VPos, ViewH, W, AnimT);
    end
    else
      Canvas.SetMatrix(SavedMx);
    Canvas.EndScene;
  end;
end;


procedure TFilePanel.PaintBoxMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  ClickedIdx: Integer;
  Entries: uFileModel.TFileEntryList;
  TotalCount: Integer;
  OnParent: Boolean;
  JustActivated: Boolean;
begin
  JustActivated := WindowJustActivated;
  FSawClickSinceActivate := True;
  if not GFileDrag.Active then
    FDragFromInactive := False;
  var SB := CurrentScrollBox;
  if SB = nil then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  CancelPathEdit;
  if Assigned(FOnActivate) then
    FOnActivate(Self);
  if CanFocus then
    SetFocus;

  ClickedIdx := GetIndexAt(X, Y);
  TotalCount := VisualCount;
  { Клік по файлу гасить вибіг коліщатка, щоб рядок лишився під курсором. }
  if (ClickedIdx >= 0) and (ClickedIdx < TotalCount) then
    StopWheelGlide;
  if NetHeadRow(ClickedIdx) then
  begin
    if (Button = TMouseButton.mbRight) and NetRecentHead(ClickedIdx) then
      ShowNetClearMenu;
    Exit;
  end;

  if (Button = TMouseButton.mbLeft) and HasParentDirectory and (ClickedIdx = 0) and
     HitParentRetry(TPointF.Create(X, Y)) then
  begin
    ResumeRemoteRead;
    Exit;
  end;

  if (ClickedIdx >= 0) and (ClickedIdx < TotalCount) then
  begin
    FSuppressSelectUntilUp := False;
    FPendingRightSelect := False;
    FPendingExplorerMenu := False;
    FPendingNetHistMenu := False;
    OnParent := HasParentDirectory and (ClickedIdx = 0);
    if FSelectionManager.CurrentIndex <> ClickedIdx then
    begin
      FSelectionManager.CurrentIndex := ClickedIdx;
      NotifyCursorChange;
    end;

    if Button = TMouseButton.mbLeft then
    begin
      if ssShift in Shift then
      begin
        { Shift остаётся диапазоном от якоря и рамку не открывает. }
        FDragReady := False;
        ClearLeftGesture;
        FSelectionManager.ExplorerClick := False;
        FSelectionManager.MouseDown(ClickedIdx, Button, Shift);
      end
      else if FExplorerMouse then
      begin
        { Невыделенный — рамка. Уже выделенный — перетаскивание без паузы.
          Клик без сдвига по выделенному оставляет только его. }
        FDragReady := False;
        ClearLeftGesture;
        if (not OnParent) and not NetSkipDrag(ClickedIdx) and
           IsItemSelected(ClickedIdx) then
        begin
          FPendingClick := True;
          FPendingClickIdx := ClickedIdx;
          FPendingClickShift := Shift;
          FDragStart := TPointF.Create(X, Y);
          FDragReady := True;
          FDragPaths := CollectDragPaths;
          if JustActivated then
            ArmInactiveDrag;
        end
        else
          ArmLeftBand(ClickedIdx, Shift, X, Y);
      end
      else if (not OnParent) and not NetSkipDrag(ClickedIdx) and
              (IsItemSelected(ClickedIdx) or not HasMultiSelection) then
      begin
        { Отмеченный файл тянет всю отметку. Без отметок тянется файл под курсором. }
        FDragReady := False;
        ClearLeftGesture;
        FDragReady := True;
        FDragStart := TPointF.Create(X, Y);
        FDragPaths := CollectDragPaths;
        FPendingClick := True;
        FPendingClickIdx := ClickedIdx;
        FPendingClickShift := Shift;
        if JustActivated then
          ArmInactiveDrag;
      end
      else
      begin
        { Сдвиг с неотмеченного при живой отметке ничего не меняет. }
        FDragReady := False;
        ClearLeftGesture;
        FPendingClick := True;
        FPendingClickIdx := ClickedIdx;
        FPendingClickShift := Shift;
      end;
    end
    else if Button = TMouseButton.mbRight then
    begin
      FDragReady := False;
      ClearLeftGesture;
      FSelectionManager.CancelDrag;
      var NetMenu := False;
      if IsVibeNetworkPath(GetCurrentPathImpl) then
      begin
        var NetHit: TFileEntry;
        if NetRecentVisual(ClickedIdx) then
          NetMenu := True
        else if NetEntryAt(ClickedIdx, NetHit) then
          if ClassifyNetRow(NetHit) <> 0 then
            NetMenu := True;
      end;
      if NetMenu then
      begin
        FPendingRightSelect := False;
        FPendingExplorerMenu := False;
        FPendingNetHistMenu := True;
      end
      else if FExplorerMouse then
      begin
        { Меню на отпускании. Протяжку ПКМ в этом режиме не включаем. }
        FPendingRightSelect := False;
        FPendingExplorerMenu := True;
      end
      else
      begin
        FPendingExplorerMenu := False;
        FPendingNetHistMenu := False;
        FPendingRightSelect := True;
        FDragReady := False;
        if (not OnParent) and not (ssShift in Shift) then
          ArmMarkGesture(X, Y)
        else
          CapturePaintBoxMouse;
      end;
      InvalidateView;
    end
    else
      FDragReady := False;

    FLongClickIdx := ClickedIdx;
    FLongClickPt := TPointF.Create(X, Y);
    FLongClickBtn := Button;
    if IsVibeNetworkPath(GetCurrentPathImpl) then
    begin
      FLongClickArmed := False;
      if Assigned(FLongClickTimer) then
        FLongClickTimer.Enabled := False;
    end
    else if FExplorerMouse and (Button = TMouseButton.mbRight) then
    begin
      FLongClickArmed := False;
      if Assigned(FLongClickTimer) then
        FLongClickTimer.Enabled := False;
    end
    else
    begin
      FLongClickArmed := True;
      FLongClickTimer.Enabled := False;
      FLongClickTimer.Enabled := True;
    end;
  end
  else
  begin
    CancelLongClick;
    FPendingRightSelect := False;
    FPendingExplorerMenu := False;
    FPendingNetHistMenu := False;
    if (Button = TMouseButton.mbLeft) and not (ssShift in Shift) then
    begin
      FDragReady := False;
      if FExplorerMouse then
        ArmLeftBand(-1, Shift, X, Y);
    end;
  end;
end;

procedure TFilePanel.PaintBoxMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
var
  ClickedIdx: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  if GFileDrag.Active then
  begin
    FileDragTrack;
    Exit;
  end;
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  if FMarkArmed or FMarkActive then
  begin
    if not RightButtonHeld(Shift) then
    begin
      if FMarkActive then
        FinishMarkGesture(X, Y, False);
    end
    else if (not PaintCaptureHeld) or PointerEndsGesture(Screen.MousePos) then
    begin
      FinishMarkGesture(X, Y, False);
      UpdateStatusText;
    end
    else
    begin
      if (not FMarkActive) and
         (Sqr(X - FBandAnchor.X) + Sqr(Y - FBandAnchor.Y) > 16) then
        ActivateMarkGesture;
      if FMarkActive then
      begin
        FBandCurrent := TPointF.Create(X, Y);
        ApplyMarkSelection(True);
        ClickedIdx := GetIndexAt(X, Y);
        if (ClickedIdx >= 0) and (FSelectionManager.CurrentIndex <> ClickedIdx) then
        begin
          FSelectionManager.CurrentIndex := ClickedIdx;
          NotifyCursorChange;
        end;
        SyncSelectScrollTimer(FBandCurrent);
      end;
    end;
  end
  else if FPendingRightSelect and RightButtonHeld(Shift) and
          PointerEndsGesture(Screen.MousePos) then
  begin
    FDragReady := False;
    EndRightPaint;
    UpdateStatusText;
  end
  else if FSelectionManager.IsDragging then
  begin
    if not RightButtonHeld(Shift) or PointerEndsGesture(Screen.MousePos) then
    begin
      EndRightPaint;
      UpdateStatusText;
    end
    else
    begin
      ApplyRightPaintMouse(X, Y);
      SyncSelectScrollTimer(TPointF.Create(X, Y));
    end;
  end;

  if FLongClickArmed and not (FBandArmed or FBandActive or FMarkArmed or FMarkActive) and
     ((Abs(X - FLongClickPt.X) > 8) or (Abs(Y - FLongClickPt.Y) > 8)) then
    CancelLongClick;

  if (FBandArmed or FBandActive) and not GFileDrag.Active then
  begin
    if not PaintCaptureHeld then
    begin
      if FBandActive then
        FinishLeftGesture(X, Y)
      else
        ClearLeftGesture;
    end
    else if not LeftButtonHeld(Shift) then
      FinishLeftGesture(X, Y)
    else if PointerEndsGesture(Screen.MousePos) then
      FinishLeftGesture(X, Y)
    else
    begin
      if (not FBandActive) and
         (Sqr(X - FBandAnchor.X) + Sqr(Y - FBandAnchor.Y) > 16) then
      begin
        FBandActive := True;
        FPendingClick := False;
        FDragReady := False;
        CancelLongClick;
        StopWheelGlide;
      end;
      if FBandActive then
      begin
        FBandCurrent := TPointF.Create(X, Y);
        ApplyBandSelection(True);
        SyncSelectScrollTimer(FBandCurrent);
      end;
    end;
  end;

  if FPendingClick and not FDragReady and not FBandArmed and not FBandActive and
     not GFileDrag.Active and
     (Sqr(X - FLongClickPt.X) + Sqr(Y - FLongClickPt.Y) > 16) then
    FPendingClick := False;

  if FDragReady and not FBandActive and not FMarkActive and LeftButtonHeld(Shift) then
  begin
    if Sqr(X - FDragStart.X) + Sqr(Y - FDragStart.Y) > 16 then
    begin
      FDragReady := False;
      CancelLongClick;
      if FExplorerMouse then
        FPendingClick := False;
      StartInternalDrag;
      if GFileDrag.Active then
      begin
        FPendingClick := False;
        FPendingRightSelect := False;
      end;
      Exit;
    end;
  end;
  if FSuppressSelectUntilUp then
  begin
    if not (ssLeft in Shift) and not (ssRight in Shift) then
      FSuppressSelectUntilUp := False;
  end;
  ClickedIdx := GetIndexAt(X, Y);
  if FHoverIndex <> ClickedIdx then
  begin
    FHoverIndex := ClickedIdx;
    InvalidateView;
    UpdateStatusText;
  end
  else if (ssLeft in Shift) or (ssRight in Shift) then
    UpdateStatusText;
  ApplyNetHint(ClickedIdx);
end;

procedure TFilePanel.PaintBoxMouseLeave(Sender: TObject);
begin
  ApplyNetHint(-1);
  if FHoverIndex <> -1 then
  begin
    FHoverIndex := -1;
    InvalidateView;
  end;
end;


procedure TFilePanel.PaintBoxMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  if GFileDrag.Active then
  begin
    FileDragEnd(Button, Shift);
    Exit;
  end;
  if Button = TMouseButton.mbRight then
  begin
    if FMarkArmed or FMarkActive then
      FinishMarkGesture(X, Y, True);
    if FPendingNetHistMenu then
    begin
      FPendingNetHistMenu := False;
      FPendingRightSelect := False;
      FPendingExplorerMenu := False;
      if Assigned(FSelectScrollTimer) then
        FSelectScrollTimer.Enabled := False;
      ReleasePaintBoxCapture;
      {$IFDEF MSWINDOWS}
      ReleaseCapture;
      {$ENDIF}
      ShowNetObjectMenu(FLongClickIdx);
    end
    else if FExplorerMouse and FPendingExplorerMenu then
    begin
      FPendingExplorerMenu := False;
      FPendingRightSelect := False;
      if Assigned(FSelectScrollTimer) then
        FSelectScrollTimer.Enabled := False;
      ReleasePaintBoxCapture;
      {$IFDEF MSWINDOWS}
      ReleaseCapture;
      {$ENDIF}
      OpenExplorerItemMenu(FLongClickIdx);
    end
    else if FPendingRightSelect and FLongClickArmed then
      FSelectionManager.MouseDown(FLongClickIdx, TMouseButton.mbRight, Shift);
  end;
  if (Button = TMouseButton.mbLeft) and
     (FBandArmed or FBandActive or FPendingClick) then
    FinishLeftGesture(X, Y);
  FSuppressSelectUntilUp := False;
  CancelLongClick;
  FDragReady := False;
  FSelectionManager.MouseUp(Button);
  EndRightPaint;
  UpdateStatusText;
end;

procedure TFilePanel.CancelLongClick;
begin
  FLongClickArmed := False;
  if Assigned(FLongClickTimer) then
    FLongClickTimer.Enabled := False;
end;

function TFilePanel.RightButtonHeld(const AShift: TShiftState): Boolean;
begin
  Result := ssRight in AShift;
{$IFDEF MSWINDOWS}
  if not Result then
    Result := (GetKeyState(VK_RBUTTON) and $8000) <> 0;
{$ENDIF}
end;

procedure TFilePanel.CapturePaintBoxMouse;
var
  PB: TPaintBox;
begin
  PB := CurrentPaintBox;
  if (PB <> nil) and Assigned(Root) then
    Root.Captured := PB;
end;

procedure TFilePanel.ReleasePaintBoxCapture;
var
  PB: TPaintBox;
begin
  PB := CurrentPaintBox;
  if not Assigned(Root) or (PB = nil) then
    Exit;
  if Assigned(Root.Captured) and (Root.Captured.GetObject = PB) then
    Root.Captured := nil;
end;

procedure TFilePanel.EndRightPaint;
begin
  FPendingRightSelect := False;
  FPendingExplorerMenu := False;
  FMarkArmed := False;
  if FMarkActive then
  begin
    ApplyMarkSelection(False);
    FMarkActive := False;
    FMarkRemove := False;
    SetLength(FMarkAcc, 0);
  end;
  FSelectionManager.CancelDrag;
  if FBandArmed or FBandActive then
    Exit;
  if Assigned(FSelectScrollTimer) then
    FSelectScrollTimer.Enabled := False;
  ReleasePaintBoxCapture;
end;

function TFilePanel.GetSelectIndexAt(X, Y: Single): Integer;
var
  RH, TS, Cols, TotalCount: Integer;
  TileH, SlotW, PadX: Single;
  SB: TVertScrollBox;
  Entries: uFileModel.TFileEntryList;
  Col, RowIdx: Integer;
begin
  Result := GetIndexAt(X, Y);
  if Result >= 0 then
    Exit;
  SB := CurrentScrollBox;
  Entries := GetCurrentEntries;
  if (SB = nil) or not Assigned(Entries) then
    Exit;
  TotalCount := VisualCount;
  if TotalCount <= 0 then
    Exit;

  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    if RH <= 0 then
      Exit;
    if Y < 0 then
      Result := 0
    else
      Result := TotalCount - 1;
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    if (Cols <= 0) or (TileH <= 0) then
      Exit;
    Col := Floor(X / SlotW);
    if Col < 0 then
      Col := 0
    else if Col >= Cols then
      Col := Cols - 1;
    RowIdx := Floor(Y / TileH);
    if RowIdx < 0 then
      Result := 0
    else
    begin
      Result := RowIdx * Cols + Col;
      if Result >= TotalCount then
        Result := TotalCount - 1;
    end;
  end;
end;

procedure TFilePanel.ApplyRightPaintMouse(X, Y: Single);
var
  Idx, PrevIdx: Integer;
begin
  Idx := GetSelectIndexAt(X, Y);
  if Idx < 0 then
    Exit;
  PrevIdx := FSelectionManager.CurrentIndex;
  FSelectionManager.MouseMove(Idx, [ssRight]);
  if FSelectionManager.CurrentIndex <> PrevIdx then
    NotifyCursorChange;
end;

function TFilePanel.LeftButtonHeld(const AShift: TShiftState): Boolean;
begin
  Result := ssLeft in AShift;
{$IFDEF MSWINDOWS}
  if not Result then
    Result := (GetKeyState(VK_LBUTTON) and $8000) <> 0;
{$ENDIF}
end;

function TFilePanel.PaintCaptureHeld: Boolean;
var
  PB: TPaintBox;
begin
  PB := CurrentPaintBox;
  Result := Assigned(Root) and Assigned(Root.Captured) and (PB <> nil) and
    (Root.Captured.GetObject = PB);
end;

function TFilePanel.PointerEndsGesture(const AScreen: TPointF): Boolean;
var
  Local: TPointF;
  Hit: IControl;
  Obj: TFmxObject;
begin
  Result := False;
  Local := ScreenToLocal(AScreen);
  if (Local.X < 0) or (Local.X >= Width) then
    Exit(True);
  if Local.Y >= 0 then
    Exit(False);
  if not Assigned(Root) or not (Root.GetObject is TCommonCustomForm) then
    Exit(False);
  Hit := TCommonCustomForm(Root.GetObject).ObjectAtPoint(AScreen);
  if Hit = nil then
    Exit(False);
  Obj := Hit.GetObject;
  while Obj <> nil do
  begin
    if Obj.ClassName = 'TLaunchDock' then
      Exit(True);
    Obj := Obj.Parent;
  end;
end;

function TFilePanel.ListStride: Single;
var
  SB: TVertScrollBox;
  Cols, TS: Integer;
  TileH, SlotW, PadX: Single;
begin
  if ViewMode = vmDetails then
    Result := RowHeight
  else
  begin
    SB := CurrentScrollBox;
    if SB = nil then
      Exit(0);
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    Result := TileH;
  end;
end;

function TFilePanel.OutsideScrollDelta(AViewY, AViewH: Single): Single;
var
  SB: TVertScrollBox;
  PB: TPaintBox;
  Dist, ItemH, MaxV, VPos, NewV: Single;
  Rows: Integer;
begin
  Result := 0;
  if (AViewH <= 0) or ((AViewY >= 0) and (AViewY <= AViewH)) then
    Exit;
  if AViewY < 0 then
    Dist := -AViewY
  else
    Dist := AViewY - AViewH;
  if Dist < 1 then
    Exit;
  ItemH := ListStride;
  if ItemH <= 0 then
    Exit;
  Rows := Ceil(Dist / 24);
  if Rows < 1 then
    Rows := 1
  else if Rows > 4 then
    Rows := 4;
  SB := CurrentScrollBox;
  if SB = nil then
    Exit;
  VPos := SB.ViewportPosition.Y;
  MaxV := Max(0, SB.ContentBounds.Height - AViewH);
  PB := CurrentPaintBox;
  if PB <> nil then
    MaxV := Max(MaxV, PB.Height - AViewH);
  if MaxV < 0 then
    MaxV := 0;
  if AViewY < 0 then
    NewV := VPos - Rows * ItemH
  else
    NewV := VPos + Rows * ItemH;
  if NewV < 0 then
    NewV := 0
  else if NewV > MaxV then
    NewV := MaxV;
  Result := NewV - VPos;
end;

procedure TFilePanel.SyncSelectScrollTimer(const ALocal: TPointF);
var
  SB: TVertScrollBox;
  ViewY: Single;
begin
  if not Assigned(FSelectScrollTimer) then
    Exit;
  SB := CurrentScrollBox;
  if (SB = nil) or
     not (FBandActive or FMarkActive or FSelectionManager.IsDragging) then
  begin
    FSelectScrollTimer.Enabled := False;
    Exit;
  end;
  ViewY := ALocal.Y - SB.ViewportPosition.Y;
  FSelectScrollTimer.Enabled := Abs(OutsideScrollDelta(ViewY, SB.Height)) > 0.5;
end;

procedure TFilePanel.CollectBandHits(out AHits: TArray<Integer>);
var
  N, I, I0, I1, C0, C1, R0, R1, Cols, TS, Col, Row, Idx, Count, MaxRow: Integer;
  RH: Integer;
  TileH, SlotW, PadX, X0, X1, Y0, Y1: Single;
  SB: TVertScrollBox;
begin
  SetLength(AHits, 0);
  N := VisualCount;
  SB := CurrentScrollBox;
  if (N <= 0) or (SB = nil) then
    Exit;
  X0 := Min(FBandAnchor.X, FBandCurrent.X);
  X1 := Max(FBandAnchor.X, FBandCurrent.X);
  Y0 := Min(FBandAnchor.Y, FBandCurrent.Y);
  Y1 := Max(FBandAnchor.Y, FBandCurrent.Y);
  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    if RH <= 0 then
      Exit;
    if (X1 <= 6) or (X0 >= SB.Width - SCROLLBAR_RESERVE + 4) then
      Exit;
    I0 := Floor(Y0 / RH);
    I1 := Floor(Y1 / RH);
    if I1 < 0 then
      I1 := 0
    else if I1 >= N then
      I1 := N - 1;
    if (I1 > I0) and (Y1 <= I1 * RH) then
      Dec(I1);
    if HasParentDirectory and (I0 < 1) then
      I0 := 1;
    if I0 < 0 then
      I0 := 0;
    if I1 >= N then
      I1 := N - 1;
    if I1 < I0 then
      Exit;
    SetLength(AHits, I1 - I0 + 1);
    for I := I0 to I1 do
      AHits[I - I0] := I;
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    if (Cols <= 0) or (SlotW <= 0) or (TileH <= 0) then
      Exit;
    C0 := Floor(X0 / SlotW);
    C1 := Floor(X1 / SlotW);
    if (C1 > C0) and (X1 <= C1 * SlotW) then
      Dec(C1);
    R0 := Floor(Y0 / TileH);
    R1 := Floor(Y1 / TileH);
    if (R1 > R0) and (Y1 <= R1 * TileH) then
      Dec(R1);
    if C0 < 0 then
      C0 := 0;
    if C1 >= Cols then
      C1 := Cols - 1;
    if R0 < 0 then
      R0 := 0;
    MaxRow := (N - 1) div Cols;
    if R1 > MaxRow then
      R1 := MaxRow;
    if (C1 < C0) or (R1 < R0) then
      Exit;
    SetLength(AHits, (R1 - R0 + 1) * (C1 - C0 + 1));
    Count := 0;
    for Row := R0 to R1 do
      for Col := C0 to C1 do
      begin
        Idx := Row * Cols + Col;
        if (Idx < 0) or (Idx >= N) then
          Continue;
        if HasParentDirectory and (Idx = 0) then
          Continue;
        if (Col * SlotW + PadX + TS <= X0) or (Col * SlotW + PadX >= X1) or
           (Row * TileH + TS + TILE_TEXT_ZONE <= Y0) or (Row * TileH >= Y1) then
          Continue;
        AHits[Count] := Idx;
        Inc(Count);
      end;
    SetLength(AHits, Count);
  end;
end;

procedure TFilePanel.ApplyBandSelection(APaint: Boolean);
var
  Hits: TArray<Integer>;
begin
  CollectBandHits(Hits);
  FSelectionManager.ApplyRubberBand(Hits, not FBandCtrl, FBandBase);
  if APaint then
    InvalidateView;
end;

procedure TFilePanel.ArmLeftBand(AIndex: Integer; const AShift: TShiftState;
  X, Y: Single);
var
  Sel: TList<Integer>;
  I: Integer;
begin
  FMarkArmed := False;
  FMarkActive := False;
  FMarkRemove := False;
  SetLength(FMarkAcc, 0);
  FBandArmed := True;
  FBandActive := False;
  FBandCtrl := ssCtrl in AShift;
  FBandPressIdx := AIndex;
  FBandAnchor := TPointF.Create(X, Y);
  FBandCurrent := FBandAnchor;
  FPendingClick := AIndex >= 0;
  FPendingClickIdx := AIndex;
  FPendingClickShift := AShift;
  SetLength(FBandBase, 0);
  if FBandCtrl then
  begin
    Sel := GetCurrentSelectedIndices;
    if Assigned(Sel) then
    begin
      SetLength(FBandBase, Sel.Count);
      for I := 0 to Sel.Count - 1 do
        FBandBase[I] := Sel[I];
    end;
  end;
  CapturePaintBoxMouse;
end;

procedure TFilePanel.ClearLeftGesture;
begin
  FBandArmed := False;
  FBandActive := False;
  FBandCtrl := False;
  FPendingClick := False;
  FBandPressIdx := -1;
  SetLength(FBandBase, 0);
  FMarkArmed := False;
  FMarkActive := False;
  FMarkRemove := False;
  SetLength(FMarkAcc, 0);
  if Assigned(FSelectScrollTimer) and
     ((FSelectionManager = nil) or not FSelectionManager.IsDragging) then
    FSelectScrollTimer.Enabled := False;
  ReleasePaintBoxCapture;
end;

procedure TFilePanel.FinishLeftGesture(X, Y: Single);
var
  UpIdx: Integer;
begin
  if not FBandArmed and not FBandActive and not FPendingClick then
    Exit;
  if FBandActive then
  begin
    FBandCurrent := TPointF.Create(X, Y);
    ApplyBandSelection(False);
    UpIdx := GetIndexAt(X, Y);
    if UpIdx >= 0 then
    begin
      if FSelectionManager.CurrentIndex <> UpIdx then
      begin
        FSelectionManager.CurrentIndex := UpIdx;
        NotifyCursorChange;
      end;
      FSelectionManager.AnchorIndex := UpIdx;
    end
    else if FBandPressIdx >= 0 then
      FSelectionManager.AnchorIndex := FBandPressIdx;
  end
  else if FPendingClick and (FPendingClickIdx >= 0) then
    ApplyPendingLeftClick
  else if FExplorerMouse and (FBandPressIdx < 0) and not FBandCtrl then
    SetSelectedIndices(nil);
  ClearLeftGesture;
  InvalidateView;
end;

procedure TFilePanel.ApplyPendingLeftClick;
begin
  if not FPendingClick or (FPendingClickIdx < 0) or (FSelectionManager = nil) then
    Exit;
  FSelectionManager.ExplorerClick := FExplorerMouse and
    not (HasParentDirectory and (FPendingClickIdx = 0));
  FSelectionManager.MouseDown(FPendingClickIdx, TMouseButton.mbLeft, FPendingClickShift);
end;

procedure TFilePanel.ArmMarkGesture(X, Y: Single);
begin
  FMarkArmed := True;
  FMarkActive := False;
  FMarkRemove := False;
  FMarkOrigin := -1;
  if FSelectionManager <> nil then
    FMarkOrigin := FSelectionManager.CurrentIndex;
  FBandAnchor := TPointF.Create(X, Y);
  FBandCurrent := FBandAnchor;
  SetLength(FMarkAcc, 0);
  CapturePaintBoxMouse;
end;

procedure TFilePanel.ActivateMarkGesture;
var
  Sel: TList<Integer>;
  I: Integer;
begin
  FMarkActive := True;
  StopWheelGlide;
  FPendingRightSelect := False;
  FDragReady := False;
  CancelLongClick;
  // Старт уже отмечен: протяжка снимает. Иначе ставит. Повторный проход не откатывает до отпускания.
  FMarkRemove := (FSelectionManager <> nil) and
    IsItemSelected(FSelectionManager.CurrentIndex);
  SetLength(FMarkAcc, 0);
  SetLength(FBandBase, 0);
  Sel := GetCurrentSelectedIndices;
  if Assigned(Sel) then
  begin
    SetLength(FBandBase, Sel.Count);
    for I := 0 to Sel.Count - 1 do
      FBandBase[I] := Sel[I];
  end;
end;

procedure TFilePanel.ApplyMarkSelection(APaint: Boolean);
var
  Hits, Want: TArray<Integer>;
  Seen: TDictionary<Integer, Byte>;
  I, N, Origin, Cur, Lo, Hi: Integer;
  Changed: Boolean;
begin
  if ViewMode = vmTiles then
  begin
    Origin := FMarkOrigin;
    Cur := GetSelectIndexAt(FBandCurrent.X, FBandCurrent.Y);
    if Origin < 0 then
      Origin := Cur;
    SetLength(Hits, 0);
    if (Origin >= 0) and (Cur >= 0) then
    begin
      Lo := Min(Origin, Cur);
      Hi := Max(Origin, Cur);
      SetLength(Hits, Hi - Lo + 1);
      N := 0;
      for I := Lo to Hi do
      begin
        if HasParentDirectory and (I = 0) then
          Continue;
        Hits[N] := I;
        Inc(N);
      end;
      SetLength(Hits, N);
    end;
    FMarkAcc := Copy(Hits);
  end
  else
  begin
    CollectBandHits(Hits);
    Seen := TDictionary<Integer, Byte>.Create;
    try
      for I := 0 to High(FMarkAcc) do
        Seen.AddOrSetValue(FMarkAcc[I], 1);
      for I := 0 to High(Hits) do
        if not Seen.ContainsKey(Hits[I]) then
        begin
          Seen.Add(Hits[I], 1);
          SetLength(FMarkAcc, Length(FMarkAcc) + 1);
          FMarkAcc[High(FMarkAcc)] := Hits[I];
        end;
      Hits := Copy(FMarkAcc);
    finally
      Seen.Free;
    end;
  end;

  Seen := TDictionary<Integer, Byte>.Create;
  try
    if FMarkRemove then
    begin
      for I := 0 to High(Hits) do
        Seen.AddOrSetValue(Hits[I], 1);
      SetLength(Want, Length(FBandBase));
      N := 0;
      for I := 0 to High(FBandBase) do
        if not Seen.ContainsKey(FBandBase[I]) then
        begin
          Want[N] := FBandBase[I];
          Inc(N);
        end;
      SetLength(Want, N);
    end
    else
    begin
      SetLength(Want, Length(FBandBase) + Length(Hits));
      N := 0;
      for I := 0 to High(FBandBase) do
        if not Seen.ContainsKey(FBandBase[I]) then
        begin
          Want[N] := FBandBase[I];
          Inc(N);
          Seen.Add(FBandBase[I], 1);
        end;
      for I := 0 to High(Hits) do
        if not Seen.ContainsKey(Hits[I]) then
        begin
          Want[N] := Hits[I];
          Inc(N);
          Seen.Add(Hits[I], 1);
        end;
      SetLength(Want, N);
    end;
    Changed := FSelectionManager.ApplyRubberBand(Want, True, nil);
  finally
    Seen.Free;
  end;
  if APaint and Changed then
    InvalidateView;
end;

procedure TFilePanel.FinishMarkGesture(X, Y: Single; AKeepClick: Boolean);
var
  UpIdx: Integer;
begin
  if not FMarkArmed and not FMarkActive then
    Exit;
  if FMarkActive then
  begin
    FBandCurrent := TPointF.Create(X, Y);
    ApplyMarkSelection(False);
    FPendingRightSelect := False;
    UpIdx := GetIndexAt(X, Y);
    if UpIdx >= 0 then
    begin
      if FSelectionManager.CurrentIndex <> UpIdx then
      begin
        FSelectionManager.CurrentIndex := UpIdx;
        NotifyCursorChange;
      end;
      FSelectionManager.AnchorIndex := UpIdx;
    end;
  end
  else if not AKeepClick then
    FPendingRightSelect := False;
  FMarkArmed := False;
  FMarkActive := False;
  FMarkRemove := False;
  SetLength(FMarkAcc, 0);
  SetLength(FBandBase, 0);
  if not FBandArmed and not FBandActive then
  begin
    if Assigned(FSelectScrollTimer) and
       ((FSelectionManager = nil) or not FSelectionManager.IsDragging) then
      FSelectScrollTimer.Enabled := False;
    ReleasePaintBoxCapture;
  end;
  InvalidateView;
end;

procedure TFilePanel.OpenExplorerItemMenu(AVisualIdx: Integer);
var
  None: TArray<Integer>;
begin
  if (AVisualIdx < 0) or (FSelectionManager = nil) then
    Exit;
  if NetHeadRow(AVisualIdx) then
    Exit;
  if IsVibeNetworkPath(GetCurrentPathImpl) then
  begin
    if ShowNetObjectMenu(AVisualIdx) then
      Exit;
  end;
  if HasParentDirectory and (AVisualIdx = 0) then
  begin
    if FSelectionManager.CurrentIndex <> AVisualIdx then
    begin
      FSelectionManager.CurrentIndex := AVisualIdx;
      NotifyCursorChange;
    end;
    Exit;
  end;
  if not IsItemSelected(AVisualIdx) then
  begin
    FSelectionManager.CurrentIndex := AVisualIdx;
    FSelectionManager.AnchorIndex := AVisualIdx;
    SetLength(None, 0);
    FSelectionManager.ApplyRubberBand([AVisualIdx], True, None);
    NotifyCursorChange;
    InvalidateView;
  end
  else if FSelectionManager.CurrentIndex <> AVisualIdx then
  begin
    FSelectionManager.CurrentIndex := AVisualIdx;
    FSelectionManager.AnchorIndex := AVisualIdx;
    NotifyCursorChange;
  end;
  ShowShellMenuForIndex(AVisualIdx);
end;

procedure TFilePanel.SetExplorerMouse(AExplorer: Boolean);
begin
  FExplorerMouse := AExplorer;
  if Assigned(FSelectionManager) then
    FSelectionManager.ExplorerClick := False;
end;

procedure TFilePanel.SelectScrollTimerTick(Sender: TObject);
var
  PB: TPaintBox;
  SB: TVertScrollBox;
  Local: TPointF;
  ScreenPt: TPointF;
  ViewY, ViewH, Delta: Single;
begin
  if FDestroying or (FSelectionManager = nil) then
  begin
    if Assigned(FSelectScrollTimer) then
      FSelectScrollTimer.Enabled := False;
    Exit;
  end;
  if not FBandActive and not FMarkActive and not FSelectionManager.IsDragging then
  begin
    if Assigned(FSelectScrollTimer) then
      FSelectScrollTimer.Enabled := False;
    Exit;
  end;
  PB := CurrentPaintBox;
  SB := CurrentScrollBox;
  if (PB = nil) or (SB = nil) then
  begin
    if Assigned(FSelectScrollTimer) then
      FSelectScrollTimer.Enabled := False;
    Exit;
  end;
  ScreenPt := Screen.MousePos;
  if FBandActive then
  begin
    Local := PB.ScreenToLocal(ScreenPt);
    if not LeftButtonHeld([]) then
    begin
      FinishLeftGesture(Local.X, Local.Y);
      Exit;
    end;
    if not PaintCaptureHeld then
    begin
      FinishLeftGesture(Local.X, Local.Y);
      Exit;
    end;
    if PointerEndsGesture(ScreenPt) then
    begin
      FinishLeftGesture(Local.X, Local.Y);
      Exit;
    end;
  end
  else if FMarkActive then
  begin
    Local := PB.ScreenToLocal(ScreenPt);
    if not RightButtonHeld([]) or not PaintCaptureHeld or
       PointerEndsGesture(ScreenPt) then
    begin
      FinishMarkGesture(Local.X, Local.Y, False);
      UpdateStatusText;
      Exit;
    end;
  end
  else
  begin
    if not RightButtonHeld([]) or not PaintCaptureHeld then
    begin
      EndRightPaint;
      UpdateStatusText;
      Exit;
    end;
    if PointerEndsGesture(ScreenPt) then
    begin
      EndRightPaint;
      UpdateStatusText;
      Exit;
    end;
    Local := PB.ScreenToLocal(ScreenPt);
  end;

  ViewH := SB.Height;
  ViewY := Local.Y - SB.ViewportPosition.Y;
  Delta := OutsideScrollDelta(ViewY, ViewH);
  if Abs(Delta) < 0.5 then
  begin
    if Assigned(FSelectScrollTimer) then
      FSelectScrollTimer.Enabled := False;
    if FBandActive then
    begin
      FBandCurrent := Local;
      ApplyBandSelection(True);
    end
    else if FMarkActive then
    begin
      FBandCurrent := Local;
      ApplyMarkSelection(True);
    end
    else
      ApplyRightPaintMouse(Local.X, Local.Y);
    UpdateStatusText;
    Exit;
  end;

  if FBandActive then
  begin
    FBandCurrent := TPointF.Create(Local.X, Local.Y + Delta);
    ApplyBandSelection(False);
  end
  else if FMarkActive then
  begin
    FBandCurrent := TPointF.Create(Local.X, Local.Y + Delta);
    ApplyMarkSelection(False);
  end
  else
    ApplyRightPaintMouse(Local.X, Local.Y + Delta);
  SB.ViewportPosition := TPointF.Create(SB.ViewportPosition.X, SB.ViewportPosition.Y + Delta);
  UpdateStatusText;
end;

procedure TFilePanel.LongClickTimerTick(Sender: TObject);
begin
  FLongClickTimer.Enabled := False;
  if not FLongClickArmed then
    Exit;
  FLongClickArmed := False;
  FDragReady := False;

  {$IFDEF MSWINDOWS}
  if FLongClickBtn = TMouseButton.mbLeft then
  begin
    if (GetKeyState(VK_LBUTTON) and $8000) = 0 then
      Exit;
    if FPendingClick and (FPendingClickIdx >= 0) and not FBandActive then
      ApplyPendingLeftClick;
    ClearLeftGesture;
    FDragReady := False;
    BeginInlineRename(FLongClickIdx);
  end
  else if (not FExplorerMouse) and (FLongClickBtn = TMouseButton.mbRight) then
  begin
    if (GetKeyState(VK_RBUTTON) and $8000) = 0 then
      Exit;
    FSuppressSelectUntilUp := True;
    EndRightPaint;
    ShowShellMenuForIndex(FLongClickIdx);
    FSelectionManager.CancelDrag;
    if Assigned(Root) then
      Root.Captured := nil;
    ReleaseCapture;
  end;
  {$ELSE}
  if FLongClickBtn = TMouseButton.mbLeft then
  begin
    if FPendingClick and (FPendingClickIdx >= 0) and not FBandActive then
      ApplyPendingLeftClick;
    ClearLeftGesture;
    FDragReady := False;
    BeginInlineRename(FLongClickIdx);
  end;
  {$ENDIF}
end;

function TFilePanel.VisualToEntry(AVisualIdx: Integer; out AEntry: TFileEntry): Boolean;
var
  Entries: uFileModel.TFileEntryList;
  Actual: Integer;
begin
  Result := False;
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit;
  if not VisualToActual(AVisualIdx, Actual) then
    Exit;
  AEntry := Entries[Actual];
  Result := AEntry.FullPath <> '';
end;

function TFilePanel.GetInlineRenameRect(AVisualIdx: Integer; out ARect: TRectF): Boolean;
var
  PB: TPaintBox;
  SB: TVertScrollBox;
  NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single;
  RH, TS, Cols, Col, Row: Integer;
  TileH, SlotW, PadX: Single;
  TL, BR: TPointF;
begin
  Result := False;
  PB := CurrentPaintBox;
  SB := CurrentScrollBox;
  if (PB = nil) or (SB = nil) then
    Exit;

  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    GetColumnBounds(SB.Width, NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR);
    if FColTwoLine then
      ARect := TRectF.Create(NameL, AVisualIdx * RH + 2, SB.Width - SCROLLBAR_RESERVE - 8,
        AVisualIdx * RH + RH * 0.5)
    else if RH > 20 then
      ARect := TRectF.Create(NameL, AVisualIdx * RH + 3, NameR, (AVisualIdx + 1) * RH - 4)
    else
      ARect := TRectF.Create(NameL, AVisualIdx * RH + 1, NameR, (AVisualIdx + 1) * RH - 1);
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
    Col := AVisualIdx mod Cols;
    Row := AVisualIdx div Cols;
    ARect := TRectF.Create(Col * SlotW + PadX + 4, Row * TileH + TS + 6,
      Col * SlotW + PadX + TS - 4, Row * TileH + TS + TILE_TEXT_ZONE - 4);
  end;

  TL := AbsoluteToLocal(PB.LocalToAbsolute(ARect.TopLeft));
  BR := AbsoluteToLocal(PB.LocalToAbsolute(ARect.BottomRight));
  ARect := TRectF.Create(TL, BR);
  Result := (ARect.Width > 20) and (ARect.Height > 8);
end;

procedure TFilePanel.BeginInlineRename(AVisualIdx: Integer);
var
  Entry: TFileEntry;
  R: TRectF;
  BaseLen: Integer;
begin
  CancelLongClick;
  if IsRecycleBinPath(GetCurrentPathImpl) then
    Exit;
  if not VisualToEntry(AVisualIdx, Entry) then
    Exit;
  if IsRecycleItemPath(Entry.FullPath) then
    Exit;
  if not GetInlineRenameRect(AVisualIdx, R) then
    Exit;
  EndPathEdit(False);

  if FRenameEdit = nil then
  begin
    FRenameEdit := TFluentEdit.Create(Self);
    FRenameEdit.Parent := Self;
    FRenameEdit.Align := TAlignLayout.None;
    FRenameEdit.OnKeyDown := RenameEditKeyDown;
    FRenameEdit.OnSubmit := RenameEditSubmit;
    FRenameEdit.OnExit := RenameEditExit;
  end;
  FRenameEdit.FillMode := fefSolid;
  FRenameEdit.ApplyTheme(FColors);
  if ViewMode = vmDetails then
    FRenameEdit.FontSize := Max(11, Round(FListFontSize * ZoomPercent / 100))
  else
    FRenameEdit.FontSize := 12;
  FRenameEdit.SetBounds(R.Left, R.Top, R.Width, R.Height);
  FRenameEdit.Text := Entry.Name;
  FRenamePath := Entry.FullPath;
  FRenameEdit.Visible := True;
  FRenameEdit.BringToFront;
  FRenameEdit.SetFocus;
  if (not Entry.IsDirectory) and (Entry.Extension <> '') then
  begin
    BaseLen := Length(Entry.Name) - Length(Entry.Extension);
    if BaseLen < 0 then
      BaseLen := Length(Entry.Name);
    FRenameEdit.SelectRange(0, BaseLen);
  end
  else
    FRenameEdit.SelectAll;
end;

procedure TFilePanel.EndInlineRename(AApply: Boolean);
var
  NewName, NewPath: string;
begin
  if FRenameApplying or not Assigned(FRenameEdit) or not FRenameEdit.Visible then
    Exit;
  FRenameApplying := True;
  try
    NewName := Trim(FRenameEdit.Text);
    FRenameEdit.Visible := False;
    { SameStr: Name.txt и name.txt — разные имена, регистр надо записать. }
    if AApply and (FRenamePath <> '') and (NewName <> '') and
       not SameStr(NewName, ExtractFileName(ExcludeTrailingPathDelimiter(FRenamePath))) then
    begin
      if RenamePath(FRenamePath, NewName, NewPath) then
      begin
        var Info := Default(TLiveOpInfo);
        Info.Kind := lokRename;
        Info.Source := FRenamePath;
        Info.Dest := NewPath;
        Info.Ok := True;
        Info.Size := -1;
        PublishLiveOp(Info);
      end;
    end
    else if AApply and Assigned(FSelectionManager) then
      FSelectionManager.DeselectAll;
    FRenamePath := '';
  finally
    FRenameApplying := False;
  end;
end;

procedure TFilePanel.RenameEditKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  if Key = vkReturn then
  begin
    EndInlineRename(True);
    Key := 0;
  end
  else if Key = vkEscape then
  begin
    EndInlineRename(False);
    Key := 0;
  end;
end;

procedure TFilePanel.RenameEditSubmit(Sender: TObject);
begin
  EndInlineRename(True);
end;

procedure TFilePanel.RenameEditExit(Sender: TObject);
begin
  EndInlineRename(False);
end;

procedure TFilePanel.ShowCursorContextMenu;
var
  Idx, RH, TS, Cols, Col, Row: Integer;
  PB: TPaintBox;
  SB: TVertScrollBox;
  TileH, SlotW, PadX, X, Y: Single;
  NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR: Single;
begin
  if FDestroying or (FSelectionManager = nil) or IsInlineRenaming or IsPathEditing then
    Exit;
  Idx := FSelectionManager.CurrentIndex;
  if (Idx < 0) or (Idx >= VisualCount) then
    Exit;
  EnsureIndexVisible(Idx);
  PB := CurrentPaintBox;
  SB := CurrentScrollBox;
  FMenuAnchorOn := False;
  if (PB <> nil) and (SB <> nil) then
  begin
    if ViewMode = vmDetails then
    begin
      RH := RowHeight;
      if RH > 0 then
      begin
        GetColumnBounds(SB.Width, NameL, NameR, TypeL, TypeR, SizeL, SizeR, DateL, DateR);
        X := NameL;
        Y := Idx * RH - SB.ViewportPosition.Y + RH - 2;
        if Y < 4 then
          Y := 4;
        if Y > SB.Height - 4 then
          Y := SB.Height - 4;
        FMenuAnchor := SB.LocalToScreen(TPointF.Create(X, Y));
        FMenuAnchorOn := True;
      end;
    end
    else
    begin
      GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
      if (Cols > 0) and (TileH > 0) then
      begin
        Col := Idx mod Cols;
        Row := Idx div Cols;
        X := Col * SlotW + PadX + 4;
        Y := Row * TileH - SB.ViewportPosition.Y + TS + TILE_TEXT_ZONE - 2;
        if Y < 4 then
          Y := 4;
        if Y > SB.Height - 4 then
          Y := SB.Height - 4;
        FMenuAnchor := SB.LocalToScreen(TPointF.Create(X, Y));
        FMenuAnchorOn := True;
      end;
    end;
  end;
  try
    OpenExplorerItemMenu(Idx);
  finally
    FMenuAnchorOn := False;
  end;
end;

procedure TFilePanel.ShowShellMenuForIndex(AVisualIdx: Integer);
{$IFDEF MSWINDOWS}
var
  Entry: TFileEntry;
  Files: TArray<string>;
  Pt: TPoint;
  Wnd: HWND;
  Sel: TArray<TFileEntry>;
  I: Integer;
  ClickedSel: Boolean;
  Verb: string;
begin
  if not VisualToEntry(AVisualIdx, Entry) then
    Exit;
  ClickedSel := False;
  Sel := SelectedEntries;
  for I := 0 to High(Sel) do
    if SameText(Sel[I].FullPath, Entry.FullPath) then
    begin
      ClickedSel := True;
      Break;
    end;
  if ClickedSel and (Length(Sel) > 0) then
  begin
    SetLength(Files, Length(Sel));
    for I := 0 to High(Sel) do
      Files[I] := Sel[I].FullPath;
  end
  else
  begin
    SetLength(Files, 1);
    Files[0] := Entry.FullPath;
  end;
  if FMenuAnchorOn then
    Pt := DpToPx(FMenuAnchor)
  else
    GetCursorPos(Pt);
  Wnd := 0;
  if Root is TCommonCustomForm then
    Wnd := FormToHWND(TCommonCustomForm(Root));
  if ShowExplorerContextMenu(Wnd, Files, Pt.X, Pt.Y, FColors.IsDark, Verb, True) then
  begin
    if SameText(Verb, 'rename') then
      BeginInlineRename(AVisualIdx)
    else if SameText(Verb, 'paste') then
      HandlePaste
    else if SameText(Verb, 'vibe-restore') then
    begin
      if Assigned(FOnRecycleAct) then
        FOnRecycleAct(Self, False);
    end
    else if SameText(Verb, 'vibe-empty') then
    begin
      if Assigned(FOnRecycleAct) then
        FOnRecycleAct(Self, True);
    end
    else if SameText(Verb, 'undelete') or SameText(Verb, 'delete') or
            SameText(Verb, 'empty') then
      Refresh('');
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

function NetworkComputerTarget(const AEntry: TFileEntry): string;
var
  Ip, Host: string;
begin
  Result := '';
  if StartsText('ftp://', AEntry.FullPath) or StartsText('ftps://', AEntry.FullPath) or
     StartsText('sftp://', AEntry.FullPath) or StartsText('http://', AEntry.FullPath) or
     StartsText('https://', AEntry.FullPath) then
    Exit(AEntry.FullPath);
  Ip := Trim(AEntry.DisplayType);
  if (Ip <> '') and (Pos(' ', Ip) = 0) and (Pos('.', Ip) > 0) then
    Exit('network://' + Ip);
  Host := VibeNetworkHost(AEntry.FullPath);
  if Host = '' then
    Host := Trim(AEntry.Name);
  if (Host = '') or SameText(Host, 'Узел') or SameText(Host, 'Шара') or
     SameText(Host, 'Компьютеры') or SameText(Host, 'Недавние') then
    Exit;
  Result := 'network://' + Host;
end;

function TFilePanel.ClassifyNetRow(const AEntry: TFileEntry): Integer;
var
  Id, P: Integer;
  Body, Tail: string;
begin
  Result := 0;
  if SameText(AEntry.IconKey, '#nethead') then
    Exit;
  if StartsText('#shell:', AEntry.IconKey) then
  begin
    Id := StrToIntDef(Copy(AEntry.IconKey, 8, 6), 0);
    if Id = 16 then
      Exit(3);
    if (Id = 52) or (Id = 17) then
      Exit(4);
  end;
  if StartsText('ftp://', AEntry.FullPath) or StartsText('ftps://', AEntry.FullPath) or
     StartsText('sftp://', AEntry.FullPath) or SameText(AEntry.IconKey, '#ftp') then
    Exit(5);
  if StartsText('http://', AEntry.FullPath) or StartsText('https://', AEntry.FullPath) then
    Exit(6);
  if IsUncPath(AEntry.FullPath) and not IsVibeNetworkPath(AEntry.FullPath) then
  begin
    Body := ExcludeTrailingPathDelimiter(AEntry.FullPath);
    if Length(Body) > 2 then
    begin
      Delete(Body, 1, 2);
      P := Pos('\', Body);
      if P > 1 then
      begin
        Tail := Copy(Body, P + 1, MaxInt);
        if (Tail <> '') and (Pos('\', Tail) = 0) and AEntry.IsDirectory then
          Exit(2);
        Exit;
      end;
    end;
    Exit(1);
  end;
  if StartsText('network://', AEntry.FullPath) or
     SameText(AEntry.IconKey, '#computer') or SameText(AEntry.IconKey, '#router') or
     SameText(AEntry.IconKey, '#stock:94') or SameText(AEntry.IconKey, '#stock:103') or
     SameText(AEntry.IconKey, '#stock:51') or SameText(AEntry.IconKey, '#stock:17') then
    Exit(1);
end;

function TFilePanel.ShowNetObjectMenu(AVisual: Integer): Boolean;
var
  E: TFileEntry;
  H: TNetworkHost;
  Kind, Added: Integer;
  Recent, Found, WantPage, Queued: Boolean;
  Url: string;

  procedure AddAct(const ACaption: string; AClick: TNotifyEvent; AEnabled: Boolean);
  begin
    FNetHistMenu.AddItem(ACaption, '', AClick, AEnabled);
    Inc(Added);
  end;

begin
  Result := False;
  if not IsVibeNetworkPath(GetCurrentPathImpl) then
    Exit;
  if NetHeadRow(AVisual) then
    Exit;
  if not NetEntryAt(AVisual, E) then
    Exit;
  Kind := ClassifyNetRow(E);
  Recent := False;
  if FNet <> nil then
    Recent := FNet.IsRecentRow(E.FullPath);
  if (Kind = 0) and (not Recent) then
    Exit;
  if (Kind = 4) and (not Recent) then
  begin
    Result := True;
    Exit;
  end;
  Result := True;
  if Assigned(FSelectionManager) and (FSelectionManager.CurrentIndex <> AVisual) then
  begin
    FSelectionManager.CurrentIndex := AVisual;
    NotifyCursorChange;
  end;

  FNetHistPath := E.FullPath;
  FNetActPath := '';
  FNetActAddr := Trim(E.DisplayType);
  if Pos(' ', FNetActAddr) > 0 then
    FNetActAddr := '';
  if FNetActAddr = '' then
    FNetActAddr := NetRowHost(E.FullPath);
  FNetActAlso := '';
  FNetActIp := '';
  FNetActName := '';
  FNetActMac := '';
  FNetActUnc := '';
  FNetActPage := '';
  FNetActDock := '';
  FNetActLetter := '';
  FNetActRestore := True;

  Found := False;
  H := Default(TNetworkHost);
  if FNet <> nil then
  begin
    if FNetActAddr <> '' then
      Found := FNet.HostByAddress(FNetActAddr, H);
    if not Found then
      if Trim(E.Name) <> '' then
        Found := FNet.HostByAddress(Trim(E.Name), H);
  end;
  if NetDottedIp(FNetActAddr) then
    FNetActIp := FNetActAddr;
  if Found and NetDottedIp(H.Address) then
    FNetActIp := H.Address;
  if (FNetActIp <> '') and not SameText(FNetActIp, FNetActAddr) then
    FNetActAlso := FNetActIp
  else if Found and (Trim(H.Name) <> '') and not SameText(Trim(H.Name), FNetActAddr) and
          not NetDottedIp(Trim(H.Name)) then
    FNetActAlso := Trim(H.Name);
  if Kind = 1 then
  begin
    if Found and (Trim(H.Name) <> '') and not SameText(Trim(H.Name), H.Address) and
       not SameText(Trim(H.Name), FNetActIp) then
      FNetActName := Trim(H.Name)
    else if (Trim(E.DisplayName) <> '') and not NetDottedIp(Trim(E.DisplayName)) and
            not SameText(Trim(E.DisplayName), FNetActAddr) and
            not SameText(Trim(E.DisplayName), FNetActIp) then
      FNetActName := Trim(E.DisplayName);
  end;
  if Found and NetLooksLikeMac(H.Mac) then
    FNetActMac := H.Mac
  else if NetLooksLikeMac(Trim(E.DisplayDate)) then
    FNetActMac := Trim(E.DisplayDate);

  if (Kind = 2) or (Kind = 3) then
    FNetActUnc := ExcludeTrailingPathDelimiter(E.FullPath)
  else if Kind = 1 then
  begin
    if FNetActIp <> '' then
      FNetActUnc := '\\' + FNetActIp
    else if FNetActAddr <> '' then
      FNetActUnc := '\\' + FNetActAddr;
  end;

  if Kind = 1 then
    FNetActPath := NetworkComputerTarget(E)
  else if (Kind = 2) or (Kind = 5) then
    FNetActPath := E.FullPath;

  WantPage := False;
  if Kind = 6 then
  begin
    FNetActPage := E.FullPath;
    WantPage := FNetActPage <> '';
  end
  else if Kind = 1 then
  begin
    if Found and (H.IsRouter or H.HasWebAdmin) then
    begin
      Url := RouterPageUrl(H);
      if Length(Url) > 8 then
      begin
        FNetActPage := Url;
        WantPage := True;
      end;
    end;
    if not WantPage then
      if SameText(E.IconKey, '#stock:103') or SameText(E.IconKey, '#router') then
      begin
        if FNetActIp <> '' then
          FNetActPage := 'http://' + FNetActIp
        else if FNetActAddr <> '' then
          FNetActPage := 'http://' + FNetActAddr;
        WantPage := FNetActPage <> '';
      end;
  end;

  if Kind = 2 then
    FNetActDock := FNetActUnc
  else if (Kind = 5) or (Kind = 6) then
    FNetActDock := E.FullPath
  else if Kind = 1 then
  begin
    if FNetActIp <> '' then
      FNetActDock := '\\' + FNetActIp
    else if FNetActAddr <> '' then
      FNetActDock := 'network://' + FNetActAddr;
  end;

  if FNetHistMenu = nil then
  begin
    FNetHistMenu := TFluentPopupMenu.Create(Self);
    FNetHistMenu.Parent := Self;
  end;
  FNetHistMenu.ClearItems;
  Added := 0;

  if Kind = 1 then
  begin
    if FNetActPath <> '' then
      AddAct(L('panel.net.open'), NetOpenClick, True);
    if FNetActUnc <> '' then
      AddAct(Lf('panel.net.openunc', [FNetActUnc]), NetOpenUncClick, True);
    if WantPage then
      AddAct(L('panel.net.page'), NetPageClick, True);
    if (FNetActAddr <> '') or (FNetActAlso <> '') then
      AddAct(L('panel.net.ping'), NetPingClick, True);
    if FNetActIp <> '' then
      AddAct(L('panel.net.copyip'), NetCopyIpClick, True);
    if FNetActName <> '' then
      AddAct(L('panel.net.copyname'), NetCopyNameClick, True);
    if FNetActMac <> '' then
      AddAct(L('panel.net.copymac'), NetCopyMacClick, True);
    if FNetActDock <> '' then
      AddAct(L('panel.net.dock'), NetDockClick, True);
  end
  else if Kind = 2 then
  begin
    if FNetActPath <> '' then
      AddAct(L('panel.net.openhere'), NetOpenClick, True);
    if FNetActUnc <> '' then
      AddAct(L('panel.net.map'), NetMapClick, True);
    if FNetActUnc <> '' then
      if MappedLetterFor(FNetActUnc) <> '' then
        AddAct(L('panel.net.unmap'), NetUnmapClick, True);
    if FNetActUnc <> '' then
      AddAct(L('panel.net.copypath'), NetCopyPathClick, True);
    if FNetActDock <> '' then
      AddAct(L('panel.net.dock'), NetDockClick, True);
  end
  else if Kind = 3 then
  begin
    Queued := False;
    if FNetActUnc <> '' then
      Queued := PrinterIsQueued(FNetActUnc);
    AddAct(L('panel.net.prn.add'), NetPrnAddClick, True);
    if FNetActUnc <> '' then
      AddAct(L('panel.net.prn.queue'), NetPrnQueueClick, True);
    AddAct(L('panel.net.prn.default'), NetPrnDefaultClick, Queued);
    if Queued then
      AddAct(L('panel.net.prn.remove'), NetPrnRemoveClick, True);
  end
  else if Kind = 5 then
  begin
    if FNetActPath <> '' then
      AddAct(L('panel.net.openhere'), NetOpenClick, True);
    if FNetActIp <> '' then
      AddAct(L('panel.net.copyip'), NetCopyIpClick, True);
    if FNetActDock <> '' then
      AddAct(L('panel.net.dock'), NetDockClick, True);
  end
  else if Kind = 6 then
  begin
    if WantPage then
      AddAct(L('panel.net.page'), NetPageClick, True);
    if FNetActIp <> '' then
      AddAct(L('panel.net.copyip'), NetCopyIpClick, True);
    if FNetActDock <> '' then
      AddAct(L('panel.net.dock'), NetDockClick, True);
  end;

  if Recent then
  begin
    if Added > 0 then
      FNetHistMenu.AddSeparator;
    FNetHistMenu.AddItem(L('panel.net.forget'), '', NetHistForgetClick);
    Inc(Added);
  end;
  if Added = 0 then
    Exit;
  FNetHistMenu.ApplyTheme(FColors);
  if FMenuAnchorOn then
    FNetHistMenu.PopupAtScreen(FMenuAnchor)
  else
    FNetHistMenu.PopupAtCursor;
end;

function TFilePanel.OpenBareRouter(const AEntry: TFileEntry): Boolean;
var
  H: TNetworkHost;
  Key, Url: string;
  Found: Boolean;
begin
  Result := False;
  if not SameText(AEntry.IconKey, '#stock:103') then
    if not SameText(AEntry.IconKey, '#router') then
      Exit;
  Key := Trim(AEntry.DisplayType);
  if Pos(' ', Key) > 0 then
    Key := '';
  if Key = '' then
    Key := VibeNetworkHost(AEntry.FullPath);
  if Key = '' then
    Key := Trim(AEntry.Name);
  Found := False;
  H := Default(TNetworkHost);
  if FNet <> nil then
    Found := FNet.HostByAddress(Key, H);
  if not Found then
    Exit;
  if not H.IsRouter then
    Exit;
  if H.HasSMB then
    Exit;
  Result := True;
  Url := RouterPageUrl(H);
  {$IFDEF MSWINDOWS}
  if (Length(Url) <= 8) or
     (NativeInt(ShellExecute(0, 'open', PChar(Url), nil, nil, SW_SHOWNORMAL)) <= 32) then
    ShowNotice(L('net.need.http'));
  {$ELSE}
  ShowNotice(L('net.need.http'));
  {$ENDIF}
end;

function TFilePanel.AskMapLetter(out ALetter: string; out ARestore: Boolean): Boolean;
var
  Mask: DWORD;
  C: Char;
  Letters: TArray<string>;
  N: Integer;
  OwnerForm: TCommonCustomForm;
  Node: TFmxObject;
begin
  ALetter := '';
  ARestore := True;
  Result := False;
  Mask := GetLogicalDrives;
  SetLength(Letters, 0);
  for C := 'A' to 'Z' do
    if (Mask and (1 shl (Ord(C) - Ord('A')))) = 0 then
    begin
      N := Length(Letters);
      SetLength(Letters, N + 1);
      Letters[N] := string(C) + ':';
    end;
  if Length(Letters) = 0 then
  begin
    ShowNotice(L('panel.net.map.none'));
    Exit;
  end;
  OwnerForm := nil;
  Node := Self;
  while Node <> nil do
  begin
    if Node is TCommonCustomForm then
    begin
      OwnerForm := TCommonCustomForm(Node);
      Break;
    end;
    Node := Node.Parent;
  end;
  { Пароля немає: чужу шару питає системне вікно після Ok. }
  Result := ShowMapDriveDialog(OwnerForm, FNetActUnc, Letters, ALetter, ARestore);
end;

procedure TFilePanel.StartNetJob(AKind: Integer);
var
  Job: TNetUiJob;
begin
  Job := TNetUiJob.Create;
  Job.Panel := Self;
  Job.Kind := AKind;
  Job.Unc := FNetActUnc;
  Job.Letter := FNetActLetter;
  Job.Addr := FNetActAddr;
  Job.Also := FNetActAlso;
  Job.Restore := FNetActRestore;
  Job.Start;
end;

procedure TFilePanel.CopyNetText(const AText: string);
var
  Svc: IFMXClipboardService;
begin
  if AText = '' then
    Exit;
  if TPlatformServices.Current.SupportsPlatformService(IFMXClipboardService, Svc) then
    Svc.SetClipboard(AText);
end;

procedure TFilePanel.NetOpenClick(Sender: TObject);
begin
  if FNetActPath = '' then
    Exit;
  Navigate(FNetActPath);
end;

procedure TFilePanel.NetOpenUncClick(Sender: TObject);
begin
  if FNetActUnc = '' then
    Exit;
  Navigate(FNetActUnc);
end;

procedure TFilePanel.NetPingClick(Sender: TObject);
begin
  if (FNetActAddr = '') and (FNetActAlso = '') then
    Exit;
  StartNetJob(3);
end;

procedure TFilePanel.NetCopyIpClick(Sender: TObject);
begin
  CopyNetText(FNetActIp);
end;

procedure TFilePanel.NetCopyNameClick(Sender: TObject);
begin
  CopyNetText(FNetActName);
end;

procedure TFilePanel.NetCopyMacClick(Sender: TObject);
begin
  CopyNetText(FNetActMac);
end;

procedure TFilePanel.NetCopyPathClick(Sender: TObject);
begin
  CopyNetText(FNetActUnc);
end;

procedure TFilePanel.NetDockClick(Sender: TObject);
begin
  if (FNetActDock <> '') and Assigned(FOnPinDock) then
    FOnPinDock(Self, FNetActDock);
end;

procedure TFilePanel.NetMapClick(Sender: TObject);
var
  Letter: string;
  Restore: Boolean;
begin
  if FNetActUnc = '' then
    Exit;
  if not AskMapLetter(Letter, Restore) then
    Exit;
  FNetActLetter := Letter;
  FNetActRestore := Restore;
  StartNetJob(1);
end;

procedure TFilePanel.NetUnmapClick(Sender: TObject);
begin
  FNetActLetter := MappedLetterFor(FNetActUnc);
  if FNetActLetter = '' then
    Exit;
  StartNetJob(2);
end;

procedure TFilePanel.NetPageClick(Sender: TObject);
begin
  if FNetActPage = '' then
    Exit;
  {$IFDEF MSWINDOWS}
  if NativeInt(ShellExecute(0, 'open', PChar(FNetActPage), nil, nil,
       SW_SHOWNORMAL)) <= 32 then
    ShowNotice(L('net.need.http'));
  {$ELSE}
  ShowNotice(L('net.need.http'));
  {$ENDIF}
end;

procedure TFilePanel.NetPrnAddClick(Sender: TObject);
begin
  if FNetActUnc = '' then
    Exit;
  StartNetJob(4);
end;

procedure TFilePanel.NetPrnQueueClick(Sender: TObject);
begin
  if FNetActUnc = '' then
    Exit;
  {$IFDEF MSWINDOWS}
  if NativeInt(ShellExecute(0, 'open', PChar(FNetActUnc), nil, nil,
       SW_SHOWNORMAL)) <= 32 then
    ShowNotice(L('net.printer'));
  {$ENDIF}
end;

procedure TFilePanel.NetPrnDefaultClick(Sender: TObject);
begin
  if FNetActUnc = '' then
    Exit;
  if not PrinterIsQueued(FNetActUnc) then
    Exit;
  StartNetJob(5);
end;

procedure TFilePanel.NetPrnRemoveClick(Sender: TObject);
begin
  if FNetActUnc = '' then
    Exit;
  StartNetJob(6);
end;

procedure TFilePanel.PaintBoxDblClick(Sender: TObject);
var
  ActualIndex: Integer;
  Sel: TFileEntry;
  Entries: uFileModel.TFileEntryList;
  FocusIdx: Integer;
  Target: string;

  procedure DropNavGesture;
  begin
    { MouseUp ещё применит FPendingClickIdx к уже новому списку.
      Сброс только здесь: обычный щелчок по-прежнему доходит до ApplyPendingLeftClick. }
    FDragReady := False;
    ClearLeftGesture;
  end;
begin
  if IsOffline then
  begin
    ShowNotice(L('panel.link.lost'));
    Exit;
  end;
  Entries := GetCurrentEntries;
  if not Assigned(Entries) or not Assigned(FSelectionManager) then Exit;

  if IsRecycleBinPath(GetCurrentPathImpl) then
  begin
    DropNavGesture;
    if Assigned(FOnRecycleAct) then
      FOnRecycleAct(Self, False);
    Exit;
  end;

  FocusIdx := FSelectionManager.CurrentIndex;
  // Двойной щелчок открывает строку под курсором мыши. Enter передаёт nil
  // и остаётся на CurrentIndex, иначе наведение перехватило бы клавишу.
  if Sender <> nil then
  begin
    var PB := CurrentPaintBox;
    if PB <> nil then
    begin
      var Local := PB.ScreenToLocal(Screen.MousePos);
      var Hit := GetIndexAt(Local.X, Local.Y);
      if Hit >= 0 then
        FocusIdx := Hit;
    end;
  end;
  if FSelectionManager.CurrentIndex <> FocusIdx then
  begin
    FSelectionManager.CurrentIndex := FocusIdx;
    NotifyCursorChange;
  end;

  if NetHeadRow(FocusIdx) then
    Exit;
  if HasParentDirectory and (FocusIdx = 0) then
  begin
    if IsSearchView then
      GoBack
    else if IsBranchView then
      ToggleBranchView
    else
    begin
      DropNavGesture;
      NavigateToParent;
    end;
    Exit;
  end;
  if not VisualToActual(FocusIdx, ActualIndex) then
    Exit;

  if (ActualIndex >= 0) and (ActualIndex < Entries.Count) then
  begin
    Sel := Entries[ActualIndex];
    if SameText(Sel.IconKey, '#nethead') then
      Exit;
    if OpenBareRouter(Sel) then
    begin
      DropNavGesture;
      Exit;
    end;
    if SameText(Sel.IconKey, '#computer') or SameText(Sel.IconKey, '#router') or
       SameText(Sel.IconKey, '#ftp') or
       (StartsText('#stock:', Sel.IconKey) and
        (StartsText('network://', Sel.FullPath) or StartsText('ftp://', Sel.FullPath) or
         StartsText('ftps://', Sel.FullPath) or StartsText('sftp://', Sel.FullPath) or
         StartsText('http://', Sel.FullPath) or StartsText('https://', Sel.FullPath))) then
    begin
      Target := NetworkComputerTarget(Sel);
      if Target = '' then
        Exit;
      DropNavGesture;
      Navigate(Target);
      Exit;
    end;
    if StartsText('#shell:', Sel.IconKey) then
    begin
      var ShellId := StrToIntDef(Copy(Sel.IconKey, 8, 6), 0);
      if ShellId = 16 then
      begin
        DropNavGesture;
        ShowNotice(L('net.printer'));
        Exit;
      end;
      if ShellId = 52 then
      begin
        ShowNotice(L('net.fax'));
        Exit;
      end;
      if ShellId = 17 then
      begin
        if Trim(Sel.DisplayType) <> '' then
          ShowNotice(Sel.DisplayType)
        else
          ShowNotice(L('net.scan'));
        Exit;
      end;
    end;
    if Trim(Sel.FullPath) = '' then
      Exit;
    if (not Sel.IsDirectory) and IsVibeNetworkPath(GetCurrentPathImpl) and
       not IsUncPath(Sel.FullPath) then
    begin
      ShowNotice(L('panel.net.nofile'));
      Exit;
    end;
    if Sel.IsDirectory or IsArchiveFileName(Sel.Name) or IsArchiveFileName(Sel.FullPath) then
    begin
      DropNavGesture;
      Navigate(Sel.FullPath);
    end
    else
    begin
      var LocalFile: string;
      if IsRemotePath(Sel.FullPath) then
        OpenFileWithDefaultApp(Sel.FullPath)
      else if MaterializeFile(Sel.FullPath, LocalFile) then
        OpenFileWithDefaultApp(LocalFile)
      else
        OpenFileWithDefaultApp(Sel.FullPath);
    end;
  end;
end;


procedure TFilePanel.PanelMouseWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; var Handled: Boolean);
var
  SB: TVertScrollBox;
begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  if ssCtrl in Shift then
  begin
    StopWheelGlide;
    var CurZoom := ZoomPercent;
    var ZMin := MIN_ZOOM;
    var ZMax := MAX_ZOOM;
    if ViewMode = vmTiles then
    begin
      ZMin := MIN_TILE_ZOOM;
      ZMax := MAX_TILE_ZOOM;
    end;
    if WheelDelta > 0 then
      CurZoom := Min(ZMax, CurZoom + ZOOM_STEP)
    else
      CurZoom := Max(ZMin, CurZoom - ZOOM_STEP);
    ZoomPercent := CurZoom;
    KeepFocusVisible;
    Handled := True;
  end
  else if WheelGlideHeld then
  begin
    StopWheelGlide;
    Handled := True;
  end
  else
  begin
    var MaxY := SB.ContentBounds.Height - SB.Height;
    if MaxY < 1 then
    begin
      StopWheelGlide;
      Handled := True;
      Exit;
    end;
    FLockScroll := False;
    Inc(FLockGen);
    if not Assigned(FWheelTimer) or not FWheelTimer.Enabled then
    begin
      FWheelTarget := SB.ViewportPosition.Y;
      FWheelVel := 0;
    end;
    var Step := WheelDelta * WHEEL_SCALE;
    FWheelTarget := FWheelTarget - Step;
    FWheelVel := FWheelVel - Step * WHEEL_VEL_KICK;
    if FWheelTarget > MaxY then
    begin
      FWheelTarget := MaxY;
      FWheelVel := 0;
    end
    else if FWheelTarget < 0 then
    begin
      FWheelTarget := 0;
      FWheelVel := 0;
    end;
    if Assigned(FWheelTimer) and
       ((Abs(FWheelVel) >= 0.12) or
        (Abs(FWheelTarget - SB.ViewportPosition.Y) >= 0.5)) then
      FWheelTimer.Enabled := True;
    Handled := True;
  end;
end;

procedure TFilePanel.SetViewMode(AMode: TPanelViewMode);
begin
  ViewMode := AMode;
end;

function TFilePanel.CardHost: TFmxObject;
begin
  Result := FCard;
end;

function TFilePanel.FooterHost: TFmxObject;
begin
  if Assigned(FFooterPanel) and FFooterPanel.Visible and (FFooterPanel.Height >= 20) then
    Result := FFooterPanel
  else
    Result := nil;
end;

function TFilePanel.ViewButtonsLeft: Single;
var
  Box: TControl;
begin
  Result := 0;
  if not Assigned(FFooterPanel) then
    Exit;
  Box := nil;
  if Assigned(FBtnDetails) and (FBtnDetails.Parent is TControl) and
     (FBtnDetails.Parent.Parent = FFooterPanel) then
    Box := TControl(FBtnDetails.Parent);
  if Assigned(Box) and (Box.Position.X > 24) then
    Result := Box.Position.X
  else if FFooterPanel.Width > 140 then
    Result := FFooterPanel.Width - StatusStripReserve;
end;

function TFilePanel.StatusStripReserve: Single;
var
  Box: TControl;
begin
  Result := 102;
  if Assigned(FBtnDetails) and (FBtnDetails.Parent is TControl) and
     (TControl(FBtnDetails.Parent).Parent = FFooterPanel) then
  begin
    Box := TControl(FBtnDetails.Parent);
    Result := Box.Width + Box.Margins.Right;
  end;
  if Result < 6 then
    Result := 6;
end;

function TFilePanel.StatusCaption: string;
begin
  if Assigned(FStatusText) then
    Result := FStatusText.Text
  else
    Result := '';
end;

procedure TFilePanel.SetStatusRightInset(ARight: Single);
begin
  if not Assigned(FStatusText) then
    Exit;
  if ARight < 4 then
    ARight := 4;
  if Abs(FStatusText.Margins.Right - ARight) < 0.5 then
    Exit;
  FStatusText.Margins.Right := ARight;
  FStatusText.WordWrap := False;
  if ARight > 12 then
    FStatusText.TextSettings.Trimming := TTextTrimming.Word
  else
    FStatusText.TextSettings.Trimming := TTextTrimming.None;
end;

function TFilePanel.FooterOffset: Single;
begin
  if Assigned(FFooterPanel) and FFooterPanel.Visible then
    Result := FFooterPanel.Height
  else
    Result := 0;
end;

procedure TFilePanel.SetShowNetwork(AShow: Boolean);
begin
  if Assigned(FDriveBar) then
    FDriveBar.ShowNetwork := AShow;
end;

procedure TFilePanel.SetShowHiddenFiles(AShow: Boolean);
begin
  if FShowHiddenFiles = AShow then
    Exit;
  FShowHiddenFiles := AShow;
  if not FDestroying then
    Refresh('', True);
end;

procedure TFilePanel.ApplyShownFolderSizes;
var
  Sorting: Boolean;
begin
  if FDestroying then
    Exit;
  SyncFolderSizeRoot;
  if FShowFolderSizes then
    QueueFolderSizes(GetCurrentEntries)
  else if Assigned(GlobalFolderSizes) then
    GlobalFolderSizes.CancelWarm(Self);
  Sorting := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    (FTabs[FActiveTabIndex].SortField = sfSize);
  { Показ только включили: чисел ещё нет, полный пересорт лишь займёт UI.
    Таймер пересортирует, когда суммы начнут приходить. Выключение — сразу,
    папки снова нули. }
  if Sorting and not FShowFolderSizes then
    ResortActiveEntries(False)
  else if Sorting then
  begin
    FSizeSortPending := True;
    FSizeSortTick := 0;
  end;
  InvalidateView;
  UpdateStatusText;
end;

procedure TFilePanel.SetShowFolderSizes(AShow: Boolean);
begin
  SetFolderSizesShown(AShow);
  if FShowFolderSizes = AShow then
    Exit;
  FShowFolderSizes := AShow;
  FSizeSortPending := False;
  FSizePaintDue := False;
  if FDestroying then
    Exit;
  { Клик чекбокса в модальных настройках не ждёт обход. Очередь — следующий
    тик, после того как окно настроек перерисует себя. }
  FSizeModeDirty := True;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True
  else
    ApplyShownFolderSizes;
end;

procedure TFilePanel.ApplyUiSettings(const ASettings: TAppSettings);
var
  FontSize: Integer;
  FontChanged, ViewChanged, ChromeChanged, DriveChanged, NetChanged: Boolean;
  WantExplorer: Boolean;
begin
  FSettings := ASettings;
  if not Assigned(ASettings) then
    Exit;

  FontSize := ASettings.ListFontSize;
  if FontSize < 10 then
    FontSize := 13;
  FontChanged := FListFontSize <> FontSize;
  if FontChanged then
    FListFontSize := FontSize;

  NetChanged := Assigned(FDriveBar) and
    (FDriveBar.ShowNetwork <> ASettings.ShowNetworkButton);
  if NetChanged then
    FDriveBar.ShowNetwork := ASettings.ShowNetworkButton;

  DriveChanged := FShowDriveBar <> ASettings.ShowDriveBar;
  if DriveChanged then
    SetShowDriveBar(ASettings.ShowDriveBar);
  ChromeChanged := DriveChanged;
  if FShowDriveHome <> ASettings.ShowDriveHome then
  begin
    SetShowDriveHome(ASettings.ShowDriveHome);
    ChromeChanged := True;
  end;

  if Assigned(FCrumbsBox) then
    FCrumbsBox.Visible := not (Assigned(FPathEdit) and FPathEdit.Visible);

  if Assigned(FFooterPanel) then
  begin
    if (FFooterPanel.Visible <> ASettings.ShowStatusBar) or
       (ASettings.ShowStatusBar and (Abs(FFooterPanel.Height - 32) > 0.5)) or
       ((not ASettings.ShowStatusBar) and (FFooterPanel.Height > 0.5)) then
    begin
      FFooterPanel.Visible := ASettings.ShowStatusBar;
      if ASettings.ShowStatusBar then
        FFooterPanel.Height := 32
      else
        FFooterPanel.Height := 0;
      ChromeChanged := True;
    end;
  end;

  ViewChanged := False;
  if Assigned(FBtnDetails) and (FBtnDetails.Visible <> ASettings.ShowQuickAccess) then
  begin
    FBtnDetails.Visible := ASettings.ShowQuickAccess;
    ViewChanged := True;
  end;
  if Assigned(FBtnTiles) and (FBtnTiles.Visible <> ASettings.ShowQuickAccess) then
  begin
    FBtnTiles.Visible := ASettings.ShowQuickAccess;
    ViewChanged := True;
  end;
  if Assigned(FBtnQuickView) and
     (FBtnQuickView.Visible <> ASettings.ShowQuickAccess) then
  begin
    FBtnQuickView.Visible := ASettings.ShowQuickAccess;
    ViewChanged := True;
  end;
  SyncStatusButtons;

  if Assigned(FTabsBar) then
    FTabsBar.SetTabChrome(ASettings.ShowTabIcons, ASettings.EqualTabWidth);

  if ChromeChanged then
    UpdateChromeStackHeight;

  if FontChanged or ViewChanged then
  begin
    InvalidateColLayout;
    InvalidateView;
  end;

  if FShowHiddenFiles <> ASettings.ShowHiddenFiles then
    SetShowHiddenFiles(ASettings.ShowHiddenFiles);
  if FShowFolderSizes <> ASettings.ShowFolderSizes then
    SetShowFolderSizes(ASettings.ShowFolderSizes);

  WantExplorer := ASettings.MouseSelectMode = msmExplorer;
  if FExplorerMouse <> WantExplorer then
    SetExplorerMouse(WantExplorer);

  if DriveHomeIsOpen and (NetChanged or DriveChanged) then
    RebuildDriveHomeList;

  ApplyPreviewChrome;
end;

procedure TFilePanel.ApplyLanguage;
var
  I, J: Integer;
  E: TFileEntry;
  List: uFileModel.TFileEntryList;
begin
  if Assigned(FTabsBar) then
    for I := 0 to FTabs.Count - 1 do
      FTabsBar.SetTabInfo(I, DisplayNameForPath(FTabs[I].Path), FTabs[I].Path);
  for I := 0 to FTabs.Count - 1 do
  begin
    List := FTabs[I].Entries;
    if List = nil then
      Continue;
    for J := 0 to List.Count - 1 do
    begin
      E := List[J];
      if E.IsDirectory and (E.IconKey = '#dir') and (E.Extension = '') and
         (E.FreeBytes = 0) then
      begin
        E.DisplayType := L('model.folder');
        List[J] := E;
      end;
    end;
  end;
  UpdatePathLabel;
  SyncNetButtons;
  if Assigned(FDriveBar) then
    FDriveBar.ApplyLanguage;
  if DriveHomeIsOpen then
    RebuildDriveHomeList;
  if IsVibeNetworkPath(GetCurrentPathImpl) then
    PublishNetworkList
  else if IsThisPCPath(GetCurrentPathImpl) then
    Refresh('', True);
  UpdateStatusText;
  InvalidateColLayout;
  InvalidateView;
  if Assigned(FPreview) then
    FPreview.ApplyLanguage;
end;

procedure TFilePanel.ApplyTheme(const AColors: TThemeColors);
var
  PB: TPaintBox;
  I: Integer;
begin
  FColors := AColors;
  if Assigned(GlobalThumbCache) then
    GlobalThumbCache.RecolorWaves(AColors.SelectionColor);
  InvalidateColLayout;

  ApplyCardChrome;

  if Assigned(FFooterPanel) then
    FFooterPanel.Fill.Color := AColors.HeaderBackground;
  if Assigned(FStatusText) then
    FStatusText.TextSettings.FontColor := AColors.SubTextColor;

  if Assigned(FFooterPanel) then
    for I := 0 to FFooterPanel.ControlsCount - 1 do
      if (FFooterPanel.Controls[I] is TRectangle) and
         (TRectangle(FFooterPanel.Controls[I]).Tag = 1) then
        TRectangle(FFooterPanel.Controls[I]).Fill.Color := AColors.DividerColor;

  if Assigned(FPathAndHeader) then
  begin
    FPathAndHeader.Fill.Color := AColors.HeaderBackground;
    FPathAndHeader.Stroke.Kind := TBrushKind.None;
  end;
  if Assigned(FTopBar) then
  begin
    FTopBar.Fill.Color := TAlphaColors.Null;
    FTopBar.Stroke.Kind := TBrushKind.None;
  end;

  if Assigned(FNetBar) then
    FNetBar.Fill.Color := TAlphaColors.Null;
  if Assigned(FNetSubnet) then
    FNetSubnet.ApplyTheme(AColors);
  if Assigned(FNetAdd) then
    FNetAdd.ApplyTheme(AColors);
  if Assigned(FNetScan) then
    FNetScan.ApplyTheme(AColors);
  if Assigned(FNetStop) then
    FNetStop.ApplyTheme(AColors);
  if Assigned(FBtnBack) then
    FBtnBack.ApplyTheme(AColors);
  if Assigned(FBtnForward) then
    FBtnForward.ApplyTheme(AColors);
  if Assigned(FBtnHome) then
  begin
    FBtnHome.ApplyTheme(AColors);
    StyleHomeGlyph;
  end;
  if Assigned(FHomeCard) then
  begin
    FHomeCard.Fill.Color := AColors.CardBackground;
    FHomeCard.Stroke.Color := AColors.CardStroke;
    ApplyFluentShadow(FHomeShadow, AColors.IsDark);
  end;
  if Assigned(FHomeBar) then
    FHomeBar.ApplyTheme(AColors);
  if DriveHomeIsOpen then
    RebuildDriveHomeList;
  if Assigned(FRetryBtn) then
    FRetryBtn.ApplyTheme(AColors);
  UpdateHistoryButtons;

  if Assigned(FHeaderBar) then
  begin
    { Любая альфа меньше $FF уже лежит на FPathAndHeader.
      Вторая плашка той же краски делает заголовок колонок плотнее крошек.
      Стекло акрила ($70) и ползунок мики (~$C9) оба остаются одним слоем. }
    if TAlphaColorRec(AColors.HeaderBackground).A < 255 then
      FHeaderBar.Fill.Color := TAlphaColors.Null
    else
      FHeaderBar.Fill.Color := AColors.HeaderBackground;
  end;
  if Assigned(FHeaderPaint) then
    FHeaderPaint.Repaint;

  ApplyPathEditTheme;
  RebuildBreadcrumbs;

  if Assigned(FTabsBar) then
    FTabsBar.ApplyTheme(AColors);
  if Assigned(FDriveBar) then
  begin
    FDriveBar.ApplyTheme(AColors);
    FDriveBar.SetActivePath(GetCurrentPathImpl);
  end;

  if Assigned(FBtnDetails) and (FBtnDetails.ChildrenCount > 0) then
    TText(FBtnDetails.Children[0]).TextSettings.FontColor := AColors.TextColor;
  if Assigned(FBtnTiles) and (FBtnTiles.ChildrenCount > 0) then
    TText(FBtnTiles.Children[0]).TextSettings.FontColor := AColors.TextColor;
  if Assigned(FBtnQuickView) and (FBtnQuickView.ChildrenCount > 0) then
    TText(FBtnQuickView.Children[0]).TextSettings.FontColor := AColors.TextColor;
  if Assigned(FBtnBranch) and (FBtnBranch.ChildrenCount > 0) then
    TText(FBtnBranch.Children[0]).TextSettings.FontColor := AColors.TextColor;
  if Assigned(FPreview) then
    FPreview.ApplyTheme(AColors);

  UpdateViewButtons;

  for var Tab in FTabs do
  begin
    if Assigned(Tab.BgRect) then
    begin
      if TAlphaColorRec(AColors.PanelBackground).A < 255 then
        Tab.BgRect.Fill.Color := TAlphaColors.Null
      else
        Tab.BgRect.Fill.Color := AColors.PanelBackground;
    end;
    if Assigned(Tab.Scrollbar) then
      Tab.Scrollbar.ApplyTheme(AColors);
  end;

  PB := CurrentPaintBox;
  if Assigned(PB) then
    PB.Repaint;
end;

procedure TFilePanel.StyleHomeGlyph;
var
  Color: TAlphaColor;
  Hi, Hj: Integer;
  Node: TFmxObject;
begin
  if not Assigned(FBtnHome) then
    Exit;
  if FActive then
    Color := FColors.TextColor
  else
    Color := FColors.SubTextColor;
  for Hi := 0 to FBtnHome.ChildrenCount - 1 do
    for Hj := 0 to FBtnHome.Children[Hi].ChildrenCount - 1 do
    begin
      Node := FBtnHome.Children[Hi].Children[Hj];
      if Node is TText then
      begin
        TText(Node).Color := Color;
        TText(Node).TextSettings.FontColor := Color;
      end;
    end;
end;

procedure TFilePanel.SetActive(AIsActive: Boolean);
var
  PB: TPaintBox;
begin
  FActive := AIsActive;
  ApplyCardChrome;
  RebuildBreadcrumbs;
  StyleHomeGlyph;

  PB := CurrentPaintBox;
  if Assigned(PB) then
    PB.Repaint;
end;

function TFilePanel.HasSelection: Boolean;
begin
  Result := GetItemCount > 0;
end;

function TFilePanel.HasMultiSelection: Boolean;
var
  Sel: TList<Integer>;
begin
  Sel := GetCurrentSelectedIndices;
  Result := Assigned(Sel) and (Sel.Count > 0);
end;

procedure TFilePanel.StartInlineRename;
begin
  if IsRecycleBinPath(GetCurrentPathImpl) then
    Exit;
  if Assigned(FSelectionManager) then
    BeginInlineRename(FSelectionManager.CurrentIndex);
end;

function TFilePanel.IsInlineRenaming: Boolean;
begin
  Result := Assigned(FRenameEdit) and FRenameEdit.Visible;
end;

function TFilePanel.FocusPathAfterRemove(const ARemoved: TArray<string>): string;
var
  Entries: uFileModel.TFileEntryList;
  I, Start: Integer;

  function IsRemoved(const APath: string): Boolean;
  var
    S: string;
  begin
    Result := False;
    for S in ARemoved do
      if SameText(ExcludeTrailingPathDelimiter(S),
                  ExcludeTrailingPathDelimiter(APath)) then
        Exit(True);
  end;

begin
  Result := '';
  Entries := GetCurrentEntries;
  if not Assigned(Entries) or (Entries.Count = 0) then
    Exit;

  Start := 0;
  if Assigned(FSelectionManager) then
    if not VisualToActual(FSelectionManager.CurrentIndex, Start) then
      Start := 0;
  if Start < 0 then
    Start := 0;
  if Start >= Entries.Count then
    Start := Entries.Count - 1;

  for I := Start to Entries.Count - 1 do
    if not IsRemoved(Entries[I].FullPath) then
      Exit(Entries[I].FullPath);

  for I := Start - 1 downto 0 do
    if not IsRemoved(Entries[I].FullPath) then
      Exit(Entries[I].FullPath);
end;

procedure TFilePanel.CreateNewFolderInPlace;
var
  Created: string;
  Info: TLiveOpInfo;
  I, Visual: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  if IsRecycleBinPath(GetCurrentPathImpl) then
  begin
    ShowNotice(L('bin.nocopy'));
    Exit;
  end;
  Created := CreateNewFolder(GetCurrentPathImpl, L('panel.newfolder'));
  if Created = '' then
    Exit;
  Info := Default(TLiveOpInfo);
  Info.Kind := lokCopy;
  Info.Dest := Created;
  Info.Ok := True;
  Info.IsDir := True;
  Info.Size := 0;
  Info.Modified := Now;
  PublishLiveOp(Info);
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit;
  for I := 0 to Entries.Count - 1 do
    if SameText(ExcludeTrailingPathDelimiter(Entries[I].FullPath),
                ExcludeTrailingPathDelimiter(Created)) then
    begin
      Visual := VisualFromActual(I);
      if Assigned(FSelectionManager) then
        FSelectionManager.CurrentIndex := Visual;
      { Сначала в кадр, потом поле имени: сдвиг прокрутки закрывает переименование. }
      KeepFocusVisible;
      InvalidateView;
      BeginInlineRename(Visual);
      Break;
    end;
end;



function TFilePanel.SelectedEntry: TFileEntry;
var
  Entries: TFileEntryList;
  CurrentIdx: Integer;
begin
  Entries := GetCurrentEntries;
  if Assigned(Entries) and Assigned(FSelectionManager) and
     VisualToActual(FSelectionManager.CurrentIndex, CurrentIdx) then
    Exit(Entries[CurrentIdx]);

  // Так как TFileEntry — это record, возвращаем пустой дефолтный экземпляр вместо nil
  Result := Default(TFileEntry);
end;


function TFilePanel.SelectedEntries: TArray<TFileEntry>;
var
  SelectedIndices: TList<Integer>;
  Entries: TFileEntryList;
  I: Integer;
  LList: TList<TFileEntry>;
  Idx, ActualIndex: Integer;
begin
  LList := TList<TFileEntry>.Create;
  try
    SelectedIndices := GetCurrentSelectedIndices; // Индексы мультивыделения
    Entries := GetCurrentEntries;                 // Список всех записей в панели

    if Assigned(SelectedIndices) and (SelectedIndices.Count > 0) then
    begin
      // 1. Если есть мультивыделение — берем все отмеченные файлы
      for I := 0 to SelectedIndices.Count - 1 do
      begin
        Idx := SelectedIndices[I];
        if not VisualToActual(Idx, ActualIndex) then
          Continue;
        if Assigned(Entries) then
          LList.Add(Entries[ActualIndex]);
      end;
    end
    else
    begin
      if Assigned(FSelectionManager) then
      begin
        Idx := FSelectionManager.CurrentIndex;
        if VisualToActual(Idx, ActualIndex) and Assigned(Entries) then
          LList.Add(Entries[ActualIndex]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TFilePanel.MoveSelection(Delta: Integer; Shift: TShiftState);
var
  TotalCount, NewIdx: Integer;
  SB: TVertScrollBox;
  PB: TPaintBox;
  Entries: uFileModel.TFileEntryList;
  SelectedIndicesRef: TList<Integer>;
begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  Entries := GetCurrentEntries;
  SelectedIndicesRef := GetCurrentSelectedIndices;
  if not Assigned(Entries) or not Assigned(SelectedIndicesRef) then Exit;

  TotalCount := VisualCount;
  if TotalCount = 0 then Exit;

  if FSelectionManager.AnchorIndex < 0 then
    FSelectionManager.AnchorIndex := FSelectionManager.CurrentIndex;

  NewIdx := Max(0, Min(TotalCount - 1, FSelectionManager.CurrentIndex + Delta));
  FSelectionManager.CurrentIndex := NewIdx;

  if ssShift in Shift then
  begin
    FSelectionManager.SelectRange(FSelectionManager.AnchorIndex, FSelectionManager.CurrentIndex, False);
  end
  else
  begin
    FSelectionManager.AnchorIndex := NewIdx;
   // FSelectionManager.DeselectAll;
   // SetItemSelected(NewIdx, True);
  end;

  EnsureIndexVisible(NewIdx);

  PB := CurrentPaintBox;
  if Assigned(PB) then
    PB.Repaint;

  UpdateStatusText;
  NotifyCursorChange;
end;

procedure TFilePanel.MoveSelectionGrid(DeltaX, DeltaY: Integer; Shift: TShiftState);
var
  TotalCount, NewIdx, Cols, TS: Integer;
  TileH, SlotW, PadX: Single;
  SB: TVertScrollBox;
  PB: TPaintBox;
  Entries: uFileModel.TFileEntryList;
  SelectedIndicesRef: TList<Integer>;
begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  Entries := GetCurrentEntries;
  SelectedIndicesRef := GetCurrentSelectedIndices;
  if not Assigned(Entries) or not Assigned(SelectedIndicesRef) then Exit;

  TotalCount := VisualCount;
  if TotalCount = 0 then Exit;

  GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);

  if FSelectionManager.AnchorIndex < 0 then
    FSelectionManager.AnchorIndex := FSelectionManager.CurrentIndex;

  if DeltaY <> 0 then
    NewIdx := FSelectionManager.CurrentIndex + (DeltaY * Cols)
  else
    NewIdx := FSelectionManager.CurrentIndex + DeltaX;

  NewIdx := Max(0, Min(TotalCount - 1, NewIdx));
  FSelectionManager.CurrentIndex := NewIdx;

  if ssShift in Shift then
  begin
    FSelectionManager.SelectRange(FSelectionManager.AnchorIndex, FSelectionManager.CurrentIndex, False);
  end
  else
  begin
    FSelectionManager.AnchorIndex := NewIdx;
   // FSelectionManager.DeselectAll;
    //SetItemSelected(NewIdx, True);
  end;

  EnsureIndexVisible(NewIdx);

  PB := CurrentPaintBox;
  if Assigned(PB) then
    PB.Repaint;
  NotifyCursorChange;
end;

procedure TFilePanel.OpenSelected;
begin
  PaintBoxDblClick(nil);
end;

procedure TFilePanel.GoBack;
begin
  if IsSearchView then
  begin
    var Tab := FTabs[FActiveTabIndex];
    Tab.SearchView := False;
    Tab.Loaded := False;
    FTabs[FActiveTabIndex] := Tab;
    Refresh('', False);
    Exit;
  end;
  if IsBranchView then
  begin
    ToggleBranchView;
    Exit;
  end;
  if HasParentDirectory then
    NavigateToParent;
end;

function TFilePanel.IsBranchView: Boolean;
begin
  Result := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    FTabs[FActiveTabIndex].BranchView;
end;

function TFilePanel.IsSearchView: Boolean;
begin
  Result := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    FTabs[FActiveTabIndex].SearchView;
end;

procedure TFilePanel.ShowSearchHits(const ARoot: string; AList: uFileModel.TFileEntryList);
var
  Tab: TFileTab;
  Root: string;
begin
  if AList = nil then
    Exit;
  Root := ARoot;
  if (Root = '') or not IsBrowsablePath(Root) then
    Root := GetCurrentPathImpl;
  if FTabs.Count = 0 then
    DoAddTab(Root, True);
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
  begin
    AList.Free;
    Exit;
  end;
  EndInlineRename(False);
  Tab := FTabs[FActiveTabIndex];
  Tab.Path := Root;
  Tab.SearchView := True;
  Tab.BranchView := False;
  Tab.Loaded := True;
  Tab.Stale := False;
  Tab.CursorIndex := 0;
  Tab.CursorPath := '';
  FTabs[FActiveTabIndex] := Tab;
  FTabsBar.SetTabInfo(FActiveTabIndex, DisplayNameForPath(Root), Root);
  if Assigned(FSelectionManager) then
  begin
    var SelIndices := GetCurrentSelectedIndices;
    if Assigned(SelIndices) then
      SelIndices.Clear;
    FSelectionManager.ResetState(0);
  end;
  ApplyLoadedList(Root, AList, '', False, nil, '');
  UpdatePathLabel;
  SyncDriveBar;
  if Assigned(FOnPathChanged) then
    FOnPathChanged(Self, Root);
  WatchCurrentPath;
end;

procedure TFilePanel.ToggleBranchView;
var
  Tab: TFileTab;
  Path, Arc, Inner: string;
begin
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
    Exit;
  if IsRecycleBinPath(GetCurrentPathImpl) then
    Exit;
  if IsPathEditing or IsInlineRenaming then
    Exit;
  Path := GetCurrentPathImpl;
  if Path = '' then
    Exit;
  if not FTabs[FActiveTabIndex].BranchView then
  begin
    if IsVibeNetworkPath(Path) or IsUncPath(Path) or IsRemotePath(Path) then
      Exit;
    if IsThisPCPath(Path) then
    begin
      ShowNotice(L('panel.branch.thispc'));
      Exit;
    end;
    if IsVirtualShellPath(Path) and
       (not UiSkipNetworkTouch(Path)) and (not TDirectory.Exists(Path)) and
       not (SplitArchivePath(Path, Arc, Inner) and IsArchiveFileName(Arc)) then
    begin
      ShowNotice(L('panel.branch.here'));
      Exit;
    end;
  end;
  Tab := FTabs[FActiveTabIndex];
  Tab.BranchView := not Tab.BranchView;
  Tab.Loaded := False;
  FTabs[FActiveTabIndex] := Tab;
  Refresh('', False);
  SyncStatusButtons;
end;

procedure TFilePanel.StyleHistBtn(ABtn: TFluentButton; AEnabled: Boolean);
begin
  if ABtn = nil then
    Exit;
  ABtn.Enabled := AEnabled;
  ABtn.HitTest := AEnabled;
  if AEnabled then
    ABtn.Opacity := 1
  else
    ABtn.Opacity := 0.32;
end;

function TFilePanel.CanHistoryBack: Boolean;
begin
  Result := (FTabs.Count > 0) and (FActiveTabIndex >= 0) and
    (FActiveTabIndex < FTabs.Count) and (FTabs[FActiveTabIndex].HistoryIndex > 0);
end;

function TFilePanel.CanHistoryForward: Boolean;
begin
  Result := (FTabs.Count > 0) and (FActiveTabIndex >= 0) and
    (FActiveTabIndex < FTabs.Count) and
    (FTabs[FActiveTabIndex].HistoryIndex < High(FTabs[FActiveTabIndex].History));
end;

procedure TFilePanel.UpdateHistoryButtons;
begin
  StyleHistBtn(FBtnBack, CanHistoryBack);
  StyleHistBtn(FBtnForward, CanHistoryForward);
end;

procedure TFilePanel.RecordHistory(const APath: string);
var
  Tab: TFileTab;
  P: string;
  Idx: Integer;
begin
  if FHistorySilent or (FTabs.Count = 0) then
    Exit;
  P := NormDirHistoryPath(APath);
  if P = '' then
    Exit;
  Tab := FTabs[FActiveTabIndex];
  Idx := Tab.HistoryIndex;
  if (Length(Tab.History) > 0) and (Idx >= 0) and (Idx <= High(Tab.History)) and
     SameDirHistoryPath(Tab.History[Idx], P) then
  begin
    UpdateHistoryButtons;
    Exit;
  end;
  if Idx < High(Tab.History) then
    SetLength(Tab.History, Idx + 1);
  Tab.History := Tab.History + [P];
  if Length(Tab.History) > MAX_DIR_HISTORY then
  begin
    Delete(Tab.History, 0, Length(Tab.History) - MAX_DIR_HISTORY);
  end;
  Tab.HistoryIndex := High(Tab.History);
  FTabs[FActiveTabIndex] := Tab;
  UpdateHistoryButtons;
end;

procedure TFilePanel.HistoryGo(ADelta: Integer);
var
  Tab: TFileTab;
  NewIdx: Integer;
  FromPath, Target: string;
begin
  if FTabs.Count = 0 then
    Exit;
  CancelPathEdit;
  EndInlineRename(False);
  Tab := FTabs[FActiveTabIndex];
  NewIdx := Tab.HistoryIndex + ADelta;
  if (NewIdx < 0) or (NewIdx > High(Tab.History)) then
    Exit;
  FromPath := GetCurrentPathImpl;
  Target := Tab.History[NewIdx];
  Tab.HistoryIndex := NewIdx;
  FTabs[FActiveTabIndex] := Tab;
  FHistoryClearSel := True;
  FHistorySilent := True;
  try
    Navigate(Target, FromPath);
  finally
    FHistorySilent := False;
  end;
  UpdateHistoryButtons;
end;

procedure TFilePanel.HistoryBack;
begin
  HistoryGo(-1);
end;

procedure TFilePanel.HistoryForward;
begin
  HistoryGo(1);
end;

procedure TFilePanel.EnsureIndexVisible(AIndex: Integer);
var
  SB: TVertScrollBox;
  TotalCount, EffectiveCols, Row, TS: Integer;
  VPos, ViewH, ItemTop, ItemBot, ItemSize, MaxVPos: Single;
  TileH, SlotW, PadX: Single;
  Entries: uFileModel.TFileEntryList;
begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;
  if AIndex < 0 then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;
  if TotalCount <= 0 then Exit;
  if AIndex >= TotalCount then
    AIndex := TotalCount - 1;

  if ViewMode = vmDetails then
  begin
    EffectiveCols := 1;
    ItemSize := RowHeight;
  end
  else
  begin
    GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), EffectiveCols, TS, TileH, SlotW, PadX);
    ItemSize := TileH;
  end;

  if ItemSize <= 0 then Exit;

  Row := AIndex div EffectiveCols;
  ItemTop := Row * ItemSize;
  ItemBot := ItemTop + ItemSize;

  VPos := SB.ViewportPosition.Y;
  ViewH := SB.Height;

  if ItemSize >= ViewH then
    VPos := ItemTop
  else if ItemTop < VPos then
    VPos := ItemTop
  else if ItemBot > VPos + ViewH then
    VPos := ItemBot - ViewH
  else
    Exit;

  MaxVPos := Max(0.0, SB.ContentBounds.Height - ViewH);
  VPos := Max(0.0, Min(VPos, MaxVPos));

  SB.ViewportPosition := TPointF.Create(0, VPos);
end;

procedure TFilePanel.PanelonResize(Sender: TObject);
begin
  if FLockScroll then
    RestoreScrollPosition;
end;

function TFilePanel.GetFocusedEntry(out AEntry: TFileEntry): Boolean;
var
  Entries: TFileEntryList;
  Idx, ActualIndex: Integer;
begin
  Result := False;
  if not Assigned(FSelectionManager) then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  Idx := FSelectionManager.CurrentIndex;
  if not VisualToActual(Idx, ActualIndex) then
    Exit;

  if (ActualIndex >= 0) and (ActualIndex < Entries.Count) then
  begin
    AEntry := Entries[ActualIndex];
    Result := True; // Успешно нашли файл под фокусом
  end;
end;

function TFilePanel.HandleSelectionKey(var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if Assigned(FSelectionManager) then
    Result := FSelectionManager.KeyDown(AKey, AShift);
  if Result then
    UpdateStatusText;
end;

procedure TFilePanel.MoveHome(const AShift: TShiftState);
var
  TotalCount: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;

  if TotalCount > 0 then
    MoveSelection(0 - FSelectionManager.CurrentIndex, AShift);
end;

procedure TFilePanel.MoveEnd(const AShift: TShiftState);
var
  TotalCount: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;

  if TotalCount > 0 then
    MoveSelection((TotalCount - 1) - FSelectionManager.CurrentIndex, AShift);
end;

procedure TFilePanel.MovePage(ADirection: Integer; const AShift: TShiftState);
var
  VisibleRows: Integer;
  RH: Single;
  SB: TVertScrollBox;
begin
  SB := CurrentScrollBox;
  if SB = nil then Exit;

  if ViewMode = vmDetails then
  begin
    RH := RowHeight;
    if RH > 0 then
      VisibleRows := Max(1, Trunc(SB.Height / RH) - 1)
    else
      VisibleRows := 10;
  end
  else
  begin
    // Для режима плиток берем примерное число видимых элементов на странице
    VisibleRows := 12;
  end;

  MoveSelection(ADirection * VisibleRows, AShift);
end;

procedure TFilePanel.ToggleCurrentAndMove(AMove: Boolean);
var
  Idx: Integer;
  SelectedIndicesRef: TList<Integer>;
  TotalCount: Integer;
  Entries: uFileModel.TFileEntryList;
begin
  if not Assigned(FSelectionManager) then Exit;

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then Exit;

  TotalCount := VisualCount;

  Idx := FSelectionManager.CurrentIndex;

  // Защита от выхода за границы и от попытки выделить папку ".." (индекс 0)
  if HasParentDirectory and (Idx = 0) then Exit;
  if (Idx < 0) or (Idx >= TotalCount) then Exit;

  SelectedIndicesRef := GetCurrentSelectedIndices;
  if not Assigned(SelectedIndicesRef) then Exit;

  // Инвертируем выбор текущего элемента (добавляем или удаляем из списка мультивыделения)
  if SelectedIndicesRef.Contains(Idx) then
    SelectedIndicesRef.Remove(Idx)
  else
    SelectedIndicesRef.Add(Idx);

  { Insert сдвигает курсор. Пробел оставляет его на том же файле. }
  if AMove then
    if ViewMode = vmDetails then
      MoveSelection(1, [])
    else
      MoveSelectionGrid(0, 1, []);

  // Перерисовываем панель, чтобы сразу увидеть изменения
  Repaint;
end;

procedure TFilePanel.ClearSelection;
var
  SelIndices: TList<Integer>;
begin
  SelIndices := GetCurrentSelectedIndices;
  if Assigned(SelIndices) then
    SelIndices.Clear;
  if Assigned(FSelectionManager) then
    FSelectionManager.DeselectAll;
  UpdateStatusText;
  InvalidateView;
end;

procedure TFilePanel.SelectAllItems;
begin
  if Assigned(FSelectionManager) then
    FSelectionManager.SelectAll;
  UpdateStatusText;
end;

procedure TFilePanel.InvertSelection;
begin
  if Assigned(FSelectionManager) then
    FSelectionManager.InvertSelection;
  UpdateStatusText;
end;

procedure TFilePanel.SelectByWildcard(const AMask: string; ASelect: Boolean);
begin
  if Assigned(FSelectionManager) then
    FSelectionManager.SelectByWildcard(AMask, ASelect);
  UpdateStatusText;
end;

procedure TFilePanel.SelectSameExtension(ASelect: Boolean);
var
  Ext: string;
  Idx: Integer;
begin
  if not Assigned(FSelectionManager) then
    Exit;
  Idx := FSelectionManager.CurrentIndex;
  Ext := GetItemExtension(Idx);
  FSelectionManager.SelectByMask(Ext, ASelect);
  UpdateStatusText;
end;

procedure TFilePanel.SelectFilesOnly;
begin
  if Assigned(FSelectionManager) then
    FSelectionManager.SelectFilesOnly;
  UpdateStatusText;
end;

procedure TFilePanel.SelectFoldersOnly;
begin
  if Assigned(FSelectionManager) then
    FSelectionManager.SelectFoldersOnly;
  UpdateStatusText;
end;

procedure TFilePanel.CompareDirectories(AOther: TFilePanel);
var
  Mine, Theirs: uFileModel.TFileEntryList;
  Map: TDictionary<string, TFileEntry>;
  I, Visual, Marked: Integer;
  E, O: TFileEntry;
  Unique, Differ: Boolean;
begin
  if not Assigned(AOther) or not Assigned(FSelectionManager) then
    Exit;
  Mine := GetCurrentEntries;
  Theirs := AOther.GetCurrentEntries;
  if not Assigned(Mine) or not Assigned(Theirs) then
    Exit;
  FSelectionManager.DeselectAll;
  Map := TDictionary<string, TFileEntry>.Create;
  try
    for I := 0 to Theirs.Count - 1 do
      Map.AddOrSetValue(LowerCase(Theirs[I].Name), Theirs[I]);
    Marked := 0;
    for I := 0 to Mine.Count - 1 do
    begin
      E := Mine[I];
      Visual := VisualFromActual(I);
      if Visual < 0 then
        Continue;
      Unique := not Map.TryGetValue(LowerCase(E.Name), O);
      Differ := False;
      if not Unique and not E.IsDirectory and not O.IsDirectory then
        Differ := (E.Size <> O.Size) or (Abs(E.Modified - O.Modified) > (2 / 86400));
      if Unique or Differ then
      begin
        SetItemSelected(Visual, True);
        Inc(Marked);
      end;
    end;
  finally
    Map.Free;
  end;
  InvalidateView;
  UpdateStatusText;
  if Marked = 0 then
    ShowNotice(L('panel.compare.same'))
  else
    ShowNotice(Lf('panel.compare.diff', [Marked]));
end;

function TFilePanel.FocusByMask(const AMask: string): Boolean;
var
  I, VisualIdx: Integer;
  Entries: uFileModel.TFileEntryList;
  Pattern: string;
begin
  Result := False;
  Pattern := Trim(AMask);
  if Pattern = '' then
    Exit;
  if (Pos('*', Pattern) = 0) and (Pos('?', Pattern) = 0) then
    Pattern := '*' + Pattern + '*';

  Entries := GetCurrentEntries;
  if not Assigned(Entries) then
    Exit;

  for I := 0 to Entries.Count - 1 do
    if MatchesMask(Entries[I].Name, Pattern) then
    begin
      VisualIdx := VisualFromActual(I);
      if VisualIdx < 0 then
        Continue;
      if Assigned(FSelectionManager) then
        FSelectionManager.CurrentIndex := VisualIdx;
      EnsureIndexVisible(VisualIdx);
      InvalidateView;
      NotifyCursorChange;
      Result := True;
      Exit;
    end;
end;

procedure TFilePanel.DeselectByPath(const APath: string);
var
  Entries: uFileModel.TFileEntryList;
  SelectedIndicesRef: TList<Integer>;
  I, VisualIdx: Integer;
  Want, Have: string;
begin
  if not Assigned(FSelectionManager) then Exit;
  Entries := GetCurrentEntries;
  SelectedIndicesRef := GetCurrentSelectedIndices;
  if not Assigned(Entries) or not Assigned(SelectedIndicesRef) then Exit;
  if APath = '' then Exit;

  Want := ExcludeTrailingPathDelimiter(APath);
  VisualIdx := -1;
  for I := 0 to Entries.Count - 1 do
  begin
    Have := ExcludeTrailingPathDelimiter(Entries[I].FullPath);
    if SameText(Have, Want) then
    begin
      VisualIdx := VisualFromActual(I);
      Break;
    end;
  end;

  if VisualIdx <> -1 then
  begin
    SelectedIndicesRef.Remove(VisualIdx);
    InvalidateView;
  end;
end;

procedure TFilePanel.ApplyLiveOp(const AInfo: TLiveOpInfo);
var
  I, J, K: Integer;
  Tab: TFileTab;
  SrcParent, DstParent, Focus, Key, Name: string;
  Sel: TStringList;
  HaveSrc, Changed, ActiveChanged, Touched: Boolean;
  SrcEntry, E: TFileEntry;

  function ParentOf(const AFull: string): string;
  begin
    Result := ExcludeTrailingPathDelimiter(
      ExtractFilePath(ExcludeTrailingPathDelimiter(AFull)));
  end;

  function FindEntryAnywhere(const AFull: string; out AEntry: TFileEntry): Boolean;
  var
    P: TFilePanel;
    TI, EI: Integer;
    Want: string;
  begin
    Result := False;
    AEntry := Default(TFileEntry);
    Want := ExcludeTrailingPathDelimiter(AFull);
    if (Want = '') or (GFilePanels = nil) then
      Exit;
    for P in GFilePanels do
    begin
      if (P = nil) or P.FDestroying or (P.FTabs = nil) then
        Continue;
      for TI := 0 to P.FTabs.Count - 1 do
      begin
        if not Assigned(P.FTabs[TI].Entries) then
          Continue;
        for EI := 0 to P.FTabs[TI].Entries.Count - 1 do
          if SameText(ExcludeTrailingPathDelimiter(
               P.FTabs[TI].Entries[EI].FullPath), Want) then
          begin
            AEntry := P.FTabs[TI].Entries[EI];
            Exit(True);
          end;
      end;
    end;
  end;

  procedure PaintRow(var ARow: TFileEntry);
  begin
    ARow.LivePin := True;
    ARow.Extension := ExtractFileExt(ARow.Name);
    PrepareFileEntry(ARow);
    if ARow.IsDirectory and
       (IsRemotePath(ARow.FullPath) or UiSkipNetworkTouch(ARow.FullPath)) then
      ARow.NeedsCustomIcon := False;
  end;

begin
  if FDestroying or not AInfo.Ok then
    Exit;
  SrcParent := ParentOf(AInfo.Source);
  DstParent := ParentOf(AInfo.Dest);
  HaveSrc := False;
  if AInfo.Size < 0 then
    HaveSrc := FindEntryAnywhere(AInfo.Source, SrcEntry);
  ActiveChanged := False;
  for I := 0 to FTabs.Count - 1 do
  begin
    Tab := FTabs[I];
    if Tab.SearchView then
      Continue;
    Changed := False;
    Sel := TStringList.Create;
    Sel.CaseSensitive := False;
    try
      if I = FActiveTabIndex then
        FFilterReady := False;
      CaptureTabSelection(I, Sel, Focus);
      if ((AInfo.Kind = lokDelete) or (AInfo.Kind = lokMove)) and
         (AInfo.Source <> '') and SameDirHistoryPath(Tab.Path, SrcParent) and
         Assigned(Tab.Entries) then
      begin
        Key := ExcludeTrailingPathDelimiter(AInfo.Source);
        for J := 0 to Tab.Entries.Count - 1 do
          if SameText(ExcludeTrailingPathDelimiter(Tab.Entries[J].FullPath), Key) then
          begin
            if SameText(ExcludeTrailingPathDelimiter(Focus), Key) then
            begin
              if J < Tab.Entries.Count - 1 then
                Focus := Tab.Entries[J + 1].FullPath
              else if J > 0 then
                Focus := Tab.Entries[J - 1].FullPath
              else
                Focus := '';
            end;
            for K := Sel.Count - 1 downto 0 do
              if SameText(ExcludeTrailingPathDelimiter(Sel[K]), Key) then
                Sel.Delete(K);
            Tab.Entries.Delete(J);
            Changed := True;
            Break;
          end;
      end;
      if (AInfo.Kind = lokRename) and (AInfo.Source <> '') and (AInfo.Dest <> '') and
         SameDirHistoryPath(Tab.Path, SrcParent) and Assigned(Tab.Entries) then
      begin
        Key := ExcludeTrailingPathDelimiter(AInfo.Source);
        for J := 0 to Tab.Entries.Count - 1 do
          if SameText(ExcludeTrailingPathDelimiter(Tab.Entries[J].FullPath), Key) then
          begin
            E := Tab.Entries[J];
            E.FullPath := AInfo.Dest;
            E.Name := ExtractFileName(ExcludeTrailingPathDelimiter(AInfo.Dest));
            PaintRow(E);
            Tab.Entries[J] := E;
            if SameText(ExcludeTrailingPathDelimiter(Focus), Key) then
              Focus := AInfo.Dest;
            for K := 0 to Sel.Count - 1 do
              if SameText(ExcludeTrailingPathDelimiter(Sel[K]), Key) then
                Sel[K] := AInfo.Dest;
            Changed := True;
            Break;
          end;
      end;
      if (AInfo.Kind in [lokCopy, lokMove]) and (AInfo.Dest <> '') and
         SameDirHistoryPath(Tab.Path, DstParent) then
      begin
        if not Assigned(Tab.Entries) then
          Tab.Entries := uFileModel.TFileEntryList.Create;
        Name := ExtractFileName(ExcludeTrailingPathDelimiter(AInfo.Dest));
        Key := ExcludeTrailingPathDelimiter(AInfo.Dest);
        Touched := False;
        for J := 0 to Tab.Entries.Count - 1 do
          if SameText(ExcludeTrailingPathDelimiter(Tab.Entries[J].FullPath), Key) or
             SameText(Tab.Entries[J].Name, Name) then
          begin
            E := Tab.Entries[J];
            E.Name := Name;
            E.FullPath := AInfo.Dest;
            if AInfo.Size >= 0 then
            begin
              E.IsDirectory := AInfo.IsDir;
              E.Size := AInfo.Size;
              if AInfo.Modified <> 0 then
                E.Modified := AInfo.Modified;
            end
            else if HaveSrc then
            begin
              E.IsDirectory := SrcEntry.IsDirectory;
              E.Size := SrcEntry.Size;
              if SrcEntry.Modified <> 0 then
                E.Modified := SrcEntry.Modified;
            end
            else
              E.IsDirectory := AInfo.IsDir;
            PaintRow(E);
            Tab.Entries[J] := E;
            Touched := True;
            Break;
          end;
        if not Touched then
        begin
          E := Default(TFileEntry);
          E.Name := Name;
          E.FullPath := AInfo.Dest;
          if (AInfo.Size < 0) and HaveSrc then
          begin
            E.IsDirectory := SrcEntry.IsDirectory;
            E.Size := SrcEntry.Size;
            E.Modified := SrcEntry.Modified;
            E.Attributes := SrcEntry.Attributes;
            E.IsHidden := SrcEntry.IsHidden;
            E.IsSystem := SrcEntry.IsSystem;
          end
          else
          begin
            E.IsDirectory := AInfo.IsDir;
            if AInfo.Size > 0 then
              E.Size := AInfo.Size
            else
              E.Size := 0;
            E.Modified := AInfo.Modified;
          end;
          PaintRow(E);
          Tab.Entries.Add(E);
        end;
        Changed := True;
      end;
      if Changed then
      begin
        Tab.Loaded := True;
        Tab.Stale := False;
        if Assigned(Tab.Entries) then
          SortEntries(Tab.Entries, Tab.SortField, Tab.SortAsc);
        FTabs[I] := Tab;
        RestoreTabSelection(I, Tab.Entries, Sel, Focus, I = FActiveTabIndex);
        if I = FActiveTabIndex then
          ActiveChanged := True;
      end;
    finally
      Sel.Free;
    end;
  end;
  if ActiveChanged then
  begin
    if FNameFilter <> '' then
      CommitNameFilter(False)
    else
    begin
      UpdateStatusText;
      RebuildContent;
    end;
    { Сортування за іменем виводить перейменований файл з кадру. }
    if AInfo.Kind = lokRename then
      KeepFocusVisible;
    InvalidateView;
    { Своя копія лишає той самий діапазон і розмір плитки, тож ключ збігається
      і новий шлях не замовляється. Порожній ключ і RefreshThumbs беруть
      видимі плитки одразу, без ресайзу і скролу. }
    if (ViewMode = vmTiles) and not FDestroying then
    begin
      FThumbKey := '';
      FWarmDone := False;
      RefreshThumbs;
    end
    else if Assigned(FThumbTimer) and not FDestroying then
      FThumbTimer.Enabled := True;
  end;
end;

procedure TFilePanel.BindDragEvents(AControl: TControl);
begin
  if AControl = nil then
    Exit;
  AControl.OnDragOver := PanelDragOver;
  AControl.OnDragDrop := PanelDragDrop;
  AControl.OnDragLeave := PanelDragLeave;
end;

function TFilePanel.CollectDragPaths: TArray<string>;
var
  Entries: TArray<TFileEntry>;
  I, N: Integer;
  Focused: TFileEntry;
begin
  Entries := SelectedEntries;
  SetLength(Result, Length(Entries));
  N := 0;
  for I := 0 to High(Entries) do
    if Entries[I].FullPath <> '' then
    begin
      Result[N] := Entries[I].FullPath;
      Inc(N);
    end;
  SetLength(Result, N);
  if (Length(Result) = 0) and GetFocusedEntry(Focused) and (Focused.FullPath <> '') then
  begin
    SetLength(Result, 1);
    Result[0] := Focused.FullPath;
  end;
end;

function TFilePanel.FileListsEquivalent(A, B: uFileModel.TFileEntryList): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (A = nil) or (B = nil) then
    Exit;
  if A.Count <> B.Count then
    Exit;
  for I := 0 to A.Count - 1 do
  begin
    if not SameText(A[I].FullPath, B[I].FullPath) then
      Exit;
    if A[I].IsDirectory <> B[I].IsDirectory then
      Exit;
    if A[I].Size <> B[I].Size then
      Exit;
    if Abs(A[I].Modified - B[I].Modified) >= (2.1 / 86400.0) then
      Exit;
    if A[I].IsHidden <> B[I].IsHidden then
      Exit;
  end;
  Result := True;
end;

procedure TFilePanel.RefreshThumbs;
var
  IconKey: string;
  Bucket: TIconBucket;
begin
  if FDestroying then
    Exit;
  Bucket := SelectIconBucket(CurrentIconTarget);
  IconKey := GetCurrentPathImpl + #1 + IntToStr(Ord(Bucket)) + #1 +
    FormatFloat('0.00', IconSceneScale);
  if IconKey <> FThumbIconKey then
  begin
    FThumbIconKey := IconKey;
    if Assigned(GlobalIconCache) and not IsRemotePath(GetCurrentPathImpl) and
       not IsVibeNetworkRoot(GetCurrentPathImpl) then
      GlobalIconCache.PrefetchTypes(GetCurrentEntries, Bucket, IconSceneScale);
  end;
  if Assigned(FThumbTimer) then
    FThumbTimer.Enabled := True;
  OrderVisibleThumbs;
end;

function TFilePanel.ThumbOrderRange(out AStart, AEnd: Integer): Boolean;
var
  SB: TVertScrollBox;
  Cols, TS, Total: Integer;
  TileH, SlotW, PadX, VPos, ViewH: Single;
begin
  AStart := 0;
  AEnd := -1;
  Result := False;
  if FDestroying or (ViewMode <> vmTiles) or (TileSize < 64) then
    Exit;
  SB := CurrentScrollBox;
  if SB = nil then
    Exit;
  Total := VisualCount;
  Result := True;
  if Total <= 0 then
    Exit;
  GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
  if (Cols <= 0) or (TileH <= 0) then
  begin
    Result := False;
    Exit;
  end;
  VPos := SB.ViewportPosition.Y;
  ViewH := SB.Height;
  { Как отрисовка: видимые ряды и ещё два ряда снизу. «..» отсекает VisualToActual. }
  AStart := Max(0, Floor(VPos / TileH) * Cols);
  AEnd := Min(Total - 1, Ceil((VPos + ViewH) / TileH) * Cols + Cols * 2);
  if AEnd < AStart then
    AEnd := -1;
end;

procedure TFilePanel.OrderVisibleThumbs;
const
  RemoteCap = 24;
var
  Paths, Hints: TList<string>;
  Entries: uFileModel.TFileEntryList;
  Entry: TFileEntry;
  StartIdx, EndIdx, I, Actual, Added, Cap: Integer;
  Key: string;
  Allowed: Boolean;
begin
  if FDestroying or not Assigned(GlobalThumbCache) or
     GlobalThumbCache.ShuttingDown or not GlobalThumbCache.Enabled or
     not GlobalThumbCache.WorkersEnabled then
    Exit;

  Allowed := (ViewMode = vmTiles) and (TileSize >= 64);
  { Корінь «Сеть» — вузли і шари, не файли. Прев’ю папки чіпає оболонку і тримає UI. }
  if Allowed and IsVibeNetworkRoot(GetCurrentPathImpl) then
    Allowed := False;
  { По мережі вибіг замовляє видимі одразу. Смуга і стрибок лишають 250 мс. }
  if Allowed and IsRemotePath(GetCurrentPathImpl) and
     (IsOffline or ((not FThumbFromWheel) and not WantRemoteThumbs)) then
    Allowed := False;
  if not Allowed or not ThumbOrderRange(StartIdx, EndIdx) then
  begin
    if not Allowed then
      FForceThumbOrder := False;
    if FThumbKey <> cThumbKeyIdle then
    begin
      FThumbKey := cThumbKeyIdle;
      GlobalThumbCache.Focus(Self, nil, nil, 0);
    end;
    Exit;
  end;

  Key := GetCurrentPathImpl + #1 + IntToStr(StartIdx) + #1 + IntToStr(EndIdx) + #1 +
    IntToStr(TileSize);
  if (Key = FThumbKey) and not FForceThumbOrder then
    Exit;
  FForceThumbOrder := False;

  Paths := TList<string>.Create;
  Hints := TList<string>.Create;
  try
    Entries := GetCurrentEntries;
    if IsRemotePath(GetCurrentPathImpl) then
      Cap := RemoteCap
    else
      Cap := MaxInt;
    Added := 0;
    if Assigned(Entries) and (EndIdx >= StartIdx) then
      for I := StartIdx to EndIdx do
      begin
        if Added >= Cap then
          Break;
        if not VisualToActual(I, Actual) then
          Continue;
        Entry := Entries[Actual];
        if Entry.FullPath = '' then
          Continue;
        if not IsThumbCandidate(EntryViewPath(Entry), Entry.IsDirectory, Entry.Name) then
          Continue;
        Paths.Add(EntryViewPath(Entry));
        Hints.Add(Entry.Name);
        Inc(Added);
      end;
    FThumbKey := Key;
    GlobalThumbCache.Focus(Self, Paths.ToArray, Hints.ToArray, TileSize);
  finally
    Paths.Free;
    Hints.Free;
  end;
  if Assigned(FThumbTimer) and not FDestroying then
    FThumbTimer.Enabled := True;
end;

procedure TFilePanel.OrderIdleThumbs(out AHold: Boolean);
const
  IdleMs = 400;
  MaxN = 100;
  NearRows = 4;
var
  Paths, Hints: TList<string>;
  Entries: uFileModel.TFileEntryList;
  Entry: TFileEntry;
  SB: TVertScrollBox;
  Cols, TS, Total, StartIdx, EndIdx, VisRow0, VisRow1, LastRow, Added, D, Row, Limit, Room: Integer;
  TileH, SlotW, PadX: Single;
  Path, Hint, Folder: string;
  NowTick: UInt64;

  procedure AddRow(ARow: Integer);
  var
    Base, C, Vis, Actual: Integer;
  begin
    if (ARow < 0) or (ARow > LastRow) or (Added >= Limit) then
      Exit;
    Base := ARow * Cols;
    for C := 0 to Cols - 1 do
    begin
      if Added >= Limit then
        Exit;
      Vis := Base + C;
      if Vis >= Total then
        Exit;
      if (EndIdx >= StartIdx) and (Vis >= StartIdx) and (Vis <= EndIdx) then
        Continue;
      if not VisualToActual(Vis, Actual) then
        Continue;
      Entry := Entries[Actual];
      Path := EntryViewPath(Entry);
      if Path = '' then
        Continue;
      Hint := Entry.Name;
      if not IsThumbCandidate(Path, Entry.IsDirectory, Hint) then
        Continue;
      if not GlobalThumbCache.NeedsWarm(Path, Hint) then
        Continue;
      Paths.Add(Path);
      Hints.Add(Hint);
      Inc(Added);
    end;
  end;

begin
  AHold := False;
  if FDestroying or not Assigned(GlobalThumbCache) or
     GlobalThumbCache.ShuttingDown or not GlobalThumbCache.Enabled or
     not GlobalThumbCache.WorkersEnabled then
    Exit;
  { Докладний режим і мережа: лише видимі, як і раніше. }
  if (ViewMode <> vmTiles) or (TileSize < 64) or IsOffline or
     IsRemotePath(GetCurrentPathImpl) then
    Exit;

  Folder := ExcludeTrailingPathDelimiter(GetCurrentPathImpl);
  NowTick := TThread.GetTickCount64;
  if not SameText(Folder, FWarmPath) then
  begin
    FWarmPath := Folder;
    FWarmTick := NowTick;
    FWarmDone := False;
    FWarmFull := False;
  end;
  if FWarmDone then
    Exit;

  AHold := True;
  if FThumbDirty or (FThumbKey = '') or (FThumbKey = cThumbKeyIdle) then
    Exit;
  if (NowTick - FWarmTick < IdleMs) or
     ((FThumbMoveTick <> 0) and (NowTick - FThumbMoveTick < IdleMs)) then
    Exit;
  if not GlobalThumbCache.IdleForWarm then
    Exit;
  Room := GlobalThumbCache.WarmRoom;
  if Room <= 0 then
  begin
    FWarmFull := True;
    FWarmDone := True;
    AHold := False;
    Exit;
  end;
  Limit := MaxN;
  if Room < Limit then
    Limit := Room;
  if not ThumbOrderRange(StartIdx, EndIdx) then
  begin
    FWarmDone := True;
    AHold := False;
    Exit;
  end;

  SB := CurrentScrollBox;
  Entries := GetCurrentEntries;
  Total := VisualCount;
  if (SB = nil) or not Assigned(Entries) or (Total <= 0) or (EndIdx < StartIdx) then
  begin
    FWarmDone := True;
    AHold := False;
    Exit;
  end;
  GetTileLayout(Max(1, SB.Width - SCROLLBAR_RESERVE), Cols, TS, TileH, SlotW, PadX);
  if (Cols <= 0) or (TileH <= 0) or (TS <= 0) or (SlotW <= 0) or (PadX < -1) then
    Exit;
  VisRow0 := StartIdx div Cols;
  VisRow1 := EndIdx div Cols;
  LastRow := (Total - 1) div Cols;

  Paths := TList<string>.Create;
  Hints := TList<string>.Create;
  try
    Added := 0;
    for D := 1 to NearRows do
      AddRow(VisRow1 + D);
    for D := 1 to NearRows do
      AddRow(VisRow0 - D);
    Row := VisRow1 + NearRows + 1;
    while (Row <= LastRow) and (Added < Limit) do
    begin
      AddRow(Row);
      Inc(Row);
    end;
    Row := VisRow0 - NearRows - 1;
    while (Row >= 0) and (Added < Limit) do
    begin
      AddRow(Row);
      Dec(Row);
    end;
    if Added = 0 then
    begin
      FWarmDone := True;
      AHold := False;
      Exit;
    end;
    GlobalThumbCache.Warm(Paths.ToArray, Hints.ToArray, TileSize);
  finally
    Paths.Free;
    Hints.Free;
  end;
end;

procedure TFilePanel.ThumbTimerTick(Sender: TObject);
var
  HoldFocus, WarmHold: Boolean;
  Pause: UInt64;
begin
  if FDestroying then
  begin
    if Assigned(FThumbTimer) then
      FThumbTimer.Enabled := False;
    Exit;
  end;
  if FSizeModeDirty then
  begin
    FSizeModeDirty := False;
    ApplyShownFolderSizes;
  end;
  HoldFocus := False;
  WarmHold := False;
  if Assigned(GlobalThumbCache) and GlobalThumbCache.Enabled then
  begin
    { Воркеры включаются после первой загрузки каталога. Пока их нет, заказ
      откладывается, иначе плитки так и не попадут в очередь. }
    if not GlobalThumbCache.WorkersEnabled then
    begin
      if (ViewMode = vmTiles) or FThumbDirty or (FThumbKey = '') then
        HoldFocus := True;
    end
    else if FThumbDirty then
    begin
      if FThumbFromWheel then
        Pause := 0
      else if IsRemotePath(GetCurrentPathImpl) then
        Pause := 250
      else
        Pause := 80;
      if (FThumbMoveTick <> 0) and
         (TThread.GetTickCount64 - FThumbMoveTick < Pause) then
        HoldFocus := True
      else
      begin
        FThumbDirty := False;
        RefreshThumbs;
      end;
    end
    else if (FThumbKey = '') and (ViewMode = vmTiles) then
      RefreshThumbs;
  end;
  if Assigned(GlobalThumbCache) and (FThumbGen <> GlobalThumbCache.Generation) then
  begin
    FThumbGen := GlobalThumbCache.Generation;
    InvalidateView;
  end;
  if Assigned(GlobalIconCache) and (FIconGen <> GlobalIconCache.Generation) then
  begin
    FIconGen := GlobalIconCache.Generation;
    InvalidateView;
    if DriveHomeIsOpen then
      RefreshHomeFolderIcons;
  end;
  if Assigned(GlobalMetaCache) and (FMetaGen <> GlobalMetaCache.Generation) then
  begin
    FMetaGen := GlobalMetaCache.Generation;
    InvalidateView;
  end;
  if Assigned(GlobalFolderSizes) and FManualAwait then
    PollManualSize;
  if Assigned(GlobalFolderSizes) and FShowFolderSizes then
  begin
    var Gen := GlobalFolderSizes.Generation;
    var NowTick := TThread.GetTickCount64;
    if Gen <> FFolderSizeGen then
    begin
      FFolderSizeGen := Gen;
      FSizePaintDue := True;
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
         (FTabs[FActiveTabIndex].SortField = sfSize) then
        FSizeSortPending := True;
    end;
    { Числа в ячейках — реже полной перерисовки. Порядок — пачкой, без прыжка к курсору. }
    if FSizeSortPending and
       ((FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) or
        (FTabs[FActiveTabIndex].SortField <> sfSize)) then
    begin
      FSizeSortPending := False;
      FSizeSortTick := 0;
    end;
    if FSizeSortPending then
    begin
      if FSizeSortTick = 0 then
        FSizeSortTick := NowTick;
      if (not GlobalFolderSizes.HasWork) or (NowTick - FSizeSortTick >= 700) then
      begin
        FSizeSortTick := 0;
        FSizeSortPending := False;
        FSizePaintDue := False;
        FSizePaintTick := NowTick;
        ResortActiveEntries(False);
        UpdateStatusText;
      end;
    end;
    { Последний обход тоже попадает в подвал: очередь уже пуста, 160 мс можно не ждать. }
    if FSizePaintDue and
       ((NowTick - FSizePaintTick >= 160) or not GlobalFolderSizes.HasWork) then
    begin
      FSizePaintTick := NowTick;
      FSizePaintDue := False;
      InvalidateView;
      UpdateStatusText;
    end;
  end;
  OrderIdleThumbs(WarmHold);
  var SizeHold := False;
  OrderIdleFolderSizes(SizeHold);
  if not HoldFocus and not WarmHold and not SizeHold and
     (not Assigned(GlobalThumbCache) or not GlobalThumbCache.HasWork) and
     (not Assigned(GlobalIconCache) or not GlobalIconCache.HasWork) and
     (not Assigned(GlobalMetaCache) or not GlobalMetaCache.HasWork) and
     (not Assigned(GlobalFolderSizes) or not GlobalFolderSizes.HasWork) and
     not FManualAwait then
    if Assigned(FThumbTimer) then
      FThumbTimer.Enabled := False;
end;

procedure ApplyInAppDragCursor(ADropOk: Boolean); forward;
procedure ClearInAppDragCursor(APanel: TFilePanel); forward;

procedure TFilePanel.StartInternalDrag;
{$IFDEF MSWINDOWS}
var
  Wnd: HWND;
{$ENDIF}
begin
  CloseDriveHome;
  if GFileDrag.Active then
    Exit;
  if Length(FDragPaths) = 0 then
    FDragPaths := CollectDragPaths;
  if Length(FDragPaths) = 0 then
    Exit;
  GFileDrag.Active := True;
  StopWheelGlide;
  GFileDrag.OleExport := False;
  GFileDrag.Consumed := False;
  GFileDrag.Source := Self;
  GFileDrag.Hover := nil;
  GFileDrag.Paths := FDragPaths;
  SetLength(GFileDrag.OleFiles, 0);
  Capture;
  ApplyInAppDragCursor(True);
  {$IFDEF MSWINDOWS}
  if Root is TCommonCustomForm then
  begin
    Wnd := FormToHWND(TCommonCustomForm(Root));
    if Wnd <> 0 then
      SetCapture(Wnd);
  end;
  {$ENDIF}
  if Assigned(FDragPollTimer) then
    FDragPollTimer.Enabled := True;
  ApplyCardChrome;
  InvalidateView;
end;

procedure TFilePanel.SetDropHot(AHot: Boolean);
begin
  if FDropTargetHot = AHot then
    Exit;
  FDropTargetHot := AHot;
  if not AHot then
    FDropHighlightIndex := -2;
  ApplyCardChrome;
  InvalidateView;
end;

function TFilePanel.PointInOwnForm(const AScreen: TPointF): Boolean;
var
  Form: TCommonCustomForm;
  Client: TPointF;
  {$IFDEF MSWINDOWS}
  Wnd, Hit, FormRoot: HWND;
  R: TRect;
  Pt: TPoint;
  {$ENDIF}
begin
  Result := False;
  if not (Root is TCommonCustomForm) then
    Exit;
  Form := TCommonCustomForm(Root);
  {$IFDEF MSWINDOWS}
  Wnd := FormToHWND(Form);
  if Wnd <> 0 then
  begin
    Pt.X := Round(AScreen.X);
    Pt.Y := Round(AScreen.Y);
    Hit := WindowFromPoint(Pt);
    if Hit <> 0 then
    begin
      FormRoot := GetAncestor(Wnd, GA_ROOT);
      if FormRoot = 0 then
        FormRoot := Wnd;
      { Чужое окно / панель задач — сразу OLE, не ждать выхода из GetWindowRect. }
      if GetAncestor(Hit, GA_ROOT) <> FormRoot then
        Exit(False);
    end;
    GetWindowRect(Wnd, R);
    InflateRect(R, -2, -2);
    Result := (Pt.X >= R.Left) and (Pt.X < R.Right) and
      (Pt.Y >= R.Top) and (Pt.Y < R.Bottom);
    Exit;
  end;
  {$ENDIF}
  Client := Form.ScreenToClient(AScreen);
  Result := (Client.X >= 0) and (Client.Y >= 0) and
    (Client.X < Form.ClientWidth) and (Client.Y < Form.ClientHeight);
end;

function PrepareOleDragFiles(const APaths: TArray<string>): TArray<string>;
var
  I: Integer;
  Arc, Inner, LocalDir, Local: string;
begin
  SetLength(Result, 0);
  for I := 0 to High(APaths) do
  begin
    if IsRemotePath(APaths[I]) or UiSkipNetworkTouch(APaths[I]) or
       TFile.Exists(APaths[I]) or TDirectory.Exists(APaths[I]) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := APaths[I];
    end
    else if SplitArchivePath(APaths[I], Arc, Inner) and (Inner <> '') then
    begin
      LocalDir := System.IOUtils.TPath.Combine(System.IOUtils.TPath.GetTempPath, 'TCClone\drag');
      ForceDirectories(LocalDir);
      try
        CopyPathSync(APaths[I], LocalDir);
        Local := System.IOUtils.TPath.Combine(LocalDir,
          ExtractFileName(ExcludeTrailingPathDelimiter(APaths[I])));
        if TFile.Exists(Local) or TDirectory.Exists(Local) then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := Local;
        end;
      except
      end;
    end;
  end;
end;

procedure TFilePanel.StartOleExport;
{$IFDEF MSWINDOWS}
var
  Paths: TArray<string>;
  Effect: Integer;
  Src, Hover: TFilePanel;
  Wnd: HWND;
begin
  if not GFileDrag.Active or GFileDrag.OleExport then
    Exit;
  GFileDrag.OleExport := True;
  FDragFromInactive := False;
  if Assigned(FDragPollTimer) then
    FDragPollTimer.Enabled := False;
  ReleaseCapture;
  if GetCapture <> 0 then
    Winapi.Windows.ReleaseCapture;
  { Пока внутренности архива пишутся во временную папку, курсор не сбрасывать. }
  ApplyInAppDragCursor(True);
  Hover := GFileDrag.Hover;
  if Assigned(Hover) then
  begin
    Hover.SetDropHot(False);
    GFileDrag.Hover := nil;
  end;
  Src := GFileDrag.Source;
  Paths := GFileDrag.OleFiles;
  if Length(Paths) = 0 then
    Paths := PrepareOleDragFiles(GFileDrag.Paths);
  if Assigned(Src) then
  begin
    Src.ApplyCardChrome;
    Src.InvalidateView;
  end;
  if Length(Paths) = 0 then
  begin
    ClearInAppDragCursor(Src);
    ClearInAppDragCursor(Hover);
    GFileDrag.Active := False;
    GFileDrag.OleExport := False;
    GFileDrag.Source := nil;
    SetLength(GFileDrag.Paths, 0);
    SetLength(GFileDrag.OleFiles, 0);
    Exit;
  end;
  Wnd := 0;
  if Root is TCommonCustomForm then
    Wnd := FormToHWND(TCommonCustomForm(Root));
  try
    if DragFilesToOle(Paths, Effect, Wnd) then
      if (not GFileDrag.Consumed) and Assigned(Src) and not Src.FDestroying then
      begin
        Src.ClearSelection;
        if (Effect and 2) <> 0 then
          Src.Refresh;
      end;
  finally
    if Assigned(GFileDrag.Hover) then
      GFileDrag.Hover.SetDropHot(False);
    GFileDrag.Active := False;
    GFileDrag.OleExport := False;
    GFileDrag.Consumed := False;
    GFileDrag.Source := nil;
    GFileDrag.Hover := nil;
    SetLength(GFileDrag.Paths, 0);
    SetLength(GFileDrag.OleFiles, 0);
    if Assigned(Src) and not Src.FDestroying then
    begin
      ClearInAppDragCursor(Src);
      Src.ApplyCardChrome;
      Src.InvalidateView;
    end;
  end;
end;
{$ELSE}
begin
  FileDragEnd(TMouseButton.mbLeft, []);
end;
{$ENDIF}

function HitPanelIn(AObj: TFmxObject; const AFormPt: TPointF): TFilePanel; forward;

class function TFilePanel.HitAtScreen(ARoot: TFmxObject; const AScreen: TPointF): TFilePanel;
var
  Form: TCommonCustomForm;
begin
  Result := nil;
  if ARoot is TCommonCustomForm then
    Form := TCommonCustomForm(ARoot)
  else if Assigned(ARoot) and (ARoot.Root is TCommonCustomForm) then
    Form := TCommonCustomForm(ARoot.Root)
  else
    Exit;
  Result := HitPanelIn(Form, Form.ScreenToClient(AScreen));
end;

function TFilePanel.CanDropBrowserDest(const ADest: string): Boolean;
var
  Dest, Z, Inner: string;
begin
  Dest := ExcludeTrailingPathDelimiter(ADest);
  Result := False;
  if (Dest = '') or FDestroying then
    Exit;
  if IsThisPCPath(Dest) or IsVirtualShellPath(Dest) then
    Exit;
  if SplitArchivePath(Dest, Z, Inner) then
    Exit;
  if IsRemotePath(Dest) or IsUncPath(Dest) or UiSkipNetworkTouch(Dest) then
    Exit(True);
  if TFile.Exists(Dest) then
    Exit;
  Result := TDirectory.Exists(Dest);
end;

function TFilePanel.TrackExternalDrop(const AScreen: TPointF; ABrowser: Boolean;
  out ADest: string): Boolean;
var
  PB: TPaintBox;
  Local: TPointF;
  Highlight: Integer;
begin
  Result := False;
  ADest := '';
  if FDestroying then
    Exit;
  PB := CurrentPaintBox;
  if PB = nil then
    Exit;
  Local := PB.ScreenToLocal(AScreen);
  ADest := ResolveDropPath(Local, Highlight);
  if ABrowser then
    Result := CanDropBrowserDest(ADest)
  else
    Result := CanDropTo(ADest, nil);
  if not Result then
  begin
    SetDropHot(False);
    Exit;
  end;
  FDropTargetHot := True;
  if FDropHighlightIndex <> Highlight then
  begin
    FDropHighlightIndex := Highlight;
    ApplyCardChrome;
    InvalidateView;
  end
  else
    ApplyCardChrome;
end;

procedure TFilePanel.FinishBrowserFiles(const ADest: string; const AFiles: TArray<string>);
var
  F: string;
begin
  if FDestroying then
    Exit;
  for F in AFiles do
  begin
    if Assigned(GlobalThumbCache) then
      GlobalThumbCache.Invalidate(F);
    if Assigned(GlobalIconCache) then
      GlobalIconCache.InvalidatePath(F);
    if Assigned(GlobalMetaCache) then
      GlobalMetaCache.Invalidate(F);
  end;
  if Length(AFiles) = 1 then
    Refresh(AFiles[0])
  else
    Refresh;
end;

function HitPanelIn(AObj: TFmxObject; const AFormPt: TPointF): TFilePanel;
var
  I: Integer;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  if (AObj is TFilePanel) and TFilePanel(AObj).Visible and
     TFilePanel(AObj).AbsoluteRect.Contains(AFormPt) then
    Exit(TFilePanel(AObj));
  for I := 0 to AObj.ChildrenCount - 1 do
  begin
    Result := HitPanelIn(AObj.Children[I], AFormPt);
    if Result <> nil then
      Exit;
  end;
end;

function TFilePanel.PanelAtScreen(const AScreen: TPointF): TFilePanel;
var
  Form: TCommonCustomForm;
begin
  Result := nil;
  if not (Root is TCommonCustomForm) then
    Exit;
  Form := TCommonCustomForm(Root);
  Result := HitPanelIn(Form, Form.ScreenToClient(AScreen));
end;

procedure TFilePanel.FileDragTrack;
var
  ScreenPt: TPointF;
  Target, Prev: TFilePanel;
  Local: TPointF;
  Dest: string;
  Highlight: Integer;
  PB: TPaintBox;
  Pt: TPoint;
  Allowed: Boolean;
begin
  if not GFileDrag.Active or GFileDrag.OleExport then
    Exit;
  GetCursorPos(Pt);
  ScreenPt := TPointF.Create(Pt.X, Pt.Y);
  if not PointInOwnForm(ScreenPt) then
  begin
    StartOleExport;
    Exit;
  end;
  Target := PanelAtScreen(ScreenPt);
  Prev := GFileDrag.Hover;
  if (Prev <> nil) and (Prev <> Target) then
  begin
    Prev.SetDropHot(False);
    if Prev <> GFileDrag.Source then
      ClearInAppDragCursor(Prev);
  end;
  GFileDrag.Hover := Target;
  Allowed := Target = nil;
  if Target <> nil then
  begin
    PB := Target.CurrentPaintBox;
    if PB <> nil then
    begin
      Local := PB.ScreenToLocal(ScreenPt);
      Dest := Target.ResolveDropPath(Local, Highlight);
      Allowed := Target.CanDropTo(Dest, GFileDrag.Paths);
      if not Allowed then
        Target.SetDropHot(False)
      else if (not Target.FDropTargetHot) or (Target.FDropHighlightIndex <> Highlight) then
      begin
        Target.FDropTargetHot := True;
        Target.FDropHighlightIndex := Highlight;
        Target.ApplyCardChrome;
        Target.InvalidateView;
      end
      else
        Target.ApplyCardChrome;
    end;
  end;
  ApplyInAppDragCursor(Allowed);
end;

procedure TFilePanel.FormActivateMsg(const Sender: TObject; const M: TMessage);
var
  Form: TCommonCustomForm;
begin
  if FDestroying or (M = nil) or not (Root is TCommonCustomForm) then
    Exit;
  if M is TFormActivateMessage then
    Form := TFormActivateMessage(M).Value
  else if M is TFormDeactivateMessage then
    Form := TFormDeactivateMessage(M).Value
  else
    Exit;
  if Form <> TCommonCustomForm(Root) then
    Exit;
  if M is TFormDeactivateMessage then
    FWasInactive := True
  else
  begin
    FActivateFromInactive := FWasInactive;
    FWasInactive := False;
    FSawClickSinceActivate := False;
    {$IFDEF MSWINDOWS}
    FFormActivateTick := GetTickCount64;
    {$ENDIF}
  end;
end;

function TFilePanel.WindowJustActivated: Boolean;
begin
  {$IFDEF MSWINDOWS}
  Result := FActivateFromInactive and (not FSawClickSinceActivate) and
    (FFormActivateTick <> 0) and
    (GetTickCount64 - FFormActivateTick <= 500);
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

procedure TFilePanel.ArmInactiveDrag;
begin
  {$IFDEF MSWINDOWS}
  { Активне вікно сюди не заходить: жест лишається на MouseMove. }
  if not FDragReady or GFileDrag.Active or FBandActive or FMarkActive then
    Exit;
  { Старт лишаємо таймеру: синтетичний MouseUp від активації ще попереду. }
  if (GetAsyncKeyState(VK_LBUTTON) and $8000) = 0 then
    Exit;
  FDragFromInactive := True;
  if Assigned(FDragPollTimer) then
    FDragPollTimer.Enabled := True;
  {$ENDIF}
end;

procedure TFilePanel.PollInactiveDrag;
{$IFDEF MSWINDOWS}
var
  PB: TPaintBox;
  Pt: TPoint;
  Local: TPointF;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  if FDestroying or not FDragFromInactive or GFileDrag.Active then
  begin
    if not GFileDrag.Active then
    begin
      FDragFromInactive := False;
      if Assigned(FDragPollTimer) then
        FDragPollTimer.Enabled := False;
    end;
    Exit;
  end;
  if (GetAsyncKeyState(VK_LBUTTON) and $8000) = 0 then
  begin
    FDragFromInactive := False;
    FDragReady := False;
    if Assigned(FDragPollTimer) then
      FDragPollTimer.Enabled := False;
    Exit;
  end;
  if FBandActive or FMarkActive then
    Exit;
  PB := CurrentPaintBox;
  if PB = nil then
    Exit;
  GetCursorPos(Pt);
  Local := PB.ScreenToLocal(TPointF.Create(Pt.X, Pt.Y));
  if Sqr(Local.X - FDragStart.X) + Sqr(Local.Y - FDragStart.Y) <= 16 then
    Exit;
  FDragReady := False;
  CancelLongClick;
  if FExplorerMouse then
    FPendingClick := False;
  StartInternalDrag;
  if GFileDrag.Active then
  begin
    FPendingClick := False;
    FPendingRightSelect := False;
  end
  else
  begin
    FDragFromInactive := False;
    if Assigned(FDragPollTimer) then
      FDragPollTimer.Enabled := False;
  end;
  {$ENDIF}
end;

procedure TFilePanel.DragPollTimerTick(Sender: TObject);
{$IFDEF MSWINDOWS}
var
  UpShift: TShiftState;
{$ENDIF}
begin
  if FDestroying then
  begin
    if Assigned(FDragPollTimer) then
      FDragPollTimer.Enabled := False;
    Exit;
  end;
  {$IFDEF MSWINDOWS}
  if FDragFromInactive and not GFileDrag.Active then
  begin
    PollInactiveDrag;
    Exit;
  end;
  { Відпускання після активації може не дійти як MouseUp. }
  if FDragFromInactive and GFileDrag.Active and not GFileDrag.OleExport and
     ((GetAsyncKeyState(VK_LBUTTON) and $8000) = 0) then
  begin
    UpShift := [];
    if (GetAsyncKeyState(VK_SHIFT) and $8000) <> 0 then
      Include(UpShift, ssShift);
    if (GetAsyncKeyState(VK_CONTROL) and $8000) <> 0 then
      Include(UpShift, ssCtrl);
    FileDragEnd(TMouseButton.mbLeft, UpShift);
    Exit;
  end;
  {$ENDIF}
  if not GFileDrag.Active or GFileDrag.OleExport then
  begin
    if Assigned(FDragPollTimer) then
      FDragPollTimer.Enabled := False;
    Exit;
  end;
  FileDragTrack;
end;

procedure TFilePanel.FileDragEnd(AButton: TMouseButton; AShift: TShiftState);
var
  Target: TFilePanel;
  ScreenPt, Local: TPointF;
  Dest: string;
  Highlight: Integer;
  PB: TPaintBox;
  MoveOp: Boolean;
  Src: TFilePanel;
  Paths: TArray<string>;
  Pt: TPoint;
begin
  FDragFromInactive := False;
  if not GFileDrag.Active or GFileDrag.OleExport then
    Exit;
  if Assigned(FDragPollTimer) then
    FDragPollTimer.Enabled := False;
  Target := GFileDrag.Hover;
  GetCursorPos(Pt);
  ScreenPt := TPointF.Create(Pt.X, Pt.Y);
  if Target = nil then
    Target := PanelAtScreen(ScreenPt);
  ReleaseCapture;
  {$IFDEF MSWINDOWS}
  if GetCapture <> 0 then
    Winapi.Windows.ReleaseCapture;
  {$ENDIF}
  Src := GFileDrag.Source;
  ClearInAppDragCursor(Src);
  ClearInAppDragCursor(Target);
  if Assigned(GFileDrag.Hover) and (GFileDrag.Hover <> Target) and
     (GFileDrag.Hover <> Src) then
    ClearInAppDragCursor(GFileDrag.Hover);
  Paths := Copy(GFileDrag.Paths);
  if Assigned(GFileDrag.Hover) then
    GFileDrag.Hover.SetDropHot(False);
  GFileDrag.Active := False;
  GFileDrag.Source := nil;
  GFileDrag.Hover := nil;
  SetLength(GFileDrag.Paths, 0);
  SetLength(GFileDrag.OleFiles, 0);
  if Assigned(Src) then
  begin
    Src.ApplyCardChrome;
    Src.InvalidateView;
  end;
  if (AButton <> TMouseButton.mbLeft) or (Length(Paths) = 0) then
    Exit;
  if Assigned(GFileDragDropHook) and GFileDragDropHook(ScreenPt, Paths) then
  begin
    if Assigned(Src) and not Src.FDestroying then
      Src.ClearSelection;
    Exit;
  end;
  if Target = nil then
    Exit;
  PB := Target.CurrentPaintBox;
  if PB <> nil then
    Local := PB.ScreenToLocal(ScreenPt)
  else
    Local := TPointF.Zero;
  Dest := Target.ResolveDropPath(Local, Highlight);
  MoveOp := ssShift in AShift;
  if Target.CanDropTo(Dest, Paths) then
    Target.ApplyDrop(Dest, Paths, MoveOp, Src);
end;

procedure TFilePanel.MouseMove(Shift: TShiftState; X, Y: Single);
begin
  inherited;
  if GFileDrag.Active then
    FileDragTrack;
end;

procedure TFilePanel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  if GFileDrag.Active then
  begin
    FileDragEnd(Button, Shift);
    Exit;
  end;
  if FPendingRightSelect or FSelectionManager.IsDragging then
  begin
    if FPendingRightSelect and (Button = TMouseButton.mbRight) and FLongClickArmed then
      FSelectionManager.MouseDown(FLongClickIdx, TMouseButton.mbRight, Shift);
    FSelectionManager.MouseUp(Button);
    EndRightPaint;
    UpdateStatusText;
  end;
  inherited;
end;

function TFilePanel.CollectDragFiles(const Data: TDragObject): TArray<string>;
var
  I: Integer;
begin
  if GFileDrag.Active and (Length(GFileDrag.Paths) > 0) then
    Exit(Copy(GFileDrag.Paths));
  if Data.Source is TFilePanel then
    Result := TFilePanel(Data.Source).FDragPaths
  else
  begin
    SetLength(Result, Length(Data.Files));
    for I := 0 to High(Data.Files) do
      Result[I] := Data.Files[I];
  end;
  if (Length(Result) = 0) and (Data.Source is TFilePanel) then
    Result := TFilePanel(Data.Source).CollectDragPaths;
end;

function TFilePanel.LocalPointOnPaintBox(Sender: TObject; const Point: TPointF): TPointF;
var
  PB: TPaintBox;
  C: TControl;
begin
  PB := CurrentPaintBox;
  if PB = nil then
    Exit(Point);
  if Sender = PB then
    Exit(Point);
  if Sender is TControl then
  begin
    C := TControl(Sender);
    Result := PB.AbsoluteToLocal(C.LocalToAbsolute(Point));
  end
  else
    Result := Point;
end;

function TFilePanel.ResolveDropPath(const ALocal: TPointF; out AHighlight: Integer): string;
var
  Idx, Actual: Integer;
  Entries: uFileModel.TFileEntryList;
  Arc, Inner: string;
begin
  Result := GetCurrentPathImpl;
  AHighlight := -1;
  Idx := GetIndexAt(ALocal.X, ALocal.Y);
  Entries := GetCurrentEntries;
  if not Assigned(Entries) or (Idx < 0) then
    Exit;

  if HasParentDirectory and (Idx = 0) then
  begin
    AHighlight := 0;
    Result := ExtractFileDir(ExcludeTrailingPathDelimiter(GetCurrentPathImpl));
    if Result = '' then
      Result := GetCurrentPathImpl;
    Exit;
  end;

  if not VisualToActual(Idx, Actual) then
    Exit;
  if (Actual >= 0) and (Actual < Entries.Count) then
  begin
    if Entries[Actual].IsDirectory or
       ((not UiSkipNetworkTouch(Entries[Actual].FullPath)) and
        TFile.Exists(Entries[Actual].FullPath) and
        IsArchiveFileName(Entries[Actual].FullPath)) or
       (IsArchiveFileName(Entries[Actual].Name) and
        SplitArchivePath(Entries[Actual].FullPath, Arc, Inner)) then
    begin
      AHighlight := Idx;
      Result := Entries[Actual].FullPath;
    end;
  end;
end;

var
  GOleCursorLib: HMODULE;
  GOleCurCopy, GOleCurMove, GOleCurNo: HCURSOR;

procedure EnsureOleDragCursors;
begin
  if (GOleCurCopy <> 0) and (GOleCurNo <> 0) then
    Exit;
  if GOleCursorLib = 0 then
  begin
    GOleCursorLib := GetModuleHandle('ole32.dll');
    if GOleCursorLib = 0 then
      GOleCursorLib := LoadLibrary('ole32.dll');
  end;
  if GOleCursorLib <> 0 then
  begin
    { Ресурсы ole32: 1 запрет, 2 перенос, 3 копирование. crDrag в exe нет. }
    if GOleCurNo = 0 then
      GOleCurNo := LoadCursor(GOleCursorLib, MakeIntResource(1));
    if GOleCurMove = 0 then
      GOleCurMove := LoadCursor(GOleCursorLib, MakeIntResource(2));
    if GOleCurCopy = 0 then
      GOleCurCopy := LoadCursor(GOleCursorLib, MakeIntResource(3));
  end;
  if GOleCurNo = 0 then
    GOleCurNo := LoadCursor(0, IDC_NO);
  if GOleCurCopy = 0 then
    GOleCurCopy := LoadCursor(0, IDC_ARROW);
  if GOleCurMove = 0 then
    GOleCurMove := GOleCurCopy;
end;

function NormDropDir(const APath: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(APath);
end;

function DropParentDir(const APath: string): string;
begin
  Result := NormDropDir(ExtractFilePath(NormDropDir(APath)));
end;

function SourcesStayInDir(const ADest: string; const ASources: TArray<string>): Boolean;
var
  Src, Dest: string;
  Seen: Boolean;
begin
  Result := False;
  Dest := NormDropDir(ADest);
  if Dest = '' then
    Exit;
  Seen := False;
  for Src in ASources do
  begin
    if Src = '' then
      Continue;
    Seen := True;
    if not SameText(DropParentDir(Src), Dest) then
      Exit(False);
  end;
  Result := Seen;
end;

procedure ApplyInAppDragCursor(ADropOk: Boolean);
var
  C: TCursor;
  H: HCURSOR;
  P: TFilePanel;
  Ctrl: TControl;

  procedure Mark(APanel: TFilePanel);
  begin
    if APanel = nil then
      Exit;
    APanel.Cursor := C;
    Ctrl := APanel.CurrentPaintBox;
    if Ctrl <> nil then
      Ctrl.Cursor := C;
    Ctrl := APanel.CurrentScrollBox;
    if Ctrl <> nil then
      Ctrl.Cursor := C;
    if Assigned(APanel.FCard) then
      APanel.FCard.Cursor := C;
    if Assigned(APanel.FHeaderBar) then
      APanel.FHeaderBar.Cursor := C;
    if Assigned(APanel.FHeaderPaint) then
      APanel.FHeaderPaint.Cursor := C;
    if Assigned(APanel.FCrumbsBox) then
      APanel.FCrumbsBox.Cursor := C;
    if Assigned(APanel.FFooterPanel) then
      APanel.FFooterPanel.Cursor := C;
  end;

begin
  if not GFileDrag.Active then
    Exit;
  { crDrag/crNoDrop FMX грузит из exe (нет ресурса) и гасит курсор.
    На контролах — системный crNo или стрелка, поверх — курсор OLE. }
  if ADropOk then
    C := crArrow
  else
    C := crNo;
  Mark(GFileDrag.Source);
  P := GFileDrag.Hover;
  if P <> GFileDrag.Source then
    Mark(P);
  EnsureOleDragCursors;
  if not ADropOk then
    H := GOleCurNo
  else if (GetKeyState(VK_SHIFT) and $8000) <> 0 then
    H := GOleCurMove
  else
    H := GOleCurCopy;
  if H <> 0 then
    Winapi.Windows.SetCursor(H);
end;

procedure ClearInAppDragCursor(APanel: TFilePanel);
var
  Ctrl: TControl;
begin
  if APanel = nil then
    Exit;
  APanel.Cursor := crDefault;
  Ctrl := APanel.CurrentPaintBox;
  if Ctrl <> nil then
    Ctrl.Cursor := crDefault;
  Ctrl := APanel.CurrentScrollBox;
  if Ctrl <> nil then
    Ctrl.Cursor := crDefault;
  if Assigned(APanel.FCard) then
    APanel.FCard.Cursor := crDefault;
  if Assigned(APanel.FHeaderBar) then
    APanel.FHeaderBar.Cursor := crDefault;
  if Assigned(APanel.FHeaderPaint) then
    APanel.FHeaderPaint.Cursor := crHandPoint;
  if Assigned(APanel.FCrumbsBox) then
    APanel.FCrumbsBox.Cursor := crDefault;
  if Assigned(APanel.FFooterPanel) then
    APanel.FFooterPanel.Cursor := crDefault;
end;

function TFilePanel.CanDropTo(const ADest: string; const ASources: TArray<string>): Boolean;
var
  Dest, Src, DestSlash, SrcSlash, ZipFile, ZipInner: string;
begin
  Dest := ExcludeTrailingPathDelimiter(ADest);
  Result := Dest <> '';
  if not Result then
    Exit;
  if SplitArchivePath(Dest, ZipFile, ZipInner) and IsArchiveFileName(ZipFile) then
    Result := True
  else if IsRemotePath(Dest) or IsUncPath(Dest) or UiSkipNetworkTouch(Dest) then
    Result := True
  else
    Result := TDirectory.Exists(Dest);
  if not Result then
    Exit;
  DestSlash := IncludeTrailingPathDelimiter(Dest);
  for Src in ASources do
  begin
    if SameText(ExcludeTrailingPathDelimiter(Src), Dest) then
      Exit(False);
    SrcSlash := IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(Src));
    if StartsText(SrcSlash, DestSlash) and
       (IsRemotePath(Src) or UiSkipNetworkTouch(Src) or TDirectory.Exists(Src)) then
      Exit(False);
  end;
  { Та же папка: не копировать, не перемещать и не дописывать в архив. }
  if SourcesStayInDir(Dest, ASources) then
    Result := False;
end;

procedure TFilePanel.ApplyDrop(const ADest: string; const ASources: TArray<string>;
  AMove: Boolean; ASourcePanel: TFilePanel);
var
  Src, ParentDir, FocusPath: string;
  DestPanel, SrcPanel: TFilePanel;
  Paths: TArray<string>;
begin
  DestPanel := Self;
  SrcPanel := ASourcePanel;
  SetLength(Paths, 0);
  for Src in ASources do
  begin
    ParentDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(Src)));
    if SameText(ParentDir, ExcludeTrailingPathDelimiter(ADest)) then
      Continue;
    SetLength(Paths, Length(Paths) + 1);
    Paths[High(Paths)] := Src;
  end;
  if Length(Paths) = 0 then
    Exit;

  FocusPath := '';
  if AMove and Assigned(SrcPanel) then
    FocusPath := SrcPanel.FocusPathAfterRemove(Paths);

  if Assigned(FOnDropCopyMove) then
  begin
    FOnDropCopyMove(Self, ADest, Paths, AMove, SrcPanel);
    Exit;
  end;

  if AMove then
    MovePathsAsync(Paths, ADest,
      procedure(Success: Boolean; const ErrorMsg: string)
      begin
        if not DestPanel.FDestroying then
          DestPanel.Refresh;
        if Assigned(SrcPanel) and not SrcPanel.FDestroying then
        begin
          SrcPanel.ClearSelection;
          SrcPanel.Refresh(FocusPath);
        end;
        if (not Success) and (ErrorMsg <> '') and (ErrorMsg <> L('op.cancelled')) then
          DestPanel.ShowNotice(ErrorMsg);
      end)
  else
    CopyPathsAsync(Paths, ADest,
      procedure(Success: Boolean; const ErrorMsg: string)
      begin
        if not DestPanel.FDestroying then
          DestPanel.Refresh;
        if Assigned(SrcPanel) and not SrcPanel.FDestroying then
          SrcPanel.ClearSelection;
        if (not Success) and (ErrorMsg <> '') and (ErrorMsg <> L('op.cancelled')) then
          DestPanel.ShowNotice(ErrorMsg);
      end);
end;

procedure TFilePanel.PanelDragOver(Sender: TObject; const Data: TDragObject;
  const Point: TPointF; var Operation: TDragOperation);
var
  Files: TArray<string>;
  Dest: string;
  Highlight: Integer;
  ShiftMove: Boolean;
begin
  if IsTabDragActive then
  begin
    HandleTabDragOver(Sender, Point, Operation);
    Exit;
  end;

  Operation := TDragOperation.None;
  Files := CollectDragFiles(Data);
  if Length(Files) = 0 then
    Exit;

  Dest := ResolveDropPath(LocalPointOnPaintBox(Sender, Point), Highlight);
  if not CanDropTo(Dest, Files) then
  begin
    SetDropHot(False);
    Exit;
  end;

  {$IFDEF MSWINDOWS}
  ShiftMove := (GetKeyState(VK_SHIFT) and $8000) <> 0;
  {$ELSE}
  ShiftMove := False;
  {$ENDIF}

  if ShiftMove then
    Operation := TDragOperation.Move
  else
    Operation := TDragOperation.Copy;

  FDropTargetHot := True;
  if FDropHighlightIndex <> Highlight then
  begin
    FDropHighlightIndex := Highlight;
    ApplyCardChrome;
    InvalidateView;
  end
  else
    ApplyCardChrome;
end;

procedure TFilePanel.PanelDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
var
  Files: TArray<string>;
  Dest: string;
  Highlight: Integer;
  ShiftMove: Boolean;
  SrcPanel: TFilePanel;
begin
  if IsTabDragActive then
  begin
    HandleTabDragDrop(Sender, Point);
    Exit;
  end;

  Files := CollectDragFiles(Data);
  Dest := ResolveDropPath(LocalPointOnPaintBox(Sender, Point), Highlight);
  SetDropHot(False);
  if GFileDrag.Active then
    GFileDrag.Consumed := True;
  if (Length(Files) = 0) or not CanDropTo(Dest, Files) then
    Exit;

  {$IFDEF MSWINDOWS}
  ShiftMove := (GetKeyState(VK_SHIFT) and $8000) <> 0;
  {$ELSE}
  ShiftMove := False;
  {$ENDIF}

  if Data.Source is TFilePanel then
    SrcPanel := TFilePanel(Data.Source)
  else
    SrcPanel := nil;

  if Assigned(FOnActivate) then
    FOnActivate(Self);

  ApplyDrop(Dest, Files, ShiftMove, SrcPanel);
end;

procedure TFilePanel.PanelDragLeave(Sender: TObject);
begin
  if Assigned(FTabsBar) then
    FTabsBar.HideDropHint;
  SetDropHot(False);
end;

procedure TFilePanel.ApplyTabState(AIndex: Integer; const AState: TTabState);
var
  Tab: TFileTab;
  Caption: string;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  Tab.Path := AState.Path;
  Tab.ViewMode := AState.ViewMode;
  Tab.ZoomDetails := EnsureRange(AState.ZoomDetails, MIN_ZOOM, MAX_ZOOM);
  Tab.ZoomTiles := EnsureRange(AState.ZoomTiles, MIN_TILE_ZOOM, MAX_TILE_ZOOM);
  if (AState.SortField >= Ord(Low(TSortField))) and (AState.SortField <= Ord(High(TSortField))) then
    Tab.SortField := TSortField(AState.SortField)
  else
    Tab.SortField := sfName;
  Tab.SortAsc := AState.SortAsc;
  Tab.CursorPath := AState.CursorPath;
  Tab.CursorIndex := 0;
  Tab.Loaded := False;
  Tab.Stale := True;
  FTabs[AIndex] := Tab;

  Caption := DisplayNameForPath(AState.Path);
  if IsRecycleBinPath(AState.Path) then
    Caption := L('bin.title');
  if Caption = '' then
    Caption := AState.Path;
  if Assigned(FTabsBar) then
    FTabsBar.SetTabInfo(AIndex, Caption, AState.Path);
end;

procedure TFilePanel.CaptureTabs(out AState: TSideState);
var
  I: Integer;
  Tab: TFileTab;
  Pair: TPair<string, string>;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    SaveTabCursor(FActiveTabIndex);
  AState.ActiveTab := FActiveTabIndex;
  SetLength(AState.Tabs, FTabs.Count);
  for I := 0 to FTabs.Count - 1 do
  begin
    Tab := FTabs[I];
    AState.Tabs[I].Path := Tab.Path;
    AState.Tabs[I].ViewMode := Tab.ViewMode;
    AState.Tabs[I].ZoomDetails := Tab.ZoomDetails;
    AState.Tabs[I].ZoomTiles := Tab.ZoomTiles;
    AState.Tabs[I].SortField := Ord(Tab.SortField);
    AState.Tabs[I].SortAsc := Tab.SortAsc;
    AState.Tabs[I].CursorPath := Tab.CursorPath;
    RememberDrivePath(Tab.Path);
  end;
  SetLength(AState.DriveLast, 0);
  if Assigned(FDriveLast) then
  begin
    SetLength(AState.DriveLast, FDriveLast.Count);
    I := 0;
    for Pair in FDriveLast do
    begin
      AState.DriveLast[I].Root := Pair.Key;
      AState.DriveLast[I].Path := Pair.Value;
      Inc(I);
    end;
  end;
  if AState.ActiveTab < 0 then
    AState.ActiveTab := 0;
end;

procedure TFilePanel.RestoreTabs(const AState: TSideState);
var
  I, Active: Integer;
  Tab: TFileTab;
begin
  FDeferDirLoad := True;
  FListReadyFired := False;
  if Length(AState.Tabs) = 0 then
  begin
    DoAddTab(DefaultStartupDrive, True);
    if FTabs.Count > 0 then
    begin
      Tab := FTabs[0];
      Tab.Stale := True;
      Tab.Loaded := False;
      FTabs[0] := Tab;
    end;
    Exit;
  end;

  for I := 0 to High(AState.Tabs) do
  begin
    var Stored := AState.Tabs[I];
    var Fixed := ResolveStartupTabPath(Stored.Path);
    if not SameText(ExcludeTrailingPathDelimiter(Fixed),
      ExcludeTrailingPathDelimiter(Stored.Path)) then
    begin
      Stored.Path := Fixed;
      if Stored.CursorPath <> #1 then
        Stored.CursorPath := '';
    end;
    DoAddTab(Stored.Path, False);
    if I < FTabs.Count then
      ApplyTabState(I, Stored);
  end;

  Active := AState.ActiveTab;
  if (Active < 0) or (Active >= FTabs.Count) then
    Active := 0;
  FActiveTabIndex := Active;
  if Assigned(FTabsBar) then
    FTabsBar.SelectTab(Active);
  if Assigned(FDriveLast) then
  begin
    FDriveLast.Clear;
    for I := 0 to High(AState.DriveLast) do
      if AState.DriveLast[I].Root <> '' then
        FDriveLast.AddOrSetValue(DriveClickKey(AState.DriveLast[I].Root),
          AState.DriveLast[I].Path);
    for I := 0 to FTabs.Count - 1 do
      RememberDrivePath(FTabs[I].Path);
  end;
  SyncDriveBar;
end;

procedure TFilePanel.ReleaseDeferredLoad;
begin
  { Каталог уже открыт снаружи. Без этого смена вкладки так и не читает папку. }
  FDeferDirLoad := False;
end;

procedure TFilePanel.SignalListReady;
begin
  if Assigned(FOnListReady) and not FListReadyFired then
  begin
    FListReadyFired := True;
    FOnListReady(Self);
  end;
end;

function TFilePanel.AllowStartupListReady(const APath: string; ACount: Integer;
  AActive: Boolean): Boolean;
begin
  Result := True;
  if not AActive then
    Exit;
  if not GStartupRecycleWatch then
    Exit;
  if (GStartupRecycleAlive <= 0) and (GStartupRecycleArming <= 0) then
    Exit;
  if IsRecycleBinPath(APath) or IsRemotePath(APath) then
    Exit;
  if ACount > 0 then
    Exit;
  FStartupEmptyRetry := True;
  Result := False;
end;

procedure TFilePanel.TrackStartupRecycle(AThr: TThread);
var
  Thr: TDirLoadThread;
begin
  if not GStartupRecycleWatch or (AThr = nil) or not (AThr is TDirLoadThread) then
    Exit;
  if AThr.Finished then
    Exit;
  Thr := TDirLoadThread(AThr);
  if Thr.StartupGate then
    Exit;
  Thr.StartupGate := True;
  Thr.OnTerminate := StartupRecycleThreadDone;
end;

procedure TFilePanel.AccountStartupRecycle(AIndex: Integer; AThr: TThread);
var
  Tab: TFileTab;
begin
  if not GStartupRecycleWatch then
    Exit;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  if not IsRecycleBinPath(FTabs[AIndex].Path) then
    Exit;
  if (AThr <> nil) and AThr.Finished then
    Exit;
  Tab := FTabs[AIndex];
  if not Tab.StartupAccounted then
  begin
    Tab.StartupAccounted := True;
    FTabs[AIndex] := Tab;
    Inc(GStartupRecycleAlive);
  end;
  TrackStartupRecycle(AThr);
end;

procedure TFilePanel.StartupRecycleThreadDone(Sender: TObject);
var
  Thr: TDirLoadThread;
begin
  if not (Sender is TDirLoadThread) then
    Exit;
  Thr := TDirLoadThread(Sender);
  if not Thr.StartupGate then
    Exit;
  Thr.StartupGate := False;
  if not FDestroying and (FTabs <> nil) then
    for var I := 0 to FTabs.Count - 1 do
    begin
      if not FTabs[I].StartupAccounted or FTabs[I].LoadQueued or
         (FTabs[I].LoadThread <> nil) or FTabs[I].Loading then
        Continue;
      var DoneTab := FTabs[I];
      DoneTab.StartupAccounted := False;
      FTabs[I] := DoneTab;
    end;
  NoteStartupRecycleFinished(not FDestroying);
end;

function TFilePanel.HasRecycleTab: Boolean;
var
  I: Integer;
begin
  Result := False;
  if FTabs = nil then
    Exit;
  for I := 0 to FTabs.Count - 1 do
    if IsRecycleBinPath(FTabs[I].Path) then
      Exit(True);
end;

procedure TFilePanel.BeginStartupRecycleLoads;
var
  I: Integer;
  Tab: TFileTab;
begin
  if FDestroying or (FTabs = nil) then
    Exit;
  for I := 0 to FTabs.Count - 1 do
  begin
    if not IsRecycleBinPath(FTabs[I].Path) then
      Continue;
    Tab := FTabs[I];
    if Tab.Loaded and not Tab.Stale and not Tab.Loading and (Tab.LoadThread = nil) then
    begin
      Tab.StartupPrimed := True;
      FTabs[I] := Tab;
      Continue;
    end;
    StartDirLoadAt(I, Tab.Path, '', False);
  end;
end;

function TFilePanel.TakeStartupEmptyRetry: Boolean;
begin
  Result := FStartupEmptyRetry;
  FStartupEmptyRetry := False;
end;

procedure TFilePanel.LoadActiveTab;
var
  Tab: TFileTab;
begin
  FDeferDirLoad := False;
  if (FActiveTabIndex < 0) or (FActiveTabIndex >= FTabs.Count) then
  begin
    SignalListReady;
    Exit;
  end;
  Tab := FTabs[FActiveTabIndex];
  { Корзина вже зібрана з chunk. Повторний Refresh знову зайняв би shell. }
  if IsRecycleBinPath(Tab.Path) and Tab.Loaded and not Tab.Loading and
     (Tab.LoadThread = nil) then
  begin
    Tab.StartupPrimed := False;
    Tab.Stale := False;
    FTabs[FActiveTabIndex] := Tab;
    SignalListReady;
    Exit;
  end;
  Tab.Stale := False;
  FTabs[FActiveTabIndex] := Tab;
  UpdatePathLabel;
  SyncDriveBar;
  Refresh('', True);
end;

function TFilePanel.LoadNextStaleTab: Boolean;
var
  I: Integer;
  Tab: TFileTab;
  Remote, Waiting: Boolean;
begin
  Result := False;
  if FDestroying then
    Exit;
  if ActiveLoadCount >= 3 then
    Exit(True);
  Waiting := False;
  for I := 0 to FTabs.Count - 1 do
  begin
    if I = FActiveTabIndex then
      Continue;
    Tab := FTabs[I];
    if not DriveTouchKnown(Tab.Path, Remote) then
    begin
      { Тип ещё не пришёл. Не считать вкладку сетью и не останавливать
        таймер, иначе локальная папка так и не получит слежение. }
      if (not FWatchEnabled) or (GetTickCount - FWatchArmTick < 8000) then
        Waiting := True;
      Continue;
    end;
    if Remote then
      Continue;
    if Tab.Stale or not Tab.Loaded then
    begin
      Tab.Stale := False;
      FTabs[I] := Tab;
      StartDirLoadAt(I, Tab.Path, '', True);
      Exit(True);
    end;
  end;
  if Waiting then
    Result := True;
end;

procedure TFilePanel.EnableDirWatch;
var
  I: Integer;
begin
  FWatchEnabled := True;
  FWatchArmTick := GetTickCount;
  FWatchRetryLeft := 40;
  for I := 0 to FTabs.Count - 1 do
    if FTabs[I].Loaded and not FTabs[I].Loading then
      WatchTab(I);
end;

procedure TFilePanel.StartDeferredDrives;
begin
  if not Assigned(FDriveBar) then
    Exit;
  FDriveBar.PopulateLetters;
  FDriveBar.StartUsageFill;
end;

procedure TFilePanel.AddSlowPlaces;
begin
  if Assigned(FDriveBar) then
    FDriveBar.AddPortablePlaces;
end;

procedure TFilePanel.AllowTabShellIcons;
begin
  if Assigned(FTabsBar) then
    FTabsBar.AllowShellIcons;
end;

procedure TFilePanel.SaveTabCursor(AIndex: Integer);
var
  Tab: TFileTab;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  if AIndex = FActiveTabIndex then
  begin
    if Assigned(FSelectionManager) then
    begin
      Tab.CursorIndex := FSelectionManager.CurrentIndex;
      Tab.AnchorIndex := FSelectionManager.AnchorIndex;
    end;
    Tab.CursorPath := PathFromVisualIndex(Tab, Tab.CursorIndex);
  end;
  FTabs[AIndex] := Tab;
end;

procedure TFilePanel.RestoreTabCursor(AIndex: Integer);
var
  Tab: TFileTab;
  Idx: Integer;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  if not Assigned(FSelectionManager) then
    Exit;
  Tab := FTabs[AIndex];
  Idx := IndexFromCursorPath(Tab);
  FSelectionManager.CurrentIndex := Idx;
  if Tab.AnchorIndex >= 0 then
    FSelectionManager.AnchorIndex := Tab.AnchorIndex
  else
    FSelectionManager.AnchorIndex := Idx;
end;

function TFilePanel.PathFromVisualIndex(const Tab: TFileTab; AVisual: Integer): string;
var
  Actual: Integer;
  ParentRow: Boolean;
begin
  Result := '';
  if FFilterReady and Assigned(Tab.Entries) and (Tab.Entries = GetCurrentEntries) then
  begin
    if HasParentDirectory and (AVisual = 0) then
      Exit(#1);
    if VisualToActual(AVisual, Actual) then
      Result := Tab.Entries[Actual].FullPath;
    Exit;
  end;
  ParentRow := ShowsParentRow(Tab.Path);
  if ParentRow and (AVisual = 0) then
  begin
    Result := #1;
    Exit;
  end;
  Actual := AVisual;
  if ParentRow then
    Dec(Actual);
  if Assigned(Tab.Entries) and (Actual >= 0) and (Actual < Tab.Entries.Count) then
    Result := Tab.Entries[Actual].FullPath;
end;

function TFilePanel.IndexFromCursorPath(const Tab: TFileTab): Integer;
var
  I, Total: Integer;
  ParentRow: Boolean;
  Name: string;
begin
  ParentRow := ShowsParentRow(Tab.Path);
  Total := 0;
  if Assigned(Tab.Entries) then
    Total := Tab.Entries.Count;
  if ParentRow then
    Inc(Total);

  if Tab.CursorPath = #1 then
  begin
    Result := 0;
    Exit;
  end;

  if (Tab.CursorPath <> '') and Assigned(Tab.Entries) then
  begin
    for I := 0 to Tab.Entries.Count - 1 do
      if SameText(Tab.Entries[I].FullPath, Tab.CursorPath) or
         SameText(ExcludeTrailingPathDelimiter(Tab.Entries[I].FullPath),
                  ExcludeTrailingPathDelimiter(Tab.CursorPath)) then
      begin
        Result := I;
        if ParentRow then
          Inc(Result);
        if FFilterReady and (Tab.Entries = GetCurrentEntries) then
        begin
          Result := VisualFromActual(I);
          if Result < 0 then
            Result := 0;
        end;
        Exit;
      end;
    Name := ExtractFileName(ExcludeTrailingPathDelimiter(Tab.CursorPath));
    if Name <> '' then
      for I := 0 to Tab.Entries.Count - 1 do
        if SameText(Tab.Entries[I].Name, Name) then
        begin
          Result := I;
          if ParentRow then
            Inc(Result);
          if FFilterReady and (Tab.Entries = GetCurrentEntries) then
          begin
            Result := VisualFromActual(I);
            if Result < 0 then
              Result := 0;
          end;
          Exit;
        end;
  end;

  Result := Tab.CursorIndex;
  if Result < 0 then
    Result := 0;
  if Total <= 0 then
    Result := 0
  else if Result >= Total then
    Result := Total - 1;
end;

procedure TFilePanel.ArmWatchRetry;
begin
  if FDestroying or not FWatchEnabled or not Assigned(FWatchRetryTimer) then
    Exit;
  if FWatchRetryTimer.Enabled or (FWatchRetryLeft <= 0) then
    Exit;
  Dec(FWatchRetryLeft);
  FWatchRetryTimer.Enabled := True;
end;

procedure TFilePanel.WatchRetryTick(Sender: TObject);
begin
  if Assigned(FWatchRetryTimer) then
    FWatchRetryTimer.Enabled := False;
  if FDestroying or not FWatchEnabled then
    Exit;
  RetryPendingWatches;
end;

procedure TFilePanel.RetryPendingWatches;
var
  I: Integer;
  Again: Boolean;
begin
  if FDestroying or not FWatchEnabled then
    Exit;
  Again := False;
  for I := 0 to FTabs.Count - 1 do
    if Assigned(FTabs[I].Watcher) and FTabs[I].Watcher.NeedsRetry then
    begin
      WatchTab(I, True);
      if Assigned(FTabs[I].Watcher) and FTabs[I].Watcher.NeedsRetry then
        Again := True;
    end;
  if Again then
    ArmWatchRetry;
end;

procedure TFilePanel.WatchTab(AIndex: Integer; AFromRetry: Boolean);
var
  Tab: TFileTab;
  Watch, Arc, Inner, Root: string;
  Known, Remote: Boolean;
  DT: Cardinal;
begin
  if not FDestroying then
    SyncFolderSizeRoot;
  if FDestroying or not FWatchEnabled then
    Exit;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  if not AFromRetry then
    FWatchRetryLeft := 40;
  Tab := FTabs[AIndex];
  Known := DriveTouchKnown(Tab.Path, Remote);
  if IsVibeNetworkPath(Tab.Path) or (Known and Remote) then
  begin
    if Assigned(Tab.Watcher) then
      Tab.Watcher.Stop;
    Exit;
  end;
  { «Нет корня» у отключённой шары: Exists в Watch вешает UI. Неизвестный
    тип сюда не входит — его Watch сам откладывает и повторяет. }
  if Known then
  begin
    Root := ExtractFileDrive(Tab.Path);
    if (Length(Root) >= 2) and (Root[2] = ':') then
    begin
      if Root[Length(Root)] <> '\' then
        Root := Root + '\';
      if DriveTypeCached(Root, DT) and
         ((DT = DRIVE_NO_ROOT_DIR) or (DT = DRIVE_UNKNOWN)) then
      begin
        if Assigned(Tab.Watcher) then
          Tab.Watcher.Stop;
        Exit;
      end;
    end;
  end;
  if Tab.Loading or (Tab.LoadError <> '') then
    Exit;
  if not Assigned(Tab.Watcher) then
  begin
    Tab.Watcher := TDirWatcher.Create;
    FTabs[AIndex] := Tab;
  end;
  Tab.Watcher.OnChange := HandleDirChange;
  Tab.Watcher.OnLost := HandleDirWatchLost;
  Watch := Tab.Path;
  { Пока тип тома не известен, не вызывать Exists по пути: это может быть сеть. }
  if Known and SplitArchivePath(Tab.Path, Arc, Inner) then
    Watch := ExcludeTrailingPathDelimiter(ExtractFilePath(Arc));
  Tab.Watcher.Watch(Watch);
  { Повтор: тип тома ещё не известен, либо поток сразу умер (FindFirst).
    Обычный запуск тоже проверяется один раз — мёртвый поток иначе никто не поднимет. }
  if Tab.Watcher.NeedsRetry or not AFromRetry then
    ArmWatchRetry;
end;

function TFilePanel.TabMatchesWatch(const ATabPath, AWatchPath: string): Boolean;
var
  Watch, Arc, Inner: string;
begin
  Watch := ExcludeTrailingPathDelimiter(AWatchPath);
  if SplitArchivePath(ATabPath, Arc, Inner) then
  begin
    Result := SameText(Watch, ExcludeTrailingPathDelimiter(Arc)) or
              SameText(Watch, ExcludeTrailingPathDelimiter(ExtractFilePath(Arc))) or
              SameText(Watch, ExcludeTrailingPathDelimiter(ATabPath));
    Exit;
  end;
  Result := SameText(Watch, ExcludeTrailingPathDelimiter(ATabPath));
end;

procedure TFilePanel.WatchCurrentPath;
var
  I: Integer;
begin
  for I := 0 to FTabs.Count - 1 do
    WatchTab(I);
end;

procedure TFilePanel.HandleDirWatchLost(Sender: TObject);
begin
  if FDestroying or not FWatchEnabled then
    Exit;
  ArmWatchRetry;
end;

procedure TFilePanel.HandleDirChange(const APath: string);
var
  Path: string;
begin
  if FDestroying or (FDirChangePaths = nil) then
    Exit;
  Path := ExcludeTrailingPathDelimiter(APath);
  if Path = '' then
    Exit;
  FDirChangePaths.Add(Path);
  if not Assigned(FDirChangeTimer) then
  begin
    if not IsArchiveBusy then
      DirChangeTimerTick(nil);
    Exit;
  end;
  { Срок не сдвигается: поток записей от программы иначе не даёт списку обновиться. }
  if FDirChangeTimer.Enabled then
    Exit;
  FDirChangeTimer.Interval := 200;
  FDirChangeTimer.Enabled := True;
end;

procedure TFilePanel.DirChangeTimerTick(Sender: TObject);
var
  I, P: Integer;
  Paths: TArray<string>;
  Done: TArray<Boolean>;
  RefreshActive, Known, Remote, DoRefresh, GoParent: Boolean;
  APath, Cur, Arc, Inner: string;
begin
  if Assigned(FDirChangeTimer) then
  begin
    FDirChangeTimer.Enabled := False;
    FDirChangeTimer.Interval := 200;
  end;
  if FDestroying or (FDirChangePaths = nil) then
    Exit;
  if FDirChangePaths.Count = 0 then
    Exit;
  if IsArchiveBusy then
  begin
    FRefreshPending := True;
    if Assigned(FDirChangeTimer) then
    begin
      FDirChangeTimer.Interval := 250;
      FDirChangeTimer.Enabled := True;
    end;
    Exit;
  end;

  SetLength(Paths, FDirChangePaths.Count);
  for P := 0 to FDirChangePaths.Count - 1 do
    Paths[P] := FDirChangePaths[P];
  FDirChangePaths.Clear;
  SetLength(Done, FTabs.Count);

  for P := 0 to High(Paths) do
  begin
    APath := Paths[P];
    RefreshActive := False;
    if (FActiveTabIndex >= 0) and (FActiveTabIndex < Length(Done)) and
       (FActiveTabIndex < FTabs.Count) and not Done[FActiveTabIndex] and
       TabMatchesWatch(FTabs[FActiveTabIndex].Path, APath) and
       not FTabs[FActiveTabIndex].SearchView then
    begin
      Known := DriveTouchKnown(FTabs[FActiveTabIndex].Path, Remote);
      if not (Known and Remote) then
        RefreshActive := True;
    end;

    if RefreshActive then
    begin
      Done[FActiveTabIndex] := True;
      Cur := GetCurrentPathImpl;
      DoRefresh := True;
      GoParent := False;
      if not SplitArchivePath(Cur, Arc, Inner) then
      begin
        Known := DriveTouchKnown(Cur, Remote);
        if Known and Remote then
          DoRefresh := False
        else if Known and (Cur <> '') and not TDirectory.Exists(Cur) and
                not IsVirtualShellPath(Cur) and not IsBrowsablePath(Cur) then
        begin
          DoRefresh := False;
          GoParent := True;
        end;
      end;
      if GoParent then
        NavigateToParent
      else if DoRefresh then
      begin
        FKeepLiveNext := True;
        FHoldScrollNext := True;
        LockScrollPosition;
        Refresh('', True);
      end;
    end;

    for I := 0 to High(Done) do
    begin
      if I >= FTabs.Count then
        Break;
      if (I = FActiveTabIndex) or Done[I] then
        Continue;
      if not TabMatchesWatch(FTabs[I].Path, APath) then
        Continue;
      if FTabs[I].SearchView then
        Continue;
      Known := DriveTouchKnown(FTabs[I].Path, Remote);
      if Known and Remote then
        Continue;
      Done[I] := True;
      CaptureTabSelection(I, FKeepSelPaths, FKeepSelFocus);
      if FKeepSelFocus = '' then
        FKeepSelFocus := FTabs[I].CursorPath;
      FKeepLiveNext := True;
      FHoldScrollNext := True;
      LockScrollPosition;
      StartDirLoadAt(I, FTabs[I].Path, '', True);
    end;
  end;
end;

procedure TFilePanel.CaptureTabSelection(AIndex: Integer; APaths: TStringList; out AFocus: string);
var
  Tab: TFileTab;
  I, VisualIdx, Actual: Integer;
  ParentRow: Boolean;
begin
  AFocus := '';
  if not Assigned(APaths) then
    Exit;
  APaths.Clear;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  if not Assigned(Tab.Entries) then
    Exit;
  ParentRow := ShowsParentRow(Tab.Path);

  if AIndex = FActiveTabIndex then
  begin
    if Assigned(FSelectionManager) then
      AFocus := PathFromVisualIndex(Tab, FSelectionManager.CurrentIndex);
  end
  else if Tab.CursorPath <> '' then
    AFocus := Tab.CursorPath
  else
    AFocus := PathFromVisualIndex(Tab, Tab.CursorIndex);

  if Assigned(Tab.SelectedIndices) then
    for I := 0 to Tab.SelectedIndices.Count - 1 do
    begin
      VisualIdx := Tab.SelectedIndices[I];
      if ParentRow and (VisualIdx = 0) then
        Continue;
      Actual := VisualIdx;
      if ParentRow then
        Dec(Actual);
      if (Actual >= 0) and (Actual < Tab.Entries.Count) then
        APaths.Add(Tab.Entries[Actual].FullPath);
    end;
end;

procedure TFilePanel.RestoreTabSelection(AIndex: Integer; AEntries: uFileModel.TFileEntryList;
  APaths: TStringList; const AFocus: string; AApplyToManager: Boolean);
var
  Tab: TFileTab;
  I, VisualIdx: Integer;
  ParentRow: Boolean;
begin
  if not Assigned(AEntries) then
    Exit;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;
  Tab := FTabs[AIndex];
  ParentRow := ShowsParentRow(Tab.Path);
  if Assigned(Tab.SelectedIndices) then
  begin
    Tab.SelectedIndices.Clear;
    if Assigned(APaths) then
      for I := 0 to AEntries.Count - 1 do
        if APaths.IndexOf(AEntries[I].FullPath) >= 0 then
        begin
          VisualIdx := I;
          if ParentRow then
            Inc(VisualIdx);
          Tab.SelectedIndices.Add(VisualIdx);
        end;
  end;

  if AFocus <> '' then
  begin
    Tab.CursorPath := AFocus;
    Tab.CursorIndex := IndexFromCursorPath(Tab);
  end;
  FTabs[AIndex] := Tab;

  if AApplyToManager and Assigned(FSelectionManager) then
  begin
    if AFocus = #1 then
      FSelectionManager.CurrentIndex := 0
    else if AFocus <> '' then
      FSelectionManager.CurrentIndex := Tab.CursorIndex;
  end;
end;

function KeptCursorAfterReload(AOld, ANew: uFileModel.TFileEntryList;
  const AFocus: string): string;

  function SameEntryPath(const A, B: string): Boolean;
  begin
    Result := SameText(ExcludeTrailingPathDelimiter(A),
                       ExcludeTrailingPathDelimiter(B));
  end;

var
  Seen: TDictionary<string, Boolean>;
  I, Start: Integer;
  Key: string;
begin
  if (AFocus = '') or (AFocus = #1) then
    Exit(AFocus);

  if Assigned(ANew) then
    for I := 0 to ANew.Count - 1 do
      if SameEntryPath(ANew[I].FullPath, AFocus) then
        Exit(AFocus);

  { Файла вже немає: наступний у старому порядку, що лишився в новому списку. }
  Result := '';
  if not Assigned(AOld) then
    Exit;
  Start := -1;
  for I := 0 to AOld.Count - 1 do
    if SameEntryPath(AOld[I].FullPath, AFocus) then
    begin
      Start := I;
      Break;
    end;
  if Start < 0 then
    Exit;

  Seen := TDictionary<string, Boolean>.Create;
  try
    if Assigned(ANew) then
      for I := 0 to ANew.Count - 1 do
      begin
        Key := AnsiLowerCase(ExcludeTrailingPathDelimiter(ANew[I].FullPath));
        if Key <> '' then
          Seen.AddOrSetValue(Key, True);
      end;
    for I := Start to AOld.Count - 1 do
    begin
      Key := AnsiLowerCase(ExcludeTrailingPathDelimiter(AOld[I].FullPath));
      if (Key <> '') and Seen.ContainsKey(Key) then
        Exit(AOld[I].FullPath);
    end;
    for I := Start - 1 downto 0 do
    begin
      Key := AnsiLowerCase(ExcludeTrailingPathDelimiter(AOld[I].FullPath));
      if (Key <> '') and Seen.ContainsKey(Key) then
        Exit(AOld[I].FullPath);
    end;
  finally
    Seen.Free;
  end;
end;

procedure TFilePanel.ApplyLoadedList(const APath: string; List: uFileModel.TFileEntryList;
  const ASelectPath: string; AKeepSel: Boolean;
  ASelPaths: TStringList; const AFocus: string; APartial: Boolean);
var
  I, TargetIdx: Integer;
  Tab: TFileTab;
  Active: Boolean;
  Focus: string;
  Seen: TDictionary<string, Boolean>;
  Pin: TFileEntry;
  HoldScroll: Boolean;
  Locked: Boolean;
begin
  if List = nil then
    Exit;
  if FDestroying then
  begin
    List.Free;
    Exit;
  end;

  TargetIdx := -1;
  for I := 0 to FTabs.Count - 1 do
    if SameDirHistoryPath(FTabs[I].Path, APath) then
    begin
      if I = FActiveTabIndex then
      begin
        TargetIdx := I;
        Break;
      end;
      if TargetIdx < 0 then
        TargetIdx := I;
    end;

  if TargetIdx < 0 then
  begin
    List.Free;
    Exit;
  end;

  if not APartial then
    NoteOpenedUnc(APath);

  Tab := FTabs[TargetIdx];
  HoldScroll := Tab.HoldScroll;
  Tab.HoldScroll := False;
  FTabs[TargetIdx] := Tab;
  if HoldScroll or FLockScroll then
    LockScrollPosition;
  Locked := FLockScroll;
  if HoldScroll then
    Inc(FSuppressKeepFocus);
  Inc(FApplyingList);
  try
  if APartial then
    SortEntries(List, sfName, True)
  else
    SortEntries(List, Tab.SortField, Tab.SortAsc);

  if Tab.KeepLive and Assigned(Tab.Entries) and (Tab.Entries <> List) then
  begin
    Seen := TDictionary<string, Boolean>.Create;
    try
      for I := 0 to List.Count - 1 do
        if List[I].FullPath <> '' then
          Seen.AddOrSetValue(AnsiLowerCase(
            ExcludeTrailingPathDelimiter(List[I].FullPath)), True);
      for I := 0 to Tab.Entries.Count - 1 do
      begin
        Pin := Tab.Entries[I];
        if Pin.LivePin and (Pin.FullPath <> '') and
           not Seen.ContainsKey(AnsiLowerCase(
             ExcludeTrailingPathDelimiter(Pin.FullPath))) then
          List.Add(Pin);
      end;
    finally
      Seen.Free;
    end;
    if APartial then
      SortEntries(List, sfName, True)
    else
      SortEntries(List, Tab.SortField, Tab.SortAsc);
  end;
  Tab.KeepLive := False;

  if Assigned(Tab.Entries) and (Tab.Entries <> List) and
     (Tab.Entries.Count > 0) and FileListsEquivalent(Tab.Entries, List) then
  begin
    var ReadyCount := List.Count;
    List.Free;
    Tab.Loaded := True;
    Tab.Stale := False;
    FTabs[TargetIdx] := Tab;
    if (TargetIdx = FActiveTabIndex) and
       AllowStartupListReady(APath, ReadyCount, True) and
       Assigned(FOnListReady) and not FListReadyFired then
    begin
      FListReadyFired := True;
      FOnListReady(Self);
    end;
    if TargetIdx = FActiveTabIndex then
    begin
      if FAnimHold or FAnimPlaying then
      begin
        StopPanelAnim;
        InvalidateView;
      end;
      if ASelectPath <> '' then
      begin
        FFilterReady := False;
        if Assigned(FFilterMap) then
          FFilterMap.Clear;
        ApplyCursorAfterLoad(Tab.Entries, ASelectPath, False);
        if FNameFilter <> '' then
          CommitNameFilter(False)
        else if not HoldScroll then
        begin
          KeepFocusVisible;
          InvalidateView;
        end
        else
          InvalidateView;
      end;
      NotifyCursorChange;
      RefreshThumbs;
      QueueFolderSizes(Tab.Entries);
    end;
    Exit;
  end;

  Focus := AFocus;
  if (Focus = '') and (ASelectPath <> '') then
    Focus := ASelectPath;
  if AKeepSel and (Focus <> '') and Assigned(Tab.Entries) and (Tab.Entries <> List) then
    Focus := KeptCursorAfterReload(Tab.Entries, List, Focus);

  if Assigned(Tab.Entries) and (Tab.Entries <> List) then
    Tab.Entries.Free;
  Tab.Entries := List;
  Tab.Loaded := True;
  Tab.Stale := False;
  FTabs[TargetIdx] := Tab;
  if TargetIdx = FActiveTabIndex then
  begin
    FFilterReady := False;
    if Assigned(FFilterMap) then
      FFilterMap.Clear;
  end;

  { Вкладка, не фокус панелі: список малюється і коли панель не активна. }
  Active := TargetIdx = FActiveTabIndex;

  if AKeepSel then
    RestoreTabSelection(TargetIdx, List, ASelPaths, Focus, Active)
  else if Assigned(Tab.SelectedIndices) then
    Tab.SelectedIndices.Clear;

  if Active then
  begin
    PlayFolderAnim;
    ApplyCursorAfterLoad(List, ASelectPath, AKeepSel, Focus);
    if FNameFilter <> '' then
      CommitNameFilter(False)
    else
    begin
      UpdateStatusText;
      RebuildContent;
      if not HoldScroll then
        KeepFocusVisible;
    end;
    NotifyCursorChange;
    if not APartial then
    begin
      FThumbKey := '';
      FWarmDone := False;
      RefreshThumbs;
    end;
    if AllowStartupListReady(APath, List.Count, True) and
       Assigned(FOnListReady) and not FListReadyFired then
    begin
      FListReadyFired := True;
      FOnListReady(Self);
    end;
    if (not APartial) and Assigned(GlobalIconCache) and
       not IsRemotePath(APath) then
      GlobalIconCache.PrefetchTypes(List,
        SelectIconBucket(CurrentIconTarget), IconSceneScale);
    if Assigned(FThumbTimer) then
      FThumbTimer.Enabled := True;
    QueueFolderSizes(List);
    TThread.ForceQueue(nil,
      procedure
      begin
        if FDestroying then
          Exit;
        InvalidateView;
      end);
  end
  else
  begin
    Tab := FTabs[TargetIdx];
    if Focus <> '' then
      Tab.CursorPath := Focus;
    Tab.CursorIndex := IndexFromCursorPath(Tab);
    FTabs[TargetIdx] := Tab;
  end;
  finally
    Dec(FApplyingList);
    if HoldScroll then
      Dec(FSuppressKeepFocus);
    if Locked then
    begin
      RestoreScrollPosition;
      var Gen := FLockGen;
      TThread.ForceQueue(nil,
        procedure
        begin
          if FDestroying or (FLockGen <> Gen) then
            Exit;
          RestoreScrollPosition;
          if FLockGen = Gen then
            FLockScroll := False;
        end);
    end;
  end;
end;

procedure TFilePanel.CaptureSelection(APaths: TStringList; out AFocus: string);
begin
  CaptureTabSelection(FActiveTabIndex, APaths, AFocus);
end;

initialization
  GFilePanels := TList<TFilePanel>.Create;

finalization
  FreeAndNil(GFilePanels);

end.
