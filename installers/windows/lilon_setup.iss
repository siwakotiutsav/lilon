; LILON — Learn Indigenous Languages of Nepal ("Speak Your Roots.")
; Native Windows x64 Installer (Inno Setup 6)
; Strictly GitHub-only, non-commercial distribution: https://github.com/siwakotiutsav/lilon

#ifndef MyAppVersion
  #define MyAppVersion "4.5.1"
#endif

#define MyAppName "LILON"
#define MyAppFullName "LILON — Learn Indigenous Languages of Nepal"
#define MyAppPublisher "LILON Community (GitHub-Only, Non-Commercial)"
#define MyAppURL "https://github.com/siwakotiutsav/lilon"
#define MyAppExeName "spanish_lingo_offline.exe"

[Setup]
AppId={{8E4C7A91-3D2F-4B65-A19E-2F7D6C8B4100}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppFullName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoProductName={#MyAppFullName}
VersionInfoProductVersion={#MyAppVersion}.0
VersionInfoDescription=Offline-first multilingual language learning platform for Nepal's indigenous languages
VersionInfoCopyright=Copyright (c) 2026 LILON Contributors (Non-Commercial GitHub-Only)
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
LicenseFile=..\..\LICENSE
OutputDir=..\..\release_assets
OutputBaseFilename=lilon-v{#MyAppVersion}-windows-x64-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\lilon_app_icon.ico
UninstallDisplayName={#MyAppFullName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\windows\runner\resources\app_icon.ico"; DestDir: "{app}"; DestName: "lilon_app_icon.ico"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\lilon_app_icon.ico"; Comment: "Learn Indigenous Languages of Nepal — Speak Your Roots."
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"; IconFilename: "{app}\lilon_app_icon.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\lilon_app_icon.ico"; Tasks: desktopicon; Comment: "Learn Indigenous Languages of Nepal — Speak Your Roots."

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
