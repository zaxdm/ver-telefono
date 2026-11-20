# Graba la pantalla del teléfono en video (con el sonido del teléfono) desde la PC.
# Se abre la ventana del teléfono; para terminar la grabación, cierra esa ventana.
# El video queda en Videos\Grabaciones del teléfono.
. "$PSScriptRoot\comun.ps1"
$s = Telefono-O-Salir

$carpeta = Join-Path ([Environment]::GetFolderPath('MyVideos')) "Grabaciones del teléfono"
New-Item -ItemType Directory -Force $carpeta | Out-Null
$video = Join-Path $carpeta ("grabacion-" + (Get-Date -Format "yyyy-MM-dd_HH-mm-ss") + ".mp4")

$calidad = if ($s -match ':') { '--video-bit-rate 8M' } else { '--video-bit-rate 16M' }   # por Wi-Fi, algo menos
$opciones = "-s $s --window-title `"GRABANDO - cierra esta ventana para terminar`" --stay-awake --record `"$video`" $calidad --max-fps 60 --keyboard=uhid"
$p = Start-Process $scrcpy -ArgumentList $opciones -PassThru -WindowStyle Hidden
$p.WaitForExit()
Start-Sleep 1
if (Test-Path $video) {
    Start-Process explorer.exe "/select,`"$video`""
    Aviso-Rapido "Grabación guardada" (Split-Path $video -Leaf)
} else {
    Avisar "No se guardó la grabación."
}
