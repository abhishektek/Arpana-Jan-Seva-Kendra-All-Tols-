@echo off
title Arpana Scanner Setup
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s = Get-Content -LiteralPath $env:SELF -Raw; $a = $s.LastIndexOf('#PS#') + 4; Invoke-Expression $s.Substring($a, $s.LastIndexOf('#HELPER#') - $a)"
pause
exit /b
#PS#
$ErrorActionPreference = 'Stop'
Write-Host ''
Write-Host '  Arpana Scanner Setup (one time only)'
Write-Host '  The helper will run hidden in the background and start with Windows.'
Write-Host ''
$null = Read-Host '  Press Enter to install, or close this window to cancel'
try {
    $folder = Join-Path $env:LOCALAPPDATA 'ArpanaScanner'
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $script = Join-Path $folder 'helper.ps1'
    $all = Get-Content -LiteralPath $env:SELF -Raw
    Set-Content -LiteralPath $script -Encoding ASCII -Value $all.Substring($all.LastIndexOf('#HELPER#') + 8)

    # stop an older copy of the helper, if one is running
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -like '*ArpanaScanner\helper.ps1*' -or $_.CommandLine -like '*Arpana-Scanner*' -or $_.CommandLine -like '*$env:SELF*') } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

    $link = Join-Path ([Environment]::GetFolderPath('Startup')) 'Arpana-Scanner.lnk'
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
    $shortcut.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $shortcut.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $script + '"'
    $shortcut.WindowStyle = 7
    $shortcut.Save()
    Invoke-Item $link

    Start-Sleep -Seconds 4
    $client = New-Object System.Net.Sockets.TcpClient
    $client.Connect('localhost', 8765)
    $client.Close()
    Write-Host ''
    Write-Host '  DONE. Close this window. Then click Scan on the website.'
    Write-Host ('  To remove it later, delete: ' + $link + '  and restart the computer.')
} catch {
    Write-Host ''
    Write-Host ('  Setup failed: ' + $_.Exception.Message)
    Write-Host '  Take a photo of this window.'
}
#HELPER#
$ErrorActionPreference = 'Stop'
$site = 'https://abhishektek.github.io'

function Set-Prop($item, $id, $value) {
    foreach ($p in $item.Properties) { if ($p.PropertyID -eq $id) { try { $p.Value = $value } catch {} } }
}
function Set-Max($item, $id) {
    foreach ($p in $item.Properties) { if ($p.PropertyID -eq $id) { try { $p.Value = $p.SubTypeMax } catch {} } }
}
function Get-Scanners {
    $manager = New-Object -ComObject WIA.DeviceManager
    foreach ($d in $manager.DeviceInfos) { if ($d.Type -eq 1) { $d } }
}
function Get-Scan($id) {
    $all = @(Get-Scanners)
    $info = $all | Where-Object { $_.DeviceID -eq $id } | Select-Object -First 1
    if (-not $info) { $info = $all | Select-Object -First 1 }
    if (-not $info) { throw 'No scanner found. Turn on the printer and check the USB cable.' }
    $item = $info.Connect().Items.Item(1)
    Set-Prop $item 6146 1      # rangeen
    Set-Prop $item 6147 300    # DPI chaudai
    Set-Prop $item 6148 300    # DPI lambai
    Set-Prop $item 6149 0
    Set-Prop $item 6150 0
    Set-Max $item 6151         # poori chaudai
    Set-Max $item 6152         # poori lambai
    $image = $item.Transfer('{B96B3CAE-0728-11D3-9D7B-0000F81EF32E}')
    return ,([byte[]]$image.FileData.BinaryData)
}
function Send-Reply($response, $code, $type, [byte[]]$bytes) {
    $response.StatusCode = $code
    $response.ContentType = $type
    $response.ContentLength64 = $bytes.Length
    $response.OutputStream.Write($bytes, 0, $bytes.Length)
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add('http://localhost:8765/')
try { $listener.Start() } catch { return }

while ($listener.IsListening) {
    $context = $listener.GetContext()
    $request = $context.Request
    $response = $context.Response
    try {
        if ($request.Headers['Origin'] -ne $site) { $response.StatusCode = 403; continue }
        $response.AddHeader('Access-Control-Allow-Origin', $site)
        $response.AddHeader('Access-Control-Allow-Methods', 'GET, OPTIONS')
        $response.AddHeader('Access-Control-Allow-Headers', 'X-Arpana')
        $response.AddHeader('Access-Control-Allow-Private-Network', 'true')
        $response.AddHeader('Cache-Control', 'no-store')
        if ($request.HttpMethod -eq 'OPTIONS') { $response.StatusCode = 204; continue }
        if ($request.Headers['X-Arpana'] -ne '1') { $response.StatusCode = 404; continue }
        if ($request.Url.AbsolutePath -eq '/list') {
            $list = @(Get-Scanners | ForEach-Object { @{ id = $_.DeviceID; name = [string]$_.Properties.Item('Name').Value } })
            $json = ConvertTo-Json -InputObject $list -Compress
            Send-Reply $response 200 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
            continue
        }
        if ($request.Url.AbsolutePath -ne '/scan') { $response.StatusCode = 404; continue }
        try {
            $bytes = Get-Scan $request.QueryString['id']
            $type = 'image/jpeg'
            if ($bytes[0] -eq 66 -and $bytes[1] -eq 77) { $type = 'image/bmp' }
            Send-Reply $response 200 $type $bytes
        } catch {
            $why = 'Scan failed: ' + $_.Exception.Message
            Send-Reply $response 500 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($why))
        }
    } catch {
    } finally {
        try { $response.Close() } catch {}
    }
}
