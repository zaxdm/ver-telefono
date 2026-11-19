# Abre la pantalla del teléfono en la PC SIN CABLE (scrcpy por Wi-Fi).
# Requisitos: el teléfono con el Wi-Fi encendido y en la misma red que la PC (ACOSTA_5G),
# o la PC conectada al punto de acceso del teléfono.
# Si reiniciaste el teléfono, conéctalo una vez por cable y abre este mismo acceso:
# deja lista la conexión por red y desde ahí ya funciona sin cable.

$carpetaApp = Split-Path -Parent $MyInvocation.MyCommand.Path
$adb    = Join-Path $carpetaApp "scrcpy\adb.exe"
$scrcpy = Join-Path $carpetaApp "scrcpy\scrcpy.exe"
$carpeta = Split-Path -Parent $MyInvocation.MyCommand.Path
$archivoIp = Join-Path $carpeta "ip-telefono.txt"
$env:ADB = $adb
Add-Type -AssemblyName System.Windows.Forms

function Avisar($texto) { [System.Windows.Forms.MessageBox]::Show($texto, "Ver teléfono") | Out-Null }

function Puerto-Abierto($ip) {
    $c = New-Object Net.Sockets.TcpClient
    try { $ok = $c.ConnectAsync($ip, 5555).Wait(400); return ($ok -and $c.Connected) } catch { return $false } finally { $c.Close() }
}

# 1. Si el cable está puesto: abrir la puerta por red y anotar la IP del teléfono.
& $adb start-server | Out-Null
$usb = (& $adb devices) | Where-Object { $_ -match '^\w+\s+device$' -and $_ -notmatch ':' } | Select-Object -First 1
if ($usb) {
    $abierto = (& $adb -d shell "ss -tln 2>/dev/null | grep -c ':5555 '") -join ''
    if ($abierto.Trim() -eq '0') { & $adb -d tcpip 5555 | Out-Null; Start-Sleep 3; & $adb wait-for-usb-device }
    $ipTel = ((& $adb -d shell "ip -4 addr show wlan0 2>/dev/null; ip -4 addr show ap0 2>/dev/null") -join "`n" |
              Select-String -Pattern 'inet (\d+\.\d+\.\d+\.\d+)').Matches | Select-Object -First 1
    if ($ipTel) { $ipTel.Groups[1].Value | Out-File $archivoIp -Encoding ascii }
}

# 2. Candidatos: la IP guardada, la puerta de enlace del Wi-Fi (si la PC usa el punto de acceso del teléfono)
#    y, si nada responde, un barrido rápido de la red local.
$candidatos = @()
if (Test-Path $archivoIp) { $candidatos += (Get-Content $archivoIp -Raw).Trim() }
$candidatos += Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | ForEach-Object { $_.IPv4DefaultGateway.NextHop }
$ip = $candidatos | Where-Object { $_ } | Select-Object -Unique | Where-Object { Puerto-Abierto $_ } | Select-Object -First 1

if (-not $ip) {
    $redes = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -in 'Dhcp','Manual' -and $_.IPAddress -notlike '169.*' -and $_.IPAddress -ne '127.0.0.1' }
    foreach ($r in $redes) {
        $base = ($r.IPAddress -split '\.')[0..2] -join '.'
        $pruebas = 1..254 | ForEach-Object {
            $c = New-Object Net.Sockets.TcpClient
            [pscustomobject]@{ ip = "$base.$_"; c = $c; t = $c.ConnectAsync("$base.$_", 5555) }
        }
        Start-Sleep -Milliseconds 1500
        $hallado = $pruebas | Where-Object { $_.t.Status -eq 'RanToCompletion' -and $_.c.Connected } | Select-Object -First 1
        $pruebas | ForEach-Object { $_.c.Close() }
        if ($hallado) { $ip = $hallado.ip; break }
    }
}

if (-not $ip -and $usb) {
    # Sin Wi-Fi pero con cable: abrir por cable.
    Start-Process $scrcpy -ArgumentList "-d --window-title `"Mi telefono (cable)`" --stay-awake --push-target=/sdcard/Download/ --keyboard=uhid" -WindowStyle Hidden
    exit 0
}
if (-not $ip) {
    Avisar ("No encontré el teléfono en la red.`n`n" +
            "• Enciende el Wi-Fi del teléfono y conéctalo a ACOSTA_5G (la misma red de la PC).`n" +
            "• Si reiniciaste el teléfono, conéctalo una vez por cable y vuelve a abrir este acceso.")
    exit 1
}
$ip | Out-File $archivoIp -Encoding ascii

# 3. Conectar y abrir la pantalla (calidad ajustada para Wi-Fi).
& $adb connect "${ip}:5555" | Out-Null
Start-Sleep 1
$estado = (& $adb -s "${ip}:5555" get-state 2>&1) -join ''
if ($estado -notmatch 'device') {
    Avisar "El teléfono respondió pero no dio permiso. Mira su pantalla: si sale «¿Permitir depuración?», marca «Permitir siempre» y acepta. Luego vuelve a abrir este acceso."
    exit 1
}
Start-Process $scrcpy -ArgumentList "-s ${ip}:5555 --window-title `"Mi telefono (Wi-Fi)`" --stay-awake --video-bit-rate 6M --max-size 1600 --push-target=/sdcard/Download/ --keyboard=uhid" -WindowStyle Hidden
