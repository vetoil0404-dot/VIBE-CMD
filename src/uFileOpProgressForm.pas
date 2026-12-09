unit uFileOpProgressForm;

{
  Плавающее Fluent-окно прогресса V!be CMD.
  Выполнить / Пауза / Пропустить / Отмена / В фоне.
  Конфликт имён — на том же окне, без второго диалога.
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.IOUtils,
  System.Generics.Collections,
  FMX.Types, FMX.Forms, FMX.Controls, FMX.Layouts, FMX.Objects, FMX.Graphics, FMX.StdCtrls,
  FMX.TextLayout,
  {$IFDEF MSWINDOWS}Winapi.Windows, Winapi.DwmApi, FMX.Platform.Win,{$ENDIF}
  uThemeManager, uFluentChrome, uFluentComboBox, uFileOps, uFileOpEngine, uAppSettings,
  uThumbCache, UCoreEngine, uConflictDialog, uFileModel;

procedure RunVibeOperation(AKind: TFileOpKind; const ASources: TArray<string>;
  const ADest: string; AOnDone: TFileOpDoneProc; APermanent: Boolean = False;
  AOnItemDone: TFileOpItemDoneProc = nil);
function RestoreVibeBackground(AKind: TFileOpKind): Boolean;
procedure DismissFileOpProgress;

function FileOpKindIcon(AKind: TFileOpKind): string;

type
  TFileOpProgressForm = class(TForm)
  private
    FColors: TThemeColors;
    FEngine: TFileOpEngine;
    FOnDone: TFileOpDoneProc;
    FTimer: TTimer;
    FBackground: Boolean;
    FArmedWait: Boolean;
    FFinished: Boolean;
    FQuiet: Boolean;

    FRoot: TRectangle;
    FTitle: TText;
    FFileName: TText;
    FPaths: TText;
    FToPath: TText;
    FCurLbl: TText;
    FAllLbl: TText;
    FStatus: TText;
    FStats: TText;
    FBody: TLayout;
    FFileTrack, FFileFill: TRectangle;
    FTotalTrack, FTotalFill: TRectangle;
    FFilePct, FTotalPct: TText;
    FBtnGo, FBtnPause, FBtnSkip, FBtnCancel, FBtnBg: TFluentButton;
    FFooter: TLayout;
    FConfirmDock: TFmxObject;
    FRuleCombo: TFluentComboBox;
    FKeepOpen: Boolean;
    FDeleteAsked: Boolean;
    FJobId: Integer;
    FBarSweep: Single;

    FConflict: TRectangle;
    FConfTitle: TText;
    FConfCards: TLayout;
    FSrcCard, FDstCard: TRectangle;
    FSrcCap, FDstCap: TText;
    FSrcImg, FDstImg: TImage;
    FSrcName, FDstName: TText;
    FSrcMeta, FDstMeta: TText;
    FSrcNewer, FDstNewer: TText;
    FConfGen: Integer;
    FConfPoll: TTimer;
    FConfDead: Boolean;
    FAnswer: TProc<TConflictChoice>;
    FBtnConfReplace, FBtnConfSkip, FBtnConfAuto, FBtnConfNewer: TFluentButton;
    FBtnConfAll, FBtnConfSkipAll, FBtnConfCancel: TFluentButton;

    FConfirm: TRectangle;
    FConfBody: TLayout;
    FConfIcon: TText;
    FConfAskTitle, FConfAskText: TText;
    FConfAskBase: string;
    FConfFromCap, FConfFromPath: TText;
    FConfToCap, FConfToPath: TText;
    FConfMore: TText;
    FConfRowHost: array[0..7] of TLayout;
    FConfRowIco: array[0..7] of TImage;
    FConfRowName: array[0..7] of TText;
    FArchCombo: TFluentComboBox;
    FBtnConfirmYes: TFluentButton;
    FBtnConfirmNo: TFluentButton;
    FKeyBtn: TFluentButton;
    FArchStem: string;
    FArchLock: Boolean;
    FArchKinds: array[0..4] of Integer;
    FArchKindCount: Integer;
    FConfExtra: Integer;

    procedure BuildUI;
    procedure BodyResize(Sender: TObject);
    procedure ApplyNativeChrome;
    procedure Tick(Sender: TObject);
    procedure ApplySnap(const P: TFileOpProgress);
    procedure FlushPaint;
    procedure PaintBars(const P: TFileOpProgress);
    procedure SyncButtons(const P: TFileOpProgress);
    procedure GoClick(Sender: TObject);
    procedure PauseClick(Sender: TObject);
    procedure SkipClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure BgClick(Sender: TObject);
    procedure ShowConflict(const AInfo: TFileOpConflictInfo; AAnswer: TProc<TConflictChoice>);
    procedure HideConflict;
    procedure BuildConflictCard(AParent: TFmxObject; const ACaption: string;
      out ACard: TRectangle; out ACap, ANewer: TText; out AImg: TImage;
      out AName, AMeta: TText);
    procedure SetConfFallbackIcon(const APath: string; AIsDir: Boolean; AImg: TImage);
    procedure LoadConfThumb(const APath: string; AIsDir: Boolean; AImg: TImage);
    procedure ConfPollTick(Sender: TObject);
    procedure ConfClick(Sender: TObject);
    procedure ShowConfirm(const P: TFileOpProgress);
    procedure ApplyConfirmBytes(const P: TFileOpProgress);
    procedure HideDeleteConfirm;
    procedure LayoutConfirm;
    procedure ConfBodyResize(Sender: TObject);
    procedure ArchKindChanged(Sender: TObject);
    procedure RuleChanged(Sender: TObject);
    procedure PlaceRuleCombo(AOnConfirm: Boolean);
    procedure ConfirmYesClick(Sender: TObject);
    procedure ConfirmNoClick(Sender: TObject);
    procedure ArmClick(Sender: TObject);
    procedure WireKeyButtons;
    function FocusInField: Boolean;
    procedure SetKeyBtn(AButton: TFluentButton);
    procedure CollectKeyRows(out ARows: TArray<TArray<TFluentButton>>;
      out AAccent: TFluentButton);
    function FindKeyBtn(const ARows: TArray<TArray<TFluentButton>>;
      out ARow, AIndex: Integer): Boolean;
    procedure SyncKeyFocus;
    procedure MoveKeyFocus(AColDelta, ARowDelta: Integer);
    procedure PressKeyBtn;
    procedure EngineDone(Success: Boolean; const ErrorMsg: string);
    procedure PlaceNearOwner;
    procedure ThemeTree(AObj: TFmxObject; const AColors: TThemeColors);
    procedure FireDone(Success: Boolean; const ErrorMsg: string);
  protected
    procedure CreateHandle; override;
    procedure DoShow; override;
    procedure DoClose(var CloseAction: TCloseAction); override;
  public
    procedure KeyDown(var Key: Word; var KeyChar: Char; Shift: TShiftState); override;
    constructor Create(AOwner: TComponent; AEngine: TFileOpEngine;
      AOnDone: TFileOpDoneProc; const AColors: TThemeColors); reintroduce;
    destructor Destroy; override;
    procedure ApplyTheme(const AColors: TThemeColors);
    function TryRestore(AKind: TFileOpKind): Boolean;
  end;

implementation

uses
  System.Math, System.StrUtils, System.DateUtils, FMX.Dialogs,
  uArchiveEngine, uLang, uLangBind;

type
  TFileOpJob = class
    Id: Integer;
    Kind: TFileOpKind;
    Sources: TArray<string>;
    Dest: string;
    Permanent: Boolean;
    OnDone: TFileOpDoneProc;
    OnItemDone: TFileOpItemDoneProc;
    Engine: TFileOpEngine;
    Form: TFileOpProgressForm;
    State: TFileOpJobState;
    Background: Boolean;
    Confirmed: Boolean;
    Yielded: Boolean;
    Vols: TArray<string>;
    ErrorMsg: string;
    Progress: TFileOpProgress;
    DoneAt: TDateTime;
    destructor Destroy; override;
  end;

var
  GJobs: TObjectList<TFileOpJob>;
  GNextId: Integer;
  GBindJobId: Integer;
  GBindJob: TFileOpJob;
  GHubSpin: Single;

function OpVolumeKey(const APath: string): string;
var
  Arch, Inner, S: string;
  I, N: Integer;
begin
  Result := '';
  if APath = '' then
    Exit;
  if SplitArchivePath(APath, Arch, Inner) and (Arch <> '') then
    Exit('arc:' + LowerCase(ExcludeTrailingPathDelimiter(Arch)));
  S := APath;
  if StartsText('\\', S) or StartsText('//', S) then
  begin
    S := StringReplace(S, '/', '\', [rfReplaceAll]);
    N := 0;
    for I := 3 to Length(S) do
      if S[I] = '\' then
      begin
        Inc(N);
        if N = 2 then
          Exit(LowerCase(Copy(S, 1, I - 1)));
      end;
    Exit(LowerCase(ExcludeTrailingPathDelimiter(S)));
  end;
  Result := UpperCase(ExtractFileDrive(S));
  if (Result <> '') and (Result[Length(Result)] <> '\') then
    Result := Result + '\';
end;

function HubFind(AId: Integer): TFileOpJob;
var
  I: Integer;
begin
  Result := nil;
  if GJobs = nil then
    Exit;
  for I := 0 to GJobs.Count - 1 do
    if GJobs[I].Id = AId then
      Exit(GJobs[I]);
end;

procedure HubTouch;
begin
  NotifyFileOpHubChanged;
end;

function JobShowsPill(J: TFileOpJob): Boolean; forward;

procedure FileOpHubNote(AId: Integer; const ASnap: TFileOpProgress);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  J.Progress := ASnap;
  GHubSpin := GHubSpin + 18;
  if GHubSpin >= 360 then
    GHubSpin := GHubSpin - 360;
  if JobShowsPill(J) then
    HubTouch;
end;

function HubHoldsSlot(J: TFileOpJob): Boolean;
begin
  Result := Assigned(J) and not J.Yielded and
    (J.State in [jsRunning, jsPaused, jsNeedAnswer, jsBackground]);
end;

function HubActiveCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  if GJobs = nil then
    Exit;
  for I := 0 to GJobs.Count - 1 do
    if HubHoldsSlot(GJobs[I]) then
      Inc(Result);
end;

function HubHasVol(J: TFileOpJob; const AKey: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (J = nil) or (AKey = '') then
    Exit;
  for I := 0 to High(J.Vols) do
    if SameText(J.Vols[I], AKey) then
      Exit(True);
end;

procedure HubFillVolumes(J: TFileOpJob);
var
  L: TStringList;
  S, K: string;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.CaseSensitive := False;
    L.Sorted := True;
    L.Duplicates := dupIgnore;
    if (J.Kind = okArchive) and (J.Dest <> '') then
      L.Add('arc:' + LowerCase(ExcludeTrailingPathDelimiter(J.Dest)));
    if J.Dest <> '' then
    begin
      K := OpVolumeKey(J.Dest);
      if K <> '' then
        L.Add(K);
    end;
    for S in J.Sources do
    begin
      K := OpVolumeKey(S);
      if K <> '' then
        L.Add(K);
    end;
    if (L.Count = 0) and (Length(J.Sources) > 0) then
    begin
      K := OpVolumeKey(J.Sources[0]);
      if K <> '' then
        L.Add(K);
    end;
    SetLength(J.Vols, L.Count);
    for I := 0 to L.Count - 1 do
      J.Vols[I] := L[I];
  finally
    L.Free;
  end;
end;

function HubVolumesFree(J: TFileOpJob): Boolean;
var
  I, K: Integer;
  Other: TFileOpJob;
begin
  Result := True;
  if (GJobs = nil) or (J = nil) then
    Exit;
  for I := 0 to GJobs.Count - 1 do
  begin
    Other := GJobs[I];
    if (Other = J) or not HubHoldsSlot(Other) then
      Continue;
    for K := 0 to High(J.Vols) do
      if HubHasVol(Other, J.Vols[K]) then
        Exit(False);
  end;
end;

procedure HubPresent(J: TFileOpJob); forward;
procedure HubPresentQuiet(J: TFileOpJob); forward;
procedure HubFinishJob(AId: Integer; ASuccess: Boolean; const AErr: string;
  AWasBg, ACloseForm: Boolean); forward;
procedure HubQuietDone(AId: Integer; AOk: Boolean; const AErr: string); forward;
procedure HubArm(AId: Integer; AToBackground: Boolean); forward;
procedure HubBeginIO(J: TFileOpJob); forward;
procedure HubResumeYielded(J: TFileOpJob); forward;
procedure HubPromote; forward;

procedure HubPromote;
var
  I: Integer;
begin
  if GJobs = nil then
    Exit;
  for I := 0 to GJobs.Count - 1 do
  begin
    if HubActiveCount >= 2 then
      Exit;
    if GJobs[I].Yielded and HubVolumesFree(GJobs[I]) then
      HubResumeYielded(GJobs[I]);
  end;
  for I := 0 to GJobs.Count - 1 do
  begin
    if HubActiveCount >= 2 then
      Exit;
    if (GJobs[I].State = jsQueued) and GJobs[I].Confirmed and
       not GJobs[I].Yielded and HubVolumesFree(GJobs[I]) then
      HubBeginIO(GJobs[I]);
  end;
end;

procedure HubUnlinkForm(AForm: TFileOpProgressForm);
var
  I: Integer;
  J: TFileOpJob;
begin
  if (GJobs = nil) or (AForm = nil) then
    Exit;
  for I := 0 to GJobs.Count - 1 do
  begin
    J := GJobs[I];
    if (J.Form = AForm) or ((AForm.FJobId <> 0) and (J.Id = AForm.FJobId)) then
    begin
      if J.Form = AForm then
        J.Form := nil;
      if J.Engine = AForm.FEngine then
        J.Engine := nil;
    end;
  end;
end;

procedure ReleaseQuietEngine(Eng: TFileOpEngine);
begin
  if Eng = nil then
    Exit;
  Eng.OnDone := nil;
  Eng.OnView := nil;
  Eng.OnBatchConflict := nil;
  Eng.OnConflict := nil;
  Eng.OnItemDone := nil;
  { Освободить после текущего сообщения: Run ещё может выходить. }
  TThread.ForceQueue(nil,
    procedure
    begin
      Eng.Free;
    end);
end;

destructor TFileOpJob.Destroy;
begin
  if (Form = nil) and (Engine <> nil) then
    ReleaseQuietEngine(Engine);
  Engine := nil;
  Form := nil;
  inherited;
end;

procedure FireJobDone(J: TFileOpJob; AOk: Boolean; const AErr: string);
var
  Cb: TFileOpDoneProc;
begin
  if J = nil then
    Exit;
  Cb := J.OnDone;
  J.OnDone := nil;
  if Assigned(Cb) then
    Cb(AOk, AErr);
end;

procedure HubQuietDone(AId: Integer; AOk: Boolean; const AErr: string);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  if J.Engine <> nil then
  begin
    J.Engine.OnDone := nil;
    J.Engine.OnBatchConflict := nil;
    J.Engine.OnConflict := nil;
    J.Engine.OnItemDone := nil;
  end;
  FireJobDone(J, AOk, AErr);
  HubFinishJob(AId, AOk, AErr, True, False);
end;

procedure HubPresentQuiet(J: TFileOpJob);
var
  Eng: TFileOpEngine;
  JobId: Integer;
  Kind: TFileOpKind;
  Perm: Boolean;
begin
  Kind := J.Kind;
  Perm := J.Permanent;
  JobId := J.Id;
  Eng := TFileOpEngine.Create(Kind, J.Sources, J.Dest, Perm);
  Eng.OnItemDone := J.OnItemDone;
  Eng.SpecialCopy :=
    procedure(ASrc, ADst: string)
    begin
      if Kind = okDelete then
        DeletePathSync(ASrc, Perm)
      else if Kind <> okArchive then
        CopyPathSync(ASrc, ADst);
    end;
  if Kind in [okCopy, okMove] then
  begin
    Eng.DeferConflicts := True;
    Eng.OnBatchConflict :=
      function(const AItems: TArray<TConflictItem>;
        out AActions: TArray<TConflictAction>): Boolean
      var
        Own: TCommonCustomForm;
      begin
        Result := False;
        SetLength(AActions, 0);
        Own := Application.MainForm;
        if Application.Terminated or (Own = nil) or
           (csDestroying in Own.ComponentState) then
          Exit;
        Result := ShowConflictDialog(Own, AItems, AActions);
      end;
  end;
  Eng.OnDone :=
    procedure(AOk: Boolean; const AErr: string)
    begin
      HubQuietDone(JobId, AOk, AErr);
    end;
  J.Engine := Eng;
  Eng.OnView :=
    procedure(ASnap: TFileOpProgress)
    begin
      FileOpHubNote(JobId, ASnap);
    end;
  J.Background := True;
  HubArm(J.Id, True);
end;

procedure HubPresent(J: TFileOpJob);
var
  Eng: TFileOpEngine;
  Frm: TFileOpProgressForm;
  Colors: TThemeColors;
  Kind: TFileOpKind;
  Perm: Boolean;
begin
  if (J = nil) or (J.State <> jsQueued) or (J.Form <> nil) or (J.Engine <> nil) then
    Exit;
  { Тихий режим — тот же движок и очередь, без окна прогресса. }
  if GetFileOpMode = fomQuiet then
  begin
    HubPresentQuiet(J);
    Exit;
  end;
  Kind := J.Kind;
  Perm := J.Permanent;
  Colors := GetThemeColors(ActiveAppTheme);
  Eng := TFileOpEngine.Create(Kind, J.Sources, J.Dest, Perm);
  Eng.OnItemDone := J.OnItemDone;
  Eng.SpecialCopy :=
    procedure(ASrc, ADst: string)
    begin
      if Kind = okDelete then
        DeletePathSync(ASrc, Perm)
      else if Kind <> okArchive then
        CopyPathSync(ASrc, ADst);
    end;
  GBindJobId := J.Id;
  GBindJob := J;
  try
    Frm := TFileOpProgressForm.Create(Application, Eng, J.OnDone, Colors);
  finally
    GBindJobId := 0;
    GBindJob := nil;
  end;
  J.OnDone := nil;
  J.Engine := Eng;
  J.Form := Frm;
  Frm.Show;
end;

procedure HubBeginIO(J: TFileOpJob);
begin
  if (J = nil) or (J.Engine = nil) or not J.Confirmed then
    Exit;
  if J.State <> jsQueued then
    Exit;
  if J.Form <> nil then
    J.Form.FArmedWait := False;
  if (J.Form <> nil) and J.Form.Visible and not J.Form.FBackground then
  begin
    J.Background := False;
    J.State := jsRunning;
  end
  else
  begin
    J.Background := True;
    J.State := jsBackground;
    if J.Form <> nil then
      J.Form.FBackground := True;
  end;
  J.Engine.ScanAsync;
  J.Engine.Start;
  HubTouch;
end;

procedure HubResumeYielded(J: TFileOpJob);
begin
  if (J = nil) or (J.Engine = nil) or not J.Yielded then
    Exit;
  J.Yielded := False;
  if J.Form <> nil then
    J.Form.FArmedWait := False;
  if (J.Form <> nil) and J.Form.Visible and not J.Form.FBackground then
  begin
    J.Background := False;
    J.State := jsRunning;
  end
  else
  begin
    J.Background := True;
    J.State := jsBackground;
    if J.Form <> nil then
      J.Form.FBackground := True;
  end;
  J.Engine.Resume;
  HubTouch;
end;

function HubCanYield(Other: TFileOpJob): Boolean;
begin
  Result := Assigned(Other) and (not Other.Yielded) and Other.Background and
    (Other.State = jsBackground) and
    ((Other.Engine = nil) or not Other.Engine.WaitingConflict) and
    ((Other.Form = nil) or (Other.Form.FConflict = nil) or
     not Other.Form.FConflict.Visible);
end;

function HubPreemptFor(J: TFileOpJob): Boolean;
var
  Hit: TList<TFileOpJob>;
  I, K, Left: Integer;
  Other: TFileOpJob;
begin
  Result := False;
  if (GJobs = nil) or (J = nil) then
    Exit;
  Hit := TList<TFileOpJob>.Create;
  try
    for I := 0 to GJobs.Count - 1 do
    begin
      Other := GJobs[I];
      if (Other = J) or not HubHoldsSlot(Other) then
        Continue;
      for K := 0 to High(J.Vols) do
        if HubHasVol(Other, J.Vols[K]) then
        begin
          Hit.Add(Other);
          Break;
        end;
    end;
    if Hit.Count = 0 then
      Exit;
    for I := 0 to Hit.Count - 1 do
      if not HubCanYield(Hit[I]) then
        Exit;
    Left := HubActiveCount - Hit.Count;
    if Left >= 2 then
      Exit;
    for I := 0 to Hit.Count - 1 do
    begin
      Other := Hit[I];
      Other.Yielded := True;
      Other.Background := True;
      Other.State := jsPaused;
      if Other.Engine <> nil then
        Other.Engine.Pause;
      if Other.Form <> nil then
      begin
        Other.Form.FArmedWait := True;
        Other.Form.FBackground := True;
        Other.Form.Hide;
      end;
    end;
    Result := True;
  finally
    Hit.Free;
  end;
end;

procedure HubArm(AId: Integer; AToBackground: Boolean);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if (J = nil) or J.Confirmed then
    Exit;
  J.Confirmed := True;
  J.Background := AToBackground;
  if J.Form <> nil then
    J.Form.FBackground := AToBackground;
  if (HubActiveCount < 2) and HubVolumesFree(J) then
  begin
    if AToBackground and (J.Form <> nil) then
      J.Form.Hide;
    HubBeginIO(J);
    Exit;
  end;
  if (not AToBackground) and HubPreemptFor(J) then
  begin
    J.Background := False;
    if J.Form <> nil then
      J.Form.FBackground := False;
    HubBeginIO(J);
    Exit;
  end;
  if J.Form <> nil then
  begin
    J.Form.FArmedWait := True;
    if AToBackground then
    begin
      J.Background := True;
      J.Form.FBackground := True;
      J.Form.Hide;
    end
    else
    begin
      J.Background := False;
      J.Form.FBackground := False;
    end;
  end;
  HubTouch;
end;

procedure HubTryStart(AId: Integer);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if (J = nil) or not J.Confirmed or (J.State <> jsQueued) then
    Exit;
  if (HubActiveCount < 2) and HubVolumesFree(J) then
    HubBeginIO(J);
end;

function DeviceOp(const P: TFileOpProgress): Boolean;
begin
  Result := IsVirtualShellPath(P.SourcePath) or IsPortableDevicePath(P.SourcePath) or
    IsDeviceNamespacePath(P.SourcePath) or
    IsVirtualShellPath(P.DestPath) or IsPortableDevicePath(P.DestPath) or
    IsDeviceNamespacePath(P.DestPath);
end;

function TotalByFiles(const P: TFileOpProgress): Boolean;
begin
  { Байты идут — полоса по байтам. Удаление байтов не шлёт: иначе полоса
    стоит на нуле, пока тихая оболочка не вернётся.
    На устройстве счётчик байтов часто молчит, хотя файлы уже прошли. }
  if P.FilesTotal <= 0 then
    Exit(False);
  if (P.Kind = okDelete) and (P.TotalBytesDone <= 0) then
    Exit(True);
  if P.TotalBytesDone > 0 then
    Exit(False);
  if P.MeasuredBytes <= 0 then
    Exit(True);
  Result := DeviceOp(P) and (P.FilesDone > 0);
end;

function JobPercent(const P: TFileOpProgress; out AIndet: Boolean): Integer;
begin
  AIndet := False;
  if TotalByFiles(P) then
    Result := EnsureRange(Round(100.0 * P.FilesDone / P.FilesTotal), 0, 100)
  else if P.TotalBytesTotal > 0 then
    Result := EnsureRange(Round(100.0 * P.TotalBytesDone / P.TotalBytesTotal), 0, 100)
  else if P.FilesTotal > 0 then
    Result := EnsureRange(Round(100.0 * P.FilesDone / P.FilesTotal), 0, 100)
  else if P.FileBytesTotal > 0 then
    Result := EnsureRange(Round(100.0 * P.FileBytesDone / P.FileBytesTotal), 0, 100)
  else
    Result := 0;
  if P.Phase in [opIdle, opScan, opReady] then
    AIndet := True
  else if (P.Phase = opRun) and (Result <= 0) and
     ((P.Kind = okDelete) or
      ((P.TotalBytesTotal <= 0) and (P.FilesTotal <= 0) and (P.FileBytesTotal <= 0))) then
    AIndet := True;
end;

function MeasureOpLine(const AText: string): Single;
var
  L: TTextLayout;
begin
  L := TTextLayoutManager.DefaultTextLayout.Create;
  try
    L.BeginUpdate;
    try
      L.Font.Family := FluentFontFamily;
      L.Font.Size := 12;
      L.WordWrap := False;
      L.Text := AText;
    finally
      L.EndUpdate;
    end;
    Result := L.TextWidth;
  finally
    L.Free;
  end;
end;

procedure SplitHumanSegs(const APath: string; out ASep: string;
  out AParts: TArray<string>);
var
  Rest, Part: string;
  P: Integer;
begin
  if Pos(' > ', APath) > 0 then
    ASep := ' > '
  else
    ASep := '\';
  SetLength(AParts, 0);
  Rest := APath;
  while Rest <> '' do
  begin
    P := Pos(ASep, Rest);
    if P > 0 then
    begin
      Part := Copy(Rest, 1, P - 1);
      Delete(Rest, 1, P + Length(ASep) - 1);
    end
    else
    begin
      Part := Rest;
      Rest := '';
    end;
    if Part = '' then
      Continue;
    SetLength(AParts, Length(AParts) + 1);
    AParts[High(AParts)] := Part;
  end;
end;

function EllipsizeHuman(const APath: string; AWidth: Single): string;
var
  Sep: string;
  Parts: TArray<string>;
  N, I: Integer;
  Tail, Last: string;
begin
  if APath = '' then
    Exit('');
  if (AWidth < 12) or (MeasureOpLine(APath) <= AWidth) then
    Exit(APath);
  SplitHumanSegs(APath, Sep, Parts);
  if Length(Parts) = 0 then
    Exit(APath);
  for N := 0 to High(Parts) - 1 do
  begin
    Tail := '…';
    for I := N + 1 to High(Parts) do
      Tail := Tail + Sep + Parts[I];
    if MeasureOpLine(Tail) <= AWidth then
      Exit(Tail);
  end;
  Last := Parts[High(Parts)];
  while (Length(Last) > 1) and (MeasureOpLine('…' + Last) > AWidth) do
    Delete(Last, 1, 1);
  Result := '…' + Last;
end;

function FitLabeledPath(const AKey, AHuman: string; AWidth: Single): string;
var
  Prefix, Full: string;
  Room: Single;
begin
  Prefix := Lf(AKey, ['']);
  Full := Prefix + AHuman;
  if (AWidth < 24) or (MeasureOpLine(Full) <= AWidth) then
    Exit(Full);
  Room := AWidth - MeasureOpLine(Prefix);
  if Room < 24 then
    Room := AWidth;
  Result := Prefix + EllipsizeHuman(AHuman, Room);
end;

function JoinHumanPath(const AFolder, AName: string; AShell: Boolean): string;
begin
  if AName = '' then
    Exit(AFolder);
  if AFolder = '' then
    Exit(AName);
  if AShell or (Pos(' > ', AFolder) > 0) then
  begin
    if EndsText(' > ' + AName, AFolder) or EndsText(AName, AFolder) then
      Exit(AFolder);
    Exit(AFolder + ' > ' + AName);
  end;
  if SameText(ExtractFileName(ExcludeTrailingPathDelimiter(AFolder)), AName) then
    Exit(AFolder);
  if EndsText('\', AFolder) then
    Result := AFolder + AName
  else
    Result := AFolder + '\' + AName;
end;

function HumanDestPath(const P: TFileOpProgress; const AEngineDest: string): string;
var
  Raw, Tail, Real: string;
  Shell: Boolean;
begin
  Raw := P.DestPath;
  if Raw = '' then
    Raw := AEngineDest;
  Result := FriendlyFolderPath(Raw);
  if P.Kind = okDelete then
    Exit;
  Tail := ExtractFileName(ExcludeTrailingPathDelimiter(Raw));
  if not IsRawShellName(Tail) then
    Exit;
  Real := '';
  if P.SourcePath <> '' then
    Real := DisplayNameForPath(P.SourcePath);
  if (Real = '') or IsRawShellName(Real) or (Real = '?') or
     SameText(Real, L('drive.device')) then
    Real := P.FileName;
  if IsRawShellName(Real) or (Real = '?') or SameText(Real, L('drive.device')) then
    Real := '';
  Shell := IsVirtualShellPath(Raw) or IsPortableDevicePath(Raw) or
    IsDeviceNamespacePath(Raw) or (Pos(' > ', Result) > 0);
  Result := JoinHumanPath(Result, Real, Shell);
end;

function JobDetailText(J: TFileOpJob): string;
var
  NamePart, DestPart: string;
begin
  if J.Yielded or (J.State = jsQueued) then
  begin
    if Length(J.Vols) > 0 then
      Exit(L('op.wait') + '  ' + J.Vols[0]);
    Exit(L('op.wait'));
  end;
  if J.State = jsFailed then
  begin
    if J.ErrorMsg <> '' then
      Exit(J.ErrorMsg)
    else
      Exit(L('op.error'));
  end;
  if J.State = jsDone then
    Exit(L('op.done'));
  if J.State = jsCancelled then
    Exit(L('op.cancelled'));
  if J.State = jsNeedAnswer then
    Exit(L('op.needanswer'));
  if (J.State = jsBackground) and Assigned(J.Form) and
     Assigned(J.Form.FConfirm) and J.Form.FConfirm.Visible and not J.Form.FDeleteAsked then
    Exit(L('op.waitconfirm'));
  if (J.Progress.SourcePath <> '') and IsVirtualShellPath(J.Progress.SourcePath) then
    NamePart := DisplayNameForPath(J.Progress.SourcePath)
  else if J.Progress.FileName <> '' then
    NamePart := J.Progress.FileName
  else if Length(J.Sources) = 1 then
    NamePart := DisplayNameForPath(J.Sources[0])
  else
    NamePart := LCount(Length(J.Sources), 'op.files.one', 'op.files.few', 'op.files.many');
  DestPart := '';
  if J.Dest <> '' then
    DestPart := DisplayNameForPath(J.Dest);
  if DestPart <> '' then
    Result := NamePart + ' · ' + DestPart
  else
    Result := NamePart;
end;

function JobTitleText(J: TFileOpJob): string;
begin
  if J.Yielded or (J.State = jsQueued) then
    Result := L('op.queued')
  else
  case J.State of
    jsQueued: Result := L('op.queued');
    jsNeedAnswer: Result := L('op.needanswer');
    jsFailed: Result := L('op.error');
    jsDone: Result := L('op.done');
    jsCancelled: Result := L('op.cancelled');
  else
    Result := FileOpKindCaption(J.Kind);
  end;
end;

function JobRank(AState: TFileOpJobState): Integer;
begin
  case AState of
    jsNeedAnswer, jsFailed: Result := 0;
    jsRunning, jsPaused, jsBackground: Result := 1;
    jsQueued: Result := 2;
  else
    Result := 3;
  end;
end;

procedure HubOrdered(out AList: TArray<TFileOpJob>);
var
  I, J, N: Integer;
  Tmp: TFileOpJob;
begin
  SetLength(AList, 0);
  if GJobs = nil then
    Exit;
  N := GJobs.Count;
  SetLength(AList, N);
  for I := 0 to N - 1 do
    AList[I] := GJobs[I];
  for I := 1 to N - 1 do
  begin
    Tmp := AList[I];
    J := I;
    while (J > 0) and
      ((JobRank(AList[J - 1].State) > JobRank(Tmp.State)) or
       ((JobRank(AList[J - 1].State) = JobRank(Tmp.State)) and
        (AList[J - 1].Id > Tmp.Id))) do
    begin
      AList[J] := AList[J - 1];
      Dec(J);
    end;
    AList[J] := Tmp;
  end;
end;

function MakeView(J: TFileOpJob): TFileOpJobView;
var
  Indet: Boolean;
begin
  Result.Id := J.Id;
  Result.Kind := J.Kind;
  Result.State := J.State;
  Result.Title := JobTitleText(J);
  Result.Detail := JobDetailText(J);
  Result.IconText := FileOpKindIcon(J.Kind);
  Result.Percent := JobPercent(J.Progress, Indet);
  Result.Indeterminate := Indet and
    (J.State in [jsRunning, jsPaused, jsBackground, jsNeedAnswer]);
  Result.Danger := J.State in [jsNeedAnswer, jsFailed];
  if J.Yielded or (J.State = jsQueued) then
    Result.PercentText := L('op.wait')
  else if J.State = jsDone then
    Result.PercentText := ''
  else if J.State = jsFailed then
    Result.PercentText := ''
  else if Result.Indeterminate then
    Result.PercentText := '…'
  else
    Result.PercentText := Format('%d%%', [Result.Percent]);
end;

function FileOpKindIcon(AKind: TFileOpKind): string;
begin
  case AKind of
    okCopy: Result := '';
    okMove: Result := '';
    okDelete: Result := '';
    okArchive: Result := '';
  else
    Result := '';
  end;
end;

function JobShowsPill(J: TFileOpJob): Boolean;
begin
  { Пилюля только пока окно прогресса спрятано в фон.
    Успех в фоне ещё 2.5 с, ошибка в фоне — пока не закроют. }
  Result := Assigned(J) and
    ((J.State = jsBackground) or
     J.Yielded or
     (J.Confirmed and (J.State = jsQueued)) or
     ((J.State = jsDone) and (J.DoneAt > 0)) or
     ((J.State = jsFailed) and J.Background));
end;

procedure HubPillList(out AList: TArray<TFileOpJob>);
var
  All: TArray<TFileOpJob>;
  I, N: Integer;
begin
  HubOrdered(All);
  N := 0;
  SetLength(AList, Length(All));
  for I := 0 to High(All) do
    if JobShowsPill(All[I]) then
    begin
      AList[N] := All[I];
      Inc(N);
    end;
  SetLength(AList, N);
end;

function FileOpHubCount: Integer;
var
  List: TArray<TFileOpJob>;
begin
  HubPillList(List);
  Result := Length(List);
end;

function FileOpHubView(AIndex: Integer): TFileOpJobView;
var
  List: TArray<TFileOpJob>;
begin
  Result := Default(TFileOpJobView);
  HubPillList(List);
  if (AIndex < 0) or (AIndex > High(List)) then
    Exit;
  Result := MakeView(List[AIndex]);
end;

function FileOpHubSpin: Single;
begin
  Result := GHubSpin;
end;

function FileOpHubHasBackground(AKind: TFileOpKind): Boolean;
var
  I: Integer;
begin
  Result := False;
  if GJobs = nil then
    Exit;
  for I := 0 to GJobs.Count - 1 do
    if (GJobs[I].Kind = AKind) and (GJobs[I].State = jsBackground) then
      Exit(True);
end;

procedure FileOpHubPumpViews;
var
  I: Integer;
  J: TFileOpJob;
  P: TFileOpProgress;
begin
  if GJobs = nil then
    Exit;
  GHubSpin := GHubSpin + 28;
  if GHubSpin >= 360 then
    GHubSpin := GHubSpin - 360;
  for I := GJobs.Count - 1 downto 0 do
  begin
    J := GJobs[I];
    if (J.State = jsDone) and (J.DoneAt > 0) and
       ((Now - J.DoneAt) * SecsPerDay >= 2.5) then
    begin
      GJobs.Delete(I);
      Continue;
    end;
    if Assigned(J.Engine) and HubHoldsSlot(J) then
    begin
      P := J.Engine.GetProgress;
      J.Progress := P;
      if J.State = jsNeedAnswer then
        { окно с вопросом не перетираем }
      else if J.Background or (J.State = jsBackground) then
        J.State := jsBackground
      else if P.Phase = opPaused then
        J.State := jsPaused
      else if J.State in [jsRunning, jsPaused] then
        J.State := jsRunning;
    end;
  end;
end;

procedure FileOpHubRestore(AId: Integer);
var
  J: TFileOpJob;
  Phase: TFileOpPhase;
begin
  J := HubFind(AId);
  if (J = nil) or (J.Form = nil) then
    Exit;
  if J.Yielded or ((J.State = jsQueued) and J.Confirmed) then
  begin
    J.Form.WindowState := TWindowState.wsNormal;
    if not J.Form.Visible then
      J.Form.Show;
    J.Form.BringToFront;
    J.Form.Activate;
    J.Form.ApplyNativeChrome;
    HubTouch;
    Exit;
  end;
  if J.State = jsQueued then
    Exit;
  J.Background := False;
  J.Form.FBackground := False;
  if J.State = jsBackground then
  begin
    Phase := opRun;
    if Assigned(J.Engine) then
      Phase := J.Engine.GetProgress.Phase;
    if Phase = opPaused then
      J.State := jsPaused
    else if J.Form.FConflict.Visible then
      J.State := jsNeedAnswer
    else
      J.State := jsRunning;
  end;
  J.Form.WindowState := TWindowState.wsNormal;
  if not J.Form.Visible then
    J.Form.Show;
  J.Form.BringToFront;
  J.Form.Activate;
  J.Form.ApplyNativeChrome;
  HubTouch;
end;

procedure FileOpHubDismiss(AId: Integer);
var
  J: TFileOpJob;
  Frm: TFileOpProgressForm;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  if J.State = jsNeedAnswer then
  begin
    FileOpHubRestore(AId);
    Exit;
  end;
  if J.State = jsQueued then
  begin
    if Assigned(J.Form) and not (csDestroying in J.Form.ComponentState) then
    begin
      J.Form.Close;
      Exit;
    end;
    FireJobDone(J, False, L('op.cancelled'));
    GJobs.Remove(J);
    HubPromote;
    HubTouch;
    Exit;
  end;
  if J.State in [jsDone, jsFailed, jsCancelled] then
  begin
    Frm := J.Form;
    J.Form := nil;
    if Assigned(Frm) then
    begin
      J.Engine := nil;
      Frm.FJobId := 0;
    end;
    GJobs.Remove(J);
    if Assigned(Frm) and not (csDestroying in Frm.ComponentState) then
      Frm.Close;
    HubTouch;
    Exit;
  end;
  if Assigned(J.Form) then
    J.Form.CancelClick(nil)
  else if Assigned(J.Engine) then
    J.Engine.Cancel
  else
  begin
    FireJobDone(J, False, L('op.cancelled'));
    GJobs.Remove(J);
    HubPromote;
    HubTouch;
  end;
end;

procedure HubFinishJob(AId: Integer; ASuccess: Boolean; const AErr: string;
  AWasBg, ACloseForm: Boolean);
var
  J: TFileOpJob;
  Frm: TFileOpProgressForm;
  Drop: Boolean;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  J.ErrorMsg := AErr;
  J.Background := AWasBg;
  Drop := False;
  if ASuccess and AWasBg then
  begin
    J.State := jsDone;
    J.DoneAt := Now;
  end
  else if ASuccess or (AErr = L('op.cancelled')) then
  begin
    J.State := jsCancelled;
    Drop := True;
  end
  else
  begin
    J.State := jsFailed;
    J.DoneAt := 0;
  end;
  HubPromote;
  Frm := J.Form;
  if Drop then
  begin
    J.Form := nil;
    if Assigned(Frm) then
    begin
      J.Engine := nil;
      Frm.FJobId := 0;
    end;
    GJobs.Remove(J);
    J := nil;
  end
  else if ACloseForm and (J <> nil) then
  begin
    J.Form := nil;
    if Assigned(Frm) then
    begin
      J.Engine := nil;
      Frm.FJobId := 0;
    end;
  end;
  if ACloseForm and Assigned(Frm) and not (csDestroying in Frm.ComponentState) then
  begin
    Frm.Hide;
    Frm.Close;
  end;
  HubTouch;
end;

procedure HubMarkBackground(AId: Integer);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  J.Background := True;
  if J.State = jsQueued then
  begin
    HubTouch;
    Exit;
  end;
  if J.State <> jsNeedAnswer then
    J.State := jsBackground;
  HubTouch;
end;

procedure HubRaise(AId: Integer);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if J = nil then
    Exit;
  J.State := jsNeedAnswer;
  J.Background := False;
  if Assigned(J.Form) then
  begin
    J.Form.FBackground := False;
    J.Form.WindowState := TWindowState.wsNormal;
    if not J.Form.Visible then
      J.Form.Show;
    J.Form.BringToFront;
    J.Form.Activate;
    J.Form.ApplyNativeChrome;
  end;
  HubTouch;
end;

procedure HubAnswered(AId: Integer);
var
  J: TFileOpJob;
begin
  J := HubFind(AId);
  if (J = nil) or (J.State <> jsNeedAnswer) then
    Exit;
  if Assigned(J.Form) and J.Form.FBackground then
  begin
    J.Background := True;
    J.State := jsBackground;
  end
  else if Assigned(J.Engine) and (J.Engine.GetProgress.Phase = opPaused) then
  begin
    J.Background := False;
    J.State := jsPaused;
  end
  else
  begin
    J.Background := False;
    J.State := jsRunning;
  end;
  HubTouch;
end;

procedure DismissFileOpProgress;
var
  I: Integer;
  Forms: TList<TFileOpProgressForm>;
  Frm: TFileOpProgressForm;
begin
  if GJobs = nil then
    Exit;
  Forms := TList<TFileOpProgressForm>.Create;
  try
    for I := 0 to GJobs.Count - 1 do
      if GJobs[I].Form <> nil then
        Forms.Add(GJobs[I].Form);
    for I := 0 to Forms.Count - 1 do
    begin
      Frm := Forms[I];
      if (Frm = nil) or (csDestroying in Frm.ComponentState) then
        Continue;
      Frm.Hide;
      Frm.Close;
    end;
  finally
    Forms.Free;
  end;
end;

function RestoreVibeBackground(AKind: TFileOpKind): Boolean;
begin
  Result := False;
end;

function TFileOpProgressForm.TryRestore(AKind: TFileOpKind): Boolean;
begin
  Result := FBackground and Assigned(FEngine) and (FEngine.Kind = AKind) and
    not FFinished;
  if not Result then
    Exit;
  FBackground := False;
  WindowState := TWindowState.wsNormal;
  if not Visible then
    Show;
  BringToFront;
  Activate;
  ApplyNativeChrome;
end;

procedure RunVibeOperation(AKind: TFileOpKind; const ASources: TArray<string>;
  const ADest: string; AOnDone: TFileOpDoneProc; APermanent: Boolean;
  AOnItemDone: TFileOpItemDoneProc);
var
  J: TFileOpJob;
begin
  if Length(ASources) = 0 then
  begin
    if Assigned(AOnDone) then
      AOnDone(True, '');
    Exit;
  end;
  if GJobs = nil then
    GJobs := TObjectList<TFileOpJob>.Create(True);
  J := TFileOpJob.Create;
  J.Id := GNextId;
  Inc(GNextId);
  if GNextId < 1 then
    GNextId := 1;
  J.Kind := AKind;
  J.Sources := Copy(ASources);
  J.Dest := ADest;
  J.Permanent := APermanent;
  J.OnDone := AOnDone;
  J.OnItemDone := AOnItemDone;
  J.State := jsQueued;
  J.Background := False;
  HubFillVolumes(J);
  GJobs.Add(J);
  HubPresent(J);
  HubTouch;
end;

constructor TFileOpProgressForm.Create(AOwner: TComponent; AEngine: TFileOpEngine;
  AOnDone: TFileOpDoneProc; const AColors: TThemeColors);
begin
  inherited CreateNew(AOwner);
  FJobId := GBindJobId;
  FEngine := AEngine;
  if GBindJob <> nil then
  begin
    GBindJob.Form := Self;
    GBindJob.Engine := AEngine;
  end;
  FOnDone := AOnDone;
  FColors := AColors;
  BorderStyle := TFmxFormBorderStyle.Single;
  BorderIcons := [TBorderIcon.biSystemMenu];
  Caption := FileOpKindCaption(AEngine.Kind);
  Width := 780;
  Height := 460;
  Position := TFormPosition.Designed;
  FormStyle := TFormStyle.StayOnTop;
  FEngine.OnDone := EngineDone;
  FQuiet := GetFileOpMode = fomQuiet;
  FEngine.OnConflict :=
    procedure(const AInfo: TFileOpConflictInfo; AAnswer: TProc<TConflictChoice>)
    begin
      ShowConflict(AInfo, AAnswer);
    end;
  if FQuiet and (AEngine.Kind in [okCopy, okMove]) then
  begin
    AEngine.DeferConflicts := True;
    AEngine.OnBatchConflict :=
      function(const AItems: TArray<TConflictItem>;
        out AActions: TArray<TConflictAction>): Boolean
      var
        Own: TCommonCustomForm;
      begin
        Result := False;
        SetLength(AActions, 0);
        if Application.Terminated or (csDestroying in ComponentState) then
          Exit;
        if Visible then
          Own := Self
        else
          Own := Application.MainForm;
        if (Own <> nil) and (csDestroying in Own.ComponentState) then
          Exit;
        Result := ShowConflictDialog(Own, AItems, AActions);
      end;
  end;
  BuildUI;
  ApplyTheme(FColors);
  PlaceNearOwner;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 80;
  FTimer.OnTimer := Tick;
  FTimer.Enabled := True;
  if FQuiet then
    { Тихий режим — тот же прогресс, без вопроса «копировать?». Старт после Show. }
    FDeleteAsked := True
  else
    ShowConfirm(FEngine.GetProgress);
  FEngine.OnView :=
    procedure(ASnap: TFileOpProgress)
    begin
      if FConfDead then
        Exit;
      ApplySnap(ASnap);
    end;
  { Размер нужен ещё в вопросе, до кнопки «Копировать». }
  FEngine.ScanAsync;
end;

destructor TFileOpProgressForm.Destroy;
begin
  HubUnlinkForm(Self);
  if Assigned(FTimer) then
    FTimer.Enabled := False;
  FireDone(False, L('op.cancelled'));
  FConfDead := True;
  if Assigned(FConfPoll) then
    FConfPoll.Enabled := False;
  if Assigned(FEngine) then
  begin
    FEngine.OnDone := nil;
    FEngine.OnView := nil;
    FEngine.OnConflict := nil;
    FEngine.OnBatchConflict := nil;
    if Application.Terminated and FEngine.DetachWorker then
      FEngine := nil
    else
      FreeAndNil(FEngine);
  end;
  inherited;
end;

procedure TFileOpProgressForm.PlaceNearOwner;
var
  Own: TCommonCustomForm;
begin
  Own := nil;
  if Assigned(Owner) and (Owner is TCommonCustomForm) then
    Own := TCommonCustomForm(Owner)
  else if Assigned(Application.MainForm) then
    Own := Application.MainForm;
  if Own = nil then
  begin
    Position := TFormPosition.ScreenCenter;
    Exit;
  end;
  Left := Trunc(Own.Left + Max(20.0, (Own.Width - Width) / 2));
  Top := Trunc(Own.Top + Max(40.0, (Own.Height - Height) / 3));
  if FJobId > 0 then
  begin
    Left := Left + (FJobId mod 4) * 28;
    Top := Top + (FJobId mod 4) * 24;
  end;
end;

procedure TFileOpProgressForm.ApplyNativeChrome;
{$IFDEF MSWINDOWS}
var
  Wnd: HWND;
  Corner: Integer;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  ApplyNativeWindowChrome(FormToHWND(Self), FColors.IsDark);
  Wnd := FormToHWND(Self);
  if Wnd <> 0 then
  begin
    Corner := 2;
    DwmSetWindowAttribute(Wnd, 33, @Corner, SizeOf(Corner));
  end;
{$ENDIF}
end;

procedure TFileOpProgressForm.CreateHandle;
begin
  inherited;
  ApplyNativeChrome;
end;

procedure TFileOpProgressForm.BodyResize(Sender: TObject);
var
  Y, W: Single;

  procedure Row(ACtrl: TControl; AHeight, AGap: Single);
  begin
    if ACtrl = nil then
      Exit;
    ACtrl.Align := TAlignLayout.None;
    ACtrl.SetBounds(0, Y, W, AHeight);
    Y := Y + AHeight + AGap;
  end;

begin
  if not Assigned(FBody) then
    Exit;
  W := FBody.Width;
  if W < 8 then
    Exit;
  Y := 2;
  Row(FStats, 22, 8);
  Row(FPaths, 20, 2);
  Row(FToPath, 20, 10);
  Row(FCurLbl, 16, 4);
  Row(FFileTrack, 18, 10);
  Row(FAllLbl, 16, 4);
  Row(FTotalTrack, 18, 10);
  Row(FStatus, Max(88, FBody.Height - Y - 6), 0);
end;

procedure TFileOpProgressForm.DoShow;
begin
  inherited;
  ApplyNativeChrome;
  BodyResize(nil);
  if Assigned(FConfirm) and FConfirm.Visible then
    LayoutConfirm;
  if Assigned(FEngine) then
    SyncButtons(FEngine.GetProgress);
  SyncKeyFocus;
end;

procedure TFileOpProgressForm.BuildUI;
var
  Footer, Row: TLayout;
  Track: TRectangle;
  RI: Integer;

  function MkText(AParent: TFmxObject; ASize: Single; ABold: Boolean;
    AColor: TAlphaColor): TText;
  begin
    Result := TText.Create(Self);
    Result.Parent := AParent;
    Result.Align := TAlignLayout.Top;
    Result.HitTest := False;
    ApplyFluentText(Result, ASize, ABold);
    Result.TextSettings.FontColor := AColor;
    Result.TextSettings.HorzAlign := TTextAlign.Leading;
    Result.TextSettings.VertAlign := TTextAlign.Center;
    Result.TextSettings.WordWrap := False;
    Result.TextSettings.Trimming := TTextTrimming.Character;
    if AColor = FColors.SubTextColor then
      Result.Tag := 8
    else
      Result.Tag := 9;
  end;

  function MkTrack(AParent: TFmxObject; out AFill: TRectangle; out APct: TText): TRectangle;
  begin
    Result := TRectangle.Create(Self);
    Result.Parent := AParent;
    Result.Align := TAlignLayout.Top;
    Result.Height := 18;
    Result.XRadius := 9;
    Result.YRadius := 9;
    Result.Stroke.Kind := TBrushKind.None;
    Result.Fill.Color := FColors.ControlFill;
    Result.ClipChildren := True;
    Result.Tag := 4;
    AFill := TRectangle.Create(Self);
    AFill.Parent := Result;
    AFill.Align := TAlignLayout.None;
    AFill.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
    AFill.SetBounds(0, 0, 0, 18);
    AFill.Stroke.Kind := TBrushKind.None;
    AFill.Fill.Color := FColors.SelectionColor;
    AFill.XRadius := 9;
    AFill.YRadius := 9;
    AFill.Tag := 3;
    APct := TText.Create(Self);
    APct.Parent := Result;
    APct.Align := TAlignLayout.Client;
    APct.HitTest := False;
    ApplyFluentText(APct, 11, True);
    APct.TextSettings.FontColor := FColors.TextColor;
    APct.TextSettings.HorzAlign := TTextAlign.Center;
    APct.Tag := 9;
  end;

begin
  Fill.Kind := TBrushKind.Solid;
  Fill.Color := FColors.Background;

  FRoot := TRectangle.Create(Self);
  FRoot.Parent := Self;
  FRoot.Align := TAlignLayout.Client;

  FRoot.XRadius := 12;
  FRoot.YRadius := 12;
  FRoot.Stroke.Kind := TBrushKind.Solid;
  FRoot.Stroke.Color := FColors.CardStroke;
  FRoot.Fill.Color := FColors.CardBackground;


  FTitle := MkText(FRoot, 16, True, FColors.TextColor);
  FTitle.Height := 0;
  FTitle.Visible := False;

  FBody := TLayout.Create(Self);
  FBody.Parent := FRoot;
  FBody.Align := TAlignLayout.Client;
  FBody.OnResize := BodyResize;

  FStats := MkText(FBody, 12, False, FColors.TextColor);
  FStats.Text := '';
  FPaths := MkText(FBody, 12, False, FColors.SubTextColor);
  FPaths.Text := L('op.from');
  FPaths.HitTest := True;
  FPaths.ShowHint := True;
  FPaths.TextSettings.Trimming := TTextTrimming.None;
  FToPath := MkText(FBody, 12, False, FColors.SubTextColor);
  FToPath.Text := L('op.to');
  FToPath.HitTest := True;
  FToPath.ShowHint := True;
  FToPath.TextSettings.Trimming := TTextTrimming.None;
  FCurLbl := MkText(FBody, 11, False, FColors.SubTextColor);
  FCurLbl.Text := L('op.current');
  FFileTrack := MkTrack(FBody, FFileFill, FFilePct);
  FAllLbl := MkText(FBody, 11, False, FColors.SubTextColor);
  TrText(FAllLbl, 'op.all');
  FTotalTrack := MkTrack(FBody, FTotalFill, FTotalPct);
  FStatus := MkText(FBody, 12, False, FColors.SubTextColor);
  FStatus.Text := '';
  FStatus.TextSettings.WordWrap := True;
  FStatus.TextSettings.VertAlign := TTextAlign.Leading;
  FStatus.TextSettings.Trimming := TTextTrimming.None;
  FFileName := FCurLbl;

  FRoot.Margins.Rect := TRectF.Create(16, 14, 16, 12);
  FRoot.Padding.Rect := TRectF.Create(16, 12, 16, 12);

  Footer := TLayout.Create(Self);
  FFooter := Footer;
  Footer.Parent := FRoot;
  Footer.Align := TAlignLayout.Bottom;
  Footer.Height := 38;


  FBtnGo := CreateFluentButton(Self, Footer, '', L('op.go'), fbkStandard, 118, GoClick);
  FBtnGo.Align := TAlignLayout.Right;
  FBtnGo.Margins.Right := 8;

  FBtnCancel := CreateFluentButton(Self, Footer, '', L('op.cancel'), fbkStandard, 92, CancelClick);
  TrButton(FBtnCancel, 'op.cancel');
  FBtnCancel.Align := TAlignLayout.Right;
  FBtnCancel.Margins.Right := 8;


  FBtnBg := CreateFluentButton(Self, Footer, '', L('op.background'), fbkStandard, 140, BgClick);
  TrButton(FBtnBg, 'op.background');
  FBtnBg.Align := TAlignLayout.Right;

  FBtnSkip := CreateFluentButton(Self, Footer, '', L('op.skip'), fbkStandard, 110, SkipClick);
  TrButton(FBtnSkip, 'op.skip');
  FBtnSkip.Align := TAlignLayout.Right;
  FBtnSkip.Margins.Right := 8;
  FBtnPause := CreateFluentButton(Self, Footer, '', L('op.pause'), fbkStandard, 100, PauseClick);
  TrButton(FBtnPause, 'op.pause');
  FBtnPause.Align := TAlignLayout.Right;
  FBtnPause.Margins.Right := 8;

  FRuleCombo := TFluentComboBox.Create(Self);
  FRuleCombo.Parent := Footer;
  FRuleCombo.Align := TAlignLayout.Client;
  FRuleCombo.Margins.Rect := TRectF.Create(0, 4, 8, 4);
  FRuleCombo.DropListOnly := True;
  FRuleCombo.MaxVisible := 6;
  FRuleCombo.Visible := (not FQuiet) and (FEngine.Kind in [okCopy, okMove, okArchive]);
  if FRuleCombo.Visible then
  begin
    FRuleCombo.Items.Add(L('op.rule.ask'));
    FRuleCombo.Items.Add(L('op.rule.replace'));
    FRuleCombo.Items.Add(L('op.rule.skip'));
    FRuleCombo.Items.Add(L('op.rule.older'));
    FRuleCombo.Items.Add(L('op.rule.renamenew'));
    FRuleCombo.Items.Add(L('op.rule.renameold'));
    FRuleCombo.ItemIndex := 0;
    FRuleCombo.OnSelChange := RuleChanged;
  end;

  FConflict := TRectangle.Create(Self);
  FConflict.Parent := FRoot;
  FConflict.Align := TAlignLayout.Contents;
  FConflict.XRadius := 10;
  FConflict.YRadius := 10;
  FConflict.Fill.Color := ThemeAdjustAlpha(FColors.Background, $F0);
  FConflict.Stroke.Kind := TBrushKind.None;
  FConflict.Padding.Rect := TRectF.Create(16, 12, 16, 12);
  FConflict.Visible := False;
  FConflict.HitTest := True;

  FConfTitle := MkText(FConflict, 15, True, FColors.TextColor);
  FConfTitle.Height := 24;
  FConfTitle.Text := L('op.exists');

  FConfCards := TLayout.Create(Self);
  FConfCards.Parent := FConflict;
  FConfCards.Align := TAlignLayout.Client;
  FConfCards.Margins.Top := 6;
  FConfCards.Margins.Bottom := 4;

  BuildConflictCard(FConfCards, 'op.srcnew', FSrcCard, FSrcCap, FSrcNewer,
    FSrcImg, FSrcName, FSrcMeta);
  BuildConflictCard(FConfCards, 'op.dstexists', FDstCard, FDstCap, FDstNewer,
    FDstImg, FDstName, FDstMeta);
  FSrcCard.Align := TAlignLayout.Left;
  FSrcCard.Width := 340;
  FSrcCard.Margins.Right := 8;
  FDstCard.Align := TAlignLayout.Client;
  FDstCard.Margins.Left := 8;

  FConfPoll := TTimer.Create(Self);
  FConfPoll.Interval := 80;
  FConfPoll.Enabled := False;
  FConfPoll.OnTimer := ConfPollTick;

  Track := TRectangle.Create(Self);
  Track.Parent := FConflict;
  Track.Align := TAlignLayout.Bottom;
  Track.Height := 84;
  Track.Stroke.Kind := TBrushKind.None;
  Track.Fill.Color := TAlphaColors.Null;

  Row := TLayout.Create(Self);
  Row.Parent := Track;
  Row.Align := TAlignLayout.Top;
  Row.Height := 38;
  FBtnConfNewer := CreateFluentButton(Self, Row, '', L('op.newerbtn'), fbkStandard, 90, ConfClick);
  TrButton(FBtnConfNewer, 'op.newerbtn');
  FBtnConfNewer.Align := TAlignLayout.Right;
  FBtnConfNewer.Margins.Right := 6;
  FBtnConfNewer.Tag := 6;
  FBtnConfAuto := CreateFluentButton(Self, Row, '', L('op.autoname'), fbkStandard, 110, ConfClick);
  TrButton(FBtnConfAuto, 'op.autoname');
  FBtnConfAuto.Align := TAlignLayout.Right;
  FBtnConfAuto.Margins.Right := 6;
  FBtnConfAuto.Tag := 3;
  FBtnConfSkip := CreateFluentButton(Self, Row, '', L('op.skip'), fbkStandard, 110, ConfClick);
  TrButton(FBtnConfSkip, 'op.skip');
  FBtnConfSkip.Align := TAlignLayout.Right;
  FBtnConfSkip.Margins.Right := 6;
  FBtnConfSkip.Tag := 2;
  FBtnConfReplace := CreateFluentButton(Self, Row, '', L('op.replace'), fbkStandard, 100, ConfClick);
  TrButton(FBtnConfReplace, 'op.replace');
  FBtnConfReplace.Align := TAlignLayout.Right;
  FBtnConfReplace.Margins.Right := 6;
  FBtnConfReplace.Tag := 1;

  Row := TLayout.Create(Self);
  Row.Parent := Track;
  Row.Align := TAlignLayout.Top;
  Row.Height := 38;
  FBtnConfCancel := CreateFluentButton(Self, Row, '', L('op.cancel'), fbkStandard, 90, ConfClick);
  TrButton(FBtnConfCancel, 'op.cancel');
  FBtnConfCancel.Align := TAlignLayout.Right;
  FBtnConfSkipAll := CreateFluentButton(Self, Row, '', L('op.skipall'), fbkStandard, 130, ConfClick);
  TrButton(FBtnConfSkipAll, 'op.skipall');
  FBtnConfSkipAll.Align := TAlignLayout.Right;
  FBtnConfSkipAll.Margins.Right := 6;
  FBtnConfSkipAll.Tag := 5;
  FBtnConfAll := CreateFluentButton(Self, Row, '', L('op.replaceall'), fbkStandard, 130, ConfClick);
  TrButton(FBtnConfAll, 'op.replaceall');
  FBtnConfAll.Align := TAlignLayout.Right;
  FBtnConfAll.Margins.Right := 6;
  FBtnConfAll.Tag := 4;

  FConfirm := TRectangle.Create(Self);
  FConfirm.Parent := FRoot;
  FConfirm.Align := TAlignLayout.Contents;
  FConfirm.XRadius := 10;
  FConfirm.YRadius := 10;
  FConfirm.Fill.Color := FColors.Background;
  FConfirm.Stroke.Kind := TBrushKind.None;
  FConfirm.Padding.Rect := TRectF.Create(16, 16, 16, 16);
  FConfirm.Visible := False;
  FConfirm.HitTest := True;

  FConfBody := TLayout.Create(Self);
  FConfBody.Parent := FConfirm;
  FConfBody.Align := TAlignLayout.Client;
  FConfBody.HitTest := True;
  FConfBody.OnResize := ConfBodyResize;

  FConfIcon := TText.Create(Self);
  FConfIcon.Parent := FConfBody;
  FConfIcon.Align := TAlignLayout.None;
  FConfIcon.HitTest := False;
  FConfIcon.TextSettings.Font.Family := FluentIconFamily;
  FConfIcon.TextSettings.Font.Size := 32;
  FConfIcon.TextSettings.HorzAlign := TTextAlign.Center;
  FConfIcon.TextSettings.VertAlign := TTextAlign.Center;
  FConfIcon.TextSettings.FontColor := FColors.TextColor;
  FConfIcon.Tag := 9;

  FConfAskTitle := TText.Create(Self);
  FConfAskTitle.Parent := FConfBody;
  FConfAskTitle.Align := TAlignLayout.None;
  FConfAskTitle.HitTest := False;
  ApplyFluentText(FConfAskTitle, 16, True);
  FConfAskTitle.TextSettings.FontColor := FColors.TextColor;
  FConfAskTitle.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfAskTitle.TextSettings.VertAlign := TTextAlign.Center;
  FConfAskTitle.TextSettings.Trimming := TTextTrimming.Character;
  FConfAskTitle.Tag := 9;
  FConfAskTitle.Text := L('op.confirm');

  FArchCombo := TFluentComboBox.Create(Self);
  FArchCombo.Parent := FConfBody;
  FArchCombo.Align := TAlignLayout.None;
  FArchCombo.DropListOnly := True;
  FArchCombo.Visible := False;
  FArchCombo.OnSelChange := ArchKindChanged;
  FArchCombo.OnEscape := ConfirmNoClick;

  FConfFromCap := TText.Create(Self);
  FConfFromPath := TText.Create(Self);
  FConfToCap := TText.Create(Self);
  FConfToPath := TText.Create(Self);
  FConfFromCap.Parent := FConfBody;
  FConfFromPath.Parent := FConfBody;
  FConfToCap.Parent := FConfBody;
  FConfToPath.Parent := FConfBody;
  TrText(FConfFromCap, 'op.from');
  TrText(FConfToCap, 'op.to');
  FConfFromCap.Align := TAlignLayout.None;
  FConfFromPath.Align := TAlignLayout.None;
  FConfToCap.Align := TAlignLayout.None;
  FConfToPath.Align := TAlignLayout.None;
  FConfFromCap.HitTest := False;
  FConfFromPath.HitTest := False;
  FConfToCap.HitTest := False;
  FConfToPath.HitTest := False;
  ApplyFluentText(FConfFromCap, 12, False);
  ApplyFluentText(FConfFromPath, 12, False);
  ApplyFluentText(FConfToCap, 12, False);
  ApplyFluentText(FConfToPath, 12, False);
  FConfFromCap.TextSettings.FontColor := FColors.SubTextColor;
  FConfFromPath.TextSettings.FontColor := FColors.SubTextColor;
  FConfToCap.TextSettings.FontColor := FColors.SubTextColor;
  FConfToPath.TextSettings.FontColor := FColors.SubTextColor;
  FConfFromCap.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfFromPath.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfToCap.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfToPath.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfFromCap.TextSettings.VertAlign := TTextAlign.Center;
  FConfFromPath.TextSettings.VertAlign := TTextAlign.Center;
  FConfToCap.TextSettings.VertAlign := TTextAlign.Center;
  FConfToPath.TextSettings.VertAlign := TTextAlign.Center;
  FConfFromCap.TextSettings.Trimming := TTextTrimming.Character;
  FConfFromPath.TextSettings.Trimming := TTextTrimming.Character;
  FConfToCap.TextSettings.Trimming := TTextTrimming.Character;
  FConfToPath.TextSettings.Trimming := TTextTrimming.Character;
  FConfFromCap.Tag := 8;
  FConfFromPath.Tag := 8;
  FConfToCap.Tag := 8;
  FConfToPath.Tag := 8;

  for RI := 0 to 7 do
  begin
    FConfRowHost[RI] := TLayout.Create(Self);
    FConfRowHost[RI].Parent := FConfBody;
    FConfRowHost[RI].Align := TAlignLayout.None;
    FConfRowHost[RI].HitTest := False;
    FConfRowHost[RI].Visible := False;
    FConfRowIco[RI] := TImage.Create(Self);
    FConfRowIco[RI].Parent := FConfRowHost[RI];
    FConfRowIco[RI].Align := TAlignLayout.None;
    FConfRowIco[RI].HitTest := False;
    FConfRowIco[RI].SetBounds(0, 2, 18, 18);
    FConfRowIco[RI].WrapMode := TImageWrapMode.Fit;
    FConfRowName[RI] := TText.Create(Self);
    FConfRowName[RI].Parent := FConfRowHost[RI];
    FConfRowName[RI].Align := TAlignLayout.None;
    FConfRowName[RI].HitTest := False;
    FConfRowName[RI].SetBounds(26, 0, 200, 22);
    ApplyFluentText(FConfRowName[RI], 12, False);
    FConfRowName[RI].TextSettings.FontColor := FColors.SubTextColor;
    FConfRowName[RI].TextSettings.HorzAlign := TTextAlign.Leading;
    FConfRowName[RI].TextSettings.VertAlign := TTextAlign.Center;
    FConfRowName[RI].TextSettings.Trimming := TTextTrimming.Character;
    FConfRowName[RI].Tag := 8;
  end;

  FConfMore := TText.Create(Self);
  FConfMore.Parent := FConfBody;
  FConfMore.Align := TAlignLayout.None;
  FConfMore.HitTest := False;
  FConfMore.Visible := False;
  ApplyFluentText(FConfMore, 12, False);
  FConfMore.TextSettings.FontColor := FColors.SubTextColor;
  FConfMore.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfMore.Tag := 8;

  FConfAskText := TText.Create(Self);
  FConfAskText.Parent := FConfBody;
  FConfAskText.Align := TAlignLayout.None;
  FConfAskText.HitTest := False;
  ApplyFluentText(FConfAskText, 12, False);
  FConfAskText.TextSettings.FontColor := FColors.SubTextColor;
  FConfAskText.TextSettings.HorzAlign := TTextAlign.Leading;
  FConfAskText.TextSettings.VertAlign := TTextAlign.Center;
  FConfAskText.TextSettings.Trimming := TTextTrimming.Character;
  FConfAskText.Tag := 8;

  Track := TRectangle.Create(Self);
  Track.Parent := FConfBody;
  Track.Align := TAlignLayout.Bottom;
  Track.Height := 42;
  Track.Stroke.Kind := TBrushKind.None;
  Track.Fill.Color := TAlphaColors.Null;
  FConfirmDock := Track;
  FBtnConfirmYes := CreateFluentButton(Self, Track, '', L('op.go'), fbkStandard, 120, ConfirmYesClick);
  FBtnConfirmYes.Align := TAlignLayout.Right;
  FBtnConfirmYes.Margins.Right := 8;
  FBtnConfirmNo := CreateFluentButton(Self, Track, '', L('op.cancel'), fbkStandard, 100, ConfirmNoClick);
  TrButton(FBtnConfirmNo, 'op.cancel');
  FBtnConfirmNo.Align := TAlignLayout.Right;
  WireKeyButtons;
end;

procedure TFileOpProgressForm.PaintBars(const P: TFileOpProgress);
var
  FileR, TotR: Single;
  FileUnknown, SlideFile, SlideTot: Boolean;

  procedure DrawFill(AFill, ATrack: TRectangle; ARatio: Single; ASlide: Boolean);
  var
    TW, TH, BW, X: Single;
  begin
    if (AFill = nil) or (ATrack = nil) then
      Exit;
    TW := ATrack.Width;
    TH := ATrack.Height;
    if TH < 1 then
      TH := 18;
    if TW < 8 then
      Exit;
    if AFill.Align <> TAlignLayout.None then
    begin
      AFill.Align := TAlignLayout.None;
      AFill.Anchors := [TAnchorKind.akLeft, TAnchorKind.akTop];
    end;
    if ASlide then
    begin
      BW := TW * 0.34;
      X := FBarSweep * (TW + BW) - BW;
      AFill.SetBounds(X, 0, BW, TH);
    end
    else
      AFill.SetBounds(0, 0, Max(0, ARatio) * TW, TH);
  end;

begin
  FileUnknown := (P.FileBytesTotal <= 0) and DeviceOp(P) and
    (P.Phase in [opRun, opPaused]) and (P.FileName <> '');
  if P.FileBytesTotal > 0 then
    FileR := P.FileBytesDone / P.FileBytesTotal
  else
    FileR := 0;
  if TotalByFiles(P) then
    TotR := P.FilesDone / P.FilesTotal
  else if P.TotalBytesTotal > 0 then
    TotR := P.TotalBytesDone / P.TotalBytesTotal
  else if P.FilesTotal > 0 then
    TotR := P.FilesDone / P.FilesTotal
  else if P.FileBytesTotal > 0 then
    TotR := FileR
  else
    TotR := 0;
  if FileR < 0 then FileR := 0;
  if FileR > 1 then FileR := 1;
  if TotR < 0 then TotR := 0;
  if TotR > 1 then TotR := 1;
  { Нет знаменателя или удаление ещё не отметило ни одного файла:
    полоса едет, а не замирает на нуле. }
  SlideFile := (not FileUnknown) and (P.Phase = opRun) and (FileR <= 0) and
    (P.FileBytesTotal <= 0) and (P.FileName <> '');
  SlideTot := (P.Phase = opRun) and (TotR <= 0) and
    ((P.Kind = okDelete) or
     ((P.TotalBytesTotal <= 0) and (P.FilesTotal <= 0) and (P.FileBytesTotal <= 0)));
  if SlideFile or SlideTot then
  begin
    FBarSweep := FBarSweep + 0.08;
    if FBarSweep >= 1 then
      FBarSweep := FBarSweep - 1;
  end;
  if FileUnknown then
  begin
    if (FFileFill <> nil) and (FFileTrack <> nil) and (FFileTrack.Width >= 8) then
    begin
      FFileFill.Align := TAlignLayout.None;
      FFileFill.SetBounds(0, 0, 0, Max(1, FFileTrack.Height));
    end;
  end
  else
    DrawFill(FFileFill, FFileTrack, FileR, SlideFile);
  DrawFill(FTotalFill, FTotalTrack, TotR, SlideTot);
  if FileUnknown or SlideFile then
    FFilePct.Text := '…'
  else
    FFilePct.Text := Format('%d%%', [Round(FileR * 100)]);
  if SlideTot then
    FTotalPct.Text := '…'
  else
    FTotalPct.Text := Format('%d%%', [Round(TotR * 100)]);
end;

procedure TFileOpProgressForm.SyncButtons(const P: TFileOpProgress);
var
  Ready, Running, Paused: Boolean;
begin
  Ready := P.Phase = opReady;
  Running := P.Phase = opRun;
  Paused := P.Phase = opPaused;
  FBtnGo.Enabled := (not FArmedWait) and (Ready or Paused) and
    not (Assigned(FConfirm) and FConfirm.Visible);
  FBtnGo.HitTest := FBtnGo.Enabled;
  if FBtnGo.Enabled then FBtnGo.Opacity := 1 else FBtnGo.Opacity := 0.4;
  FBtnPause.Enabled := Running;
  FBtnPause.HitTest := Running;
  if Running then FBtnPause.Opacity := 1 else FBtnPause.Opacity := 0.4;
  FBtnSkip.Enabled := Running;
  FBtnSkip.HitTest := Running;
  if Running then FBtnSkip.Opacity := 1 else FBtnSkip.Opacity := 0.4;
  FBtnCancel.Enabled := not FFinished;
  if Assigned(FBtnBg) then
  begin
    FBtnBg.Enabled := (not FFinished) and (not FKeepOpen) and
      not (Assigned(FConflict) and FConflict.Visible);
    FBtnBg.HitTest := FBtnBg.Enabled;
    if FBtnBg.Enabled then
      FBtnBg.Opacity := 1
    else
      FBtnBg.Opacity := 0.4;
  end;
end;

procedure TFileOpProgressForm.Tick(Sender: TObject);
begin
  if (FEngine = nil) or FConfDead then
    Exit;
  ApplySnap(FEngine.GetProgress);
end;

procedure TFileOpProgressForm.ApplySnap(const P: TFileOpProgress);
var
  St, Human: string;
begin
  if FConfDead then
    Exit;
  if (not FFinished) and (not FKeepOpen) and (P.Phase = opReady) and
     (not FDeleteAsked) then
  begin
    if FBackground then
    begin
      FBackground := False;
      if not Visible then
        Show;
      BringToFront;
    end;
    ShowConfirm(P);
  end;
  Caption := FileOpKindCaption(P.Kind);
  if P.FileName <> '' then
  begin
    if P.SourcePath <> '' then
      FCurLbl.Text := Lf('op.currentfile', [DisplayNameForPath(P.SourcePath)])
    else
      FCurLbl.Text := Lf('op.currentfile', [P.FileName]);
  end
  else
    FCurLbl.Text := L('op.current');
  if P.SourcePath <> '' then
  begin
    Human := FriendlyFolderPath(P.SourcePath);
    FPaths.Hint := Lf('op.frompath', [Human]);
    FPaths.Text := FitLabeledPath('op.frompath', Human, FPaths.Width);
  end
  else
  begin
    FPaths.Hint := '';
    FPaths.Text := L('op.from');
  end;
  if (P.DestPath <> '') or (FEngine.Dest <> '') then
  begin
    Human := HumanDestPath(P, FEngine.Dest);
    FToPath.Hint := Lf('op.topath', [Human]);
    FToPath.Text := FitLabeledPath('op.topath', Human, FToPath.Width);
  end
  else
  begin
    FToPath.Hint := '';
    FToPath.Text := L('op.to');
  end;
  if Assigned(FConfirm) and FConfirm.Visible then
    ApplyConfirmBytes(P);
  St := P.Status;
  if SameText(St, FileOpKindCaption(P.Kind)) or
     SameText(St, L('op.scan')) or StartsText(L('op.prepare'), St) then
    St := '';
  FStatus.Text := St;
  FStats.Text := Lf('op.stats',
    [P.FilesDone, P.FilesTotal, FormatOpBytes(P.TotalBytesDone),
     FormatOpBytes(P.TotalBytesTotal), FormatOpSpeed(P.SpeedBps),
     FormatOpEta(P.RemainingSec)]);
  if P.Skipped > 0 then
    FStats.Text := FStats.Text + Lf('op.skipn', [P.Skipped]);
  if P.Unchanged > 0 then
    FStats.Text := FStats.Text + Lf('op.unchanged', [P.Unchanged]);
  if P.Errors > 0 then
    FStats.Text := FStats.Text + Lf('op.errorsn', [P.Errors]);
  if FArmedWait and (P.Phase in [opIdle, opPaused]) then
    FStatus.Text := L('op.queued');
  PaintBars(P);
  SyncButtons(P);
  if (P.Phase = opReady) and not FDeleteAsked and not FKeepOpen then
    ShowConfirm(P);
  if FKeepOpen then
  begin
    FBtnGo.Enabled := True;
    FBtnGo.HitTest := True;
    FBtnGo.Opacity := 1;
    FBtnGo.SetCaption(L('op.close'));
  end
  else
  begin
    FBtnGo.SetCaption(L('op.go'));
    if P.Phase in [opDone, opCancel, opFail] then
      FBtnGo.Enabled := False;
  end;
  SyncKeyFocus;
  if FJobId <> 0 then
    FileOpHubNote(FJobId, P);
  { Таймер и WM_PAINT не доходят, пока очередь забита живыми правками панели.
    Кадр рисуем сразу, из этого же вызова. }
  FlushPaint;
end;

procedure TFileOpProgressForm.FlushPaint;
{$IFDEF MSWINDOWS}
var
  Wnd: HWND;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  if Application.Terminated or FConfDead or (csDestroying in ComponentState) or
     not Visible then
    Exit;
  Wnd := FormToHWND(Self);
  if Wnd <> 0 then
    UpdateWindow(Wnd);
{$ENDIF}
end;

procedure TFileOpProgressForm.GoClick(Sender: TObject);
var
  P: TFileOpProgress;
begin
  if FKeepOpen then
  begin
    FileOpHubDismiss(FJobId);
    Exit;
  end;
  if FArmedWait then
  begin
    HubTryStart(FJobId);
    Exit;
  end;
  if FEngine = nil then
    Exit;
  if FConfirm.Visible then
  begin
    ConfirmYesClick(nil);
    Exit;
  end;
  P := FEngine.GetProgress;
  if P.Phase = opReady then
    FEngine.Start
  else if P.Phase = opPaused then
    FEngine.Resume;
end;

procedure TFileOpProgressForm.PauseClick(Sender: TObject);
begin
  if Assigned(FEngine) then
    FEngine.Pause;
end;

procedure TFileOpProgressForm.SkipClick(Sender: TObject);
begin
  if Assigned(FEngine) then
    FEngine.SkipCurrent;
end;

procedure TFileOpProgressForm.CancelClick(Sender: TObject);
var
  P: TFileOpProgress;
begin
  if FEngine = nil then
  begin
    Close;
    Exit;
  end;
  P := FEngine.GetProgress;
  FEngine.Cancel;
  if not (P.Phase in [opScan, opRun, opPaused]) then
    Close;
end;

procedure TFileOpProgressForm.BgClick(Sender: TObject);
var
  P: TFileOpProgress;
begin
  if FFinished or FKeepOpen then
    Exit;
  if Assigned(FConflict) and FConflict.Visible then
    Exit;
  if Assigned(FConfirm) and FConfirm.Visible then
  begin
    FDeleteAsked := True;
    HideDeleteConfirm;
    FBackground := True;
    HubArm(FJobId, True);
    Exit;
  end;
  if Assigned(FEngine) then
  begin
    P := FEngine.GetProgress;
    if (P.Phase = opReady) and FDeleteAsked then
      FEngine.Start;
  end;
  FBackground := True;
  HubMarkBackground(FJobId);
  Hide;
end;

procedure TFileOpProgressForm.BuildConflictCard(AParent: TFmxObject;
  const ACaption: string; out ACard: TRectangle; out ACap, ANewer: TText;
  out AImg: TImage; out AName, AMeta: TText);
var
  Head: TLayout;
begin
  ACard := TRectangle.Create(Self);
  ACard.Parent := AParent;
  ACard.XRadius := 10;
  ACard.YRadius := 10;
  ACard.Stroke.Kind := TBrushKind.Solid;
  ACard.Stroke.Thickness := 1;
  ACard.Stroke.Color := FColors.CardStroke;
  ACard.Fill.Kind := TBrushKind.Solid;
  ACard.Fill.Color := FColors.CardBackground;
  ACard.Padding.Rect := TRectF.Create(12, 8, 12, 8);

  Head := TLayout.Create(Self);
  Head.Parent := ACard;
  Head.Align := TAlignLayout.Top;
  Head.Height := 20;

  ACap := TText.Create(Self);
  ACap.Parent := Head;
  ACap.Align := TAlignLayout.Client;
  ACap.HitTest := False;
  ApplyFluentText(ACap, 12, True);
  ACap.TextSettings.FontColor := FColors.SubTextColor;
  ACap.TextSettings.HorzAlign := TTextAlign.Leading;
  TrText(ACap, ACaption);

  ANewer := TText.Create(Self);
  ANewer.Parent := Head;
  ANewer.Align := TAlignLayout.Right;
  ANewer.Width := 84;
  ANewer.HitTest := False;
  ApplyFluentText(ANewer, 11, True);
  ANewer.TextSettings.FontColor := FColors.SelectionColor;
  ANewer.TextSettings.HorzAlign := TTextAlign.Trailing;
  TrText(ANewer, 'op.newer');
  ANewer.Visible := False;

  AMeta := TText.Create(Self);
  AMeta.Parent := ACard;
  AMeta.Align := TAlignLayout.Top;
  AMeta.Height := 36;
  AMeta.HitTest := False;
  ApplyFluentText(AMeta, 11, False);
  AMeta.TextSettings.FontColor := FColors.SubTextColor;
  AMeta.TextSettings.HorzAlign := TTextAlign.Leading;
  AMeta.TextSettings.WordWrap := True;
  AMeta.Margins.Top := 20;


  AImg := TImage.Create(Self);
  AImg.Parent := ACard;
  AImg.Align := TAlignLayout.Top;
  AImg.Height := 88;
  AImg.Margins.Top := 6;
  AImg.Margins.Bottom := 4;
  AImg.WrapMode := TImageWrapMode.Fit;
  AImg.HitTest := False;

  AName := TText.Create(Self);
  AName.Parent := ACard;
  AName.Align := TAlignLayout.Top;
  AName.Height := 22;
  AName.HitTest := False;
  ApplyFluentText(AName, 13, True);
  AName.TextSettings.FontColor := FColors.TextColor;
  AName.TextSettings.HorzAlign := TTextAlign.Leading;
  AName.TextSettings.Trimming := TTextTrimming.Character;
  AName.TextSettings.WordWrap := False;

  AImg.Margins.Rect := TRectF.Create(0, 40, 0, 4);
end;

procedure TFileOpProgressForm.SetConfFallbackIcon(const APath: string;
  AIsDir: Boolean; AImg: TImage);
var
  Key: string;
  Bmp: FMX.Graphics.TBitmap;
begin
  if AImg = nil then
    Exit;
  Bmp := nil;
  if AIsDir then
    Key := '#dir'
  else
    Key := ExtractFileExt(APath);
  GetTypeIconBitmap(Key, AIsDir, Bmp);
  try
    if Assigned(Bmp) then
      AImg.Bitmap.Assign(Bmp)
    else
      AImg.Bitmap.Assign(nil);
  finally
    Bmp.Free;
  end;
end;

procedure TFileOpProgressForm.LoadConfThumb(const APath: string; AIsDir: Boolean;
  AImg: TImage);
var
  Cached: FMX.Graphics.TBitmap;
  Path: string;
  Img: TImage;
  Gen: Integer;
begin
  SetConfFallbackIcon(APath, AIsDir, AImg);
  if (APath = '') or AIsDir or (GlobalThumbCache = nil) or (AImg = nil) then
    Exit;
  if GlobalThumbCache.TryGet(APath, Cached) and Assigned(Cached) then
  begin
    AImg.Bitmap.Assign(Cached);
    Exit;
  end;
  Path := APath;
  Img := AImg;
  Gen := FConfGen;
  GlobalThumbCache.RequestAsync(APath, 128,
    procedure(const AReadyPath: string; ABitmap: FMX.Graphics.TBitmap)
    begin
      if FConfDead or (Gen <> FConfGen) then
        Exit;
      if Assigned(ABitmap) and SameText(AReadyPath, Path) and Assigned(Img) then
        Img.Bitmap.Assign(ABitmap);
    end);
  if Assigned(FConfPoll) then
  begin
    FConfPoll.Tag := 0;
    FConfPoll.Enabled := True;
  end;
end;

procedure TFileOpProgressForm.ConfPollTick(Sender: TObject);
var
  Bmp: FMX.Graphics.TBitmap;
  Src, Dst: string;
begin
  if FConfDead or not FConflict.Visible then
  begin
    FConfPoll.Enabled := False;
    Exit;
  end;
  FConfPoll.Tag := FConfPoll.Tag + 1;
  if GlobalThumbCache <> nil then
  begin
    Src := '';
    Dst := '';
    if Assigned(FSrcName) then
      Src := string(FSrcName.TagString);
    if Assigned(FDstName) then
      Dst := string(FDstName.TagString);
    if (Src <> '') and GlobalThumbCache.TryGet(Src, Bmp) and Assigned(Bmp) then
      FSrcImg.Bitmap.Assign(Bmp);
    if (Dst <> '') and GlobalThumbCache.TryGet(Dst, Bmp) and Assigned(Bmp) then
      FDstImg.Bitmap.Assign(Bmp);
  end;
  if FConfPoll.Tag >= 15 then
    FConfPoll.Enabled := False;
end;

procedure TFileOpProgressForm.ShowConflict(const AInfo: TFileOpConflictInfo;
  AAnswer: TProc<TConflictChoice>);
var
  Same, Clash, SrcDir, DstDir: Boolean;
  SrcNewer, DstNewer: Boolean;
  Meta: string;
begin
  FAnswer := AAnswer;
  Inc(FConfGen);
  Clash := AInfo.TypeClash;
  if Clash then
    FConfTitle.Text := L('op.clash')
  else
    FConfTitle.Text := L('op.exists');

  SrcDir := TDirectory.Exists(AInfo.Source) and not TFile.Exists(AInfo.Source);
  DstDir := TDirectory.Exists(AInfo.Dest) and not TFile.Exists(AInfo.Dest);

  FSrcName.Text := DisplayNameForPath(AInfo.Source);
  FDstName.Text := DisplayNameForPath(AInfo.Dest);
  FSrcName.TagString := AInfo.Source;
  FDstName.TagString := AInfo.Dest;

  Meta := '';
  if AInfo.SrcSize > 0 then
    Meta := FormatOpBytes(AInfo.SrcSize);
  if AInfo.SrcTime > 0 then
  begin
    if Meta <> '' then
      Meta := Meta + '  ·  ';
    Meta := Meta + FormatDateTime('dd.mm.yyyy HH:nn', AInfo.SrcTime);
  end;
  if Meta = '' then
    Meta := '—';
  FSrcMeta.Text := Meta;

  Meta := '';
  if AInfo.DstSize > 0 then
    Meta := FormatOpBytes(AInfo.DstSize);
  if AInfo.DstTime > 0 then
  begin
    if Meta <> '' then
      Meta := Meta + '  ·  ';
    Meta := Meta + FormatDateTime('dd.mm.yyyy HH:nn', AInfo.DstTime);
  end;
  Same := (not Clash) and (AInfo.SrcSize = AInfo.DstSize) and (AInfo.SrcSize >= 0) and
    (Abs(AInfo.SrcTime - AInfo.DstTime) <= 2 / SecsPerDay);
  if Same then
  begin
    if Meta <> '' then
      Meta := Meta + sLineBreak;
    Meta := Meta + L('op.samefile');
  end;
  if Meta = '' then
    Meta := '—';
  FDstMeta.Text := Meta;

  SrcNewer := (not Clash) and (AInfo.SrcTime > 0) and (AInfo.DstTime > 0) and
    (AInfo.SrcTime > AInfo.DstTime);
  DstNewer := (not Clash) and (AInfo.SrcTime > 0) and (AInfo.DstTime > 0) and
    (AInfo.DstTime > AInfo.SrcTime);
  FSrcNewer.Visible := SrcNewer;
  FDstNewer.Visible := DstNewer;
  if SrcNewer then
  begin
    FSrcCard.Stroke.Color := FColors.SelectionColor;
    FSrcCard.Stroke.Thickness := 2;
  end
  else
  begin
    FSrcCard.Stroke.Color := FColors.CardStroke;
    FSrcCard.Stroke.Thickness := 1;
  end;
  if DstNewer then
  begin
    FDstCard.Stroke.Color := FColors.SelectionColor;
    FDstCard.Stroke.Thickness := 2;
  end
  else
  begin
    FDstCard.Stroke.Color := FColors.CardStroke;
    FDstCard.Stroke.Thickness := 1;
  end;

  LoadConfThumb(AInfo.Source, SrcDir, FSrcImg);
  LoadConfThumb(AInfo.Dest, DstDir, FDstImg);

  if Assigned(FBtnConfReplace) then
    FBtnConfReplace.Visible := not Clash;
  if Assigned(FBtnConfAll) then
    FBtnConfAll.Visible := not Clash;
  if Assigned(FBtnConfNewer) then
    FBtnConfNewer.Visible := not Clash;
  FConflict.Visible := True;
  FConflict.BringToFront;
  SyncKeyFocus;
  if Assigned(FBtnBg) then
  begin
    FBtnBg.Enabled := False;
    FBtnBg.HitTest := False;
    FBtnBg.Opacity := 0.4;
  end;
  HubRaise(FJobId);
end;

procedure TFileOpProgressForm.HideConflict;
begin
  if Assigned(FConfPoll) then
    FConfPoll.Enabled := False;
  Inc(FConfGen);
  FConflict.Visible := False;
  FAnswer := nil;
  if Assigned(FSrcImg) then
    FSrcImg.Bitmap.Assign(nil);
  if Assigned(FDstImg) then
    FDstImg.Bitmap.Assign(nil);
  if Assigned(FBtnBg) and not FFinished and not FKeepOpen then
  begin
    FBtnBg.Enabled := True;
    FBtnBg.HitTest := True;
    FBtnBg.Opacity := 1;
  end;
  SyncKeyFocus;
  HubAnswered(FJobId);
end;

function RuObjects(N: Integer): string;
begin
  if N < 0 then
    N := 0;
  Result := LCount(N, 'op.obj.one', 'op.obj.few', 'op.obj.many');
end;

function ArchiveStem(const APath: string): string;
var
  L: string;
begin
  L := APath;
  if EndsText('.tar.gz', L) then
    Exit(Copy(L, 1, Length(L) - 7));
  if EndsText('.tgz', L) or EndsText('.zip', L) or EndsText('.7z', L) or
     EndsText('.tar', L) or EndsText('.gz', L) then
    Exit(Copy(L, 1, Length(L) - Length(ExtractFileExt(L))));
  Result := ChangeFileExt(L, '');
end;

function ArchiveExtOf(AKind: TArchiveKind): string;
begin
  case AKind of
    akSevenZ: Result := '.7z';
    akTar: Result := '.tar';
    akTgz: Result := '.tgz';
  else
    Result := '.zip';
  end;
end;

function CommonSourceDir(AEngine: TFileOpEngine): string;
var
  I: Integer;
  D: string;
begin
  Result := '';
  if (AEngine = nil) or (AEngine.SourceCount = 0) then
    Exit;
  Result := ExcludeTrailingPathDelimiter(
    ExtractFilePath(ExcludeTrailingPathDelimiter(AEngine.SourcePath(0))));
  for I := 1 to AEngine.SourceCount - 1 do
  begin
    D := ExcludeTrailingPathDelimiter(
      ExtractFilePath(ExcludeTrailingPathDelimiter(AEngine.SourcePath(I))));
    if not SameText(D, Result) then
      Exit(L('op.multidir'));
  end;
end;

procedure TFileOpProgressForm.LayoutConfirm;
var
  W, Y, Limit: Single;
  I, Hidden: Integer;
begin
  if not Assigned(FConfBody) then
    Exit;
  W := FConfBody.Width;
  if W < 80 then
    Exit;
  FConfIcon.SetBounds(0, 2, 48, 48);
  if Assigned(FArchCombo) and FArchCombo.Visible then
  begin
    FArchCombo.SetBounds(W - 188, 8, 188, 32);
    FConfAskTitle.SetBounds(58, 8, Max(80, W - 58 - 200), 36);
  end
  else
    FConfAskTitle.SetBounds(58, 8, Max(80, W - 66), 36);
  Y := 58;
  FConfFromCap.SetBounds(8, Y, 56, 20);
  FConfFromPath.SetBounds(68, Y, Max(40, W - 68), 20);
  Y := Y + 22;
  if FConfToCap.Visible then
  begin
    FConfToCap.SetBounds(8, Y, 56, 20);
    FConfToPath.SetBounds(68, Y, Max(40, W - 68), 20);
    Y := Y + 22;
  end;
  Y := Y + 10;
  Limit := FConfBody.Height - 42 - 28;
  if Limit < Y + 24 then
    Limit := Y + 24;
  Hidden := 0;
  for I := 0 to 7 do
    if Assigned(FConfRowHost[I]) and (FConfRowName[I].Text <> '') then
    begin
      if Y + 24 <= Limit - 20 then
      begin
        FConfRowHost[I].Visible := True;
        FConfRowHost[I].SetBounds(40, Y, Max(40, W - 40), 24);
        if Assigned(FConfRowIco[I]) then
          FConfRowIco[I].SetBounds(0, 3, 18, 18);
        FConfRowName[I].SetBounds(26, 0, Max(40, W - 40 - 26), 24);
        Y := Y + 24;
      end
      else
      begin
        FConfRowHost[I].Visible := False;
        Inc(Hidden);
      end;
    end
    else if Assigned(FConfRowHost[I]) then
      FConfRowHost[I].Visible := False;
  if Assigned(FConfMore) then
  begin
    Hidden := Hidden + FConfExtra;
    FConfMore.Visible := Hidden > 0;
    if Hidden > 0 then
    begin
      FConfMore.Text := Lf('op.more', [Hidden]);
      FConfMore.SetBounds(66, Y, Max(40, W - 66), 20);
    end;
  end;
  if Assigned(FConfAskText) then
    FConfAskText.SetBounds(8, FConfBody.Height - 42 - 24, Max(40, W - 8), 20);
end;

procedure TFileOpProgressForm.ConfBodyResize(Sender: TObject);
begin
  LayoutConfirm;
end;

procedure TFileOpProgressForm.ArchKindChanged(Sender: TObject);
var
  K: TArchiveKind;
begin
  if FArchLock or (FEngine = nil) or not Assigned(FArchCombo) then
    Exit;
  if (FArchCombo.ItemIndex < 0) or (FArchCombo.ItemIndex >= FArchKindCount) then
    Exit;
  K := TArchiveKind(FArchKinds[FArchCombo.ItemIndex]);
  if FArchStem = '' then
    FArchStem := ArchiveStem(FEngine.Dest);
  FEngine.SetDest(FArchStem + ArchiveExtOf(K));
  if Assigned(FConfToPath) then
    FConfToPath.Text := FriendlyFolderPath(FEngine.Dest);
end;

procedure TFileOpProgressForm.ApplyConfirmBytes(const P: TFileOpProgress);
begin
  if not Assigned(FConfAskText) or (FConfAskBase = '') then
    Exit;
  if P.MeasuredBytes > 0 then
    FConfAskText.Text := FConfAskBase + '  ·  ' + FormatOpBytes(P.MeasuredBytes)
  else
    FConfAskText.Text := FConfAskBase;
end;

procedure TFileOpProgressForm.ShowConfirm(const P: TFileOpProgress);
var
  N, Shown, I: Integer;
  Verb, YesCap: string;
  YesW: Single;
  Path, FromDir: string;
  IsDir: Boolean;
  Cur: TArchiveKind;

  procedure AddArch(AKind: TArchiveKind; const ACaption: string);
  begin
    if FArchKindCount > High(FArchKinds) then
      Exit;
    FArchKinds[FArchKindCount] := Ord(AKind);
    Inc(FArchKindCount);
    FArchCombo.Items.Add(ACaption);
  end;

begin
  if not Assigned(FConfirm) or FConfirm.Visible or FDeleteAsked or FKeepOpen then
    Exit;
  if FEngine = nil then
    Exit;
  N := FEngine.SourceCount;
  if N <= 0 then
    N := P.FilesTotal;
  if N <= 0 then
    N := 1;
  FConfIcon.Text := FileOpKindIcon(P.Kind);
  FConfToCap.Visible := P.Kind <> okDelete;
  FConfToPath.Visible := P.Kind <> okDelete;
  case P.Kind of
    okDelete:
      begin
        if FEngine.Permanent then
        begin
          Verb := Lf('op.ask.delperm', [RuObjects(N)]);
          FConfAskText.Text := L('op.note.delperm');
        end
        else
        begin
          Verb := Lf('op.ask.delbin', [RuObjects(N)]);
          FConfAskText.Text := L('op.note.delbin');
        end;
        YesCap := L('op.yes.delete');
        YesW := 110;
      end;
    okMove:
      begin
        Verb := Lf('op.ask.move', [RuObjects(N)]);
        FConfAskText.Text := L('op.note.ready');
        YesCap := L('op.yes.move');
        YesW := 130;
      end;
    okArchive:
      begin
        Verb := Lf('op.ask.arch', [RuObjects(N)]);
        FConfAskText.Text := L('op.note.ready');
        YesCap := L('op.go');
        YesW := 120;
      end;
  else
    Verb := Lf('op.ask.copy', [RuObjects(N)]);
    FConfAskText.Text := L('op.note.ready');
    YesCap := L('op.yes.copy');
    YesW := 120;
  end;
  FConfAskBase := FConfAskText.Text;
  ApplyConfirmBytes(P);
  FConfAskTitle.Text := Verb;
  FromDir := CommonSourceDir(FEngine);
  if FromDir = '' then
    FromDir := P.SourcePath;
  FConfFromPath.Text := FriendlyFolderPath(FromDir);
  FConfToPath.Text := FriendlyFolderPath(FEngine.Dest);
  Shown := 0;
  for I := 0 to 7 do
  begin
    if I < FEngine.SourceCount then
    begin
      Path := FEngine.SourcePath(I);
      IsDir := TDirectory.Exists(Path);
      FConfRowName[I].Text := DisplayNameForPath(Path);
      SetConfFallbackIcon(Path, IsDir, FConfRowIco[I]);
      FConfRowHost[I].Visible := True;
      Inc(Shown);
    end
    else
    begin
      FConfRowName[I].Text := '';
      if Assigned(FConfRowIco[I]) then
        FConfRowIco[I].Bitmap.Assign(nil);
      FConfRowHost[I].Visible := False;
    end;
  end;
  FConfExtra := FEngine.SourceCount - Shown;
  if FConfExtra < 0 then
    FConfExtra := 0;
  if Assigned(FBtnConfirmYes) then
  begin
    FBtnConfirmYes.SetCaption(YesCap);
    FBtnConfirmYes.Width := YesW;
  end;
  FArchCombo.Visible := P.Kind = okArchive;
  if P.Kind = okArchive then
  begin
    FArchLock := True;
    try
      FArchKindCount := 0;
      FArchCombo.Items.Clear;
      AddArch(akZip, 'ZIP');
      if SevenZipAvailable then
        AddArch(akSevenZ, '7Z');
      AddArch(akTar, 'TAR');
      AddArch(akTgz, 'TAR.GZ');
      FArchStem := ArchiveStem(FEngine.Dest);
      Cur := DetectArchiveKind(FEngine.Dest);
      FArchCombo.ItemIndex := 0;
      for I := 0 to FArchKindCount - 1 do
        if FArchKinds[I] = Ord(Cur) then
        begin
          FArchCombo.ItemIndex := I;
          Break;
        end;
      if (FArchCombo.ItemIndex >= 0) and
         (FArchKinds[FArchCombo.ItemIndex] <> Ord(Cur)) then
        FEngine.SetDest(FArchStem + ArchiveExtOf(TArchiveKind(FArchKinds[FArchCombo.ItemIndex])));
      FConfToPath.Text := FriendlyFolderPath(FEngine.Dest);
    finally
      FArchLock := False;
    end;
  end;
  FConfirm.Visible := True;
  FConfirm.BringToFront;
  PlaceRuleCombo(True);
  LayoutConfirm;
  SyncKeyFocus;
end;

procedure TFileOpProgressForm.HideDeleteConfirm;
begin
  PlaceRuleCombo(False);
  FConfirm.Visible := False;
end;

procedure TFileOpProgressForm.PlaceRuleCombo(AOnConfirm: Boolean);
begin
  if (FRuleCombo = nil) or (not FRuleCombo.Visible) then
    Exit;
  if AOnConfirm and (FConfirmDock <> nil) then
  begin
    FRuleCombo.Parent := FConfirmDock;
    FRuleCombo.Margins.Rect := TRectF.Create(0, 5, 8, 5);
  end
  else if FFooter <> nil then
  begin
    FRuleCombo.Parent := FFooter;
    FRuleCombo.Margins.Rect := TRectF.Create(0, 4, 8, 4);
  end;
  FRuleCombo.Align := TAlignLayout.Client;
end;

procedure TFileOpProgressForm.RuleChanged(Sender: TObject);
begin
  if (FEngine = nil) or (FRuleCombo = nil) then
    Exit;
  if (FRuleCombo.ItemIndex < Ord(Low(TOpConflictRule))) or
     (FRuleCombo.ItemIndex > Ord(High(TOpConflictRule))) then
    Exit;
  FEngine.ConflictRule := TOpConflictRule(FRuleCombo.ItemIndex);
end;

procedure TFileOpProgressForm.ConfirmYesClick(Sender: TObject);
begin
  FDeleteAsked := True;
  HideDeleteConfirm;
  HubArm(FJobId, False);
  if Assigned(FEngine) and not FConfDead then
    ApplySnap(FEngine.GetProgress)
  else
    SyncKeyFocus;
end;

procedure TFileOpProgressForm.ConfirmNoClick(Sender: TObject);
begin
  FDeleteAsked := True;
  HideDeleteConfirm;
  Close;
end;

procedure TFileOpProgressForm.ConfClick(Sender: TObject);
var
  Choice: TConflictChoice;
  Tag: Integer;
begin
  Tag := 0;
  if Sender is TFmxObject then
    Tag := TFmxObject(Sender).Tag;
  case Tag of
    1: Choice := ccOverwrite;
    2: Choice := ccSkip;
    3: Choice := ccAutoRename;
    4: Choice := ccOverwriteAll;
    5: Choice := ccSkipAll;
    6: Choice := ccOverwriteOlder;
  else
    Choice := ccCancel;
  end;
  if Assigned(FAnswer) then
    FAnswer(Choice);
  HideConflict;
end;

procedure TFileOpProgressForm.FireDone(Success: Boolean; const ErrorMsg: string);
var
  Cb: TFileOpDoneProc;
begin
  Cb := FOnDone;
  FOnDone := nil;
  if Assigned(Cb) then
    Cb(Success, ErrorMsg);
end;

procedure TFileOpProgressForm.ThemeTree(AObj: TFmxObject; const AColors: TThemeColors);
var
  I: Integer;
  Ch: TFmxObject;
begin
  if AObj = nil then
    Exit;
  if AObj is TFluentButton then
    TFluentButton(AObj).ApplyTheme(AColors)
  else if (AObj is TRectangle) and (TRectangle(AObj).Tag = 3) then
    TRectangle(AObj).Fill.Color := AColors.SelectionColor
  else if (AObj is TRectangle) and (TRectangle(AObj).Tag = 4) then
    TRectangle(AObj).Fill.Color := AColors.ControlFill
  else if AObj is TText then
  begin
    if TText(AObj).Tag = 8 then
      TText(AObj).TextSettings.FontColor := AColors.SubTextColor
    else if TText(AObj).Tag = 9 then
      TText(AObj).TextSettings.FontColor := AColors.TextColor;
  end;
  for I := 0 to AObj.ChildrenCount - 1 do
  begin
    Ch := AObj.Children[I];
    ThemeTree(Ch, AColors);
  end;
end;

procedure TFileOpProgressForm.ApplyTheme(const AColors: TThemeColors);
begin
  FColors := AColors;
  Fill.Kind := TBrushKind.Solid;
  Fill.Color := AColors.Background;
  if Assigned(FRoot) then
  begin
    FRoot.Fill.Color := AColors.CardBackground;
    FRoot.Stroke.Color := AColors.CardStroke;
  end;
  if Assigned(FConflict) then
    FConflict.Fill.Color := ThemeAdjustAlpha(AColors.Background, $F0);
  if Assigned(FSrcCard) then
  begin
    FSrcCard.Fill.Color := AColors.CardBackground;
    FSrcCard.Stroke.Color := AColors.CardStroke;
  end;
  if Assigned(FDstCard) then
  begin
    FDstCard.Fill.Color := AColors.CardBackground;
    FDstCard.Stroke.Color := AColors.CardStroke;
  end;
  if Assigned(FConfirm) then
    FConfirm.Fill.Color := AColors.Background;
  if Assigned(FArchCombo) then
    FArchCombo.ApplyTheme(AColors);
  if Assigned(FRuleCombo) then
    FRuleCombo.ApplyTheme(AColors);
  ApplyNativeChrome;
  ThemeTree(FRoot, AColors);




end;

procedure TFileOpProgressForm.EngineDone(Success: Boolean; const ErrorMsg: string);
var
  Bg, CloseIt: Boolean;
begin
  if FFinished then
    Exit;
  FFinished := True;
  Bg := FBackground;
  FireDone(Success, ErrorMsg);
  if Assigned(FTimer) then
    FTimer.Enabled := False;
  CloseIt := True;
  if (not Success) and (ErrorMsg <> '') and (ErrorMsg <> L('op.cancelled')) then
  begin
    CloseIt := False;
    FKeepOpen := True;
    if not Bg then
      FStatus.Text := ErrorMsg;
    FBtnGo.SetCaption(L('op.close'));
    FBtnGo.Enabled := True;
    FBtnGo.HitTest := True;
    FBtnGo.Opacity := 1;
    FBtnPause.Enabled := False;
    FBtnSkip.Enabled := False;
    if Assigned(FBtnBg) then
    begin
      FBtnBg.Enabled := False;
      FBtnBg.HitTest := False;
      FBtnBg.Opacity := 0.4;
    end;
    if Bg then
      Hide;
  end;
  SyncKeyFocus;
  HubFinishJob(FJobId, Success, ErrorMsg, Bg, CloseIt);
end;

procedure TFileOpProgressForm.DoClose(var CloseAction: TCloseAction);
begin
  if not FFinished then
  begin
    FFinished := True;
    if Assigned(FEngine) then
    begin
      FEngine.OnDone := nil;
      FEngine.Cancel;
    end;
    FireDone(False, L('op.cancelled'));
    HubFinishJob(FJobId, False, L('op.cancelled'), FBackground, False);
  end;
  CloseAction := TCloseAction.caFree;
  inherited;
end;

procedure TFileOpProgressForm.ArmClick(Sender: TObject);
begin
  if (Sender is TFluentButton) and FluentButtonLive(TFluentButton(Sender)) then
    SetKeyBtn(TFluentButton(Sender));
end;

procedure TFileOpProgressForm.WireKeyButtons;
  procedure Arm(AButton: TFluentButton);
  begin
    if AButton = nil then
      Exit;
    AButton.CanFocus := False;
    AButton.TabStop := False;
    AButton.OnArm := ArmClick;
  end;
begin
  Arm(FBtnPause);
  Arm(FBtnSkip);
  Arm(FBtnBg);
  Arm(FBtnCancel);
  Arm(FBtnGo);
  Arm(FBtnConfReplace);
  Arm(FBtnConfSkip);
  Arm(FBtnConfAuto);
  Arm(FBtnConfNewer);
  Arm(FBtnConfAll);
  Arm(FBtnConfSkipAll);
  Arm(FBtnConfCancel);
  Arm(FBtnConfirmYes);
  Arm(FBtnConfirmNo);
end;

function TFileOpProgressForm.FocusInField: Boolean;
begin
  Result := (Focused <> nil) and (Focused.GetObject <> Self);
end;

procedure TFileOpProgressForm.SetKeyBtn(AButton: TFluentButton);
begin
  if FKeyBtn = AButton then
  begin
    if Assigned(FKeyBtn) then
      FKeyBtn.SetKeyFocus(True);
    Exit;
  end;
  if Assigned(FKeyBtn) then
    FKeyBtn.SetKeyFocus(False);
  FKeyBtn := AButton;
  if Assigned(FKeyBtn) then
    FKeyBtn.SetKeyFocus(True);
end;

procedure TFileOpProgressForm.CollectKeyRows(
  out ARows: TArray<TArray<TFluentButton>>; out AAccent: TFluentButton);
var
  Row: TArray<TFluentButton>;

  procedure AddLive(AButton: TFluentButton);
  var
    N: Integer;
  begin
    if not FluentButtonLive(AButton) then
      Exit;
    N := Length(Row);
    SetLength(Row, N + 1);
    Row[N] := AButton;
  end;

  procedure PushRow;
  begin
    SetLength(ARows, Length(ARows) + 1);
    ARows[High(ARows)] := Row;
    Row := nil;
  end;

begin
  AAccent := nil;
  SetLength(ARows, 0);
  SetLength(Row, 0);
  if Assigned(FConfirm) and FConfirm.Visible then
  begin
    AddLive(FBtnConfirmNo);
    AddLive(FBtnConfirmYes);
    PushRow;
    AAccent := FBtnConfirmYes;
    Exit;
  end;
  if Assigned(FConflict) and FConflict.Visible then
  begin
    AddLive(FBtnConfReplace);
    AddLive(FBtnConfSkip);
    AddLive(FBtnConfAuto);
    AddLive(FBtnConfNewer);
    PushRow;
    AddLive(FBtnConfAll);
    AddLive(FBtnConfSkipAll);
    AddLive(FBtnConfCancel);
    PushRow;
    if FluentButtonLive(FBtnConfReplace) then
      AAccent := FBtnConfReplace
    else
      AAccent := FBtnConfSkip;
    Exit;
  end;
  AddLive(FBtnPause);
  AddLive(FBtnSkip);
  AddLive(FBtnBg);
  AddLive(FBtnCancel);
  AddLive(FBtnGo);
  PushRow;
  if FKeepOpen then
    AAccent := FBtnGo
  else if FluentButtonLive(FBtnPause) then
    AAccent := FBtnPause
  else
    AAccent := FBtnGo;
end;

function TFileOpProgressForm.FindKeyBtn(const ARows: TArray<TArray<TFluentButton>>;
  out ARow, AIndex: Integer): Boolean;
var
  R, I: Integer;
begin
  ARow := 0;
  AIndex := 0;
  Result := False;
  if not Assigned(FKeyBtn) then
    Exit;
  for R := 0 to High(ARows) do
    for I := 0 to High(ARows[R]) do
      if ARows[R][I] = FKeyBtn then
      begin
        ARow := R;
        AIndex := I;
        Exit(True);
      end;
end;

procedure TFileOpProgressForm.SyncKeyFocus;
var
  Rows: TArray<TArray<TFluentButton>>;
  Accent: TFluentButton;
  R, I: Integer;
begin
  CollectKeyRows(Rows, Accent);
  if FindKeyBtn(Rows, R, I) then
  begin
    FKeyBtn.SetKeyFocus(True);
    Exit;
  end;
  if not FluentButtonLive(Accent) then
  begin
    Accent := nil;
    for R := 0 to High(Rows) do
      if Length(Rows[R]) > 0 then
      begin
        Accent := Rows[R][0];
        Break;
      end;
  end;
  SetKeyBtn(Accent);
end;

procedure TFileOpProgressForm.MoveKeyFocus(AColDelta, ARowDelta: Integer);
var
  Rows: TArray<TArray<TFluentButton>>;
  Accent: TFluentButton;
  R, I, N, NR: Integer;
begin
  CollectKeyRows(Rows, Accent);
  if not FindKeyBtn(Rows, R, I) then
  begin
    if FluentButtonLive(Accent) then
      SetKeyBtn(Accent)
    else
      SyncKeyFocus;
    CollectKeyRows(Rows, Accent);
    if not FindKeyBtn(Rows, R, I) then
      Exit;
  end;
  if (R < 0) or (R > High(Rows)) then
    Exit;
  if ARowDelta <> 0 then
  begin
    if Length(Rows) < 2 then
      Exit;
    NR := R + ARowDelta;
    if NR < 0 then
      NR := High(Rows)
    else if NR > High(Rows) then
      NR := 0;
    if Length(Rows[NR]) = 0 then
      Exit;
    if I > High(Rows[NR]) then
      I := High(Rows[NR]);
    SetKeyBtn(Rows[NR][I]);
    Exit;
  end;
  N := Length(Rows[R]);
  if N = 0 then
    Exit;
  I := (I + AColDelta) mod N;
  if I < 0 then
    Inc(I, N);
  SetKeyBtn(Rows[R][I]);
end;

procedure TFileOpProgressForm.PressKeyBtn;
begin
  SyncKeyFocus;
  if Assigned(FKeyBtn) and FluentButtonLive(FKeyBtn) then
    FKeyBtn.Invoke;
end;

procedure TFileOpProgressForm.KeyDown(var Key: Word; var KeyChar: Char; Shift: TShiftState);
var
  Ch: Char;
  Btn: TFluentButton;
  Plain: Boolean;
begin
  if Key in [vkF2..vkF8] then
  begin
    Key := 0;
    KeyChar := #0;
    Exit;
  end;

  if FocusInField then
  begin
    inherited;
    Exit;
  end;

  Plain := not (ssAlt in Shift) and not (ssCtrl in Shift);
  if Plain and (Key = vkLeft) then
  begin
    MoveKeyFocus(-1, 0);
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  if Plain and (Key = vkRight) then
  begin
    MoveKeyFocus(1, 0);
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  if Plain and (Key = vkTab) then
  begin
    if ssShift in Shift then
      MoveKeyFocus(-1, 0)
    else
      MoveKeyFocus(1, 0);
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  if Plain and ((Key = vkUp) or (Key = vkDown)) then
  begin
    if Assigned(FConflict) and FConflict.Visible then
    begin
      if Key = vkUp then
        MoveKeyFocus(0, -1)
      else
        MoveKeyFocus(0, 1);
    end;
    Key := 0;
    KeyChar := #0;
    Exit;
  end;

  if Assigned(FConfirm) and FConfirm.Visible then
  begin
    if Key = vkEscape then
      ConfirmNoClick(nil)
    else if (Key = vkReturn) or (Key = vkSpace) then
      PressKeyBtn;
    Key := 0;
    KeyChar := #0;
    Exit;
  end;

  if Assigned(FConflict) and FConflict.Visible then
  begin
    Btn := nil;
    if Plain then
    begin
      Ch := UpCase(KeyChar);
      if (Ch = 'R') or (KeyChar = 'к') or (KeyChar = 'К') then
        Btn := FBtnConfReplace
      else if (Ch = 'S') or (KeyChar = 'ы') or (KeyChar = 'Ы') then
        Btn := FBtnConfSkip
      else if (Ch = 'A') or (KeyChar = 'ф') or (KeyChar = 'Ф') then
        Btn := FBtnConfAuto
      else if (Ch = 'N') or (KeyChar = 'т') or (KeyChar = 'Т') then
        Btn := FBtnConfNewer;
    end;
    if Key = vkEscape then
      ConfClick(FBtnConfCancel)
    else if (Key = vkReturn) or (Key = vkSpace) then
      PressKeyBtn
    else if FluentButtonLive(Btn) then
    begin
      SetKeyBtn(Btn);
      Btn.Invoke;
    end;
    Key := 0;
    KeyChar := #0;
    Exit;
  end;

  if FKeepOpen then
  begin
    if Key = vkEscape then
      GoClick(nil)
    else if Key = vkReturn then
      PressKeyBtn;
    if (Key = vkEscape) or (Key = vkReturn) then
    begin
      Key := 0;
      KeyChar := #0;
    end;
    Exit;
  end;

  if Key = vkEscape then
  begin
    CancelClick(nil);
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  if (Key = vkSpace) or (Key = vkPause) then
  begin
    if Assigned(FEngine) and (FEngine.GetProgress.Phase = opRun) then
      PauseClick(nil)
    else
      GoClick(nil);
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  if Key = vkReturn then
  begin
    PressKeyBtn;
    Key := 0;
    KeyChar := #0;
    Exit;
  end;
  inherited;
end;

initialization
  GJobs := TObjectList<TFileOpJob>.Create(True);
  GNextId := 1;
  GBindJobId := 0;
  SetVibeHooks(
    procedure(AKind: Integer; const ASources: TArray<string>; const ADest: string;
      AOnDone: TFileOpDoneProc; APermanent: Boolean; AOnItemDone: TFileOpItemDoneProc)
    begin
      RunVibeOperation(TFileOpKind(AKind), ASources, ADest, AOnDone, APermanent,
        AOnItemDone);
    end,
    function(AKind: Integer): Boolean
    begin
      Result := RestoreVibeBackground(TFileOpKind(AKind));
    end);
  SetFileOpHubApi(
    function: Integer
    begin
      Result := FileOpHubCount;
    end,
    function(AIndex: Integer): TFileOpJobView
    begin
      Result := FileOpHubView(AIndex);
    end,
    procedure(AId: Integer)
    begin
      FileOpHubRestore(AId);
    end,
    procedure(AId: Integer)
    begin
      FileOpHubDismiss(AId);
    end,
    function(AKind: TFileOpKind): Boolean
    begin
      Result := FileOpHubHasBackground(AKind);
    end,
    procedure
    begin
      FileOpHubPumpViews;
    end,
    function: Single
    begin
      Result := FileOpHubSpin;
    end);

finalization
  SetVibeHooks(nil, nil);
  SetFileOpHubApi(nil, nil, nil, nil, nil, nil, nil);
  FreeAndNil(GJobs);

end.

