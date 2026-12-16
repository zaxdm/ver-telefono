// Instalador de «Ver teléfono» en un solo .exe.
// Lleva dentro paquete.zip (scripts + scrcpy), lo descomprime en una carpeta temporal,
// ejecuta instalar.ps1 (que copia a %LOCALAPPDATA%\VerTelefono y crea los accesos) y limpia.
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Ver teléfono")]
[assembly: AssemblyProduct("Ver teléfono")]
[assembly: AssemblyDescription("Instalador de Ver teléfono (scrcpy con barra de botones)")]
[assembly: AssemblyVersion("1.2.0.0")]
[assembly: AssemblyFileVersion("1.2.0.0")]

static class Instalador
{
    [STAThread]
    static int Main()
    {
        string temp = Path.Combine(Path.GetTempPath(), "VerTelefono-instalador-" + Guid.NewGuid().ToString("N"));
        try
        {
            Directory.CreateDirectory(temp);
            string zip = Path.Combine(temp, "paquete.zip");
            using (Stream recurso = Assembly.GetExecutingAssembly().GetManifestResourceStream("paquete.zip"))
            {
                if (recurso == null) throw new Exception("El instalador está incompleto (falta paquete.zip).");
                using (FileStream f = File.Create(zip)) recurso.CopyTo(f);
            }
            string carpeta = Path.Combine(temp, "VerTelefono");
            ZipFile.ExtractToDirectory(zip, carpeta);

            string ps1 = Path.Combine(carpeta, "instalar.ps1");
            ProcessStartInfo psi = new ProcessStartInfo("powershell.exe",
                "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ps1 + "\"");
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = carpeta;
            using (Process p = Process.Start(psi))
            {
                p.WaitForExit();
                if (p.ExitCode != 0)
                    throw new Exception("La instalación terminó con error (código " + p.ExitCode + ").");
            }
            return 0;
        }
        catch (Exception e)
        {
            MessageBox.Show("No se pudo instalar «Ver teléfono».\n\n" + e.Message, "Ver teléfono",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            try { Directory.Delete(temp, true); } catch { }
        }
    }
}
