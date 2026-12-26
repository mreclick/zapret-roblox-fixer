@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion
title Roblox Image Fix (zapret + DNS)

rem ============================================================
rem  Roblox Image Fix
rem  - Finds running zapret (winws/winws2) or zapret service
rem  - Adds missing Roblox domains to zapret user list
rem  - Restarts zapret service if domains were added
rem  - Sets working DNS on active adapter
rem  - Checks access to Roblox CDN / thumbnails API
rem  - Tries fallback DNS methods if needed
rem
rem  Run as Administrator.
rem ============================================================

set "DIR=%~dp0"
set "LOG=%DIR%roblox-fix.log"
set "WORK=%TEMP%\roblox_fix"
set "ZAPRET_EXE="
set "ZAPRET_DIR="
set "FOUND_ZAPRET=0"
set "DOMAINS_ADDED=0"
set "IF_INDEX="
set "IF_ALIAS="

where curl.exe >nul 2>&1 || (
    echo [X] curl.exe not found. Windows 10/11 required.
    echo.
    pause
    exit /b 1
)

net session >nul 2>&1
if errorlevel 1 (
    echo [*] Requesting Administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
    exit /b
)

if exist "%WORK%" rd /s /q "%WORK%" >nul 2>&1
mkdir "%WORK%" >nul 2>&1

> "%LOG%" echo ===============================================
>>"%LOG%" echo   Roblox Fix (zapret + DNS)  %DATE% %TIME%
>>"%LOG%" echo ===============================================

echo.
echo ===============================================
echo   Roblox Image Fix - zapret + DNS
echo ===============================================
echo.

rem ---------- [1/6] Find zapret ----------
echo [1/6] Looking for running zapret...

for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$p=Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^winws(2)?\.exe$' } | Select-Object -First 1 -ExpandProperty ExecutablePath; if($p){$p}" 2^>nul`) do (
    set "ZAPRET_EXE=%%P"
)

if not defined ZAPRET_EXE (
    for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$s=Get-CimInstance Win32_Service | Where-Object { $_.Name -match 'zapret' } | Select-Object -First 1; if($s -and $s.PathName){ $pn=$s.PathName; if($pn -match '\"([^\"]+winws[^\"]*\.exe)\"'){ $matches[1] } elseif($pn -match '(\S+winws\S*\.exe)'){ $matches[1] } }" 2^>nul`) do (
        set "ZAPRET_EXE=%%P"
    )
)

if defined ZAPRET_EXE (
    set "FOUND_ZAPRET=1"
    echo    Found: !ZAPRET_EXE!
    >>"%LOG%" echo zapret_exe=!ZAPRET_EXE!
    for %%D in ("!ZAPRET_EXE!\..") do set "ZAPRET_BIN=%%~fD"
    for %%D in ("!ZAPRET_BIN!\..") do set "ZAPRET_DIR=%%~fD"
    echo    Zapret folder: !ZAPRET_DIR!
    >>"%LOG%" echo zapret_dir=!ZAPRET_DIR!
) else (
    echo    [!] Zapret not found automatically. Will still fix DNS.
    >>"%LOG%" echo zapret_not_found=1
)

rem ---------- [2/6] Add domains ----------
echo.
if "%FOUND_ZAPRET%"=="1" (
    echo [2/6] Checking Roblox domains in zapret lists...
    set "LIST_USER=!ZAPRET_DIR!\lists\list-general-user.txt"
    set "LIST_MAIN=!ZAPRET_DIR!\lists\list-general.txt"
    if exist "!LIST_USER!" (
        for %%D in (rbxcdn.com roblox.com roblox-api.arkoselabs.com) do (
            set "FOUND_IN_USER=0"
            set "FOUND_IN_MAIN=0"
            findstr /I /C:"%%D" "!LIST_USER!" >nul 2>&1 && set "FOUND_IN_USER=1"
            if exist "!LIST_MAIN!" findstr /I /C:"%%D" "!LIST_MAIN!" >nul 2>&1 && set "FOUND_IN_MAIN=1"
            if "!FOUND_IN_USER!"=="0" if "!FOUND_IN_MAIN!"=="0" (
                >>"!LIST_USER!" echo %%D
                echo    + Added domain: %%D
                >>"%LOG%" echo added_domain=%%D
                set "DOMAINS_ADDED=1"
            ) else (
                if "!FOUND_IN_USER!"=="1" (
                    echo    = Already in user list: %%D
                ) else (
                    echo    = Already in general list: %%D
                )
            )
        )
        if "!DOMAINS_ADDED!"=="1" (
            echo    Domains added. Restarting zapret service if present...
            sc query zapret >nul 2>&1
            if not errorlevel 1 (
                net stop zapret >nul 2>&1
                timeout /t 2 /nobreak >nul
                net start zapret >nul 2>&1
                timeout /t 2 /nobreak >nul
                echo    Zapret service restart attempted.
                >>"%LOG%" echo zapret_service_restarted=1
            ) else (
                echo    No zapret service found. If zapret runs from .bat, restart it manually.
                >>"%LOG%" echo zapret_service_not_found=1
            )
        ) else (
            echo    All needed domains already present.
        )
    ) else (
        echo    [!] list-general-user.txt not found: !LIST_USER!
        >>"%LOG%" echo list_user_not_found=1
    )
) else (
    echo [2/6] Skipping domain check (zapret not found).
)

rem ---------- [3/6] Detect active adapter ----------
echo.
echo [3/6] Detecting active network adapter...
for /f "usebackq delims=" %%I in (`powershell -NoProfile -Command "$r=Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric,ifMetric | Select-Object -First 1; if($r){$r.InterfaceIndex}" 2^>nul`) do set "IF_INDEX=%%I"
for /f "usebackq delims=" %%A in (`powershell -NoProfile -Command "$r=Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric,ifMetric | Select-Object -First 1; if($r){$r.InterfaceAlias}" 2^>nul`) do set "IF_ALIAS=%%A"

if defined IF_INDEX (
    echo    Active adapter: !IF_ALIAS! (index=!IF_INDEX!)
    >>"%LOG%" echo adapter=!IF_ALIAS! index=!IF_INDEX!
) else (
    echo    [!] Could not detect active adapter automatically.
    >>"%LOG%" echo adapter_not_found=1
)

rem ---------- [4/6] Apply DNS ----------
echo.
echo [4/6] Applying DNS (Quad9) and flushing cache...
if defined IF_INDEX (
    call :set_dns "!IF_INDEX!" "9.9.9.9" "149.112.112.112"
    if "!DNS_SET_OK!"=="1" (
        echo    DNS set to Quad9: 9.9.9.9 / 149.112.112.112
    ) else (
        echo    [!] Failed to set DNS via PowerShell.
    )
) else (
    echo    Skipping DNS change (adapter not detected).
)
ipconfig /flushdns >nul 2>&1
echo    DNS cache flushed.
>>"%LOG%" echo dns_applied=quad9

rem ---------- [5/6] Check ----------
echo.
echo [5/6] Checking Roblox access...
call :check_access
if "!ACCESS_OK!"=="1" goto :success

rem ---------- [6/6] Fallbacks ----------
echo.
echo [6/6] Not OK yet. Trying fallback methods...

if defined IF_INDEX (
    echo    -^> Method 2: Cloudflare DNS (1.1.1.1 / 1.0.0.1)
    call :set_dns "!IF_INDEX!" "1.1.1.1" "1.0.0.1"
    ipconfig /flushdns >nul 2>&1
    call :check_access
    if "!ACCESS_OK!"=="1" goto :success

    echo    -^> Method 3: Google DNS (8.8.8.8 / 8.8.4.4)
    call :set_dns "!IF_INDEX!" "8.8.8.8" "8.8.4.4"
    ipconfig /flushdns >nul 2>&1
    call :check_access
    if "!ACCESS_OK!"=="1" goto :success

    echo    -^> Method 4: AdGuard DNS (94.140.14.14 / 94.140.15.15)
    call :set_dns "!IF_INDEX!" "94.140.14.14" "94.140.15.15"
    ipconfig /flushdns >nul 2>&1
    call :check_access
    if "!ACCESS_OK!"=="1" goto :success
)

echo    -^> Method 5: Add broader Roblox domains and restart zapret...
if defined ZAPRET_DIR (
    set "LIST_USER=!ZAPRET_DIR!\lists\list-general-user.txt"
    if exist "!LIST_USER!" (
        for %%D in (rbxcdn.com roblox.com rbx.com rbxlabs.com) do (
            findstr /I /C:"%%D" "!LIST_USER!" >nul 2>&1 || >>"!LIST_USER!" echo %%D
        )
    )
    sc query zapret >nul 2>&1
    if not errorlevel 1 (
        net stop zapret >nul 2>&1
        timeout /t 2 /nobreak >nul
        net start zapret >nul 2>&1
        timeout /t 2 /nobreak >nul
    )
)
ipconfig /flushdns >nul 2>&1
call :check_access
if "!ACCESS_OK!"=="1" goto :success

echo    -^> Method 6: Restore automatic DNS (DHCP)...
if defined IF_INDEX (
    powershell -NoProfile -Command "try { Set-DnsClientServerAddress -InterfaceIndex %IF_INDEX% -ResetServerAddresses -ErrorAction Stop; 'OK' } catch { 'ERR' }" >nul 2>&1
    ipconfig /flushdns >nul 2>&1
    call :check_access
    if "!ACCESS_OK!"=="1" goto :success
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
>>"%LOG%" echo result=FAIL
echo.
pause
goto :cleanup

:success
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
>>"%LOG%" echo result=SUCCESS
echo.
pause
goto :cleanup

rem ============================================================
rem  Set DNS on adapter index
rem ============================================================
:set_dns
set "DNS_SET_OK=0"
set "DNS_IDX=%~1"
set "DNS1=%~2"
set "DNS2=%~3"
for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { Set-DnsClientServerAddress -InterfaceIndex %DNS_IDX% -ServerAddresses ('%DNS1%','%DNS2%') -ErrorAction Stop; 'OK' } catch { 'ERR:' + $_.Exception.Message }" 2^>nul`) do set "DNS_RESULT=%%R"
echo !DNS_RESULT! | findstr /B /C:"OK" >nul 2>&1 && set "DNS_SET_OK=1"
if not "!DNS_SET_OK!"=="1" (
    >>"%LOG%" echo dns_set_error=!DNS_RESULT!
)
exit /b

rem ============================================================
rem  Check access
rem ============================================================
:check_access
set "ACCESS_OK=0"
set "DNS_TR_OK=0"
set "DNS_T0_OK=0"
set "HTTP_OK=0"
set "DNS_TR=FAIL"
set "DNS_T0=FAIL"
set "HTTP_CODE=ERR"

for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { $a=[System.Net.Dns]::GetHostAddresses('tr.rbxcdn.com'); if($a.Count -gt 0){ 'RESOLVED' } else { 'EMPTY' } } catch { 'FAIL' }" 2^>nul`) do set "DNS_TR=%%R"
for /f "usebackq delims=" %%R in (`powershell -NoProfile -Command "try { $a=[System.Net.Dns]::GetHostAddresses('t0.rbxcdn.com'); if($a.Count -gt 0){ 'RESOLVED' } else { 'EMPTY' } } catch { 'FAIL' }" 2^>nul`) do set "DNS_T0=%%R"
for /f "usebackq delims=" %%R in (`curl.exe -sS -o NUL --connect-timeout 6 --max-time 10 -w "%%{http_code}" "https://thumbnails.roblox.com/v1/assets?assetIds=1^&returnPolicy=PlaceHolder^&size=420x420^&format=Png^&isCircular=false" 2^>nul`) do set "HTTP_CODE=%%R"

echo    DNS tr.rbxcdn.com: !DNS_TR!
echo    DNS t0.rbxcdn.com: !DNS_T0!
echo    HTTP thumbnails.roblox.com: !HTTP_CODE!

>>"%LOG%" echo check dns_tr=!DNS_TR! dns_t0=!DNS_T0! http=!HTTP_CODE!

if /I "!DNS_TR!"=="RESOLVED" set "DNS_TR_OK=1"
if /I "!DNS_T0!"=="RESOLVED" set "DNS_T0_OK=1"
if "!HTTP_CODE!"=="200" set "HTTP_OK=1"

if "!DNS_TR_OK!"=="1" if "!HTTP_OK!"=="1" set "ACCESS_OK=1"
exit /b

:cleanup
if exist "%WORK%" rd /s /q "%WORK%" >nul 2>&1
exit /b