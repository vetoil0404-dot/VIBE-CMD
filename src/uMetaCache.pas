unit uMetaCache;

{
  Для плиток: размер картинки (1200×1600) и длительность медиа (00:15).
  Чтение в фоне через заголовок файла, SVG/Lottie/EMF/WMF/PDF/AI и IPropertyStore.
  UI не блокируется.
}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.SyncObjs;

const
  { Файл в архіві більший за це не дістаємо: плитка лишається іконкою, QV не відкриває. }
  AudioArchiveMaxBytes = Int64(48) * 1024 * 1024;

function FormatMediaClock(ASeconds: Double): string;
function IsImageMetaExt(const AExt: string): Boolean;
function IsAudioMetaExt(const AExt: string): Boolean;
function IsVideoMetaExt(const AExt: string): Boolean;
function IsMediaMetaExt(const AExt: string): Boolean;
function ProbeMediaDuration(const APath: string): Double;
function ProbeVideoFrameSeconds(const APath: string): Double;
{ AMaxSeconds = 0 и AMaxMs = 0 читают файл целиком (полная волна QV).
  Иначе только начало и не дольше AMaxMs. Пустой массив: не открылся или не успел. }
function BuildWavePeaks(const APath: string; ACount: Integer;
  AMaxSeconds: Double = 0; AMaxMs: Cardinal = 0): TArray<Single>;

type
  TAudioInfo = record
    Title: string;
    Artist: string;
    Bitrate: Integer;
    Duration: Double;
    Format: string;
  end;

function ReadAudioInfo(const APath: string): TAudioInfo;
function ExportMediaClip(const ASrc, ADst: string; AStart, AEnd: Double;
  AVideo: Boolean; out AError: string): Boolean;
function ExportVideoFrame(const ASrc, ADst: string; ASeconds: Double;
  AQuality: Integer; out AError: string): Boolean; overload;
function ExportVideoFrame(const ASrc, ADst: string; ASeconds: Double;
  AQuality: Integer; const AVf: string; out AError: string): Boolean; overload;
function ExportAudioOnly(const ASrc, ADst: string; AStart, AEnd: Double;
  ABitrate: Integer; out AError: string): Boolean;
function ExportClipCopy(const ASrc, ADst: string; AStart, AEnd: Double;
  out AError: string): Boolean;
function ExportClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; out AError: string): Boolean; overload;
function ExportClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; const AVf: string; out AError: string): Boolean; overload;
function PlanAudioExport(const ASrc, ADst: string; AStart, AEnd: Double;
  ABitrate: Integer; out AExe, AParams, ADest, AError: string): Boolean;
function PlanClipCopy(const ASrc, ADst: string; AStart, AEnd: Double;
  out AExe, AParams, AError: string): Boolean;
function PlanClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; const AVf: string; out AExe, AParams, AError: string): Boolean;
function FindFfmpeg: string;

type
  TMetaCache = class
  private
    FLock: TCriticalSection;
    FItems: TDictionary<string, string>;
    FPending: TDictionary<string, Boolean>;
    FQueue: TQueue<string>;
    FBusy: Integer;
    FGeneration: Integer;
    FShuttingDown: Boolean;
    procedure Pump;
    procedure StartJob(const APath: string);
  public
    constructor Create;
    destructor Destroy; override;
    function TryGet(const APath: string; out AText: string): Boolean;
    procedure RequestAsync(const APath: string);
    function HasWork: Boolean;
    function Generation: Integer;
    procedure Invalidate(const APath: string);
    procedure Shutdown;
    function Quiescent: Boolean;
  end;

var
  GlobalMetaCache: TMetaCache;

implementation

uses
  System.IOUtils, System.Math, System.StrUtils, uLang, uThumbCache, uVecPreview,
  uPdfium
  {$IFDEF MSWINDOWS}, Winapi.Windows, Winapi.ActiveX, Winapi.ShlObj{$ENDIF};

const
  PKEY_ImageW: TPropertyKey = (fmtid: '{6444048F-4C8B-11D1-8B70-080036B11A03}'; pid: 3);
  PKEY_ImageH: TPropertyKey = (fmtid: '{6444048F-4C8B-11D1-8B70-080036B11A03}'; pid: 4);
  PKEY_VideoW: TPropertyKey = (fmtid: '{64440491-4C8B-11D1-8B70-080036B11A03}'; pid: 3);
  PKEY_VideoH: TPropertyKey = (fmtid: '{64440491-4C8B-11D1-8B70-080036B11A03}'; pid: 4);
  PKEY_Duration: TPropertyKey = (fmtid: '{64440490-4C8B-11D1-8B70-080036B11A03}'; pid: 3);
  GPS_BESTEFFORT = $40;
  MaxWorkers = 2;

function FormatMediaClock(ASeconds: Double): string;
var
  T: Integer;
begin
  if ASeconds < 0 then
    ASeconds := 0;
  T := Round(ASeconds);
  if T >= 3600 then
    Result := Format('%d:%.2d:%.2d', [T div 3600, (T div 60) mod 60, T mod 60])
  else
    Result := Format('%.2d:%.2d', [T div 60, T mod 60]);
end;


function IsImageMetaExt(const AExt: string): Boolean;
begin
  Result := MatchText(AExt, ['.jpg', '.jpeg', '.jpe', '.jfif', '.png', '.bmp',
    '.gif', '.tif', '.tiff', '.webp', '.ico', '.heic', '.heif', '.jxl', '.tga',
    '.avif', '.psd', '.psb', '.svg', '.svgz']);
end;

function IsAudioMetaExt(const AExt: string): Boolean;
begin
  Result := MatchText(AExt, ['.mp3', '.wav', '.flac', '.wma', '.aac', '.ogg',
    '.m4a', '.opus', '.mid', '.midi']);
end;

function IsVideoMetaExt(const AExt: string): Boolean;
begin
  Result := MatchText(AExt, ['.mp4', '.mkv', '.avi', '.wmv', '.mov', '.webm',
    '.m4v', '.mpg', '.mpeg', '.3gp', '.mts']);
end;

function IsMediaMetaExt(const AExt: string): Boolean;
begin
  Result := IsAudioMetaExt(AExt) or IsVideoMetaExt(AExt);
end;

function IsFrameMetaExt(const AExt: string): Boolean;
begin
  Result := MatchText(AExt, ['.svg', '.svgz', '.emf', '.wmf', '.ai', '.pdf',
    '.tgs', '.lottie', '.json']);
end;

function FrameMetaText(const APath, AExt: string): string;
var
  W, H: Integer;
  Ok: Boolean;
begin
  Result := '';
  W := 0;
  H := 0;
  Ok := False;
  if (AExt = '.svg') or (AExt = '.svgz') then
    Ok := TrySvgImageSize(APath, W, H)
  else if (AExt = '.emf') or (AExt = '.wmf') then
    Ok := TryMetaImageSize(APath, W, H)
  else if AExt = '.pdf' then
    Ok := TryPdfPrintSize(APath, W, H)
  else if AExt = '.ai' then
  begin
    Ok := TryPdfPrintSize(APath, W, H);
    if not Ok then
      Ok := TrySvgImageSize(APath, W, H);
    if not Ok then
      Ok := TryPsPointSize(APath, W, H);
  end
  else if (AExt = '.tgs') or (AExt = '.lottie') or (AExt = '.json') then
    Ok := TryLottieImageSize(APath, W, H);
  if Ok and (W > 0) and (H > 0) then
    Result := Lf('meta.dim', [W, H]);
end;

function ReadU16BE(FS: TStream): Word;
var
  B: array[0..1] of Byte;
begin
  FS.ReadBuffer(B, 2);
  Result := (B[0] shl 8) or B[1];
end;

function ReadU32BE(FS: TStream): Cardinal;
var
  B: array[0..3] of Byte;
begin
  FS.ReadBuffer(B, 4);
  Result := (B[0] shl 24) or (B[1] shl 16) or (B[2] shl 8) or B[3];
end;

function ReadU16LE(FS: TStream): Word;
var
  B: array[0..1] of Byte;
begin
  FS.ReadBuffer(B, 2);
  Result := B[0] or (B[1] shl 8);
end;

function ReadU32LE(FS: TStream): Cardinal;
var
  B: array[0..3] of Byte;
begin
  FS.ReadBuffer(B, 4);
  Result := B[0] or (B[1] shl 8) or (B[2] shl 16) or (B[3] shl 24);
end;

function TryReadImageSize(const APath: string; out W, H: Integer): Boolean;
var
  FS: TFileStream;
  Sig: array[0..11] of Byte;
  Marker, Len: Word;
  Ext: string;
begin
  Result := False;
  W := 0;
  H := 0;
  Ext := LowerCase(ExtractFileExt(APath));
  try
    FS := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < 24 then
        Exit;
      FillChar(Sig, SizeOf(Sig), 0);
      FS.ReadBuffer(Sig, Min(12, FS.Size));
      FS.Position := 0;
      if (Sig[0] = $FF) and (Sig[1] = $D8) then
      begin
        FS.Position := 2;
        while FS.Position + 4 < FS.Size do
        begin
          if FS.Read(Sig, 1) <> 1 then
            Break;
          if Sig[0] <> $FF then
            Continue;
          repeat
            if FS.Read(Sig, 1) <> 1 then
              Exit;
          until Sig[0] <> $FF;
          Marker := Sig[0];
          if Marker in [$C0, $C1, $C2, $C3, $C9, $CA, $CB] then
          begin
            ReadU16BE(FS);
            FS.Read(Sig, 1);
            H := ReadU16BE(FS);
            W := ReadU16BE(FS);
            Result := (W > 0) and (H > 0);
            Exit;
          end;
          if Marker = $DA then
            Exit;
          Len := ReadU16BE(FS);
          if Len < 2 then
            Exit;
          FS.Position := FS.Position + Len - 2;
        end;
      end
      else if (Sig[0] = $89) and (Sig[1] = Ord('P')) then
      begin
        FS.Position := 16;
        W := Integer(ReadU32BE(FS));
        H := Integer(ReadU32BE(FS));
        Result := (W > 0) and (H > 0);
      end
      else if (Sig[0] = Ord('G')) and (Sig[1] = Ord('I')) and (Sig[2] = Ord('F')) then
      begin
        FS.Position := 6;
        W := ReadU16LE(FS);
        H := ReadU16LE(FS);
        Result := (W > 0) and (H > 0);
      end
      else if (Sig[0] = Ord('B')) and (Sig[1] = Ord('M')) then
      begin
        FS.Position := 18;
        W := Integer(ReadU32LE(FS));
        H := Integer(ReadU32LE(FS));
        Result := (W > 0) and (H > 0);
      end
      else if (Sig[0] = Ord('8')) and (Sig[1] = Ord('B')) and
              (Sig[2] = Ord('P')) and (Sig[3] = Ord('S')) then
      begin
        if FS.Size < 26 then
          Exit;
        FS.Position := 4;
        Marker := ReadU16BE(FS);
        if (Marker <> 1) and (Marker <> 2) then
          Exit;
        FS.Position := 14;
        H := Integer(ReadU32BE(FS));
        W := Integer(ReadU32BE(FS));
        Result := (W > 0) and (H > 0);
      end
      else if (Sig[0] = Ord('R')) and (Sig[8] = Ord('W')) then
      begin
        FS.Position := 12;
        FS.ReadBuffer(Sig, 4);
        if (Sig[0] = Ord('V')) and (Sig[1] = Ord('P')) and (Sig[2] = Ord('8')) then
        begin
          if Sig[3] = Ord('X') then
          begin
            { Прапори (1) і резерв (3) вже позаду. Полотно: 3 байти ширини−1, потім 3 байти висоти−1. }
            if FS.Size < 30 then
              Exit;
            FS.Position := 24;
            FS.ReadBuffer(Sig, 6);
            W := (Integer(Sig[0]) or (Integer(Sig[1]) shl 8) or
              (Integer(Sig[2]) shl 16)) + 1;
            H := (Integer(Sig[3]) or (Integer(Sig[4]) shl 8) or
              (Integer(Sig[5]) shl 16)) + 1;
            Result := (W > 0) and (H > 0);
          end
          else if Sig[3] = Ord('L') then
          begin
            FS.Position := 20;
            if FS.Read(Sig, 1) <> 1 then
              Exit;
            if Sig[0] <> $2F then
              Exit;
            W := Integer(ReadU32LE(FS));
            H := ((W shr 14) and $3FFF) + 1;
            W := (W and $3FFF) + 1;
            Result := (W > 0) and (H > 0);
          end
          else if Sig[3] = Ord(' ') then
          begin
            FS.Position := 26;
            W := ReadU16LE(FS) and $3FFF;
            H := ReadU16LE(FS) and $3FFF;
            Result := (W > 0) and (H > 0);
          end;
        end;
      end;
    finally
      FS.Free;
    end;
  except
    Result := False;
  end;
end;

{$IFDEF MSWINDOWS}
type
  IPropertyStore = interface(IUnknown)
    ['{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}']
    function GetCount(out cProps: DWORD): HResult; stdcall;
    function GetAt(iProp: DWORD; out pkey: TPropertyKey): HResult; stdcall;
    function GetValue(const key: TPropertyKey; out pv: TPropVariant): HResult; stdcall;
    function SetValue(const key: TPropertyKey; const propvar: TPropVariant): HResult; stdcall;
    function Commit: HResult; stdcall;
  end;

function SHGetPropertyStoreFromParsingName(pszPath: PWideChar; pbc: Pointer;
  flags: DWORD; const riid: TGUID; out ppv: IPropertyStore): HResult; stdcall;
  external 'shell32.dll' name 'SHGetPropertyStoreFromParsingName';

function PropUInt(Store: IPropertyStore; const Key: TPropertyKey; out V: UInt64): Boolean;
var
  Pv: TPropVariant;
begin
  Result := False;
  V := 0;
  FillChar(Pv, SizeOf(Pv), 0);
  if Failed(Store.GetValue(Key, Pv)) then
    Exit;
  try
    case Pv.vt of
      VT_UI4, VT_UINT:
        V := Pv.ulVal;
      VT_I4, VT_INT:
        if Pv.lVal > 0 then
          V := Pv.lVal;
      VT_UI8:
        V := Pv.uhVal.QuadPart;
      VT_I8:
        if Pv.hVal.QuadPart > 0 then
          V := UInt64(Pv.hVal.QuadPart);
      VT_R8:
        if Pv.dblVal > 0 then
          V := Round(Pv.dblVal);
    else
      Exit;
    end;
    Result := True;
  finally
    PropVariantClear(Pv);
  end;
end;

function ProbeMediaDuration(const APath: string): Double;
{$IFDEF MSWINDOWS}
var
  Store: IPropertyStore;
  Dur: UInt64;
  FS: TFileStream;
  Id: array[0..3] of AnsiChar;
  Sz, Rate, Avg, BlockAlign, Bits, Ch, DataSz: Integer;
  Fmt: Word;
{$ENDIF}
begin
  Result := 0;
  if (APath = '') or not TFile.Exists(APath) then
    Exit;
{$IFDEF MSWINDOWS}
  Store := nil;
  if Succeeded(SHGetPropertyStoreFromParsingName(PChar(APath), nil, GPS_BESTEFFORT,
    IPropertyStore, Store)) and (Store <> nil) then
  begin
    if PropUInt(Store, PKEY_Duration, Dur) and (Dur > 0) then
      Exit(Dur / 1.0e7);
  end;
  if not SameText(ExtractFileExt(APath), '.wav') then
    Exit;
  try
    FS := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < 44 then
        Exit;
      FS.ReadBuffer(Id, 4);
      if not ((Id[0] = 'R') and (Id[1] = 'I') and (Id[2] = 'F') and (Id[3] = 'F')) then
        Exit;
      FS.ReadBuffer(Sz, 4);
      FS.ReadBuffer(Id, 4);
      if not ((Id[0] = 'W') and (Id[1] = 'A') and (Id[2] = 'V') and (Id[3] = 'E')) then
        Exit;
      Rate := 0;
      Ch := 0;
      Bits := 0;
      DataSz := 0;
      while FS.Position + 8 <= FS.Size do
      begin
        FS.ReadBuffer(Id, 4);
        FS.ReadBuffer(Sz, 4);
        if Sz < 0 then
          Break;
        if (Id[0] = 'f') and (Id[1] = 'm') and (Id[2] = 't') then
        begin
          FS.ReadBuffer(Fmt, 2);
          FS.ReadBuffer(Ch, 2);
          FS.ReadBuffer(Rate, 4);
          FS.ReadBuffer(Avg, 4);
          FS.ReadBuffer(BlockAlign, 2);
          FS.ReadBuffer(Bits, 2);
          if Sz > 16 then
            FS.Position := FS.Position + Sz - 16;
        end
        else if (Id[0] = 'd') and (Id[1] = 'a') and (Id[2] = 't') and (Id[3] = 'a') then
        begin
          DataSz := Sz;
          Break;
        end
        else
          FS.Position := Min(FS.Size, FS.Position + Sz);
      end;
      if (Rate > 0) and (Ch > 0) and (Bits > 0) and (DataSz > 0) then
        Result := DataSz / (Rate * Ch * (Bits / 8.0));
    finally
      FS.Free;
    end;
  except
  end;
{$ENDIF}
end;

function ProbeVideoFrameSeconds(const APath: string): Double;
const
  PKEY_VideoFps: TPropertyKey = (
    fmtid: '{64440491-4C8B-11D1-8B70-080036B11A03}'; pid: 6);
var
  Store: IPropertyStore;
  V: UInt64;
begin
  Result := 0;
  if (APath = '') or not TFile.Exists(APath) then
    Exit;
{$IFDEF MSWINDOWS}
  Store := nil;
  if Failed(SHGetPropertyStoreFromParsingName(PChar(APath), nil, GPS_BESTEFFORT,
    IPropertyStore, Store)) or (Store = nil) then
    Exit;
  if not PropUInt(Store, PKEY_VideoFps, V) or (V = 0) then
    Exit;
  { Оболочка пишет кадры/с × 1000. Иногда значение уже в кадрах/с. }
  if V >= 1000 then
    Result := 1000 / V
  else if V >= 5 then
    Result := 1 / V;
{$ENDIF}
end;

function ShellMetaText(const APath: string): string;
var
  Store: IPropertyStore;
  W, H, Dur: UInt64;
  Ext: string;
begin
  Result := '';
  Store := nil;
  if Failed(SHGetPropertyStoreFromParsingName(PChar(APath), nil, GPS_BESTEFFORT,
    IPropertyStore, Store)) or (Store = nil) then
    Exit;
  Ext := LowerCase(ExtractFileExt(APath));
  if IsImageMetaExt(Ext) then
  begin
    if PropUInt(Store, PKEY_ImageW, W) and PropUInt(Store, PKEY_ImageH, H) and
       (W > 0) and (H > 0) then
      Result := Lf('meta.dim', [W, H]);
  end
  else if IsMediaMetaExt(Ext) then
  begin
    if PropUInt(Store, PKEY_Duration, Dur) and (Dur > 0) then
      Result := FormatMediaClock(Dur / 1.0e7);
    if (Result = '') and IsVideoMetaExt(Ext) then
      if PropUInt(Store, PKEY_VideoW, W) and PropUInt(Store, PKEY_VideoH, H) and
         (W > 0) and (H > 0) then
        Result := Lf('meta.dim', [W, H]);
  end;
end;

function PropStr(Store: IPropertyStore; const Key: TPropertyKey; out S: string): Boolean;
var
  Pv: TPropVariant;
begin
  Result := False;
  S := '';
  FillChar(Pv, SizeOf(Pv), 0);
  if Failed(Store.GetValue(Key, Pv)) then
    Exit;
  try
    if (Pv.vt = VT_LPWSTR) and (Pv.pwszVal <> nil) then
      S := Trim(Pv.pwszVal)
    else if (Pv.vt = VT_BSTR) and (Pv.bstrVal <> nil) then
      S := Trim(string(Pv.bstrVal))
    else
      Exit;
    Result := S <> '';
  finally
    PropVariantClear(Pv);
  end;
end;

function ReadAudioInfo(const APath: string): TAudioInfo;
const
  PKEY_Title: TPropertyKey = (
    fmtid: '{F29F85E0-4FF9-1068-AB91-08002B27B3D9}'; pid: 2);
  PKEY_Music_Artist: TPropertyKey = (
    fmtid: '{56A3372E-CE9C-11D2-9F0E-006097C686F6}'; pid: 2);
  PKEY_Audio_EncodingBitrate: TPropertyKey = (
    fmtid: '{64440490-4C8B-11D1-8B70-080036B11A03}'; pid: 4);
var
  Store: IPropertyStore;
  S: string;
  Br, Dur: UInt64;
begin
  Result := Default(TAudioInfo);
  if APath = '' then
    Exit;
  Result.Title := ChangeFileExt(ExtractFileName(APath), '');
  Result.Format := UpperCase(Copy(ExtractFileExt(APath), 2, 16));
  if not TFile.Exists(APath) then
    Exit;
  Store := nil;
  if Failed(SHGetPropertyStoreFromParsingName(PChar(APath), nil, GPS_BESTEFFORT,
    IPropertyStore, Store)) or (Store = nil) then
    Exit;
  if PropStr(Store, PKEY_Title, S) then
    Result.Title := S;
  if PropStr(Store, PKEY_Music_Artist, S) then
    Result.Artist := S;
  if PropUInt(Store, PKEY_Audio_EncodingBitrate, Br) and (Br > 0) then
  begin
    if Br > 10000 then
      Result.Bitrate := Integer(Br div 1000)
    else
      Result.Bitrate := Integer(Br);
  end;
  if PropUInt(Store, PKEY_Duration, Dur) and (Dur > 0) then
    Result.Duration := Dur / 1.0e7;
end;
{$ENDIF}

function ReadMetaText(const APath: string): string;
var
  Ext: string;
  W, H: Integer;
begin
  Result := '';
  Ext := LowerCase(ExtractFileExt(APath));
  if IsImageMetaExt(Ext) then
  begin
    if TryReadImageSize(APath, W, H) then
      Exit(Lf('meta.dim', [W, H]));
    if IsFrameMetaExt(Ext) then
    begin
      Result := FrameMetaText(APath, Ext);
      if Result <> '' then
        Exit;
    end;
{$IFDEF MSWINDOWS}
    Result := ShellMetaText(APath);
{$ENDIF}
  end
  else if IsFrameMetaExt(Ext) then
    Result := FrameMetaText(APath, Ext)
  else if IsMediaMetaExt(Ext) then
  begin
{$IFDEF MSWINDOWS}
    Result := ShellMetaText(APath);
{$ENDIF}
  end;
end;

{$IFDEF MSWINDOWS}
const
  MF_VERSION = $20070;
  MFSTARTUP_LITE = 1;
  MF_SOURCE_READER_FIRST_AUDIO = $FFFFFFFD;
  MF_SOURCE_READER_MEDIASOURCE = $FFFFFFFF;
  MF_SOURCE_READERF_ENDOFSTREAM = $2;
  MFMediaType_Audio: TGUID = '{73647561-0000-0010-8000-00AA00389B71}';
  MFAudioFormat_PCM: TGUID = '{00000001-0000-0010-8000-00AA00389B71}';
  MF_MT_MAJOR_TYPE: TGUID = '{48EBA18E-F8C9-4687-BF11-0A74C9F96A8F}';
  MF_MT_SUBTYPE: TGUID = '{F7E34C9A-42E8-4714-B74B-CB29D72C35E5}';
  MF_MT_AUDIO_NUM_CHANNELS: TGUID = '{37E48BF0-EF61-4EE3-B485-7D85FDCD2C4E}';
  MF_MT_AUDIO_SAMPLES_PER_SECOND: TGUID = '{5FAEEAE7-0290-4C31-9E8A-C534F68D9DBA}';
  MF_MT_AUDIO_BITS_PER_SAMPLE: TGUID = '{F2DEB57F-40FA-4764-AA33-ED4F2D1FF669}';
  MF_MT_AUDIO_BLOCK_ALIGNMENT: TGUID = '{322DE230-9EEB-43BD-AB7A-FF412251541D}';
  MF_MT_AUDIO_AVG_BYTES_PER_SECOND: TGUID = '{1AAB75C7-168E-4E75-ACEE-3956E84BE915}';
  MF_PD_DURATION: TGUID = '{6C990D33-BB8E-477A-8598-0D5D96FCD88A}';
  GUID_TIME_NONE: TGUID = '{00000000-0000-0000-0000-000000000000}';

type
  IMFAttributes = interface(IUnknown)
    ['{2CD2D921-C447-44A7-A13C-4ADABFC247E3}']
    function GetItem(const guidKey: TGUID; pValue: Pointer): HResult; stdcall;
    function GetItemType(const guidKey: TGUID; out pType: DWORD): HResult; stdcall;
    function CompareItem(const guidKey: TGUID; const Value: TPropVariant;
      out pbResult: BOOL): HResult; stdcall;
    function Compare(pTheirs: IMFAttributes; MatchType: DWORD;
      out pbResult: BOOL): HResult; stdcall;
    function GetUINT32(const guidKey: TGUID; out punValue: UINT32): HResult; stdcall;
    function GetUINT64(const guidKey: TGUID; out punValue: UInt64): HResult; stdcall;
    function GetDouble(const guidKey: TGUID; out pfValue: Double): HResult; stdcall;
    function GetGUID(const guidKey: TGUID; out pguidValue: TGUID): HResult; stdcall;
    function GetStringLength(const guidKey: TGUID; out pcchLength: UINT32): HResult; stdcall;
    function GetString(const guidKey: TGUID; pwszValue: PWideChar; cchBufSize: UINT32;
      pcchLength: PUINT32): HResult; stdcall;
    function GetAllocatedString(const guidKey: TGUID; out ppwszValue: PWideChar;
      out pcchLength: UINT32): HResult; stdcall;
    function GetBlobSize(const guidKey: TGUID; out pcbBlobSize: UINT32): HResult; stdcall;
    function GetBlob(const guidKey: TGUID; pBuf: Pointer; cbBufSize: UINT32;
      pcbBlobSize: PUINT32): HResult; stdcall;
    function GetAllocatedBlob(const guidKey: TGUID; out ppBuf: Pointer;
      out pcbSize: UINT32): HResult; stdcall;
    function GetUnknown(const guidKey: TGUID; const riid: TGUID; out ppv): HResult; stdcall;
    function SetItem(const guidKey: TGUID; const Value: TPropVariant): HResult; stdcall;
    function DeleteItem(const guidKey: TGUID): HResult; stdcall;
    function DeleteAllItems: HResult; stdcall;
    function SetUINT32(const guidKey: TGUID; unValue: UINT32): HResult; stdcall;
    function SetUINT64(const guidKey: TGUID; unValue: UInt64): HResult; stdcall;
    function SetDouble(const guidKey: TGUID; fValue: Double): HResult; stdcall;
    function SetGUID(const guidKey: TGUID; const guidValue: TGUID): HResult; stdcall;
    function SetString(const guidKey: TGUID; wszValue: PWideChar): HResult; stdcall;
    function SetBlob(const guidKey: TGUID; pBuf: Pointer; cbBufSize: UINT32): HResult; stdcall;
    function SetUnknown(const guidKey: TGUID; pUnknown: IUnknown): HResult; stdcall;
    function LockStore: HResult; stdcall;
    function UnlockStore: HResult; stdcall;
    function GetCount(out pcItems: UINT32): HResult; stdcall;
    function GetItemByIndex(unIndex: UINT32; out pguidKey: TGUID;
      pValue: Pointer): HResult; stdcall;
    function CopyAllItems(pDest: IMFAttributes): HResult; stdcall;
  end;

  IMFMediaType = interface(IMFAttributes)
    ['{44AE0FA8-EA31-4109-8D2E-4CAE4997C555}']
    function GetMajorType(out pguidMajorType: TGUID): HResult; stdcall;
    function IsCompressedFormat(out pfCompressed: BOOL): HResult; stdcall;
    function IsEqual(pIMediaType: IMFMediaType; out pdwFlags: DWORD): HResult; stdcall;
    function GetRepresentation(const guidRepresentation: TGUID;
      out ppvRepresentation: Pointer): HResult; stdcall;
    function FreeRepresentation(const guidRepresentation: TGUID;
      pvRepresentation: Pointer): HResult; stdcall;
  end;

  IMFMediaBuffer = interface(IUnknown)
    ['{045FA593-8799-42B8-BC8D-8968C6453507}']
    function Lock(out ppbBuffer: Pointer; pcbMaxLength: PDWORD;
      out pcbCurrentLength: DWORD): HResult; stdcall;
    function Unlock: HResult; stdcall;
    function GetCurrentLength(out pcbCurrentLength: DWORD): HResult; stdcall;
    function SetCurrentLength(cbCurrentLength: DWORD): HResult; stdcall;
    function GetMaxLength(out pcbMaxLength: DWORD): HResult; stdcall;
  end;

  IMFSample = interface(IMFAttributes)
    ['{C40A00F2-B93A-4D80-AE16-5A52D5DA7B6A}']
    function GetSampleFlags(out pdwSampleFlags: DWORD): HResult; stdcall;
    function SetSampleFlags(dwSampleFlags: DWORD): HResult; stdcall;
    function GetSampleTime(out phnsSampleTime: Int64): HResult; stdcall;
    function SetSampleTime(hnsSampleTime: Int64): HResult; stdcall;
    function GetSampleDuration(out phnsSampleDuration: Int64): HResult; stdcall;
    function SetSampleDuration(hnsSampleDuration: Int64): HResult; stdcall;
    function GetBufferCount(out pdwBufferCount: DWORD): HResult; stdcall;
    function GetBufferByIndex(dwIndex: DWORD; out ppBuffer: IMFMediaBuffer): HResult; stdcall;
    function ConvertToContiguousBuffer(out ppBuffer: IMFMediaBuffer): HResult; stdcall;
    function AddBuffer(pBuffer: IMFMediaBuffer): HResult; stdcall;
    function RemoveBufferByIndex(dwIndex: DWORD): HResult; stdcall;
    function RemoveAllBuffers: HResult; stdcall;
    function GetTotalLength(out pcbTotalLength: DWORD): HResult; stdcall;
    function CopyToBuffer(pBuffer: IMFMediaBuffer): HResult; stdcall;
  end;

  IMFSourceReader = interface(IUnknown)
    ['{70AE66F2-C809-4E4F-8586-DAC6547EBF43}']
    function GetStreamSelection(dwStreamIndex: DWORD; out pfSelected: BOOL): HResult; stdcall;
    function SetStreamSelection(dwStreamIndex: DWORD; fSelected: BOOL): HResult; stdcall;
    function GetNativeMediaType(dwStreamIndex, dwMediaTypeIndex: DWORD;
      out ppMediaType: IMFMediaType): HResult; stdcall;
    function GetCurrentMediaType(dwStreamIndex: DWORD;
      out ppMediaType: IMFMediaType): HResult; stdcall;
    function SetCurrentMediaType(dwStreamIndex: DWORD; pdwReserved: PDWORD;
      pMediaType: IMFMediaType): HResult; stdcall;
    function SetCurrentPosition(const guidTimeFormat: TGUID;
      const varPosition: TPropVariant): HResult; stdcall;
    function ReadSample(dwStreamIndex, dwControlFlags: DWORD;
      out pdwActualStreamIndex, pdwStreamFlags: DWORD; out pllTimestamp: Int64;
      out ppSample: IMFSample): HResult; stdcall;
    function Flush(dwStreamIndex: DWORD): HResult; stdcall;
    function GetServiceForStream(dwStreamIndex: DWORD; const guidService, riid: TGUID;
      out ppvObject): HResult; stdcall;
    function GetPresentationAttribute(dwStreamIndex: DWORD; const guidAttribute: TGUID;
      out pvarAttribute: TPropVariant): HResult; stdcall;
  end;

  TMFStartup = function(Version: ULONG; dwFlags: DWORD): HResult; stdcall;
  TMFCreateMediaType = function(out ppMFType: IMFMediaType): HResult; stdcall;
  TMFCreateSourceReaderFromURL = function(pwszURL: PWideChar; pAttributes: Pointer;
    out ppSourceReader: IMFSourceReader): HResult; stdcall;

var
  GMfRead: HMODULE = 0;
  GMfPlat2: HMODULE = 0;
  GMfReadOk: Boolean = False;
  MFStartup2: TMFStartup = nil;
  MFCreateMediaType: TMFCreateMediaType = nil;
  MFCreateSourceReaderFromURL: TMFCreateSourceReaderFromURL = nil;

function EnsureMfRead: Boolean;
begin
  Result := GMfReadOk;
  if Result then
    Exit;
  GMfPlat2 := LoadLibrary('mfplat.dll');
  GMfRead := LoadLibrary('mfreadwrite.dll');
  if (GMfPlat2 = 0) or (GMfRead = 0) then
    Exit;
  @MFStartup2 := GetProcAddress(GMfPlat2, 'MFStartup');
  @MFCreateMediaType := GetProcAddress(GMfPlat2, 'MFCreateMediaType');
  @MFCreateSourceReaderFromURL := GetProcAddress(GMfRead, 'MFCreateSourceReaderFromURL');
  if not Assigned(MFStartup2) or not Assigned(MFCreateMediaType) or
     not Assigned(MFCreateSourceReaderFromURL) then
    Exit;
  if Failed(MFStartup2(MF_VERSION, MFSTARTUP_LITE)) then
    if Failed(MFStartup2(MF_VERSION, 0)) then
      Exit;
  GMfReadOk := True;
  Result := True;
end;

function OpenPcmReader(const APath: string; out Reader: IMFSourceReader;
  out ARate, ACh, ABits: Integer; AHighQuality: Boolean = False): Boolean;
var
  Url: string;
  Mt: IMFMediaType;
  Block: UINT32;
begin
  Result := False;
  Reader := nil;
  ARate := 22050;
  ACh := 1;
  ABits := 16;
  if not EnsureMfRead then
    Exit;
  Url := APath;
  if (Pos('#', Url) > 0) or (Pos('?', Url) > 0) then
    Url := 'file:///' + StringReplace(Url, '\', '/', [rfReplaceAll]);
  if Failed(MFCreateSourceReaderFromURL(PChar(Url), nil, Reader)) or (Reader = nil) then
    Exit;
  Reader.SetStreamSelection($FFFFFFFE, False);
  Reader.SetStreamSelection(MF_SOURCE_READER_FIRST_AUDIO, True);
  if AHighQuality then
  begin
    ARate := 44100;
    ACh := 2;
    if Succeeded(Reader.GetNativeMediaType(MF_SOURCE_READER_FIRST_AUDIO, 0, Mt)) and Assigned(Mt) then
    begin
      if Succeeded(Mt.GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, Block)) and (Block >= 8000) then
        ARate := Integer(Block);
      if Succeeded(Mt.GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, Block)) and (Block > 0) and (Block <= 8) then
        ACh := Integer(Block);
      Mt := nil;
    end;
  end;
  if Failed(MFCreateMediaType(Mt)) then
    Exit;
  Mt.SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
  Mt.SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
  Mt.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
  if AHighQuality then
  begin
    ABits := 16;
    Mt.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, ACh);
    Mt.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, ARate);
    Mt.SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, ACh * 2);
    Mt.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, ARate * ACh * 2);
  end
  else
  begin
    Mt.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 1);
    Mt.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, 22050);
    Mt.SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, 2);
    Mt.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, 44100);
  end;
  if Failed(Reader.SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO, nil, Mt)) then
  begin
    Reader := nil;
    Exit;
  end;
  Mt := nil;
  if Succeeded(Reader.GetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO, Mt)) and
     Assigned(Mt) then
  begin
    if Succeeded(Mt.GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, Block)) and (Block > 0) then
      ARate := Integer(Block);
    if Succeeded(Mt.GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, Block)) and (Block > 0) then
      ACh := Integer(Block);
    if Succeeded(Mt.GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, Block)) and (Block > 0) then
      ABits := Integer(Block);
  end;
  Result := True;
end;

function ReaderDurationSec(Reader: IMFSourceReader): Double;
var
  Pv: TPropVariant;
begin
  Result := 0;
  FillChar(Pv, SizeOf(Pv), 0);
  if Failed(Reader.GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE,
    MF_PD_DURATION, Pv)) then
    Exit;
  try
    if Pv.vt = VT_UI8 then
      Result := Pv.uhVal.QuadPart / 1.0e7
    else if Pv.vt = VT_I8 then
      Result := Pv.hVal.QuadPart / 1.0e7;
  finally
    PropVariantClear(Pv);
  end;
end;

function SeekReader(Reader: IMFSourceReader; ASec: Double): Boolean;
var
  Pv: TPropVariant;
begin
  FillChar(Pv, SizeOf(Pv), 0);
  Pv.vt := VT_I8;
  Pv.hVal.QuadPart := Round(Max(0, ASec) * 1.0e7);
  Result := Succeeded(Reader.SetCurrentPosition(GUID_TIME_NONE, Pv));
end;
{$ENDIF}

procedure NormalizePeaks(var A: TArray<Single>);
var
  I: Integer;
  M: Single;
begin
  M := 0;
  for I := 0 to High(A) do
    if A[I] > M then
      M := A[I];
  if M < 0.0001 then
  begin
    for I := 0 to High(A) do
      A[I] := 0;
    Exit;
  end;
  for I := 0 to High(A) do
    A[I] := A[I] / M;
end;

function BuildWavePeaks(const APath: string; ACount: Integer;
  AMaxSeconds: Double; AMaxMs: Cardinal): TArray<Single>;
const
  GroupFrames = 64;
var
  I: Integer;
{$IFDEF MSWINDOWS}
  B0, B1, B: Integer;
  NeedCo, StopRead: Boolean;
  Reader: IMFSourceReader;
  Sample: IMFSample;
  Buf: IMFMediaBuffer;
  Data: Pointer;
  Bytes, Flags, StreamIdx: DWORD;
  Ts: Int64;
  Started: Cardinal;
  Rate, Ch, Bits, FrameBytes, Frames, Frame, Gi, GroupCount: Integer;
  Chunks: TArray<Single>;
  ChunkN, ChunkCap: Integer;
  MaxSamples, SamplesSeen: Int64;
  GroupPeak, SampleAbs: Single;
  P16: PSmallInt;
  P8: PByte;
  P32: PSingle;
  V: Integer;

  procedure PushChunk(AValue: Single);
  begin
    if ChunkN >= ChunkCap then
    begin
      ChunkCap := ChunkCap + 2048 + ChunkCap div 2;
      SetLength(Chunks, ChunkCap);
    end;
    Chunks[ChunkN] := AValue;
    Inc(ChunkN);
  end;

  procedure FlushGroup;
  begin
    if GroupCount <= 0 then
      Exit;
    PushChunk(GroupPeak);
    GroupPeak := 0;
    GroupCount := 0;
  end;
{$ENDIF}
begin
  if ACount < 8 then
    ACount := 8;
  if ACount > 240 then
    ACount := 240;
  SetLength(Result, ACount);
  for I := 0 to ACount - 1 do
    Result[I] := 0;
{$IFDEF MSWINDOWS}
  NeedCo := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  try
    if not OpenPcmReader(APath, Reader, Rate, Ch, Bits) then
    begin
      if AMaxMs > 0 then
        SetLength(Result, 0);
      Exit;
    end;
    if Rate < 1000 then
      Rate := 22050;
    if (Ch < 1) or (Ch > 8) then
      Ch := 1;
    if (Bits <> 8) and (Bits <> 16) and (Bits <> 32) then
      Bits := 16;
    FrameBytes := (Bits div 8) * Ch;
    if FrameBytes < 1 then
      FrameBytes := 2;
    ChunkCap := 2048;
    SetLength(Chunks, ChunkCap);
    ChunkN := 0;
    GroupPeak := 0;
    GroupCount := 0;
    Started := GetTickCount;
    SamplesSeen := 0;
    MaxSamples := 0;
    if AMaxSeconds > 0 then
      MaxSamples := Round(AMaxSeconds * Rate);
    while True do
    begin
      if (AMaxMs > 0) and (Cardinal(GetTickCount - Started) >= AMaxMs) then
        Break;
      if (MaxSamples > 0) and (SamplesSeen >= MaxSamples) then
        Break;
      Sample := nil;
      Buf := nil;
      if Failed(Reader.ReadSample(MF_SOURCE_READER_FIRST_AUDIO, 0, StreamIdx,
        Flags, Ts, Sample)) then
        Break;
      if (Flags and MF_SOURCE_READERF_ENDOFSTREAM) <> 0 then
        Break;
      if Sample = nil then
        Continue;
      if Failed(Sample.ConvertToContiguousBuffer(Buf)) then
      begin
        Sample := nil;
        Continue;
      end;
      if Failed(Buf.Lock(Data, nil, Bytes)) then
      begin
        Buf := nil;
        Sample := nil;
        Continue;
      end;
      try
        Frames := Integer(Bytes) div FrameBytes;
        P16 := nil;
        P8 := nil;
        P32 := nil;
        if Bits = 16 then
          P16 := Data
        else if Bits = 8 then
          P8 := Data
        else
          P32 := Data;
        StopRead := False;
        for Frame := 0 to Frames - 1 do
        begin
          SampleAbs := 0;
          if Bits = 16 then
            for Gi := 0 to Ch - 1 do
            begin
              V := P16^;
              if V = -32768 then
                V := 32768
              else if V < 0 then
                V := -V;
              if V / 32768.0 > SampleAbs then
                SampleAbs := V / 32768.0;
              Inc(P16);
            end
          else if Bits = 8 then
            for Gi := 0 to Ch - 1 do
            begin
              V := Abs(Integer(P8^) - 128);
              if V / 128.0 > SampleAbs then
                SampleAbs := V / 128.0;
              Inc(P8);
            end
          else
            for Gi := 0 to Ch - 1 do
            begin
              SampleAbs := Max(SampleAbs, Min(1.0, Abs(P32^)));
              Inc(P32);
            end;
          if SampleAbs > GroupPeak then
            GroupPeak := SampleAbs;
          Inc(GroupCount);
          if GroupCount >= GroupFrames then
            FlushGroup;
          Inc(SamplesSeen);
          if (MaxSamples > 0) and (SamplesSeen >= MaxSamples) then
          begin
            StopRead := True;
            Break;
          end;
          if (AMaxMs > 0) and ((SamplesSeen and 2047) = 0) and
             (Cardinal(GetTickCount - Started) >= AMaxMs) then
          begin
            StopRead := True;
            Break;
          end;
        end;
      finally
        Buf.Unlock;
      end;
      Buf := nil;
      Sample := nil;
      if StopRead then
        Break;
    end;
    FlushGroup;
    Reader := nil;
    if (ChunkN = 0) and (AMaxMs > 0) then
      SetLength(Result, 0)
    else
    begin
      if ChunkN > 0 then
        for I := 0 to ChunkN - 1 do
        begin
          B0 := Integer((Int64(I) * ACount) div ChunkN);
          B1 := Integer((Int64(I + 1) * ACount) div ChunkN);
          if B1 <= B0 then
            B1 := B0 + 1;
          if B0 < 0 then
            B0 := 0;
          if B1 > ACount then
            B1 := ACount;
          for B := B0 to B1 - 1 do
            if Chunks[I] > Result[B] then
              Result[B] := Chunks[I];
        end;
      NormalizePeaks(Result);
    end;
  finally
    if NeedCo then
      CoUninitialize;
  end;
{$ENDIF}
end;

{$IFDEF MSWINDOWS}
function FindFfmpeg: string;
var
  Dir, P, Part: string;
  I: Integer;
  Cands: TArray<string>;
  C: string;
begin
  Result := '';
  Dir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  Cands := [
    Dir + 'ffmpeg.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) +
      'VibeCmd\ffmpeg.exe',
    Dir + 'ffmpeg\ffmpeg.exe',
    Dir + 'ffmpeg\bin\ffmpeg.exe',
    Dir + 'bin\ffmpeg.exe',
    IncludeTrailingPathDelimiter(GetCurrentDir) + 'ffmpeg.exe',
    IncludeTrailingPathDelimiter(GetCurrentDir) + 'ffmpeg\bin\ffmpeg.exe',
    'C:\ffmpeg\bin\ffmpeg.exe',
    'C:\Program Files\ffmpeg\bin\ffmpeg.exe',
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('ProgramData')) + 'chocolatey\bin\ffmpeg.exe'
  ];
  for C in Cands do
    if (C <> '') and FileExists(C) then
      Exit(C);
  P := GetEnvironmentVariable('PATH');
  while P <> '' do
  begin
    I := Pos(';', P);
    if I = 0 then
    begin
      Part := P;
      P := '';
    end
    else
    begin
      Part := Copy(P, 1, I - 1);
      Delete(P, 1, I);
    end;
    Part := IncludeTrailingPathDelimiter(Trim(Part));
    if (Part <> '\') and (Part <> '') and FileExists(Part + 'ffmpeg.exe') then
      Exit(Part + 'ffmpeg.exe');
  end;
end;

function RunHidden(const AExe, AParams: string): Boolean;
var
  SI: TStartupInfo;
  PI: TProcessInformation;
  Cmd: string;
  Code: DWORD;
begin
  Result := False;
  FillChar(SI, SizeOf(SI), 0);
  FillChar(PI, SizeOf(PI), 0);
  SI.cb := SizeOf(SI);
  SI.dwFlags := STARTF_USESHOWWINDOW;
  SI.wShowWindow := SW_HIDE;
  Cmd := '"' + AExe + '" ' + AParams;
  UniqueString(Cmd);
  if not CreateProcess(nil, PChar(Cmd), nil, nil, False,
    CREATE_NO_WINDOW, nil, nil, SI, PI) then
    Exit;
  WaitForSingleObject(PI.hProcess, 300000);
  Code := 1;
  GetExitCodeProcess(PI.hProcess, Code);
  CloseHandle(PI.hThread);
  CloseHandle(PI.hProcess);
  Result := Code = 0;
end;

function WriteWavHeader(S: TStream; DataBytes, Rate, Ch, Bits: Integer): Integer;
var
  Block, Bps: Integer;
  procedure WStr(const A: AnsiString);
  begin
    S.WriteBuffer(A[1], Length(A));
  end;
  procedure W32(V: Cardinal);
  begin
    S.WriteBuffer(V, 4);
  end;
  procedure W16(V: Word);
  begin
    S.WriteBuffer(V, 2);
  end;
begin
  Block := Max(1, Ch * (Bits div 8));
  Bps := Rate * Block;
  WStr('RIFF');
  W32(36 + Cardinal(DataBytes));
  WStr('WAVE');
  WStr('fmt ');
  W32(16);
  W16(1);
  W16(Ch);
  W32(Rate);
  W32(Bps);
  W16(Block);
  W16(Bits);
  WStr('data');
  W32(Cardinal(DataBytes));
  Result := DataBytes;
end;

function WavLosslessClip(const ASrc, ADst: string; AStart, AEnd: Double;
  out AError: string): Boolean;
var
  InF, OutF: TFileStream;
  Id: array[0..3] of AnsiChar;
  ChunkSz, Rate, Avg, Align, DataSz, Bits, Ch, Extra: Integer;
  Fmt: Word;
  Header: TMemoryStream;
  Bps: Double;
  Off0, Off1, Keep, Left: Int64;
  Buf: array[0..8191] of Byte;
  N: Integer;
  RiffSize: Integer;
  B: Byte;
begin
  Result := False;
  AError := '';
  if not SameText(ExtractFileExt(ASrc), '.wav') then
    Exit;
  InF := nil;
  OutF := nil;
  Header := TMemoryStream.Create;
  try
    InF := TFileStream.Create(ASrc, fmOpenRead or fmShareDenyNone);
    if InF.Size < 44 then
    begin
      AError := L('meta.wavshort');
      Exit;
    end;
    InF.ReadBuffer(Id, 4);
    if (Id[0] <> 'R') or (Id[1] <> 'I') or (Id[2] <> 'F') or (Id[3] <> 'F') then
      Exit;
    InF.ReadBuffer(ChunkSz, 4);
    InF.ReadBuffer(Id, 4);
    if (Id[0] <> 'W') or (Id[1] <> 'A') or (Id[2] <> 'V') or (Id[3] <> 'E') then
      Exit;
    Rate := 0;
    Ch := 0;
    Bits := 0;
    DataSz := 0;
    Align := 1;
    B := Ord('R'); Header.WriteBuffer(B, 1);
    B := Ord('I'); Header.WriteBuffer(B, 1);
    B := Ord('F'); Header.WriteBuffer(B, 1);
    B := Ord('F'); Header.WriteBuffer(B, 1);
    RiffSize := 0;
    Header.WriteBuffer(RiffSize, 4);
    B := Ord('W'); Header.WriteBuffer(B, 1);
    B := Ord('A'); Header.WriteBuffer(B, 1);
    B := Ord('V'); Header.WriteBuffer(B, 1);
    B := Ord('E'); Header.WriteBuffer(B, 1);
    while InF.Position + 8 <= InF.Size do
    begin
      InF.ReadBuffer(Id, 4);
      InF.ReadBuffer(ChunkSz, 4);
      if (Id[0] = 'f') and (Id[1] = 'm') and (Id[2] = 't') then
      begin
        Header.WriteBuffer(Id, 4);
        Header.WriteBuffer(ChunkSz, 4);
        if ChunkSz < 16 then
          Exit;
        InF.ReadBuffer(Fmt, 2);
        InF.ReadBuffer(Ch, 2);
        InF.ReadBuffer(Rate, 4);
        InF.ReadBuffer(Avg, 4);
        InF.ReadBuffer(Align, 2);
        InF.ReadBuffer(Bits, 2);
        Header.WriteBuffer(Fmt, 2);
        Header.WriteBuffer(Ch, 2);
        Header.WriteBuffer(Rate, 4);
        Header.WriteBuffer(Avg, 4);
        Header.WriteBuffer(Align, 2);
        Header.WriteBuffer(Bits, 2);
        Extra := ChunkSz - 16;
        while Extra > 0 do
        begin
          N := Extra;
          if N > SizeOf(Buf) then
            N := SizeOf(Buf);
          InF.ReadBuffer(Buf[0], N);
          Header.WriteBuffer(Buf[0], N);
          Dec(Extra, N);
        end;
      end
      else if (Id[0] = 'd') and (Id[1] = 'a') and (Id[2] = 't') and (Id[3] = 'a') then
      begin
        DataSz := ChunkSz;
        Break;
      end
      else
      begin
        Header.WriteBuffer(Id, 4);
        Header.WriteBuffer(ChunkSz, 4);
        Extra := ChunkSz;
        while Extra > 0 do
        begin
          N := Extra;
          if N > SizeOf(Buf) then
            N := SizeOf(Buf);
          if InF.Position + N > InF.Size then
            Break;
          InF.ReadBuffer(Buf[0], N);
          Header.WriteBuffer(Buf[0], N);
          Dec(Extra, N);
        end;
      end;
    end;
    if (Rate <= 0) or (Ch <= 0) or (Bits <= 0) or (DataSz <= 0) then
    begin
      AError := L('meta.wavbad');
      Exit;
    end;
    if Align < 1 then
      Align := Max(1, Ch * Max(1, Bits div 8));
    Bps := Rate * 1.0 * Align;
    Off0 := Round(Max(0, AStart) * Bps);
    Off1 := Round(Max(AStart + 0.02, AEnd) * Bps);
    Off0 := Off0 - (Off0 mod Align);
    Off1 := Off1 - (Off1 mod Align);
    if Off0 < 0 then
      Off0 := 0;
    if Off1 > DataSz then
      Off1 := DataSz;
    if Off1 <= Off0 then
      Off1 := Min(Int64(DataSz), Off0 + Align);
    Keep := Off1 - Off0;
    OutF := TFileStream.Create(ADst, fmCreate);
    Header.Position := 0;
    OutF.CopyFrom(Header, Header.Size);
    B := Ord('d'); OutF.WriteBuffer(B, 1);
    B := Ord('a'); OutF.WriteBuffer(B, 1);
    B := Ord('t'); OutF.WriteBuffer(B, 1);
    B := Ord('a'); OutF.WriteBuffer(B, 1);
    N := Integer(Keep);
    OutF.WriteBuffer(N, 4);
    InF.Position := InF.Position + Off0;
    Left := Keep;
    while Left > 0 do
    begin
      N := Integer(Min(Left, SizeOf(Buf)));
      InF.ReadBuffer(Buf[0], N);
      OutF.WriteBuffer(Buf[0], N);
      Dec(Left, N);
    end;
    OutF.Position := 4;
    N := Integer(OutF.Size - 8);
    OutF.WriteBuffer(N, 4);
    Result := Keep > 0;
  finally
    Header.Free;
    InF.Free;
    OutF.Free;
  end;
end;

function MfWavClip(const ASrc, ADst: string; AStart, AEnd: Double;
  out AError: string): Boolean;
var
  NeedCo: Boolean;
  Reader: IMFSourceReader;
  Sample: IMFSample;
  Buf: IMFMediaBuffer;
  Data: Pointer;
  Bytes, Flags, StreamIdx: DWORD;
  Ts: Int64;
  Rate, Ch, Bits, Block: Integer;
  FS: TFileStream;
  DataSize, SkipLeft, KeepLeft, Take: Int64;
begin
  Result := False;
  AError := '';
  NeedCo := CoInitializeEx(nil, COINIT_MULTITHREADED) = S_OK;
  FS := nil;
  try
    if not OpenPcmReader(ASrc, Reader, Rate, Ch, Bits, True) then
    begin
      AError := L('meta.nodecoder');
      Exit;
    end;
    if AEnd <= AStart then
      AEnd := AStart + 0.2;
    if Rate < 1000 then
      Rate := 44100;
    if Ch < 1 then
      Ch := 2;
    if Bits < 8 then
      Bits := 16;
    Block := Ch * (Bits div 8);
    if Block < 1 then
      Block := 2;
    SeekReader(Reader, AStart);
    SkipLeft := 0;
    KeepLeft := Round((AEnd - AStart) * Rate) * Int64(Block);
    if KeepLeft < Block then
      KeepLeft := Block;
    FS := TFileStream.Create(ADst, fmCreate);
    WriteWavHeader(FS, 0, Rate, Ch, Bits);
    DataSize := 0;
    while KeepLeft > 0 do
    begin
      Sample := nil;
      if Failed(Reader.ReadSample(MF_SOURCE_READER_FIRST_AUDIO, 0, StreamIdx,
        Flags, Ts, Sample)) then
        Break;
      if (Flags and MF_SOURCE_READERF_ENDOFSTREAM) <> 0 then
        Break;
      if Sample = nil then
        Continue;
      if Failed(Sample.ConvertToContiguousBuffer(Buf)) then
        Continue;
      if Failed(Buf.Lock(Data, nil, Bytes)) or (Bytes = 0) then
        Continue;
      try
        if SkipLeft > 0 then
        begin
          if SkipLeft >= Bytes then
          begin
            Dec(SkipLeft, Bytes);
            Continue;
          end;
          Inc(PByte(Data), SkipLeft);
          Dec(Bytes, DWORD(SkipLeft));
          SkipLeft := 0;
        end;
        Take := Bytes;
        if Take > KeepLeft then
          Take := KeepLeft;
        FS.WriteBuffer(Data^, Take);
        Inc(DataSize, Take);
        Dec(KeepLeft, Take);
      finally
        Buf.Unlock;
      end;
      Buf := nil;
      Sample := nil;
    end;
    FS.Position := 0;
    WriteWavHeader(FS, DataSize, Rate, Ch, Bits);
    Result := DataSize > 0;
    if not Result then
      AError := L('meta.emptyfrag');
  finally
    FS.Free;
    Reader := nil;
    if NeedCo then
      CoUninitialize;
  end;
end;

function FfNum(V: Double): string;
var
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Create;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  Result := FormatFloat('0.000', V, FS);
end;

function FfmpegClip(const ASrc, ADst: string; AStart, AEnd: Double): Boolean;
var
  Exe, Ss, Td, Params, ExtD, ExtS: string;
  Dur: Double;
  IsVid: Boolean;
begin
  Result := False;
  Exe := FindFfmpeg;
  if Exe = '' then
    Exit;
  Dur := Max(0.05, AEnd - AStart);
  Ss := FfNum(Max(0, AStart));
  Td := FfNum(Dur);
  ExtD := LowerCase(ExtractFileExt(ADst));
  ExtS := LowerCase(ExtractFileExt(ASrc));
  IsVid := MatchText(ExtS, ['.mp4', '.mkv', '.avi', '.mov', '.wmv', '.webm', '.m4v',
    '.mpg', '.mpeg', '.3gp', '.mts']) or MatchText(ExtD, ['.mp4', '.mkv', '.avi', '.mov', '.webm', '.m4v']);

  { Копия с -ss до -i на длинной GOP начинается с нуля и длится до конечной метки.
    Такой срез годится только когда старт и так в начале файла. }
  if AStart <= 0.05 then
  begin
    Params := Format(
      '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -c copy -map 0 -avoid_negative_ts make_zero "%s"',
      [Ss, ASrc, Td, ADst]);
    Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 0);
    if Result then
      Exit;
  end;
  if FileExists(ADst) then
  try
    TFile.Delete(ADst);
  except
  end;

  if not IsVid then
  begin
    { Аудио: перекодировать в целевой формат }
    if ExtD = '.wav' then
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec pcm_s16le -ar 44100 -ac 2 "%s"',
        [Ss, ASrc, Td, ADst])
    else if ExtD = '.mp3' then
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec libmp3lame -q:a 2 "%s"',
        [Ss, ASrc, Td, ADst])
    else if (ExtD = '.m4a') or (ExtD = '.aac') then
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec aac -b:a 192k "%s"',
        [Ss, ASrc, Td, ADst])
    else if ExtD = '.ogg' then
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec libvorbis -q:a 5 "%s"',
        [Ss, ASrc, Td, ADst])
    else if ExtD = '.flac' then
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec flac "%s"',
        [Ss, ASrc, Td, ADst])
    else
      Params := Format(
        '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn -acodec aac -b:a 192k "%s"',
        [Ss, ASrc, Td, ADst]);
    Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 0);
    Exit;
  end;

  { Видео: re-encode }
  Params := Format(
    '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 192k -movflags +faststart "%s"',
    [Ss, ASrc, Td, ADst]);
  if FileExists(ADst) then
  try
    TFile.Delete(ADst);
  except
  end;
  Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 0);
end;

function ExportMediaClip(const ASrc, ADst: string; AStart, AEnd: Double;
  AVideo: Boolean; out AError: string): Boolean;
var
  ExtS, ExtD, Dst: string;
begin
  Result := False;
  AError := '';
  Dst := ADst;
  if (ASrc = '') or (Dst = '') or not FileExists(ASrc) then
  begin
    AError := L('meta.nofile');
    Exit;
  end;
  if SameText(ExpandFileName(ASrc), ExpandFileName(Dst)) then
  begin
    AError := L('meta.nooverwrite');
    Exit;
  end;
  if AEnd <= AStart then
    AEnd := AStart + 0.2;

  ExtS := LowerCase(ExtractFileExt(ASrc));
  ExtD := LowerCase(ExtractFileExt(Dst));

  if (not AVideo) and (ExtS = '.wav') and (ExtD = '.wav') then
  begin
    Result := WavLosslessClip(ASrc, Dst, AStart, AEnd, AError);
    if Result then
      Exit;
  end;

  if FindFfmpeg <> '' then
  begin
    Result := FfmpegClip(ASrc, Dst, AStart, AEnd);
    if Result then
      Exit;
  end;

  if not AVideo then
  begin
    if ExtD <> '.wav' then
      Dst := ChangeFileExt(Dst, '.wav');
    Result := MfWavClip(ASrc, Dst, AStart, AEnd, AError);
    if Result then
    begin
      if not SameText(Dst, ADst) then
        AError := Lf('meta.savedwav', [Dst]);
      Exit;
    end;
    if ExtS = '.wav' then
    begin
      Result := WavLosslessClip(ASrc, Dst, AStart, AEnd, AError);
      if Result then
        Exit;
    end;
  end;

  if FindFfmpeg = '' then
    AError := L('meta.noff.clip') + sLineBreak + L('meta.noff.cliphint')
  else
    AError := L('meta.clipfail');
end;

function ExportVideoFrame(const ASrc, ADst: string; ASeconds: Double;
  AQuality: Integer; out AError: string): Boolean;
begin
  Result := ExportVideoFrame(ASrc, ADst, ASeconds, AQuality, '', AError);
end;

function ExportVideoFrame(const ASrc, ADst: string; ASeconds: Double;
  AQuality: Integer; const AVf: string; out AError: string): Boolean;
var
  Exe, Params, Ext, Qs, Vf: string;
  QScale: Integer;
begin
  Result := False;
  AError := '';
  if (ASrc = '') or (ADst = '') or not FileExists(ASrc) then
  begin
    AError := L('meta.nofile');
    Exit;
  end;
  Exe := FindFfmpeg;
  if Exe = '' then
  begin
    AError := L('meta.noff.frame') + sLineBreak + L('meta.noff.near');
    Exit;
  end;
  if ASeconds < 0 then
    ASeconds := 0;
  if AQuality < 1 then
    AQuality := 90;
  if AQuality > 100 then
    AQuality := 100;
  Ext := LowerCase(ExtractFileExt(ADst));
  if FileExists(ADst) then
  try
    TFile.Delete(ADst);
  except
  end;
  if Ext = '.jpg' then
  begin
    QScale := 2 + Round((100 - AQuality) * 29 / 99);
    Qs := Format(' -q:v %d', [QScale]);
  end
  else if Ext = '.webp' then
    Qs := Format(' -c:v libwebp -quality %d', [AQuality])
  else
    Qs := '';
  Vf := '';
  if AVf <> '' then
    Vf := '-vf "' + AVf + '" ';
  Params := Format(
    '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" %s-frames:v 1%s "%s"',
    [FfNum(ASeconds), ASrc, Vf, Qs, ADst]);
  Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 32);
  if not Result then
    AError := L('meta.framefail');
end;

function PlanAudioExport(const ASrc, ADst: string; AStart, AEnd: Double;
  ABitrate: Integer; out AExe, AParams, ADest, AError: string): Boolean;
var
  Ext, Codec: string;
  Dur, StartAt, EndAt: Double;
  Rate: Integer;
begin
  Result := False;
  AExe := '';
  AParams := '';
  ADest := ADst;
  AError := '';
  if (ASrc = '') or (ADest = '') or not FileExists(ASrc) then
  begin
    AError := L('meta.nofile');
    Exit;
  end;
  if SameText(ExpandFileName(ASrc), ExpandFileName(ADest)) then
  begin
    AError := L('meta.nooverwrite');
    Exit;
  end;
  AExe := FindFfmpeg;
  if AExe = '' then
  begin
    AError := L('meta.noff.audio') + sLineBreak + L('meta.noff.near');
    Exit;
  end;
  StartAt := AStart;
  EndAt := AEnd;
  if EndAt <= StartAt then
    EndAt := StartAt + 0.2;
  Rate := ABitrate;
  if Rate < 64 then
    Rate := 64;
  if Rate > 320 then
    Rate := 320;
  Dur := Max(0.05, EndAt - StartAt);
  Ext := LowerCase(ExtractFileExt(ADest));
  if Ext = '.mp3' then
    Codec := Format('-acodec libmp3lame -b:a %dk', [Rate])
  else if Ext = '.wav' then
    Codec := '-acodec pcm_s16le'
  else if Ext = '.flac' then
    Codec := '-acodec flac'
  else
  begin
    if Ext <> '.m4a' then
      ADest := ChangeFileExt(ADest, '.m4a');
    Codec := Format('-acodec aac -b:a %dk', [Rate]);
  end;
  AParams := Format(
    '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -vn %s "%s"',
    [FfNum(Max(0, StartAt)), ASrc, FfNum(Dur), Codec, ADest]);
  Result := True;
end;

function ExportAudioOnly(const ASrc, ADst: string; AStart, AEnd: Double;
  ABitrate: Integer; out AError: string): Boolean;
var
  Exe, Params, Dest: string;
begin
  Result := False;
  if not PlanAudioExport(ASrc, ADst, AStart, AEnd, ABitrate, Exe, Params, Dest, AError) then
    Exit;
  if FileExists(Dest) then
  try
    TFile.Delete(Dest);
  except
  end;
  Result := RunHidden(Exe, Params) and FileExists(Dest) and (TFile.GetSize(Dest) > 32);
  if not Result then
    AError := L('meta.audiofail');
end;

function PlanClipCopy(const ASrc, ADst: string; AStart, AEnd: Double;
  out AExe, AParams, AError: string): Boolean;
var
  Dur, StartAt, EndAt: Double;
begin
  Result := False;
  AExe := '';
  AParams := '';
  AError := '';
  if (ASrc = '') or (ADst = '') or not FileExists(ASrc) then
  begin
    AError := L('meta.nofile');
    Exit;
  end;
  if SameText(ExpandFileName(ASrc), ExpandFileName(ADst)) then
  begin
    AError := L('meta.nooverwrite');
    Exit;
  end;
  AExe := FindFfmpeg;
  if AExe = '' then
  begin
    AError := L('meta.noff.frag') + sLineBreak + L('meta.noff.near');
    Exit;
  end;
  StartAt := AStart;
  EndAt := AEnd;
  if EndAt <= StartAt then
    EndAt := StartAt + 0.2;
  Dur := Max(0.05, EndAt - StartAt);
  AParams := Format(
    '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s -c copy -map 0 -avoid_negative_ts make_zero "%s"',
    [FfNum(Max(0, StartAt)), ASrc, FfNum(Dur), ADst]);
  Result := True;
end;

function ExportClipCopy(const ASrc, ADst: string; AStart, AEnd: Double;
  out AError: string): Boolean;
var
  Exe, Params: string;
  StartAt, EndAt: Double;
begin
  Result := False;
  StartAt := AStart;
  EndAt := AEnd;
  if EndAt <= StartAt then
    EndAt := StartAt + 0.2;
  if StartAt > 0.05 then
    Exit(ExportClipEncode(ASrc, ADst, StartAt, EndAt, 18, AError));
  if not PlanClipCopy(ASrc, ADst, StartAt, EndAt, Exe, Params, AError) then
    Exit;
  if FileExists(ADst) then
  try
    TFile.Delete(ADst);
  except
  end;
  Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 0);
  if not Result then
    AError := L('meta.copyfail');
end;

function ExportClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; out AError: string): Boolean;
begin
  Result := ExportClipEncode(ASrc, ADst, AStart, AEnd, ACrf, '', AError);
end;

function PlanClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; const AVf: string; out AExe, AParams, AError: string): Boolean;
var
  Ext, VCodec, Vf: string;
  Dur, StartAt, EndAt: Double;
  Crf: Integer;
begin
  Result := False;
  AExe := '';
  AParams := '';
  AError := '';
  if (ASrc = '') or (ADst = '') or not FileExists(ASrc) then
  begin
    AError := L('meta.nofile');
    Exit;
  end;
  if SameText(ExpandFileName(ASrc), ExpandFileName(ADst)) then
  begin
    AError := L('meta.nooverwrite');
    Exit;
  end;
  AExe := FindFfmpeg;
  if AExe = '' then
  begin
    AError := L('meta.noff.frag') + sLineBreak + L('meta.noff.near');
    Exit;
  end;
  StartAt := AStart;
  EndAt := AEnd;
  if EndAt <= StartAt then
    EndAt := StartAt + 0.2;
  Crf := ACrf;
  if Crf < 18 then
    Crf := 18;
  if Crf > 32 then
    Crf := 32;
  Dur := Max(0.05, EndAt - StartAt);
  Ext := LowerCase(ExtractFileExt(ADst));
  if Ext = '.webm' then
    VCodec := Format('-c:v libvpx-vp9 -crf %d -b:v 0 -c:a libopus -b:a 128k', [Crf])
  else
    VCodec := Format('-c:v libx264 -preset veryfast -crf %d -c:a aac -b:a 192k -movflags +faststart', [Crf]);
  Vf := '';
  if AVf <> '' then
  begin
    if Pos('scale=', AVf) = 0 then
      Vf := AVf + ',scale=trunc(iw/2)*2:trunc(ih/2)*2'
    else
      Vf := AVf;
    Vf := '-vf "' + Vf + '" ';
  end;
  AParams := Format(
    '-nostdin -hide_banner -loglevel error -y -ss %s -i "%s" -t %s %s%s "%s"',
    [FfNum(Max(0, StartAt)), ASrc, FfNum(Dur), Vf, VCodec, ADst]);
  Result := True;
end;

function ExportClipEncode(const ASrc, ADst: string; AStart, AEnd: Double;
  ACrf: Integer; const AVf: string; out AError: string): Boolean;
var
  Exe, Params: string;
begin
  Result := False;
  if not PlanClipEncode(ASrc, ADst, AStart, AEnd, ACrf, AVf, Exe, Params, AError) then
    Exit;
  if FileExists(ADst) then
  try
    TFile.Delete(ADst);
  except
  end;
  Result := RunHidden(Exe, Params) and FileExists(ADst) and (TFile.GetSize(ADst) > 0);
  if not Result then
    AError := L('meta.encodefail');
end;
{$ENDIF}

constructor TMetaCache.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FItems := TDictionary<string, string>.Create;
  FPending := TDictionary<string, Boolean>.Create;
  FQueue := TQueue<string>.Create;
end;

destructor TMetaCache.Destroy;
begin
  Shutdown;
  FQueue.Free;
  FPending.Free;
  FItems.Free;
  FLock.Free;
  inherited;
end;

procedure TMetaCache.Shutdown;
begin
  FShuttingDown := True;
  FLock.Enter;
  try
    FQueue.Clear;
    FPending.Clear;
  finally
    FLock.Leave;
  end;
end;

function TMetaCache.Quiescent: Boolean;
begin
  Result := FBusy = 0;
end;

function TMetaCache.TryGet(const APath: string; out AText: string): Boolean;
begin
  AText := '';
  Result := False;
  if (APath = '') or FShuttingDown then
    Exit;
  FLock.Enter;
  try
    Result := FItems.TryGetValue(LowerCase(APath), AText);
  finally
    FLock.Leave;
  end;
end;

procedure TMetaCache.RequestAsync(const APath: string);
var
  Key, Dummy: string;
  Ext: string;
begin
  if FShuttingDown or (APath = '') then
    Exit;
  Ext := LowerCase(ExtractFileExt(APath));
  if not (IsImageMetaExt(Ext) or IsMediaMetaExt(Ext) or IsFrameMetaExt(Ext)) then
    Exit;
  Key := LowerCase(APath);
  FLock.Enter;
  try
    if FItems.TryGetValue(Key, Dummy) then
      Exit;
    if FPending.ContainsKey(Key) then
      Exit;
    FPending.Add(Key, True);
    FQueue.Enqueue(APath);
  finally
    FLock.Leave;
  end;
  Pump;
end;

function TMetaCache.HasWork: Boolean;
begin
  FLock.Enter;
  try
    Result := (FQueue.Count > 0) or (FBusy > 0);
  finally
    FLock.Leave;
  end;
end;

function TMetaCache.Generation: Integer;
begin
  Result := FGeneration;
end;

procedure TMetaCache.Invalidate(const APath: string);
var
  Key: string;
begin
  if APath = '' then
    Exit;
  Key := LowerCase(APath);
  FLock.Enter;
  try
    FItems.Remove(Key);
    FPending.Remove(Key);
  finally
    FLock.Leave;
  end;
  TInterlocked.Increment(FGeneration);
end;

procedure TMetaCache.StartJob(const APath: string);
begin
  TThread.CreateAnonymousThread(
    procedure
    var
      Text, Key: string;
      Gen: Integer;
    begin
      try
{$IFDEF MSWINDOWS}
        CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
{$ENDIF}
        try
          if not FShuttingDown then
          begin
            Gen := FGeneration;
            Text := ReadMetaText(APath);
            if (not FShuttingDown) and (FGeneration <> Gen) then
              Text := ReadMetaText(APath);
          end;
        finally
{$IFDEF MSWINDOWS}
          CoUninitialize;
{$ENDIF}
        end;
        if not FShuttingDown then
        begin
          Key := LowerCase(APath);
          FLock.Enter;
          try
            FItems.AddOrSetValue(Key, Text);
            FPending.Remove(Key);
          finally
            FLock.Leave;
          end;
          TInterlocked.Increment(FGeneration);
        end;
      except
        FLock.Enter;
        try
          FPending.Remove(LowerCase(APath));
        finally
          FLock.Leave;
        end;
      end;
      TInterlocked.Decrement(FBusy);
      if not FShuttingDown then
        Pump;
    end).Start;
end;

procedure TMetaCache.Pump;
var
  Path: string;
begin
  while True do
  begin
    Path := '';
    FLock.Enter;
    try
      if FShuttingDown or (FQueue.Count = 0) or (FBusy >= MaxWorkers) then
        Exit;
      Path := FQueue.Dequeue;
      TInterlocked.Increment(FBusy);
    finally
      FLock.Leave;
    end;
    if Path <> '' then
      StartJob(Path);
  end;
end;

initialization
  GlobalMetaCache := TMetaCache.Create;

finalization
  if Assigned(GlobalMetaCache) then
  begin
    GlobalMetaCache.Shutdown;
    if GlobalMetaCache.Quiescent then
      FreeAndNil(GlobalMetaCache);
  end;

end.

