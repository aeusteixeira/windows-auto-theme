@echo off
REM Remove a tarefa agendada do windows-auto-theme.
REM O tema atual do Windows e mantido como esta.
setlocal
cd /d "%~dp0"

echo.
echo   Removendo a tarefa agendada...
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0auto-theme.ps1" -Uninstall

echo.
echo   O tema atual do Windows foi mantido. Para voltar a trocar
echo   de tema no sol, rode instalar.bat de novo.
echo.
pause
