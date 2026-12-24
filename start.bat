@echo off
rem Double-click to start Oneshot at http://localhost:12090 (pass another port as the first argument).
rem Close this window to stop the server.
setlocal
cd /d "%~dp0"
title Oneshot

set "PORT=12090"
if not "%~1"=="" set "PORT=%~1"

where ruby >nul 2>nul
if errorlevel 1 (
    for /d %%R in ("C:\Ruby*") do if exist "%%R\bin\ruby.exe" set "PATH=%%R\bin;%PATH%"
)
where ruby >nul 2>nul || (
    echo Ruby not found. Install Ruby with DevKit, e.g.: winget install RubyInstallerTeam.RubyWithDevKit.3.4
    pause
    exit /b 1
)

call bundle check >nul 2>nul || call bundle install || (
    pause
    exit /b 1
)

start "" /b powershell -NoProfile -Command "for ($i = 0; $i -lt 60; $i++) { try { Invoke-WebRequest -UseBasicParsing 'http://localhost:%PORT%/' -TimeoutSec 1 | Out-Null; break } catch { Start-Sleep 1 } }; Start-Process 'http://localhost:%PORT%/'"

call bundle exec rake "start[%PORT%]"
pause
