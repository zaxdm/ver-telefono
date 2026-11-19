# Instala «Ver teléfono» en esta computadora: copia la carpeta, crea los accesos
# (escritorio y menú Inicio) y marca el punto de acceso del teléfono como conexión medida.
$origen  = Split-Path -Parent $MyInvocation.MyCommand.Path
$destino = Join-Path $env:LOCALAPPDATA "VerTelefono"
Add-Type -AssemblyName System.Windows.Forms

New-Item -ItemType Directory -Force $destino | Out-Null
Copy-Item (Join-Path $origen "*") $destino -Recurse -Force

$w = New-Object -ComObject WScript.Shell
$escritorio = [Environment]::GetFolderPath('Desktop')
$inicio = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
foreach ($dir in @($escritorio, $inicio)) {
    $l = $w.CreateShortcut((Join-Path $dir "Ver teléfono.lnk"))
    $l.TargetPath = "powershell.exe"
    $l.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$destino\ver-telefono.ps1`""
    $l.WorkingDirectory = $destino
    $l.IconLocation = "$destino\scrcpy\scrcpy.exe,0"
    $l.Save()
}

# Punto de acceso del teléfono como conexión medida (si esta computadora lo tiene guardado).
$medida = "no estaba guardado en esta computadora"
if ((netsh wlan show profiles) -match 'HONOR X5c Plus') {
    netsh wlan set profileparameter name="HONOR X5c Plus" cost=Fixed | Out-Null
    $medida = "marcado como conexión medida"
}

[System.Windows.Forms.MessageBox]::Show(
    "Listo. Ya tienes «Ver teléfono» en el escritorio y en el menú Inicio.`n`n" +
    "Punto de acceso HONOR X5c Plus: $medida.`n`n" +
    "La primera vez, mira el teléfono: saldrá «¿Permitir depuración?». Marca «Permitir siempre» y acepta.",
    "Ver teléfono") | Out-Null
