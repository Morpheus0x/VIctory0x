@echo off
rem Runs victory.exe for this baseline. <game-dir> and <data-dir> are required;
rem the repository is the current directory unless given as the third argument.
rem The frame a display change (the in-game phone) presents is saved, with its
rem pass list and render targets, to <data-dir>\cap.
setlocal EnableExtensions
if "%~2"=="" goto usage
set "GAMEDIR=%~1"
for %%I in ("%GAMEDIR%\.") do set "GAMEDIR=%%~fI"
set "GAME=%GAMEDIR%\game_scarlett_master.exe"
set "DATA=%~2"
for %%I in ("%DATA%\.") do set "DATA=%%~fI"
set "REPO=%~3"
if not defined REPO set "REPO=%CD%"
set "CACHE=%DATA%\cache"
set "DATADIR=%DATA%\data"
set "LOGS=%DATA%\logs"
set "CAP=%DATA%\cap"
set "EXE=%REPO%\target\diag\victory.exe"

if not exist "%GAME%" (
  echo [!] game_scarlett_master.exe not found in %GAMEDIR%
  exit /b 2
)
if not exist "%EXE%" (
  echo [!] %EXE% not found - run build.bat first
  exit /b 2
)
for %%D in ("%DATA%" "%CACHE%" "%DATADIR%" "%LOGS%" "%CAP%") do if not exist "%%~D" mkdir "%%~D"
set "BRANCH="
for /f "delims=" %%b in ('git -C "%REPO%" rev-parse --abbrev-ref HEAD 2^>nul') do set "BRANCH=%%b"
if /i "%BRANCH%"=="HEAD" for /f "delims=" %%b in ('git -C "%REPO%" rev-parse --short HEAD 2^>nul') do set "BRANCH=detached-%%b"
if not defined BRANCH set "BRANCH=unknown"
set "BRANCH=%BRANCH:/=-%"
for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "TS=%%T"
set "LOG=%LOGS%\run_%TS%_%BRANCH%.log"

goto body

:usage
echo usage: %~nx0 ^<game-dir^> ^<data-dir^> [repo]
echo.
echo   game-dir   folder holding game_scarlett_master.exe
echo   data-dir   root for cache, data (saves), logs and cap
echo   repo       repository root (default: the current directory)
exit /b 2

:body

set "VICTORY_GAME_DIR=%GAMEDIR%"
set "VICTORY_CACHE_DIR=%CACHE%"
set "VICTORY_DATA_DIR=%DATADIR%"
rem Quiet, but keep the 5-second frame breakdown and the title's own frame
rem timer: that is this base's replacement for the old frame.log.
if not defined VICTORY_LOG set VICTORY_LOG=warn,victory_gpu::host=info,victory_gpu::queue=info
set VICTORY_TIMER_LOG=1
set RUST_BACKTRACE=1
rem The fork's own launcher (scripts/play.ps1) enables these; without them
rem THIN lists, joined submissions, relay/land and card steps stay off.
set VICTORY_TEXTURE_NO_WAIT=1
set VICTORY_RELAY=2
set VICTORY_WIDE_BACK=1
set VICTORY_CARD_REHASH_RUNS=1
set VICTORY_JOIN_COPIES=1
set VICTORY_INDIRECT_WINDOW=1
set VICTORY_RELAY_COPY=1
set VICTORY_CARD_STEPS=2
set VICTORY_INDIRECT_BATCH=2
set VICTORY_MAP_THREADS=1
set VICTORY_TITLE_PRIORITIES=0
set VICTORY_CARD_AWAKE=1
set VICTORY_SHOW_AFTER=1
set VICTORY_D3D12_DRED=light
set VICTORY_THIN=1
set VICTORY_JOIN_PARTS=8
set VICTORY_UPLOAD_AHEAD=1
rem Stopgap until the sky-following ambient is ported onto this tree: the
rem constant beloooo used, instead of the screen-radiance estimate.
set VICTORY_AMBIENT=constant:0.6
set VICTORY_WINDOW_MAX=1920x1080
rem The texture queue was full when the phone opened: "the card has no room
rem for more; they wait" with ~28,000 textures waiting, the phone's UI among
rem them. The render-target reserve counted on top of the card's use starved
rem it; leave a little more of the budget to textures and a smaller reserve.
set VICTORY_TEXTURE_ROOM_PERCENT=95
set VICTORY_CARD_ROOM_FOR_TARGETS_MB=512
rem Record the pipelines the title creates, so `victory warm --used` can make
rem them ahead of later runs (one entry per new pipeline; tiny).
set VICTORY_PIPELINE_BOOK=1
rem The frame a display change (the in-game phone) presents is saved, with
rem its pass list and render targets, to cap\ (only that frame).
set "VICTORY_CAPTURE=%CAP%"
set "VICTORY_CAPTURE_ONLY=1"
rem Also a picture every 30 frames (~2 s): the phone's frame is found even
rem if its display change does not go through the queue's SuspendX.
set VICTORY_CAPTURE_EVERY=30
rem The phone's own shaders (title hashes): a captured frame lists the
rem material record and the texture slots these draws read, with what the
rem title and the host hold there (VICTORY_LIST_SLOTS).
if not defined VICTORY_LIST_SLOTS set VICTORY_LIST_SLOTS=3bfe730f,a5d8f398

set "STAMP=%CACHE%\warm.sha"
for /f %%H in ('powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 -LiteralPath '%EXE%').Hash.ToLower()"') do set "SHA=%%H"
set "OLD="
if exist "%STAMP%" for /f "usebackq delims=" %%S in ("%STAMP%") do set "OLD=%%S"
if /i "%OLD%"=="%SHA%" goto pipelines

:warm
echo [warm] translating every shader for this build into %CACHE%
if exist "%GAMEDIR%\shaders.rpf" (
  "%EXE%" shaders "%GAMEDIR%\shaders.rpf"
) else (
  "%EXE%" shaders "%GAMEDIR%"
)
if errorlevel 1 (
  echo [!] shader warm-up failed - running anyway
) else (
  >"%STAMP%" echo %SHA%
)

:pipelines
if not exist "%CACHE%\pipelines\known-pipelines.bin" goto run
echo [warm] making host pipelines earlier runs recorded (victory warm --used)
"%EXE%" warm --used
if errorlevel 1 echo [!] pipeline warm-up failed - running anyway

:run
echo === run %DATE% %TIME% === >> "%LOG%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$enc = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false; $sw = New-Object -TypeName System.IO.StreamWriter -ArgumentList '%LOG%', $true, $enc; $sw.AutoFlush = $true; & '%EXE%' run '%GAME%' --execute --console series-x --unimplemented zero 2>&1 | ForEach-Object { $_; $sw.WriteLine($_) }; $code = $LASTEXITCODE; $sw.Close(); exit $code"

echo.
echo exit %ERRORLEVEL%
echo run log: %LOG%
endlocal & exit /b %ERRORLEVEL%
