# Toma una captura de la pantalla del teléfono, la deja en el portapapeles (pegar con Ctrl+V)
# y guarda una copia en Imágenes\Capturas del teléfono.
. "$PSScriptRoot\comun.ps1"
$s = Telefono-O-Salir

$carpeta = Join-Path ([Environment]::GetFolderPath('MyPictures')) "Capturas del teléfono"
New-Item -ItemType Directory -Force $carpeta | Out-Null
$archivo = Join-Path $carpeta ("captura-" + (Get-Date -Format "yyyy-MM-dd_HH-mm-ss") + ".png")

& $adb -s $s shell "screencap -p /data/local/tmp/captura.png"
& $adb -s $s pull /data/local/tmp/captura.png $archivo | Out-Null
& $adb -s $s shell "rm /data/local/tmp/captura.png"
if (-not (Test-Path $archivo)) { Avisar "No pude tomar la captura."; exit 1 }

$bytes = [IO.File]::ReadAllBytes($archivo)
$ms = New-Object IO.MemoryStream(,$bytes)
$img = [System.Drawing.Image]::FromStream($ms)
[System.Windows.Forms.Clipboard]::SetImage($img)
$img.Dispose(); $ms.Dispose()
[System.Media.SystemSounds]::Asterisk.Play()
Aviso-Rapido "Captura copiada" "Pégala con Ctrl+V. Copia en Imágenes\Capturas del teléfono."
