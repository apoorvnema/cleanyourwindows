; Inno Setup script for cleanyourwindows-setup.exe (built by .github/workflows/release.yml).
; Per-user install (no admin): %LOCALAPPDATA%\Programs\cleanyourwindows, Start menu shortcut, optional desktop icon,
; listed in Settings > Apps for uninstall. The app's own updater re-runs this setup silently with /relaunch=1.
;   iscc /DAppVersion=1.2.0 installer\cleanyourwindows.iss      (expects dist\cleanyourwindows.exe)

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "cleanyourwindows"
#define AppExe "cleanyourwindows.exe"
#define AppUrl "https://github.com/apoorvnema/cleanyourwindows"

[Setup]
AppId={{6F0E4B5D-2C1A-4B8E-9D3F-7A5C1E2B9D40}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Apoorv Nema
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}/releases
VersionInfoVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
MinVersion=10.0
LicenseFile=..\LICENSE
OutputDir=..\dist
OutputBaseFilename=cleanyourwindows-setup
SetupIconFile=..\app\icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\dist\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Normal interactive install: optional "Launch" checkbox on the last page.
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Silent update started from inside the app: start the new version again.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: RelaunchAfterUpdate

[UninstallDelete]
; Scripts the app unpacks per version (reports in Documents are kept).
Type: filesandordirs; Name: "{localappdata}\cleanyourwindows"

[Code]
function RelaunchAfterUpdate: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:relaunch|0}') = '1');
end;
