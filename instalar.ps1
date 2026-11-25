# Instala «Ver teléfono» en esta computadora: copia la carpeta, crea los accesos
# (escritorio, menú Inicio y «Enviar a → Teléfono») y marca el punto de acceso del teléfono como conexión medida.
$origen  = Split-Path -Parent $MyInvocation.MyCommand.Path
$destino = Join-Path $env:LOCALAPPDATA "VerTelefono"
Add-Type -AssemblyName System.Windows.Forms

# Si la ventana del teléfono está abierta, cerrarla para poder reemplazar los archivos.
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*$destino*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$destino*" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

New-Item -ItemType Directory -Force $destino | Out-Null
Copy-Item (Join-Path $origen "*") $destino -Recurse -Force
Remove-Item (Join-Path $destino "ver-telefono.ps1") -ErrorAction SilentlyContinue   # versión anterior, sin barra

$w = New-Object -ComObject WScript.Shell
$icono = "$destino\scrcpy\scrcpy.exe,0"
function Nuevo-Acceso([string]$lnk, [string]$script, [string]$ico) {
    $l = $w.CreateShortcut($lnk)
    $l.TargetPath = "powershell.exe"
    $l.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$destino\$script`""
    $l.WorkingDirectory = $destino
    $l.IconLocation = $ico
    $l.Save()
}
$escritorio = [Environment]::GetFolderPath('Desktop')
$inicio = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
foreach ($dir in @($escritorio, $inicio)) {
    Nuevo-Acceso (Join-Path $dir "Ver teléfono.lnk") "abrir-telefono.ps1" $icono
    Remove-Item (Join-Path $dir "Ver teléfono (Wi-Fi).lnk") -ErrorAction SilentlyContinue
}
Nuevo-Acceso (Join-Path ([Environment]::GetFolderPath('SendTo')) "Teléfono.lnk") "enviar-al-telefono.ps1" $icono

# Puntos de acceso de teléfonos HONOR como conexión medida (los que esta computadora tenga guardados).
$honor = (netsh wlan show profiles) | ForEach-Object { if ($_ -match ':\s*(HONOR.*?)\s*$') { $Matches[1] } }
foreach ($red in $honor) { netsh wlan set profileparameter name="$red" cost=Fixed | Out-Null }
$medida = if ($honor) { ($honor -join ", ") + ": marcado como conexión medida" } else { "ninguno guardado en esta computadora" }

[System.Windows.Forms.MessageBox]::Show(
    "Listo. Ya tienes «Ver teléfono» en el escritorio y en el menú Inicio, y «Enviar a → Teléfono» en el clic derecho.`n`n" +
    "Punto de acceso del teléfono: $medida.`n`n" +
    "La primera vez, mira el teléfono: saldrá «¿Permitir depuración?». Marca «Permitir siempre» y acepta.",
    "Ver teléfono") | Out-Null
