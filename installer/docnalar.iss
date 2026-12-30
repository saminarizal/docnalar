#ifndef AppVersion
  #error Pass the version, for example /DAppVersion=1.2.3
#endif

[Setup]
AppId={{7E0C0B1B-5B0F-4E0E-9B0B-3D6F2B7C4A51}
AppName=DocNalar
AppVersion={#AppVersion}
AppPublisher=Samin Arizal
DefaultDirName={autopf}\DocNalar
DefaultGroupName=DocNalar
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=DocNalar-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\docnalar.exe

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\DocNalar"; Filename: "{app}\docnalar.exe"
Name: "{autodesktop}\DocNalar"; Filename: "{app}\docnalar.exe"; Tasks: desktopicon

[Tasks]
Name: desktopicon; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Run]
Filename: "{app}\docnalar.exe"; Description: "{cm:LaunchProgram,DocNalar}"; Flags: nowait postinstall skipifsilent
