@echo off
rem run.bat: start the Bitcoin Sleeve Lab on Windows (double-click this file).
rem Finds Rscript (PATH first, then the newest C:\Program Files\R\R-*\bin), runs run.R,
rem and keeps the window open at the end so any error stays readable.
chcp 65001 >nul
setlocal
cd /d "%~dp0"

set "RSCRIPT="
where Rscript >nul 2>nul && set "RSCRIPT=Rscript"
if not defined RSCRIPT (
  for /f "delims=" %%D in ('dir /b /ad /o:n "%ProgramFiles%\R\R-*" 2^>nul') do (
    if exist "%ProgramFiles%\R\%%D\bin\Rscript.exe" set "RSCRIPT=%ProgramFiles%\R\%%D\bin\Rscript.exe"
  )
)

if not defined RSCRIPT (
  echo.
  echo R не найден. Установите R с https://cran.r-project.org и запустите run.bat ещё раз.
  echo R was not found. Install R from https://cran.r-project.org and run run.bat again.
  echo.
  pause
  exit /b 1
)

echo Using R: %RSCRIPT%
echo Starting the Bitcoin Sleeve Lab at http://127.0.0.1:8000 ...
echo Close this window or press Ctrl+C to stop it.
echo.
"%RSCRIPT%" run.R
set "CODE=%ERRORLEVEL%"
echo.
echo run.R finished with exit code %CODE%.
pause
exit /b %CODE%
