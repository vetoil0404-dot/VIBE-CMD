unit uDirWatcher;

{
  Наблюдение за каталогом через Directory Change Notifications
  (FindFirstChangeNotification / FindNextChangeNotification).
}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.IOUtils
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

type
  TDirChangeNotify = reference to procedure(const APath: string);

  TDirWatcher = class
  private
    FPath: string;
    FOnChange: TDirChangeNotify;
    FOnLost: TNotifyEvent;
    FThread: TThread;
    FStopEvent: TEvent;
    FRemote: Boolean;
    FNeedsRetry: Boolean;
    procedure StopThread;
    procedure FireChange;
    procedure NoteStopped;
    function GetNeedsRetry: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Watch(const APath: string);
    procedure Stop;
    property OnChange: TDirChangeNotify read FOnChange write FOnChange;
    { Поток умер сам: каталог надо перечитать и слежение поднять заново. }
    property OnLost: TNotifyEvent read FOnLost write FOnLost;
    property Path: string read FPath;
    { Тип тома ещё не известен, либо поток слежения уже завершился. }
    property NeedsRetry: Boolean read GetNeedsRetry;
  end;

implementation

uses
  uFileModel;

type
  TDirWatchThread = class(TThread)
  private
    FOwner: TDirWatcher;
    FPath: string;
    FStopEvent: THandle;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TDirWatcher; const APath: string; AStopEvent: THandle);
    procedure Detach;
  end;

constructor TDirWatchThread.Create(AOwner: TDirWatcher; const APath: string;
  AStopEvent: THandle);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FOwner := AOwner;
  FPath := APath;
  FStopEvent := AStopEvent;
end;

procedure TDirWatchThread.Detach;
begin
  FOwner := nil;
  Terminate;
end;

procedure TDirWatchThread.Execute;
{$IFDEF MSWINDOWS}
const
  { Без ATTRIBUTES: Thumbs.db и desktop.ini иначе сыпят ложные срабатывания. }
  NotifyFilter = FILE_NOTIFY_CHANGE_FILE_NAME or
                 FILE_NOTIFY_CHANGE_DIR_NAME or
                 FILE_NOTIFY_CHANGE_SIZE or
                 FILE_NOTIFY_CHANGE_LAST_WRITE;
  { Тишина после пачки. Хвост дочитывается отдельным сигналом. }
  QuietMs = 120;
  { Пока программа пишет без паузы, список всё равно обновляется. }
  BurstMs = 400;
var
  ChangeHandle: THandle;
  Handles: array[0..1] of THandle;
  WaitRes: DWORD;
  BurstTick: Cardinal;

  procedure Signal;
  begin
    if FOwner = nil then
      Exit;
    Queue(procedure
      begin
        if Assigned(FOwner) then
          FOwner.FireChange;
      end);
  end;

  function OpenWatch: Boolean;
  begin
    if (ChangeHandle <> 0) and (ChangeHandle <> INVALID_HANDLE_VALUE) then
      FindCloseChangeNotification(ChangeHandle);
    ChangeHandle := FindFirstChangeNotification(PChar(FPath), False, NotifyFilter);
    Result := ChangeHandle <> INVALID_HANDLE_VALUE;
    if Result then
      Handles[0] := ChangeHandle;
  end;

  function Rearm: Boolean;
  begin
    Result := FindNextChangeNotification(ChangeHandle);
    if Result then
      Exit;
    { Буфер ядра переполнен или хэндл умер. Иначе пачка файлов теряется. }
    Signal;
    Result := OpenWatch;
  end;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  ChangeHandle := INVALID_HANDLE_VALUE;
  try
    if not OpenWatch then
      Exit;
    Handles[1] := FStopEvent;
    while not Terminated do
    begin
      WaitRes := WaitForMultipleObjects(2, @Handles[0], False, INFINITE);
      if Terminated or (WaitRes = WAIT_OBJECT_0 + 1) or (WaitRes = WAIT_FAILED) then
        Break;
      if WaitRes <> WAIT_OBJECT_0 then
        Continue;
      if not Rearm then
        Break;
      { Первое изменение не ждёт тишины: файл должен появиться сразу. }
      Signal;
      BurstTick := GetTickCount;
      repeat
        WaitRes := WaitForMultipleObjects(2, @Handles[0], False, QuietMs);
        if Terminated or (WaitRes = WAIT_OBJECT_0 + 1) or (WaitRes = WAIT_FAILED) then
          Break;
        if WaitRes <> WAIT_OBJECT_0 then
          Break;
        if not Rearm then
        begin
          WaitRes := WAIT_FAILED;
          Break;
        end;
        if Cardinal(GetTickCount - BurstTick) >= BurstMs then
        begin
          Signal;
          BurstTick := GetTickCount;
        end;
      until False;
      if Terminated or (WaitRes = WAIT_OBJECT_0 + 1) or (WaitRes = WAIT_FAILED) then
        Break;
      Signal;
    end;
  finally
    if (ChangeHandle <> 0) and (ChangeHandle <> INVALID_HANDLE_VALUE) then
      FindCloseChangeNotification(ChangeHandle);
    if not Terminated then
      Queue(procedure
        begin
          if Assigned(FOwner) then
            FOwner.NoteStopped;
        end);
  end;
  {$ENDIF}
end;

{ TDirWatcher }

constructor TDirWatcher.Create;
begin
  inherited Create;
  FStopEvent := TEvent.Create(nil, True, False, '');
end;

destructor TDirWatcher.Destroy;
begin
  FOnChange := nil;
  FOnLost := nil;
  Stop;
  FStopEvent.Free;
  inherited;
end;

procedure TDirWatcher.StopThread;
var
  T: TThread;
  Remote: Boolean;
begin
  if FThread = nil then
    Exit;
  T := FThread;
  FThread := nil;
  Remote := FRemote;
  TDirWatchThread(T).Detach;
  if Assigned(FStopEvent) then
    FStopEvent.SetEvent;
  if not Remote then
  begin
    T.WaitFor;
    T.Free;
    if Assigned(FStopEvent) then
      FStopEvent.ResetEvent;
    Exit;
  end;
  if T.Finished then
  begin
    T.Free;
    if Assigned(FStopEvent) then
      FStopEvent.ResetEvent;
    Exit;
  end;
  { FindFirstChangeNotification по сети может не вернуться. Поток держит
    старый хэндл события, новый — для следующего Watch. }
  T.FreeOnTerminate := True;
  FStopEvent := TEvent.Create(nil, True, False, '');
end;

procedure TDirWatcher.Stop;
begin
  FNeedsRetry := False;
  StopThread;
  FPath := '';
end;

procedure TDirWatcher.Watch(const APath: string);
var
  Norm: string;
  Remote, Live: Boolean;
begin
  FNeedsRetry := False;
  Norm := ExcludeTrailingPathDelimiter(APath);
  Live := Assigned(FThread) and not FThread.Finished;
  if SameText(Norm, FPath) and Live then
    Exit;

  StopThread;
  FPath := Norm;
  FRemote := False;
  if FPath = '' then
    Exit;
  { Неизвестный тип — не remote. UiSkipNetworkTouch на UI в этом случае
    True, и прежний выход гасил слежение насовсем: повторного Watch не было. }
  if not DriveTouchKnown(FPath, Remote) then
  begin
    FNeedsRetry := True;
    FPath := '';
    Exit;
  end;
  if Remote then
  begin
    FRemote := True;
    FPath := '';
    Exit;
  end;
  if not TDirectory.Exists(FPath) then
  begin
    FPath := '';
    Exit;
  end;

  FStopEvent.ResetEvent;
  if Length(Norm) <= 3 then
    Norm := IncludeTrailingPathDelimiter(Norm);
  FThread := TDirWatchThread.Create(Self, Norm, FStopEvent.Handle);
end;

procedure TDirWatcher.FireChange;
begin
  if Assigned(FOnChange) and (FPath <> '') then
    FOnChange(FPath);
end;

procedure TDirWatcher.NoteStopped;
begin
  if FPath = '' then
    Exit;
  FNeedsRetry := True;
  if Assigned(FOnLost) then
    FOnLost(Self);
end;

function TDirWatcher.GetNeedsRetry: Boolean;
begin
  Result := FNeedsRetry or
    (Assigned(FThread) and FThread.Finished and (FPath <> ''));
end;

end.
