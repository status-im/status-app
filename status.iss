#define   Name       "Status"
#define   Publisher  "Status.im"
#define   URL        "https://status.app"
#define   ExeName    "Status.exe"
#define   IcoName    "status.ico"
#define   FileProgId "StatusApp.File"

[Setup]

; Generated from Tools -> Generate GUID
AppId={{F3E2EDB6-78E8-4539-9C8B-A78F059D8647}}

AppName={#Name}
AppVersion={#Version}
AppPublisher={#Publisher}
AppPublisherURL={#URL}
AppSupportURL={#URL}
AppUpdatesURL={#URL}
DefaultDirName={localappdata}\{#Name}App
UsePreviousAppDir=no
PrivilegesRequired=admin
WizardStyle=modern
UninstallDisplayIcon={app}\{#ExeName}
DefaultGroupName={#Name}
CloseApplications=yes
ArchitecturesInstallIn64BitMode=x64
; Explorer rereads "Open with" once the [Registry] entries are written
ChangesAssociations=yes

; output dir for installer
OutputBaseFileName={#BaseName}

; Icon file
SetupIconFile=resources\{#IcoName}

; Compression (default is lzma2/max)
SolidCompression=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "ko"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "cs"; MessagesFile: "compiler:Languages\Czech.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "ua"; MessagesFile: "compiler:Languages\Ukrainian.isl"
Name: "bg"; MessagesFile: "compiler:Languages\Bulgarian.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "pl"; MessagesFile: "compiler:Languages\Polish.isl"
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
; not shipped with Inno Setup: from its unofficial translations, copied next to this file by the Makefile
Name: "ro"; MessagesFile: "languages\Romanian.isl"
Name: "sr"; MessagesFile: "languages\SerbianCyrillic.isl"
Name: "sr_Latn"; MessagesFile: "languages\SerbianLatin.isl"
Name: "be"; MessagesFile: "languages\Belarusian.isl"

[Files]

; Path to exe on 
Source: {#ExeName}; DestDir: "{app}"; Flags: ignoreversion

; Resources
Source: "bin\*"; DestDir: "{app}\bin"; Flags: ignoreversion recursesubdirs createallsubdirs

Source: "resources\*"; DestDir: "{app}\resources"; Flags: ignoreversion recursesubdirs createallsubdirs

Source: "vendor\*"; DestDir: "{app}\vendor"; Flags: ignoreversion recursesubdirs createallsubdirs

[Tasks]
Name: desktopicon; Description: "Create a &desktop icon"; GroupDescription: "Additional icons:";

[Icons]
Name: "{group}\{#Name}"; Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"
Name: "{group}\Uninstall {#Name}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\{#Name}"; Filename: "{app}\{#ExeName}"; IconFilename: "{app}\resources\{#IcoName}"; Tasks: desktopicon

[Run]
Filename: "{app}\vendor\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing VS2017 redistributable package (64 Bit)";
Filename: "{app}\{#ExeName}"; Description: {cm:LaunchProgram,{#Name}}; Flags: nowait postinstall skipifsilent

[InstallDelete]
Type: filesandordirs; Name: "{app}\bin"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"
Type: files; Name: "{userdesktop}\{#Name}"
Type: files; Name: "{commondesktop}\{#Name}"

[Registry]
Root: HKCR; Subkey: "status-app"; ValueType: "string"; ValueData: "URL:status-app Protocol"; Flags: uninsdeletekey
Root: HKCR; Subkey: "status-app"; ValueType: "string"; ValueName: "URL Protocol"; ValueData: ""
Root: HKCR; Subkey: "status-app\DefaultIcon"; ValueType: "string"; ValueData: "{app}\Status.exe,1"
Root: HKCR; Subkey: "status-app\shell\open\command"; ValueType: "string"; ValueData: """{app}\bin\Status.exe"" ""--uri=%1"""

; "Open with": Status is offered for the file types below (those of
; CFBundleDocumentTypes in Info.plist) and is never made their default.
; An OpenWithProgids entry only adds it to the list the user picks from.
Root: HKCR; Subkey: "{#FileProgId}"; ValueType: "string"; ValueData: "{#Name}"; Flags: uninsdeletekey
Root: HKCR; Subkey: "{#FileProgId}\DefaultIcon"; ValueType: "string"; ValueData: "{app}\bin\{#ExeName},0"
Root: HKCR; Subkey: "{#FileProgId}\shell\open"; ValueType: "string"; ValueName: "FriendlyAppName"; ValueData: "{#Name}"
Root: HKCR; Subkey: "{#FileProgId}\shell\open\command"; ValueType: "string"; ValueData: """{app}\bin\{#ExeName}"" ""%1"""
Root: HKCR; Subkey: ".png\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".jpg\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".jpeg\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".gif\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".webp\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".bmp\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".txt\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".json\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".pdf\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".mp3\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".wav\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCR; Subkey: ".webm\OpenWithProgids"; ValueType: "string"; ValueName: "{#FileProgId}"; ValueData: ""; Flags: uninsdeletevalue
; The name shown for Status.exe when the user browses to it in "Open with"
Root: HKCR; Subkey: "Applications\{#ExeName}"; ValueType: "string"; ValueName: "FriendlyAppName"; ValueData: "{#Name}"; Flags: uninsdeletekey

[Code]
function IsAppRunning(const FileName : string): Boolean;
var
  FSWbemLocator: Variant;
  FWMIService: Variant;
  FWbemObjectSet: Variant;
begin
  Result := false;
  FSWbemLocator := CreateOleObject('WBEMScripting.SWBEMLocator');
  FWMIService := FSWbemLocator.ConnectServer('', 'root\CIMV2', '', '');
  FWbemObjectSet := FWMIService.ExecQuery(Format('SELECT Name FROM Win32_Process Where Name="%s"',[FileName]));
  Result := (FWbemObjectSet.Count > 0);
  FWbemObjectSet := Unassigned;
  FWMIService := Unassigned;
  FSWbemLocator := Unassigned;
end;

function InitializeUninstall(): Boolean;
var
  ErrorCode: Integer;
begin
  Result := true;
  if IsAppRunning('{#ExeName}') then
  begin
    if MsgBox('Status application is still running. Do you want to terminate the app?', mbConfirmation, MB_YESNO or MB_DEFBUTTON1) = IDYES
    then
      ShellExec('', ExpandConstant('{sys}\taskkill.exe'),'/f /im {#ExeName}', '', SW_HIDE, ewWaitUntilTerminated, ErrorCode)
    else
      Result := false;
  end
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    if DirExists(ExpandConstant('{localappdata}\Status')) then 
      if MsgBox('Do you want to delete application data?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES
      then
        DelTree(ExpandConstant('{localappdata}\Status'), True, True, True);
  end;
end;

