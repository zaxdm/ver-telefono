VER TELÉFONO EN LA COMPUTADORA

Instalar con el .exe (lo más fácil):
  1. Doble clic en VerTelefono-Instalador.exe.
  2. Si Windows muestra «Windows protegió su PC», pulsa «Más información» y luego
     «Ejecutar de todas formas» (el instalador no está firmado).
  3. Al terminar sale «Listo» y ya tienes «Ver teléfono» en el escritorio.
  (Para armar el .exe: powershell -ExecutionPolicy Bypass -File instalador\construir.ps1)

Instalar o actualizar con el .zip (una sola vez por versión):
  1. Descomprime este .zip.
  2. Doble clic en INSTALAR.bat.
  3. Aparece «Ver teléfono» en el escritorio y en el menú Inicio,
     y «Enviar a → Teléfono» en el clic derecho de los archivos.

Usar:
  - Doble clic en «Ver teléfono»: se abre la pantalla del teléfono con una barra al costado.
  - Sin cable: el teléfono con el Wi-Fi encendido y en la misma red que la laptop,
    o la laptop conectada al punto de acceso del teléfono.
  - Con cable: también funciona.
  - La primera vez, en el teléfono sale «¿Permitir depuración?»: marca «Permitir siempre» y acepta.

La barra:
  - Captura: copia la pantalla del teléfono (pega con Ctrl+V); copia en Imágenes\Capturas del teléfono.
  - Grabar: graba la pantalla en video con sonido; pulsa otra vez para detener (Videos\Grabaciones del teléfono).
  - Enviar: elige archivos de la PC y van a Descargas del teléfono.
    Más rápido: arrastra los archivos a la pantalla del teléfono, a la barra o a la ventana «Traer».
  - Traer: elige archivos del teléfono (Descargas, Cámara, Capturas, WhatsApp, audios de WhatsApp,
    grabadora y llamadas, música) y van a Descargas\Del teléfono.
    Más rápido: arrastra una fila (o las marcadas) al escritorio o a cualquier carpeta.
    Clic en la foto, video o ícono del audio = vista previa / se escucha. Clic en el nombre = marcar.
  - Carpeta «A la PC» (sin abrir nada): en el teléfono, mueve, copia o comparte archivos a la carpeta
    «A la PC» del almacenamiento interno. Mientras «Ver teléfono» está abierto llegan solos a
    Descargas\Del teléfono (sale un aviso; clic en él para verlos). En el teléfono pasan a «A la PC\Ya en la PC».
    Arrastrar desde la pantalla del teléfono hacia la PC no se puede: Android no lo permite.

Si reiniciaste el teléfono:
  Conéctalo una vez por cable y abre «Ver teléfono». Eso vuelve a activar la conexión
  por red; desde ahí funciona sin cable hasta el próximo reinicio.

Teléfonos HONOR (para usarlo sin cable):
  En el teléfono, Opciones de desarrollador → activar «Permitir depuración ADB en modo Solo carga».
  Sin eso, al desenchufar el cable el teléfono apaga la conexión por red.
