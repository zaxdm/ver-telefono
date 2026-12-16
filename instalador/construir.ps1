# Arma instalador\salida\VerTelefono-Instalador.exe desde cero.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File instalador\construir.ps1
$ErrorActionPreference = 'Stop'
$aqui  = Split-Path -Parent $MyInvocation.MyCommand.Path
$raiz  = Split-Path -Parent $aqui
$obra  = Join-Path $aqui 'obra'
$salida = Join-Path $aqui 'salida'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }

Remove-Item $obra, $salida -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $obra, $salida | Out-Null

# 1. Lo que va dentro: lo mismo que el .zip de siempre, sin INSTALAR.bat ni lo de construir.
$paquete = Join-Path $obra 'paquete'
New-Item -ItemType Directory -Force $paquete | Out-Null
Get-ChildItem $raiz -File | Where-Object { $_.Extension -in '.ps1', '.txt' -and $_.Name -ne 'ip-telefono.txt' } |
    Copy-Item -Destination $paquete
Copy-Item (Join-Path $raiz 'scrcpy') $paquete -Recurse
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $obra 'paquete.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($paquete, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)

# 2. Ícono desde scrcpy.png (PNG dentro del .ico, válido desde Windows Vista).
Add-Type -AssemblyName System.Drawing
$png = [Drawing.Image]::FromFile((Join-Path $raiz 'scrcpy\scrcpy.png'))
$bmp = New-Object Drawing.Bitmap 256, 256
$g = [Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'
$g.DrawImage($png, 0, 0, 256, 256)
$g.Dispose(); $png.Dispose()
$ms = New-Object IO.MemoryStream
$bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
$datos = $ms.ToArray()
$ico = Join-Path $obra 'icono.ico'
$w = New-Object IO.BinaryWriter([IO.File]::Create($ico))
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]1)          # cabecera: 1 imagen
$w.Write([Byte]0); $w.Write([Byte]0); $w.Write([Byte]0); $w.Write([Byte]0)  # 256x256
$w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]$datos.Length); $w.Write([UInt32]22)
$w.Write($datos); $w.Close()

# 3. Compilar.
$exe = Join-Path $salida 'VerTelefono-Instalador.exe'
& $csc /nologo /target:winexe /optimize+ /codepage:65001 `
    "/out:$exe" "/win32icon:$ico" "/win32manifest:$(Join-Path $aqui 'app.manifest')" `
    "/resource:$zip,paquete.zip" `
    /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll /reference:System.Windows.Forms.dll `
    (Join-Path $aqui 'Instalador.cs')
if ($LASTEXITCODE -ne 0) { throw "csc falló ($LASTEXITCODE)" }

Remove-Item $obra -Recurse -Force
"Listo: $exe  ($([math]::Round((Get-Item $exe).Length / 1MB, 1)) MB)"
