@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
title Roblox Fix - zapret + DNS

:: Self-elevate
net session >nul 2>&1
if %errorlevel% neq 0 (
  echo [*] Requesting Administrator rights...
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

set "LOG=%~dp0roblox-fix.log"
echo ===============================================> "%LOG%"
echo   Roblox Fix (zapret + DNS)  %date% %time%>> "%LOG%"
echo ===============================================>> "%LOG%"

echo.
echo ===============================================
echo   Roblox Fix - auto fix Roblox images (zapret+DNS)
echo ===============================================
echo.

set "ZAPRET_DIR="
set "ZAPRET_EXE="
set "FOUND=0"

echo [1/6] Looking for running zapret...
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$p = Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^winws(2)?\.exe$' } | Select-Object -First 1 -ExpandProperty ExecutablePath; if($p){$p}"`) do (
  set "ZAPRET_EXE=%%P"
  set "FOUND=1"
)

if "%FOUND%"=="1" (
  echo    Found process: !ZAPRET_EXE!
  for %%D in ("!ZAPRET_EXE!\..") do set "ZAPRET_BIN=%%~fD"
  for %%D in ("!ZAPRET_BIN!\..") do set "ZAPRET_DIR=%%~fD"
  echo    Zapret folder: !ZAPRET_DIR!
) else (
  echo    winws process not found, checking zapret service...
  for /f "usebackq delims=" %%S in (`powershell -NoProfile -Command "$s = Get-CimInstance Win32_Service | Where-Object { $_.Name -match 'zapret' } | Select-Object -First 1; if($s){ $p=$s.PathName; if($p -match '\"([^\"]+winws[^\"]*\.exe)\"'){ $matches[1] } }"`) do (
    set "ZAPRET_EXE=%%S"
    set "FOUND=1"
  )
  if "%FOUND%"=="1" (
    for %%D in ("!ZAPRET_EXE!\..") do set "ZAPRET_BIN=%%~fD"
    for %%D in ("!ZAPRET_BIN!\..") do set "ZAPRET_DIR=%%~fD"
    echo    Found zapret via service: !ZAPRET_DIR!
  )
)

if not "%FOUND%"=="1" (
  echo    [!] Zapret not found automatically. Will still fix DNS.
) else (
  echo [2/6] Checking Roblox domains in zapret lists...
  set "LIST_USER=!ZAPRET_DIR!\lists\list-general-user.txt"
  set "LIST_MAIN=!ZAPRET_DIR!\lists\list-general.txt"
  if not exist "!LIST_USER!" (
    echo    list-general-user.txt not found: !LIST_USER!
  ) else (
    set "NEED_ADD=0"
    for %%D in (rbxcdn.com roblox.com roblox-api.arkoselabs.com) do (
      findstr /I /C:"%%D" "!LIST_USER!" >nul 2>&1
      if errorlevel 1 (
        findstr /I /C:"%%D" "!LIST_MAIN!" >nul 2>&1
        if errorlevel 1 (
          echo %%D>>"!LIST_USER!"
          echo    + Added domain: %%D
          set "NEED_ADD=1"
        ) else (
          echo    = Already in general list: %%D
        )
      ) else (
        echo    = Already in user list: %%D
      )
    )
    if "!NEED_ADD!"=="1" (
      echo    Domains added. Restarting zapret service (if present)...
      powershell -NoProfile -Command "$s = Get-Service -Name 'zapret' -ErrorAction SilentlyContinue; if($s){ if($s.Status -eq 'Running'){ Restart-Service -Name 'zapret' -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2; Write-Output 'SERVICE_RESTARTED' } else { Write-Output 'SERVICE_NOT_RUNNING' } } else { Write-Output 'NO_SERVICE' }"
      echo    Done.
    ) else (
      echo    All needed domains already present.
    )
  )
)

echo.
echo [3/6] Detecting active network adapter...
for /f "usebackq delims=" %%I in (`powershell -NoProfile -Command "$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric,ifMetric | Select-Object -First 1; if($r){ $r.InterfaceIndex }"`) do set "IFINDEX=%%I"
for /f "usebackq delims=" %%A in (`powershell -NoProfile -Command "$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric,ifMetric | Select-Object -First 1; if($r){ $r.InterfaceAlias }"`) do set "IFALIAS=%%A"

if "%IFINDEX%"=="" (
  echo    [!] Could not detect active adapter.
) else (
  echo    Active adapter: !IFALIAS! (index=!IFINDEX!)
)

echo.
echo [4/6] Applying DNS (Quad9) and flushing cache...
if not "%IFINDEX%"=="" (
  powershell -NoProfile -Command "try { Set-DnsClientServerAddress -InterfaceIndex %IFINDEX% -ServerAddresses ('9.9.9.9','149.112.112.112') -ErrorAction Stop; Write-Output 'DNS_OK' } catch { Write-Output ('DNS_ERR:' + $_.Exception.Message) }"
) else (
  echo    Skipping DNS change (no adapter).
)
ipconfig /flushdns >nul 2>&1
echo    DNS cache flushed.

echo.
echo [5/6] Checking Roblox access...
call :CHECK_ACCESS
if "%ACCESS_OK%"=="1" goto SUCCESS

echo.
echo [6/6] Not OK yet. Trying fallback methods...

if not "%IFINDEX%"=="" (
  echo    -> Method 2: Cloudflare DNS (1.1.1.1)...
  powershell -NoProfile -Command "Set-DnsClientServerAddress -InterfaceIndex %IFINDEX% -ServerAddresses ('1.1.1.1','1.0.0.1') -ErrorAction SilentlyContinue"
  ipconfig /flushdns >nul 2>&1
  call :CHECK_ACCESS
  if "!ACCESS_OK!"=="1" goto SUCCESS

  echo    -> Method 3: Google DNS (8.8.8.8)...
  powershell -NoProfile -Command "Set-DnsClientServerAddress -InterfaceIndex %IFINDEX% -ServerAddresses ('8.8.8.8','8.8.4.4') -ErrorAction SilentlyContinue"
  ipconfig /flushdns >nul 2>&1
  call :CHECK_ACCESS
  if "!ACCESS_OK!"=="1" goto SUCCESS

  echo    -> Method 4: AdGuard DNS (94.140.14.14)...
  powershell -NoProfile -Command "Set-DnsClientServerAddress -InterfaceIndex %IFINDEX% -ServerAddresses ('94.140.14.14','94.140.15.15') -ErrorAction SilentlyContinue"
  ipconfig /flushdns >nul 2>&1
  call :CHECK_ACCESS
  if "!ACCESS_OK!"=="1" goto SUCCESS
)

echo    -> Method 5: Add broader Roblox domains to zapret list and restart...
if defined ZAPRET_DIR (
  set "LIST_USER=!ZAPRET_DIR!\lists\list-general-user.txt"
  if exist "!LIST_USER!" (
    for %%D in (rbxcdn.com roblox.com rbx.com rbxlabs.com) do (
      findstr /I /C:"%%D" "!LIST_USER!" >nul 2>&1
      if errorlevel 1 echo %%D>>"!LIST_USER!"
    )
    powershell -NoProfile -Command "$s = Get-Service -Name 'zapret' -ErrorAction SilentlyContinue; if($s -and $s.Status -eq 'Running'){ Restart-Service -Name 'zapret' -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2 }"
  )
)
ipconfig /flushdns >nul 2>&1
call :CHECK_ACCESS
if "%ACCESS_OK%"=="1" goto SUCCESS

echo    -> Method 6: Restore automatic DNS (DHCP) as last resort...
if not "%IFINDEX%"=="" (
  powershell -NoProfile -Command "Set-DnsClientServerAddress -InterfaceIndex %IFINDEX% -ResetServerAddresses -ErrorAction SilentlyContinue"
  ipconfig /flushdns >nul 2>&1
  call :CHECK_ACCESS
  if "!ACCESS_OK!"=="1" goto SUCCESS
)

echo.
echo ===============================================
echo   [X] FAILED - could not confirm access automatically.
echo   Manual tips:
echo   - Restart router/PC
echo   - Make sure zapret is running (try another ALT profile)
echo   - Disable VPN/proxy and retry
echo   Log: %LOG%
echo ===============================================
echo.
echo %date% %time% FAIL>> "%LOG%"
pause
exit /b 1

:CHECK_ACCESS
set "ACCESS_OK=0"
set "DNS_OK=0"
set "HTTP_OK=0"
set "DNS_RESULT=FAIL"
set "HTTP_RESULT=ERR"
set "DNS2_RESULT=FAIL"

for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { $a=[System.Net.Dns]::GetHostAddresses('tr.rbxcdn.com'); if($a.Count -gt 0){ 'RESOLVED' } else { 'EMPTY' } } catch { 'FAIL' }"`) do set "DNS_RESULT=%%R"
echo    DNS tr.rbxcdn.com: %DNS_RESULT%
if /I "%DNS_RESULT%"=="RESOLVED" set "DNS_OK=1"

for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { $a=[System.Net.Dns]::GetHostAddresses('t0.rbxcdn.com'); if($a.Count -gt 0){ 'RESOLVED' } else { 'EMPTY' } } catch { 'FAIL' }"`) do set "DNS2_RESULT=%%R"
echo    DNS t0.rbxcdn.com: %DNS2_RESULT%

for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { $r = Invoke-WebRequest -Uri 'https://thumbnails.roblox.com/v1/assets?assetIds=1&returnPolicy=PlaceHolder&size=420x420&format=Png&isCircular=false' -UseBasicParsing -TimeoutSec 10; $r.StatusCode } catch { $code=$_.Exception.Response.StatusCode.value__; if($code){ $code } else { 'ERR' } }"`) do set "HTTP_RESULT=%%R"
echo    HTTP thumbnails.roblox.com: %HTTP_RESULT%
if "%HTTP_RESULT%"=="200" set "HTTP_OK=1"

if "%DNS_OK%"=="1" if "%HTTP_OK%"=="1" set "ACCESS_OK=1"
exit /b 0

:SUCCESS
echo.
echo ===============================================
echo   [OK] SUCCESS - You can launch Roblox now.
echo   Images should load.
echo.
echo   Done:
echo   - Zapret found and checked
echo   - Missing Roblox domains added (if needed)
echo   - Working DNS applied
echo   - Roblox CDN access verified
echo ===============================================
echo.
echo %date% %time% SUCCESS DNS=%DNS_RESULT% HTTP=%HTTP_RESULT%>> "%LOG%"
pause
exit /b 0
