@echo off
title Arpana Scanner Helper - is window ko band na karein
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s = Get-Content -LiteralPath $env:SELF -Raw; Invoke-Expression $s.Substring($s.LastIndexOf('#PS#') + 4)"
pause
exit /b
#PS#
# Arpana Print Studio ke "Scan karein" button ko is computer ke scanner se jodta hai.
# Sirf isi computer par chalta hai (localhost) aur sirf aapki website ki request maanta hai.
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
    if (-not $info) { throw 'Scanner nahi mila. Printer on karein aur USB cable check karein.' }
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

# Pehli baar poochhta hai ki Windows ke saath apne aap chale ya nahi
$link = Join-Path ([Environment]::GetFolderPath('Startup')) 'Arpana-Scanner.lnk'
if (-not (Test-Path $link)) {
    $answer = Read-Host '  Computer chalu hote hi ye apne aap chale? (haan ke liye Y likhkar Enter, nahi to sirf Enter)'
    if ($answer -eq 'y') {
        try {
            $folder = Join-Path $env:LOCALAPPDATA 'ArpanaScanner'
            New-Item -ItemType Directory -Force -Path $folder | Out-Null
            $copy = Join-Path $folder 'Arpana-Scanner.bat'
            if ($env:SELF -ne $copy) { Copy-Item -LiteralPath $env:SELF -Destination $copy -Force }
            $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
            $shortcut.TargetPath = $copy
            $shortcut.WindowStyle = 7
            $shortcut.Save()
            Write-Host '  Ho gaya. Ab har baar apne aap chalu hoga (taskbar me chhota).'
            Write-Host ('  Band karne ke liye ye file delete karein: ' + $link)
        } catch { Write-Host ('  Apne aap chalu karna set nahi hua: ' + $_.Exception.Message) }
    }
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add('http://localhost:8765/')
try { $listener.Start() } catch { Write-Host 'Helper pehle se chal raha hai. Ye window band kar dein.'; return }
Write-Host ''
Write-Host '  Arpana Scanner Helper chalu hai.'
Write-Host '  Ab website par "Scan karein" dabayein. Is window ko band na karein.'
Write-Host ''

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
        Write-Host ('  ' + (Get-Date -Format 'HH:mm:ss') + '  Scan ho raha hai...')
        try {
            $bytes = Get-Scan $request.QueryString['id']
            $type = 'image/jpeg'
            if ($bytes[0] -eq 66 -and $bytes[1] -eq 77) { $type = 'image/bmp' }
            Send-Reply $response 200 $type $bytes
            Write-Host '            Ho gaya.'
        } catch {
            $why = 'Scan nahi hua: ' + $_.Exception.Message
            Write-Host ('            ' + $why)
            Send-Reply $response 500 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($why))
        }
    } catch {
        Write-Host ('  Gadbad: ' + $_.Exception.Message)
    } finally {
        try { $response.Close() } catch {}
    }
}
