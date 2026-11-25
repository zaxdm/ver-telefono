# Parte común de las herramientas del teléfono: encuentra el teléfono por cable o por Wi-Fi
# y devuelve su número de serie para adb. Se carga con:  . "$PSScriptRoot\comun.ps1"

$adb    = Join-Path $PSScriptRoot "scrcpy\adb.exe"
$scrcpy = Join-Path $PSScriptRoot "scrcpy\scrcpy.exe"
$env:ADB = $adb
[Console]::OutputEncoding = [Text.Encoding]::UTF8   # nombres con tildes desde el teléfono
$OutputEncoding = [Text.Encoding]::UTF8
$archivoIp = Join-Path $PSScriptRoot "ip-telefono.txt"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Avisar([string]$texto) {
    [System.Windows.Forms.MessageBox]::Show($texto, "Teléfono") | Out-Null
}

function Aviso-Rapido([string]$titulo, [string]$texto) {
    # Globo de notificación de Windows que se cierra solo.
    $n = New-Object System.Windows.Forms.NotifyIcon
    $n.Icon = [System.Drawing.SystemIcons]::Information
    $n.Visible = $true
    $n.ShowBalloonTip(4000, $titulo, $texto, 'Info')
    Start-Sleep -Seconds 4
    $n.Dispose()
}

function Puerto-Abierto([string]$ip) {
    $c = New-Object Net.Sockets.TcpClient
    try { return ($c.ConnectAsync($ip, 5555).Wait(1000) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}

function Buscar-Telefono {
    & $adb start-server | Out-Null
    # 1. Por cable (y de paso deja lista la conexión por Wi-Fi y anota la IP).
    $usb = (& $adb devices) | Where-Object { $_ -match '^(\S+)\s+device$' -and $_ -notmatch ':' } |
           ForEach-Object { ($_ -split '\s+')[0] } | Select-Object -First 1
    if ($usb) {
        $abierto = ((& $adb -s $usb shell "ss -tln 2>/dev/null | grep -c ':5555 '") -join '').Trim()
        if ($abierto -eq '0') { & $adb -s $usb tcpip 5555 | Out-Null; Start-Sleep 3; & $adb -s $usb wait-for-device }
        # IP del Wi-Fi (wlan0), del punto de acceso (softap0/ap0/swlan0) o del anclaje USB (rndis0/usb0);
        # no las de datos móviles (ccmni/rmnet), que no se alcanzan desde la PC.
        $ips = (& $adb -s $usb shell "ip -4 -o addr 2>/dev/null") | ForEach-Object {
            $m = [regex]::Match($_, '^\d+:\s+(\S+)\s+inet (\d+\.\d+\.\d+\.\d+)')
            if ($m.Success -and $m.Groups[1].Value -notmatch '^(lo|ccmni|rmnet|dummy|p2p)') { $m.Groups[2].Value }
        }
        if ($ips) { $ips | Out-File $archivoIp -Encoding ascii }
        return $usb
    }
    # 2. Por Wi-Fi: IP guardada, puerta de enlace (punto de acceso del teléfono) o barrido de la red.
    $cand = @()
    # Primero la puerta de enlace: cuando la PC está en el punto de acceso (o anclaje USB) del teléfono, es el teléfono.
    $cand += Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
             ForEach-Object { $_.IPv4DefaultGateway.NextHop }
    if (Test-Path $archivoIp) { $cand += Get-Content $archivoIp | ForEach-Object { $_.Trim() } }
    $ip = $cand | Where-Object { $_ } | Select-Object -Unique | Where-Object { Puerto-Abierto $_ } | Select-Object -First 1
    if (-not $ip) {
        $redes = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -in 'Dhcp','Manual' -and $_.IPAddress -notlike '169.*' }
        foreach ($r in $redes) {
            $base = ($r.IPAddress -split '\.')[0..2] -join '.'
            $p = 1..254 | ForEach-Object { $c = New-Object Net.Sockets.TcpClient; [pscustomobject]@{ ip = "$base.$_"; c = $c; t = $c.ConnectAsync("$base.$_", 5555) } }
            Start-Sleep -Milliseconds 1500
            $h = $p | Where-Object { $_.t.Status -eq 'RanToCompletion' -and $_.c.Connected } | Select-Object -First 1
            $p | ForEach-Object { $_.c.Close() }
            if ($h) { $ip = $h.ip; break }
        }
    }
    if (-not $ip) { return $null }
    if (-not (Test-Path $archivoIp) -or (Get-Content $archivoIp) -notcontains $ip) { $ip | Out-File $archivoIp -Encoding ascii -Append }
    & $adb disconnect "${ip}:5555" 2>&1 | Out-Null   # quita una conexión vieja que quedó colgada
    & $adb connect "${ip}:5555" | Out-Null
    Start-Sleep 1
    if (((& $adb -s "${ip}:5555" get-state 2>&1) -join '') -match 'device') { return "${ip}:5555" }
    return $null
}

function Telefono-O-Salir {
    $s = Buscar-Telefono
    if (-not $s) {
        Avisar ("No encontré el teléfono.`n`n• Conéctalo por cable, o`n• enciende su Wi-Fi en la misma red que la PC, o conecta la PC a su punto de acceso.`n`n" +
                "Si lo reiniciaste, conéctalo una vez por cable.")
        exit 1
    }
    return $s
}
