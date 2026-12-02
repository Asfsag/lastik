!macro customHeader
  !define MUI_FINISHPAGE_SHOWREADME "$INSTDIR\Как пользоваться.txt"
  !define MUI_FINISHPAGE_SHOWREADME_TEXT "Instructions / Показать инструкцию"
!macroend
!macro customInstall
  CreateShortCut "$SMPROGRAMS\Ластик - как пользоваться.lnk" "$INSTDIR\Как пользоваться.txt"
!macroend
!macro customUnInstall
  Delete "$SMPROGRAMS\Ластик - как пользоваться.lnk"
!macroend
