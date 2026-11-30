@echo off
setlocal EnableExtensions EnableDelayedExpansion
pushd "%~dp0"
set "CLINCH_DB=%CD%\data\clinch-connected-demo.sqlite"
set "CLINCH_SYNC_LIVE=1"

if not exist "%CLINCH_DB%" (
  echo Connected demo database not found:
  echo %CLINCH_DB%
  echo Start Clinch Shared Demo.cmd once first.
  pause
  exit /b 1
)
if not exist "node_modules\firebase-admin" (
  echo Installing the sync package, one time...
  call npm install
  if errorlevel 1 (
    pause
    exit /b 1
  )
)
if defined FIRESTORE_EMULATOR_HOST (
  echo Syncing to Firestore emulator at %FIRESTORE_EMULATOR_HOST%.
) else (
  if not exist "%APPDATA%\gcloud\application_default_credentials.json" (
    echo Google sign-in is missing on this PC. Run this once, then start again:
    echo   gcloud auth application-default login
    pause
    exit /b 1
  )
  echo WARNING: this will write live data to Firestore project clinch-demo.
  set /p "CLINCH_SYNC_CONFIRM=Type LIVE to continue: "
  if /I not "!CLINCH_SYNC_CONFIRM!"=="LIVE" (
    echo Live sync cancelled.
    popd
    exit /b 0
  )
)
echo Using database: %CLINCH_DB%
echo Keep this window open. Press Ctrl+C to stop.
node server\clinch-sync.mjs
if errorlevel 1 pause
popd
