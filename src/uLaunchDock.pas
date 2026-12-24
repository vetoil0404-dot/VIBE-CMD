unit uLaunchDock;

{
  Горизонтальный launch-док сразу под title bar:
  закреплённые папки / файлы / приложения, как мини-панель задач.
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.Math ,
  System.Generics.Collections, System.IOUtils,
  FMX.Types, FMX.Controls, FMX.Layouts, FMX.Objects, FMX.Graphics, FMX.Effects,
  FMX.Platform, FMX.Dialogs, FMX.Forms,
  uAppSettings, uThemeManager, uFluentChrome, uFilePanel, uFileOps, UCoreEngine;

const
  DOCK_HEIGHT = 64;
  DOCK_ICON = 48;     //54
  DOCK_GAP = 9;
  DOCK_PAD_X = 6;
  DOCK_SIDE_MARGIN = 10;

type
  TDockKind = (dkFile, dkFolder, dkApp, dkSeparator);

const
  DOCK_SEP_TOKEN = '*SEP*';

type
  TDockOpenFolderEvent = procedure(Sender: TObject; const APath: string) of object;
  TDockGoToEvent = procedure(Sender: TObject; const APath: string) of object;
  TDockStatusEvent = procedure(Sender: TObject; const AText: string) of object;
  TDockCopyFilesEvent = procedure(Sender: TObject; const ADest: string;
    const AFiles: TArray<string>) of object;

  TLaunchDock = class(TLayout)
  private
    FIsland: TRectangle;
    FScroll: THorzScrollBox;
    FStrip: TLayout;
    FEmptyHint: TText;
    FToast: TText;
    FToastTimer: TTimer;
    FTick: TTimer;
    FTipTimer: TTimer;
    FTip: TPopup;
    FTipBox: TRectangle;
    FTipText: TText;
    FTipShadow: TShadowEffect;
    FColors: TThemeColors;
    FTiles: TObjectList<TFmxObject>;
    FAlignMode: TDockAlign;
    FShowSeps: Boolean;
    FUpdating: Boolean;
    FScrollTarget: Single;
    FWheelVel: Single;
    FDropHot: Boolean;
    FDropHotTile: TFmxObject;
    FReorderTile: TFmxObject;
    FReorderStart: TPointF;
    FReorderArmed: Boolean;
    FReorderActive: Boolean;
    FHoverTile: TFmxObject;
    FTipTile: TFmxObject;
    FMenuTile: TFmxObject;
    FOnOpenFolder: TDockOpenFolderEvent;
    FOnGoToObject: TDockGoToEvent;
    FOnStatus: TDockStatusEvent;
    FOnChanged: TNotifyEvent;
    FOnCopyToFolder: TDockCopyFilesEvent;
    FOnEmptyBin: TNotifyEvent;
    FIconQueue: TList<Integer>;
    FIconLock: TObject;
    FLocalBusy: Integer;
    FRemoteBusy: Integer;
    FIdleIcons: Boolean;
    FIdleTimer: TTimer;
    FPulseTimer: TTimer;
    FSaveTimer: TTimer;
    FClickArmed: Boolean;
    FClickTile: TFmxObject;
    FClickDragged: Boolean;
    FOpenGuardPath: string;
    FOpenGuardTick: Cardinal;
    procedure BuildChrome;
    procedure ApplyIslandChrome;
    procedure RelayoutTargets;
    procedure Tick(Sender: TObject);
    procedure TipTick(Sender: TObject);
    procedure ToastTick(Sender: TObject);
    procedure HandleWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
      var Handled: Boolean);
    procedure IslandDragOver(Sender: TObject; const Data: TDragObject;
      const Point: TPointF; var Operation: TDragOperation);
    procedure IslandDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
    procedure IslandDragLeave(Sender: TObject);
    procedure TileMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure TileMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure TileMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure TileMouseEnter(Sender: TObject);
    procedure TileMouseLeave(Sender: TObject);
    procedure MenuChangeClick(Sender: TObject);
    procedure MenuChangePictureClick(Sender: TObject);
    procedure MenuMarkClick(Sender: TObject);
    procedure MenuResetPictureClick(Sender: TObject);
    procedure CommitFolderMark(ATile: TFmxObject; ABmp: FMX.Graphics.TBitmap;
      const ALetters: string; AColor: TAlphaColor; ALight, ABold, AShadow, ALock: Boolean);
    procedure MenuGoToClick(Sender: TObject);
    procedure MenuRemoveClick(Sender: TObject);
    procedure MenuEmptyBinClick(Sender: TObject);
    procedure MenuAddSepClick(Sender: TObject);
    procedure MenuAddBinClick(Sender: TObject);
    function HasRecycleBin: Boolean;
    procedure MenuAlignLeftClick(Sender: TObject);
    procedure MenuAlignCenterClick(Sender: TObject);
    procedure MenuAlignFreeClick(Sender: TObject);
    procedure IslandMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure ShowTileMenu(ATile: TFmxObject);
    procedure ShowBackgroundMenu;
    function OwnerHwnd: NativeUInt;
    function PointInIsland(const AScreen: TPointF): Boolean;
    function PointToStripX(Sender: TObject; const ALocal: TPointF): Single;
    function TileAtStripX(AX: Single): TFmxObject;
    procedure DropOnTile(ATile: TFmxObject; const AFiles: TArray<string>);
    procedure SetAlignMode(AValue: TDockAlign);
    procedure AddSeparatorAt(AIndex: Integer);
    procedure SetDropHot(AHot: Boolean);
    procedure SetDropHotTile(ATile: TFmxObject);
    procedure ShowTipFor(ATile: TFmxObject);
    procedure HideTip;
    procedure ScheduleNotifyChanged;
    procedure NotifyChanged;
    procedure SaveTimerTick(Sender: TObject);
    procedure OpenItem(ATile: TFmxObject);
    procedure GoToItem(ATile: TFmxObject);
    procedure RemoveTile(ATile: TFmxObject; AAnimate: Boolean);
    function AddOne(const APath: string; AInsertAt: Integer; AAnimate: Boolean;
      AFreeX: Single = -1; ADeferIcon: Boolean = False): Boolean;
    procedure EnqueueIcon(ATile: TFmxObject; AForce: Boolean = False);
    procedure PumpIconQueue;
    procedure IdleIconsTick(Sender: TObject);
    procedure PulseTick(Sender: TObject);
    function TileByToken(AToken: Integer): TFmxObject;
    procedure ApplyGlyph(ATile: TFmxObject);
    function TryLoadCachedIcon(ATile: TFmxObject): Boolean;
    procedure SetCustomPicture(ATile: TFmxObject; const AFile: string);
    procedure ApplyIconResult(AToken: Integer; const ACache: string; ABroken: Boolean;
      const APixels: TBytes; AW, AH: Integer; ARemote: Boolean; AWantMark: Boolean);
    function IsPicturePath(const APath: string): Boolean;
    procedure ForgetIconFile(const AName: string);
    function IndexOfPath(const APath: string): Integer;
    function IndexFromStripX(AX: Single): Integer;
    function CollectDataFiles(const Data: TDragObject): TArray<string>;
    procedure FinishReorder;
    procedure UpdateEmptyHint;
    procedure BindTileEvents(ATile: TControl);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ApplyTheme(const AColors: TThemeColors);
    procedure ApplyLanguage;
    procedure ShowToast(const AText: string);
    procedure ApplyDockOptions(AAlign: TDockAlign; AShowSeps: Boolean);
    procedure LoadItems(const APaths: TArray<string>; const AXs: TArray<Single>;
      const AKinds: TArray<Integer>; const ACaptions, AIcons: TArray<string>;
      const ALocked: TArray<Boolean>); overload;
    procedure LoadItems(const APaths: TArray<string>; const AXs: TArray<Single>); overload;
    procedure CollectState(out APaths: TArray<string>; out AXs: TArray<Single>;
      out AKinds: TArray<Integer>; out ACaptions, AIcons: TArray<string>;
      out ALocked: TArray<Boolean>); overload;
    procedure CollectState(out APaths: TArray<string>; out AXs: TArray<Single>); overload;
    procedure NotifyDevicesChanged;
    function CollectPaths: TArray<string>;
    function TryAcceptExternalDrop(const AScreen: TPointF; const APaths: TArray<string>): Boolean;
    function PinPath(const APath: string): Boolean;
    procedure RefreshRecycleIcons;
    property AlignMode: TDockAlign read FAlignMode write SetAlignMode;
    property ShowSeparators: Boolean read FShowSeps;
    property OnOpenFolder: TDockOpenFolderEvent read FOnOpenFolder write FOnOpenFolder;
    property OnGoToObject: TDockGoToEvent read FOnGoToObject write FOnGoToObject;
    property OnStatus: TDockStatusEvent read FOnStatus write FOnStatus;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    property OnCopyToFolder: TDockCopyFilesEvent read FOnCopyToFolder write FOnCopyToFolder;
    property OnEmptyBin: TNotifyEvent read FOnEmptyBin write FOnEmptyBin;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows, Winapi.ShellAPI, Winapi.ShlObj, Winapi.ActiveX, Winapi.CommDlg,
  FMX.Platform.Win, System.SyncObjs, System.Hash, uFileModel, uThumbCache,
  uLang, uLangBind, uFluentEdit;
{$ELSE}
uses
  System.SyncObjs, System.Hash, uFileModel, uThumbCache, uLang, uLangBind;
{$ENDIF}

{$IFDEF MSWINDOWS}
function PickDockFolder(const ATitle, ACurrent: string): string;
var
  Dlg: IFileOpenDialog;
  Item: IShellItem;
  Path: PWideChar;
  Opts: DWORD;
begin
  Result := '';
  if Failed(CoCreateInstance(CLSID_FileOpenDialog, nil, CLSCTX_INPROC_SERVER,
      IFileOpenDialog, Dlg)) then
    Exit;
  Dlg.SetTitle(PWideChar(ATitle));
  Dlg.GetOptions(Opts);
  Dlg.SetOptions(Opts or FOS_PICKFOLDERS or FOS_FORCEFILESYSTEM);
  if (ACurrent <> '') and Succeeded(SHCreateItemFromParsingName(PWideChar(ACurrent),
      nil, IID_IShellItem, Item)) then
    Dlg.SetFolder(Item);
  if Failed(Dlg.Show(0)) then
    Exit;
  if Failed(Dlg.GetResult(Item)) then
    Exit;
  if Succeeded(Item.GetDisplayName(SIGDN_FILESYSPATH, Path)) then
  try
    Result := Path;
  finally
    CoTaskMemFree(Path);
  end;
end;
{$ENDIF}

const
  SCALE_IDLE = 1.0;
  SCALE_HOVER = 1.08;
  SCALE_PRESS = 0.92;
  APPROACH = 0.28;
  SCROLL_APPROACH = 0.075;
  WHEEL_SCALE = 0.30;
  WHEEL_FRICTION = 0.82;
  CELL_W = DOCK_ICON + DOCK_GAP;
  ICON_PAD = 8;
  SEP_CELL = 32;
  SEP_LINE_W = 2;

type
  TDockTile = class(TLayout)
  public
    ItemPath: string;
    Caption: string;
    Kind: TDockKind;
    IsBroken: Boolean;
    IsSep: Boolean;
    SepLine: TRectangle;
    Bg: TRectangle;
    IconHost: TLayout;
    Icon: TImage;
    Fallback: TText;
    ScaleValue: Single;
    TargetScale: Single;
    PosX: Single;
    TargetX: Single;
    OpValue: Single;
    TargetOp: Single;
    CellW: Single;
    TargetCellW: Single;
    Removing: Boolean;
    IconPending: Boolean;
    Token: Integer;
    IconFile: string;
    IconLocked: Boolean;
    FailCount: Integer;
    LastFailTick: Cardinal;
    constructor CreateTile(AOwner: TComponent);
    destructor Destroy; override;
    procedure ApplyVisual(const AColors: TThemeColors; AHovered: Boolean);
    procedure LoadIcon;
    procedure SetupSeparator;
  end;

  TDockIconDone = class
    Dock: TLaunchDock;
    Token: Integer;
    Path: string;
    Kind: TDockKind;
    CacheName: string;
    Broken: Boolean;
    WantMark: Boolean;
    Pixels: TBytes;
    W, H: Integer;
    Remote: Boolean;
    procedure Apply;
  end;

var
  GDockToken: Integer = 1;

function KindFromName(const APath: string): TDockKind;
var
  Ext, Root: string;
  Local: Boolean;
  DT: Cardinal;
begin
  if SameText(APath, DOCK_SEP_TOKEN) then
    Exit(dkSeparator);
  { .grok и .gemini — папки. ExtractFileExt видит точку и считает их файлом. }
  Local := True;
  if IsUncPath(APath) or IsVibeNetworkPath(APath) then
    Local := False
  else
  begin
    Root := ExtractFileDrive(APath);
    if Root <> '' then
    begin
      if Root[Length(Root)] <> '\' then
        Root := Root + '\';
      {$IFDEF MSWINDOWS}
      if not DriveTypeCached(Root, DT) then
      begin
        EnsureDriveTypeAsync(Root);
        Local := False;
      end
      else if (DT = DRIVE_REMOTE) or (DT = DRIVE_NO_ROOT_DIR) or
              (DT = DRIVE_UNKNOWN) then
        Local := False;
      {$ENDIF}
    end;
  end;
  if Local and TDirectory.Exists(APath) then
    Exit(dkFolder);
  Ext := LowerCase(ExtractFileExt(APath));
  if (Ext = '') or APath.EndsWith('\') or APath.EndsWith('/') then
    Exit(dkFolder);
  if (Ext = '.exe') or (Ext = '.lnk') or (Ext = '.msc') or (Ext = '.bat') or
     (Ext = '.cmd') or (Ext = '.com') or (Ext = '.msi') or (Ext = '.ps1') then
    Exit(dkApp);
  Result := dkFile;
end;

function DetectDockKind(const APath: string): TDockKind;
begin
  Result := KindFromName(APath);
end;

function DockIconsDir: string;
begin
  Result := System.IOUtils.TPath.Combine(VibeDataDir, 'DockIcons');
end;

function DockCacheName(const APath: string): string;
begin
  Result := LowerCase(THashMD5.GetHashString(AnsiLowerCase(
    ExcludeTrailingPathDelimiter(APath)))) + '.png';
end;

function DockCachePath(const AName: string): string;
begin
  Result := System.IOUtils.TPath.Combine(DockIconsDir, AName);
end;

function IsDockRemotePath(const APath: string): Boolean;
{$IFDEF MSWINDOWS}
var
  Root: string;
  DT: Cardinal;
{$ENDIF}
begin
  Result := IsUncPath(APath) or IsVibeNetworkPath(APath);
  if Result then
    Exit;
{$IFDEF MSWINDOWS}
  Root := ExtractFileDrive(APath);
  if Root = '' then
    Exit(False);
  if Root[Length(Root)] <> '\' then
    Root := Root + '\';
  if not DriveTypeCached(Root, DT) then
  begin
    { GetDriveType на мёртвой шаре не возвращается и держит UI. }
    EnsureDriveTypeAsync(Root);
    Exit(True);
  end;
  { Отключённая шара часто кэшируется как «нет корня», не как DRIVE_REMOTE. }
  Result := (DT = DRIVE_REMOTE) or (DT = DRIVE_NO_ROOT_DIR) or (DT = DRIVE_UNKNOWN);
{$ENDIF}
end;

function ProbePathExists(const APath: string; ATimeoutMs: Integer): Boolean;
var
  Gate: TEvent;
  Ok: Boolean;
begin
  Result := False;
  if APath = '' then
    Exit;
  Gate := TEvent.Create(nil, True, False, '');
  Ok := False;
  TThread.CreateAnonymousThread(
    procedure
    var
      SR: TSearchRec;
      RC: Integer;
    begin
      RC := System.SysUtils.FindFirst(APath, faAnyFile, SR);
      Ok := RC = 0;
      if RC = 0 then
        System.SysUtils.FindClose(SR);
      if not Ok then
      begin
        RC := System.SysUtils.FindFirst(System.IOUtils.TPath.Combine(APath, '*.*'), faAnyFile, SR);
        Ok := RC = 0;
        if RC = 0 then
          System.SysUtils.FindClose(SR);
      end;
      Gate.SetEvent;
    end).Start;
  if Gate.WaitFor(ATimeoutMs) = wrSignaled then
    Result := Ok;
  Gate.SetEvent;
end;


{ Letterbox: сохранить пропорции, прозрачные поля по краям. }
procedure FitIconIntoSquare(Src: FMX.Graphics.TBitmap; out Fit: FMX.Graphics.TBitmap;
  ASize: Integer = 128);
var
  Scale, Dw, Dh: Single;
  R: TRectF;
begin
  Fit := FMX.Graphics.TBitmap.Create(ASize, ASize);
  Fit.Clear(0);
  if (Src = nil) or (Src.Width < 1) or (Src.Height < 1) then
    Exit;
  Scale := Min(ASize / Src.Width, ASize / Src.Height);
  Dw := Src.Width * Scale;
  Dh := Src.Height * Scale;
  R := TRectF.Create((ASize - Dw) * 0.5, (ASize - Dh) * 0.5,
    (ASize - Dw) * 0.5 + Dw, (ASize - Dh) * 0.5 + Dh);
  if Fit.Canvas.BeginScene then
  try
    Fit.Canvas.DrawBitmap(Src, Src.Bounds, R, 1, True);
  finally
    Fit.Canvas.EndScene;
  end;
end;

function MakeDockCaption(const APath: string): string;
begin
  if IsRecycleBinPath(APath) then
    Exit(L('bin.title'));
  Result := ExtractFileName(ExcludeTrailingPathDelimiter(APath));
  if Result = '' then
    Result := APath;
end;

function PathBroken(const APath: string): Boolean;
begin
  Result := not TFile.Exists(APath) and not TDirectory.Exists(APath);
end;

function SameItemPath(const A, B: string): Boolean;
begin
  Result := SameText(ExcludeTrailingPathDelimiter(A), ExcludeTrailingPathDelimiter(B));
end;

procedure GrayscaleBitmap(Bmp: FMX.Graphics.TBitmap);
var
  Data: TBitmapData;
  X, Y: Integer;
  C: TAlphaColorRec;
  G: Integer;
begin
  if (Bmp = nil) or Bmp.IsEmpty then
    Exit;
  if not Bmp.Map(TMapAccess.ReadWrite, Data) then
    Exit;
  try
    for Y := 0 to Bmp.Height - 1 do
      for X := 0 to Bmp.Width - 1 do
      begin
        C.Color := Data.GetPixel(X, Y);
        G := Round(0.299 * C.R + 0.587 * C.G + 0.114 * C.B);
        C.R := G;
        C.G := G;
        C.B := G;
        Data.SetPixel(X, Y, C.Color);
      end;
  finally
    Bmp.Unmap(Data);
  end;
end;

type
  TFolderMark = record
    Letters: string;
    Color: TAlphaColor;
    Light: Boolean;
    Bold: Boolean;
    Shadow: Boolean;
  end;

const
  MARK_SIG: array[0..8] of Byte = (
    Ord('V'), Ord('I'), Ord('B'), Ord('E'), Ord('M'), Ord('A'), Ord('R'), Ord('K'), Ord('1'));
  { Бит в хвосте PNG: картинка уже с крупными тонированными буквами. }
  MARK_LAYOUT = 8;

var
  GFolderLock: TCriticalSection;
  GFolderPix: TBytes;
  GFolderW: Integer;
  GFolderH: Integer;
  GFolderOk: Boolean;

function RgbColor(R, G, B: Byte): TAlphaColor;
var
  C: TAlphaColorRec;
begin
  C.R := R;
  C.G := G;
  C.B := B;
  C.A := 255;
  Result := C.Color;
end;

function ColorLuma(AColor: TAlphaColor): Integer;
var
  C: TAlphaColorRec;
begin
  C.Color := AColor;
  Result := Round(0.299 * C.R + 0.587 * C.G + 0.114 * C.B);
end;

function LimitScalars(const S: string; AMax: Integer): string;
var
  I, N: Integer;
begin
  Result := '';
  I := 1;
  N := 0;
  while (I <= Length(S)) and (N < AMax) do
  begin
    if (I < Length(S)) and (Ord(S[I]) >= $D800) and (Ord(S[I]) <= $DBFF) and
       (Ord(S[I + 1]) >= $DC00) and (Ord(S[I + 1]) <= $DFFF) then
    begin
      Result := Result + S[I] + S[I + 1];
      Inc(I, 2);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
    Inc(N);
  end;
end;

function FirstScalar(const S: string): string;
begin
  Result := LimitScalars(S, 1);
end;

function ScalarCount(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 1;
  while I <= Length(S) do
  begin
    if (I < Length(S)) and (Ord(S[I]) >= $D800) and (Ord(S[I]) <= $DBFF) and
       (Ord(S[I + 1]) >= $DC00) and (Ord(S[I + 1]) <= $DFFF) then
      Inc(I, 2)
    else
      Inc(I);
    Inc(Result);
  end;
end;

function FolderMarkLetters(const AName: string): string;
var
  Words: TArray<string>;
  I, N: Integer;
  Word, Cur: string;
begin
  SetLength(Words, 0);
  Cur := '';
  for I := 1 to Length(AName) + 1 do
  begin
    if (I > Length(AName)) or (Ord(AName[I]) <= 32) then
    begin
      Word := Trim(Cur);
      Cur := '';
      if Word <> '' then
      begin
        N := Length(Words);
        SetLength(Words, N + 1);
        Words[N] := Word;
      end;
    end
    else
      Cur := Cur + AName[I];
  end;
  if Length(Words) >= 3 then
    Result := FirstScalar(Words[0]) + FirstScalar(Words[1]) + FirstScalar(Words[2])
  else if Length(Words) = 2 then
    Result := FirstScalar(Words[0]) + FirstScalar(Words[1])
  else if Length(Words) = 1 then
    Result := LimitScalars(Words[0], 3)
  else
    Result := LimitScalars(Trim(AName), 3);
end;

function MarkPalette: TArray<TAlphaColor>;
begin
  Result := TArray<TAlphaColor>.Create(
    RgbColor($14, $8A, $3E),
    RgbColor($6A, $1B, $9A),
    RgbColor($E6, $5C, $00),
    RgbColor($8D, $6E, $63),
    RgbColor($C2, $18, $5B),
    RgbColor($4F, $C3, $F7),
    RgbColor($15, $65, $C0),
    RgbColor($F9, $A8, $25),
    RgbColor($00, $89, $7B),
    RgbColor($C6, $28, $28),
    RgbColor($39, $49, $AB),
    RgbColor($7C, $B3, $42),
    RgbColor($AD, $14, $57),
    RgbColor($00, $96, $88),
    RgbColor($EF, $6C, $00),
    RgbColor($5C, $6B, $C0),
    RgbColor($F4, $C4, $30),
    RgbColor($2E, $7D, $32),
    RgbColor($45, $5A, $64),
    RgbColor($6D, $4C, $41));
end;

function NameColor(const AName: string): TAlphaColor;
var
  Pal: TArray<TAlphaColor>;
  H: Cardinal;
  I: Integer;
  S: string;
begin
  Pal := MarkPalette;
  S := AnsiLowerCase(AName);
  H := 2166136261;
  for I := 1 to Length(S) do
    H := (H xor Ord(S[I])) * 16777619;
  Result := Pal[H mod Cardinal(Length(Pal))];
end;

function AutoFolderMark(const AName: string): TFolderMark;
begin
  Result.Letters := FolderMarkLetters(AName);
  Result.Color := NameColor(AName);
  Result.Light := ColorLuma(Result.Color) < 165;
  Result.Bold := True;
  Result.Shadow := True;
end;

function GenericFolderPixels(out APix: TBytes; out AW, AH: Integer): Boolean;
begin
  GFolderLock.Enter;
  try
    if not GFolderOk then
      GFolderOk := GetTypeIconRaw('#dir', True, GFolderPix, GFolderW, GFolderH, 256) and
        (GFolderW >= 16) and (GFolderH >= 16);
    Result := GFolderOk;
    if Result then
    begin
      APix := Copy(GFolderPix, 0, Length(GFolderPix));
      AW := GFolderW;
      AH := GFolderH;
    end
    else
    begin
      SetLength(APix, 0);
      AW := 0;
      AH := 0;
    end;
  finally
    GFolderLock.Leave;
  end;
end;

function FolderHasOwnIcon(const APath: string): Boolean;
var
  IniPath, Line, Sec: string;
  SL: TStringList;
  I, N: Integer;
  InShell: Boolean;
  FS: TFileStream;
  Bom: array[0..2] of Byte;
  Enc: TEncoding;
begin
  Result := False;
  if APath = '' then
    Exit;
  IniPath := System.IOUtils.TPath.Combine(ExcludeTrailingPathDelimiter(APath), 'desktop.ini');
  if not TFile.Exists(IniPath) then
    Exit;
  SL := TStringList.Create;
  FS := nil;
  try
    try
      FS := TFileStream.Create(IniPath, fmOpenRead or fmShareDenyNone);
      N := FS.Read(Bom, 3);
      FS.Position := 0;
      if (N >= 2) and (Bom[0] = $FF) and (Bom[1] = $FE) then
        Enc := TEncoding.Unicode
      else if (N >= 2) and (Bom[0] = $FE) and (Bom[1] = $FF) then
        Enc := TEncoding.BigEndianUnicode
      else
        Enc := TEncoding.UTF8;
      SL.LoadFromStream(FS, Enc);
    except
      Exit;
    end;
    InShell := False;
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then
        Continue;
      if (Line[1] = '[') and (Line[Length(Line)] = ']') then
      begin
        Sec := LowerCase(Copy(Line, 2, Length(Line) - 2));
        InShell := Sec = '.shellclassinfo';
        Continue;
      end;
      if not InShell then
        Continue;
      if SameText(Copy(Line, 1, 13), 'IconResource=') and (Trim(Copy(Line, 14, MaxInt)) <> '') then
        Exit(True);
      if SameText(Copy(Line, 1, 9), 'IconFile=') and (Trim(Copy(Line, 10, MaxInt)) <> '') then
        Exit(True);
    end;
  finally
    FS.Free;
    SL.Free;
  end;
end;

var
  GPlainFolderIcon: Integer = -1;

function PlainFolderIconIndex: Integer;
var
  SFI: TSHFileInfo;
begin
  if GPlainFolderIcon >= 0 then
    Exit(GPlainFolderIcon);
  GPlainFolderIcon := 0;
  FillChar(SFI, SizeOf(SFI), 0);
  {$IFDEF MSWINDOWS}
  if SHGetFileInfo('folder', FILE_ATTRIBUTE_DIRECTORY, SFI, SizeOf(SFI),
       SHGFI_SYSICONINDEX or SHGFI_USEFILEATTRIBUTES) <> 0 then
    GPlainFolderIcon := SFI.iIcon;
  {$ENDIF}
  Result := GPlainFolderIcon;
end;

function ShellFolderUsesPlainIcon(const APath: string): Boolean;
var
  SFI: TSHFileInfo;
begin
  Result := True;
  if APath = '' then
    Exit;
  {$IFDEF MSWINDOWS}
  FillChar(SFI, SizeOf(SFI), 0);
  if SHGetFileInfo(PChar(APath), 0, SFI, SizeOf(SFI), SHGFI_SYSICONINDEX) = 0 then
    Exit;
  Result := SFI.iIcon = PlainFolderIconIndex;
  {$ENDIF}
end;

function FolderWantsMark(const APath: string): Boolean;
begin
  Result := (APath <> '') and (not IsRecycleBinPath(APath)) and
    (not IsDockRemotePath(APath)) and (not FolderHasOwnIcon(APath)) and
    ShellFolderUsesPlainIcon(APath);
end;

function PlainDockFolder(ATile: TDockTile): Boolean;
begin
  Result := (ATile <> nil) and (not ATile.IsSep) and (ATile.Kind = dkFolder) and
    (not IsRecycleBinPath(ATile.ItemPath)) and
    ((ATile.IconFile = '') or SameText(ATile.IconFile, DockCacheName(ATile.ItemPath)));
end;

procedure WriteMarkTrailer(const AFile: string; const AMark: TFolderMark);
var
  FS: TFileStream;
  Bytes: TBytes;
  Flags: Byte;
  Len: Word;
begin
  Bytes := TEncoding.UTF8.GetBytes(AMark.Letters);
  if Length(Bytes) > 24 then
    SetLength(Bytes, 24);
  Flags := 0;
  if AMark.Light then
    Flags := Flags or 1;
  if AMark.Bold then
    Flags := Flags or 2;
  if AMark.Shadow then
    Flags := Flags or 4;
  Flags := Flags or MARK_LAYOUT;
  Len := Word(Length(Bytes));
  FS := TFileStream.Create(AFile, fmOpenReadWrite or fmShareDenyNone);
  try
    FS.Position := FS.Size;
    FS.WriteBuffer(MARK_SIG, SizeOf(MARK_SIG));
    FS.WriteBuffer(Flags, 1);
    FS.WriteBuffer(Len, 2);
    if Len > 0 then
      FS.WriteBuffer(Bytes[0], Len);
    FS.WriteBuffer(AMark.Color, SizeOf(AMark.Color));
  finally
    FS.Free;
  end;
end;

function ReadMarkTrailer(const AFile: string; out AMark: TFolderMark;
  out AFlags: Byte): Boolean;
var
  FS: TFileStream;
  Buf: TBytes;
  N, I, Sig, Len: Integer;
  Flags: Byte;
begin
  Result := False;
  AFlags := 0;
  AMark := AutoFolderMark('');
  if not TFile.Exists(AFile) then
    Exit;
  FS := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
  try
    N := FS.Size;
    if N < 16 then
      Exit;
    if N > 64 then
      N := 64;
    SetLength(Buf, N);
    FS.Position := FS.Size - N;
    FS.ReadBuffer(Buf[0], N);
  finally
    FS.Free;
  end;
  Sig := -1;
  for I := 0 to N - 16 do
    if (Buf[I] = MARK_SIG[0]) and (Buf[I + 1] = MARK_SIG[1]) and
       (Buf[I + 2] = MARK_SIG[2]) and (Buf[I + 3] = MARK_SIG[3]) and
       (Buf[I + 4] = MARK_SIG[4]) and (Buf[I + 5] = MARK_SIG[5]) and
       (Buf[I + 6] = MARK_SIG[6]) and (Buf[I + 7] = MARK_SIG[7]) and
       (Buf[I + 8] = MARK_SIG[8]) then
      Sig := I;
  if Sig < 0 then
    Exit;
  if Sig + 12 > N then
    Exit;
  Flags := Buf[Sig + 9];
  Len := Buf[Sig + 10] or (Buf[Sig + 11] shl 8);
  if (Len < 0) or (Len > 24) or (Sig + 12 + Len + 4 > N) then
    Exit;
  if Len > 0 then
    AMark.Letters := TEncoding.UTF8.GetString(Buf, Sig + 12, Len)
  else
    AMark.Letters := '';
  Move(Buf[Sig + 12 + Len], AMark.Color, 4);
  AMark.Light := (Flags and 1) <> 0;
  AMark.Bold := (Flags and 2) <> 0;
  AMark.Shadow := (Flags and 4) <> 0;
  AFlags := Flags;
  Result := True;
end;

function MarkFileReady(const AFile: string): Boolean;
var
  Mark: TFolderMark;
  Flags: Byte;
begin
  Result := ReadMarkTrailer(AFile, Mark, Flags) and ((Flags and MARK_LAYOUT) <> 0);
end;

function Win10MarkPictureStale(Bmp: FMX.Graphics.TBitmap): Boolean;
var
  Data: TBitmapData;
  X, Y, MaxC, MinC, LeftEdge, LetterX: Integer;
  C: TAlphaColorRec;
  Lum: Single;
begin
  { Папка ещё не у левого края, или бледные буквы всё ещё правее 3/8 ширины.
    После сдвига на четверть ширины повторно не рисуем. }
  Result := False;
  if (Bmp = nil) or (Bmp.Width < 8) or (Bmp.Height < 8) then
    Exit;
  if not Bmp.Map(TMapAccess.Read, Data) then
    Exit;
  LeftEdge := -1;
  LetterX := Bmp.Width;
  try
    for Y := 0 to Bmp.Height - 1 do
      for X := 0 to Bmp.Width - 1 do
      begin
        C.Color := Data.GetPixel(X, Y);
        if C.A < 40 then
          Continue;
        if (LeftEdge < 0) or (X < LeftEdge) then
          LeftEdge := X;
        MaxC := C.R;
        if C.G > MaxC then
          MaxC := C.G;
        if C.B > MaxC then
          MaxC := C.B;
        MinC := C.R;
        if C.G < MinC then
          MinC := C.G;
        if C.B < MinC then
          MinC := C.B;
        Lum := 0.299 * C.R + 0.587 * C.G + 0.114 * C.B;
        if (Lum >= 165) and ((MaxC - MinC) <= 110) and (X < LetterX) then
          LetterX := X;
      end;
  finally
    Bmp.Unmap(Data);
  end;
  if LeftEdge > 3 then
    Exit(True);
  Result := (LetterX < Bmp.Width) and (LetterX > Round(Bmp.Width * 0.38));
end;

function MarkInk(AColor: TAlphaColor; ALight: Boolean): TAlphaColor;
begin
  { Светлый стиль — бледный оттенок папки, тёмный — густой оттенок того же тона. }
  if ALight then
    Result := LightenColor(AColor, 0.74)
  else
    Result := DarkenColor(AColor, 0.50);
end;

function MarkShade(AColor: TAlphaColor; ALight: Boolean): TAlphaColor;
begin
  if ALight then
    Result := ThemeAdjustAlpha(DarkenColor(AColor, 0.55), $C0)
  else
    Result := ThemeAdjustAlpha(DarkenColor(AColor, 0.78), $A0);
end;

procedure RecolorFolderBody(Bmp: FMX.Graphics.TBitmap; AColor: TAlphaColor);
var
  Data: TBitmapData;
  X, Y: Integer;
  C, Tgt: TAlphaColorRec;
  MaxC, MinC: Integer;
  Sat, Lum, Scale: Single;
begin
  if (Bmp = nil) or Bmp.IsEmpty then
    Exit;
  Tgt.Color := AColor;
  if not Bmp.Map(TMapAccess.ReadWrite, Data) then
    Exit;
  try
    for Y := 0 to Bmp.Height - 1 do
      for X := 0 to Bmp.Width - 1 do
      begin
        C.Color := Data.GetPixel(X, Y);
        if C.A < 16 then
          Continue;
        MaxC := C.R;
        if C.G > MaxC then
          MaxC := C.G;
        if C.B > MaxC then
          MaxC := C.B;
        MinC := C.R;
        if C.G < MinC then
          MinC := C.G;
        if C.B < MinC then
          MinC := C.B;
        if MaxC < 8 then
          Continue;
        Sat := (MaxC - MinC) / MaxC;
        if Sat < 0.22 then
          Continue;
        Lum := (0.299 * C.R + 0.587 * C.G + 0.114 * C.B) / 255;
        Scale := Lum / 0.70;
        if Scale < 0.18 then
          Scale := 0.18;
        if Scale > 1.28 then
          Scale := 1.28;
        C.R := EnsureRange(Round(Tgt.R * Scale), 0, 255);
        C.G := EnsureRange(Round(Tgt.G * Scale), 0, 255);
        C.B := EnsureRange(Round(Tgt.B * Scale), 0, 255);
        Data.SetPixel(X, Y, C.Color);
      end;
  finally
    Bmp.Unmap(Data);
  end;
end;

procedure RenderFolderMark(ABase: FMX.Graphics.TBitmap; const AMark: TFolderMark;
  out AOut: FMX.Graphics.TBitmap);
var
  Fit: FMX.Graphics.TBitmap;
  Data, OutData: TBitmapData;
  X, Y, DX, DY, SX, ShiftX, MaxW, BodyTop: Integer;
  C, Sh: TAlphaColorRec;
  ShA: Byte;
  Shade: array[0..127, 0..127] of Byte;
  RowL, RowR: array[0..127] of Integer;
  L, T, R, Btm: Integer;
  Body, Ink, Dest: TRectF;
  Style: TFontStyles;
  Shadow: TAlphaColor;
  TextLeft, TextTop, TW, TH, Avail, CY: Single;
  NFit: Integer;
begin
  AOut := nil;
  FitIconIntoSquare(ABase, Fit, 128);
  try
    RecolorFolderBody(Fit, AMark.Color);
    AOut := FMX.Graphics.TBitmap.Create(128, 128);
    AOut.Clear(0);
    FillChar(Shade, SizeOf(Shade), 0);
    L := 128;
    T := 128;
    R := 0;
    Btm := 0;
    for Y := 0 to 127 do
    begin
      RowL[Y] := 127;
      RowR[Y] := -1;
    end;
    if Fit.Map(TMapAccess.Read, Data) then
    try
      for Y := 0 to Fit.Height - 1 do
        for X := 0 to Fit.Width - 1 do
        begin
          C.Color := Data.GetPixel(X, Y);
          if C.A >= 40 then
          begin
            if X < L then
              L := X;
            if Y < T then
              T := Y;
            if X > R then
              R := X;
            if Y > Btm then
              Btm := Y;
            if (Y >= 0) and (Y <= 127) then
            begin
              if X < RowL[Y] then
                RowL[Y] := X;
              if X > RowR[Y] then
                RowR[Y] := X;
            end;
          end;
          if C.A < 24 then
            Continue;
          DX := X + 2;
          DY := Y + 3;
          if (DX < 0) or (DY < 0) or (DX > 127) or (DY > 127) then
            Continue;
          ShA := C.A div 4;
          if ShA > Shade[DX, DY] then
            Shade[DX, DY] := ShA;
        end;
    finally
      Fit.Unmap(Data);
    end;
    { На 10 папка уезжает к левому краю. На 11 ShiftX = 0, картинка как была. }
    ShiftX := 0;
    if (WindowsVersion < 11) and (R > L) then
      ShiftX := Max(0, L - 2);
    if AOut.Map(TMapAccess.Write, OutData) then
    try
      Sh.R := 0;
      Sh.G := 0;
      Sh.B := 0;
      for Y := 0 to 127 do
        for X := 0 to 127 do
          if Shade[X, Y] >= 8 then
          begin
            SX := X - ShiftX;
            if (SX < 0) or (SX > 127) then
              Continue;
            Sh.A := Shade[X, Y];
            OutData.SetPixel(SX, Y, Sh.Color);
          end;
    finally
      AOut.Unmap(OutData);
    end;
    if AOut.Canvas.BeginScene then
    try
      Dest := AOut.Bounds;
      Dest.Offset(-ShiftX, 0);
      AOut.Canvas.DrawBitmap(Fit, Fit.Bounds, Dest, 1, True);
      if (AMark.Letters <> '') and (R > L + 8) and (Btm > T + 8) then
      begin
        Body := TRectF.Create(L, T + (Btm - T) * 0.20, R + 1, Btm + 1 - (Btm - T) * 0.04);
        AOut.Canvas.Font.Family := 'Segoe UI, Segoe UI Emoji';
        if ScalarCount(AMark.Letters) <= 1 then
          AOut.Canvas.Font.Size := Max(36, Body.Height * 1.04)
        else if ScalarCount(AMark.Letters) = 2 then
          AOut.Canvas.Font.Size := Max(32, Body.Height * 0.84)
        else
          AOut.Canvas.Font.Size := Max(22, Body.Height * 0.58);
        Style := [];
        if AMark.Bold then
          Style := [TFontStyle.fsBold];
        AOut.Canvas.Font.Style := Style;
        AOut.Canvas.Fill.Kind := TBrushKind.Solid;
        if WindowsVersion < 11 then
        begin
          { Буквы с четверти ширины и выше язычка, на теле. Прямоугольник шире
            строки, чтобы FillText не обрезал глифы. }
          BodyTop := T;
          MaxW := 0;
          if (T >= 0) and (T <= 127) and (Btm >= T) then
          begin
            for Y := T to Min(Btm, 127) do
              if RowR[Y] >= RowL[Y] then
                MaxW := Max(MaxW, RowR[Y] - RowL[Y]);
            if MaxW > 8 then
              for Y := T to Min(Btm, 127) do
                if (RowR[Y] >= RowL[Y]) and
                   (RowR[Y] - RowL[Y] >= MaxW * 72 div 100) then
                begin
                  BodyTop := Y;
                  Break;
                end;
          end;
          if BodyTop > T + 2 then
            CY := BodyTop + (Btm - BodyTop) * 0.34
          else
            CY := T + (Btm - T) * 0.38;
          TextLeft := AOut.Width * 0.25;
          Avail := AOut.Width - 4 - TextLeft;
          if Avail < 8 then
            Avail := 8;
          for NFit := 1 to 4 do
          begin
            TW := AOut.Canvas.TextWidth(AMark.Letters);
            TH := AOut.Canvas.TextHeight(AMark.Letters);
            if ((TW <= Avail) and (TH <= 120)) or
               (AOut.Canvas.Font.Size <= 12) or (TW < 1) then
              Break;
            AOut.Canvas.Font.Size := Max(12, AOut.Canvas.Font.Size *
              Min(Avail / Max(TW, 1), 120 / Max(TH, 1)) * 0.96);
          end;
          TW := AOut.Canvas.TextWidth(AMark.Letters);
          TH := AOut.Canvas.TextHeight(AMark.Letters);
          if TW < 1 then
            TW := Avail;
          if TH < 1 then
            TH := 1;
          TextTop := CY - TH * 0.5;
          if TextTop < 1 then
            TextTop := 1;
          if TextTop + TH > 127 then
            TextTop := 127 - TH;
          if TextTop < 1 then
            TextTop := 1;
          Ink := TRectF.Create(TextLeft, TextTop,
            Min(127, TextLeft + TW + 2), TextTop + TH);
          if AMark.Shadow then
          begin
            Shadow := MarkShade(AMark.Color, AMark.Light);
            AOut.Canvas.Fill.Color := Shadow;
            Body := Ink;
            Body.Offset(1.2, 1.2);
            AOut.Canvas.FillText(Body, AMark.Letters, False, 1, [],
              TTextAlign.Leading, TTextAlign.Center);
          end;
          AOut.Canvas.Fill.Color := MarkInk(AMark.Color, AMark.Light);
          AOut.Canvas.FillText(Ink, AMark.Letters, False, 1, [],
            TTextAlign.Leading, TTextAlign.Center);
        end
        else
        begin
          if AMark.Shadow then
          begin
            Shadow := MarkShade(AMark.Color, AMark.Light);
            AOut.Canvas.Fill.Color := Shadow;
            AOut.Canvas.FillText(Body, AMark.Letters, False, 1, [],
              TTextAlign.Center, TTextAlign.Center);
            Body.Offset(-1.2, -1.2);
          end;
          AOut.Canvas.Fill.Color := MarkInk(AMark.Color, AMark.Light);
          AOut.Canvas.FillText(Body, AMark.Letters, False, 1, [],
            TTextAlign.Center, TTextAlign.Center);
        end;
      end;
    finally
      AOut.Canvas.EndScene;
    end;
  finally
    Fit.Free;
  end;
end;

procedure MigrateFolderMark(ATile: TDockTile);
var
  Fn: string;
  Mark: TFolderMark;
  Flags: Byte;
  Pix: TBytes;
  W, H: Integer;
  Base, OutBmp: FMX.Graphics.TBitmap;
begin
  if (ATile = nil) or ATile.IsSep or not ATile.IconLocked then
    Exit;
  if not PlainDockFolder(ATile) or IsDockRemotePath(ATile.ItemPath) or
     FolderHasOwnIcon(ATile.ItemPath) then
    Exit;
  Fn := DockCachePath(DockCacheName(ATile.ItemPath));
  if not ReadMarkTrailer(Fn, Mark, Flags) or ((Flags and MARK_LAYOUT) <> 0) then
    Exit;
  if not GenericFolderPixels(Pix, W, H) then
    Exit;
  Base := nil;
  OutBmp := nil;
  RawToFmxBitmap(Pix, W, H, Base);
  if Base = nil then
    Exit;
  try
    RenderFolderMark(Base, Mark, OutBmp);
    if OutBmp = nil then
      Exit;
    try
      ForceDirectories(DockIconsDir);
      OutBmp.SaveToFile(Fn);
      WriteMarkTrailer(Fn, Mark);
      ATile.Icon.Bitmap.Assign(OutBmp);
      ATile.Icon.Visible := True;
      ATile.Fallback.Visible := False;
    except
    end;
  finally
    OutBmp.Free;
    Base.Free;
  end;
end;

function DockApproach(var AValue: Single; ATarget, ASpeed: Single): Boolean;
begin
  AValue := AValue + (ATarget - AValue) * ASpeed;
  if Abs(ATarget - AValue) < 0.004 then
  begin
    AValue := ATarget;
    Result := True;
  end
  else
    Result := False;
end;

function TileOf(AObj: TFmxObject): TDockTile;
begin
  if AObj is TDockTile then
    Result := TDockTile(AObj)
  else
    Result := nil;
end;

{ TDockTile }

constructor TDockTile.CreateTile(AOwner: TComponent);
begin
  inherited Create(AOwner);
  HitTest := True;
  Cursor := crHandPoint;
  CanFocus := False;
  Width := DOCK_ICON;
  Height := DOCK_ICON;
  ScaleValue := 0.8;
  TargetScale := SCALE_IDLE;
  OpValue := 0;
  TargetOp := 1;
  CellW := CELL_W;
  TargetCellW := CELL_W;
  IsSep := False;
  IconPending := False;
  IconLocked := False;
  IconFile := '';
  FailCount := 0;
  LastFailTick := 0;
  Token := AtomicIncrement(GDockToken);
  Opacity := 0;

  Bg := TRectangle.Create(Self);
  Bg.Parent := Self;
  Bg.Align := TAlignLayout.Client;
  Bg.HitTest := False;
  Bg.XRadius := 10;
  Bg.YRadius := 10;
  Bg.Stroke.Kind := TBrushKind.None;
  Bg.Fill.Kind := TBrushKind.Solid;
  Bg.Fill.Color := TAlphaColors.Null;

  IconHost := TLayout.Create(Self);
  IconHost.Parent := Self;
  IconHost.Align := TAlignLayout.Center;
  IconHost.HitTest := False;
  IconHost.Width := DOCK_ICON * ScaleValue;
  IconHost.Height := DOCK_ICON * ScaleValue;
  IconHost.Scale.X := 1;
  IconHost.Scale.Y := 1;

  Icon := TImage.Create(Self);
  Icon.Parent := IconHost;
  Icon.Align := TAlignLayout.Client;
  Icon.HitTest := False;
  Icon.WrapMode := TImageWrapMode.Fit;
  Icon.Margins.Rect := TRectF.Create(ICON_PAD, ICON_PAD, ICON_PAD, ICON_PAD);

  Fallback := TText.Create(Self);
  Fallback.Parent := IconHost;
  Fallback.Align := TAlignLayout.Client;
  Fallback.HitTest := False;
  Fallback.Visible := False;
  Fallback.TextSettings.Font.Family := FluentIconFamily;
  Fallback.TextSettings.Font.Size := 20;
  Fallback.TextSettings.HorzAlign := TTextAlign.Center;
  Fallback.TextSettings.VertAlign := TTextAlign.Center;

  SepLine := TRectangle.Create(Self);
  SepLine.Parent := Self;
  SepLine.Align := TAlignLayout.Center;
  SepLine.Width := SEP_LINE_W;
  SepLine.Height := 28;
  SepLine.XRadius := 1;
  SepLine.YRadius := 1;
  SepLine.Stroke.Kind := TBrushKind.None;
  SepLine.Fill.Kind := TBrushKind.Solid;
  SepLine.HitTest := False;
  SepLine.Visible := False;
end;

procedure TDockTile.SetupSeparator;
begin
  IsSep := True;
  Kind := dkSeparator;
  ItemPath := DOCK_SEP_TOKEN;
  Caption := L('dock.sep');
  IsBroken := False;
  Width := SEP_CELL;
  IconHost.Visible := False;
  Icon.Visible := False;
  Fallback.Visible := False;
  SepLine.Visible := True;
  Cursor := crDefault;
  TargetCellW := SEP_CELL;
  CellW := SEP_CELL;
end;

destructor TDockTile.Destroy;
begin
  inherited;
end;

procedure TDockTile.ApplyVisual(const AColors: TThemeColors; AHovered: Boolean);
begin
  if IsSep then
  begin
    Bg.Fill.Color := TAlphaColors.Null;
    SepLine.Fill.Color := AColors.DividerColor;
    if SepLine.Fill.Color = 0 then
      SepLine.Fill.Color := AColors.SubTextColor;
    Exit;
  end;
  if AHovered and not Removing then
    Bg.Fill.Color := AColors.ItemHover
  else
    Bg.Fill.Color := TAlphaColors.Null;
  if IsBroken then
    Icon.Opacity := 0.45
  else
    Icon.Opacity := 1;
  Fallback.TextSettings.FontColor := AColors.SubTextColor;
  Fallback.Opacity := Icon.Opacity;
end;

procedure TDockTile.LoadIcon;
begin
  if IsSep then
    Exit;
  if (Icon.Bitmap <> nil) and (Icon.Bitmap.Width > 0) then
  begin
    Fallback.Visible := False;
    Exit;
  end;
  case Kind of
    dkFolder:
      if IsRecycleBinPath(ItemPath) then
        Fallback.Text := #$E74D
      else
        Fallback.Text := '';
    dkApp:    Fallback.Text := '';
  else
    Fallback.Text := '';
  end;
  Fallback.Visible := True;
end;

{ TLaunchDock }

constructor TLaunchDock.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  HitTest := False;
  Height := DOCK_HEIGHT;
  FColors := GetThemeColors(atSystem);
  FAlignMode := daLeft;
  FShowSeps := True;
  FUpdating := False;
  FScrollTarget := 0;
  FWheelVel := 0;
  FTiles := TObjectList<TFmxObject>.Create(True);
  FIconQueue := TList<Integer>.Create;
  FIconLock := TCriticalSection.Create;
  FLocalBusy := 0;
  FRemoteBusy := 0;
  FIdleIcons := False;
  BuildChrome;
  RegisterFileDragDropHook(TryAcceptExternalDrop);

  FIdleTimer := TTimer.Create(Self);
  FIdleTimer.Interval := 3000;
  FIdleTimer.Enabled := False;
  FIdleTimer.OnTimer := IdleIconsTick;
  FPulseTimer := TTimer.Create(Self);
  FPulseTimer.Interval := 12000;
  FPulseTimer.Enabled := True;
  FPulseTimer.OnTimer := PulseTick;

  FSaveTimer := TTimer.Create(Self);
  FSaveTimer.Interval := 450;
  FSaveTimer.Enabled := False;
  FSaveTimer.OnTimer := SaveTimerTick;

  FTick := TTimer.Create(Self);
  FTick.Interval := 16;
  FTick.OnTimer := Tick;
  FTick.Enabled := True;

  FTipTimer := TTimer.Create(Self);
  FTipTimer.Interval := 400;
  FTipTimer.Enabled := False;
  FTipTimer.OnTimer := TipTick;

  FToastTimer := TTimer.Create(Self);
  FToastTimer.Interval := 1600;
  FToastTimer.Enabled := False;
  FToastTimer.OnTimer := ToastTick;
end;

destructor TLaunchDock.Destroy;
begin
  RegisterFileDragDropHook(nil);
  HideTip;
  if Assigned(FIdleTimer) then
    FIdleTimer.Enabled := False;
  if Assigned(FPulseTimer) then
    FPulseTimer.Enabled := False;
  if Assigned(FSaveTimer) then
    FSaveTimer.Enabled := False;
  FreeAndNil(FTiles);
  FreeAndNil(FIconQueue);
  FreeAndNil(FIconLock);
  inherited;
end;

procedure TLaunchDock.BuildChrome;
begin
  FIsland := TRectangle.Create(Self);
  FIsland.Parent := Self;
  FIsland.Align := TAlignLayout.Client;
  FIsland.Margins.Rect := TRectF.Create(DOCK_SIDE_MARGIN, 0, DOCK_SIDE_MARGIN, 0);
  FIsland.XRadius := 16;
  FIsland.YRadius := 16;
  FIsland.Stroke.Kind := TBrushKind.Solid;
  FIsland.Stroke.Thickness := 1;
  FIsland.Fill.Kind := TBrushKind.Solid;
  FIsland.HitTest := True;
  FIsland.OnMouseWheel := HandleWheel;
  FIsland.OnMouseDown := IslandMouseDown;
  FIsland.OnDragOver := IslandDragOver;
  FIsland.OnDragDrop := IslandDragDrop;
  FIsland.OnDragLeave := IslandDragLeave;

  FScroll := THorzScrollBox.Create(Self);
  FScroll.Parent := FIsland;
  FScroll.Align := TAlignLayout.Client;
  FScroll.Margins.Rect := TRectF.Create(DOCK_PAD_X, 5, DOCK_PAD_X, 5);
  FScroll.ShowScrollBars := False;
  FScroll.HitTest := True;
  FScroll.OnMouseWheel := HandleWheel;
  FScroll.OnMouseDown := IslandMouseDown;
  FScroll.OnDragOver := IslandDragOver;
  FScroll.OnDragDrop := IslandDragDrop;
  FScroll.OnDragLeave := IslandDragLeave;
  FScroll.AniCalculations.Animation := False;
  FScroll.AniCalculations.BoundsAnimation := False;
  FScroll.AniCalculations.AutoShowing := False;
  FScroll.AniCalculations.TouchTracking := [];

  FStrip := TLayout.Create(Self);
  FStrip.Parent := FScroll;
  FStrip.Align := TAlignLayout.None;
  FStrip.Position.Point := TPointF.Zero;
  FStrip.Height := DOCK_ICON;
  FStrip.Width := DOCK_ICON;
  FStrip.HitTest := True;
  FStrip.OnMouseWheel := HandleWheel;
  FStrip.OnMouseDown := IslandMouseDown;
  FStrip.OnDragOver := IslandDragOver;
  FStrip.OnDragDrop := IslandDragDrop;
  FStrip.OnDragLeave := IslandDragLeave;

  FEmptyHint := TText.Create(Self);
  FEmptyHint.Parent := FIsland;
  FEmptyHint.Align := TAlignLayout.Client;
  FEmptyHint.HitTest := False;
  TrText(FEmptyHint, 'dock.empty');
  FEmptyHint.TextSettings.Font.Family := FluentFontFamily;
  FEmptyHint.TextSettings.Font.Size := 12;
  FEmptyHint.TextSettings.HorzAlign := TTextAlign.Center;
  FEmptyHint.TextSettings.VertAlign := TTextAlign.Center;

  FToast := TText.Create(Self);
  FToast.Parent := FIsland;
  FToast.Align := TAlignLayout.None;
  FToast.HitTest := False;
  FToast.Visible := False;
  FToast.TextSettings.Font.Family := FluentFontFamily;
  FToast.TextSettings.Font.Size := 11;
  FToast.TextSettings.HorzAlign := TTextAlign.Trailing;
  FToast.TextSettings.VertAlign := TTextAlign.Center;

  FTip := TPopup.Create(Self);
  FTip.Parent := Self;
  FTip.ClipChildren := False;
  FTip.BorderWidth := 0;
  FTip.Width := 220 + 36;
  FTip.Height := 28 + 36;
  FTip.Placement := TPlacement.BottomCenter;
  FTip.VerticalOffset := -14;

  FTipBox := TRectangle.Create(FTip);
  FTipBox.Parent := FTip;
  FTipBox.Align := TAlignLayout.Client;
  FTipBox.Margins.Rect := TRectF.Create(18, 14, 18, 22);
  FTipBox.XRadius := 6;
  FTipBox.YRadius := 6;
  FTipBox.Stroke.Kind := TBrushKind.Solid;
  FTipBox.Stroke.Thickness := 1;
  FTipBox.ClipChildren := False;

  FTipShadow := TShadowEffect.Create(FTipBox);
  FTipShadow.Parent := FTipBox;
  ApplyFluentShadow(FTipShadow, FColors.IsDark);

  FTipText := TText.Create(FTip);
  FTipText.Parent := FTipBox;
  FTipText.Align := TAlignLayout.Client;
  FTipText.Margins.Rect := TRectF.Create(10, 0, 10, 0);
  FTipText.TextSettings.Font.Family := FluentFontFamily;
  FTipText.TextSettings.Font.Size := 11;
  FTipText.TextSettings.HorzAlign := TTextAlign.Center;
  FTipText.TextSettings.VertAlign := TTextAlign.Center;

  ApplyIslandChrome;
end;

function TLaunchDock.OwnerHwnd: NativeUInt;
begin
  Result := 0;
  {$IFDEF MSWINDOWS}
  if Root <> nil then
    Result := NativeUInt(FormToHWND(TCommonCustomForm(Root)));
  {$ENDIF}
end;

procedure TLaunchDock.ShowTileMenu(ATile: TFmxObject);
{$IFDEF MSWINDOWS}
var
  Tile: TDockTile;
  Pop: HMENU;
  Pt: TPoint;
  Cmd: UINT;
  Wnd: HWND;
  CanEdit: Boolean;
  Flags: UINT;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  Tile := TileOf(ATile);
  if Tile = nil then
    Exit;
  HideTip;
  FMenuTile := Tile;
  CanEdit := (not Tile.IsSep) and (not Tile.IsBroken);
  Wnd := HWND(OwnerHwnd);
  if Wnd = 0 then
    Wnd := GetDesktopWindow;
  Pop := CreatePopupMenu;
  if Pop = 0 then
    Exit;
  Cmd := 0;
  try
    Flags := MF_STRING;
    if not CanEdit then
      Flags := Flags or MF_GRAYED;
    if IsRecycleBinPath(Tile.ItemPath) then
    begin
      AppendMenu(Pop, MF_STRING, 6, PChar(L('bin.empty')));
      AppendMenu(Pop, MF_STRING, 5, PChar(L('dock.remove')));
    end
    else
    begin
      if not Tile.IsSep then
        AppendMenu(Pop, Flags, 1, PChar(L('dock.change')));
      if (Tile.Kind = dkFolder) and not IsRecycleBinPath(Tile.ItemPath) then
        AppendMenu(Pop, Flags, 8, PChar(L('dock.mark')));
      if not Tile.IsSep then
        AppendMenu(Pop, MF_STRING, 2, PChar(L('dock.picture')));
      if (not Tile.IsSep) and ((Tile.IconFile <> '') or Tile.IconLocked) then
        AppendMenu(Pop, MF_STRING, 3, PChar(L('dock.resetpic')));
      AppendMenu(Pop, Flags, 4, PChar(L('dock.goto')));
      AppendMenu(Pop, MF_STRING, 5, PChar(L('dock.remove')));
      if not HasRecycleBin then
      begin
        AppendMenu(Pop, MF_SEPARATOR, 0, nil);
        AppendMenu(Pop, MF_STRING, 7, PChar(L('dock.addbin')));
      end;
    end;
    GetCursorPos(Pt);
    Cmd := UINT(TrackPopupMenuEx(Pop,
      TPM_RETURNCMD or TPM_RIGHTBUTTON or TPM_LEFTALIGN or TPM_TOPALIGN,
      Pt.X, Pt.Y, Wnd, nil));
    ReleaseCapture;
  finally
    DestroyMenu(Pop);
  end;
  case Cmd of
    1: MenuChangeClick(nil);
    2: MenuChangePictureClick(nil);
    3: MenuResetPictureClick(nil);
    4: MenuGoToClick(nil);
    5: MenuRemoveClick(nil);
    6: MenuEmptyBinClick(nil);
    7: MenuAddBinClick(nil);
    8: MenuMarkClick(nil);
  end;
  {$ENDIF}
end;

procedure TLaunchDock.ShowBackgroundMenu;
{$IFDEF MSWINDOWS}
var
  Pop: HMENU;
  Pt: TPoint;
  Cmd: UINT;
  Wnd: HWND;
  FlLeft, FlCenter, FlFree: UINT;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  HideTip;
  Wnd := HWND(OwnerHwnd);
  if Wnd = 0 then
    Wnd := GetDesktopWindow;
  Pop := CreatePopupMenu;
  if Pop = 0 then
    Exit;
  Cmd := 0;
  FlLeft := MF_STRING;
  FlCenter := MF_STRING;
  FlFree := MF_STRING;
  if FAlignMode = daLeft then
    FlLeft := FlLeft or MF_CHECKED;
  if FAlignMode = daCenter then
    FlCenter := FlCenter or MF_CHECKED;
  if FAlignMode = daFree then
    FlFree := FlFree or MF_CHECKED;
  try
    AppendMenu(Pop, MF_STRING, 1, PChar(L('dock.addsep')));
    if not HasRecycleBin then
      AppendMenu(Pop, MF_STRING, 5, PChar(L('dock.addbin')));
    AppendMenu(Pop, MF_SEPARATOR, 0, nil);
    AppendMenu(Pop, FlLeft, 2, PChar(L('dock.align.left')));
    AppendMenu(Pop, FlCenter, 3, PChar(L('dock.align.center')));
    AppendMenu(Pop, FlFree, 4, PChar(L('dock.align.free')));
    GetCursorPos(Pt);
    Cmd := UINT(TrackPopupMenuEx(Pop,
      TPM_RETURNCMD or TPM_RIGHTBUTTON or TPM_LEFTALIGN or TPM_TOPALIGN,
      Pt.X, Pt.Y, Wnd, nil));
    ReleaseCapture;
  finally
    DestroyMenu(Pop);
  end;
  case Cmd of
    1: MenuAddSepClick(nil);
    2: MenuAlignLeftClick(nil);
    3: MenuAlignCenterClick(nil);
    4: MenuAlignFreeClick(nil);
    5: MenuAddBinClick(nil);
  end;
  {$ENDIF}
end;

procedure TLaunchDock.ApplyIslandChrome;
begin
  if FDropHot then
  begin
    FIsland.Fill.Color := ThemeAdjustAlpha(FColors.SelectionColor, $22);
    FIsland.Stroke.Color := ThemeAdjustAlpha(FColors.SelectionColor, $80);
  end
  else
  begin
    FIsland.Fill.Color := FColors.DockBackground;
    FIsland.Stroke.Color := FColors.CardStroke;
  end;
  FEmptyHint.TextSettings.FontColor := FColors.DisabledTextColor;
  FToast.TextSettings.FontColor := FColors.TextColor;
  FTipBox.Fill.Color := FColors.CardBackground;
  FTipBox.Stroke.Color := FColors.CardStroke;
  FTipText.TextSettings.FontColor := FColors.TextColor;
  ApplyFluentShadow(FTipShadow, FColors.IsDark);
end;

procedure TLaunchDock.ApplyLanguage;
var
  I: Integer;
  Tile: TDockTile;
begin
  if Assigned(FEmptyHint) then
    FEmptyHint.Text := L('dock.empty');
  if FTiles <> nil then
    for I := 0 to FTiles.Count - 1 do
    begin
      Tile := TileOf(FTiles[I]);
      if (Tile <> nil) and Tile.IsSep then
        Tile.Caption := L('dock.sep');
    end;
  Repaint;
end;

procedure TLaunchDock.ApplyTheme(const AColors: TThemeColors);
var
  I: Integer;
  Tile: TDockTile;
begin
  FColors := AColors;
  ApplyIslandChrome;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if Tile <> nil then
      Tile.ApplyVisual(FColors, FHoverTile = Tile);
  end;
end;

procedure TLaunchDock.BindTileEvents(ATile: TControl);
begin
  ATile.OnMouseDown := TileMouseDown;
  ATile.OnMouseMove := TileMouseMove;
  ATile.OnMouseUp := TileMouseUp;
  ATile.OnMouseEnter := TileMouseEnter;
  ATile.OnMouseLeave := TileMouseLeave;
  ATile.OnMouseWheel := HandleWheel;
  ATile.OnDragOver := IslandDragOver;
  ATile.OnDragDrop := IslandDragDrop;
  ATile.OnDragLeave := IslandDragLeave;
end;

procedure TLaunchDock.UpdateEmptyHint;
begin
  FEmptyHint.Visible := FTiles.Count = 0;
end;

procedure TLaunchDock.LoadItems(const APaths: TArray<string>; const AXs: TArray<Single>);
var
  EmptyI: TArray<Integer>;
  EmptyS: TArray<string>;
  EmptyB: TArray<Boolean>;
begin
  SetLength(EmptyI, 0);
  SetLength(EmptyS, 0);
  SetLength(EmptyB, 0);
  LoadItems(APaths, AXs, EmptyI, EmptyS, EmptyS, EmptyB);
end;

procedure TLaunchDock.LoadItems(const APaths: TArray<string>; const AXs: TArray<Single>;
  const AKinds: TArray<Integer>; const ACaptions, AIcons: TArray<string>;
  const ALocked: TArray<Boolean>);
var
  I: Integer;
  Tile: TDockTile;
  Loaded: Boolean;
  Fn: string;
begin
  FUpdating := True;
  FIdleIcons := False;
  try
    FTiles.Clear;
    for I := 0 to High(APaths) do
    begin
      if SameText(APaths[I], DOCK_SEP_TOKEN) then
        AddSeparatorAt(-1)
      else
        AddOne(APaths[I], -1, False, -1, True);
      if FTiles.Count = 0 then
        Continue;
      Tile := TileOf(FTiles[FTiles.Count - 1]);
      if Tile = nil then
        Continue;
      if (I <= High(AXs)) then
      begin
        Tile.PosX := AXs[I];
        Tile.TargetX := AXs[I];
        Tile.Position.X := AXs[I];
      end;
      if (I <= High(AKinds)) and (AKinds[I] >= Ord(dkFile)) and
         (AKinds[I] <= Ord(dkSeparator)) then
        Tile.Kind := TDockKind(AKinds[I]);
      if (Tile.Kind <> dkSeparator) and not IsDockRemotePath(Tile.ItemPath) and
         TDirectory.Exists(Tile.ItemPath) then
        Tile.Kind := dkFolder;
      if (I <= High(ACaptions)) and (ACaptions[I] <> '') then
        Tile.Caption := ACaptions[I];
      if Tile.IsSep then
        Tile.Caption := L('dock.sep');
      if (I <= High(AIcons)) then
        Tile.IconFile := AIcons[I];
      if (I <= High(ALocked)) then
        Tile.IconLocked := ALocked[I];
      Tile.IsBroken := False;
      Loaded := TryLoadCachedIcon(Tile);
      if not Loaded then
        ApplyGlyph(Tile);
      if not Tile.IconLocked then
      begin
        Fn := DockCachePath(DockCacheName(Tile.ItemPath));
        if PlainDockFolder(Tile) and not IsDockRemotePath(Tile.ItemPath) and
           not FolderWantsMark(Tile.ItemPath) and
           ((not Loaded) or MarkFileReady(Fn)) then
          EnqueueIcon(Tile, True)
        else if PlainDockFolder(Tile) and not IsDockRemotePath(Tile.ItemPath) and
                FolderWantsMark(Tile.ItemPath) and not MarkFileReady(Fn) then
          EnqueueIcon(Tile, True)
        else if (WindowsVersion < 11) and Loaded and
                PlainDockFolder(Tile) and (not IsDockRemotePath(Tile.ItemPath)) and
                FolderWantsMark(Tile.ItemPath) and MarkFileReady(Fn) and
                Win10MarkPictureStale(Tile.Icon.Bitmap) then
          { Папка не у края или буквы всё ещё с середины. Цвет и хвост те же. }
          EnqueueIcon(Tile, True)
        else if not Loaded then
          EnqueueIcon(Tile, False);
      end
      else
        MigrateFolderMark(Tile);
    end;
    RelayoutTargets;
    if FAlignMode <> daFree then
      for I := 0 to FTiles.Count - 1 do
      begin
        Tile := TileOf(FTiles[I]);
        if Tile <> nil then
        begin
          Tile.PosX := Tile.TargetX;
          Tile.Position.X := Tile.PosX;
        end;
      end;
    UpdateEmptyHint;
    if Assigned(FIdleTimer) then
    begin
      FIdleTimer.Enabled := False;
      FIdleTimer.Enabled := True;
    end;
    PumpIconQueue;
  finally
    FUpdating := False;
  end;
end;

procedure TLaunchDock.CollectState(out APaths: TArray<string>; out AXs: TArray<Single>);
var
  K: TArray<Integer>;
  C, Ic: TArray<string>;
  L: TArray<Boolean>;
begin
  CollectState(APaths, AXs, K, C, Ic, L);
end;

procedure TLaunchDock.CollectState(out APaths: TArray<string>; out AXs: TArray<Single>;
  out AKinds: TArray<Integer>; out ACaptions, AIcons: TArray<string>;
  out ALocked: TArray<Boolean>);
var
  I, N: Integer;
  Tile: TDockTile;
begin
  SetLength(APaths, FTiles.Count);
  SetLength(AXs, FTiles.Count);
  SetLength(AKinds, FTiles.Count);
  SetLength(ACaptions, FTiles.Count);
  SetLength(AIcons, FTiles.Count);
  SetLength(ALocked, FTiles.Count);
  N := 0;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and not Tile.Removing then
    begin
      if Tile.IsSep then
        APaths[N] := DOCK_SEP_TOKEN
      else if Tile.ItemPath <> '' then
        APaths[N] := Tile.ItemPath
      else
        Continue;
      AXs[N] := Tile.PosX;
      AKinds[N] := Ord(Tile.Kind);
      ACaptions[N] := Tile.Caption;
      AIcons[N] := Tile.IconFile;
      ALocked[N] := Tile.IconLocked;
      Inc(N);
    end;
  end;
  SetLength(APaths, N);
  SetLength(AXs, N);
  SetLength(AKinds, N);
  SetLength(ACaptions, N);
  SetLength(AIcons, N);
  SetLength(ALocked, N);
end;

function TLaunchDock.CollectPaths: TArray<string>;
var
  Xs: TArray<Single>;
begin
  CollectState(Result, Xs);
end;

procedure TLaunchDock.ApplyDockOptions(AAlign: TDockAlign; AShowSeps: Boolean);
begin
  FShowSeps := AShowSeps;
  FAlignMode := AAlign;
  RelayoutTargets;
end;

procedure TLaunchDock.SetAlignMode(AValue: TDockAlign);
begin
  if FAlignMode = AValue then
    Exit;
  FAlignMode := AValue;
  RelayoutTargets;
  if not FUpdating then
    ScheduleNotifyChanged;
end;

function TLaunchDock.IndexOfPath(const APath: string): Integer;
var
  I: Integer;
  Tile: TDockTile;
begin
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and not Tile.Removing and not Tile.IsSep and
       SameItemPath(Tile.ItemPath, APath) then
      Exit(I);
  end;
  Result := -1;
end;

procedure TLaunchDock.AddSeparatorAt(AIndex: Integer);
var
  Tile: TDockTile;
  I: Integer;
  MaxX: Single;
begin
  Tile := TDockTile.CreateTile(FStrip);
  Tile.Parent := FStrip;
  Tile.SetupSeparator;
  Tile.ApplyVisual(FColors, False);
  BindTileEvents(Tile);
  if (AIndex >= 0) and (AIndex < FTiles.Count) then
    FTiles.Insert(AIndex, Tile)
  else
    FTiles.Add(Tile);
  Tile.OpValue := 1;
  Tile.TargetOp := 1;
  Tile.Opacity := 1;
  Tile.ScaleValue := 1;
  Tile.TargetScale := 1;
  if FAlignMode = daFree then
  begin
    MaxX := 0;
    for I := 0 to FTiles.Count - 1 do
      if (FTiles[I] <> Tile) and (TileOf(FTiles[I]) <> nil) and
         TileOf(FTiles[I]).Visible then
        MaxX := Max(MaxX, TileOf(FTiles[I]).PosX + TileOf(FTiles[I]).CellW);
    Tile.PosX := MaxX;
    Tile.TargetX := MaxX;
    Tile.Position.X := MaxX;
  end;
  RelayoutTargets;
  UpdateEmptyHint;
  if not FUpdating then
    ScheduleNotifyChanged;
end;

function TLaunchDock.AddOne(const APath: string; AInsertAt: Integer; AAnimate: Boolean;
  AFreeX: Single; ADeferIcon: Boolean): Boolean;
var
  Tile: TDockTile;
  Path: string;
  I: Integer;
  MaxX: Single;
begin
  Result := False;
  Path := ExcludeTrailingPathDelimiter(Trim(APath));
  if Path = '' then
    Exit;
  if SameText(Path, DOCK_SEP_TOKEN) then
  begin
    AddSeparatorAt(AInsertAt);
    Exit(True);
  end;
  if IndexOfPath(Path) >= 0 then
    Exit;
  if IsRecycleBinPath(Path) and HasRecycleBin then
    Exit;

  Tile := TDockTile.CreateTile(FStrip);
  Tile.Parent := FStrip;
  Tile.ItemPath := Path;
  Tile.Caption := MakeDockCaption(Path);
  Tile.Kind := KindFromName(Path);
  if IsRecycleBinPath(Path) then
    Tile.Kind := dkFolder;
  Tile.IsBroken := False;
  Tile.IconLocked := False;
  Tile.IconFile := '';
  ApplyGlyph(Tile);
  Tile.ApplyVisual(FColors, False);
  BindTileEvents(Tile);

  { СНАЧАЛА в FTiles — иначе EnqueueIcon/Pump → TileByToken = nil и job теряется. }
  if (AInsertAt >= 0) and (AInsertAt < FTiles.Count) then
    FTiles.Insert(AInsertAt, Tile)
  else
    FTiles.Add(Tile);

  if AAnimate then
  begin
    Tile.ScaleValue := 0.88;
    Tile.TargetScale := SCALE_IDLE;
    Tile.OpValue := 0.55;
    Tile.TargetOp := 1;
    Tile.Opacity := 0.55;
  end
  else
  begin
    Tile.ScaleValue := SCALE_IDLE;
    Tile.TargetScale := SCALE_IDLE;
    Tile.OpValue := 1;
    Tile.TargetOp := 1;
    Tile.Opacity := 1;
  end;

  { Кэш с диска или extract — только после попадания в FTiles. }
  if not TryLoadCachedIcon(Tile) then
  begin
    if not ADeferIcon then
      EnqueueIcon(Tile, True);
  end;

  if FAlignMode = daFree then
  begin
    if AFreeX >= 0 then
      MaxX := AFreeX
    else
    begin
      MaxX := 0;
      for I := 0 to FTiles.Count - 1 do
        if (FTiles[I] <> Tile) and (TileOf(FTiles[I]) <> nil) and
           TileOf(FTiles[I]).Visible then
          MaxX := Max(MaxX, TileOf(FTiles[I]).PosX + TileOf(FTiles[I]).CellW);
    end;
    Tile.PosX := MaxX;
    Tile.TargetX := MaxX;
    Tile.Position.X := MaxX;
  end;

  RelayoutTargets;
  if FAlignMode <> daFree then
  begin
    Tile.PosX := Tile.TargetX;
    Tile.Position.X := Tile.PosX;
  end;
  UpdateEmptyHint;
  Result := True;
end;

procedure TLaunchDock.RelayoutTargets;
var
  I: Integer;
  X, ContentW, Origin, CW: Single;
  Tile, Drag: TDockTile;
  InsertAt: Integer;
  ViewW: Single;
begin
  if FAlignMode = daFree then
  begin
    X := DOCK_ICON;
    for I := 0 to FTiles.Count - 1 do
    begin
      Tile := TileOf(FTiles[I]);
      if (Tile = nil) or Tile.Removing then
        Continue;
      Tile.Visible := (not Tile.IsSep) or FShowSeps;
      if Tile.IsSep and not FShowSeps then
        Continue;
      Tile.TargetX := Tile.PosX;
      if Tile.IsSep then
        Tile.TargetCellW := SEP_CELL
      else
        Tile.TargetCellW := CELL_W;
      X := Max(X, Tile.PosX + Tile.TargetCellW);
    end;
    FStrip.Width := Max(FScroll.Width, X + 8);
    Exit;
  end;

  Drag := TileOf(FReorderTile);
  if FReorderActive and (Drag <> nil) then
    InsertAt := IndexFromStripX(Drag.Position.X + DOCK_ICON * 0.5)
  else
    InsertAt := -1;

  ContentW := 0;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.Removing then
      Continue;
    if FReorderActive and (Tile = Drag) then
      Continue;
    if Tile.IsSep and not FShowSeps then
      Continue;
    if Tile.IsSep then
      ContentW := ContentW + SEP_CELL
    else
      ContentW := ContentW + CELL_W;
  end;
  if FReorderActive and (Drag <> nil) then
    ContentW := ContentW + CELL_W;

  ViewW := FScroll.Width;
  if ViewW <= 0 then
    ViewW := Width;
  Origin := 0;
  if (FAlignMode = daCenter) and (ContentW < ViewW) then
    Origin := (ViewW - ContentW) / 2;

  X := Origin;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if Tile = nil then
      Continue;
    Tile.Visible := (not Tile.IsSep) or FShowSeps;
    if Tile.Removing then
    begin
      Tile.TargetCellW := 0;
      Continue;
    end;
    if Tile.IsSep and not FShowSeps then
    begin
      Tile.TargetCellW := 0;
      Continue;
    end;
    if FReorderActive and (Tile = Drag) then
      Continue;
    if Tile.IsSep then
      CW := SEP_CELL
    else
      CW := CELL_W;
    if (InsertAt >= 0) and (I = InsertAt) then
      X := X + CELL_W;
    Tile.TargetX := X;
    Tile.TargetCellW := CW;
    X := X + CW;
  end;
  FStrip.Width := Max(ViewW, Max(X - Origin + Origin, DOCK_ICON));
  if FReorderActive and (Drag <> nil) and not Drag.Removing then
    FStrip.Width := Max(FStrip.Width, X + CELL_W);
end;

function TLaunchDock.IndexFromStripX(AX: Single): Integer;
var
  I: Integer;
  Tile: TDockTile;
begin
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.Removing then
      Continue;
    if FReorderActive and (Tile = FReorderTile) then
      Continue;
    if Tile.IsSep and not FShowSeps then
      Continue;
    if AX < Tile.TargetX + Tile.TargetCellW * 0.5 then
      Exit(I);
  end;
  Result := FTiles.Count;
end;

procedure TLaunchDock.ApplyGlyph(ATile: TFmxObject);
var
  Tile: TDockTile;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  Tile.LoadIcon;
end;

function TLaunchDock.TryLoadCachedIcon(ATile: TFmxObject): Boolean;
var
  Tile: TDockTile;
  Fn, Name: string;
  Bmp: FMX.Graphics.TBitmap;
begin
  Result := False;
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  { 1) путь из настроек; 2) детерминированное имя по ItemPath (даже если INI ещё не сохранён). }
  Name := Tile.IconFile;
  if Name = '' then
    Name := DockCacheName(Tile.ItemPath);
  Fn := DockCachePath(Name);
  if not TFile.Exists(Fn) then
    Exit;
  Bmp := FMX.Graphics.TBitmap.Create;
  try
    try
      Bmp.LoadFromFile(Fn);
      if (Bmp.Width > 0) and (Bmp.Height > 0) then
      begin
        Tile.Icon.Bitmap.Assign(Bmp);
        Tile.Fallback.Visible := False;
        if Tile.IconFile = '' then
          Tile.IconFile := Name;
        Result := True;
      end;
    except
      Result := False;
    end;
  finally
    Bmp.Free;
  end;
end;

function TLaunchDock.TileByToken(AToken: Integer): TFmxObject;
var
  I: Integer;
  Tile: TDockTile;
begin
  Result := nil;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and (Tile.Token = AToken) then
      Exit(Tile);
  end;
end;

procedure TLaunchDock.EnqueueIcon(ATile: TFmxObject; AForce: Boolean);
var
  Tile: TDockTile;
  Remote: Boolean;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep or Tile.IconLocked or Tile.Removing then
    Exit;
  { Cooldown после неудачных попыток — сеть не долбим постоянно. }
  if (not AForce) and (Tile.FailCount >= 2) and (Tile.LastFailTick <> 0) and
     (GetTickCount - Tile.LastFailTick < 60000) then
    Exit;
  Remote := IsDockRemotePath(Tile.ItemPath);
  if Remote and not FIdleIcons and not AForce then
    Exit;
  TMonitor.Enter(FIconLock);
  try
    if FIconQueue.IndexOf(Tile.Token) < 0 then
      FIconQueue.Add(Tile.Token);
  finally
    TMonitor.Exit(FIconLock);
  end;
  PumpIconQueue;
end;

procedure TDockIconDone.Apply;
begin
  try
    if Assigned(Dock) then
      Dock.ApplyIconResult(Token, CacheName, Broken, Pixels, W, H, Remote, WantMark);
  finally
    Free;
  end;
end;

procedure TLaunchDock.PumpIconQueue;
var
  Token: Integer;
  Tile: TDockTile;
  Path: string;
  Kind: TDockKind;
  Remote: Boolean;
  Job: TDockIconDone;
begin
  if (csDestroying in ComponentState) then
    Exit;
  while True do
  begin
    Token := 0;
    TMonitor.Enter(FIconLock);
    try
      if FIconQueue.Count = 0 then
        Exit;
      Tile := TileOf(TileByToken(FIconQueue[0]));
      if Tile = nil then
      begin
        FIconQueue.Delete(0);
        Continue;
      end;
      Remote := IsDockRemotePath(Tile.ItemPath);
      if Remote then
      begin
        if FRemoteBusy >= 1 then
          Exit;
        if not FIdleIcons then
          Exit;
        Inc(FRemoteBusy);
      end
      else
      begin
        if FLocalBusy >= 3 then
          Exit;
        Inc(FLocalBusy);
      end;
      Token := FIconQueue[0];
      Path := Tile.ItemPath;
      Kind := Tile.Kind;
      FIconQueue.Delete(0);
    finally
      TMonitor.Exit(FIconLock);
    end;
    Job := TDockIconDone.Create;
    Job.Dock := Self;
    Job.Token := Token;
    Job.Path := Path;
    Job.Kind := Kind;
    Job.Remote := Remote;
    TThread.CreateAnonymousThread(
      procedure
      var
        Pix: TBytes;
        W, H: Integer;
        Ok, Local: Boolean;
      begin
{$IFDEF MSWINDOWS}
        CoInitialize(nil);
{$ENDIF}
        try
          Local := not Job.Remote;
          { Локально — быстрый Exists. Сеть не трогаем: extract держит редиректор. }
          if IsRecycleBinPath(Job.Path) then
            Ok := True
          else if Local then
            Ok := TFile.Exists(Job.Path) or TDirectory.Exists(Job.Path)
          else
            Ok := True;
          Job.Broken := False;
          Job.CacheName := '';
          Job.WantMark := False;
          if not Local and not IsRecycleBinPath(Job.Path) then
          begin
            if ((Job.Kind = dkFolder) and
                GetStockIconRaw(SIID_SERVERSHARE, Pix, W, H, 256) and (W >= 16)) or
               ((Job.Kind <> dkFolder) and
                GetTypeIconRaw(ExtractFileExt(Job.Path), False, Pix, W, H, 256) and
                (W >= 16)) then
            begin
              Job.Pixels := Pix;
              Job.W := W;
              Job.H := H;
              Job.CacheName := DockCacheName(Job.Path);
            end
            else
              Job.Broken := True;
          end
          else if Local and not Ok then
            Job.Broken := True
          else if ExtractDockJumboRaw(Job.Path, Job.Kind = dkFolder, Pix, W, H) and
                  (W >= 16) and (H >= 16) then
          begin
            Job.Pixels := Pix;
            Job.W := W;
            Job.H := H;
            Job.CacheName := DockCacheName(Job.Path);
            if (Job.Kind = dkFolder) and not IsRecycleBinPath(Job.Path) then
            begin
              if Job.Remote and not FolderHasOwnIcon(Job.Path) and
                 GetStockIconRaw(SIID_SERVERSHARE, Pix, W, H, 256) and (W >= 16) then
              begin
                Job.Pixels := Pix;
                Job.W := W;
                Job.H := H;
                Job.WantMark := False;
              end
              else if FolderWantsMark(Job.Path) and GenericFolderPixels(Pix, W, H) then
              begin
                Job.Pixels := Pix;
                Job.W := W;
                Job.H := H;
                Job.WantMark := True;
              end;
            end;
          end
          else
          begin
            { Extract не дал картинку }
            if (Job.Kind = dkFolder) and (not Local) and
               not IsRecycleBinPath(Job.Path) and
               GetStockIconRaw(SIID_SERVERSHARE, Pix, W, H, 256) and (W >= 16) then
            begin
              Job.Pixels := Pix;
              Job.W := W;
              Job.H := H;
              Job.CacheName := DockCacheName(Job.Path);
              Job.WantMark := False;
              Job.Broken := False;
            end
            else if IsRecycleBinPath(Job.Path) then
              Job.Broken := False
            else if Local then
              Job.Broken := not Ok
            else
              Job.Broken := True;
          end;
        finally
{$IFDEF MSWINDOWS}
          CoUninitialize;
{$ENDIF}
        end;
        TThread.Queue(nil, Job.Apply);
      end).Start;
  end;
end;

procedure TLaunchDock.ApplyIconResult(AToken: Integer; const ACache: string;
  ABroken: Boolean; const APixels: TBytes; AW, AH: Integer; ARemote: Boolean;
  AWantMark: Boolean);
var
  Tile: TDockTile;
  Bmp, Fit: FMX.Graphics.TBitmap;
  Cache: string;
  Mark: TFolderMark;
begin
  TMonitor.Enter(FIconLock);
  try
    if ARemote then
    begin
      if FRemoteBusy > 0 then
        Dec(FRemoteBusy);
    end
    else if FLocalBusy > 0 then
      Dec(FLocalBusy);
  finally
    TMonitor.Exit(FIconLock);
  end;
  Tile := TileOf(TileByToken(AToken));
  if Tile = nil then
  begin
    PumpIconQueue;
    Exit;
  end;
  if Tile.IconLocked or Tile.Removing then
  begin
    PumpIconQueue;
    Exit;
  end;

  Tile.IsBroken := ABroken;
  if ABroken then
  begin
    Inc(Tile.FailCount);
    Tile.LastFailTick := GetTickCount;
  end
  else if Length(APixels) > 0 then
  begin
    Tile.FailCount := 0;
    Tile.LastFailTick := 0;
  end;

  if (Length(APixels) > 0) and (AW > 0) and (AH > 0) then
  begin
    Bmp := nil;
    RawToFmxBitmap(APixels, AW, AH, Bmp);
    if Assigned(Bmp) then
    try
      Fit := nil;
      if AWantMark and (Tile.Kind = dkFolder) and not IsRecycleBinPath(Tile.ItemPath) then
      begin
        Mark := AutoFolderMark(MakeDockCaption(Tile.ItemPath));
        RenderFolderMark(Bmp, Mark, Fit);
      end
      else
        FitIconIntoSquare(Bmp, Fit, 128);
      try
        if Fit <> nil then
        begin
        Tile.Icon.Bitmap.Assign(Fit);
        Tile.Icon.Visible := True;
        Tile.Fallback.Visible := False;
        { PNG пишем на UI-потоке — FMX Canvas на worker нельзя. }
        Cache := ACache;
        if (Cache = '') or AWantMark then
          Cache := DockCacheName(Tile.ItemPath);
        try
          ForceDirectories(DockIconsDir);
          Fit.SaveToFile(DockCachePath(Cache));
          if AWantMark and (Tile.Kind = dkFolder) then
            WriteMarkTrailer(DockCachePath(Cache), Mark);
          Tile.IconFile := Cache;
        except
          { диск полный/нет прав — иконка на экране всё равно есть }
        end;
        end;
      finally
        Fit.Free;
      end;
    finally
      Bmp.Free;
    end;
  end
  else if ACache <> '' then
  begin
    { Fallback: только имя кэша без пикселей — попробуем с диска. }
    Tile.IconFile := ACache;
    TryLoadCachedIcon(Tile);
  end;

  Tile.ApplyVisual(FColors, FHoverTile = Tile);
  { Не ScheduleNotifyChanged: IconFile допишется при следующем structural save. }
  PumpIconQueue;
end;

procedure TLaunchDock.IdleIconsTick(Sender: TObject);
var
  I: Integer;
  Tile: TDockTile;
begin
  if Assigned(FIdleTimer) then
    FIdleTimer.Enabled := False;
  FIdleIcons := True;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and not Tile.IsSep and not Tile.IconLocked then
      if IsDockRemotePath(Tile.ItemPath) then
        EnqueueIcon(Tile, True);
  end;
end;

procedure TLaunchDock.PulseTick(Sender: TObject);
var
  I: Integer;
  Tile: TDockTile;
begin
  if not FIdleIcons then
    Exit;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.IsSep or not Tile.IsBroken or Tile.IconLocked then
      Continue;
    { Remote broken — только через cooldown внутри EnqueueIcon (не Force). }
    EnqueueIcon(Tile, False);
  end;
end;

procedure TLaunchDock.NotifyDevicesChanged;
var
  I: Integer;
  Tile: TDockTile;
begin
  FIdleIcons := True;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.IsSep then
      Continue;
    if Tile.IsBroken then
      Tile.IsBroken := False;
    Tile.ApplyVisual(FColors, FHoverTile = Tile);
    if not Tile.IconLocked then
      EnqueueIcon(Tile, True);
  end;
end;

procedure TLaunchDock.Tick(Sender: TObject);
var
  I: Integer;
  Tile: TDockTile;
  ScreenPt: TPointF;
  Pt: TPoint;
  Dead: TList<TFmxObject>;
  VX, MaxX: Single;
begin
  if FileDragIsActive then
  begin
    GetCursorPos(Pt);
    ScreenPt := TPointF.Create(Pt.X, Pt.Y);
    SetDropHot(PointInIsland(ScreenPt));
    if PointInIsland(ScreenPt) then
      SetDropHotTile(TileAtStripX(FStrip.ScreenToLocal(ScreenPt).X));
  end;
  RelayoutTargets;
  VX := FScroll.ViewportPosition.X;
  MaxX := Max(0.0, FStrip.Width - FScroll.Width);
  FWheelVel := FWheelVel * WHEEL_FRICTION;
  if Abs(FWheelVel) < 0.12 then
    FWheelVel := 0;
  FScrollTarget := FScrollTarget + FWheelVel;
  if FScrollTarget > MaxX then
  begin
    FScrollTarget := MaxX;
    FWheelVel := 0;
  end
  else if FScrollTarget < 0 then
  begin
    FScrollTarget := 0;
    FWheelVel := 0;
  end;
  DockApproach(VX, FScrollTarget, SCROLL_APPROACH);
  FScroll.ViewportPosition := TPointF.Create(VX, 0);
  Dead := nil;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if Tile = nil then
      Continue;
    DockApproach(Tile.ScaleValue, Tile.TargetScale, APPROACH);
    DockApproach(Tile.OpValue, Tile.TargetOp, APPROACH);
    DockApproach(Tile.CellW, Tile.TargetCellW, APPROACH);
    if not (FReorderActive and (Tile = FReorderTile)) then
      DockApproach(Tile.PosX, Tile.TargetX, APPROACH);
    Tile.Position.X := Tile.PosX;
    Tile.Position.Y := 0;
    if Tile.IsSep then
      Tile.Width := SEP_CELL
    else
      Tile.Width := DOCK_ICON;
    Tile.Height := DOCK_ICON;
    Tile.Opacity := Tile.OpValue;
    if not Tile.IsSep then
    begin
      Tile.IconHost.Scale.X := 1;
      Tile.IconHost.Scale.Y := 1;
      Tile.IconHost.Width := DOCK_ICON * Tile.ScaleValue;
      Tile.IconHost.Height := DOCK_ICON * Tile.ScaleValue;
      Tile.IconHost.Position.X := (Tile.Width - Tile.IconHost.Width) * 0.5;
      Tile.IconHost.Position.Y := (Tile.Height - Tile.IconHost.Height) * 0.5;
    end;
    if Tile.Removing and (Tile.OpValue <= 0.02) and (Tile.CellW <= 2) then
    begin
      if Dead = nil then
        Dead := TList<TFmxObject>.Create;
      Dead.Add(Tile);
    end;
  end;
  if Assigned(Dead) then
  try
    for I := 0 to Dead.Count - 1 do
    begin
      if Dead[I] is TDockTile then
        ForgetIconFile(TDockTile(Dead[I]).IconFile);
      FTiles.Remove(Dead[I]);
    end;
    UpdateEmptyHint;
    ScheduleNotifyChanged;
  finally
    Dead.Free;
  end;
end;

procedure TLaunchDock.SetDropHot(AHot: Boolean);
begin
  if FDropHot = AHot then
  begin
    if not AHot then
      SetDropHotTile(nil);
    Exit;
  end;
  FDropHot := AHot;
  if not AHot then
    SetDropHotTile(nil);
  ApplyIslandChrome;
end;

procedure TLaunchDock.SetDropHotTile(ATile: TFmxObject);
var
  Old, NewT: TDockTile;
begin
  if FDropHotTile = ATile then
    Exit;
  Old := TileOf(FDropHotTile);
  FDropHotTile := ATile;
  NewT := TileOf(ATile);
  if (NewT <> nil) and (NewT.IsSep or NewT.Removing) then
  begin
    FDropHotTile := nil;
    NewT := nil;
  end;
  if Old <> nil then
    Old.ApplyVisual(FColors, FHoverTile = Old);
  if NewT <> nil then
    NewT.ApplyVisual(FColors, True);
end;

procedure TLaunchDock.HandleWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; var Handled: Boolean);
begin
  { Цель смещаем сразу, скорость даёт короткий выбег — анимация доезда мягче. }
  FScrollTarget := FScrollTarget - WheelDelta * WHEEL_SCALE;
  FWheelVel := FWheelVel - WheelDelta * WHEEL_SCALE * 0.08;
  Handled := True;
end;

function TLaunchDock.PointInIsland(const AScreen: TPointF): Boolean;
var
  Local: TPointF;
  R: Single;
begin
  Result := False;
  if FIsland = nil then
    Exit;
  Local := FIsland.ScreenToLocal(AScreen);
  if (Local.X < 0) or (Local.Y < 0) or
     (Local.X >= FIsland.Width) or (Local.Y >= FIsland.Height) then
    Exit;
  { Скруглённый контур острова, а не прямоугольник всей панели. }
  R := FIsland.XRadius;
  if R > 0 then
  begin
    if (Local.X < R) and (Local.Y < R) and
       (Hypot(R - Local.X, R - Local.Y) > R) then
      Exit;
    if (Local.X > FIsland.Width - R) and (Local.Y < R) and
       (Hypot(Local.X - (FIsland.Width - R), R - Local.Y) > R) then
      Exit;
    if (Local.X < R) and (Local.Y > FIsland.Height - R) and
       (Hypot(R - Local.X, Local.Y - (FIsland.Height - R)) > R) then
      Exit;
    if (Local.X > FIsland.Width - R) and (Local.Y > FIsland.Height - R) and
       (Hypot(Local.X - (FIsland.Width - R), Local.Y - (FIsland.Height - R)) > R) then
      Exit;
  end;
  Result := True;
end;

function TLaunchDock.PointToStripX(Sender: TObject; const ALocal: TPointF): Single;
var
  AbsPt: TPointF;
begin
  if Sender is TControl then
    AbsPt := TControl(Sender).LocalToAbsolute(ALocal)
  else
    AbsPt := FIsland.LocalToAbsolute(ALocal);
  Result := FStrip.AbsoluteToLocal(AbsPt).X;
end;

function TLaunchDock.TileAtStripX(AX: Single): TFmxObject;
var
  I: Integer;
  Tile: TDockTile;
begin
  Result := nil;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.Removing or not Tile.Visible then
      Continue;
    if (AX >= Tile.PosX) and (AX <= Tile.PosX + Tile.Width) then
      Exit(Tile);
  end;
end;

function TLaunchDock.CollectDataFiles(const Data: TDragObject): TArray<string>;
var
  I: Integer;
begin
  if FileDragIsActive then
  begin
    Result := PeekFileDragPaths;
    if Length(Result) > 0 then
      Exit;
  end;
  SetLength(Result, Length(Data.Files));
  for I := 0 to High(Data.Files) do
    Result[I] := Data.Files[I];
end;

procedure TLaunchDock.IslandDragOver(Sender: TObject; const Data: TDragObject;
  const Point: TPointF; var Operation: TDragOperation);
var
  Files: TArray<string>;
  I: Integer;
  SX: Single;
  Hit: TFmxObject;
  Tile: TDockTile;
begin
  Files := CollectDataFiles(Data);
  if Length(Files) = 0 then
  begin
    SetLength(Files, Length(Data.Files));
    for I := 0 to High(Data.Files) do
      Files[I] := Data.Files[I];
  end;
  if Length(Files) = 0 then
  begin
    Operation := TDragOperation.None;
    SetDropHot(False);
    Exit;
  end;
  Operation := TDragOperation.Copy;
  SetDropHot(True);
  SX := PointToStripX(Sender, Point);
  Hit := TileAtStripX(SX);
  Tile := TileOf(Hit);
  if (Tile <> nil) and not Tile.IsSep and ((Tile.Kind = dkFolder) or (Tile.Kind = dkApp)) then
    SetDropHotTile(Hit)
  else
    SetDropHotTile(nil);
end;

procedure TLaunchDock.IslandDragDrop(Sender: TObject; const Data: TDragObject;
  const Point: TPointF);
var
  Files: TArray<string>;
  I: Integer;
  SX: Single;
  Added: Boolean;
  S: string;
  Hit: TFmxObject;
  Tile: TDockTile;
begin
  SetDropHot(False);
  Files := CollectDataFiles(Data);
  if Length(Files) = 0 then
  begin
    SetLength(Files, Length(Data.Files));
    for I := 0 to High(Data.Files) do
      Files[I] := Data.Files[I];
  end;
  SX := PointToStripX(Sender, Point);
  Hit := TileAtStripX(SX);
  Tile := TileOf(Hit);
{$IFDEF MSWINDOWS}
  if (Tile <> nil) and not Tile.IsSep and (Length(Files) = 1) and
     IsPicturePath(Files[0]) and ((GetKeyState(VK_CONTROL) and $8000) <> 0) then
  begin
    SetCustomPicture(Tile, Files[0]);
    Exit;
  end;
{$ENDIF}
  if (Tile <> nil) and not Tile.IsSep and ((Tile.Kind = dkFolder) or (Tile.Kind = dkApp)) then
  begin
    DropOnTile(Hit, Files);
    Exit;
  end;
  Added := False;
  for S in Files do
    if AddOne(S, IndexFromStripX(SX), True, SX) then
      Added := True;
  if Added then
    ScheduleNotifyChanged;
end;

procedure TLaunchDock.IslandDragLeave(Sender: TObject);
var
  Pt: TPoint;
begin
  if FileDragIsActive then
    Exit;
  GetCursorPos(Pt);
  if not PointInIsland(TPointF.Create(Pt.X, Pt.Y)) then
    SetDropHot(False);
end;

function TLaunchDock.TryAcceptExternalDrop(const AScreen: TPointF;
  const APaths: TArray<string>): Boolean;
var
  StripPt: TPointF;
  S: string;
  Added: Boolean;
  Hit: TFmxObject;
begin
  Result := PointInIsland(AScreen);
  SetDropHot(False);
  if not Result then
    Exit;
  StripPt := FStrip.ScreenToLocal(AScreen);
  Hit := TileAtStripX(StripPt.X);
  if (Hit <> nil) and (TileOf(Hit) <> nil) and not TileOf(Hit).IsSep and
     ((TileOf(Hit).Kind = dkFolder) or (TileOf(Hit).Kind = dkApp)) then
  begin
    DropOnTile(Hit, APaths);
    Exit;
  end;
  if (Length(APaths) > 0) and IsRecycleItemPath(APaths[0]) then
  begin
    if Assigned(FOnCopyToFolder) then
      FOnCopyToFolder(Self, '', APaths);
    Exit;
  end;
  Added := False;
  for S in APaths do
    if AddOne(S, IndexFromStripX(StripPt.X), True, StripPt.X) then
      Added := True;
  Result := Added or (Length(APaths) > 0);
  if Added then
    ScheduleNotifyChanged;
end;

procedure TLaunchDock.TileMouseEnter(Sender: TObject);
var
  Tile: TDockTile;
begin
  Tile := TileOf(Sender as TFmxObject);
  if (Tile = nil) or Tile.Removing then
    Exit;
  FHoverTile := Tile;
  if not FReorderActive then
    Tile.TargetScale := SCALE_HOVER;
  Tile.ApplyVisual(FColors, True);
  FTipTile := Tile;
  FTipTimer.Enabled := False;
  FTipTimer.Enabled := True;
end;

procedure TLaunchDock.TileMouseLeave(Sender: TObject);
var
  Tile: TDockTile;
begin
  Tile := TileOf(Sender as TFmxObject);
  if Tile = nil then
    Exit;
  if FHoverTile = Tile then
    FHoverTile := nil;
  if not FReorderActive and (FReorderTile <> Tile) then
    Tile.TargetScale := SCALE_IDLE;
  Tile.ApplyVisual(FColors, False);
  if FTipTile = Tile then
  begin
    FTipTimer.Enabled := False;
    HideTip;
  end;
end;

procedure TLaunchDock.TileMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Tile: TDockTile;
begin
  Tile := TileOf(Sender as TFmxObject);
  if (Tile = nil) or Tile.Removing then
    Exit;
  HideTip;
  FTipTimer.Enabled := False;
  if Button = TMouseButton.mbLeft then
  begin
    Tile.TargetScale := SCALE_PRESS;
    FReorderTile := Tile;
    FReorderStart := TPointF.Create(X, Y);
    FReorderArmed := True;
    FReorderActive := False;
    FClickArmed := True;
    FClickTile := Tile;
    FClickDragged := False;
    Tile.Capture;
  end
  else if Button = TMouseButton.mbRight then
  begin
    FClickArmed := False;
    FClickTile := nil;
    ShowTileMenu(Tile);
  end;
end;

procedure TLaunchDock.TileMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
var
  Tile: TDockTile;
  StripPt: TPointF;
begin
  Tile := TileOf(Sender as TFmxObject);
  if (Tile = nil) or (FReorderTile <> Tile) or not FReorderArmed then
    Exit;
  if not (ssLeft in Shift) then
    Exit;
  if not FReorderActive then
  begin
    if (Abs(X - FReorderStart.X) > 8) or (Abs(Y - FReorderStart.Y) > 8) then
    begin
      FReorderActive := True;
      FClickDragged := True;
      Tile.TargetScale := SCALE_HOVER;
      Tile.BringToFront;
    end;
  end;
  if FReorderActive then
  begin
    StripPt := FStrip.AbsoluteToLocal(Tile.LocalToAbsolute(TPointF.Create(X, Y)));
    Tile.PosX := StripPt.X - DOCK_ICON * 0.5;
    if Tile.PosX < 0 then
      Tile.PosX := 0;
    Tile.Position.X := Tile.PosX;
  end;
end;

procedure TLaunchDock.TileMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Tile: TDockTile;
  WasReorder, Ours: Boolean;
begin
  Tile := TileOf(Sender as TFmxObject);
  if Tile = nil then
    Exit;
  Tile.ReleaseCapture;
  WasReorder := FReorderActive;
  Ours := FClickArmed and (FClickTile = Tile) and not FClickDragged and
    (Button = TMouseButton.mbLeft);
  FClickArmed := False;
  FClickTile := nil;
  FClickDragged := False;
  if FReorderActive then
    FinishReorder
  else
  begin
    FReorderArmed := False;
    FReorderTile := nil;
    if Ours then
    begin
      Tile.TargetScale := SCALE_HOVER;
      OpenItem(Tile);
    end;
  end;
  if (FHoverTile = Tile) and not WasReorder then
    Tile.TargetScale := SCALE_HOVER
  else if not WasReorder then
    Tile.TargetScale := SCALE_IDLE;
end;

procedure TLaunchDock.FinishReorder;
var
  Drag: TDockTile;
  InsertAt, OldIdx: Integer;
begin
  Drag := TileOf(FReorderTile);
  FReorderActive := False;
  FReorderArmed := False;
  FReorderTile := nil;
  if Drag = nil then
    Exit;
  if FAlignMode = daFree then
  begin
    Drag.TargetX := Drag.PosX;
    ScheduleNotifyChanged;
  end
  else
  begin
    OldIdx := FTiles.IndexOf(Drag);
    InsertAt := IndexFromStripX(Drag.PosX + DOCK_ICON * 0.5);
    if InsertAt > OldIdx then
      Dec(InsertAt);
    if InsertAt < 0 then
      InsertAt := 0;
    if InsertAt >= FTiles.Count then
      InsertAt := FTiles.Count - 1;
    if (OldIdx >= 0) and (InsertAt >= 0) and (OldIdx <> InsertAt) then
    begin
      FTiles.Move(OldIdx, InsertAt);
      ScheduleNotifyChanged;
    end;
  end;
  if FHoverTile = Drag then
    Drag.TargetScale := SCALE_HOVER
  else
    Drag.TargetScale := SCALE_IDLE;
  RelayoutTargets;
end;

procedure TLaunchDock.OpenItem(ATile: TFmxObject);
var
  Tile: TDockTile;
  Tick: Cardinal;
  OpenPath: string;
{$IFDEF MSWINDOWS}
  Rc: HINST;
{$ENDIF}
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  Tick := GetTickCount;
  if (FOpenGuardPath <> '') and SameItemPath(FOpenGuardPath, Tile.ItemPath) and
     (Tick - FOpenGuardTick < 400) then
    Exit;
  FOpenGuardPath := Tile.ItemPath;
  FOpenGuardTick := Tick;
  if Tile.IsBroken then
  begin
    ShowToast(L('dock.badpath'));
    if Assigned(FOnStatus) then
      FOnStatus(Self, L('dock.badpath'));
    Exit;
  end;
  case Tile.Kind of
    dkFolder:
      if Assigned(FOnOpenFolder) then
        FOnOpenFolder(Self, Tile.ItemPath);
  else
    if IsDockRemotePath(Tile.ItemPath) then
    begin
{$IFDEF MSWINDOWS}
      OpenPath := Tile.ItemPath;
      TThread.CreateAnonymousThread(
        procedure
        var
          Alive: Boolean;
        begin
          Alive := ProbeDirectoryOpen(OpenPath, 2500);
          TThread.Queue(nil,
            procedure
            var
              Rc2: HINST;
            begin
              if csDestroying in ComponentState then
                Exit;
              if not Alive then
              begin
                ShowToast(L('dock.badpath'));
                Exit;
              end;
              Rc2 := ShellExecute(0, 'open', PChar(OpenPath), nil, nil, SW_SHOWNORMAL);
              if NativeUInt(Rc2) <= 32 then
                ShowToast(L('dock.badpath'));
            end);
        end).Start;
{$ELSE}
      if Assigned(FOnOpenFolder) then
        FOnOpenFolder(Self, Tile.ItemPath);
{$ENDIF}
    end
    else if TDirectory.Exists(Tile.ItemPath) then
    begin
      Tile.Kind := dkFolder;
      if Assigned(FOnOpenFolder) then
        FOnOpenFolder(Self, Tile.ItemPath);
    end
    else
    begin
{$IFDEF MSWINDOWS}
      Rc := ShellExecute(0, 'open', PChar(Tile.ItemPath), nil, nil, SW_SHOWNORMAL);
      if NativeUInt(Rc) <= 32 then
      begin
        if (Rc = ERROR_FILE_NOT_FOUND) or (Rc = SE_ERR_FNF) or
           (Rc = ERROR_BAD_NETPATH) or (Rc = SE_ERR_PNF) then
        begin
          Tile.IsBroken := True;
          Tile.ApplyVisual(FColors, FHoverTile = Tile);
        end;
        ShowToast(L('dock.badpath'));
      end;
{$ELSE}
      OpenFileWithDefaultApp(Tile.ItemPath);
{$ENDIF}
    end;
  end;
end;

procedure TLaunchDock.GoToItem(ATile: TFmxObject);
var
  Tile: TDockTile;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  if Tile.IsBroken then
  begin
    ShowToast(L('dock.badpath'));
    Exit;
  end;
  if Assigned(FOnGoToObject) then
    FOnGoToObject(Self, Tile.ItemPath);
end;

procedure TLaunchDock.RemoveTile(ATile: TFmxObject; AAnimate: Boolean);
var
  Tile: TDockTile;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.Removing then
    Exit;
  if not AAnimate then
  begin
    ForgetIconFile(Tile.IconFile);
    FTiles.Remove(Tile);
    UpdateEmptyHint;
    RelayoutTargets;
    ScheduleNotifyChanged;
    Exit;
  end;
  Tile.Removing := True;
  Tile.HitTest := False;
  Tile.TargetOp := 0;
  Tile.TargetScale := 0.7;
  Tile.TargetCellW := 0;
  if FHoverTile = Tile then
    FHoverTile := nil;
  HideTip;
end;

function TLaunchDock.PinPath(const APath: string): Boolean;
begin
  Result := AddOne(APath, -1, True);
  if Result then
    ScheduleNotifyChanged;
end;

procedure TLaunchDock.RefreshRecycleIcons;
var
  I: Integer;
  Tile: TDockTile;
  Fn: string;
begin
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile = nil) or Tile.IsSep or Tile.Removing or
       not IsRecycleBinPath(Tile.ItemPath) then
      Continue;
    Fn := '';
    if Tile.IconFile <> '' then
      Fn := DockCachePath(Tile.IconFile)
    else
      Fn := DockCachePath(DockCacheName(Tile.ItemPath));
    if (Fn <> '') and TFile.Exists(Fn) then
      System.SysUtils.DeleteFile(Fn);
    Tile.IconFile := '';
    Tile.IconLocked := False;
    Tile.FailCount := 0;
    if Tile.Icon.Bitmap <> nil then
      Tile.Icon.Bitmap.SetSize(0, 0);
    ApplyGlyph(Tile);
    EnqueueIcon(Tile, True);
  end;
end;

procedure TLaunchDock.DropOnTile(ATile: TFmxObject; const AFiles: TArray<string>);
var
  Tile: TDockTile;
  S, Args: string;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep or (Length(AFiles) = 0) then
    Exit;
  case Tile.Kind of
    dkFolder:
      begin
        if IsRecycleBinPath(Tile.ItemPath) then
        begin
          if Assigned(FOnCopyToFolder) then
            FOnCopyToFolder(Self, Tile.ItemPath, AFiles);
          Exit;
        end;
        if IsRecycleItemPath(AFiles[0]) then
        begin
          if Assigned(FOnCopyToFolder) then
            FOnCopyToFolder(Self, '', AFiles);
          Exit;
        end;
        if Assigned(FOnCopyToFolder) then
          FOnCopyToFolder(Self, Tile.ItemPath, AFiles)
        else
          CopyPathsAsync(AFiles, Tile.ItemPath, nil);
      end;
    dkApp:
      begin
        Args := '';
        for S in AFiles do
          Args := Args + '"' + S + '" ';
        {$IFDEF MSWINDOWS}
        ShellExecute(0, 'open', PChar(Tile.ItemPath), PChar(Trim(Args)), nil, SW_SHOWNORMAL);
        {$ELSE}
        for S in AFiles do
          OpenFileWithDefaultApp(S);
        {$ENDIF}
      end;
  else
    Args := '';
    for S in AFiles do
      if AddOne(S, -1, True) then
        Args := '1';
    if Args <> '' then
      ScheduleNotifyChanged;
  end;
end;

procedure TLaunchDock.IslandMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  if Button <> TMouseButton.mbRight then
    Exit;
  if Sender is TDockTile then
    Exit;
  ShowBackgroundMenu;
end;

procedure TLaunchDock.MenuChangeClick(Sender: TObject);
var
  Tile: TDockTile;
  Dlg: TOpenDialog;
  NewPath: string;
begin
  Tile := TileOf(FMenuTile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  NewPath := '';
  if Tile.Kind = dkFolder then
  begin
    {$IFDEF MSWINDOWS}
    NewPath := PickDockFolder(L('dock.changefolder'), Tile.ItemPath);
    {$ENDIF}
  end
  else
  begin
    Dlg := TOpenDialog.Create(Self);
    try
      Dlg.Title := L('dock.changetitle');
      Dlg.Filter := L('dock.filter.files');
      Dlg.FileName := Tile.ItemPath;
      Dlg.InitialDir := ExtractFilePath(Tile.ItemPath);
      if Dlg.Execute and (Dlg.FileName <> '') then
        NewPath := Dlg.FileName;
    finally
      Dlg.Free;
    end;
  end;
  if NewPath = '' then
    Exit;
  Tile.ItemPath := ExcludeTrailingPathDelimiter(NewPath);
  Tile.Caption := MakeDockCaption(Tile.ItemPath);
  Tile.Kind := KindFromName(Tile.ItemPath);
  Tile.IsBroken := False;
  if not Tile.IconLocked then
  begin
    Tile.IconFile := '';
    ApplyGlyph(Tile);
    EnqueueIcon(Tile, True);
  end;
  Tile.ApplyVisual(FColors, FHoverTile = Tile);
  ScheduleNotifyChanged;
end;

function TLaunchDock.IsPicturePath(const APath: string): Boolean;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(APath));
  Result := (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or (Ext = '.bmp') or
    (Ext = '.gif') or (Ext = '.webp') or (Ext = '.ico') or (Ext = '.svg') or
    (Ext = '.tif') or (Ext = '.tiff') or (Ext = '.exe') or (Ext = '.dll') or
    (Ext = '.lnk');
end;

procedure TLaunchDock.ForgetIconFile(const AName: string);
var
  I, N: Integer;
  Tile: TDockTile;
  Fn: string;
begin
  if AName = '' then
    Exit;
  N := 0;
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and SameText(Tile.IconFile, AName) then
      Inc(N);
  end;
  if N > 0 then
    Exit;
  Fn := DockCachePath(AName);
  if TFile.Exists(Fn) then
    try
      TFile.Delete(Fn);
    except
    end;
end;

procedure TLaunchDock.SetCustomPicture(ATile: TFmxObject; const AFile: string);
var
  Tile: TDockTile;
  Ext, Cache: string;
  Bmp: FMX.Graphics.TBitmap;
  Pix: TBytes;
  W, H: Integer;
  Fit: FMX.Graphics.TBitmap;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep or (AFile = '') then
    Exit;
  Ext := LowerCase(ExtractFileExt(AFile));
  Bmp := nil;
  if (Ext = '.exe') or (Ext = '.dll') or (Ext = '.lnk') or (Ext = '.ico') then
  begin
    if ExtractDockJumboRaw(AFile, False, Pix, W, H) then
      RawToFmxBitmap(Pix, W, H, Bmp);
  end
  else if Ext = '.svg' then
  begin
    if not RenderSvgThumbRaw(AFile, 128, 128, Pix, W, H) then
    begin
      ShowToast(L('dock.svg'));
      Exit;
    end;
    RawToFmxBitmap(Pix, W, H, Bmp);
  end
  else
  begin
    Bmp := FMX.Graphics.TBitmap.Create;
    try
      Bmp.LoadFromFile(AFile);
    except
      FreeAndNil(Bmp);
    end;
  end;
  if (Bmp = nil) or (Bmp.Width < 1) then
  begin
    Bmp.Free;
    ShowToast(L('dock.badpic'));
    Exit;
  end;
  try
    ForceDirectories(DockIconsDir);
    Cache := DockCacheName(Tile.ItemPath + '|custom|' + AFile);
    FitIconIntoSquare(Bmp, Fit, 128);
    try
      Fit.SaveToFile(DockCachePath(Cache));
      Tile.Icon.Bitmap.Assign(Fit);
    finally
      Fit.Free;
    end;
    ForgetIconFile(Tile.IconFile);
    Tile.IconFile := Cache;
    Tile.IconLocked := True;
    Tile.FailCount := 0;
    Tile.LastFailTick := 0;
    Tile.Fallback.Visible := False;
    Tile.ApplyVisual(FColors, FHoverTile = Tile);
    ScheduleNotifyChanged;
  finally
    Bmp.Free;
  end;
end;

type
  TFolderMarkDlg = class(TForm)
  public
    Base: FMX.Graphics.TBitmap;
    Colors: TThemeColors;
    HostForm: TCommonCustomForm;
    Preview: TImage;
    Edit: TFluentEdit;
    Swatches: TArray<TRectangle>;
    LightBtn: TFluentButton;
    DarkBtn: TFluentButton;
    BoldBox: TFluentCheckRow;
    ShadowBox: TFluentCheckRow;
    Mark: TFolderMark;
    Mute: Boolean;
    CloseCode: TModalResult;
    procedure Build;
    procedure SyncStyle;
    procedure RefreshPreview;
    procedure SwatchClick(Sender: TObject);
    procedure CustomClick(Sender: TObject);
    procedure EditChange(Sender: TObject);
    procedure EmojiClick(Sender: TObject);
    procedure LightClick(Sender: TObject);
    procedure DarkClick(Sender: TObject);
    procedure FlagClick(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    procedure Finish(AResult: TModalResult);
    procedure FormShow(Sender: TObject);
    procedure EditSubmit(Sender: TObject);
    procedure EditCancel(Sender: TObject);
  end;

procedure TFolderMarkDlg.SyncStyle;
var
  I: Integer;
  Col: TAlphaColor;
begin
  for I := 0 to High(Swatches) do
  begin
    Col := TAlphaColor(Cardinal(Swatches[I].Tag));
    if Col = Mark.Color then
    begin
      Swatches[I].Stroke.Kind := TBrushKind.Solid;
      Swatches[I].Stroke.Color := Colors.SelectionColor;
      Swatches[I].Stroke.Thickness := 2;
    end
    else
    begin
      Swatches[I].Stroke.Kind := TBrushKind.Solid;
      Swatches[I].Stroke.Color := Colors.ControlStroke;
      Swatches[I].Stroke.Thickness := 1;
    end;
  end;
  if Assigned(LightBtn) then
    LightBtn.SetSelected(Mark.Light);
  if Assigned(DarkBtn) then
    DarkBtn.SetSelected(not Mark.Light);
end;

procedure TFolderMarkDlg.RefreshPreview;
var
  Bmp: FMX.Graphics.TBitmap;
begin
  if (Base = nil) or (Preview = nil) or Mute then
    Exit;
  Bmp := nil;
  RenderFolderMark(Base, Mark, Bmp);
  try
    if Bmp <> nil then
      Preview.Bitmap.Assign(Bmp);
  finally
    Bmp.Free;
  end;
  SyncStyle;
end;

procedure TFolderMarkDlg.SwatchClick(Sender: TObject);
begin
  if not (Sender is TRectangle) then
    Exit;
  Mark.Color := TAlphaColor(Cardinal(TRectangle(Sender).Tag));
  Mark.Light := ColorLuma(Mark.Color) < 165;
  RefreshPreview;
end;

procedure TFolderMarkDlg.CustomClick(Sender: TObject);
var
  CC: TChooseColor;
  Custom: array[0..15] of COLORREF;
  Wnd: HWND;
  Rec: TAlphaColorRec;
begin
  FillChar(CC, SizeOf(CC), 0);
  FillChar(Custom, SizeOf(Custom), 0);
  Rec.Color := Mark.Color;
  CC.lStructSize := SizeOf(CC);
  Wnd := FormToHWND(Self);
  CC.hwndOwner := Wnd;
  CC.rgbResult := RGB(Rec.R, Rec.G, Rec.B);
  CC.lpCustColors := @Custom[0];
  CC.Flags := CC_FULLOPEN or CC_RGBINIT;
  if not ChooseColor(CC) then
    Exit;
  Mark.Color := RgbColor(GetRValue(CC.rgbResult), GetGValue(CC.rgbResult),
    GetBValue(CC.rgbResult));
  Mark.Light := ColorLuma(Mark.Color) < 165;
  RefreshPreview;
end;

procedure SendWinEmojiHotkey;
var
  Inp: array[0..3] of TInput;
begin
  FillChar(Inp, SizeOf(Inp), 0);
  Inp[0].Itype := INPUT_KEYBOARD;
  Inp[0].ki.wVk := VK_LWIN;
  Inp[0].ki.dwFlags := KEYEVENTF_EXTENDEDKEY;
  Inp[1].Itype := INPUT_KEYBOARD;
  Inp[1].ki.wVk := VK_OEM_PERIOD;
  Inp[2].Itype := INPUT_KEYBOARD;
  Inp[2].ki.wVk := VK_OEM_PERIOD;
  Inp[2].ki.dwFlags := KEYEVENTF_KEYUP;
  Inp[3].Itype := INPUT_KEYBOARD;
  Inp[3].ki.wVk := VK_LWIN;
  Inp[3].ki.dwFlags := KEYEVENTF_EXTENDEDKEY or KEYEVENTF_KEYUP;
  SendInput(Length(Inp), @Inp[0], SizeOf(TInput));
end;

procedure TFolderMarkDlg.EmojiClick(Sender: TObject);
begin
  if Edit = nil then
    Exit;
  Edit.SetFocus;
  TThread.ForceQueue(nil,
    procedure
    begin
      if (csDestroying in ComponentState) or (Edit = nil) then
        Exit;
      Edit.SetFocus;
      SendWinEmojiHotkey;
    end);
end;

procedure TFolderMarkDlg.EditChange(Sender: TObject);
var
  S: string;
begin
  if Mute or (Edit = nil) then
    Exit;
  S := LimitScalars(Trim(Edit.Text), 3);
  if S <> Edit.Text then
  begin
    Mute := True;
    Edit.Text := S;
    Mute := False;
  end;
  Mark.Letters := S;
  RefreshPreview;
end;

procedure TFolderMarkDlg.LightClick(Sender: TObject);
begin
  Mark.Light := True;
  RefreshPreview;
end;

procedure TFolderMarkDlg.DarkClick(Sender: TObject);
begin
  Mark.Light := False;
  RefreshPreview;
end;

procedure TFolderMarkDlg.FlagClick(Sender: TObject);
begin
  if Mute then
    Exit;
  Mark.Bold := BoldBox.Checked;
  Mark.Shadow := ShadowBox.Checked;
  RefreshPreview;
end;

procedure TFolderMarkDlg.Finish(AResult: TModalResult);
begin
  CloseCode := AResult;
  TThread.ForceQueue(nil,
    procedure
    begin
      if csDestroying in ComponentState then
        Exit;
      ModalResult := CloseCode;
    end);
end;

procedure TFolderMarkDlg.OkClick(Sender: TObject);
begin
  Mark.Letters := LimitScalars(Trim(Edit.Text), 3);
  Mark.Bold := BoldBox.Checked;
  Mark.Shadow := ShadowBox.Checked;
  Finish(mrOk);
end;

procedure TFolderMarkDlg.CancelClick(Sender: TObject);
begin
  Finish(mrCancel);
end;

procedure TFolderMarkDlg.ResetClick(Sender: TObject);
begin
  Finish(mrNo);
end;

procedure TFolderMarkDlg.EditSubmit(Sender: TObject);
begin
  OkClick(Sender);
end;

procedure TFolderMarkDlg.EditCancel(Sender: TObject);
begin
  CancelClick(Sender);
end;

procedure TFolderMarkDlg.FormShow(Sender: TObject);
var
  C: TPointF;
begin
  if Assigned(HostForm) then
  begin
    C := HostForm.ClientToScreen(TPointF.Create(
      HostForm.ClientWidth * 0.5, HostForm.ClientHeight * 0.5));
    SetBounds(Round(C.X - Width * 0.5), Round(C.Y - Height * 0.5), Width, Height);
  end;
  if Assigned(Edit) then
  begin
    Edit.SelectAll;
    Edit.SetFocus;
  end;
end;

procedure TFolderMarkDlg.Build;
var
  Pal: TArray<TAlphaColor>;
  I, Col, RowN: Integer;
  Card, Plate: TRectangle;
  SwatchHost, RowHost, Footer, BtnRow: TLayout;
  Title: TText;
  Sw: TRectangle;
  Shadow: TShadowEffect;
  Btn: TFluentButton;

  function AddCaption(const AText: string): TText;
  begin
    Result := TText.Create(Self);
    Result.Parent := Card;
    Result.Align := TAlignLayout.Top;
    Result.Height := 22;
    Result.Text := AText;
    ApplyFluentText(Result, 13, False);
    Result.TextSettings.FontColor := Colors.SubTextColor;
    Result.TextSettings.HorzAlign := TTextAlign.Leading;
    Result.TextSettings.VertAlign := TTextAlign.Center;
    Result.HitTest := False;
  end;

begin
  if Colors.TextColor = 0 then
    Colors := GetThemeColors(ActiveAppTheme);
  Caption := L('dock.mark.title');
  BorderStyle := TFmxFormBorderStyle.None;
  Padding.Rect := TRectF.Create(0, 0, 0, 0);
  if HostForm = nil then
    Position := TFormPosition.MainFormCenter
  else
    Position := TFormPosition.Designed;
  Width := 472;
  Height := 620;
  Fill.Kind := TBrushKind.Solid;
  Fill.Color := TAlphaColors.Null;
  Transparency := True;
  CloseCode := mrNone;

  Card := TRectangle.Create(Self);
  Card.Parent := Self;
  Card.Align := TAlignLayout.Client;
  Card.ClipChildren := False;
  Card.XRadius := 10;
  Card.YRadius := 10;
  Card.Fill.Kind := TBrushKind.Solid;
  Card.Fill.Color := Colors.CardBackground;
  Card.Stroke.Kind := TBrushKind.Solid;
  Card.Stroke.Color := Colors.ControlStroke;

  Shadow := TShadowEffect.Create(Card);
  Shadow.Parent := Card;
  ApplyFluentShadow(Shadow, Colors.IsDark);

  Title := TText.Create(Self);
  Title.Parent := Card;
  Title.Align := TAlignLayout.Top;
  Title.Height := 28;
  Title.Text := L('dock.mark.title');
  ApplyFluentText(Title, 16, True);
  Title.TextSettings.HorzAlign := TTextAlign.Leading;
  Title.TextSettings.VertAlign := TTextAlign.Center;
  Title.TextSettings.FontColor := Colors.TextColor;
  Title.HitTest := False;

  RowHost := TLayout.Create(Self);
  RowHost.Parent := Card;
  RowHost.Align := TAlignLayout.Top;
  RowHost.Height := 136;
  RowHost.Margins.Top := 8;
  Plate := TRectangle.Create(Self);
  Plate.Parent := RowHost;
  Plate.Align := TAlignLayout.Center;
  Plate.Width := 128;
  Plate.Height := 128;
  Plate.XRadius := 8;
  Plate.YRadius := 8;
  Plate.Fill.Color := Colors.LayerBackground;
  Plate.Stroke.Kind := TBrushKind.Solid;
  Plate.Stroke.Color := Colors.ControlStroke;
  Plate.HitTest := False;
  Preview := TImage.Create(Self);
  Preview.Parent := Plate;
  Preview.Align := TAlignLayout.Client;
  Preview.Margins.Rect := TRectF.Create(8, 8, 8, 8);
  Preview.WrapMode := TImageWrapMode.Fit;
  Preview.HitTest := False;

  SwatchHost := TLayout.Create(Self);
  SwatchHost.Parent := Card;
  SwatchHost.Align := TAlignLayout.Top;
  SwatchHost.Height := 74;
  SwatchHost.Margins.Top := 4;
  Pal := MarkPalette;
  SetLength(Swatches, Length(Pal));
  for I := 0 to High(Pal) do
  begin
    Col := I mod 10;
    RowN := I div 10;
    Sw := TRectangle.Create(Self);
    Sw.Parent := SwatchHost;
    Sw.SetBounds(Col * 40, RowN * 38, 34, 34);
    Sw.Fill.Color := Pal[I];
    Sw.XRadius := 6;
    Sw.YRadius := 6;
    Sw.Tag := NativeInt(Pal[I]);
    Sw.HitTest := True;
    Sw.Cursor := crHandPoint;
    Sw.OnClick := SwatchClick;
    Swatches[I] := Sw;
  end;

  RowHost := TLayout.Create(Self);
  RowHost.Parent := Card;
  RowHost.Align := TAlignLayout.Top;
  RowHost.Height := 40;
  RowHost.Margins.Top := 6;
  Btn := CreateFluentButton(Self, RowHost, '', L('dock.mark.custom'), fbkStandard, 188, CustomClick);
  Btn.ApplyTheme(Colors);

  { Align=Top: контрол с Top=0 встаёт сразу под заголовком. Подпись после
    кнопки оказывается над ней. }
  AddCaption(L('dock.mark.color')).Margins.Top := 10;

  RowHost := TLayout.Create(Self);
  RowHost.Parent := Card;
  RowHost.Align := TAlignLayout.Top;
  RowHost.Height := 36;
  RowHost.Margins.Top := 4;
  Edit := TFluentEdit.Create(Self);
  Edit.Parent := RowHost;
  Edit.Align := TAlignLayout.Left;
  Edit.Width := 200;
  Edit.FillMode := fefSubtle;
  Edit.FontSize := 16;
  Edit.ApplyTheme(Colors);
  Edit.Text := Mark.Letters;
  Edit.OnChange := EditChange;
  Edit.OnSubmit := EditSubmit;
  Edit.OnCancel := EditCancel;
  Btn := CreateFluentButton(Self, RowHost, #$E76E, '', fbkSubtle, 36, EmojiClick);
  Btn.Margins.Rect := TRectF.Create(6, 0, 0, 0);
  Btn.ApplyTheme(Colors);

  AddCaption(L('dock.mark.text')).Margins.Top := 10;

  RowHost := TLayout.Create(Self);
  RowHost.Parent := Card;
  RowHost.Align := TAlignLayout.Top;
  RowHost.Height := 40;
  RowHost.Margins.Top := 8;
  LightBtn := CreateFluentButton(Self, RowHost, '', L('dock.mark.light'), fbkSubtle, 132, LightClick);
  LightBtn.ApplyTheme(Colors);
  DarkBtn := CreateFluentButton(Self, RowHost, '', L('dock.mark.dark'), fbkSubtle, 132, DarkClick);
  DarkBtn.ApplyTheme(Colors);

  RowHost := TLayout.Create(Self);
  RowHost.Parent := Card;
  RowHost.Align := TAlignLayout.Top;
  RowHost.Height := 36;
  RowHost.Margins.Top := 4;
  BoldBox := TFluentCheckRow.Create(Self);
  BoldBox.Setup(RowHost, L('dock.mark.bold'), Mark.Bold);
  BoldBox.Align := TAlignLayout.Left;
  BoldBox.Width := 190;
  BoldBox.ApplyTheme(Colors);
  BoldBox.OnChange := FlagClick;
  ShadowBox := TFluentCheckRow.Create(Self);
  ShadowBox.Setup(RowHost, L('dock.mark.shadow'), Mark.Shadow);
  ShadowBox.Align := TAlignLayout.Left;
  ShadowBox.Width := 210;
  ShadowBox.Margins.Left := 8;
  ShadowBox.ApplyTheme(Colors);
  ShadowBox.OnChange := FlagClick;

  Footer := TLayout.Create(Self);
  Footer.Parent := Card;
  Footer.Align := TAlignLayout.Bottom;
  Footer.Height := 44;
  Footer.Margins.Top := 10;
  Btn := CreateFluentButton(Self, Footer, '', L('dock.mark.reset'), fbkStandard, 156, ResetClick);
  Btn.Align := TAlignLayout.Left;
  Btn.ApplyTheme(Colors);
  BtnRow := TLayout.Create(Self);
  BtnRow.Parent := Footer;
  BtnRow.Align := TAlignLayout.Right;
  BtnRow.Width := 236;
  Btn := CreateFluentButton(Self, BtnRow, '', L('dock.mark.cancel'), fbkStandard, 110, CancelClick);
  Btn.ApplyTheme(Colors);
  Btn := CreateFluentButton(Self, BtnRow, '', L('dock.mark.ok'), fbkAccent, 110, OkClick);
  Btn.ApplyTheme(Colors);

  Card.Margins.Rect := TRectF.Create(16, 12, 16, 18);
  Card.Padding.Rect := TRectF.Create(16, 14, 16, 12);
  OnShow := FormShow;
  SyncStyle;
end;

procedure TLaunchDock.CommitFolderMark(ATile: TFmxObject; ABmp: FMX.Graphics.TBitmap;
  const ALetters: string; AColor: TAlphaColor; ALight, ABold, AShadow, ALock: Boolean);
var
  Tile: TDockTile;
  Mark: TFolderMark;
  Old, Cache, Fn: string;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.IsSep or (ABmp = nil) then
    Exit;
  Mark.Letters := LimitScalars(ALetters, 3);
  Mark.Color := AColor;
  Mark.Light := ALight;
  Mark.Bold := ABold;
  Mark.Shadow := AShadow;
  ForceDirectories(DockIconsDir);
  Cache := DockCacheName(Tile.ItemPath);
  Fn := DockCachePath(Cache);
  try
    ABmp.SaveToFile(Fn);
    WriteMarkTrailer(Fn, Mark);
  except
    ShowToast(L('dock.badpic'));
    Exit;
  end;
  Old := Tile.IconFile;
  Tile.IconFile := Cache;
  if (Old <> '') and not SameText(Old, Cache) then
    ForgetIconFile(Old);
  Tile.IconLocked := ALock;
  Tile.FailCount := 0;
  Tile.LastFailTick := 0;
  Tile.IsBroken := False;
  Tile.Icon.Bitmap.Assign(ABmp);
  Tile.Icon.Visible := True;
  Tile.Fallback.Visible := False;
  Tile.ApplyVisual(FColors, FHoverTile = Tile);
  ScheduleNotifyChanged;
end;

procedure TLaunchDock.MenuMarkClick(Sender: TObject);
var
  Tile: TDockTile;
  Pix: TBytes;
  W, H, Res: Integer;
  Base, OutBmp: FMX.Graphics.TBitmap;
  Dlg: TFolderMarkDlg;
  Mark: TFolderMark;
  Fn: string;
  OwnerForm: TComponent;
  Flags: Byte;
begin
  Tile := TileOf(FMenuTile);
  if (Tile = nil) or (Tile.Kind <> dkFolder) or IsRecycleBinPath(Tile.ItemPath) then
    Exit;
  if not GenericFolderPixels(Pix, W, H) then
  begin
    ShowToast(L('dock.badpic'));
    Exit;
  end;
  Base := nil;
  RawToFmxBitmap(Pix, W, H, Base);
  if Base = nil then
  begin
    ShowToast(L('dock.badpic'));
    Exit;
  end;
  Fn := DockCachePath(DockCacheName(Tile.ItemPath));
  if (Tile.IconFile <> '') and TFile.Exists(DockCachePath(Tile.IconFile)) then
    Fn := DockCachePath(Tile.IconFile);
  if not ReadMarkTrailer(Fn, Mark, Flags) then
    Mark := AutoFolderMark(MakeDockCaption(Tile.ItemPath));
  OwnerForm := Application;
  if (Root <> nil) and (Root.GetObject is TComponent) then
    OwnerForm := TComponent(Root.GetObject);
  Dlg := TFolderMarkDlg.CreateNew(OwnerForm);
  OutBmp := nil;
  try
    Dlg.Base := Base;
    Dlg.Colors := FColors;
    if OwnerForm is TCommonCustomForm then
      Dlg.HostForm := TCommonCustomForm(OwnerForm);
    Dlg.Mark := Mark;
    Dlg.Build;
    Dlg.RefreshPreview;
    Res := Dlg.ShowModal;
    if Res = mrNone then
      Res := Dlg.CloseCode;
    Mark := Dlg.Mark;
    if Res = mrNo then
      Mark := AutoFolderMark(MakeDockCaption(Tile.ItemPath));
    if (Res = mrOk) or (Res = mrNo) then
    begin
      RenderFolderMark(Base, Mark, OutBmp);
      if OutBmp <> nil then
        CommitFolderMark(Tile, OutBmp, Mark.Letters, Mark.Color, Mark.Light,
          Mark.Bold, Mark.Shadow, Res = mrOk);
    end;
  finally
    OutBmp.Free;
    Dlg.Free;
    Base.Free;
  end;
end;

procedure TLaunchDock.MenuChangePictureClick(Sender: TObject);
var
  Tile: TDockTile;
  Dlg: TOpenDialog;
begin
  Tile := TileOf(FMenuTile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  Dlg := TOpenDialog.Create(Self);
  try
    Dlg.Title := L('dock.pictitle');
    Dlg.Filter := L('dock.filter.pics');
    if Dlg.Execute and (Dlg.FileName <> '') then
      SetCustomPicture(Tile, Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

procedure TLaunchDock.MenuResetPictureClick(Sender: TObject);
var
  Tile: TDockTile;
begin
  Tile := TileOf(FMenuTile);
  if (Tile = nil) or Tile.IsSep then
    Exit;
  ForgetIconFile(Tile.IconFile);
  Tile.IconFile := '';
  Tile.IconLocked := False;
  Tile.Icon.Bitmap.SetSize(0, 0);
  ApplyGlyph(Tile);
  if not Tile.IsBroken then
    EnqueueIcon(Tile, True);
  Tile.ApplyVisual(FColors, FHoverTile = Tile);
  ScheduleNotifyChanged;
end;

procedure TLaunchDock.MenuGoToClick(Sender: TObject);
begin
  GoToItem(FMenuTile);
end;

procedure TLaunchDock.MenuEmptyBinClick(Sender: TObject);
begin
  if Assigned(FOnEmptyBin) then
    FOnEmptyBin(Self);
end;

procedure TLaunchDock.MenuRemoveClick(Sender: TObject);
begin
  RemoveTile(FMenuTile, True);
end;

procedure TLaunchDock.MenuAddSepClick(Sender: TObject);
begin
  FShowSeps := True;
  AddSeparatorAt(-1);
end;

function TLaunchDock.HasRecycleBin: Boolean;
var
  I: Integer;
  Tile: TDockTile;
begin
  for I := 0 to FTiles.Count - 1 do
  begin
    Tile := TileOf(FTiles[I]);
    if (Tile <> nil) and not Tile.Removing and not Tile.IsSep and
       IsRecycleBinPath(Tile.ItemPath) then
      Exit(True);
  end;
  Result := False;
end;

procedure TLaunchDock.MenuAddBinClick(Sender: TObject);
begin
  if HasRecycleBin then
    Exit;
  PinPath(RecycleBinPath);
end;

procedure TLaunchDock.MenuAlignLeftClick(Sender: TObject);
begin
  SetAlignMode(daLeft);
end;

procedure TLaunchDock.MenuAlignCenterClick(Sender: TObject);
begin
  SetAlignMode(daCenter);
end;

procedure TLaunchDock.MenuAlignFreeClick(Sender: TObject);
begin
  SetAlignMode(daFree);
end;

procedure TLaunchDock.ShowTipFor(ATile: TFmxObject);
var
  Tile: TDockTile;
  W: Single;
begin
  Tile := TileOf(ATile);
  if (Tile = nil) or Tile.Removing or FReorderActive then
    Exit;
  var Tip := Tile.Caption;
  if IsRecycleBinPath(Tile.ItemPath) then
  begin
    var Items, Bytes: Int64;
    if QueryRecycleBin(Items, Bytes) and (Items > 0) then
      Tip := L('bin.title') + ' ' + FormatFileSize(Bytes);
  end;
  FTipText.Text := Tip;
  W := 80;
  if (FTipText.Canvas <> nil) then
  begin
    FTipText.Canvas.Font.Family := FluentFontFamily;
    FTipText.Canvas.Font.Size := 11;
    W := FTipText.Canvas.TextWidth(Tip);
  end;
  FTip.Width := Max(56, W + 24) + 36;
  FTip.Height := 28 + 36;
  FTip.PlacementTarget := Tile;
  FTip.BorderWidth := 0;
  FTip.VerticalOffset := -14;
  FTip.IsOpen := True;
end;

procedure TLaunchDock.HideTip;
begin
  FTip.IsOpen := False;
  FTip.PlacementTarget := nil;
  FTipTile := nil;
end;

procedure TLaunchDock.TipTick(Sender: TObject);
begin
  FTipTimer.Enabled := False;
  if FTipTile <> nil then
    ShowTipFor(FTipTile);
end;

procedure TLaunchDock.ShowToast(const AText: string);
begin
  FToast.Text := AText;
  FToast.Visible := True;
  FToast.SetBounds(FIsland.Width - 220, 4, 200, 20);
  FToastTimer.Enabled := False;
  FToastTimer.Enabled := True;
end;

procedure TLaunchDock.ToastTick(Sender: TObject);
begin
  FToastTimer.Enabled := False;
  FToast.Visible := False;
end;

procedure TLaunchDock.NotifyChanged;
begin
  { Немедленный save (например при закрытии формы). }
  if Assigned(FSaveTimer) then
    FSaveTimer.Enabled := False;
  if Assigned(FOnChanged) then
    FOnChanged(Self);
end;

procedure TLaunchDock.ScheduleNotifyChanged;
begin
  if FUpdating or (csDestroying in ComponentState) then
    Exit;
  if not Assigned(FSaveTimer) then
  begin
    NotifyChanged;
    Exit;
  end;
  { Debounce 450ms — drop/reorder не блокируют UI записью INI. }
  FSaveTimer.Enabled := False;
  FSaveTimer.Enabled := True;
end;

procedure TLaunchDock.SaveTimerTick(Sender: TObject);
begin
  if Assigned(FSaveTimer) then
    FSaveTimer.Enabled := False;
  if FUpdating or (csDestroying in ComponentState) then
    Exit;
  if Assigned(FOnChanged) then
    FOnChanged(Self);
end;

initialization
  GFolderLock := TCriticalSection.Create;

finalization
  GFolderLock.Free;

end.

