; LiteRetail COUNTER PC installer additions (included by electron-builder, see electron-builder.counter.yml).
;
; Only the billing app: no server, no PostgreSQL. One page after "Choose install location": the Main PC's IP
; address and this counter's code. After the files are copied, resources\write-counter.ps1 writes
; C:\ProgramData\LiteRetailer\counter.json (printer settings already there are kept).
; Silent auto-updates change nothing: counter.json stays as it is.
; The full installer (installer.nsh) still offers "Counter PC" too, for a store that has only that file.

!include nsDialogs.nsh
!include LogicLib.nsh
!include MUI2.nsh

!define APP_PORT "5000"

; Never on the Main PC: this installer has no server, and installing it there would replace the server's program
; files. The Main PC is the PC with the server's settings file, backend.env.
!macro customInit
  ReadEnvStr $0 "ProgramData"
  ${If} ${FileExists} "$0\LiteRetailer\backend.env"
    ${IfNot} ${Silent}
      MessageBox MB_ICONSTOP "This PC is the store's Main PC: it runs the LiteRetail server.$\r$\n$\r$\nThis installer is only for billing counters. On the Main PC use the Main PC installer (LiteRetail-Setup-....exe)."
    ${EndIf}
    Abort
  ${EndIf}
!macroend

!ifndef BUILD_UNINSTALLER

Var ServerIp
Var CounterCode
Var hServerIp
Var hCounterCode

!macro customPageAfterChangeDir
  Page custom CounterPageCreate CounterPageLeave
!macroend

Function CounterPageCreate
  ${If} $CounterCode == ""
    StrCpy $CounterCode "C02"
  ${EndIf}
  !insertmacro MUI_HEADER_TEXT "Counter" "Connect this counter to the Main PC."
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateLabel} 0 0 100% 20u "Enter the Main PC's IP address on the store network (on the Main PC run 'ipconfig' and use its IPv4 address, e.g. 192.168.1.10)."
  Pop $0
  ${NSD_CreateLabel} 0 30u 30% 12u "Main PC IP address"
  Pop $0
  ${NSD_CreateText} 32% 28u 50% 12u $ServerIp
  Pop $hServerIp
  ${NSD_CreateLabel} 0 48u 30% 12u "Counter code"
  Pop $0
  ${NSD_CreateDropList} 32% 46u 20% 60u ""
  Pop $hCounterCode
  ${NSD_CB_AddString} $hCounterCode "C02"
  ${NSD_CB_AddString} $hCounterCode "C03"
  ${NSD_CB_AddString} $hCounterCode "C04"
  ${NSD_CB_AddString} $hCounterCode "C05"
  ${NSD_CB_SelectString} $hCounterCode $CounterCode
  ${NSD_CreateLabel} 0 66u 100% 28u "Each counter PC needs a different code. C01 is the Main PC. More counters can be added in LiteRetail under Admin > Counters."
  Pop $0
  nsDialogs::Show
FunctionEnd

Function CounterPageLeave
  ${NSD_GetText} $hServerIp $ServerIp
  ${NSD_GetText} $hCounterCode $CounterCode
  ${If} $ServerIp == ""
    MessageBox MB_ICONEXCLAMATION "Enter the Main PC's IP address."
    Abort
  ${EndIf}
  ; The address goes on a command line: no spaces or quotes.
  StrCpy $1 0
  check:
    StrCpy $2 $ServerIp 1 $1
    ${If} $2 == ""
      Goto checked
    ${EndIf}
    ${If} $2 == '"'
    ${OrIf} $2 == " "
      MessageBox MB_ICONEXCLAMATION "The IP address cannot contain spaces or quotes."
      Abort
    ${EndIf}
    IntOp $1 $1 + 1
    Goto check
  checked:
FunctionEnd

!macro customInstall
  ${IfNot} ${Silent}
    ; A small PowerShell script writes counter.json (this installer carries no backend to do it).
    DetailPrint "Connecting this counter to http://$ServerIp:${APP_PORT} as $CounterCode..."
    nsExec::ExecToStack 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\resources\write-counter.ps1" -Code $CounterCode -ApiUrl "http://$ServerIp:${APP_PORT}/api/v1"'
    Pop $0
    Pop $1
    DetailPrint $1
    ${If} $0 != 0
      MessageBox MB_ICONSTOP "The counter settings could not be saved:$\r$\n$\r$\n$1"
      Abort
    ${EndIf}
    ; Every Windows user may save printer settings into counter.json.
    ReadEnvStr $R8 "ProgramData"
    nsExec::Exec 'icacls "$R8\LiteRetailer\counter.json" /grant *S-1-5-32-545:M'
    Pop $0
  ${EndIf}
!macroend

!endif
