# «Enviar a → Teléfono» en el clic derecho de Windows: copia los archivos o carpetas
# elegidos a Descargas del teléfono.
. "$PSScriptRoot\comun.ps1"
if ($args.Count -eq 0) { Avisar "Elige uno o más archivos, clic derecho → Enviar a → Teléfono."; exit 1 }
$s = Telefono-O-Salir

$ok = 0; $mal = @()
foreach ($a in $args) {
    & $adb -s $s push $a "/sdcard/Download/" 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $ok++ } else { $mal += (Split-Path $a -Leaf) }
    # Que aparezca enseguida en la galería y en Archivos.
    & $adb -s $s shell "am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d 'file:///sdcard/Download/$(Split-Path $a -Leaf)'" 2>&1 | Out-Null
}
if ($mal.Count) { Avisar ("Enviados: $ok. No se pudieron enviar: " + ($mal -join ', ')) }
else { Aviso-Rapido "Enviado al teléfono" "$ok archivo(s) en Descargas del teléfono." }
