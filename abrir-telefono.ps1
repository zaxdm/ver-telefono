# Abre la pantalla del teléfono (scrcpy) con una barra de botones pegada a su costado:
# Captura · Grabar · Enviar (PC → teléfono) · Traer (teléfono → PC).
# Usa el cable si está puesto; si no, el Wi-Fi. La barra se cierra al cerrar la ventana del teléfono.
. "$PSScriptRoot\comun.ps1"
$s = Telefono-O-Salir

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
// Reproductor de Windows Media dentro de una ventana.
public class Reproductor : AxHost {
    public Reproductor() : base("6bf52a52-394a-11d3-b153-00c04f79faa6") { }
    public object Ocx { get { return GetOcx(); } }
}
public static class Ventanas {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int size);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    delegate void WinEventDelegate(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint time);
    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEventDelegate cb, uint pid, uint tid, uint flags);
    [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr hook);
    [DllImport("kernel32.dll")] static extern bool AttachConsole(uint pid);
    [DllImport("kernel32.dll")] static extern bool FreeConsole();
    [DllImport("kernel32.dll")] static extern bool SetConsoleCtrlHandler(IntPtr h, bool add);
    [DllImport("kernel32.dll")] static extern bool GenerateConsoleCtrlEvent(uint ev, uint grp);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct SHFILEINFO { public IntPtr hIcon; public int iIcon; public uint attr;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string type; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SHGetFileInfo(string p, uint a, ref SHFILEINFO i, uint s, uint f);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string id);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int size);
    // Barra de título oscura y barras de desplazamiento oscuras (Windows 10/11).
    public static void TituloOscuro(IntPtr h) { int si = 1; DwmSetWindowAttribute(h, 20, ref si, 4); }
    public static void ControlOscuro(IntPtr h) { SetWindowTheme(h, "DarkMode_Explorer", null); }
    // Miniatura de una foto o video ya copiado a la PC, con el mismo motor que el Explorador de Windows.
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory { [PreserveSig] int GetImage(TAMANO size, int flags, out IntPtr phbm); }
    [StructLayout(LayoutKind.Sequential)] struct TAMANO { public int cx, cy; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory ppv);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
    public static Bitmap Miniatura(string ruta, int lado) {
        try {
            Guid g = new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b");
            IShellItemImageFactory f; SHCreateItemFromParsingName(ruta, IntPtr.Zero, ref g, out f);
            TAMANO s; s.cx = lado; s.cy = lado; IntPtr hb;
            if (f.GetImage(s, 0, out hb) != 0 || hb == IntPtr.Zero) return null;
            Bitmap b = Image.FromHbitmap(hb); DeleteObject(hb); return b;
        } catch { return null; }
    }
    // Leer y cambiar propiedades de un control ActiveX (el reproductor) sin ensamblados extra.
    public static void Fijar(object o, string prop, object valor) { o.GetType().InvokeMember(prop, System.Reflection.BindingFlags.SetProperty, null, o, new object[] { valor }); }
    public static object Leer(object o, string prop) { return o.GetType().InvokeMember(prop, System.Reflection.BindingFlags.GetProperty, null, o, null); }
    public static void Llamar(object o, string metodo) { o.GetType().InvokeMember(metodo, System.Reflection.BindingFlags.InvokeMethod, null, o, null); }
    public static void SinParpadeo(Control c) {
        typeof(Control).GetProperty("DoubleBuffered", System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance).SetValue(c, true, null);
    }
    public static System.Drawing.Drawing2D.GraphicsPath Redondo(RectangleF r, float radio) {
        var p = new System.Drawing.Drawing2D.GraphicsPath(); float d = radio * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }

    static WinEventDelegate guardado; static IntPtr gancho, objetivo; static Form barra; static int anchoB, altoB;

    // La barra pasa a ser «hija» de la ventana del teléfono: sube y baja con ella y se oculta al minimizarla.
    // Además se mueve en el mismo instante en que se mueve la ventana.
    public static void Seguir(IntPtr ventana, uint pid, Form f, int ancho, int alto) {
        objetivo = ventana; barra = f; anchoB = ancho; altoB = alto;
        SetWindowLongPtr(f.Handle, -8, ventana);
        guardado = new WinEventDelegate(AlCambiar);
        gancho = SetWinEventHook(0x800B, 0x800B, IntPtr.Zero, guardado, pid, 0, 0);
        Colocar();
    }
    public static void Soltar() { if (gancho != IntPtr.Zero) UnhookWinEvent(gancho); gancho = IntPtr.Zero; }
    static void AlCambiar(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint t, uint time) {
        if (hwnd == objetivo && idObject == 0) Colocar();
    }
    public static void Colocar() {
        RECT r;
        if (DwmGetWindowAttribute(objetivo, 9, out r, Marshal.SizeOf(typeof(RECT))) != 0 && !GetWindowRect(objetivo, out r)) return;
        Rectangle pantalla = Screen.FromHandle(objetivo).WorkingArea;
        int x = r.Right + 4;
        if (x + anchoB > pantalla.Right) x = r.Left - anchoB - 4;   // sin espacio a la derecha: a la izquierda
        int y = r.Top + 40;
        SetWindowPos(barra.Handle, IntPtr.Zero, x, y, anchoB, altoB, 0x0004 | 0x0010);   // NOZORDER | NOACTIVATE (y tamaño exacto)
    }
    // Pide a scrcpy (grabando) que termine bien, como con Ctrl+C, para que el video quede completo.
    public static void CtrlC(uint pid) {
        FreeConsole();
        if (AttachConsole(pid)) {
            SetConsoleCtrlHandler(IntPtr.Zero, true);
            GenerateConsoleCtrlEvent(0, 0);
            System.Threading.Thread.Sleep(300);
            FreeConsole();
            SetConsoleCtrlHandler(IntPtr.Zero, false);
        }
    }
    // Ícono de Windows según la extensión del archivo.
    public static Icon IconoDe(string extension) {
        SHFILEINFO i = new SHFILEINFO();
        SHGetFileInfo("x" + extension, 0x80, ref i, (uint)Marshal.SizeOf(i), 0x100 | 0x0 | 0x10);  // ICON | LARGE | USEFILEATTRIBUTES
        if (i.hIcon == IntPtr.Zero) return null;
        Icon ic = (Icon)Icon.FromHandle(i.hIcon).Clone();
        DestroyIcon(i.hIcon);
        return ic;
    }
}
"@

# ---------- Colores y letras ----------
$C = @{
    fondo   = [Drawing.Color]::FromArgb(24, 24, 28)
    panel   = [Drawing.Color]::FromArgb(34, 34, 40)
    boton   = [Drawing.Color]::FromArgb(42, 42, 50)
    encima  = [Drawing.Color]::FromArgb(60, 60, 72)
    acento  = [Drawing.Color]::FromArgb(124, 92, 255)
    rojo    = [Drawing.Color]::FromArgb(214, 48, 64)
    texto   = [Drawing.Color]::FromArgb(236, 236, 242)
    suave   = [Drawing.Color]::FromArgb(150, 150, 165)
}
$fuenteIconos = if ((New-Object Drawing.Text.InstalledFontCollection).Families.Name -contains 'Segoe Fluent Icons') { 'Segoe Fluent Icons' } else { 'Segoe MDL2 Assets' }
$letra      = New-Object Drawing.Font("Segoe UI", 9)
$letraIcono = New-Object Drawing.Font($fuenteIconos, 17)

# ---------- 1. Ventana del teléfono ----------
$calidad = if ($s -match ':') { '--video-bit-rate 6M --max-size 1600' } else { '' }
$visor = Start-Process $scrcpy -PassThru -WindowStyle Hidden -ArgumentList `
    "-s $s --window-title `"Mi telefono`" --stay-awake $calidad --push-target=/sdcard/Download/ --keyboard=uhid"
$hwnd = [IntPtr]::Zero
for ($i = 0; $i -lt 80 -and $hwnd -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 200; $visor.Refresh()
    if ($visor.HasExited) { Avisar "No se pudo abrir la pantalla del teléfono."; exit 1 }
    $hwnd = $visor.MainWindowHandle
}

# ---------- Tareas en segundo plano (para que la barra no se congele) ----------
$script:pendientes = New-Object System.Collections.ArrayList
function Comillas([string[]]$partes) { ($partes | ForEach-Object { '"' + $_ + '"' }) -join ' ' }
function En-Fondo([string]$exe, [string]$argumentos, [scriptblock]$alTerminar) {
    $p = Start-Process $exe -ArgumentList $argumentos -PassThru -WindowStyle Hidden
    [void]$script:pendientes.Add(@{ p = $p; fin = $alTerminar })
}
function Estado([string]$t) { $estado.Text = $t }

# ---------- 2. Acciones ----------
$script:grabador = $null; $script:video = $null; $script:parando = $null

function Hacer-Captura {
    $carpeta = Join-Path ([Environment]::GetFolderPath('MyPictures')) "Capturas del teléfono"
    New-Item -ItemType Directory -Force $carpeta | Out-Null
    $script:capturaArchivo = Join-Path $carpeta ("captura-" + (Get-Date -Format "yyyy-MM-dd_HH-mm-ss") + ".png")
    Estado "Tomando captura…"
    # exec-out por cmd guarda la imagen tal cual, sin pasar por el teléfono.
    En-Fondo "cmd.exe" ("/c `"`"$adb`" -s $s exec-out screencap -p > `"$script:capturaArchivo`"`"") {
        $f = $script:capturaArchivo
        if ((Test-Path $f) -and (Get-Item $f).Length -gt 1000) {
            $ms = New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($f))
            $img = [Drawing.Image]::FromStream($ms)
            [Windows.Forms.Clipboard]::SetImage($img); $img.Dispose(); $ms.Dispose()
            [Media.SystemSounds]::Asterisk.Play()
            Estado "Captura copiada. Pégala con Ctrl+V"
        } else { Estado "No pude tomar la captura" }
    }
}

function Alternar-Grabacion {
    if ($script:parando) { return }
    if ($script:grabador -and -not $script:grabador.HasExited) {
        Estado "Guardando el video…"
        [Ventanas]::CtrlC([uint32]$script:grabador.Id)
        $script:parando = Get-Date
        return
    }
    $carpeta = Join-Path ([Environment]::GetFolderPath('MyVideos')) "Grabaciones del teléfono"
    New-Item -ItemType Directory -Force $carpeta | Out-Null
    $script:video = Join-Path $carpeta ("grabacion-" + (Get-Date -Format "yyyy-MM-dd_HH-mm-ss") + ".mp4")
    $br = if ($s -match ':') { '8M' } else { '16M' }
    $script:grabador = Start-Process $scrcpy -PassThru -WindowStyle Hidden -ArgumentList `
        "-s $s --no-window --no-control --record `"$script:video`" --video-bit-rate $br --max-fps 60"
    $btnGrabar.Tag = @{ icono = [char]0xE71A; texto = 'Detener' }; $btnGrabar.BackColor = $C.rojo; $btnGrabar.Invalidate()
    Estado "Grabando… pulsa Detener"
}
function Grabacion-Terminada {
    $script:grabador = $null; $script:parando = $null
    $btnGrabar.Tag = @{ icono = [char]0xE7C8; texto = 'Grabar' }; $btnGrabar.BackColor = $C.boton; $btnGrabar.Invalidate()
    if ($script:video -and (Test-Path $script:video)) {
        Start-Process explorer.exe "/select,`"$script:video`""
        Estado "Video guardado en Videos"
    } else { Estado "No se guardó el video" }
}

function Enviar-Archivos([string[]]$archivos) {
    if (-not $archivos) {
        $d = New-Object Windows.Forms.OpenFileDialog
        $d.Multiselect = $true; $d.Title = "Elige los archivos para enviar al teléfono"
        if ($d.ShowDialog($form) -ne 'OK') { return }
        $archivos = $d.FileNames
    }
    $script:enviados = $archivos
    Estado ("Enviando {0} archivo(s)…" -f $archivos.Count)
    En-Fondo $adb ("-s $s push " + (Comillas $archivos) + ' /sdcard/Download/') {
        foreach ($f in $script:enviados) {
            Start-Process $adb -WindowStyle Hidden -ArgumentList ("-s $s shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d " +
                "'file:///sdcard/Download/" + (Split-Path $f -Leaf) + "'")
        }
        Estado ("{0} archivo(s) en Descargas del teléfono" -f $script:enviados.Count)
    }
}

# ---------- Carpeta «A la PC» del teléfono ----------
# Lo que se mueve, copia o comparte en el teléfono a la carpeta «A la PC» llega solo a Descargas\Del teléfono.
# En el teléfono pasa a «A la PC/Ya en la PC» para no traerlo dos veces.
$alPc = '/sdcard/A la PC'
$script:alPcTamanos = @{}; $script:alPcOcupado = $false; $script:alPcUltimo = @()
$script:alPcLista = Join-Path $env:TEMP 'VerTelefono-alapc.txt'
$script:alPcTemp  = Join-Path $env:TEMP 'VerTelefono-alapc'
$script:alPcDestino = Join-Path (Join-Path $env:USERPROFILE 'Downloads') 'Del teléfono'
function Sh([string]$t) { "'" + ($t -replace "'", "'\''") + "'" }   # comillas para el shell del teléfono
Start-Process $adb -WindowStyle Hidden -ArgumentList ("-s $s shell mkdir -p " + (Sh "$alPc/Ya en la PC"))

function Revisar-AlPc {
    if ($script:alPcOcupado) { return }
    $script:alPcOcupado = $true
    $p = Start-Process $adb -PassThru -WindowStyle Hidden -RedirectStandardOutput $script:alPcLista -ArgumentList `
        "-s $s shell `"find $(Sh $alPc) -maxdepth 1 -type f ! -name '.*' -exec stat -c '%s|%n' {} + 2>/dev/null`""
    [void]$script:pendientes.Add(@{ p = $p; fin = { AlPc-Leido } })
}
function AlPc-Leido {
    $vistos = @{}; $listos = @()
    foreach ($l in [IO.File]::ReadAllLines($script:alPcLista, [Text.Encoding]::UTF8)) {
        $m = [regex]::Match($l, '^(\d+)\|(.+)$'); if (-not $m.Success) { continue }
        $vistos[$m.Groups[2].Value] = $m.Groups[1].Value
        # Solo si el tamaño no cambió desde la vuelta anterior: ya terminó de copiarse en el teléfono.
        if ($script:alPcTamanos[$m.Groups[2].Value] -eq $m.Groups[1].Value) { $listos += $m.Groups[2].Value }
    }
    $script:alPcTamanos = $vistos
    if (-not $listos) { $script:alPcOcupado = $false; return }
    Remove-Item $script:alPcTemp -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $script:alPcTemp | Out-Null
    $script:alPcTrayendo = $listos
    Estado ("Trayendo {0} archivo(s)…" -f $listos.Count)
    $p = Start-Process $adb -PassThru -WindowStyle Hidden -ArgumentList ("-s $s pull -a " + (Comillas $listos) + ' "' + $script:alPcTemp + '"')
    [void]$script:pendientes.Add(@{ p = $p; fin = { AlPc-Traido } })
}
function AlPc-Traido {
    New-Item -ItemType Directory -Force $script:alPcDestino | Out-Null
    $llegaron = @()
    foreach ($ruta in $script:alPcTrayendo) {
        $nombre = $ruta.Substring($ruta.LastIndexOf('/') + 1)
        $f = Join-Path $script:alPcTemp $nombre
        if (-not (Test-Path -LiteralPath $f)) { continue }
        # Si ya hay uno con ese nombre en la PC, no se pisa: «foto (2).jpg».
        $final = Join-Path $script:alPcDestino $nombre; $n = 2
        while (Test-Path -LiteralPath $final) {
            $final = Join-Path $script:alPcDestino ("{0} ({1}){2}" -f [IO.Path]::GetFileNameWithoutExtension($nombre), $n++, [IO.Path]::GetExtension($nombre))
        }
        Move-Item -LiteralPath $f $final
        $llegaron += $final
        $script:alPcTamanos.Remove($ruta)
        Start-Process $adb -WindowStyle Hidden -ArgumentList ("-s $s shell mv -f " + (Sh $ruta) + ' ' + (Sh "$alPc/Ya en la PC/"))
    }
    $script:alPcOcupado = $false
    if (-not $llegaron) { Estado "No pude traer el archivo"; return }
    $script:alPcUltimo = $llegaron
    [Media.SystemSounds]::Asterisk.Play()
    Estado ("{0} archivo(s) en Descargas" -f $llegaron.Count)
    $texto = $(if ($llegaron.Count -eq 1) { Split-Path $llegaron[0] -Leaf } else { "$($llegaron.Count) archivos" })
    $aviso.ShowBalloonTip(5000, "Llegó del teléfono", "$texto → Descargas\Del teléfono. Clic para verlo.", 'Info')
}
$aviso = New-Object Windows.Forms.NotifyIcon
$aviso.Icon = [Drawing.SystemIcons]::Information; $aviso.Text = 'Ver teléfono'; $aviso.Visible = $true
$abrirUltimo = { if ($script:alPcUltimo) { Start-Process explorer.exe "/select,`"$($script:alPcUltimo[0])`"" } }
$aviso.Add_BalloonTipClicked($abrirUltimo); $aviso.Add_Click($abrirUltimo)

# ---------- Ventana «Traer» ----------
function Traer-Archivos {
    $fuentes = [ordered]@{
        'Descargas'              = @([char]0xE896, '/sdcard/Download')
        'Cámara'                 = @([char]0xE722, '/sdcard/DCIM/Camera')
        'Capturas de pantalla'   = @([char]0xE7F4, '/sdcard/Pictures/Screenshots')
        'WhatsApp · documentos'  = @([char]0xE8A5, '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents')
        'WhatsApp · imágenes'    = @([char]0xEB9F, '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images')
        'WhatsApp · videos'      = @([char]0xE714, '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video')
        'Business · documentos'  = @([char]0xE8A5, '/sdcard/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Documents')
        'Business · imágenes'    = @([char]0xEB9F, '/sdcard/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Images')
        # Audios: las notas de voz van en subcarpetas por semana, por eso se busca más hondo (tercer dato).
        'WhatsApp · audios'      = @([char]0xE720, @('/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes',
                                                    '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Audio'), 3)
        'Business · audios'      = @([char]0xE720, @('/sdcard/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Voice Notes',
                                                    '/sdcard/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Audio'), 3)
        'Grabadora y llamadas'   = @([char]0xE1D6, @('/sdcard/Sounds', '/sdcard/Recordings', '/sdcard/Music/Recordings'), 3)
        'Música'                 = @([char]0xE8D6, '/sdcard/Music', 2)
    }
    $fNombre = New-Object Drawing.Font("Segoe UI Semibold", 10)
    $fDato   = New-Object Drawing.Font("Segoe UI", 8.5)
    $fSec    = New-Object Drawing.Font("Segoe UI", 10)
    $fIco    = New-Object Drawing.Font($fuenteIconos, 12)
    $fIcoCh  = New-Object Drawing.Font($fuenteIconos, 9)

    $v = New-Object Windows.Forms.Form
    $v.Text = "Traer del teléfono"; $v.Size = New-Object Drawing.Size(940, 640); $v.MinimumSize = New-Object Drawing.Size(720, 460)
    $v.StartPosition = 'CenterScreen'; $v.BackColor = $C.fondo; $v.ForeColor = $C.texto
    $v.Font = $fSec; $v.KeyPreview = $true
    $v.Add_HandleCreated({ [Ventanas]::TituloOscuro($v.Handle) })
    $v.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $v.Close() } })

    $titulo = New-Object Windows.Forms.Label
    $titulo.Text = "Traer del teléfono"; $titulo.Font = New-Object Drawing.Font("Segoe UI Semibold", 15)
    $titulo.Location = '24,16'; $titulo.AutoSize = $true
    $sub = New-Object Windows.Forms.Label
    $sub.Text = "Marca los archivos y tráelos a Descargas › Del teléfono, o arrástralos a cualquier carpeta"; $sub.ForeColor = $C.suave
    $sub.Location = '26,48'; $sub.AutoSize = $true; $sub.Font = $fDato

    # Buscador con lupa.
    $cajaBuscar = New-Object Windows.Forms.Panel
    $cajaBuscar.Size = New-Object Drawing.Size(280, 36); $cajaBuscar.Location = '620,22'; $cajaBuscar.Anchor = 'Top,Right'
    $cajaBuscar.BackColor = $C.panel
    $cajaBuscar.Add_Paint({
        param($o, $e)
        $e.Graphics.SmoothingMode = 'AntiAlias'
        $pen = New-Object Drawing.Pen($C.encima, 1)
        $ruta = [Ventanas]::Redondo((New-Object Drawing.RectangleF(0, 0, ($o.Width - 1), ($o.Height - 1))), 8)
        $e.Graphics.DrawPath($pen, $ruta); $pen.Dispose(); $ruta.Dispose()
        $b = New-Object Drawing.SolidBrush($C.suave)
        $e.Graphics.DrawString([string][char]0xE721, $fIco, $b, 10, 8); $b.Dispose()
    })
    $buscar = New-Object Windows.Forms.TextBox
    $buscar.BorderStyle = 'None'; $buscar.BackColor = $C.panel; $buscar.ForeColor = $C.texto
    $buscar.Location = '38,9'; $buscar.Width = 228; $buscar.Font = $fSec
    $pista = New-Object Windows.Forms.Label
    $pista.Text = "Buscar por nombre"; $pista.ForeColor = $C.suave; $pista.BackColor = $C.panel
    $pista.Location = '38,9'; $pista.AutoSize = $true; $pista.Add_Click({ $buscar.Focus() })
    # Clic en cualquier parte de la caja (lupa, borde) también lleva al buscador.
    $cajaBuscar.Cursor = 'IBeam'; $pista.Cursor = 'IBeam'; $cajaBuscar.Add_Click({ $buscar.Focus() })
    $cajaBuscar.Controls.AddRange(@($pista, $buscar)); $pista.BringToFront()

    # Secciones (izquierda).
    $secciones = New-Object Windows.Forms.ListBox
    $secciones.Location = '16,80'; $secciones.Size = New-Object Drawing.Size(220, 470); $secciones.Anchor = 'Top,Bottom,Left'
    $secciones.BackColor = $C.fondo; $secciones.ForeColor = $C.texto; $secciones.BorderStyle = 'None'
    $secciones.DrawMode = 'OwnerDrawFixed'; $secciones.ItemHeight = 42; $secciones.IntegralHeight = $false
    $fuentes.Keys | ForEach-Object { [void]$secciones.Items.Add($_) }
    $secciones.Add_DrawItem({
        param($o, $e)
        if ($e.Index -lt 0) { return }
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
        $sel = ($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
        $fondo = New-Object Drawing.SolidBrush($C.fondo); $g.FillRectangle($fondo, $e.Bounds); $fondo.Dispose()
        if ($sel) {
            $r = [Ventanas]::Redondo((New-Object Drawing.RectangleF(($e.Bounds.X + 4), ($e.Bounds.Y + 3), ($e.Bounds.Width - 12), ($e.Bounds.Height - 6))), 8)
            $b = New-Object Drawing.SolidBrush($C.acento); $g.FillPath($b, $r); $b.Dispose(); $r.Dispose()
        }
        $nombre = [string]$secciones.Items[$e.Index]
        $col = New-Object Drawing.SolidBrush($(if ($sel) { [Drawing.Color]::White } else { $C.texto }))
        $colIco = New-Object Drawing.SolidBrush($(if ($sel) { [Drawing.Color]::White } else { $C.suave }))
        $g.DrawString([string]$fuentes[$nombre][0], $fIco, $colIco, ($e.Bounds.X + 16), ($e.Bounds.Y + 12))
        $g.DrawString($nombre, $fSec, $col, ($e.Bounds.X + 44), ($e.Bounds.Y + 11))
        $col.Dispose(); $colIco.Dispose()
    })

    # Lista de archivos dibujada a mano: casilla, ícono, nombre y debajo fecha · tamaño.
    $lista = New-Object Windows.Forms.ListBox
    $lista.Location = '252,80'; $lista.Size = New-Object Drawing.Size(648, 470); $lista.Anchor = 'Top,Bottom,Left,Right'
    $lista.BackColor = $C.panel; $lista.ForeColor = $C.texto; $lista.BorderStyle = 'None'
    $lista.DrawMode = 'OwnerDrawFixed'; $lista.ItemHeight = 56; $lista.IntegralHeight = $false; $lista.SelectionMode = 'None'
    $lista.Add_HandleCreated({ [Ventanas]::ControlOscuro($lista.Handle) })
    $script:marcados = New-Object 'System.Collections.Generic.HashSet[string]'
    $script:encima = -1
    $script:iconosTipo = @{}
    $lista.Add_DrawItem({
        param($o, $e)
        if ($e.Index -lt 0 -or $e.Index -ge $lista.Items.Count) { return }
        $a = $lista.Items[$e.Index]
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
        $bx = $e.Bounds
        $marcado = $script:marcados.Contains($a.ruta)
        $fondoColor = if ($marcado) { [Drawing.Color]::FromArgb(52, 46, 84) } elseif ($e.Index -eq $script:encima) { $C.encima } else { $C.panel }
        $fondo = New-Object Drawing.SolidBrush($C.panel); $g.FillRectangle($fondo, $bx); $fondo.Dispose()
        if ($fondoColor -ne $C.panel) {
            $r = [Ventanas]::Redondo((New-Object Drawing.RectangleF(($bx.X + 6), ($bx.Y + 3), ($bx.Width - 12), ($bx.Height - 6))), 8)
            $b = New-Object Drawing.SolidBrush($fondoColor); $g.FillPath($b, $r); $b.Dispose(); $r.Dispose()
        }
        # Casilla redondeada.
        $cr = New-Object Drawing.RectangleF(($bx.X + 18), ($bx.Y + [int](($bx.Height - 20) / 2)), 20, 20)
        $cp = [Ventanas]::Redondo($cr, 5)
        if ($marcado) {
            $b = New-Object Drawing.SolidBrush($C.acento); $g.FillPath($b, $cp); $b.Dispose()
            $w = New-Object Drawing.SolidBrush([Drawing.Color]::White)
            $g.DrawString([string][char]0xE73E, $fIcoCh, $w, ($cr.X + 2), ($cr.Y + 3)); $w.Dispose()
        } else {
            $pen = New-Object Drawing.Pen($C.suave, 1.5); $g.DrawPath($pen, $cp); $pen.Dispose()
        }
        $cp.Dispose()
        $ext = [IO.Path]::GetExtension($a.nombre).ToLower(); if (-not $ext) { $ext = '.archivo' }
        $alto = $bx.Height
        if ($script:conMinis) {
            # Miniatura cuadrada con esquinas redondeadas (o un recuadro con el ícono mientras llega).
            $lado = $alto - 16
            $mr = New-Object Drawing.RectangleF(($bx.X + 52), ($bx.Y + 8), $lado, $lado)
            $mp = [Ventanas]::Redondo($mr, 8)
            $mini = $script:minis[$a.ruta]
            if ($mini) {
                $estadoG = $g.Save(); $g.SetClip($mp)
                $esc = [math]::Max($lado / $mini.Width, $lado / $mini.Height)
                $w = $mini.Width * $esc; $h = $mini.Height * $esc
                $g.InterpolationMode = 'HighQualityBicubic'
                $g.DrawImage($mini, [float]($mr.X + ($lado - $w) / 2), [float]($mr.Y + ($lado - $h) / 2), [float]$w, [float]$h)
                $g.Restore($estadoG)
            } else {
                $b = New-Object Drawing.SolidBrush($C.boton); $g.FillPath($b, $mp); $b.Dispose()
                if (-not $script:iconosTipo.ContainsKey($ext)) { $ic = [Ventanas]::IconoDe($ext); $script:iconosTipo[$ext] = $(if ($ic) { $ic.ToBitmap() } else { $null }) }
                if ($script:iconosTipo[$ext]) { $g.DrawImage($script:iconosTipo[$ext], [float]($mr.X + $lado / 2 - 16), [float]($mr.Y + $lado / 2 - 16), 32, 32) }
            }
            if ($script:extVideo -contains $ext) {   # sello de video
                $cx = $mr.X + $lado / 2; $cy = $mr.Y + $lado / 2
                $sb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(160, 0, 0, 0))
                $g.FillEllipse($sb, [float]($cx - 15), [float]($cy - 15), 30, 30); $sb.Dispose()
                $wb = New-Object Drawing.SolidBrush([Drawing.Color]::White)
                $g.DrawString([string][char]0xE768, $fIcoCh, $wb, [float]($cx - 6), [float]($cy - 7)); $wb.Dispose()
            }
            $mp.Dispose()
            $tx = $bx.X + 52 + $lado + 16
        } else {
            if (-not $script:iconosTipo.ContainsKey($ext)) { $ic = [Ventanas]::IconoDe($ext); $script:iconosTipo[$ext] = $(if ($ic) { $ic.ToBitmap() } else { $null }) }
            if ($script:iconosTipo[$ext]) { $g.DrawImage($script:iconosTipo[$ext], ($bx.X + 52), ($bx.Y + 12), 32, 32) }
            $tx = $bx.X + 96
        }
        # Nombre y datos, centrados en la fila.
        $ty = $bx.Y + [int](($alto - 42) / 2)
        $formato = New-Object Drawing.StringFormat; $formato.Trimming = 'EllipsisCharacter'; $formato.FormatFlags = 'NoWrap'
        $t = New-Object Drawing.SolidBrush($C.texto); $sv = New-Object Drawing.SolidBrush($C.suave)
        $g.DrawString($a.nombre, $fNombre, $t, (New-Object Drawing.RectangleF($tx, $ty, ($bx.Right - $tx - 16), 20)), $formato)
        $g.DrawString(($a.fecha.ToString("dd 'de' MMM yyyy · HH:mm") + "   ·   " + $a.tam), $fDato, $sv, $tx, ($ty + 22))
        $t.Dispose(); $sv.Dispose(); $formato.Dispose()
    })
    $lista.Add_MouseMove({
        param($o, $e)
        $i = $lista.IndexFromPoint($e.Location)
        if ($i -ne $script:encima) {
            $viejo = $script:encima; $script:encima = $i
            if ($viejo -ge 0 -and $viejo -lt $lista.Items.Count) { $lista.Invalidate($lista.GetItemRectangle($viejo)) }
            if ($i -ge 0) { $lista.Invalidate($lista.GetItemRectangle($i)) }
        }
    })
    $lista.Add_MouseLeave({ $viejo = $script:encima; $script:encima = -1; if ($viejo -ge 0 -and $viejo -lt $lista.Items.Count) { $lista.Invalidate($lista.GetItemRectangle($viejo)) } })
    $lista.Cursor = 'Hand'

    $vacio = New-Object Windows.Forms.Label
    $vacio.ForeColor = $C.suave; $vacio.BackColor = $C.panel; $vacio.TextAlign = 'MiddleCenter'
    $vacio.Location = '253,170'; $vacio.Size = New-Object Drawing.Size(646, 60); $vacio.Anchor = 'Top,Left,Right'; $vacio.Visible = $false

    # Pie: marcar todo, nota y botón.
    $todo = New-Object Windows.Forms.Label
    $todo.Text = "Marcar todo"; $todo.ForeColor = $C.acento; $todo.Cursor = 'Hand'; $todo.AutoSize = $true
    $todo.Font = New-Object Drawing.Font("Segoe UI Semibold", 10); $todo.Location = '256,572'; $todo.Anchor = 'Bottom,Left'
    $contador = New-Object Windows.Forms.Label
    $contador.ForeColor = $C.suave; $contador.AutoSize = $true; $contador.Location = '370,573'; $contador.Anchor = 'Bottom,Left'

    $boton = New-Object Windows.Forms.Button
    $boton.Size = New-Object Drawing.Size(200, 42); $boton.Location = '700,562'; $boton.Anchor = 'Bottom,Right'
    $boton.FlatStyle = 'Flat'; $boton.FlatAppearance.BorderSize = 0; $boton.BackColor = $C.fondo; $boton.Cursor = 'Hand'
    $boton.FlatAppearance.MouseOverBackColor = $C.fondo; $boton.FlatAppearance.MouseDownBackColor = $C.fondo
    $boton.Tag = 'Traer a la PC'
    $boton.Add_Paint({
        param($o, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
        $g.Clear($C.fondo)
        $activo = $script:marcados.Count -gt 0
        $r = [Ventanas]::Redondo((New-Object Drawing.RectangleF(0, 0, ($o.Width - 1), ($o.Height - 1))), 10)
        $b = New-Object Drawing.SolidBrush($(if ($activo) { $C.acento } else { $C.boton })); $g.FillPath($b, $r); $b.Dispose(); $r.Dispose()
        $sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
        $t = New-Object Drawing.SolidBrush($(if ($activo) { [Drawing.Color]::White } else { $C.suave }))
        $g.DrawString($o.Tag, (New-Object Drawing.Font("Segoe UI Semibold", 10.5)), $t, (New-Object Drawing.RectangleF(0, 0, $o.Width, $o.Height)), $sf)
        $t.Dispose(); $sf.Dispose()
    })

    $script:todas = @()
    $actualizar = {
        $n = $script:marcados.Count
        $boton.Tag = $(if ($n -gt 0) { "Traer $n a la PC" } else { "Traer a la PC" }); $boton.Invalidate()
        $contador.Text = $(if ($n -gt 0) { "$n marcado(s)" } else { "" })
        $todo.Text = $(if ($n -gt 0 -and $n -ge $lista.Items.Count) { "Quitar marcas" } else { "Marcar todo" })
    }
    $pintar = {
        $lista.BeginUpdate(); $lista.Items.Clear()
        $filtro = $buscar.Text.Trim()
        foreach ($a in $script:todas) {
            if ($filtro -and $a.nombre -notlike "*$filtro*") { continue }
            [void]$lista.Items.Add($a)
        }
        $lista.EndUpdate()
        $vacio.Visible = ($lista.Items.Count -eq 0)
        $vacio.Text = $(if ($script:todas.Count -eq 0) { "No hay archivos aquí" } else { "Nada coincide con «$filtro»" })
        & $actualizar
    }
    # Fotos y videos: miniaturas. Se copian a una caché de la PC solo las filas que se ven, de a 6.
    $script:extFoto  = @('.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.heic')
    $script:extVideo = @('.mp4', '.3gp', '.mov', '.mkv', '.webm')
    $script:extAudio = @('.opus', '.ogg', '.m4a', '.mp3', '.aac', '.amr', '.wav', '.flac')
    # Para la miniatura de un video hay que copiarlo entero: solo los livianos (menos aún por Wi-Fi).
    $script:maxVideo = $(if ($s -match ':') { 8MB } else { 25MB })
    $script:minis = @{}; $script:sinMini = New-Object 'System.Collections.Generic.HashSet[string]'
    $script:cache = Join-Path $env:LOCALAPPDATA "VerTelefono\miniaturas"
    New-Item -ItemType Directory -Force $script:cache | Out-Null
    # La caché guarda copias de lo que se vio; se borra lo que tenga más de 7 días.
    Get-ChildItem $script:cache -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $script:cargaProc = $null; $script:cargaArchivo = $null; $script:copiaProc = $null; $script:copiaLote = @()
    function Archivo-En-Cache($a) {
        $h = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($a.ruta))).Replace('-', '').Substring(0, 12)
        Join-Path $script:cache ($h + '_' + $a.bytes + [IO.Path]::GetExtension($a.nombre))
    }
    function Con-Vista($a) {
        $ext = [IO.Path]::GetExtension($a.nombre).ToLower()
        ($script:extFoto -contains $ext) -or (($script:extVideo -contains $ext) -and $a.bytes -le $script:maxVideo)
    }

    $cargar = {
        $script:marcados.Clear(); $script:minis = @{}; $script:sinMini.Clear()
        $script:todas = @(); $lista.Items.Clear(); & $actualizar
        $nombreSec = [string]$secciones.SelectedItem
        $script:conMinis = $nombreSec -match 'Cámara|Capturas|imágenes|videos'
        $lista.ItemHeight = $(if ($script:conMinis) { 92 } else { 56 })
        $vacio.Text = "Cargando…"; $vacio.Visible = $true
        if ($script:cargaProc -and -not $script:cargaProc.HasExited) { try { $script:cargaProc.Kill() } catch {} }
        $rutas = (@($fuentes[$nombreSec][1]) | ForEach-Object { "'$_'" }) -join ' '
        $hondo = $(if ($fuentes[$nombreSec].Count -gt 2) { $fuentes[$nombreSec][2] } else { 1 })
        $script:cargaArchivo = [IO.Path]::GetTempFileName()
        $script:cargaProc = Start-Process $adb -PassThru -WindowStyle Hidden -RedirectStandardOutput $script:cargaArchivo -ArgumentList `
            "-s $s shell `"find $rutas -maxdepth $hondo -type f ! -path '*/.*' -exec stat -c '%Y|%s|%n' {} + 2>/dev/null | sort -rn | head -300`""
    }
    $listaCargada = {
        $filas = [IO.File]::ReadAllLines($script:cargaArchivo, [Text.Encoding]::UTF8)
        Remove-Item $script:cargaArchivo -ErrorAction SilentlyContinue
        $script:todas = @(foreach ($l in $filas) {
            $p = $l -split '\|', 3; if ($p.Count -lt 3) { continue }
            $kb = [long]$p[1] / 1KB
            [pscustomobject]@{
                nombre = Split-Path $p[2] -Leaf; ruta = $p[2]; bytes = [long]$p[1]
                fecha  = [DateTimeOffset]::FromUnixTimeSeconds([long]$p[0]).LocalDateTime
                tam    = $(if ($kb -ge 1024) { "{0:N1} MB" -f ($kb / 1024) } else { "{0:N0} KB" -f [math]::Max(1, $kb) })
            }
        })
        & $pintar
    }
    $siguientesMinis = {
        # Filas visibles (y un par más) que aún no tienen miniatura.
        if (-not $script:conMinis -or $lista.Items.Count -eq 0) { return }
        $desde = [math]::Max(0, $lista.TopIndex)
        $hasta = [math]::Min($lista.Items.Count - 1, $desde + [int]($lista.ClientSize.Height / $lista.ItemHeight) + 2)
        $lote = @()
        for ($i = $desde; $i -le $hasta -and $lote.Count -lt 6; $i++) {
            $a = $lista.Items[$i]
            if ($script:minis.ContainsKey($a.ruta) -or $script:sinMini.Contains($a.ruta) -or -not (Con-Vista $a)) { continue }
            $local = Archivo-En-Cache $a
            if (Test-Path $local) {   # ya copiada antes: miniatura al momento
                $b = [Ventanas]::Miniatura($local, 160)
                if ($b) { $script:minis[$a.ruta] = $b } else { [void]$script:sinMini.Add($a.ruta) }
                $lista.Invalidate($lista.GetItemRectangle($i))
            } else { $lote += $a }
        }
        if ($lote.Count -eq 0) { return }
        # Se copian a una carpeta temporal con su nombre original y luego se renombran en la caché.
        $script:copiaDir = Join-Path $script:cache ("lote_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force $script:copiaDir | Out-Null
        $script:copiaLote = $lote
        $script:copiaProc = Start-Process $adb -PassThru -WindowStyle Hidden -ArgumentList `
            ("-s $s pull " + (Comillas ($lote | ForEach-Object { $_.ruta })) + ' "' + $script:copiaDir + '"')
    }
    $loteCopiado = {
        foreach ($a in $script:copiaLote) {
            $bajado = Join-Path $script:copiaDir $a.nombre
            $local = Archivo-En-Cache $a
            if (Test-Path $bajado) { Move-Item $bajado $local -Force -ErrorAction SilentlyContinue }
            $b = if (Test-Path $local) { [Ventanas]::Miniatura($local, 160) } else { $null }
            if ($b) { $script:minis[$a.ruta] = $b } else { [void]$script:sinMini.Add($a.ruta) }
        }
        Remove-Item $script:copiaDir -Recurse -Force -ErrorAction SilentlyContinue
        $script:copiaProc = $null; $script:copiaLote = @()
        $lista.Invalidate()
    }
    $relojTraer = New-Object Windows.Forms.Timer
    $relojTraer.Interval = 120
    $relojTraer.Add_Tick({
        if ($script:cargaProc -and $script:cargaProc.HasExited) { $script:cargaProc = $null; & $listaCargada }
        if ($script:copiaProc) { if ($script:copiaProc.HasExited) { & $loteCopiado } }
        elseif (-not $script:cargaProc) { & $siguientesMinis }
    })

    # Doble clic: abre la foto, el video o el documento en su programa (se copia a la caché).
    $abrir = {
        param($a)
        $local = Archivo-En-Cache $a
        if (-not (Test-Path $local)) {
            $v.Cursor = 'WaitCursor'
            $tmp = Join-Path $script:cache ("abrir_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
            New-Item -ItemType Directory -Force $tmp | Out-Null
            & $adb -s $s pull $a.ruta $tmp 2>&1 | Out-Null
            $bajado = Join-Path $tmp $a.nombre
            if (Test-Path $bajado) { Move-Item $bajado $local -Force }
            Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
            $v.Cursor = 'Default'
        }
        if (Test-Path $local) { Start-Process $local }
    }

    # ---------- Vista previa: foto en grande o video reproduciéndose ----------
    $verPrevia = {
        param([int]$inicio)
        $pv = New-Object Windows.Forms.Form
        $pant = [Windows.Forms.Screen]::FromControl($v).WorkingArea
        $pv.Size = New-Object Drawing.Size([int]($pant.Width * 0.62), [int]($pant.Height * 0.9))
        $pv.StartPosition = 'CenterScreen'; $pv.BackColor = [Drawing.Color]::FromArgb(14, 14, 16); $pv.ForeColor = $C.texto
        $pv.Font = $fSec; $pv.KeyPreview = $true; $pv.MinimizeBox = $false; $pv.ShowInTaskbar = $false
        $pv.Add_HandleCreated({ [Ventanas]::TituloOscuro($pv.Handle) })

        $zona = New-Object Windows.Forms.Panel
        $zona.Dock = 'Fill'; $zona.BackColor = $pv.BackColor
        $foto = New-Object Windows.Forms.PictureBox
        $foto.Dock = 'Fill'; $foto.SizeMode = 'Zoom'; $foto.BackColor = $pv.BackColor
        $aviso = New-Object Windows.Forms.Label
        $aviso.Dock = 'Fill'; $aviso.TextAlign = 'MiddleCenter'; $aviso.ForeColor = $C.suave; $aviso.Font = New-Object Drawing.Font("Segoe UI", 12)
        $zona.Controls.AddRange(@($aviso, $foto))

        # Pie con nombre, datos y botones.
        $pie = New-Object Windows.Forms.Panel
        $pie.Dock = 'Bottom'; $pie.Height = 72; $pie.BackColor = $C.fondo
        $nombreL = New-Object Windows.Forms.Label
        $nombreL.Font = $fNombre; $nombreL.AutoEllipsis = $true; $nombreL.Location = '20,14'; $nombreL.Size = New-Object Drawing.Size(500, 22)
        $datosL = New-Object Windows.Forms.Label
        $datosL.Font = $fDato; $datosL.ForeColor = $C.suave; $datosL.Location = '20,40'; $datosL.AutoSize = $true
        $pie.Controls.AddRange(@($nombreL, $datosL))
        function Boton-Pie([string]$texto, [int]$ancho, [scriptblock]$accion) {
            $b = New-Object Windows.Forms.Button
            $b.Text = $texto; $b.Size = New-Object Drawing.Size($ancho, 40); $b.Anchor = 'Top,Right'
            $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.BackColor = $C.boton; $b.ForeColor = $C.texto
            $b.FlatAppearance.MouseOverBackColor = $C.encima; $b.Cursor = 'Hand'; $b.TabStop = $false
            $b.Add_Click($accion); $pie.Controls.Add($b); return $b
        }
        $bAnt   = Boton-Pie ([string][char]0xE76B) 44 { & $mover -1 }
        $bSig   = Boton-Pie ([string][char]0xE76C) 44 { & $mover 1 }
        $bAnt.Font = $fIco; $bSig.Font = $fIco
        $bMarca = Boton-Pie "Marcar" 120 { & $marcarActual }
        $bAbrir = Boton-Pie "Abrir en Windows" 160 { if ($script:pvLocal -and (Test-Path $script:pvLocal)) { Start-Process $script:pvLocal } }
        $acomodar = {
            $x = $pie.ClientSize.Width - 20
            foreach ($b in @($bAbrir, $bMarca, $bSig, $bAnt)) { $x -= $b.Width; $b.Location = New-Object Drawing.Point($x, 16); $x -= 8 }
            $nombreL.Width = [math]::Max(120, $bAnt.Left - 40)
        }
        $pie.Add_Resize($acomodar)
        $pv.Controls.AddRange(@($zona, $pie))

        $script:pvIndice = $inicio; $script:pvLocal = $null; $script:pvProc = $null; $script:pvDir = $null; $script:pvReproductor = $null

        $quitarVideo = {
            if ($script:pvReproductor) {
                try { [Ventanas]::Llamar([Ventanas]::Leer($script:pvReproductor.Ocx, 'controls'), 'stop'); [Ventanas]::Fijar($script:pvReproductor.Ocx, 'URL', '') } catch {}
                $zona.Controls.Remove($script:pvReproductor); $script:pvReproductor.Dispose(); $script:pvReproductor = $null
            }
        }
        $mostrar = {
            # Ya está en la PC: foto con la orientación correcta, o el video en el reproductor.
            $a = $lista.Items[$script:pvIndice]
            $ext = [IO.Path]::GetExtension($a.nombre).ToLower()
            $aviso.Visible = $false
            if (($script:extVideo + $script:extAudio) -contains $ext) {
                $foto.Visible = $false
                $script:pvReproductor = New-Object Reproductor
                $script:pvReproductor.Dock = 'Fill'
                $zona.Controls.Add($script:pvReproductor); $script:pvReproductor.BringToFront()
                [Ventanas]::Fijar($script:pvReproductor.Ocx, 'uiMode', 'full')
                [Ventanas]::Fijar($script:pvReproductor.Ocx, 'stretchToFit', $true)
                [Ventanas]::Fijar($script:pvReproductor.Ocx, 'URL', $script:pvLocal)
            } else {
                # La versión nítida se prepara en segundo plano para que la ventana no se trabe.
                if ($script:pvTrabajo) { try { $script:pvTrabajo.ps.Stop(); $script:pvTrabajo.ps.Dispose() } catch {} }
                $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'STA'; $rs.Open()
                $ps = [powershell]::Create(); $ps.Runspace = $rs
                [void]$ps.AddScript({ param($p) [Ventanas]::Miniatura($p, 2200) }).AddArgument($script:pvLocal)
                $script:pvTrabajo = @{ ps = $ps; rs = $rs; h = $ps.BeginInvoke(); ruta = $a.ruta }
                if (-not $foto.Image) { $aviso.Text = "Abriendo…"; $aviso.Visible = $true }
            }
        }
        $fotoLista = {
            $t = $script:pvTrabajo; $script:pvTrabajo = $null
            $img = $null; try { $img = $t.ps.EndInvoke($t.h) | Select-Object -First 1 } catch {}
            $t.ps.Dispose(); $t.rs.Dispose()
            if ($lista.Items[$script:pvIndice].ruta -ne $t.ruta) { if ($img) { $img.Dispose() }; return }
            if ($img) { if ($foto.Image) { $foto.Image.Dispose() }; $foto.Image = $img; $foto.Visible = $true; $aviso.Visible = $false }
            elseif (-not $foto.Image) { $aviso.Text = "No puedo mostrar este archivo aquí. Usa «Abrir en Windows»."; $aviso.Visible = $true }
        }
        $cargarActual = {
            & $quitarVideo
            $a = $lista.Items[$script:pvIndice]
            $pv.Text = "Vista previa  ·  " + ($script:pvIndice + 1) + " de " + $lista.Items.Count
            $nombreL.Text = $a.nombre
            $datosL.Text = $a.fecha.ToString("dd 'de' MMMM yyyy · HH:mm") + "   ·   " + $a.tam
            $bMarca.Text = $(if ($script:marcados.Contains($a.ruta)) { "✓ Marcado" } else { "Marcar" })
            $bMarca.BackColor = $(if ($script:marcados.Contains($a.ruta)) { $C.acento } else { $C.boton })
            $bAnt.Enabled = $script:pvIndice -gt 0; $bSig.Enabled = $script:pvIndice -lt $lista.Items.Count - 1
            if ($foto.Image) { $foto.Image.Dispose(); $foto.Image = $null }
            # Al instante: la miniatura que ya está en la lista (se ve borrosa un momento y luego nítida).
            $mini = $script:minis[$a.ruta]
            if ($mini -and -not ($script:extVideo -contains [IO.Path]::GetExtension($a.nombre).ToLower())) {
                $foto.Image = $mini.Clone(); $foto.Visible = $true; $aviso.Visible = $false
            }
            $script:pvLocal = Archivo-En-Cache $a
            if (Test-Path $script:pvLocal) { & $mostrar; return }
            # Hay que traerlo del teléfono primero (en segundo plano).
            if (-not $foto.Image) { $foto.Visible = $false; $aviso.Text = "Cargando " + $a.tam + "…"; $aviso.Visible = $true }
            if ($script:pvProc -and -not $script:pvProc.HasExited) { try { $script:pvProc.Kill() } catch {} }
            $script:pvDir = Join-Path $script:cache ("ver_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
            New-Item -ItemType Directory -Force $script:pvDir | Out-Null
            $script:pvArchivo = $a
            $script:pvProc = Start-Process $adb -PassThru -WindowStyle Hidden -ArgumentList ("-s $s pull " + (Comillas @($a.ruta)) + ' "' + $script:pvDir + '"')
        }
        $mover = {
            param([int]$paso)
            $n = $script:pvIndice + $paso
            if ($n -ge 0 -and $n -lt $lista.Items.Count) { $script:pvIndice = $n; & $cargarActual }
        }
        $marcarActual = {
            $a = $lista.Items[$script:pvIndice]
            if (-not $script:marcados.Remove($a.ruta)) { [void]$script:marcados.Add($a.ruta) }
            $bMarca.Text = $(if ($script:marcados.Contains($a.ruta)) { "✓ Marcado" } else { "Marcar" })
            $bMarca.BackColor = $(if ($script:marcados.Contains($a.ruta)) { $C.acento } else { $C.boton })
            $lista.Invalidate(); & $actualizar
        }
        $relojPv = New-Object Windows.Forms.Timer
        $relojPv.Interval = 60
        $script:pvTrabajo = $null
        $relojPv.Add_Tick({
            if ($script:pvTrabajo -and $script:pvTrabajo.h.IsCompleted) { & $fotoLista }
            if ($script:pvProc -and $script:pvProc.HasExited) {
                $script:pvProc = $null
                $bajado = Join-Path $script:pvDir $script:pvArchivo.nombre
                $local = Archivo-En-Cache $script:pvArchivo
                if (Test-Path $bajado) { Move-Item $bajado $local -Force -ErrorAction SilentlyContinue }
                Remove-Item $script:pvDir -Recurse -Force -ErrorAction SilentlyContinue
                if ($lista.Items[$script:pvIndice].ruta -eq $script:pvArchivo.ruta) {
                    if (Test-Path $local) { $script:pvLocal = $local; & $mostrar }
                    else { $aviso.Text = "No pude traer el archivo del teléfono." }
                }
            }
        })
        $pv.Add_KeyDown({
            param($o, $e)
            switch ($e.KeyCode) {
                'Escape' { $pv.Close() }
                'Left'   { & $mover -1; $e.Handled = $true }
                'Right'  { & $mover 1; $e.Handled = $true }
                'Space'  { & $marcarActual; $e.Handled = $true }
            }
        })
        $pv.Add_Shown({ & $acomodar; $relojPv.Start(); & $cargarActual })
        $pv.Add_FormClosing({
            $relojPv.Stop(); & $quitarVideo
            if ($script:pvTrabajo) { try { $script:pvTrabajo.ps.Stop(); $script:pvTrabajo.ps.Dispose(); $script:pvTrabajo.rs.Dispose() } catch {}; $script:pvTrabajo = $null }
            if ($script:pvProc -and -not $script:pvProc.HasExited) { try { $script:pvProc.Kill() } catch {} }
            if ($foto.Image) { $foto.Image.Dispose() }
            # Ir en la lista a la última que se vio.
            if ($script:pvIndice -lt $lista.Items.Count) { $lista.TopIndex = [math]::Max(0, $script:pvIndice - 1) }
        })
        [void]$pv.ShowDialog($v)
    }

    $secciones.Add_SelectedIndexChanged($cargar)
    $buscar.Add_TextChanged({ $pista.Visible = -not $buscar.Text; & $pintar })
    # Escribir con la lista o las secciones activas manda las letras al buscador.
    $aBuscar = {
        param($o, $e)
        if ([char]::IsControl($e.KeyChar)) { return }
        $buscar.Focus(); $buscar.AppendText([string]$e.KeyChar); $e.Handled = $true
    }
    $lista.Add_KeyPress($aBuscar); $secciones.Add_KeyPress($aBuscar)
    $script:ultimoClic = [datetime]::MinValue; $script:ultimoIndice = -1
    $lista.Add_MouseUp({
        param($o, $e)
        if ($e.Button -ne 'Left') { return }
        if (((Get-Date) - $script:finArrastre).TotalMilliseconds -lt 400) { return }   # el clic que soltó un arrastre
        $i = $lista.IndexFromPoint($e.Location); if ($i -lt 0) { return }
        # Clic sobre la miniatura de una foto o video (o el ícono de un audio): vista previa grande.
        $fila = $lista.GetItemRectangle($i); $lado = $(if ($script:conMinis) { $lista.ItemHeight - 16 } else { 32 })
        $ext = [IO.Path]::GetExtension($lista.Items[$i].nombre).ToLower()
        if ($e.X -ge ($fila.X + 52) -and $e.X -le ($fila.X + 52 + $lado) -and (($script:extFoto + $script:extVideo + $script:extAudio) -contains $ext)) {
            $script:ultimoIndice = -1
            & $verPrevia $i
            return
        }
        $r = $lista.Items[$i].ruta
        $doble = ($i -eq $script:ultimoIndice) -and (((Get-Date) - $script:ultimoClic).TotalMilliseconds -lt [Windows.Forms.SystemInformation]::DoubleClickTime)
        if (-not $script:marcados.Remove($r)) { [void]$script:marcados.Add($r) }
        $lista.Invalidate($lista.GetItemRectangle($i)); & $actualizar
        if ($doble) {
            # El segundo clic deshizo la marca del primero; queda como estaba y se abre el archivo.
            $script:ultimoIndice = -1
            & $abrir $lista.Items[$i]
        } else { $script:ultimoClic = Get-Date; $script:ultimoIndice = $i }
    })

    # Arrastrar filas al Explorador o al escritorio las copia ahí: las marcadas, o solo la que se arrastra.
    # Primero se bajan a una carpeta temporal con su nombre original; lo ya bajado se reutiliza.
    $script:arrastre = $null; $script:finArrastre = [datetime]::MinValue; $script:soltandoFuera = $false
    $script:arrastreRaiz = Join-Path $env:TEMP 'VerTelefono-arrastre'
    if (-not $script:preparados) { $script:preparados = @{} }
    Get-ChildItem $script:arrastreRaiz -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $lista.Add_MouseDown({ param($o, $e) $script:arrastre = $(if ($e.Button -eq 'Left') { $e.Location } else { $null }) })
    $lista.Add_MouseMove({
        param($o, $e)
        if (-not $script:arrastre -or $e.Button -ne 'Left') { return }
        $dz = [Windows.Forms.SystemInformation]::DragSize
        if ([math]::Abs($e.X - $script:arrastre.X) -lt $dz.Width -and [math]::Abs($e.Y - $script:arrastre.Y) -lt $dz.Height) { return }
        $i = $lista.IndexFromPoint($script:arrastre); $script:arrastre = $null
        if ($i -lt 0) { return }
        $a0 = $lista.Items[$i]
        $elegidos = $(if ($script:marcados.Contains($a0.ruta)) { @($script:todas | Where-Object { $script:marcados.Contains($_.ruta) }) } else { @($a0) })
        $dir = Join-Path $script:arrastreRaiz ([guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force $dir | Out-Null
        $faltan = @()
        foreach ($a in $elegidos) {
            $p = $script:preparados[$a.ruta]
            if ($p -and (Test-Path $p)) { continue }
            $local = Archivo-En-Cache $a
            if (Test-Path $local) { Copy-Item $local (Join-Path $dir $a.nombre); $script:preparados[$a.ruta] = Join-Path $dir $a.nombre }
            else { $faltan += $a }
        }
        if ($faltan) {
            $v.Cursor = 'WaitCursor'; $subAntes = $sub.Text
            $sub.Text = "Bajando $($faltan.Count) archivo(s) del teléfono para soltarlos…"; $sub.ForeColor = $C.acento; $sub.Refresh()
            & $adb -s $s pull -a @($faltan | ForEach-Object { $_.ruta }) $dir 2>&1 | Out-Null
            foreach ($a in $faltan) { $f = Join-Path $dir $a.nombre; if (Test-Path $f) { $script:preparados[$a.ruta] = $f } }
            $v.Cursor = 'Default'; $sub.Text = $subAntes; $sub.ForeColor = $C.suave
        }
        $listos = @($elegidos | ForEach-Object { $script:preparados[$_.ruta] } | Where-Object { $_ -and (Test-Path $_) })
        if (-not $listos) { $sub.Text = "No pude bajar el archivo del teléfono."; return }
        if ([Windows.Forms.Control]::MouseButtons -ne 'Left') {
            # Se soltó el botón mientras bajaba: ya está listo, el próximo arrastre es al instante.
            $sub.Text = "Listo: vuelve a arrastrarlo a la carpeta que quieras."; $sub.ForeColor = $C.acento
            return
        }
        $datos = [Windows.Forms.DataObject]::new([Windows.Forms.DataFormats]::FileDrop, [string[]]$listos)
        $script:soltandoFuera = $true
        try { [void]$lista.DoDragDrop($datos, [Windows.Forms.DragDropEffects]::Copy) } finally { $script:soltandoFuera = $false }
        $script:finArrastre = Get-Date
    })

    # Soltar archivos de la PC en esta ventana los envía a Descargas del teléfono.
    foreach ($ctl in @($v, $lista)) {
        $ctl.AllowDrop = $true
        $ctl.Add_DragEnter({ param($o, $e) if (-not $script:soltandoFuera -and $e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
        $ctl.Add_DragDrop({
            param($o, $e)
            $archivos = [string[]]$e.Data.GetData('FileDrop')
            Enviar-Archivos $archivos
            $sub.Text = "Enviando $($archivos.Count) archivo(s) a Descargas del teléfono…"; $sub.ForeColor = $C.acento
        })
    }
    $todo.Add_Click({
        if ($todo.Text -eq 'Quitar marcas') { $script:marcados.Clear() }
        else { foreach ($a in $lista.Items) { [void]$script:marcados.Add($a.ruta) } }
        $lista.Invalidate(); & $actualizar
    })
    $boton.Add_Click({
        $rutas = @($script:marcados)
        if (-not $rutas) { return }
        $script:traerDestino = Join-Path (Join-Path $env:USERPROFILE 'Downloads') 'Del teléfono'
        New-Item -ItemType Directory -Force $script:traerDestino | Out-Null
        $script:traerCuantos = $rutas.Count
        Estado "Trayendo $($rutas.Count) archivo(s)…"
        En-Fondo $adb ("-s $s pull -a " + (Comillas $rutas) + ' "' + $script:traerDestino + '"') {
            Start-Process explorer.exe $script:traerDestino
            Estado "$script:traerCuantos archivo(s) en Descargas"
        }
        $v.Close()
    })

    $v.Controls.AddRange(@($titulo, $sub, $cajaBuscar, $secciones, $lista, $vacio, $todo, $contador, $boton))
    $vacio.BringToFront()
    # Colocar el pie según el alto real de la ventana (con la escala de pantalla de Windows).
    $v.Add_Load({
        $alto = $v.ClientSize.Height; $ancho = $v.ClientSize.Width
        $boton.Location = New-Object Drawing.Point(($ancho - $boton.Width - 24), ($alto - $boton.Height - 16))
        $pieY = $boton.Top + [int](($boton.Height - $todo.Height) / 2)
        $todo.Top = $pieY; $contador.Top = $pieY + 1
        $lista.Height = $boton.Top - $lista.Top - 14
        $lista.Width = $ancho - $lista.Left - 24
        $secciones.Height = $lista.Height
        $cajaBuscar.Left = $ancho - $cajaBuscar.Width - 24
        $vacio.Width = $lista.Width - 2
    })
    [Ventanas]::SinParpadeo($v); [Ventanas]::SinParpadeo($lista)
    $v.Add_Shown({ $v.Refresh(); $relojTraer.Start(); $secciones.SelectedIndex = 0; $lista.Focus() })
    $v.Add_FormClosed({
        $relojTraer.Stop()
        foreach ($p in @($script:cargaProc, $script:copiaProc)) { if ($p -and -not $p.HasExited) { try { $p.Kill() } catch {} } }
        foreach ($b in $script:minis.Values) { if ($b) { $b.Dispose() } }
    })
    [void]$v.ShowDialog($form)
}


# ---------- 3. La barra ----------
$form = New-Object Windows.Forms.Form
$form.FormBorderStyle = 'None'; $form.ShowInTaskbar = $false; $form.Text = 'Barra del telefono'
$form.ControlBox = $false; $form.MinimizeBox = $false; $form.MaximizeBox = $false   # sin esto Windows impone un ancho mínimo
$form.BackColor = $C.fondo; $form.Size = New-Object Drawing.Size(78, 360); $form.StartPosition = 'Manual'
$form.Location = New-Object Drawing.Point(-2000, -2000)
$tip = New-Object Windows.Forms.ToolTip

function Nuevo-Boton([char]$icono, [string]$texto, [int]$y, [string]$ayuda, [scriptblock]$accion) {
    $b = New-Object Windows.Forms.Button
    $b.Location = New-Object Drawing.Point(6, $y); $b.Size = New-Object Drawing.Size(66, 66)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.BackColor = $C.boton; $b.Cursor = 'Hand'
    $b.FlatAppearance.MouseOverBackColor = $C.encima; $b.FlatAppearance.MouseDownBackColor = $C.acento
    $b.Tag = @{ icono = $icono; texto = $texto }
    $b.Add_Paint({
        param($o, $e)
        $g = $e.Graphics; $g.TextRenderingHint = 'AntiAliasGridFit'
        $centro = New-Object Drawing.StringFormat; $centro.Alignment = 'Center'
        $blanco = New-Object Drawing.SolidBrush($C.texto)
        $g.DrawString([string]$o.Tag.icono, $letraIcono, $blanco, (New-Object Drawing.RectangleF(0, 10, $o.Width, 28)), $centro)
        $g.DrawString($o.Tag.texto, $letra, $blanco, (New-Object Drawing.RectangleF(0, 41, $o.Width, 20)), $centro)
        $blanco.Dispose(); $centro.Dispose()
    })
    $b.Add_Click($accion); $tip.SetToolTip($b, $ayuda); $form.Controls.Add($b)
    return $b
}
[void](Nuevo-Boton ([char]0xE722) 'Captura' 6   'Copia la pantalla del teléfono (pega con Ctrl+V)' { Hacer-Captura })
$btnGrabar = Nuevo-Boton ([char]0xE7C8) 'Grabar' 78 'Graba la pantalla en video; pulsa otra vez para detener' { Alternar-Grabacion }
[void](Nuevo-Boton ([char]0xE898) 'Enviar' 150 'Envía archivos de la PC a Descargas del teléfono (o arrástralos aquí)' { Enviar-Archivos })
[void](Nuevo-Boton ([char]0xE896) 'Traer' 222 'Trae archivos del teléfono a Descargas de la PC' { Traer-Archivos })
$estado = New-Object Windows.Forms.Label
$estado.ForeColor = $C.suave; $estado.Font = New-Object Drawing.Font("Segoe UI", 7.5)
$estado.Location = '4,296'; $estado.Size = New-Object Drawing.Size(70, 60); $estado.TextAlign = 'TopCenter'; $estado.Text = "Listo"
$form.Controls.Add($estado)

# Arrastrar archivos sobre la barra los envía.
$form.AllowDrop = $true
foreach ($ctl in @($form) + @($form.Controls)) {
    $ctl.AllowDrop = $true
    # (no si es un arrastre que sale de «Traer»: eso devolvería los archivos al teléfono)
    $ctl.Add_DragEnter({ param($o, $e) if (-not $script:soltandoFuera -and $e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
    $ctl.Add_DragDrop({ param($o, $e) Enviar-Archivos ([string[]]$e.Data.GetData('FileDrop')) })
}

# Revisa las tareas en segundo plano y si la ventana del teléfono se cerró.
$reloj = New-Object Windows.Forms.Timer
$reloj.Interval = 200
$reloj.Add_Tick({
    for ($i = $script:pendientes.Count - 1; $i -ge 0; $i--) {
        $t = $script:pendientes[$i]
        if ($t.p.HasExited) { $script:pendientes.RemoveAt($i); & $t.fin }
    }
    if ($script:grabador) {
        if ($script:grabador.HasExited) { Grabacion-Terminada }
        elseif ($script:parando -and ((Get-Date) - $script:parando).TotalSeconds -gt 10) { $script:grabador.Kill() }
    }
    if ($visor.HasExited) {
        if ($script:grabador -and -not $script:grabador.HasExited -and -not $script:parando) { Alternar-Grabacion; return }
        if (-not $script:grabador) { $reloj.Stop(); [Ventanas]::Soltar(); $form.Close() }
    }
})
# Cada 2,5 s mira la carpeta «A la PC» del teléfono.
$relojAlPc = New-Object Windows.Forms.Timer
$relojAlPc.Interval = 2500
$relojAlPc.Add_Tick({ Revisar-AlPc })
$form.Add_FormClosed({ $relojAlPc.Stop(); $aviso.Dispose() })
$form.Add_Shown({ [Ventanas]::Seguir($hwnd, [uint32]$visor.Id, $form, 78, 360); $reloj.Start(); $relojAlPc.Start() })
[Windows.Forms.Application]::Run($form)
