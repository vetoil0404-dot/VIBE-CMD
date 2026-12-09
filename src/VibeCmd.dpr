program VibeCmd;

uses
  System.StartUpCopy,
  FMX.Forms,
  FMX.Skia,
  uMain in 'uMain.pas',
  uFilePanel in 'uFilePanel.pas',
  uFileModel in 'uFileModel.pas',
  uArchiveEngine in 'uArchiveEngine.pas',
  uThumbCache in 'uThumbCache.pas',
  uHtmlThumb in 'uHtmlThumb.pas',
  uIconCache in 'uIconCache.pas',
  uWinFileDrag in 'uWinFileDrag.pas',
  uClipboardImage in 'uClipboardImage.pas',
  uWinBrowserDrop in 'uWinBrowserDrop.pas',
  uWinShellMenu in 'uWinShellMenu.pas',
  uDirWatcher in 'uDirWatcher.pas',
  uThemeManager in 'uThemeManager.pas',
  uFluentChrome in 'uFluentChrome.pas',
  uFluentEdit in 'uFluentEdit.pas',
  uFluentComboBox in 'uFluentComboBox.pas',
  uFluentDatePicker in 'uFluentDatePicker.pas',
  uDriveBar in 'uDriveBar.pas',
  uLaunchDock in 'uLaunchDock.pas',
  uAppSettings in 'uAppSettings.pas',
  uLang in 'uLang.pas',
  uLangBind in 'uLangBind.pas',
  uFileOps in 'uFileOps.pas',
  uFileOpEngine in 'uFileOpEngine.pas',
  uFileLock in 'uFileLock.pas',
  uFileOpProgressForm in 'uFileOpProgressForm.pas',
  uConflictDialog in 'uConflictDialog.pas',
  uMapDriveDialog in 'uMapDriveDialog.pas',
  uBinConfirmDialog in 'uBinConfirmDialog.pas',
  uFilePreview in 'uFilePreview.pas',
  uFontConvert in 'uFontConvert.pas',
  uQuickViewForm in 'uQuickViewForm.pas',
  uSettingsForm in 'uSettingsForm.pas',
  uMultiRename in 'uMultiRename.pas',
  uMultiRenameForm in 'uMultiRenameForm.pas',
  uFileSearch in 'uFileSearch.pas',
  uSearchForm in 'uSearchForm.pas',
  uSpreadsheetData in 'uSpreadsheetData.pas',
  uSpreadsheetGrid in 'uSpreadsheetGrid.pas',
  uDocumentData in 'uDocumentData.pas',
  uDocumentView in 'uDocumentView.pas',
  uTextCode in 'uTextCode.pas',
  uCodeView in 'uCodeView.pas',
  uImageSniff in 'uImageSniff.pas',
  uPdfium in 'uPdfium.pas',
  uPsdPreview in 'uPsdPreview.pas',
  uVecPreview in 'uVecPreview.pas',
  uDxfPreview in 'uDxfPreview.pas',
  u3mf in 'u3mf.pas',
  uMeshPreview in 'uMeshPreview.pas',
  uHdrPreview in 'uHdrPreview.pas',
  uMpvPlayer in 'uMpvPlayer.pas',
  uMetaCache in 'uMetaCache.pas',
  uFolderSize in 'uFolderSize.pas',
  uPeInfo in 'uPeInfo.pas',
  uNetworkVfs in 'uNetworkVfs.pas',
  uNetworkPanel in 'uNetworkPanel.pas',
  uUpdate in 'uUpdate.pas';

{$R *.res}

begin
  NoteAppStart;
  if TryActivateRunningInstance then
    Halt(0);
  if not PrepareSkiaLibrary then
    Halt(1);
  GlobalUseSkia := True;
  ClearTcCloneTemp;
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
