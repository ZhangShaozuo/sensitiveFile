@echo off
setlocal
cd /d "%~dp0"
if not defined DEVECO_HOME if exist "%ProgramFiles%\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" set "DEVECO_HOME=%ProgramFiles%\Huawei\DevEco Studio"
if not defined DEVECO_HOME if exist "%ProgramFiles%\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.cmd" set "DEVECO_HOME=%ProgramFiles%\Huawei\DevEco Studio"
if defined DEVECO_HOME (
  set "PATH=%DEVECO_HOME%\tools\node;%DEVECO_HOME%\tools\ohpm\bin;%DEVECO_HOME%\tools\hvigor\bin;%DEVECO_HOME%\jbr\bin;%PATH%"
  if not defined DEVECO_SDK_HOME set "DEVECO_SDK_HOME=%DEVECO_HOME%\sdk"
  if not defined JAVA_HOME set "JAVA_HOME=%DEVECO_HOME%\jbr"
)
where ohpm >nul 2>nul || goto env_error
where hvigorw >nul 2>nul || goto env_error
call ohpm install
if errorlevel 1 goto failed
call hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
if errorlevel 1 goto failed
dir /s /b entry\build\default\outputs\*.hap || goto failed
echo Confirm the output is signed for your device before installing.
exit /b 0
:env_error
echo Set DEVECO_HOME to the DevEco Studio directory or add ohpm and hvigorw to PATH.
exit /b 2
:failed
echo Build failed. Check SDK 6.0.1 API 21 and DevEco project sync.
exit /b 1
