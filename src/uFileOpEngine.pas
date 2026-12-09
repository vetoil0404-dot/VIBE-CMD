unit uFileOpEngine;

{
  Движок файловых операций V!be CMD.
  Пауза между блоками, отмена, пропуск файла, конфликт имён.
  Прогресс — снимок под замком, UI не дёргается на каждый байт.
}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections,
  uFileOps;

type
  TFileOpKind = (okCopy, okMove, okDelete, okArchive);

  TFileOpPhase = (opIdle, opScan, opReady, opRun, opPaused, opDone, opCancel, opFail);

  TConflictChoice = (ccOverwrite, ccSkip, ccAutoRename, ccOverwriteAll,
    ccSkipAll, ccOverwriteOlder, ccCancel, ccDefer, ccRenameExisting);

  { Правило на всю операцію. Нове вікно завжди починає з ocrAsk.
    Між запусками не зберігається. }
  TOpConflictRule = (ocrAsk, ocrReplaceAll, ocrSkipAll, ocrReplaceOlder,
    ocrRenameNew, ocrRenameExisting);

  TFileOpProgress = record
    Phase: TFileOpPhase;
    Kind: TFileOpKind;
    FileName: string;
    SourcePath: string;
    DestPath: string;
    FilesDone: Integer;
    FilesTotal: Integer;
    FileBytesDone: Int64;
    FileBytesTotal: Int64;
    TotalBytesDone: Int64;
    TotalBytesTotal: Int64;
    { Реальная сумма размеров. 0 — оболочка размер не дала.
      Полоса тогда считается по файлам, подпись оставляет 0 байт. }
    MeasuredBytes: Int64;
    SpeedBps: Double;
    RemainingSec: Double;
    Errors: Integer;
    Skipped: Integer;
    Unchanged: Integer;
    Status: string;
  end;

  TFileOpConflictInfo = record
    Source: string;
    Dest: string;
    SrcSize: Int64;
    DstSize: Int64;
    SrcTime: TDateTime;
    DstTime: TDateTime;
    TypeClash: Boolean;
  end;

  TFileOpConflictProc = reference to procedure(const AInfo: TFileOpConflictInfo;
    AAnswer: TProc<TConflictChoice>);

  { Тихий режим: пачка спорных имён одним окном, без решения вслепую.
    False или пустой ответ — пропуск, не перезапись. }
  TFileOpBatchConflictFunc = reference to function(
    const AItems: TArray<TConflictItem>;
    out AActions: TArray<TConflictAction>): Boolean;

  TFileOpEngine = class
  private
    FKind: TFileOpKind;
    FSources: TArray<string>;
    FDest: string;
    FPermanent: Boolean;
    FThread: TThread;
    FLock: TCriticalSection;
    FPauseEvent: TEvent;
    FCancel: Boolean;
    FSkip: Boolean;
    FPaused: Boolean;
    FStarted: Boolean;
    FSnap: TFileOpProgress;
    FOverwriteAll: Boolean;
    FSkipAll: Boolean;
    FAutoRename: Boolean;
    FOverwriteOlder: Boolean;
    FConflictRule: TOpConflictRule;
    FErrorList: TStringList;
    FElevate: TStringList;
    FElevateFiles: TList<Integer>;
    FElevateCancelled: Boolean;
    FFatal: Boolean;
    FLockHalt: Boolean;
    FConflict: TFileOpConflictInfo;
    FConflictChoice: TConflictChoice;
    FConflictEvent: TEvent;
    FWaitingConflict: Boolean;
    FTickStart: TDateTime;
    FRunStart: TDateTime;
    FBytesAtTick: Int64;
    FSpecialCopy: TProc<string, string>;
    FBatchWork: TProc;
    FDeferConflicts: Boolean;
    FForceChoice: Boolean;
    FForcedChoice: TConflictChoice;
    FDeferred: TList<TConflictItem>;
    FDeferredRoots: TStringList;
    FArchiveBatched: Boolean;
    FViewKeep: IInterface;
    FShellBase: Integer;
    FShellSpan: Integer;
    procedure TouchView;
    procedure NoteShellWork(ADone, ATotal: UInt64);
    procedure NotifyItem(const APath: string; AStatus: TOpItemStatus);
    procedure SetPhase(APhase: TFileOpPhase; const AStatus: string);
    procedure Publish(const AFile: string; AFileDone, AFileTotal: Int64);
    procedure AddBytes(ADelta: Int64);
    procedure CheckWait;
    procedure ScanPath(const APath: string; var AFiles: Integer; var ABytes: Int64);
    { Снимок сканера. Не уменьшает уже известный итог. }
    procedure PublishTotals(AFiles: Integer; ABytes: Int64);
    { Под FLock. Текущий файл даёт знаменатель, если сканер вернул 0. }
    procedure NoteFloor(AFileBytes: Int64);
    procedure EnsureFiles(AExtra: Integer);
    procedure ProcessPath(const ASrc, ADestDir: string);
    function CopyOneFile(const ASrc, ADst: string): Boolean;
    procedure CopyOneDir(const ASrc, ADst: string; AMove: Boolean);
    procedure NoteError(const APath, AMsg: string);
    function RetryAfterLock(const APath: string; ACode: Cardinal): Boolean;
    procedure DeleteOwned(const APath: string);
    function DeleteOwnedPath(const APath: string; APermanent: Boolean): Boolean;
    procedure IncDone;
    procedure AddDoneCount(ACount: Integer);
    procedure HoldDelete(const APath: string; AFiles: Integer);
    procedure DeleteDiskRoot(const ASrc: string);
    procedure FlushElevate;
    procedure IncSkipped;
    function CountFilesQuick(const APath: string): Integer;
    function TryRemoveEmptyDir(const APath: string): Boolean;
    function IsFatalWinError(ACode: Cardinal): Boolean;
    procedure ArchiveAll;
    function DecideConflict(const ASrc, ADst: string): TConflictChoice;
    function DecideConflictKnown(const ASrc, ADst: string; ASrcSize, ADstSize: Int64;
      ASrcTime, ADstTime: TDateTime): TConflictChoice;
    function TakeConflictRule(ASrcTime, ADstTime: TDateTime;
      out AChoice: TConflictChoice): Boolean;
    function UniqueName(const APath: string): string;
    function MoveExistingAside(const APath: string): Boolean;
    procedure SkipExistingDir(const ASrc: string);
    procedure SetConflictRule(ARule: TOpConflictRule);
    function IsIntoSelf(const ASrc, ADstDir: string): Boolean;
    function SameVolume(const A, B: string): Boolean;
    procedure RememberConflict(const ASrc, ADst: string);
    function CoversDeferred(const APath: string): Boolean;
    procedure ApplyOneDeferred(const AIt: TConflictItem; AAct: TConflictAction);
    procedure ResolveDeferred;
    procedure DeleteArchiveBatch;
    procedure Run;
  public
    { UI забирает снимок сам. Таймер формы в очереди Windows голодает,
      пока панель принимает живые правки. }
    OnView: TProc<TFileOpProgress>;
    OnConflict: TFileOpConflictProc;
    OnBatchConflict: TFileOpBatchConflictFunc;
    OnDone: TFileOpDoneProc;
    OnItemDone: TFileOpItemDoneProc;
    constructor Create(AKind: TFileOpKind; const ASources: TArray<string>;
      const ADest: string; APermanent: Boolean = False);
    destructor Destroy; override;
    procedure ScanAsync;
    procedure Start;
    procedure Pause;
    procedure Resume;
    procedure Cancel;
    { True — поток ещё в работе, объект движка не освобождать. }
    function DetachWorker: Boolean;
    procedure SkipCurrent;
    procedure AnswerConflict(AChoice: TConflictChoice);
    function GetProgress: TFileOpProgress;
    function SourceCount: Integer;
    function SourcePath(AIndex: Integer): string;
    procedure SetDest(const AValue: string);
    property Kind: TFileOpKind read FKind;
    property Dest: string read FDest;
    property SpecialCopy: TProc<string, string> read FSpecialCopy write FSpecialCopy;
    property BatchWork: TProc read FBatchWork write FBatchWork;
    property DeferConflicts: Boolean read FDeferConflicts write FDeferConflicts;
    property ConflictRule: TOpConflictRule read FConflictRule write SetConflictRule;
    property WaitingConflict: Boolean read FWaitingConflict;
    property Conflict: TFileOpConflictInfo read FConflict;
    property Permanent: Boolean read FPermanent;
  end;

function FileOpKindCaption(AKind: TFileOpKind): string;
function FormatOpBytes(ABytes: Int64): string;
function FormatOpSpeed(ABps: Double): string;
function FormatOpEta(ASec: Double): string;

type
  TFileOpJobState = (jsQueued, jsRunning, jsPaused, jsNeedAnswer, jsBackground,
    jsDone, jsFailed, jsCancelled);

  TFileOpJobView = record
    Id: Integer;
    Kind: TFileOpKind;
    State: TFileOpJobState;
    Title: string;
    Detail: string;
    Percent: Integer;
    Indeterminate: Boolean;
    PercentText: string;
    IconText: string;
    Danger: Boolean;
  end;

  THubCountFunc = reference to function: Integer;
  THubViewFunc = reference to function(AIndex: Integer): TFileOpJobView;
  THubIdProc = reference to procedure(AId: Integer);
  THubKindFunc = reference to function(AKind: TFileOpKind): Boolean;
  THubPumpProc = reference to procedure;
  THubSpinFunc = reference to function: Single;

procedure SetFileOpHubApi(ACount: THubCountFunc; AView: THubViewFunc;
  ARestore, ADismiss: THubIdProc; AHasBackground: THubKindFunc;
  APump: THubPumpProc; ASpin: THubSpinFunc);
function FileOpHubCount: Integer;
function FileOpHubView(AIndex: Integer): TFileOpJobView;
procedure FileOpHubRestore(AId: Integer);
procedure FileOpHubDismiss(AId: Integer);
function FileOpHubHasBackground(AKind: TFileOpKind): Boolean;
procedure FileOpHubPumpViews;
function FileOpHubSpin: Single;

{ Тихий и Проводник: строка пилюли, без окна прогресса. Id < 0. }
function FileOpTrackBegin(AKind: TFileOpKind; const ADetail: string;
  AQueued: Boolean): Integer;
procedure FileOpTrackRunning(AId: Integer);
procedure FileOpTrackEnd(AId: Integer);
function FileOpTrackCancelled(AId: Integer): Boolean;

implementation

uses
  System.IOUtils, System.Math, System.StrUtils, System.DateUtils, uFileModel,
  uArchiveEngine, uLang, uFileLock, uAppSettings
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

var
  GHubCount: THubCountFunc;
  GHubView: THubViewFunc;
  GHubRestore, GHubDismiss: THubIdProc;
  GHubHasBg: THubKindFunc;
  GHubPump: THubPumpProc;
  GHubSpin: THubSpinFunc;

type
  TOpTrack = class
    Id: Integer;
    Kind: TFileOpKind;
    State: TFileOpJobState;
    Detail: string;
    Listed: Boolean;
    Cancelled: Boolean;
  end;

var
  GTracks: TObjectList<TOpTrack>;
  GTrackLock: TCriticalSection;
  GTrackNext: Integer;

function FindTrack(AId: Integer): TOpTrack;
var
  I: Integer;
begin
  Result := nil;
  if GTracks = nil then
    Exit;
  for I := 0 to GTracks.Count - 1 do
    if GTracks[I].Id = AId then
      Exit(GTracks[I]);
end;

function ListedTrackCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  if GTracks = nil then
    Exit;
  for I := 0 to GTracks.Count - 1 do
    if GTracks[I].Listed and not GTracks[I].Cancelled then
      Inc(Result);
end;

function ListedTrackAt(AIndex: Integer): TOpTrack;
var
  I, N: Integer;
begin
  Result := nil;
  if GTracks = nil then
    Exit;
  N := 0;
  for I := 0 to GTracks.Count - 1 do
    if GTracks[I].Listed and not GTracks[I].Cancelled then
    begin
      if N = AIndex then
        Exit(GTracks[I]);
      Inc(N);
    end;
end;

function TrackIcon(AKind: TFileOpKind): string;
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

function TrackToView(T: TOpTrack): TFileOpJobView;
begin
  Result := Default(TFileOpJobView);
  if T = nil then
    Exit;
  Result.Id := T.Id;
  Result.Kind := T.Kind;
  Result.State := T.State;
  Result.Title := FileOpKindCaption(T.Kind);
  Result.Detail := T.Detail;
  Result.IconText := TrackIcon(T.Kind);
  Result.Percent := 0;
  Result.Danger := False;
  if T.State = jsQueued then
  begin
    Result.Indeterminate := False;
    Result.PercentText := L('op.wait');
  end
  else
  begin
    Result.Indeterminate := True;
    Result.PercentText := '…';
  end;
end;

function FileOpTrackBegin(AKind: TFileOpKind; const ADetail: string;
  AQueued: Boolean): Integer;
var
  T: TOpTrack;
begin
  Result := 0;
  if (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  GTrackLock.Enter;
  try
    Dec(GTrackNext);
    if GTrackNext >= 0 then
      GTrackNext := -1;
    T := TOpTrack.Create;
    T.Id := GTrackNext;
    T.Kind := AKind;
    T.Detail := ADetail;
    T.Listed := True;
    T.Cancelled := False;
    if AQueued then
      T.State := jsQueued
    else
      T.State := jsRunning;
    GTracks.Add(T);
    Result := T.Id;
  finally
    GTrackLock.Leave;
  end;
  NotifyFileOpHubChanged;
end;

procedure FileOpTrackRunning(AId: Integer);
var
  T: TOpTrack;
begin
  if (AId >= 0) or (GTrackLock = nil) then
    Exit;
  GTrackLock.Enter;
  try
    T := FindTrack(AId);
    if T = nil then
      Exit;
    T.State := jsRunning;
    T.Listed := not T.Cancelled;
  finally
    GTrackLock.Leave;
  end;
  NotifyFileOpHubChanged;
end;

procedure FileOpTrackEnd(AId: Integer);
var
  I: Integer;
  Removed: Boolean;
begin
  if (AId >= 0) or (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  Removed := False;
  GTrackLock.Enter;
  try
    for I := GTracks.Count - 1 downto 0 do
      if GTracks[I].Id = AId then
      begin
        GTracks.Delete(I);
        Removed := True;
        Break;
      end;
  finally
    GTrackLock.Leave;
  end;
  if Removed then
    NotifyFileOpHubChanged;
end;

function FileOpTrackCancelled(AId: Integer): Boolean;
var
  T: TOpTrack;
begin
  Result := False;
  if (AId >= 0) or (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  GTrackLock.Enter;
  try
    T := FindTrack(AId);
    Result := (T <> nil) and T.Cancelled;
  finally
    GTrackLock.Leave;
  end;
end;

function FileOpTrackDismiss(AId: Integer): Boolean;
var
  T: TOpTrack;
begin
  Result := False;
  if (AId >= 0) or (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  GTrackLock.Enter;
  try
    T := FindTrack(AId);
    if T = nil then
      Exit;
    T.Cancelled := True;
    T.Listed := False;
    Result := True;
  finally
    GTrackLock.Leave;
  end;
  NotifyFileOpHubChanged;
end;

procedure SetFileOpHubApi(ACount: THubCountFunc; AView: THubViewFunc;
  ARestore, ADismiss: THubIdProc; AHasBackground: THubKindFunc;
  APump: THubPumpProc; ASpin: THubSpinFunc);
begin
  GHubCount := ACount;
  GHubView := AView;
  GHubRestore := ARestore;
  GHubDismiss := ADismiss;
  GHubHasBg := AHasBackground;
  GHubPump := APump;
  GHubSpin := ASpin;
end;

function FileOpHubCount: Integer;
begin
  Result := 0;
  if Assigned(GHubCount) then
    Result := GHubCount();
  if (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  GTrackLock.Enter;
  try
    Result := Result + ListedTrackCount;
  finally
    GTrackLock.Leave;
  end;
end;

function FileOpHubView(AIndex: Integer): TFileOpJobView;
var
  VibeN: Integer;
  T: TOpTrack;
begin
  VibeN := 0;
  if Assigned(GHubCount) then
    VibeN := GHubCount();
  if AIndex < VibeN then
  begin
    if Assigned(GHubView) then
      Result := GHubView(AIndex)
    else
      Result := Default(TFileOpJobView);
    Exit;
  end;
  Result := Default(TFileOpJobView);
  if (GTrackLock = nil) or (GTracks = nil) then
    Exit;
  GTrackLock.Enter;
  try
    T := ListedTrackAt(AIndex - VibeN);
    if T <> nil then
      Result := TrackToView(T);
  finally
    GTrackLock.Leave;
  end;
end;

procedure FileOpHubRestore(AId: Integer);
begin
  if AId < 0 then
    Exit;
  if Assigned(GHubRestore) then
    GHubRestore(AId);
end;

procedure FileOpHubDismiss(AId: Integer);
begin
  if FileOpTrackDismiss(AId) then
    Exit;
  if Assigned(GHubDismiss) then
    GHubDismiss(AId);
end;

function FileOpHubHasBackground(AKind: TFileOpKind): Boolean;
begin
  Result := Assigned(GHubHasBg) and GHubHasBg(AKind);
end;

procedure FileOpHubPumpViews;
begin
  if Assigned(GHubPump) then
    GHubPump();
end;

function FileOpHubSpin: Single;
begin
  if Assigned(GHubSpin) then
    Result := GHubSpin()
  else
    Result := 0;
end;

const
  CHUNK = 1024 * 1024;

function FileOpKindCaption(AKind: TFileOpKind): string;
begin
  case AKind of
    okCopy:    Result := L('op.copy');
    okMove:    Result := L('op.move');
    okDelete:  Result := L('op.delete');
    okArchive: Result := L('op.archive');
  else
    Result := L('op.operation');
  end;
end;

function FormatOpBytes(ABytes: Int64): string;
begin
  if ABytes >= 1024 * 1024 * 1024 then
    Result := Lf('op.bytes.gb', [FormatFloat('0.00', ABytes / (1024 * 1024 * 1024))])
  else if ABytes >= 1024 * 1024 then
    Result := Lf('op.bytes.mb', [FormatFloat('0.0', ABytes / (1024 * 1024))])
  else if ABytes >= 1024 then
    Result := Lf('op.bytes.kb', [FormatFloat('0.0', ABytes / 1024)])
  else
    Result := Lf('op.bytes.b', [IntToStr(ABytes)]);
end;

function FormatOpSpeed(ABps: Double): string;
begin
  if ABps <= 0 then
    Result := '—'
  else
    Result := Lf('op.speed', [FormatOpBytes(Round(ABps))]);
end;

function FormatOpEta(ASec: Double): string;
var
  S: Integer;
begin
  if ASec <= 0 then
    Exit('—');
  S := Round(ASec);
  if S < 60 then
    Result := Lf('op.eta.s', [IntToStr(S)])
  else if S < 3600 then
    Result := Lf('op.eta.ms', [S div 60, S mod 60])
  else
    Result := Lf('op.eta.hm', [S div 3600, (S mod 3600) div 60]);
end;

type
  TViewBox = class(TInterfacedObject)
  private
    FLock: TCriticalSection;
    FSnap: TFileOpProgress;
    FCb: TProc<TFileOpProgress>;
    FQueued: Boolean;
    FDead: Boolean;
    FLastApply: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Post(const ASnap: TFileOpProgress; const ACb: TProc<TFileOpProgress>);
    procedure Kill;
  end;

constructor TViewBox.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TViewBox.Destroy;
begin
  FCb := nil;
  FLock.Free;
  inherited;
end;

procedure TViewBox.Kill;
begin
  FLock.Enter;
  try
    FDead := True;
    FCb := nil;
  finally
    FLock.Leave;
  end;
end;

procedure TViewBox.Post(const ASnap: TFileOpProgress;
  const ACb: TProc<TFileOpProgress>);
var
  DoQueue: Boolean;
  Keep: IInterface;
  Wait: Integer;
  Elapsed: Cardinal;
begin
  { Один кадр в полёте, не чаще ~12 Гц. Иначе WM_NULL от каждого мегабайта
    не отпускает очередь, и окно не получает ни таймер, ни WM_PAINT. }
  DoQueue := False;
  Wait := 0;
  FLock.Enter;
  try
    if FDead then
      Exit;
    FSnap := ASnap;
    FCb := ACb;
    if FQueued then
      Exit;
    FQueued := True;
    DoQueue := True;
    if FLastApply <> 0 then
    begin
      Elapsed := GetTickCount - FLastApply;
      if Elapsed < 80 then
        Wait := 80 - Integer(Elapsed);
    end;
  finally
    FLock.Leave;
  end;
  if not DoQueue then
    Exit;
  Keep := Self;
  TThread.ForceQueue(nil,
    procedure
    var
      Snap: TFileOpProgress;
      Proc: TProc<TFileOpProgress>;
    begin
      if Keep = nil then
        Exit;
      FLock.Enter;
      try
        FQueued := False;
        FLastApply := GetTickCount;
        if FDead then
          Exit;
        Snap := FSnap;
        Proc := FCb;
      finally
        FLock.Leave;
      end;
      if Assigned(Proc) then
        Proc(Snap);
    end, Wait);
end;

constructor TFileOpEngine.Create(AKind: TFileOpKind; const ASources: TArray<string>;
  const ADest: string; APermanent: Boolean);
begin
  inherited Create;
  FViewKeep := TViewBox.Create;
  FKind := AKind;
  FSources := Copy(ASources);
  FDest := ADest;
  FPermanent := APermanent;
  FLock := TCriticalSection.Create;
  FPauseEvent := TEvent.Create(nil, True, True, '');
  FConflictEvent := TEvent.Create(nil, False, False, '');
  FErrorList := TStringList.Create;
  FElevate := TStringList.Create;
  FElevateFiles := TList<Integer>.Create;
  FSnap.Kind := AKind;
  FSnap.Phase := opIdle;
  FSnap.DestPath := ADest;
  FTickStart := Now;
  FDeferred := TList<TConflictItem>.Create;
  FDeferredRoots := TStringList.Create;
  FDeferredRoots.CaseSensitive := False;
end;

destructor TFileOpEngine.Destroy;
begin
  Cancel;
  OnView := nil;
  if Assigned(FThread) then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  if FViewKeep <> nil then
  begin
    TViewBox(FViewKeep).Kill;
    FViewKeep := nil;
  end;
  FreeAndNil(FConflictEvent);
  FreeAndNil(FPauseEvent);
  FreeAndNil(FElevateFiles);
  FreeAndNil(FElevate);
  FreeAndNil(FErrorList);
  FreeAndNil(FDeferredRoots);
  FreeAndNil(FDeferred);
  FreeAndNil(FLock);
  inherited;
end;

procedure TFileOpEngine.SetPhase(APhase: TFileOpPhase; const AStatus: string);
begin
  FLock.Enter;
  try
    FSnap.Phase := APhase;
    if AStatus <> '' then
      FSnap.Status := AStatus;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.TouchView;
var
  Snap: TFileOpProgress;
  Cb: TProc<TFileOpProgress>;
begin
  if (FViewKeep = nil) or not Assigned(OnView) then
    Exit;
  Cb := OnView;
  FLock.Enter;
  try
    Snap := FSnap;
  finally
    FLock.Leave;
  end;
  TViewBox(FViewKeep).Post(Snap, Cb);
end;

procedure TFileOpEngine.NoteShellWork(ADone, ATotal: UInt64);
var
  Shown, Span: Integer;
  Part: Double;
begin
  if (ATotal = 0) or (ADone > ATotal) or (FShellSpan < 1) then
    Exit;
  Part := ADone / ATotal;
  FLock.Enter;
  try
    Span := FShellSpan;
    if ADone >= ATotal then
      Shown := Span
    else
    begin
      Shown := Round(Span * Part);
      if Shown >= Span then
        Shown := Span - 1;
      if (Shown < 1) and (ADone > 0) then
        Shown := 1;
    end;
    if FShellBase + Shown > FSnap.FilesDone then
      FSnap.FilesDone := FShellBase + Shown;
    if FSnap.FilesTotal < FSnap.FilesDone then
      FSnap.FilesTotal := FSnap.FilesDone;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.Publish(const AFile: string; AFileDone, AFileTotal: Int64);
begin
  FLock.Enter;
  try
    if AFile <> '' then
      FSnap.FileName := ExtractFileName(AFile);
    FSnap.SourcePath := AFile;
    FSnap.FileBytesDone := AFileDone;
    FSnap.FileBytesTotal := AFileTotal;
    NoteFloor(AFileTotal);
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.AddBytes(ADelta: Int64);
var
  El: Double;
begin
  if ADelta <= 0 then
    Exit;
  FLock.Enter;
  try
    Inc(FSnap.FileBytesDone, ADelta);
    Inc(FSnap.TotalBytesDone, ADelta);
    El := MilliSecondsBetween(Now, FTickStart) / 1000;
    if El >= 0.25 then
    begin
      FSnap.SpeedBps := FSnap.SpeedBps * 0.65 +
        ((FSnap.TotalBytesDone - FBytesAtTick) / El) * 0.35;
      if FSnap.SpeedBps < 0 then
        FSnap.SpeedBps := 0;
      if (FSnap.SpeedBps > 1) and (FSnap.TotalBytesDone >= 1024 * 1024) and
         (MilliSecondsBetween(Now, FRunStart) >= 1000) then
        FSnap.RemainingSec :=
          (FSnap.TotalBytesTotal - FSnap.TotalBytesDone) / FSnap.SpeedBps
      else
        FSnap.RemainingSec := 0;
      FTickStart := Now;
      FBytesAtTick := FSnap.TotalBytesDone;
    end;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.CheckWait;
begin
  if FCancel then
    Abort;
  if FPaused then
    FPauseEvent.WaitFor(INFINITE);
  if FCancel then
    Abort;
end;

function TFileOpEngine.GetProgress: TFileOpProgress;
begin
  FLock.Enter;
  try
    Result := FSnap;
  finally
    FLock.Leave;
  end;
end;

function TFileOpEngine.SourceCount: Integer;
begin
  Result := Length(FSources);
end;

function TFileOpEngine.SourcePath(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex > High(FSources)) then
    Result := ''
  else
    Result := FSources[AIndex];
end;

procedure TFileOpEngine.SetDest(const AValue: string);
begin
  FLock.Enter;
  try
    FDest := AValue;
    FSnap.DestPath := AValue;
    if FSnap.FileName = '' then
      FSnap.FileName := ExtractFileName(AValue);
  finally
    FLock.Leave;
  end;
end;

procedure TFileOpEngine.ScanAsync;
begin
  if Assigned(FThread) then
    Exit;
  FThread := TThread.CreateAnonymousThread(
    procedure
    begin
      Run;
    end);
  FThread.FreeOnTerminate := False;
  FThread.Start;
end;

procedure TFileOpEngine.Start;
begin
  FStarted := True;
  FPaused := False;
  FPauseEvent.SetEvent;
end;

procedure TFileOpEngine.Pause;
begin
  FPaused := True;
  FPauseEvent.ResetEvent;
  SetPhase(opPaused, L('op.pause'));
end;

procedure TFileOpEngine.Resume;
begin
  if FCancel then
    Exit;
  FPaused := False;
  FPauseEvent.SetEvent;
  SetPhase(opRun, FileOpKindCaption(FKind));
end;

procedure TFileOpEngine.Cancel;
begin
  FCancel := True;
  FPaused := False;
  FPauseEvent.SetEvent;
  if FWaitingConflict then
  begin
    FConflictChoice := ccCancel;
    FConflictEvent.SetEvent;
  end;
end;

function TFileOpEngine.DetachWorker: Boolean;
begin
  Cancel;
  Result := Assigned(FThread) and not FThread.Finished;
  if not Result then
    Exit;
  FThread.FreeOnTerminate := True;
  FThread := nil;
end;

procedure TFileOpEngine.SkipCurrent;
begin
  FSkip := True;
end;

procedure TFileOpEngine.AnswerConflict(AChoice: TConflictChoice);
begin
  FConflictChoice := AChoice;
  FConflictEvent.SetEvent;
end;

procedure TFileOpEngine.PublishTotals(AFiles: Integer; ABytes: Int64);
begin
  FLock.Enter;
  try
    if AFiles > FSnap.FilesTotal then
      FSnap.FilesTotal := AFiles;
    if ABytes > FSnap.TotalBytesTotal then
    begin
      FSnap.TotalBytesTotal := ABytes;
      FSnap.MeasuredBytes := ABytes;
    end;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.NoteFloor(AFileBytes: Int64);
var
  Need: Int64;
begin
  if FSnap.FilesTotal < FSnap.FilesDone then
    FSnap.FilesTotal := FSnap.FilesDone;
  if (FSnap.SourcePath <> '') and (FSnap.FilesTotal <= FSnap.FilesDone) then
    FSnap.FilesTotal := FSnap.FilesDone + 1;
  if AFileBytes <= 0 then
    Exit;
  Need := FSnap.TotalBytesDone + AFileBytes - FSnap.FileBytesDone;
  if Need < AFileBytes then
    Need := AFileBytes;
  if FSnap.TotalBytesTotal < Need then
  begin
    FSnap.TotalBytesTotal := Need;
    if FSnap.MeasuredBytes < Need then
      FSnap.MeasuredBytes := Need;
  end;
end;

procedure TFileOpEngine.EnsureFiles(AExtra: Integer);
begin
  if AExtra < 1 then
    Exit;
  FLock.Enter;
  try
    if FSnap.FilesTotal < FSnap.FilesDone + AExtra then
      FSnap.FilesTotal := FSnap.FilesDone + AExtra;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.ScanPath(const APath: string; var AFiles: Integer; var ABytes: Int64);
var
  Af: Integer;
  Ab, Sz: Int64;
  SR: TSearchRec;
  Full, Path: string;
  RC: Integer;
  Attr: DWORD;
  Known, IsDir: Boolean;

  procedure CountFile(ASize: Int64);
  begin
    Inc(AFiles);
    if ASize > 0 then
      Inc(ABytes, ASize);
    { Пока идёт обход, окно уже показывает растущий итог, а не 0 / 0. }
    if (AFiles mod 48) = 0 then
      PublishTotals(AFiles, ABytes);
  end;

begin
  CheckWait;
  Path := ExcludeTrailingPathDelimiter(APath);
  if Path = '' then
    Exit;

  { Сначала файл или каталог. FindFirst(файл\*) на локальном диске
    не должен «успеть» пустым списком и обнулить итог. Сеть и локальный
    диск считаются одинаково. }
  Known := False;
  IsDir := False;
  Attr := INVALID_FILE_ATTRIBUTES;
{$IFDEF MSWINDOWS}
  Attr := GetFileAttributes(PChar(Path));
  Known := Attr <> INVALID_FILE_ATTRIBUTES;
  if Known then
    IsDir := (Attr and FILE_ATTRIBUTE_DIRECTORY) <> 0;
{$ENDIF}
  if not Known and not IsRemotePath(Path) then
  begin
    IsDir := TDirectory.Exists(Path);
    Known := IsDir or TFile.Exists(Path);
  end;

  if Known and not IsDir then
  begin
    Sz := 0;
    try
      Sz := TFile.GetSize(Path);
    except
      Sz := 0;
    end;
    CountFile(Sz);
    Exit;
  end;

  if IsDir then
  begin
    RC := System.SysUtils.FindFirst(IncludeTrailingPathDelimiter(Path) + '*',
      faAnyFile, SR);
    if RC = 0 then
    try
      repeat
        CheckWait;
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        Full := IncludeTrailingPathDelimiter(Path) + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
          ScanPath(Full, AFiles, ABytes)
        else
          CountFile(SR.Size);
      until System.SysUtils.FindNext(SR) <> 0;
    finally
      System.SysUtils.FindClose(SR);
    end;
    Exit;
  end;

  if ScanArchivePath(Path, Af, Ab) then
  begin
    Inc(AFiles, Af);
    Inc(ABytes, Ab);
    PublishTotals(AFiles, ABytes);
  end
  else if IsVirtualShellPath(Path) then
  begin
    Sz := 0;
    Inc(AFiles);
    if TryShellItemSize(Path, Sz) and (Sz > 0) then
      Inc(ABytes, Sz);
    PublishTotals(AFiles, ABytes);
  end
  else if not IsRemotePath(Path) then
  begin
    Inc(AFiles);
    PublishTotals(AFiles, ABytes);
  end;
end;

function TFileOpEngine.IsIntoSelf(const ASrc, ADstDir: string): Boolean;
var
  S, D: string;
begin
  { C:\Foo vs C:\FooBar = false; C:\Foo vs C:\Foo\Bar = true; C:\Foo vs C:\Foo = true }
  S := ExcludeTrailingPathDelimiter(ASrc);
  D := ExcludeTrailingPathDelimiter(ADstDir);
  if SameText(S, D) then
    Exit(True);
  Result := StartsText(IncludeTrailingPathDelimiter(S),
    IncludeTrailingPathDelimiter(D));
end;

function VolumeRoot(const APath: string): string;
var
  S: string;
  I, N: Integer;
begin
  S := ExcludeTrailingPathDelimiter(APath);
  if StartsText('\\', S) then
  begin
    N := 0;
    Result := '\\';
    for I := 3 to Length(S) do
    begin
      if S[I] = '\' then
      begin
        Inc(N);
        if N = 2 then
          Exit(Copy(S, 1, I - 1));
      end;
    end;
    Result := S;
  end
  else
    Result := ExtractFileDrive(S);
end;

function TFileOpEngine.SameVolume(const A, B: string): Boolean;
var
  RA, RB: string;
begin
  RA := VolumeRoot(A);
  RB := VolumeRoot(B);
  Result := (RA <> '') and SameText(RA, RB);
end;

function TFileOpEngine.UniqueName(const APath: string): string;
var
  Dir, Name, Ext: string;
  I: Integer;
begin
  Dir := ExtractFilePath(APath);
  Name := ChangeFileExt(ExtractFileName(APath), '');
  Ext := ExtractFileExt(APath);
  I := 1;
  repeat
    Result := TPath.Combine(Dir, Format('%s (%d)%s', [Name, I, Ext]));
    Inc(I);
  until not TFile.Exists(Result) and not TDirectory.Exists(Result);
end;

procedure TFileOpEngine.SetConflictRule(ARule: TOpConflictRule);
begin
  { Комбо головніше за «для всіх» з діалогу папки. }
  if ARule <> ocrAsk then
  begin
    FSkipAll := False;
    FOverwriteAll := False;
    FAutoRename := False;
    FOverwriteOlder := False;
  end;
  FConflictRule := ARule;
end;

function TFileOpEngine.TakeConflictRule(ASrcTime, ADstTime: TDateTime;
  out AChoice: TConflictChoice): Boolean;
begin
  AChoice := ccOverwrite;
  Result := FConflictRule <> ocrAsk;
  if not Result then
    Exit;
  case FConflictRule of
    ocrReplaceAll:
      AChoice := ccOverwrite;
    ocrSkipAll:
      AChoice := ccSkip;
    ocrReplaceOlder:
      if ASrcTime > ADstTime then
        AChoice := ccOverwrite
      else
        AChoice := ccSkip;
    ocrRenameNew:
      AChoice := ccAutoRename;
    ocrRenameExisting:
      AChoice := ccRenameExisting;
  else
    Result := False;
  end;
end;

procedure ClearReadonly(const APath: string); forward;

function TFileOpEngine.MoveExistingAside(const APath: string): Boolean;
var
  Alt: string;
begin
  if TDirectory.Exists(APath) then
    Exit(False);
  if not TFile.Exists(APath) then
    Exit(True);
  Alt := UniqueName(APath);
  ClearReadonly(APath);
  Result := RenameFile(APath, Alt);
  if not Result then
    NoteError(APath, L('op.noaccess'));
end;

procedure TFileOpEngine.SkipExistingDir(const ASrc: string);
var
  N: Integer;
begin
  N := CountFilesQuick(ASrc);
  FLock.Enter;
  try
    if N > 0 then
      Inc(FSnap.Skipped, N)
    else
      Inc(FSnap.Skipped);
  finally
    FLock.Leave;
  end;
  if N > 0 then
    AddDoneCount(N)
  else
    TouchView;
  NotifyItem(ASrc, oisSkipped);
end;

procedure EmitLive(AKind: TLiveOpKind; const ASrc, ADst: string;
  AOk, AIsDir: Boolean; ASize: Int64; AModified: TDateTime);
var
  Info: TLiveOpInfo;
begin
  if not AOk then
    Exit;
  Info := Default(TLiveOpInfo);
  Info.Kind := AKind;
  Info.Source := ASrc;
  Info.Dest := ADst;
  Info.Ok := True;
  Info.IsDir := AIsDir;
  Info.Size := ASize;
  Info.Modified := AModified;
  PublishLiveOp(Info);
end;

procedure TFileOpEngine.NoteError(const APath, AMsg: string);
begin
  FLock.Enter;
  try
    Inc(FSnap.Errors);
    if FErrorList.Count < 40 then
      FErrorList.Add(ExtractFileName(APath) + ': ' + AMsg);
    FSnap.Status := AMsg;
  finally
    FLock.Leave;
  end;
  ProbeLivePath(APath);
end;

procedure TFileOpEngine.IncDone;
begin
  AddDoneCount(1);
end;

procedure TFileOpEngine.AddDoneCount(ACount: Integer);
begin
  if ACount < 1 then
    Exit;
  FLock.Enter;
  try
    Inc(FSnap.FilesDone, ACount);
    if FSnap.FilesTotal < FSnap.FilesDone then
      FSnap.FilesTotal := FSnap.FilesDone;
  finally
    FLock.Leave;
  end;
  TouchView;
end;

procedure TFileOpEngine.HoldDelete(const APath: string; AFiles: Integer);
begin
  if (APath = '') or (FElevate = nil) or (FElevateFiles = nil) then
    Exit;
  if AFiles < 1 then
    AFiles := 1;
  FElevate.Add(APath);
  FElevateFiles.Add(AFiles);
end;

procedure TFileOpEngine.DeleteDiskRoot(const ASrc: string);
var
  N, I: Integer;
  Code: Cardinal;
  Err: string;
  Step: TDiskDeleteStep;
  Fails: TArray<TDeleteFail>;
begin
  N := CountFilesQuick(ASrc);
  if N <= 0 then
    N := 1;
  { Тихая оболочка не шлёт байты. Итог нужен сразу, иначе окно стоит на 0 / 0. }
  EnsureFiles(N);
  FLock.Enter;
  try
    FShellBase := FSnap.FilesDone;
  finally
    FLock.Leave;
  end;
  FShellSpan := N;
  Code := 0;
  Err := '';
  SetLength(Fails, 0);
  try
    if TrySilentDiskDelete(ASrc, FPermanent, Code,
         procedure(ADone, ATotal: UInt64)
         begin
           NoteShellWork(ADone, ATotal);
         end) or not DeleteTargetRemains(ASrc) then
      Step := ddsGone
    else if (GetFileOpMode <> fomExplorer) and IsSharingDeleteCode(Code) then
    begin
      if DeleteSharingTree(ASrc, FPermanent, Fails) then
        Step := ddsGone
      else
      begin
        { Скасування цього файла. Решта пакета йде далі. }
        if Length(Fails) = 0 then
          NoteError(ASrc, DiskDeleteFailText(Code, FPermanent))
        else
          for I := 0 to High(Fails) do
            NoteError(Fails[I].Path, Fails[I].Error);
        Exit;
      end;
    end
    else
      Step := AfterSilentDiskDelete(ASrc, FPermanent, Code, Err);
    case Step of
      ddsGone:
        begin
          EmitLive(lokDelete, ASrc, '', True, False, -1, 0);
          { NoteShellWork уже мог довести счётчик. Не прибавлять N второй раз. }
          FLock.Enter;
          try
            if FSnap.FilesDone < FShellBase + N then
              FSnap.FilesDone := FShellBase + N;
            if FSnap.FilesTotal < FSnap.FilesDone then
              FSnap.FilesTotal := FSnap.FilesDone;
          finally
            FLock.Leave;
          end;
          TouchView;
        end;
      ddsElevate:
        HoldDelete(ASrc, N);
      ddsFailed:
        begin
          if Err = '' then
            Err := L('op.noaccess');
          NoteError(ASrc, Err);
        end;
    end;
  finally
    FShellSpan := 0;
  end;
end;

procedure TFileOpEngine.FlushElevate;
var
  I, N: Integer;
  Paths: TArray<string>;
  Cancelled, Noted: Boolean;
  Err: string;
begin
  if (FElevate = nil) or (FElevate.Count = 0) then
    Exit;
  SetLength(Paths, FElevate.Count);
  for I := 0 to FElevate.Count - 1 do
    Paths[I] := FElevate[I];
  Cancelled := False;
  Err := '';
  if not ElevateDeniedDeletes(Paths, FPermanent, Cancelled, Err) then
  begin
    for I := 0 to High(Paths) do
      if not DeleteTargetRemains(Paths[I]) then
      begin
        EmitLive(lokDelete, Paths[I], '', True, False, -1, 0);
        if I < FElevateFiles.Count then
          N := FElevateFiles[I]
        else
          N := 1;
        AddDoneCount(N);
      end;
    if Cancelled then
    begin
      FElevateCancelled := True;
      Exit;
    end;
    if Err = '' then
      Err := L('op.noaccess');
    { Перший шлях, що лишився, — помилка вікна. Решта тієї ж операції пропускається. }
    Noted := False;
    for I := 0 to High(Paths) do
      if DeleteTargetRemains(Paths[I]) then
      begin
        if not Noted then
        begin
          NoteError(Paths[I], Err);
          Noted := True;
        end
        else
        begin
          IncSkipped;
          FLock.Enter;
          try
            FSnap.Status := Err;
          finally
            FLock.Leave;
          end;
          ProbeLivePath(Paths[I]);
        end;
      end;
    Exit;
  end;
  for I := 0 to High(Paths) do
  begin
    EmitLive(lokDelete, Paths[I], '', True, False, -1, 0);
    if I < FElevateFiles.Count then
      N := FElevateFiles[I]
    else
      N := 1;
    AddDoneCount(N);
  end;
end;

procedure TFileOpEngine.IncSkipped;
begin
  FLock.Enter;
  try
    Inc(FSnap.Skipped);
  finally
    FLock.Leave;
  end;
end;

procedure TFileOpEngine.NotifyItem(const APath: string; AStatus: TOpItemStatus);
var
  P: string;
  S: TOpItemStatus;
  Cb: TFileOpItemDoneProc;
begin
  if (AStatus in [oisError, oisSkipped]) and (APath <> '') then
    ProbeLivePath(APath);
  if not Assigned(OnItemDone) or (APath = '') then
    Exit;
  P := APath;
  S := AStatus;
  Cb := OnItemDone;
  TThread.Queue(nil,
    procedure
    begin
      if Assigned(Cb) then
        Cb(P, S);
    end);
end;

function TFileOpEngine.IsFatalWinError(ACode: Cardinal): Boolean;
begin
  Result := (ACode = 112) or (ACode = 39) or (ACode = 21) or (ACode = 15);
end;

function TFileOpEngine.CountFilesQuick(const APath: string): Integer;
var
  F, D: string;
begin
  Result := 0;
  if TDirectory.Exists(APath) then
  begin
    try
      for F in TDirectory.GetFiles(APath) do
        Inc(Result);
      for D in TDirectory.GetDirectories(APath) do
        Inc(Result, CountFilesQuick(D));
    except
    end;
  end
  else if TFile.Exists(APath) then
    Result := 1;
end;

function TFileOpEngine.TryRemoveEmptyDir(const APath: string): Boolean;
begin
  Result := False;
  if not TDirectory.Exists(APath) then
    Exit(True);
  try
    if (Length(TDirectory.GetFiles(APath)) = 0) and
       (Length(TDirectory.GetDirectories(APath)) = 0) then
    begin
      TDirectory.Delete(APath, False);
      Result := True;
    end;
  except
    Result := False;
  end;
end;

function TFileOpEngine.DecideConflictKnown(const ASrc, ADst: string;
  ASrcSize, ADstSize: Int64; ASrcTime, ADstTime: TDateTime): TConflictChoice;
begin
  Result := ccOverwrite;
  if FForceChoice then
    Exit(FForcedChoice);
  if TakeConflictRule(ASrcTime, ADstTime, Result) then
    Exit;
  if FSkipAll then
    Exit(ccSkip);
  if FAutoRename then
    Exit(ccAutoRename);
  if FOverwriteAll then
    Exit(ccOverwrite);
  if FOverwriteOlder then
  begin
    if ASrcTime > ADstTime then
      Exit(ccOverwrite)
    else
      Exit(ccSkip);
  end;
  { Всегда спрашиваем при конфликте имени — даже если размер/время совпадают.
    Тихий режим не останавливает пачку: имя в список, ответ — одним окном. }
  if FDeferConflicts then
  begin
    RememberConflict(ASrc, ADst);
    Exit(ccDefer);
  end;
  if not Assigned(OnConflict) then
    Exit(ccOverwrite);

  FConflict.Source := ASrc;
  FConflict.Dest := ADst;
  FConflict.SrcSize := ASrcSize;
  FConflict.DstSize := ADstSize;
  FConflict.SrcTime := ASrcTime;
  FConflict.DstTime := ADstTime;
  FConflict.TypeClash := False;
  FConflictChoice := ccSkip;
  FWaitingConflict := True;
  FConflictEvent.ResetEvent;
  TThread.Queue(nil,
    procedure
    begin
      if Assigned(OnConflict) then
        OnConflict(FConflict,
          procedure(AAns: TConflictChoice)
          begin
            AnswerConflict(AAns);
          end);
    end);
  FConflictEvent.WaitFor(INFINITE);
  FWaitingConflict := False;
  Result := FConflictChoice;
  case Result of
    ccOverwriteAll:
      begin
        FOverwriteAll := True;
        Result := ccOverwrite;
      end;
    ccSkipAll:
      begin
        FSkipAll := True;
        Result := ccSkip;
      end;
    ccAutoRename:
      FAutoRename := True;
    ccOverwriteOlder:
      begin
        FOverwriteOlder := True;
        Result := DecideConflictKnown(ASrc, ADst, ASrcSize, ADstSize, ASrcTime, ADstTime);
      end;
    ccCancel:
      begin
        FCancel := True;
        Abort;
      end;
  end;
end;

function SafeFileSize(const APath: string): Int64;
begin
  Result := 0;
  if TFile.Exists(APath) and not TDirectory.Exists(APath) then
  try
    Result := TFile.GetSize(APath);
  except
    Result := 0;
  end;
end;

function SafeFileTime(const APath: string): TDateTime;
begin
  Result := 0;
  try
    if TFile.Exists(APath) then
      Result := TFile.GetLastWriteTime(APath)
    else if TDirectory.Exists(APath) then
      Result := TDirectory.GetLastWriteTime(APath);
  except
    Result := 0;
  end;
end;

function TFileOpEngine.DecideConflict(const ASrc, ADst: string): TConflictChoice;
var
  SrcDir, DstDir, SrcFile, DstFile: Boolean;
begin
  Result := ccOverwrite;
  if FForceChoice then
    Exit(FForcedChoice);
  SrcDir := TDirectory.Exists(ASrc);
  DstDir := TDirectory.Exists(ADst);
  SrcFile := TFile.Exists(ASrc) and not SrcDir;
  DstFile := TFile.Exists(ADst) and not DstDir;
  if not DstFile and not DstDir then
    Exit;
  { Саму папку не перейменовуємо. «Пропустити всі» її не чіпає.
    Інші правила заходять усередину і діють уже на файли. }
  if SrcDir and DstDir then
  begin
    if FConflictRule = ocrSkipAll then
      Exit(ccSkip);
    Exit(ccOverwrite);
  end;
  if DstDir and (FConflictRule <> ocrAsk) then
    Exit(ccSkip);
  if SrcDir and DstFile and (FConflictRule <> ocrAsk) then
  begin
    case FConflictRule of
      ocrRenameNew:
        Exit(ccAutoRename);
      ocrRenameExisting:
        Exit(ccRenameExisting);
    else
      Exit(ccSkip);
    end;
  end;
  if (SrcFile and DstDir) or (SrcDir and DstFile) then
  begin
    FConflict.TypeClash := True;
    FConflict.Source := ASrc;
    FConflict.Dest := ADst;
    FConflict.SrcSize := SafeFileSize(ASrc);
    FConflict.DstSize := SafeFileSize(ADst);
    FConflict.SrcTime := SafeFileTime(ASrc);
    FConflict.DstTime := SafeFileTime(ADst);
    if FDeferConflicts then
    begin
      NoteError(ASrc, Lf('ops.typemismatch', [TPath.GetFileName(ASrc)]));
      Exit(ccSkip);
    end;
    if FSkipAll then
      Exit(ccSkip);
    if FAutoRename then
      Exit(ccAutoRename);
    if not Assigned(OnConflict) then
      Exit(ccSkip);
    FConflictChoice := ccSkip;
    FWaitingConflict := True;
    FConflictEvent.ResetEvent;
    TThread.Queue(nil,
      procedure
      begin
        if Assigned(OnConflict) then
          OnConflict(FConflict,
            procedure(AAns: TConflictChoice)
            begin
              AnswerConflict(AAns);
            end);
      end);
    FConflictEvent.WaitFor(INFINITE);
    FWaitingConflict := False;
    Result := FConflictChoice;
    case Result of
      ccSkipAll:
        begin
          FSkipAll := True;
          Result := ccSkip;
        end;
      ccAutoRename:
        FAutoRename := True;
      ccOverwrite, ccOverwriteAll, ccOverwriteOlder:
        Result := ccSkip;
      ccCancel:
        begin
          FCancel := True;
          Abort;
        end;
    end;
    if Result = ccSkip then
      NotifyItem(ASrc, oisSkipped)
    else
      NotifyItem(ASrc, oisOk);
    Exit;
  end;
  Result := DecideConflictKnown(ASrc, ADst, SafeFileSize(ASrc), SafeFileSize(ADst),
    SafeFileTime(ASrc), SafeFileTime(ADst));
end;

procedure ClearReadonly(const APath: string);
{$IFDEF MSWINDOWS}
var
  Attr: DWORD;
begin
  Attr := GetFileAttributes(PChar(APath));
  if (Attr <> INVALID_FILE_ATTRIBUTES) and
     ((Attr and FILE_ATTRIBUTE_READONLY) <> 0) then
    SetFileAttributes(PChar(APath), Attr and not FILE_ATTRIBUTE_READONLY);
{$ELSE}
begin
{$ENDIF}
end;

procedure CopyAttrs(const ASrc, ADst: string);
{$IFDEF MSWINDOWS}
var
  Attr: DWORD;
begin
  Attr := GetFileAttributes(PChar(ASrc));
  if Attr <> INVALID_FILE_ATTRIBUTES then
    SetFileAttributes(PChar(ADst), Attr and not FILE_ATTRIBUTE_DIRECTORY);
{$ELSE}
begin
{$ENDIF}
end;

function SameOpPath(const A, B: string): Boolean;
begin
  Result := SameText(ExcludeTrailingPathDelimiter(A),
    ExcludeTrailingPathDelimiter(B));
end;

function TFileOpEngine.RetryAfterLock(const APath: string; ACode: Cardinal): Boolean;
begin
  Result := False;
  case FileLockOffer(APath, ACode) of
    flcRetry:
      Result := True;
    flcCancel:
      FLockHalt := True;
  end;
end;

procedure TFileOpEngine.DeleteOwned(const APath: string);
var
  Code: Cardinal;
begin
  {$IFDEF MSWINDOWS}
  while True do
  begin
    ClearReadonly(APath);
    if DeleteFile(PChar(APath)) then
      Exit;
    Code := GetLastError;
    case FileLockOffer(APath, Code) of
      flcRetry:
        Continue;
      flcCancel:
        begin
          { Видалення: цей файл в помилки, список не рвемо. }
          if FKind <> okDelete then
            FLockHalt := True;
          NoteError(APath, L('lock.held'));
          Exit;
        end;
    else
      NoteError(APath, SysErrorMessage(Code));
      Exit;
    end;
  end;
  {$ELSE}
  try
    ClearReadonly(APath);
    TFile.Delete(APath);
  except
    on E: Exception do
      NoteError(APath, E.Message);
  end;
  {$ENDIF}
end;

function TFileOpEngine.DeleteOwnedPath(const APath: string;
  APermanent: Boolean): Boolean;
begin
  while True do
  begin
    try
      DeletePathSync(APath, APermanent);
      Exit(True);
    except
      on E: EAbort do
        raise;
      on E: EOSError do
      begin
        { DeletePathCore уже показав діалог на 32/33. Другий раз не питаємо. }
        if IsSharingDeleteCode(E.ErrorCode) and (GetFileOpMode <> fomExplorer) then
        begin
          if FKind <> okDelete then
            FLockHalt := True;
          NoteError(APath, E.Message);
          Exit(False);
        end;
        if RetryAfterLock(APath, E.ErrorCode) then
          Continue;
        if FLockHalt then
          NoteError(APath, L('lock.held'))
        else
          NoteError(APath, E.Message);
        Exit(False);
      end;
      on E: Exception do
      begin
        NoteError(APath, E.Message);
        Exit(False);
      end;
    end;
  end;
end;

function TFileOpEngine.CopyOneFile(const ASrc, ADst: string): Boolean;
var
  InS, OutS: TStream;
  Buf: TBytes;
  N: Integer;
  Total, Done, Sz: Int64;
  Choice: TConflictChoice;
  Dest: string;
  Err: Cardinal;
  LiveTime: TDateTime;
  LiveKind: TLiveOpKind;
{$IFDEF MSWINDOWS}
  HIn, HOut: THandle;
  Again: Boolean;
{$ENDIF}
begin
  Result := False;
  CheckWait;
  Dest := ADst;
  { Тот же файл: перезапись обрежет его в ноль или удалит. Делаем копию рядом. }
  if SameOpPath(ASrc, Dest) then
    Dest := UniqueName(ASrc);
  if SameOpPath(ASrc, Dest) then
  begin
    IncSkipped;
    NotifyItem(ASrc, oisSkipped);
    Exit(False);
  end;
  if TFile.Exists(Dest) or TDirectory.Exists(Dest) then
  begin
    Choice := DecideConflict(ASrc, Dest);
    case Choice of
      ccSkip:
        begin
          IncSkipped;
          NotifyItem(ASrc, oisSkipped);
          Exit(False);
        end;
      ccAutoRename:
        Dest := UniqueName(Dest);
      ccRenameExisting:
        if not MoveExistingAside(Dest) then
        begin
          IncSkipped;
          NotifyItem(ASrc, oisSkipped);
          Exit(False);
        end;
      ccDefer:
        begin
          NotifyItem(ASrc, oisConflictPending);
          Exit(False);
        end;
    end;
  end;

  ForceDirectories(ExtractFilePath(Dest));
  if TFile.Exists(Dest) then
    ClearReadonly(Dest);
  Total := 0;
  try
    Total := TFile.GetSize(ASrc);
  except
  end;
  Publish(ASrc, 0, Total);
  Done := 0;
  FSkip := False;

  try
{$IFDEF MSWINDOWS}
    repeat
      Again := False;
      HIn := 0;
      HOut := 0;
      InS := nil;
      OutS := nil;
      try
        HIn := CreateFile(PChar(ASrc), GENERIC_READ,
          FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING,
          FILE_ATTRIBUTE_NORMAL or FILE_FLAG_SEQUENTIAL_SCAN, 0);
        if HIn = INVALID_HANDLE_VALUE then
        begin
          HIn := 0;
          Err := GetLastError;
          if RetryAfterLock(ASrc, Err) then
            Again := True
          else if FLockHalt then
          begin
            NoteError(ASrc, L('lock.held'));
            Exit(False);
          end
          else
          begin
            if IsFatalWinError(Err) then
              FFatal := True;
            raise Exception.Create(L('op.noaccess') + ': ' + ExtractFileName(ASrc));
          end;
        end
        else
        begin
          InS := THandleStream.Create(HIn);
          HOut := CreateFile(PChar(Dest), GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
            FILE_ATTRIBUTE_NORMAL or FILE_FLAG_SEQUENTIAL_SCAN, 0);
          if HOut = INVALID_HANDLE_VALUE then
          begin
            ClearReadonly(Dest);
            HOut := CreateFile(PChar(Dest), GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
              FILE_ATTRIBUTE_NORMAL or FILE_FLAG_SEQUENTIAL_SCAN, 0);
          end;
          if HOut = INVALID_HANDLE_VALUE then
          begin
            HOut := 0;
            Err := GetLastError;
            if RetryAfterLock(Dest, Err) then
              Again := True
            else if FLockHalt then
            begin
              NoteError(Dest, L('lock.held'));
              Exit(False);
            end
            else
            begin
              if IsFatalWinError(Err) then
                FFatal := True;
              raise Exception.Create(Lf('op.nocreate', [ExtractFileName(Dest)]));
            end;
          end
          else
          begin
            OutS := THandleStream.Create(HOut);
            if Total <= 0 then
            begin
              Sz := 0;
              if GetFileSizeEx(HIn, Sz) and (Sz > 0) then
              begin
                Total := Sz;
                Publish(ASrc, 0, Total);
              end;
            end;
            SetLength(Buf, CHUNK);
            repeat
              CheckWait;
              if FSkip then
                Break;
              N := InS.Read(Buf[0], Length(Buf));
              if N <= 0 then
                Break;
              OutS.WriteBuffer(Buf[0], N);
              Inc(Done, N);
              AddBytes(N);
              Publish(ASrc, Done, Total);
            until False;
          end;
        end;
      finally
        OutS.Free;
        if HOut <> 0 then
          CloseHandle(HOut);
        InS.Free;
        if HIn <> 0 then
          CloseHandle(HIn);
      end;
    until not Again;
{$ELSE}
    InS := TFileStream.Create(ASrc, fmOpenRead or fmShareDenyNone);
    try
      OutS := TFileStream.Create(Dest, fmCreate);
      try
        SetLength(Buf, CHUNK);
        repeat
          CheckWait;
          if FSkip then
            Break;
          N := InS.Read(Buf[0], Length(Buf));
          if N <= 0 then
            Break;
          OutS.WriteBuffer(Buf[0], N);
          Inc(Done, N);
          AddBytes(N);
          Publish(ASrc, Done, Total);
        until False;
      finally
        OutS.Free;
      end;
    finally
      InS.Free;
    end;
{$ENDIF}

    if FSkip then
    begin
      IncSkipped;
      if Done > 0 then
      begin
        FLock.Enter;
        try
          Dec(FSnap.TotalBytesDone, Done);
          if FSnap.TotalBytesDone < 0 then
            FSnap.TotalBytesDone := 0;
        finally
          FLock.Leave;
        end;
      end;
      if (Done > 0) and TFile.Exists(Dest) and not SameOpPath(Dest, ASrc) then
      try
        TFile.Delete(Dest);
      except
      end;
      NotifyItem(ASrc, oisSkipped);
      Exit(False);
    end;
    try
      TFile.SetLastWriteTime(Dest, TFile.GetLastWriteTime(ASrc));
    except
    end;
    try
      CopyAttrs(ASrc, Dest);
    except
    end;
    Result := True;
    try
      LiveTime := TFile.GetLastWriteTime(Dest);
    except
      LiveTime := 0;
    end;
    if FKind = okMove then
      LiveKind := lokMove
    else
      LiveKind := lokCopy;
    EmitLive(LiveKind, ASrc, Dest, True, False, Total, LiveTime);
    NotifyItem(ASrc, oisOk);
  except
    on E: EAbort do
      raise;
    on E: Exception do
    begin
      if Done > 0 then
      begin
        FLock.Enter;
        try
          Dec(FSnap.TotalBytesDone, Done);
          if FSnap.TotalBytesDone < 0 then
            FSnap.TotalBytesDone := 0;
        finally
          FLock.Leave;
        end;
      end;
      if (Done = 0) and TFile.Exists(Dest) and not SameOpPath(Dest, ASrc) then
      try
        TFile.Delete(Dest);
      except
      end;
      NoteError(ASrc, E.Message);
      Result := False;
    end;
  end;
end;

procedure TFileOpEngine.CopyOneDir(const ASrc, ADst: string; AMove: Boolean);
var
  F, D, Name, Child, Dest: string;
  Choice: TConflictChoice;
begin
  CheckWait;
  Dest := ADst;
  if TDirectory.Exists(Dest) then
  begin
    if DecideConflict(ASrc, Dest) = ccSkip then
    begin
      SkipExistingDir(ASrc);
      Exit;
    end;
  end
  else if TFile.Exists(Dest) then
  begin
    Choice := DecideConflict(ASrc, Dest);
    case Choice of
      ccSkip:
        begin
          IncSkipped;
          NotifyItem(ASrc, oisSkipped);
          Exit;
        end;
      ccAutoRename:
        Dest := UniqueName(Dest);
      ccRenameExisting:
        if not MoveExistingAside(Dest) then
        begin
          IncSkipped;
          NotifyItem(ASrc, oisSkipped);
          Exit;
        end;
      ccDefer:
        begin
          NotifyItem(ASrc, oisConflictPending);
          Exit;
        end;
    else
      Exit;
    end;
  end;
  ForceDirectories(Dest);
  if AMove then
    EmitLive(lokMove, ASrc, Dest, True, True, 0, 0)
  else
    EmitLive(lokCopy, ASrc, Dest, True, True, 0, 0);
  try
    for F in TDirectory.GetFiles(ASrc) do
    begin
      CheckWait;
      if FFatal then
        Abort;
      if FLockHalt then
        Exit;
      Name := TPath.GetFileName(F);
      if CopyOneFile(F, TPath.Combine(Dest, Name)) then
      begin
        IncDone;
        if AMove then
          DeleteOwned(F);
      end;
      if FLockHalt then
        Exit;
    end;
    for D in TDirectory.GetDirectories(ASrc) do
    begin
      if FLockHalt then
        Exit;
      Child := TPath.Combine(Dest, TPath.GetFileName(D));
      CopyOneDir(D, Child, AMove);
      if FLockHalt or FFatal then
        Exit;
    end;
    if AMove then
      TryRemoveEmptyDir(ASrc);
  except
    on E: EAbort do
      raise;
    on E: Exception do
    begin
      NoteError(ASrc, E.Message);
      if FFatal then
        raise;
    end;
  end;
end;

procedure TFileOpEngine.ArchiveAll;
var
  ZipPath: string;
  Choice: TConflictChoice;
  ReplaceDest: Boolean;
begin
  ZipPath := FDest;
  FLock.Enter;
  try
    FSnap.DestPath := ZipPath;
    FSnap.FileName := ExtractFileName(ZipPath);
  finally
    FLock.Leave;
  end;

  ReplaceDest := True;
  if TFile.Exists(ZipPath) or TDirectory.Exists(ZipPath) then
  begin
    if Length(FSources) > 0 then
      Choice := DecideConflict(FSources[0], ZipPath)
    else
      Choice := DecideConflict(ZipPath, ZipPath);
    case Choice of
      ccSkip:
        begin
          FLock.Enter;
          try
            Inc(FSnap.Skipped);
            FSnap.FilesDone := FSnap.FilesTotal;
          finally
            FLock.Leave;
          end;
          Exit;
        end;
      ccAutoRename:
        begin
          ZipPath := UniqueName(ZipPath);
          FDest := ZipPath;
          FLock.Enter;
          try
            FSnap.DestPath := ZipPath;
          finally
            FLock.Leave;
          end;
        end;
      ccRenameExisting:
        if not MoveExistingAside(ZipPath) then
        begin
          FLock.Enter;
          try
            Inc(FSnap.Skipped);
            FSnap.FilesDone := FSnap.FilesTotal;
          finally
            FLock.Leave;
          end;
          TouchView;
          Exit;
        end;
    else
      ReplaceDest := True;
    end;
  end;

  ForceDirectories(ExtractFilePath(ZipPath));
  PackToArchive(FSources, ZipPath, ReplaceDest);
end;

procedure TFileOpEngine.ProcessPath(const ASrc, ADestDir: string);
var
  Name, Dst, DiskOut: string;
  Moved, WasDir, DiskDelete, SrcRemoved, Held: Boolean;
  N, HeldBefore: Integer;
  Sz: Int64;
  Err: Cardinal;

  procedure PublishArchiveDisk(AKind: TLiveOpKind);
  var
    IsDir, IsFile: Boolean;
    LiveSize: Int64;
    LiveTime: TDateTime;
  begin
    if DiskOut = '' then
      Exit;
    IsDir := TDirectory.Exists(DiskOut);
    IsFile := TFile.Exists(DiskOut) and not IsDir;
    if not IsDir and not IsFile then
      Exit;
    if IsDir then
    begin
      LiveSize := 0;
      try
        LiveTime := TDirectory.GetLastWriteTime(DiskOut);
      except
        LiveTime := 0;
      end;
    end
    else
    begin
      try
        LiveSize := TFile.GetSize(DiskOut);
        LiveTime := TFile.GetLastWriteTime(DiskOut);
      except
        LiveSize := -1;
        LiveTime := 0;
      end;
    end;
    EmitLive(AKind, ASrc, DiskOut, True, IsDir, LiveSize, LiveTime);
  end;

begin
  CheckWait;
  if FFatal then
    Abort;
  if FLockHalt then
    Exit;
  Name := TPath.GetFileName(ExcludeTrailingPathDelimiter(ASrc));
  Dst := TPath.Combine(ADestDir, Name);
  if (FKind = okCopy) and SameOpPath(ASrc, Dst) then
    Dst := UniqueName(Dst)
  else if (FKind = okMove) and SameOpPath(ASrc, Dst) then
  begin
    IncSkipped;
    NotifyItem(ASrc, oisSkipped);
    Exit;
  end;
  FLock.Enter;
  try
    FSnap.SourcePath := ASrc;
    FSnap.DestPath := Dst;
    FSnap.FileName := Name;
  finally
    FLock.Leave;
  end;

  if (FKind in [okCopy, okMove]) and TDirectory.Exists(ASrc) and
     IsIntoSelf(ASrc, ADestDir) then
    raise Exception.Create(Lf('op.intoself', [Name]));

  if (FKind in [okCopy, okMove]) and ArchiveInvolved(ASrc, ADestDir) then
  begin
    try
      if FDeferred <> nil then
        HeldBefore := FDeferred.Count
      else
        HeldBefore := 0;
      DiskOut := CopyPathSync(ASrc, ADestDir);
      Held := (FDeferred <> nil) and (FDeferred.Count > HeldBefore);
      { Тихий режим відклав ім'я. Файл ще не на диску: пише ApplyOneDeferred. }
      if Held and (DiskOut = '') then
        Exit;
      SrcRemoved := False;
      if (FKind = okMove) and not FCancel and not Held then
      begin
        if not DeleteOwnedPath(ASrc, True) then
        begin
          PublishArchiveDisk(lokCopy);
          Exit;
        end;
        SrcRemoved := True;
      end;
      N := CountFilesQuick(ASrc);
      if N <= 0 then
        N := 1;
      EnsureFiles(N);
      AddDoneCount(N);
      if SrcRemoved then
        PublishArchiveDisk(lokMove)
      else
        PublishArchiveDisk(lokCopy);
    except
      on E: EAbort do
        raise;
      on E: Exception do
        NoteError(ASrc, E.Message);
    end;
    Exit;
  end;
  if (FKind = okDelete) and ArchiveInvolved(ASrc, '') then
  begin
    if FArchiveBatched then
      Exit;
    if DeleteOwnedPath(ASrc, True) then
    begin
      EmitLive(lokDelete, ASrc, '', True, False, -1, 0);
      IncDone;
    end;
    Exit;
  end;

  { Диск удаляем тихой оболочкой даже если ACL прячет атрибуты. }
  DiskDelete := False;
  if FKind = okDelete then
    DiskDelete := DiskDeleteTarget(ASrc);
  if not DiskDelete then
  begin
    if not TFile.Exists(ASrc) and not TDirectory.Exists(ASrc) then
    begin
      try
        if Assigned(FSpecialCopy) and (FKind in [okCopy, okMove, okArchive]) then
        begin
          Publish(ASrc, 0, 0);
          FSpecialCopy(ASrc, ADestDir);
          if (FKind = okMove) and not FCancel then
            if not DeleteOwnedPath(ASrc, True) then
              Exit;
        end
        else if Assigned(FSpecialCopy) and (FKind = okDelete) then
        begin
          Publish(ASrc, 0, 0);
          FSpecialCopy(ASrc, '');
        end;
        IncDone;
      except
        on E: EAbort do
          raise;
        on E: Exception do
          NoteError(ASrc, E.Message);
      end;
      Exit;
    end;
  end;

  case FKind of
    okCopy:
      if TDirectory.Exists(ASrc) then
        CopyOneDir(ASrc, Dst, False)
      else if CopyOneFile(ASrc, Dst) then
        IncDone;
    okMove:
      begin
        Moved := False;
        if SameVolume(ASrc, ADestDir) and not TFile.Exists(Dst) and
           not TDirectory.Exists(Dst) then
        begin
          ForceDirectories(ADestDir);
          N := CountFilesQuick(ASrc);
          if N <= 0 then
            N := 1;
          Sz := 0;
          if TFile.Exists(ASrc) then
          try
            Sz := TFile.GetSize(ASrc);
          except
          end;
          WasDir := TDirectory.Exists(ASrc);
          EnsureFiles(N);
          Publish(ASrc, 0, Sz);
          {$IFDEF MSWINDOWS}
          repeat
            Moved := RenameFile(ASrc, Dst);
            if Moved then
              Break;
            Err := GetLastError;
            if RetryAfterLock(ASrc, Err) then
              Continue;
            if FLockHalt then
            begin
              NoteError(ASrc, L('lock.held'));
              Exit;
            end;
            Break;
          until False;
          {$ELSE}
          Moved := RenameFile(ASrc, Dst);
          {$ENDIF}
          if Moved then
          begin
            EmitLive(lokMove, ASrc, Dst, True, WasDir, Sz, 0);
            AddDoneCount(N);
            if Sz > 0 then
              AddBytes(Sz);
          end;
        end;
        if not Moved then
        begin
          if TDirectory.Exists(ASrc) then
            CopyOneDir(ASrc, Dst, True)
          else if CopyOneFile(ASrc, Dst) then
          begin
            IncDone;
            DeleteOwned(ASrc);
            if FLockHalt then
              Exit;
          end;
        end;
      end;
    okDelete:
      begin
        Publish(ASrc, 0, 0);
        if DiskDeleteTarget(ASrc) then
          DeleteDiskRoot(ASrc)
        else
        begin
          N := CountFilesQuick(ASrc);
          if N <= 0 then
            N := 1;
          EnsureFiles(N);
          if DeleteOwnedPath(ASrc, FPermanent) then
          begin
            EmitLive(lokDelete, ASrc, '', True, False, -1, 0);
            AddDoneCount(N);
          end;
          if FLockHalt then
            Exit;
        end;
      end;
    okArchive:
      begin
        Publish(ASrc, 0, 0);
        try
          if Assigned(FSpecialCopy) then
            FSpecialCopy(ASrc, FDest);
          IncDone;
        except
          on E: EAbort do
            raise;
          on E: Exception do
            NoteError(ASrc, E.Message);
        end;
      end;
  end;
end;

procedure TFileOpEngine.RememberConflict(const ASrc, ADst: string);
var
  It: TConflictItem;
  I: Integer;
begin
  if FDeferred = nil then
    Exit;
  for I := 0 to FDeferred.Count - 1 do
    if SameText(FDeferred[I].SourcePath, ASrc) and
       SameText(FDeferred[I].DestPath, ADst) then
      Exit;
  It := Default(TConflictItem);
  It.SourcePath := ASrc;
  It.DestPath := ADst;
  It.SourceSize := SafeFileSize(ASrc);
  It.DestSize := SafeFileSize(ADst);
  It.SourceTime := SafeFileTime(ASrc);
  It.DestTime := SafeFileTime(ADst);
  It.SourceIsDir := TDirectory.Exists(ASrc) and not TFile.Exists(ASrc);
  It.DestIsDir := TDirectory.Exists(ADst) and not TFile.Exists(ADst);
  FDeferred.Add(It);
end;

function TFileOpEngine.CoversDeferred(const APath: string): Boolean;
var
  I: Integer;
  P, S: string;
begin
  Result := False;
  if (FDeferred = nil) or (APath = '') then
    Exit;
  P := ExcludeTrailingPathDelimiter(APath);
  for I := 0 to FDeferred.Count - 1 do
  begin
    S := ExcludeTrailingPathDelimiter(FDeferred[I].SourcePath);
    if SameText(S, P) or StartsText(IncludeTrailingPathDelimiter(P), S) then
      Exit(True);
  end;
end;

function IsArchiveFileToDisk(const ASrc, ADest: string): Boolean;
var
  Z, Inner: string;
begin
  Result := SplitArchivePath(ASrc, Z, Inner) and (Inner <> '') and
    (ExtractFilePath(ADest) <> '') and
    not ArchiveInvolved('', ExtractFilePath(ADest));
end;

procedure TFileOpEngine.ApplyOneDeferred(const AIt: TConflictItem;
  AAct: TConflictAction);
var
  Dest, P, Root, S, Z, Inner: string;

  function NextArchiveName(const APath: string): string;
  var
    Dir, Name, Ext: string;
    I: Integer;
  begin
    Result := '';
    Dir := ExtractFilePath(APath);
    if Dir = '' then
      Exit;
    Name := ChangeFileExt(ExtractFileName(APath), '');
    Ext := ExtractFileExt(APath);
    I := 2;
    repeat
      Result := TPath.Combine(Dir, Format('%s (%d)%s', [Name, I, Ext]));
      Inc(I);
    until not ArchivePathExists(Result);
  end;

  procedure EmitArchiveWrite(AKind: TLiveOpKind);
  var
    LiveSize: Int64;
    LiveTime: TDateTime;
    IsDir: Boolean;
  begin
    if Dest = '' then
      Exit;
    IsDir := TDirectory.Exists(AIt.SourcePath) and not TFile.Exists(AIt.SourcePath);
    if IsDir then
    begin
      LiveSize := 0;
      try
        LiveTime := TDirectory.GetLastWriteTime(AIt.SourcePath);
      except
        LiveTime := 0;
      end;
    end
    else
    begin
      LiveSize := -1;
      LiveTime := 0;
      if TFile.Exists(AIt.SourcePath) then
      try
        LiveSize := TFile.GetSize(AIt.SourcePath);
        LiveTime := TFile.GetLastWriteTime(AIt.SourcePath);
      except
        LiveSize := -1;
        LiveTime := 0;
      end;
    end;
    EmitLive(AKind, AIt.SourcePath, Dest, True, IsDir, LiveSize, LiveTime);
  end;

  procedure EmitDiskFile(AKind: TLiveOpKind);
  var
    LiveSize: Int64;
    LiveTime: TDateTime;
  begin
    if (Dest = '') or not TFile.Exists(Dest) or TDirectory.Exists(Dest) then
      Exit;
    try
      LiveSize := TFile.GetSize(Dest);
      LiveTime := TFile.GetLastWriteTime(Dest);
    except
      LiveSize := -1;
      LiveTime := 0;
    end;
    EmitLive(AKind, AIt.SourcePath, Dest, True, False, LiveSize, LiveTime);
  end;

begin
  CheckWait;
  if AAct = caSkip then
  begin
    IncSkipped;
    NotifyItem(AIt.SourcePath, oisSkipped);
    Exit;
  end;
  Dest := AIt.DestPath;
  { Ім'я всередині архіву. CopyOneFile створив би порожній каталог на диску. }
  if SplitArchivePath(Dest, Z, Inner) and (Z <> '') and (Inner <> '') then
  begin
    FForceChoice := True;
    FForcedChoice := ccOverwrite;
    try
      try
        if AAct = caAutoName then
        begin
          Dest := NextArchiveName(Dest);
          if Dest = '' then
            raise Exception.Create(Lf('ops.noname',
              [TPath.GetFileName(AIt.SourcePath)]));
        end;
        WriteChosenArchivePath(AIt.SourcePath, Dest);
      except
        on E: EAbort do
          raise;
        on E: Exception do
        begin
          NoteError(AIt.SourcePath, E.Message);
          NotifyItem(AIt.SourcePath, oisError);
          Exit;
        end;
      end;
      if (FKind = okMove) and not FCancel then
      begin
        if not DeleteOwnedPath(AIt.SourcePath, True) then
        begin
          EmitArchiveWrite(lokCopy);
          Exit;
        end;
        EmitArchiveWrite(lokMove);
      end
      else
        EmitArchiveWrite(lokCopy);
      IncDone;
      NotifyItem(AIt.SourcePath, oisOk);
    finally
      FForceChoice := False;
    end;
    Exit;
  end;
  if AAct = caAutoName then
  begin
    Dest := UniqueName(AIt.DestPath);
    if Dest = '' then
    begin
      NoteError(AIt.SourcePath, Lf('ops.noname', [TPath.GetFileName(AIt.SourcePath)]));
      NotifyItem(AIt.SourcePath, oisError);
      Exit;
    end;
  end;
  { Відкладений файл з архіву. CopyOneFile відкрив би zip\ім'я як диск. }
  if IsArchiveFileToDisk(AIt.SourcePath, Dest) then
  begin
    try
      ClearReadonly(Dest);
      if not ExtractArchiveItemToFile(AIt.SourcePath, Dest) then
        raise Exception.Create(Lf('arch.extract', [TPath.GetFileName(Dest)]));
    except
      on E: EAbort do
        raise;
      on E: Exception do
      begin
        NoteError(AIt.SourcePath, E.Message);
        NotifyItem(AIt.SourcePath, oisError);
        Exit;
      end;
    end;
    if (FKind = okMove) and not FCancel then
    begin
      if not DeleteOwnedPath(AIt.SourcePath, True) then
      begin
        EmitDiskFile(lokCopy);
        Exit;
      end;
      EmitDiskFile(lokMove);
    end
    else
      EmitDiskFile(lokCopy);
    IncDone;
    NotifyItem(AIt.SourcePath, oisOk);
    Exit;
  end;
  FForceChoice := True;
  FForcedChoice := ccOverwrite;
  try
    if TDirectory.Exists(AIt.SourcePath) and not TFile.Exists(AIt.SourcePath) then
      CopyOneDir(AIt.SourcePath, Dest, FKind = okMove)
    else if CopyOneFile(AIt.SourcePath, Dest) then
    begin
      IncDone;
      if (FKind = okMove) and not FCancel then
      begin
        DeleteOwned(AIt.SourcePath);
        if FLockHalt or TFile.Exists(AIt.SourcePath) then
          Exit;
        Root := '';
        for S in FSources do
        begin
          P := ExcludeTrailingPathDelimiter(S);
          if SameText(P, ExcludeTrailingPathDelimiter(AIt.SourcePath)) then
            Continue;
          if StartsText(IncludeTrailingPathDelimiter(P), AIt.SourcePath) then
            Root := P;
        end;
        if Root <> '' then
        begin
          P := ExcludeTrailingPathDelimiter(ExtractFileDir(AIt.SourcePath));
          while (P <> '') and
                (SameText(P, Root) or
                 StartsText(IncludeTrailingPathDelimiter(Root), P)) do
          begin
            if not TryRemoveEmptyDir(P) then
              Break;
            if SameText(P, Root) then
              Break;
            P := ExcludeTrailingPathDelimiter(ExtractFileDir(P));
          end;
        end;
      end;
    end;
  finally
    FForceChoice := False;
  end;
end;

procedure TFileOpEngine.ResolveDeferred;
var
  Ev: TEvent;
  Ok: Boolean;
  Acts: TArray<TConflictAction>;
  Items: TArray<TConflictItem>;
  Fn: TFileOpBatchConflictFunc;
  I: Integer;
begin
  if (FDeferred = nil) or (FDeferred.Count = 0) or FCancel then
    Exit;
  Items := FDeferred.ToArray;
  Fn := OnBatchConflict;
  Ok := False;
  SetLength(Acts, 0);
  if not Assigned(Fn) then
  begin
    for I := 0 to High(Items) do
    begin
      IncSkipped;
      NotifyItem(Items[I].SourcePath, oisSkipped);
    end;
  end
  else
  begin
    Ev := TEvent.Create(nil, True, False, '');
    try
      TThread.Queue(nil,
        procedure
        begin
          try
            Ok := Fn(Items, Acts);
          finally
            Ev.SetEvent;
          end;
        end);
      Ev.WaitFor(INFINITE);
    finally
      Ev.Free;
    end;
    if FCancel or not Ok then
    begin
      for I := 0 to High(Items) do
      begin
        IncSkipped;
        NotifyItem(Items[I].SourcePath, oisSkipped);
      end;
    end
    else
      for I := 0 to High(Items) do
      begin
        CheckWait;
        if FCancel or FLockHalt then
        begin
          IncSkipped;
          NotifyItem(Items[I].SourcePath, oisSkipped);
        end
        else if I <= High(Acts) then
          ApplyOneDeferred(Items[I], Acts[I])
        else
        begin
          IncSkipped;
          NotifyItem(Items[I].SourcePath, oisSkipped);
        end;
      end;
  end;
  if FDeferredRoots <> nil then
  begin
    for I := 0 to FDeferredRoots.Count - 1 do
      NotifyItem(FDeferredRoots[I], oisOk);
    FDeferredRoots.Clear;
  end;
  FDeferred.Clear;
end;

procedure TFileOpEngine.DeleteArchiveBatch;
var
  Paths: TArray<string>;
  Done: TDictionary<string, Boolean>;
  I, N: Integer;
begin
  N := 0;
  SetLength(Paths, Length(FSources));
  for I := 0 to High(FSources) do
    if ArchiveInvolved(FSources[I], '') then
    begin
      Paths[N] := FSources[I];
      Inc(N);
    end;
  SetLength(Paths, N);
  if N = 0 then
    Exit;
  FArchiveBatched := True;
  Done := TDictionary<string, Boolean>.Create;
  try
    try
      DeleteArchiveEntries(Paths,
        procedure(ADone: TArray<string>)
        var
          S: string;
        begin
          for S in ADone do
          begin
            if (S = '') or Done.ContainsKey(S) then
              Continue;
            Done.Add(S, True);
            Publish(S, 0, 0);
            EmitLive(lokDelete, S, '', True, False, -1, 0);
            IncDone;
          end;
        end);
    except
      on E: EAbort do
        raise;
      on E: Exception do
        for I := 0 to High(Paths) do
          if not Done.ContainsKey(Paths[I]) then
            NoteError(Paths[I], E.Message);
    end;
  finally
    Done.Free;
  end;
end;

procedure TFileOpEngine.Run;
var
  I, Files: Integer;
  Bytes, FileAt: Int64;
  Src, DestDir, LastName: string;
  Ok: Boolean;
  Err: string;
begin
  FileLockReset;
  FLockHalt := False;
  FArchiveBatched := False;
  Ok := True;
  Err := '';
  FileAt := 0;
  LastName := '';
  FElevateCancelled := False;
  if FElevate <> nil then
    FElevate.Clear;
  if FElevateFiles <> nil then
    FElevateFiles.Clear;
  SetArchiveHooks(
    procedure(const AName: string; ADelta, AFileSize: Int64)
    begin
      { Колбэк даёт дельту куска, не позицию. Publish(0, размер) на каждом
        куске заставляет NoteFloor прибавлять весь файл заново. }
      if (AName <> '') and not SameText(AName, LastName) then
      begin
        LastName := AName;
        FileAt := 0;
      end;
      if ADelta > 0 then
      begin
        FileAt := FileAt + ADelta;
        if (AFileSize > 0) and (FileAt > AFileSize) then
          FileAt := AFileSize;
        AddBytes(ADelta);
      end;
      if AName <> '' then
        Publish(AName, FileAt, AFileSize);
    end,
    function(const ASrc, ADst: string; ASrcSize, ADstSize: Int64;
      ASrcTime, ADstTime: TDateTime; ADestIsDir: Boolean): TArcConflict
    var
      C: TConflictChoice;
    begin
      if ADestIsDir and not FForceChoice then
      begin
        if FConflictRule in [ocrRenameNew, ocrRenameExisting] then
          Exit(acEnter);
        if FConflictRule = ocrSkipAll then
          Exit(acSkip);
      end;
      C := DecideConflictKnown(ASrc, ADst, ASrcSize, ADstSize, ASrcTime, ADstTime);
      case C of
        ccSkip, ccDefer:
          Result := acSkip;
        ccAutoRename:
          Result := acRename;
        ccRenameExisting:
          Result := acRenameExisting;
        ccCancel:
          Result := acCancel;
      else
        Result := acOverwrite;
      end;
    end,
    procedure
    begin
      CheckWait;
    end);
  try
    SetPhase(opScan, L('op.scan'));
    Files := 0;
    Bytes := 0;
    for Src in FSources do
      ScanPath(Src, Files, Bytes);
    FLock.Enter;
    try
      FSnap.FilesTotal := Files;
      FSnap.MeasuredBytes := Bytes;
      FSnap.TotalBytesTotal := Bytes;
    finally
      FLock.Leave;
    end;
    SetPhase(opReady, Lf('op.ready', [Files, FormatOpBytes(Bytes)]));

    while not FStarted and not FCancel do
      Sleep(30);
    if FCancel then
      Abort;

    SetPhase(opRun, FileOpKindCaption(FKind));
    FTickStart := Now;
    FRunStart := Now;
    FBytesAtTick := 0;
    DestDir := FDest;
    if FKind = okArchive then
      ArchiveAll
    else if Assigned(FBatchWork) then
    begin
      FBatchWork();
      FLock.Enter;
      try
        FSnap.FilesDone := FSnap.FilesTotal;
        FSnap.TotalBytesDone := FSnap.TotalBytesTotal;
      finally
        FLock.Leave;
      end;
    end
    else
    begin
      if FKind = okDelete then
        DeleteArchiveBatch;
      for I := 0 to High(FSources) do
      begin
        CheckWait;
        if FFatal or FLockHalt then
          Break;
        try
          ProcessPath(FSources[I], DestDir);
          if FLockHalt then
            Break;
          { Корень обработан — снять выделение. Спорное имя ждёт окна в конце. }
          if FKind in [okCopy, okMove] then
          begin
            if CoversDeferred(FSources[I]) then
            begin
              if FDeferredRoots.IndexOf(FSources[I]) < 0 then
                FDeferredRoots.Add(FSources[I]);
            end
            else
              NotifyItem(FSources[I], oisOk);
          end;
        except
          on E: EAbort do
          begin
            if FKind in [okCopy, okMove] then
              NotifyItem(FSources[I], oisSkipped);
            raise;
          end;
          on E: Exception do
          begin
            NoteError(FSources[I], E.Message);
            if FKind in [okCopy, okMove] then
              NotifyItem(FSources[I], oisError);
            if FFatal or FLockHalt then
              Break;
          end;
        end;
      end;
      if FDeferConflicts and not FCancel and not FLockHalt then
        ResolveDeferred;
    end;
    if (FKind = okDelete) and not FLockHalt and (FElevate <> nil) and
       (FElevate.Count > 0) then
    begin
      if FCancel then
        Abort
      else
        FlushElevate;
    end;
    FLock.Enter;
    try
      if FElevateCancelled and (FSnap.Errors = 0) then
      begin
        Ok := False;
        Err := L('op.cancelled');
        FSnap.Phase := opCancel;
        FSnap.Status := Err;
      end
      else if FSnap.Errors > 0 then
      begin
        Ok := False;
        Err := Lf('op.errors', [FSnap.Errors]);
        if FErrorList.Count > 0 then
          Err := Err + ' — ' + FErrorList[0];
        if FErrorList.Count > 1 then
          Err := Err + Format(' (+%d)', [FErrorList.Count - 1]);
        SetPhase(opDone, Err);
      end
      else
        SetPhase(opDone, L('op.done'));
    finally
      FLock.Leave;
    end;
  except
    on E: EAbort do
    begin
      Ok := False;
      Err := L('op.cancelled');
      SetPhase(opCancel, L('op.cancelled'));
    end;
    on E: Exception do
    begin
      Ok := False;
      Err := E.Message;
      SetPhase(opFail, E.Message);
    end;
  end;
  ClearArchiveHooks;
  TThread.Queue(nil,
    procedure
    begin
      if Assigned(OnDone) then
        OnDone(Ok, Err);
    end);
end;

initialization
  GTrackLock := TCriticalSection.Create;
  GTracks := TObjectList<TOpTrack>.Create(True);
  GTrackNext := 0;

finalization
  FreeAndNil(GTracks);
  FreeAndNil(GTrackLock);

end.
