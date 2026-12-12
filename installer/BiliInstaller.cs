using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using Microsoft.Win32;
using Path = System.IO.Path;

namespace BiliBiliSetup
{
    public static partial class Program
    {
        public const string AppDisplayName = "\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF"; // 哔哩哔哩桌面端
        public const string AppEnName = "BiliBili Desktop";
        public const string AppPublisher = "BiliBili Windows Desktop";
        public const string MainExeName = "bili_windows.exe";
        public const string UninstallExeName = "Uninstall.exe";
        public const string IconFileName = "bili_setup.ico";
        public const string UninstallRegKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\BiliBiliDesktop";
        public const string RunRegKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        public const string RunRegValue = "BiliBiliDesktop";

        [STAThread]
        public static int Main(string[] args)
        {
            bool silent = false;
            bool uninstallMode = false;
            bool launchAfter = true;
            string customDir = null;
            string previewStage = null;
            string capturePath = null;

#if UNINSTALLER_ONLY
            if (args.Length == 3 && args[0] == "/finish-cleanup")
                return InstallEngine.FinishCleanup(args[1], args[2]);
            uninstallMode = true;
#endif

            if (args != null)
            {
                for (int i = 0; i < args.Length; i++)
                {
                    string a = args[i] ?? "";
                    if (string.Equals(a, "/S", StringComparison.OrdinalIgnoreCase) ||
                        string.Equals(a, "--silent", StringComparison.OrdinalIgnoreCase))
                    {
                        silent = true;
                    }
                    else if (string.Equals(a, "/uninstall", StringComparison.OrdinalIgnoreCase) ||
                             string.Equals(a, "--uninstall", StringComparison.OrdinalIgnoreCase))
                    {
                        uninstallMode = true;
                    }
                    else if (a.StartsWith("/D=", StringComparison.OrdinalIgnoreCase))
                    {
                        customDir = a.Substring(3).Trim('"');
                    }
                    else if (a.StartsWith("/launch=", StringComparison.OrdinalIgnoreCase))
                    {
                        launchAfter = a.Substring(8) != "0";
                    }
                    else if (a.StartsWith("/preview=", StringComparison.OrdinalIgnoreCase))
                    {
                        previewStage = a.Substring(9).Trim().ToLowerInvariant();
                    }
                    else if (a.StartsWith("/capture=", StringComparison.OrdinalIgnoreCase))
                    {
                        capturePath = a.Substring(9).Trim('"');
                    }
                }
            }

            if (silent)
            {
                try
                {
                    if (uninstallMode)
                    {
                        string dir = customDir;
                        if (string.IsNullOrEmpty(dir))
                        {
                            dir = InstallEngine.ResolveInstalledDir();
                        }
                        InstallEngine.PerformUninstall(dir, false, null);
                        return 0;
                    }
                    else
                    {
                        string dir = string.IsNullOrEmpty(customDir)
                            ? InstallEngine.ResolveInstalledDir()
                            : customDir;
                        InstallEngine.PerformInstall(dir, true, true, false, null);
                        if (launchAfter)
                        {
                            InstallEngine.LaunchMainApp(dir);
                        }
                        return 0;
                    }
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine(ex.ToString());
                    return 1;
                }
            }

            var app = new Application();
            app.ShutdownMode = ShutdownMode.OnMainWindowClose;
            var window = new SetupWindow(uninstallMode, customDir, previewStage, capturePath);
            app.Run(window);
            return 0;
        }
    }

    public static class InstallEngine
    {
        public static string GetDefaultInstallDir()
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return System.IO.Path.Combine(localAppData, "Programs", "BiliBili Desktop");
        }

        private static bool SamePath(string a, string b)
        {
            return string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
        }

        private static void RejectLinks(string path)
        {
            for (string part = path; !string.IsNullOrEmpty(part); part = Path.GetDirectoryName(part))
            {
                try
                {
                    if ((File.GetAttributes(part) & FileAttributes.ReparsePoint) != 0)
                        throw new InvalidOperationException("安装目录不能包含符号链接或目录联接。");
                }
                catch (FileNotFoundException) { }
                catch (DirectoryNotFoundException) { }
            }
        }

        private static string CheckRoot(string path)
        {
            if (string.IsNullOrWhiteSpace(path) || path.Length < 4 ||
                !char.IsLetter(path[0]) || path[1] != ':' || path[2] != '\\' ||
                path.IndexOf(':', 2) >= 0)
                throw new InvalidOperationException("请选择本地磁盘上的独立文件夹。");
            string root = Path.GetFullPath(path).TrimEnd('\\');
            if (root.Length <= 3 || !SamePath(root, path.TrimEnd('\\')))
                throw new InvalidOperationException("请选择独立的安装目录，不能直接使用磁盘根目录。");
            RejectLinks(root);
            return root;
        }

        private static string CheckedFile(string root, string relative)
        {
            if (Path.IsPathRooted(relative) || relative.Contains(":"))
                throw new InvalidDataException("非法安装文件路径。");
            string path = Path.GetFullPath(Path.Combine(root, relative));
            if (!SamePath(path, root + "\\" + relative))
                throw new InvalidDataException("非法安装文件路径。");
            RejectLinks(path);
            return path;
        }

        private static HashSet<string> InstalledFiles()
        {
            var files = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            using (var reader = new StreamReader(OpenEmbeddedResource("InstalledFiles.txt")))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                    if (line.Length > 0) files.Add(line);
            }
            if (!files.Contains(Program.MainExeName) || !files.Contains(Program.UninstallExeName))
                throw new InvalidDataException("安装文件清单不完整。");
            return files;
        }

        private static string RegisteredDir()
        {
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(Program.UninstallRegKey))
                {
                    if (key != null)
                    {
                        object loc = key.GetValue("InstallLocation");
                        if (loc != null && !string.IsNullOrEmpty(loc.ToString()))
                        {
                            return CheckRoot(loc.ToString());
                        }
                    }
                }
            }
            catch { }
            return null;
        }

        private static bool ExistingInstallation(string dir)
        {
            return dir != null && SamePath(dir, RegisteredDir()) &&
                File.Exists(CheckedFile(dir, Program.MainExeName)) &&
                File.Exists(CheckedFile(dir, "flutter_windows.dll")) &&
                File.Exists(CheckedFile(dir, Program.UninstallExeName));
        }

        public static string ResolveInstalledDir()
        {
#if UNINSTALLER_ONLY
            return Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
#else
            string dir = RegisteredDir();
            return ExistingInstallation(dir) ? dir : GetDefaultInstallDir();
#endif
        }

        public static string GetStartMenuFolder()
        {
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            return System.IO.Path.Combine(programs, Program.AppDisplayName);
        }

        public static string GetDesktopShortcutPath()
        {
            string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            return System.IO.Path.Combine(desktop, Program.AppDisplayName + ".lnk");
        }

        public static void StopRunningApp(string targetDir)
        {
            try
            {
                Process[] procs = Process.GetProcessesByName("bili_windows");
                for (int i = 0; i < procs.Length; i++)
                {
                    try
                    {
                        if (!SamePath(procs[i].MainModule.FileName, Path.Combine(targetDir, Program.MainExeName)))
                            continue;
                        procs[i].CloseMainWindow();
                        if (!procs[i].WaitForExit(1800))
                        {
                            procs[i].Kill();
                            procs[i].WaitForExit(1500);
                        }
                    }
                    catch { }
                    finally
                    {
                        procs[i].Dispose();
                    }
                }
            }
            catch { }
        }

        public static Stream OpenEmbeddedResource(string resourceName)
        {
            Assembly asm = Assembly.GetExecutingAssembly();
            Stream s = asm.GetManifestResourceStream(resourceName);
            if (s != null) return s;
            string[] names = asm.GetManifestResourceNames();
            for (int i = 0; i < names.Length; i++)
            {
                if (names[i].EndsWith(resourceName, StringComparison.OrdinalIgnoreCase))
                {
                    return asm.GetManifestResourceStream(names[i]);
                }
            }
            return null;
        }

        public static BitmapImage LoadEmbeddedImage(string resourceName)
        {
            using (Stream s = OpenEmbeddedResource(resourceName))
            {
                if (s == null) return null;
                var ms = new MemoryStream();
                s.CopyTo(ms);
                ms.Position = 0;
                var bmp = new BitmapImage();
                bmp.BeginInit();
                bmp.CacheOption = BitmapCacheOption.OnLoad;
                bmp.StreamSource = ms;
                bmp.EndInit();
                bmp.Freeze();
                return bmp;
            }
        }

        // WScript.Shell saves .lnk paths using the current ANSI code page on
        // some Windows installations. Use the Unicode Shell Link interface for
        // both the Chinese shortcut names and the user's installation path.
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        private class ShellLink { }

        [ComImport, Guid("000214F9-0000-0000-C000-000000000046")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder path, int length, IntPtr findData, uint flags);
            void GetIDList(out IntPtr idList);
            void SetIDList(IntPtr idList);
            void GetDescription(IntPtr text, int length);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetWorkingDirectory(IntPtr path, int length);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string path);
            void GetArguments(IntPtr text, int length);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetHotkey(out short hotkey);
            void SetHotkey(short hotkey);
            void GetShowCmd(out int command);
            void SetShowCmd(int command);
            void GetIconLocation(IntPtr path, int length, out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path, int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path, uint reserved);
            void Resolve(IntPtr owner, uint flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
        }

        public static void CreateShortcut(string shortcutPath, string targetPath, string arguments, string workingDir, string iconPath, string description)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(shortcutPath));
            IShellLinkW link = (IShellLinkW)new ShellLink();
            try
            {
                link.SetPath(targetPath);
                link.SetArguments(arguments ?? "");
                link.SetWorkingDirectory(workingDir);
                link.SetDescription(description ?? "");
                if (!string.IsNullOrEmpty(iconPath) && File.Exists(iconPath))
                    link.SetIconLocation(iconPath, 0);
                ((System.Runtime.InteropServices.ComTypes.IPersistFile)link).Save(shortcutPath, true);
            }
            finally { Marshal.FinalReleaseComObject(link); }
        }

        public static void PerformInstall(
            string targetDir,
            bool createDesktopShortcut,
            bool createStartMenu,
            bool autoStart,
            Action<double, string, string> onProgress)
        {
            if (onProgress != null) onProgress(3, "\u6B63\u5728\u68C0\u67E5\u8FD0\u884C\u73AF\u5883...", "");
            targetDir = CheckRoot(targetDir);
            if (Directory.Exists(targetDir) && !ExistingInstallation(targetDir) &&
                Directory.GetFileSystemEntries(targetDir).Length != 0)
                throw new InvalidOperationException("该目录已有其他文件，请选择空文件夹或原安装目录。");
            var files = InstalledFiles();
            foreach (string file in files) CheckedFile(targetDir, file);
            StopRunningApp(targetDir);
            Directory.CreateDirectory(targetDir);

            using (Stream payloadStream = OpenEmbeddedResource("payload.zip"))
            {
                if (payloadStream == null)
                {
                    throw new InvalidOperationException("\u5B89\u88C5\u5305\u5185\u5D4C\u6570\u636E\u7F3A\u5931 (payload.zip)");
                }
                using (var archive = new ZipArchive(payloadStream, ZipArchiveMode.Read))
                {
                    int total = archive.Entries.Count;
                    int done = 0;
                    for (int i = 0; i < total; i++)
                    {
                        ZipArchiveEntry entry = archive.Entries[i];
                        string rel = entry.FullName.Replace('/', '\\');
                        if (string.IsNullOrEmpty(rel)) continue;
                        if (rel.EndsWith("\\")) continue;
                        if (!files.Remove(rel)) throw new InvalidDataException("安装文件与清单不符。");
                        string fullDest = CheckedFile(targetDir, rel);
                        {
                            string dirName = System.IO.Path.GetDirectoryName(fullDest);
                            if (!string.IsNullOrEmpty(dirName)) Directory.CreateDirectory(dirName);
                            string temp = fullDest + "." + Guid.NewGuid().ToString("N") + ".tmp";
                            try
                            {
                                using (Stream src = entry.Open())
                                using (FileStream dst = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                                    src.CopyTo(dst);
                                if (File.Exists(fullDest)) File.Replace(temp, fullDest, null);
                                else File.Move(temp, fullDest);
                            }
                            finally { if (File.Exists(temp)) File.Delete(temp); }
                        }

                        done++;
                        double pct = 6.0 + (done * 78.0 / Math.Max(1, total));
                        if (onProgress != null)
                        {
                            onProgress(
                                pct,
                                string.Format("\u6B63\u5728\u89E3\u538B\u6838\u5FC3\u7EC4\u4EF6 ({0}/{1})...", done, total),
                                entry.Name
                            );
                        }
                    }
                }
            }

            if (files.Count != 0) throw new InvalidDataException("安装文件不完整。");
            string mainExe = System.IO.Path.Combine(targetDir, Program.MainExeName);
            string uninstExe = System.IO.Path.Combine(targetDir, Program.UninstallExeName);
            string icoPath = System.IO.Path.Combine(targetDir, Program.IconFileName);
            if (!File.Exists(icoPath)) icoPath = mainExe;

            if (onProgress != null) onProgress(88, "\u6B63\u5728\u521B\u5EFA\u5FEB\u6377\u65B9\u5F0F...", Program.AppDisplayName + ".lnk");
            if (createDesktopShortcut)
            {
                CreateShortcut(
                    GetDesktopShortcutPath(),
                    mainExe,
                    "",
                    targetDir,
                    icoPath,
                    Program.AppDisplayName
                );
            }
            if (createStartMenu)
            {
                string smFolder = GetStartMenuFolder();
                Directory.CreateDirectory(smFolder);
                CreateShortcut(
                    System.IO.Path.Combine(smFolder, Program.AppDisplayName + ".lnk"),
                    mainExe,
                    "",
                    targetDir,
                    icoPath,
                    Program.AppDisplayName
                );
                if (File.Exists(uninstExe))
                {
                    CreateShortcut(
                        System.IO.Path.Combine(smFolder, "\u5378\u8F7D " + Program.AppDisplayName + ".lnk"),
                        uninstExe,
                        "/uninstall",
                        targetDir,
                        icoPath,
                        "\u5378\u8F7D " + Program.AppDisplayName
                    );
                }
            }

            if (onProgress != null) onProgress(95, "\u6B63\u5728\u6CE8\u518C Windows \u5E94\u7528\u4E0E\u5378\u8F7D\u4FE1\u606F...", "HKCU\\...\\Uninstall");
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Program.UninstallRegKey))
            {
                if (key != null)
                {
                    key.SetValue("DisplayName", Program.AppDisplayName, RegistryValueKind.String);
                    key.SetValue("DisplayVersion", Program.AppVersion, RegistryValueKind.String);
                    key.SetValue("Publisher", Program.AppPublisher, RegistryValueKind.String);
                    key.SetValue("InstallLocation", targetDir, RegistryValueKind.String);
                    key.SetValue("DisplayIcon", icoPath + ",0", RegistryValueKind.String);
                    key.SetValue("UninstallString", "\"" + uninstExe + "\" /uninstall", RegistryValueKind.String);
                    key.SetValue("QuietUninstallString", "\"" + uninstExe + "\" /uninstall /S", RegistryValueKind.String);
                    key.SetValue("EstimatedSize", (int)Program.EstimatedInstallKB, RegistryValueKind.DWord);
                    key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                    key.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"), RegistryValueKind.String);
                }
            }

            try
            {
                using (RegistryKey runKey = Registry.CurrentUser.CreateSubKey(Program.RunRegKey))
                {
                    if (runKey != null)
                    {
                        if (autoStart)
                        {
                            runKey.SetValue(Program.RunRegValue, "\"" + mainExe + "\"", RegistryValueKind.String);
                        }
                        else if (runKey.GetValue(Program.RunRegValue) != null)
                        {
                            runKey.DeleteValue(Program.RunRegValue, false);
                        }
                    }
                }
            }
            catch { }

            if (onProgress != null) onProgress(100, "\u5B89\u88C5\u5B8C\u6210\uFF01", "");
        }

        private static void DeleteEmpty(string dir)
        {
            try
            {
                RejectLinks(dir);
                Directory.Delete(dir, false);
            }
            catch (IOException) { } // Missing or still contains user files.
            catch (UnauthorizedAccessException) { }
        }

        private static void DeleteShortcut(string path, string expectedTarget)
        {
            IShellLinkW link = null;
            try
            {
                if (!File.Exists(path)) return;
                RejectLinks(path);
                link = (IShellLinkW)new ShellLink();
                ((System.Runtime.InteropServices.ComTypes.IPersistFile)link).Load(path, 0);
                var target = new System.Text.StringBuilder(32768);
                link.GetPath(target, target.Capacity, IntPtr.Zero, 4); // SLGP_RAWPATH, never resolve or launch.
                if (SamePath(target.ToString(), expectedTarget)) File.Delete(path);
            }
            catch (COMException) { } // Leave damaged or foreign shortcuts alone.
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (InvalidOperationException) { } // Linked or redirected folder.
            finally
            {
                if (link != null) Marshal.FinalReleaseComObject(link);
            }
        }

        public static void PerformUninstall(
            string targetDir,
            bool removeUserCache,
            Action<double, string, string> onProgress)
        {
            targetDir = CheckRoot(targetDir);
            string uninstaller = CheckedFile(targetDir, Program.UninstallExeName);
            string mainExe = CheckedFile(targetDir, Program.MainExeName);
            string self = Assembly.GetExecutingAssembly().Location;
            if (!SamePath(targetDir, RegisteredDir()) || !File.Exists(uninstaller) ||
                FileVersionInfo.GetVersionInfo(uninstaller).ProductVersion != Program.AppVersion)
                throw new InvalidOperationException("此目录没有对应版本的安装记录，请从 Windows 应用列表卸载。");
#if UNINSTALLER_ONLY
            if (!SamePath(self, uninstaller))
                throw new InvalidOperationException("请从原安装目录卸载。");
#endif
            var files = InstalledFiles();
            var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            // Validate the entire embedded manifest before modifying anything.
            foreach (string file in files)
            {
                string path = CheckedFile(targetDir, file);
                for (string dir = Path.GetDirectoryName(path); !SamePath(dir, targetDir); dir = Path.GetDirectoryName(dir))
                    folders.Add(dir);
            }
            if (onProgress != null) onProgress(12, "正在关闭客户端…", Program.MainExeName);
            StopRunningApp(targetDir);
            if (onProgress != null) onProgress(35, "正在移除程序文件…", targetDir);
            foreach (string file in files)
            {
                string path = CheckedFile(targetDir, file);
                if (!SamePath(path, uninstaller) && File.Exists(path)) File.Delete(path);
            }
            var ordered = new List<string>(folders);
            ordered.Sort((a, b) => b.Length.CompareTo(a.Length));
            foreach (string dir in ordered) DeleteEmpty(dir);

            if (onProgress != null) onProgress(80, "正在清理快捷方式…", "");
            DeleteShortcut(GetDesktopShortcutPath(), mainExe);
            string sm = GetStartMenuFolder();
            DeleteShortcut(Path.Combine(sm, Program.AppDisplayName + ".lnk"), mainExe);
            DeleteShortcut(Path.Combine(sm, "卸载 " + Program.AppDisplayName + ".lnk"), uninstaller);
            DeleteEmpty(sm);

            if (removeUserCache)
            {
                try
                {
                    string cache = Path.Combine(Path.GetTempPath(), "bili_img_cache_v2");
                    RejectLinks(cache);
                    foreach (string file in Directory.EnumerateFiles(cache))
                    {
                        if (!System.Text.RegularExpressions.Regex.IsMatch(Path.GetFileName(file), @"^[a-f0-9]{32}\.img(?:\.\d+\.tmp)?$")) continue;
                        RejectLinks(file);
                        File.Delete(file);
                    }
                    DeleteEmpty(cache);
                }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }

            if (SamePath(self, uninstaller)) ScheduleSelfCleanup(targetDir);
            else File.Delete(uninstaller);

            if (SamePath(targetDir, RegisteredDir()))
            {
                using (RegistryKey run = Registry.CurrentUser.OpenSubKey(Program.RunRegKey, true))
                {
                    if (run != null && SamePath(run.GetValue(Program.RunRegValue) as string, "\"" + mainExe + "\""))
                        run.DeleteValue(Program.RunRegValue, false);
                }
                Registry.CurrentUser.DeleteSubKey(Program.UninstallRegKey, false);
            }
            if (!SamePath(self, uninstaller)) DeleteEmpty(targetDir);
            if (onProgress != null) onProgress(100, "卸载完成", "");
        }

        private static void ScheduleSelfCleanup(string targetDir)
        {
            string temp = Path.Combine(Path.GetTempPath(), "BiliCleanup-" + Guid.NewGuid().ToString("N") + ".exe");
            File.Copy(Assembly.GetExecutingAssembly().Location, temp);
            string encoded = Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(targetDir));
            var info = new ProcessStartInfo(temp, "/finish-cleanup " + Process.GetCurrentProcess().Id + " " + encoded);
            info.UseShellExecute = false;
            info.CreateNoWindow = true;
            info.WorkingDirectory = Path.GetTempPath();
            using (Process helper = Process.Start(info))
            {
                if (helper == null) throw new IOException("无法启动卸载清理程序。");
            }
        }

        private static string Checksum(string file)
        {
            using (var hash = System.Security.Cryptography.SHA256.Create())
            using (var stream = File.OpenRead(file))
                return Convert.ToBase64String(hash.ComputeHash(stream));
        }

        public static int FinishCleanup(string pid, string encoded)
        {
            try
            {
                string dir = CheckRoot(System.Text.Encoding.UTF8.GetString(Convert.FromBase64String(encoded)));
                string self = Assembly.GetExecutingAssembly().Location;
                if (!SamePath(Path.GetDirectoryName(self), Path.GetTempPath().TrimEnd('\\')) ||
                    !Path.GetFileName(self).StartsWith("BiliCleanup-", StringComparison.Ordinal)) return 1;
                try
                {
                    using (Process parent = Process.GetProcessById(int.Parse(pid)))
                        if (!parent.WaitForExit(3600000)) return 1;
                }
                catch (ArgumentException) { } // The uninstaller has already exited.
                string path = CheckedFile(dir, Program.UninstallExeName);
                if (SamePath(dir, RegisteredDir()) || Checksum(self) != Checksum(path)) return 1;
                File.Delete(path);
                DeleteEmpty(dir);
                return 0;
            }
            catch { return 1; }
        }

        public static void LaunchMainApp(string targetDir)
        {
            string exe = System.IO.Path.Combine(targetDir, Program.MainExeName);
            if (!File.Exists(exe)) return;
            var psi = new ProcessStartInfo();
            psi.FileName = exe;
            psi.WorkingDirectory = targetDir;
            psi.UseShellExecute = true;
            Process.Start(psi);
        }

        public static string FormatDiskSpaceInfo(string path)
        {
            string estimate = string.Format("所需空间：约 {0:0.0} MB", Program.EstimatedInstallKB / 1024.0);
            try
            {
                string root = System.IO.Path.GetPathRoot(System.IO.Path.GetFullPath(path));
                if (!string.IsNullOrEmpty(root))
                {
                    var di = new DriveInfo(root);
                    double freeGB = di.AvailableFreeSpace / (1024.0 * 1024.0 * 1024.0);
                    return estimate + string.Format("  ·  当前磁盘可用：{0:0.1} GB", freeGB);
                }
            }
            catch { }
            return estimate;
        }
    }

    public class SetupWindow : Window
    {
        private static readonly Color BiliPink = Color.FromRgb(0xFF, 0x66, 0x99);
        private static readonly Color BiliPinkDeep = Color.FromRgb(0xFB, 0x72, 0x99);
        private static readonly Color BiliBlue = Color.FromRgb(0x00, 0xAE, 0xEC);
        private static readonly Color TextPrimary = Color.FromRgb(0x18, 0x19, 0x1C);
        private static readonly Color TextSecondary = Color.FromRgb(0x61, 0x66, 0x6D);
        private static readonly Color BorderLight = Color.FromRgb(0xE3, 0xE5, 0xE7);

        private readonly bool _uninstallMode;
        private readonly string _previewStage;
        private readonly string _capturePath;

        private Image _heroWelcomeImg;
        private Image _heroInstallImg;
        private TextBlock _heroTitle;
        private TextBlock _heroSubtitle;
        private WrapPanel _heroBadges;
        private Border _danmakuTickerPill;
        private TextBlock _danmakuTickerText;
        private Canvas _confettiCanvas;

        private Grid _stageContainer;
        private StackPanel _welcomePanel;
        private Border _customDrawer;
        private TextBox _pathBox;
        private TextBlock _diskSpaceText;
        private CheckBox _cbAgree;
        private CheckBox _cbDesktop;
        private CheckBox _cbStartMenu;
        private CheckBox _cbAutoStart;
        private Button _btnInstallNow;
        private TextBlock _txtCustomToggle;
        private bool _customExpanded = false;

        private StackPanel _installingPanel;
        private TextBlock _txtProgressStatus;
        private TextBlock _txtProgressPercent;
        private TextBlock _txtProgressFile;
        private Border _progressFill;
        private Canvas _progressTrackCanvas;
        private Canvas _ridingTvMascot;

        private StackPanel _completePanel;
        private TextBlock _txtCompletePath;

        private StackPanel _uninstallPanel;
        private TextBlock _txtUninstallPath;
        private CheckBox _cbCleanCache;
        private Button _btnConfirmUninstall;
        private bool _uninstallFinished = false;

        private Border _licenseOverlay;
        private bool _isBusy = false;
        private string _activeDir;

        private DispatcherTimer _danmakuTimer;
        private int _danmakuIdx = 0;
        private static readonly string[] FunDanmakus = new string[]
        {
            "\u6B63\u5728\u88C5\u586B 60fps \u9632\u78B0\u649E\u5F39\u5E55\u5F15\u64CE...",
            "22 \u5A18\u6B63\u5728\u64E6\u62ED 4K HDR \u8D85\u6E05\u5C4F\u5E55...",
            "33 \u5A18\u6B63\u5728\u6821\u51C6\u9AD8\u80FD\u8FDB\u5EA6\u6761\u4E0E\u5FEB\u6377\u952E...",
            "\u5C0F\u7535\u89C6\u6B63\u5728\u642C\u8FD0\u89C6\u9891\u89E3\u7801\u5668 libmpv...",
            "\u9A6C\u4E0A\u5C31\u53EF\u4EE5\u4E00\u952E\u4E09\u8FDE\u5E72\u676F\u5566 ( \u309C- \u309C)\u3064\u30ED"
        };

        public SetupWindow(bool uninstallMode, string customDir, string previewStage, string capturePath)
        {
            _uninstallMode = uninstallMode;
            _previewStage = previewStage;
            _capturePath = capturePath;
            _activeDir = !string.IsNullOrEmpty(customDir)
                ? customDir
                : InstallEngine.ResolveInstalledDir();

            Title = uninstallMode
                ? ("\u5378\u8F7D " + Program.AppDisplayName)
                : (Program.AppDisplayName + " \u5B89\u88C5\u7A0B\u5E8F");
            Width = 712;
            SizeToContent = SizeToContent.Height;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize;
            FontFamily = new FontFamily("Microsoft YaHei UI, Segoe UI");
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Display);
            TextOptions.SetTextRenderingMode(this, TextRenderingMode.ClearType);

            try
            {
                using (Stream icoStream = InstallEngine.OpenEmbeddedResource("bili_setup.ico"))
                {
                    if (icoStream != null)
                    {
                        var ms = new MemoryStream();
                        icoStream.CopyTo(ms);
                        ms.Position = 0;
                        Icon = BitmapFrame.Create(ms);
                    }
                }
            }
            catch { }

            BuildUi();
            Loaded += OnWindowLoaded;
        }

        private void OnWindowLoaded(object sender, RoutedEventArgs e)
        {
            // Subtle crisp entrance fade
            Opacity = 0;
            var fade = new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(220));
            fade.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
            BeginAnimation(OpacityProperty, fade);

            if (!string.IsNullOrEmpty(_previewStage))
            {
                ApplyPreviewStage(_previewStage);
            }

            if (!string.IsNullOrEmpty(_capturePath))
            {
                var t = new DispatcherTimer();
                t.Interval = TimeSpan.FromMilliseconds(420);
                t.Tick += delegate(object s2, EventArgs e2)
                {
                    t.Stop();
                    CaptureSelfToPng(_capturePath);
                    Close();
                };
                t.Start();
            }
        }

        private void ApplyPreviewStage(string stage)
        {
            if (stage == "custom")
            {
                ToggleCustomOptions(true);
            }
            else if (stage == "installing")
            {
                ShowInstallingStage();
                UpdateInstallProgress(62, "\u6B63\u5728\u89E3\u538B\u6838\u5FC3\u7EC4\u4EF6 (16/25)...", "libmpv-2.dll");
            }
            else if (stage == "complete")
            {
                ShowCompleteStage();
            }
            else if (stage == "uninstall")
            {
                ShowUninstallStage();
            }
        }

        private void CaptureSelfToPng(string outPath)
        {
            try
            {
                UpdateLayout();
                Visual root = Content as Visual;
                if (root == null) return;
                FrameworkElement fe = root as FrameworkElement;
                int pw = (int)Math.Ceiling(fe.ActualWidth * 1.5);
                int ph = (int)Math.Ceiling(fe.ActualHeight * 1.5);
                var rtb = new RenderTargetBitmap(pw, ph, 144, 144, PixelFormats.Pbgra32);
                rtb.Render(root);
                var enc = new PngBitmapEncoder();
                enc.Frames.Add(BitmapFrame.Create(rtb));
                string dir = System.IO.Path.GetDirectoryName(outPath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                using (var fs = new FileStream(outPath, FileMode.Create, FileAccess.Write))
                {
                    enc.Save(fs);
                }
            }
            catch { }
        }

        private void BuildUi()
        {
            var outerMargin = new Grid { Margin = new Thickness(16) };

            var cardBorder = new Border
            {
                CornerRadius = new CornerRadius(14),
                Background = Brushes.White,
                BorderBrush = new SolidColorBrush(Color.FromRgb(0xEC, 0xEE, 0xF1)),
                BorderThickness = new Thickness(1),
                Effect = new DropShadowEffect
                {
                    BlurRadius = 24,
                    ShadowDepth = 6,
                    Opacity = 0.22,
                    Color = Color.FromRgb(0x18, 0x19, 0x1C)
                }
            };

            var rootGrid = new Grid();
            var mainStack = new StackPanel { Orientation = Orientation.Vertical };
            mainStack.Children.Add(BuildHeroBanner());
            mainStack.Children.Add(BuildBodyStages());
            rootGrid.Children.Add(mainStack);

            _licenseOverlay = BuildLicenseOverlay();
            rootGrid.Children.Add(_licenseOverlay);

            cardBorder.Child = rootGrid;
            outerMargin.Children.Add(cardBorder);
            Content = outerMargin;

            if (_uninstallMode)
            {
                ShowUninstallStage();
            }
            else
            {
                ShowWelcomeStage();
            }
        }

        private UIElement BuildHeroBanner()
        {
            var clipBorder = new Border
            {
                Height = 278,
                CornerRadius = new CornerRadius(13, 13, 0, 0),
                ClipToBounds = true,
                Background = new LinearGradientBrush(
                    Color.FromRgb(0xFF, 0xEC, 0xF2),
                    Color.FromRgb(0xE2, 0xF7, 0xFF),
                    0)
            };

            var heroGrid = new Grid();
            heroGrid.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e)
            {
                if (e.ButtonState == MouseButtonState.Pressed)
                {
                    try { DragMove(); } catch { }
                }
            };

            // Layer 1: Welcome 2233 + Small TV artwork
            _heroWelcomeImg = new Image
            {
                Source = InstallEngine.LoadEmbeddedImage("hero_welcome.jpg"),
                Stretch = Stretch.UniformToFill,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
            RenderOptions.SetBitmapScalingMode(_heroWelcomeImg, BitmapScalingMode.HighQuality);
            heroGrid.Children.Add(_heroWelcomeImg);

            // Layer 2: Installing chibi 2233 + Small TV artwork (crossfades in)
            _heroInstallImg = new Image
            {
                Source = InstallEngine.LoadEmbeddedImage("hero_installing.jpg"),
                Stretch = Stretch.UniformToFill,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                Opacity = 0
            };
            RenderOptions.SetBitmapScalingMode(_heroInstallImg, BitmapScalingMode.HighQuality);
            heroGrid.Children.Add(_heroInstallImg);

            // Soft luminous gradient vignette on the left for ultra-clean title readability
            var leftScrim = new Border
            {
                IsHitTestVisible = false,
                Background = new LinearGradientBrush
                {
                    StartPoint = new Point(0, 0.5),
                    EndPoint = new Point(0.62, 0.5),
                    GradientStops = new GradientStopCollection
                    {
                        new GradientStop(Color.FromArgb(0xCC, 0xFF, 0xF5, 0xF8), 0.0),
                        new GradientStop(Color.FromArgb(0x96, 0xFF, 0xF5, 0xF8), 0.55),
                        new GradientStop(Color.FromArgb(0x00, 0xFF, 0xF5, 0xF8), 1.0)
                    }
                }
            };
            heroGrid.Children.Add(leftScrim);

            // Confetti overlay sits behind brand text so text stays crisp
            _confettiCanvas = new Canvas { IsHitTestVisible = false };
            heroGrid.Children.Add(_confettiCanvas);

            // Left-half Brand & Headline Block
            var brandStack = new StackPanel
            {
                Margin = new Thickness(28, 22, 260, 18),
                VerticalAlignment = VerticalAlignment.Top
            };

            // Top brand row and version pill
            var logoRow = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            logoRow.Children.Add(CreateVectorSmallTv(28, BiliPink, false));
            logoRow.Children.Add(new TextBlock
            {
                Text = "bilibili",
                FontSize = 21,
                FontWeight = FontWeights.Black,
                Foreground = new SolidColorBrush(BiliPink),
                Margin = new Thickness(8, -2, 10, 0),
                VerticalAlignment = VerticalAlignment.Center
            });
            var verBadge = new Border
            {
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(8, 2, 8, 2),
                Background = new SolidColorBrush(Color.FromArgb(0x22, 0xFF, 0x66, 0x99)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(0x55, 0xFF, 0x66, 0x99)),
                BorderThickness = new Thickness(1),
                VerticalAlignment = VerticalAlignment.Center,
                Child = new TextBlock
                {
                    Text = "Windows v" + Program.AppVersion,
                    FontSize = 10.5,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = new SolidColorBrush(Color.FromRgb(0xD6, 0x33, 0x6C))
                }
            };
            logoRow.Children.Add(verBadge);
            brandStack.Children.Add(logoRow);

            // Headline
            _heroTitle = new TextBlock
            {
                Text = Program.AppDisplayName,
                FontSize = 27,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(TextPrimary),
                Margin = new Thickness(0, 22, 0, 6)
            };
            brandStack.Children.Add(_heroTitle);

            // Subtitle
            _heroSubtitle = new TextBlock
            {
                Text = "\u4F60\u611F\u5174\u8DA3\u7684\u89C6\u9891\u90FD\u5728 B \u7AD9 \u00B7 \u5E72\u676F ( \u309C- \u309C)\u3064\u30ED",
                FontSize = 13,
                Foreground = new SolidColorBrush(TextSecondary),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 0, 0, 16)
            };
            brandStack.Children.Add(_heroSubtitle);

            // 3 Feature Pills (Welcome mode)
            _heroBadges = new WrapPanel { Orientation = Orientation.Horizontal };
            _heroBadges.Children.Add(CreateFeatureTag("60fps \u5F39\u5E55\u5F15\u64CE", BiliPink));
            _heroBadges.Children.Add(CreateFeatureTag("4K HDR \u539F\u753B", BiliBlue));
            _heroBadges.Children.Add(CreateFeatureTag("\u4E00\u952E\u4E09\u8FDE \u00B7 \u8F7B\u91CF\u4F4E\u5185\u5B58", Color.FromRgb(0xF5, 0x8A, 0x1F)));
            brandStack.Children.Add(_heroBadges);

            // Live Danmaku Ticker Pill (Installing mode)
            _danmakuTickerText = new TextBlock
            {
                Text = FunDanmakus[0],
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = new SolidColorBrush(Color.FromRgb(0xD6, 0x33, 0x6C))
            };
            var tickerRow = new StackPanel { Orientation = Orientation.Horizontal };
            tickerRow.Children.Add(new Ellipse
            {
                Width = 7,
                Height = 7,
                Fill = new SolidColorBrush(BiliPink),
                Margin = new Thickness(0, 0, 7, 0),
                VerticalAlignment = VerticalAlignment.Center
            });
            tickerRow.Children.Add(_danmakuTickerText);
            _danmakuTickerPill = new Border
            {
                Visibility = Visibility.Collapsed,
                HorizontalAlignment = HorizontalAlignment.Left,
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12, 6, 14, 6),
                Background = new SolidColorBrush(Color.FromArgb(0xDC, 0xFF, 0xFF, 0xFF)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(0x66, 0xFF, 0x66, 0x99)),
                BorderThickness = new Thickness(1),
                Child = tickerRow
            };
            brandStack.Children.Add(_danmakuTickerPill);

            heroGrid.Children.Add(brandStack);

            // Top-right Window Controls (Minimize + Close)
            var winButtons = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Margin = new Thickness(0, 12, 12, 0)
            };
            var btnMin = CreateTopIconButton("\u2014", false, delegate { WindowState = WindowState.Minimized; });
            var btnClose = CreateTopIconButton("\u2715", true, delegate
            {
                if (_isBusy)
                {
                    MessageBox.Show(
                        this,
                        "\u6B63\u5728\u6267\u884C\u64CD\u4F5C\uFF0C\u8BF7\u7A0D\u5019\u5B8C\u6210\u540E\u518D\u5173\u95ED\u3002",
                        Program.AppDisplayName,
                        MessageBoxButton.OK,
                        MessageBoxImage.Information);
                    return;
                }
                Close();
            });
            btnMin.Margin = new Thickness(0, 0, 6, 0);
            winButtons.Children.Add(btnMin);
            winButtons.Children.Add(btnClose);
            heroGrid.Children.Add(winButtons);

            // Crisp hairline divider along bottom of hero
            heroGrid.Children.Add(new Border
            {
                Height = 1,
                VerticalAlignment = VerticalAlignment.Bottom,
                Background = new SolidColorBrush(Color.FromArgb(0x28, 0xFF, 0x66, 0x99))
            });

            clipBorder.Child = heroGrid;
            return clipBorder;
        }

        private UIElement CreateFeatureTag(string text, Color accent)
        {
            return new Border
            {
                Margin = new Thickness(0, 0, 6, 6),
                Padding = new Thickness(8, 3, 8, 3),
                CornerRadius = new CornerRadius(6),
                Background = new SolidColorBrush(Color.FromArgb(0xE8, 0xFF, 0xFF, 0xFF)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(0x45, accent.R, accent.G, accent.B)),
                BorderThickness = new Thickness(1),
                Child = new TextBlock
                {
                    Text = text,
                    FontSize = 11,
                    FontWeight = FontWeights.Medium,
                    Foreground = new SolidColorBrush(accent)
                }
            };
        }

        private Button CreateTopIconButton(string glyph, bool isClose, RoutedEventHandler onClick)
        {
            var btn = new Button
            {
                Width = 30,
                Height = 30,
                Cursor = Cursors.Hand,
                Content = glyph,
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(TextPrimary),
                Background = new SolidColorBrush(Color.FromArgb(0xB8, 0xFF, 0xFF, 0xFF)),
                BorderThickness = new Thickness(0)
            };
            btn.Click += onClick;

            var tpl = new ControlTemplate(typeof(Button));
            var bd = new FrameworkElementFactory(typeof(Border));
            bd.Name = "bd";
            bd.SetValue(Border.CornerRadiusProperty, new CornerRadius(15));
            bd.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
            var cp = new FrameworkElementFactory(typeof(ContentPresenter));
            cp.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
            cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            bd.AppendChild(cp);
            tpl.VisualTree = bd;

            var hoverTrigger = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hoverTrigger.Setters.Add(new Setter(
                Border.BackgroundProperty,
                new SolidColorBrush(isClose ? Color.FromRgb(0xFF, 0x4D, 0x6D) : Color.FromArgb(0xEE, 0xFF, 0xFF, 0xFF)),
                "bd"));
            if (isClose)
            {
                hoverTrigger.Setters.Add(new Setter(Button.ForegroundProperty, Brushes.White));
            }
            tpl.Triggers.Add(hoverTrigger);

            btn.Template = tpl;
            return btn;
        }

        private UIElement BuildBodyStages()
        {
            _stageContainer = new Grid
            {
                Background = Brushes.White,
                Margin = new Thickness(28, 22, 28, 22)
            };

            _welcomePanel = BuildWelcomePanel();
            _installingPanel = BuildInstallingPanel();
            _completePanel = BuildCompletePanel();
            _uninstallPanel = BuildUninstallPanel();

            _stageContainer.Children.Add(_welcomePanel);
            _stageContainer.Children.Add(_installingPanel);
            _stageContainer.Children.Add(_completePanel);
            _stageContainer.Children.Add(_uninstallPanel);

            return _stageContainer;
        }

        private StackPanel BuildWelcomePanel()
        {
            var root = new StackPanel();

            // Big Centered Bilibili Pink Pill CTA
            _btnInstallNow = CreatePrimaryPillButton("\u7ACB\u5373\u5B89\u88C5", 236, 48, BiliPink, BiliPinkDeep);
            _btnInstallNow.HorizontalAlignment = HorizontalAlignment.Center;
            _btnInstallNow.Margin = new Thickness(0, 6, 0, 18);
            _btnInstallNow.Click += delegate { StartInstallFlow(); };
            root.Children.Add(_btnInstallNow);

            // Footer row: License checkbox + Custom Options toggle
            var footerGrid = new Grid();
            footerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            footerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var agreeRow = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            _cbAgree = CreateBiliCheckBox("\u6211\u5DF2\u9605\u8BFB\u5E76\u540C\u610F", true);
            _cbAgree.Checked += delegate { _btnInstallNow.IsEnabled = true; };
            _cbAgree.Unchecked += delegate { _btnInstallNow.IsEnabled = false; };
            agreeRow.Children.Add(_cbAgree);

            var licenseLink = new TextBlock
            {
                Text = "\u300A\u7528\u6237\u8BB8\u53EF\u534F\u8BAE\u300B",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(BiliBlue),
                Cursor = Cursors.Hand,
                Margin = new Thickness(2, 0, 0, 0),
                VerticalAlignment = VerticalAlignment.Center
            };
            licenseLink.MouseLeftButtonUp += delegate { _licenseOverlay.Visibility = Visibility.Visible; };
            agreeRow.Children.Add(licenseLink);
            Grid.SetColumn(agreeRow, 0);
            footerGrid.Children.Add(agreeRow);

            _txtCustomToggle = new TextBlock
            {
                Text = "\u81EA\u5B9A\u4E49\u9009\u9879 \u25BE",
                FontSize = 12.5,
                FontWeight = FontWeights.Medium,
                Foreground = new SolidColorBrush(TextSecondary),
                Cursor = Cursors.Hand,
                VerticalAlignment = VerticalAlignment.Center
            };
            _txtCustomToggle.MouseLeftButtonUp += delegate { ToggleCustomOptions(!_customExpanded); };
            Grid.SetColumn(_txtCustomToggle, 1);
            footerGrid.Children.Add(_txtCustomToggle);
            root.Children.Add(footerGrid);

            // Expandable Custom Options Panel
            _customDrawer = new Border
            {
                Visibility = Visibility.Collapsed,
                Margin = new Thickness(0, 16, 0, 0),
                Padding = new Thickness(16, 14, 16, 14),
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Color.FromRgb(0xF6, 0xF7, 0xF8)),
                BorderBrush = new SolidColorBrush(BorderLight),
                BorderThickness = new Thickness(1)
            };
            var customStack = new StackPanel();

            var pathLabel = new TextBlock
            {
                Text = "\u5B89\u88C5\u76EE\u5F55",
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(TextPrimary),
                Margin = new Thickness(0, 0, 0, 6)
            };
            customStack.Children.Add(pathLabel);

            var pathGrid = new Grid();
            pathGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            pathGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            _pathBox = new TextBox
            {
                Text = _activeDir,
                Height = 34,
                Padding = new Thickness(10, 6, 10, 6),
                FontSize = 12.5,
                VerticalContentAlignment = VerticalAlignment.Center,
                Background = Brushes.White,
                BorderBrush = new SolidColorBrush(BorderLight),
                BorderThickness = new Thickness(1)
            };
            _pathBox.TextChanged += delegate
            {
                _activeDir = _pathBox.Text.Trim();
                _diskSpaceText.Text = InstallEngine.FormatDiskSpaceInfo(_activeDir);
            };
            Grid.SetColumn(_pathBox, 0);
            pathGrid.Children.Add(_pathBox);

            var btnBrowse = CreateOutlineButton("\u66F4\u6539\u76EE\u5F55", 86, 34);
            btnBrowse.Margin = new Thickness(8, 0, 0, 0);
            btnBrowse.Click += delegate
            {
                using (var dlg = new System.Windows.Forms.FolderBrowserDialog())
                {
                    dlg.Description = "\u8BF7\u9009\u62E9\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF\u5B89\u88C5\u76EE\u5F55";
                    dlg.SelectedPath = Directory.Exists(_activeDir)
                        ? _activeDir
                        : Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                    if (dlg.ShowDialog() == System.Windows.Forms.DialogResult.OK && !string.IsNullOrEmpty(dlg.SelectedPath))
                    {
                        string picked = dlg.SelectedPath;
                        if (!picked.EndsWith("BiliBili Desktop", StringComparison.OrdinalIgnoreCase))
                        {
                            picked = System.IO.Path.Combine(picked, "BiliBili Desktop");
                        }
                        _pathBox.Text = picked;
                    }
                }
            };
            Grid.SetColumn(btnBrowse, 1);
            pathGrid.Children.Add(btnBrowse);
            customStack.Children.Add(pathGrid);

            _diskSpaceText = new TextBlock
            {
                Text = InstallEngine.FormatDiskSpaceInfo(_activeDir),
                FontSize = 11.5,
                Foreground = new SolidColorBrush(TextSecondary),
                Margin = new Thickness(0, 6, 0, 12)
            };
            customStack.Children.Add(_diskSpaceText);

            var optsRow = new WrapPanel { Orientation = Orientation.Horizontal };
            _cbDesktop = CreateBiliCheckBox("\u521B\u5EFA\u684C\u9762\u5FEB\u6377\u65B9\u5F0F", true);
            _cbDesktop.Margin = new Thickness(0, 0, 22, 0);
            _cbStartMenu = CreateBiliCheckBox("\u6DFB\u52A0\u5230\u5F00\u59CB\u83DC\u5355", true);
            _cbStartMenu.Margin = new Thickness(0, 0, 22, 0);
            _cbAutoStart = CreateBiliCheckBox("\u5F00\u673A\u81EA\u52A8\u542F\u52A8", false);
            optsRow.Children.Add(_cbDesktop);
            optsRow.Children.Add(_cbStartMenu);
            optsRow.Children.Add(_cbAutoStart);
            customStack.Children.Add(optsRow);

            _customDrawer.Child = customStack;
            root.Children.Add(_customDrawer);

            return root;
        }

        private StackPanel BuildInstallingPanel()
        {
            var root = new StackPanel { Visibility = Visibility.Collapsed };

            var headerGrid = new Grid { Margin = new Thickness(0, 4, 0, 18) };
            headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            _txtProgressStatus = new TextBlock
            {
                Text = "\u6B63\u5728\u51C6\u5907\u5B89\u88C5...",
                FontSize = 14,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(TextPrimary)
            };
            Grid.SetColumn(_txtProgressStatus, 0);
            headerGrid.Children.Add(_txtProgressStatus);

            _txtProgressPercent = new TextBlock
            {
                Text = "0%",
                FontSize = 16,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(BiliPink)
            };
            Grid.SetColumn(_txtProgressPercent, 1);
            headerGrid.Children.Add(_txtProgressPercent);
            root.Children.Add(headerGrid);

            // Progress Bar with Cute Bouncing Vector Small-TV riding on the progress head!
            _progressTrackCanvas = new Canvas { Height = 36, Margin = new Thickness(0, 4, 0, 6) };
            var trackBg = new Border
            {
                Width = 624,
                Height = 10,
                CornerRadius = new CornerRadius(5),
                Background = new SolidColorBrush(Color.FromRgb(0xF1, 0xF2, 0xF3))
            };
            Canvas.SetTop(trackBg, 22);
            _progressTrackCanvas.Children.Add(trackBg);

            _progressFill = new Border
            {
                Width = 10,
                Height = 10,
                CornerRadius = new CornerRadius(5),
                Background = new LinearGradientBrush(BiliPink, BiliBlue, 0)
            };
            Canvas.SetTop(_progressFill, 22);
            _progressTrackCanvas.Children.Add(_progressFill);

            _ridingTvMascot = CreateVectorSmallTv(24, BiliPink, false);
            Canvas.SetLeft(_ridingTvMascot, 0);
            Canvas.SetTop(_ridingTvMascot, -4);
            var bob = new DoubleAnimation(-4, -8, TimeSpan.FromMilliseconds(360))
            {
                AutoReverse = true,
                RepeatBehavior = RepeatBehavior.Forever,
                EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut }
            };
            _ridingTvMascot.BeginAnimation(Canvas.TopProperty, bob);
            _progressTrackCanvas.Children.Add(_ridingTvMascot);
            root.Children.Add(_progressTrackCanvas);

            var subGrid = new Grid { Margin = new Thickness(0, 6, 0, 4) };
            subGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            subGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            _txtProgressFile = new TextBlock
            {
                Text = "",
                FontSize = 11.5,
                Foreground = new SolidColorBrush(TextSecondary),
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            Grid.SetColumn(_txtProgressFile, 0);
            subGrid.Children.Add(_txtProgressFile);

            var tipText = new TextBlock
            {
                Text = "\u5C0F\u63D0\u793A\uFF1A\u64AD\u653E\u9875\u957F\u6309\u70B9\u8D5E\u6216 Q \u952E\u53EF\u89E6\u53D1 1:1 \u4E00\u952E\u4E09\u8FDE",
                FontSize = 11.5,
                Foreground = new SolidColorBrush(Color.FromRgb(0x94, 0x99, 0xA0))
            };
            Grid.SetColumn(tipText, 1);
            subGrid.Children.Add(tipText);
            root.Children.Add(subGrid);

            return root;
        }

        private StackPanel BuildCompletePanel()
        {
            var root = new StackPanel
            {
                Visibility = Visibility.Collapsed,
                HorizontalAlignment = HorizontalAlignment.Center
            };

            var row = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 8, 0, 14)
            };

            var btnLaunch = CreatePrimaryPillButton("\u7ACB\u5373\u4F53\u9A8C\u54D4\u54E9\u54D4\u54E9", 210, 46, BiliPink, BiliPinkDeep);
            btnLaunch.Click += delegate
            {
                InstallEngine.LaunchMainApp(_activeDir);
                Close();
            };
            row.Children.Add(btnLaunch);

            var btnDone = CreateOutlineButton("\u5B8C\u6210\u5E76\u9000\u51FA", 116, 46);
            btnDone.Margin = new Thickness(12, 0, 0, 0);
            btnDone.Click += delegate { Close(); };
            row.Children.Add(btnDone);
            root.Children.Add(row);

            _txtCompletePath = new TextBlock
            {
                Text = "",
                FontSize = 11.5,
                Foreground = new SolidColorBrush(TextSecondary),
                HorizontalAlignment = HorizontalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            root.Children.Add(_txtCompletePath);

            return root;
        }

        private StackPanel BuildUninstallPanel()
        {
            var root = new StackPanel { Visibility = Visibility.Collapsed };

            var infoRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 12) };
            infoRow.Children.Add(CreateVectorSmallTv(32, BiliPink, true));
            var msgStack = new StackPanel { Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
            msgStack.Children.Add(new TextBlock
            {
                Text = "\u786E\u5B9A\u8981\u5378\u8F7D\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF\u5417\uFF1F(T_T)",
                FontSize = 15,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(TextPrimary)
            });
            _txtUninstallPath = new TextBlock
            {
                Text = "\u5B89\u88C5\u8DEF\u5F84\uFF1A" + _activeDir,
                FontSize = 12,
                Foreground = new SolidColorBrush(TextSecondary),
                Margin = new Thickness(0, 2, 0, 0)
            };
            msgStack.Children.Add(_txtUninstallPath);
            infoRow.Children.Add(msgStack);
            root.Children.Add(infoRow);

            _cbCleanCache = CreateBiliCheckBox("\u540C\u65F6\u6E05\u7406\u672C\u5730\u56FE\u7247\u4E0E\u4E34\u65F6\u7F13\u5B58", false);
            _cbCleanCache.Margin = new Thickness(0, 0, 0, 16);
            root.Children.Add(_cbCleanCache);

            var btnRow = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            var btnStay = CreateOutlineButton("\u518D\u7559\u4E00\u4F1A\u513F", 112, 40);
            btnStay.Click += delegate { Close(); };
            btnRow.Children.Add(btnStay);

            _btnConfirmUninstall = CreatePrimaryPillButton("\u786E\u8BA4\u5378\u8F7D", 136, 40, Color.FromRgb(0xF2, 0x5D, 0x8E), Color.FromRgb(0xE2, 0x3D, 0x67));
            _btnConfirmUninstall.Margin = new Thickness(10, 0, 0, 0);
            _btnConfirmUninstall.Click += delegate
            {
                if (_uninstallFinished)
                {
                    Close();
                    return;
                }
                StartUninstallFlow();
            };
            btnRow.Children.Add(_btnConfirmUninstall);
            root.Children.Add(btnRow);

            return root;
        }

        private Border BuildLicenseOverlay()
        {
            var overlay = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = new SolidColorBrush(Color.FromArgb(0x88, 0x18, 0x19, 0x1C)),
                CornerRadius = new CornerRadius(13)
            };
            var box = new Border
            {
                Width = 520,
                Height = 320,
                CornerRadius = new CornerRadius(12),
                Background = Brushes.White,
                Padding = new Thickness(20),
                VerticalAlignment = VerticalAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Center
            };
            var grid = new Grid();
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var title = new TextBlock
            {
                Text = "\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF \u7528\u6237\u8BB8\u53EF\u534F\u8BAE",
                FontSize = 15,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(TextPrimary),
                Margin = new Thickness(0, 0, 0, 10)
            };
            Grid.SetRow(title, 0);
            grid.Children.Add(title);

            var scroll = new ScrollViewer
            {
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                Content = new TextBlock
                {
                    TextWrapping = TextWrapping.Wrap,
                    FontSize = 12.5,
                    LineHeight = 20,
                    Foreground = new SolidColorBrush(TextSecondary),
                    Text =
                        "1. \u672C\u5B89\u88C5\u5305\u7528\u4E8E\u5728 Windows \u7CFB\u7EDF\u4E0A\u90E8\u7F72\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF\uFF08Flutter + libmpv \u539F\u751F\u7248\uFF09\u3002\n" +
                        "2. \u672C\u8F6F\u4EF6\u9ED8\u8BA4\u5B89\u88C5\u5728\u5F53\u524D\u7528\u6237\u76EE\u5F55\u4E0B\uFF0C\u4E0D\u6346\u7ED1\u4EFB\u4F55\u7B2C\u4E09\u65B9\u63D2\u4EF6\u6216\u5E7F\u544A\u7A0B\u5E8F\u3002\n" +
                        "3. \u60A8\u53EF\u968F\u65F6\u901A\u8FC7 Windows \u300C\u8BBE\u7F6E \u2192 \u5E94\u7528\u300D\u6216\u5F00\u59CB\u83DC\u5355\u5B8C\u6574\u5378\u8F7D\u672C\u7A0B\u5E8F\u3002\n" +
                        "4. \u89C6\u9891\u3001\u5F39\u5E55\u4E0E\u8D26\u53F7\u670D\u52A1\u5747\u76F4\u8FDE bilibili.com \u5B98\u65B9\u63A5\u53E3\uFF0C\u8BF7\u9075\u5B88\u793E\u533A\u793C\u4EEA\u4E0E\u76F8\u5173\u6CD5\u5F8B\u6CD5\u89C4\u3002"
                }
            };
            Grid.SetRow(scroll, 1);
            grid.Children.Add(scroll);

            var okBtn = CreatePrimaryPillButton("\u6211\u77E5\u9053\u4E86", 120, 36, BiliPink, BiliPinkDeep);
            okBtn.HorizontalAlignment = HorizontalAlignment.Right;
            okBtn.Margin = new Thickness(0, 12, 0, 0);
            okBtn.Click += delegate { overlay.Visibility = Visibility.Collapsed; };
            Grid.SetRow(okBtn, 2);
            grid.Children.Add(okBtn);

            box.Child = grid;
            overlay.Child = box;
            return overlay;
        }

        private void ToggleCustomOptions(bool expand)
        {
            _customExpanded = expand;
            _customDrawer.Visibility = expand ? Visibility.Visible : Visibility.Collapsed;
            _txtCustomToggle.Text = expand
                ? "\u6536\u8D77\u9009\u9879 \u25B4"
                : "\u81EA\u5B9A\u4E49\u9009\u9879 \u25BE";
        }

        private void ShowWelcomeStage()
        {
            _welcomePanel.Visibility = Visibility.Visible;
            _installingPanel.Visibility = Visibility.Collapsed;
            _completePanel.Visibility = Visibility.Collapsed;
            _uninstallPanel.Visibility = Visibility.Collapsed;
            _heroBadges.Visibility = Visibility.Visible;
            _danmakuTickerPill.Visibility = Visibility.Collapsed;
            _heroTitle.FontSize = 27;
            _heroTitle.Text = Program.AppDisplayName;
            _heroSubtitle.Text = "\u4F60\u611F\u5174\u8DA3\u7684\u89C6\u9891\u90FD\u5728 B \u7AD9 \u00B7 \u5E72\u676F ( \u309C- \u309C)\u3064\u30ED";
        }

        private void ShowInstallingStage()
        {
            _welcomePanel.Visibility = Visibility.Collapsed;
            _installingPanel.Visibility = Visibility.Visible;
            _completePanel.Visibility = Visibility.Collapsed;
            _uninstallPanel.Visibility = Visibility.Collapsed;
            _heroBadges.Visibility = Visibility.Collapsed;
            _danmakuTickerPill.Visibility = Visibility.Visible;
            _heroTitle.FontSize = 24;
            _heroTitle.Text = "2233 \u5A18\u52AA\u529B\u5B89\u88C5\u4E2D...";
            _heroSubtitle.Text = "\u5C0F\u7535\u89C6\u6B63\u5728\u91CA\u653E\u6838\u5FC3\u7EC4\u4EF6\uFF0C\u8BF7\u7A0D\u5019\u7247\u523B";

            // Smooth crossfade hero banner to chibi installing artwork
            var fade = new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(280));
            fade.EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut };
            _heroInstallImg.BeginAnimation(OpacityProperty, fade);

            _danmakuTimer = new DispatcherTimer();
            _danmakuTimer.Interval = TimeSpan.FromMilliseconds(1600);
            _danmakuTimer.Tick += delegate
            {
                _danmakuIdx = (_danmakuIdx + 1) % FunDanmakus.Length;
                _danmakuTickerText.Text = FunDanmakus[_danmakuIdx];
            };
            _danmakuTimer.Start();
        }

        private void ShowCompleteStage()
        {
            if (_danmakuTimer != null) _danmakuTimer.Stop();
            _welcomePanel.Visibility = Visibility.Collapsed;
            _installingPanel.Visibility = Visibility.Collapsed;
            _completePanel.Visibility = Visibility.Visible;
            _uninstallPanel.Visibility = Visibility.Collapsed;
            _heroBadges.Visibility = Visibility.Visible;
            _danmakuTickerPill.Visibility = Visibility.Collapsed;
            _heroTitle.FontSize = 27;
            _heroTitle.Text = "\u5B89\u88C5\u5B8C\u6210\uFF01";
            _heroSubtitle.Text = "\u5E72\u676F ( \u309C- \u309C)\u3064\u30ED \u00B7 \u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF\u5DF2\u5C31\u7EEA";
            _txtCompletePath.Text = "\u5DF2\u5B89\u88C5\u81F3\uFF1A" + _activeDir;

            var fadeOut = new DoubleAnimation(0, TimeSpan.FromMilliseconds(280));
            _heroInstallImg.BeginAnimation(OpacityProperty, fadeOut);
            SpawnConfettiBurst();
        }

        private void ShowUninstallStage()
        {
            _welcomePanel.Visibility = Visibility.Collapsed;
            _installingPanel.Visibility = Visibility.Collapsed;
            _completePanel.Visibility = Visibility.Collapsed;
            _uninstallPanel.Visibility = Visibility.Visible;
            _heroBadges.Visibility = Visibility.Collapsed;
            _danmakuTickerPill.Visibility = Visibility.Collapsed;
            _heroTitle.Text = "\u771F\u7684\u8981\u79BB\u5F00\u5C0F\u7535\u89C6\u5417\uFF1F";
            _heroSubtitle.Text = "2233 \u5A18\u4F1A\u4E00\u76F4\u5728 B \u7AD9\u7B49\u4F60\u56DE\u6765 ( \u00B4\uFF65\u03C9\uFF65` )";
            _txtUninstallPath.Text = "\u5B89\u88C5\u8DEF\u5F84\uFF1A" + _activeDir;
        }

        private void UpdateInstallProgress(double percent, string status, string fileName)
        {
            double p = Math.Max(0, Math.Min(100, percent));
            _txtProgressStatus.Text = status;
            _txtProgressPercent.Text = string.Format("{0:0}%", p);
            if (!string.IsNullOrEmpty(fileName)) _txtProgressFile.Text = fileName;
            double trackW = 624.0;
            double fillW = Math.Max(10.0, trackW * (p / 100.0));
            _progressFill.Width = fillW;
            double tvLeft = Math.Max(0.0, Math.Min(trackW - 26.0, fillW - 14.0));
            Canvas.SetLeft(_ridingTvMascot, tvLeft);
        }

        private void StartInstallFlow()
        {
            if (_isBusy) return;
            string dir = _pathBox != null ? _pathBox.Text.Trim() : _activeDir;
            if (string.IsNullOrEmpty(dir)) dir = InstallEngine.ResolveInstalledDir();
            _activeDir = dir;

            bool desktop = _cbDesktop == null || (_cbDesktop.IsChecked == true);
            bool startMenu = _cbStartMenu == null || (_cbStartMenu.IsChecked == true);
            bool autoStart = _cbAutoStart != null && (_cbAutoStart.IsChecked == true);

            _isBusy = true;
            ShowInstallingStage();

            Task.Run(delegate
            {
                try
                {
                    InstallEngine.PerformInstall(dir, desktop, startMenu, autoStart, delegate(double pct, string status, string file)
                    {
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            UpdateInstallProgress(pct, status, file);
                        }));
                    });
                    Thread.Sleep(240);
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _isBusy = false;
                        ShowCompleteStage();
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _isBusy = false;
                        if (_danmakuTimer != null) _danmakuTimer.Stop();
                        MessageBox.Show(
                            this,
                            "\u5B89\u88C5\u8FC7\u7A0B\u51FA\u73B0\u5F02\u5E38\uFF1A\n" + ex.Message,
                            Program.AppDisplayName,
                            MessageBoxButton.OK,
                            MessageBoxImage.Error);
                        ShowWelcomeStage();
                    }));
                }
            });
        }

        private void StartUninstallFlow()
        {
            if (_isBusy) return;
            bool cleanCache = _cbCleanCache != null && (_cbCleanCache.IsChecked == true);
            _isBusy = true;
            _uninstallPanel.Visibility = Visibility.Collapsed;
            _installingPanel.Visibility = Visibility.Visible;
            _heroTitle.Text = "\u6B63\u5728\u5378\u8F7D\u54D4\u54E9\u54D4\u54E9\u684C\u9762\u7AEF...";

            Task.Run(delegate
            {
                try
                {
                    InstallEngine.PerformUninstall(_activeDir, cleanCache, delegate(double pct, string status, string file)
                    {
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            UpdateInstallProgress(pct, status, file);
                        }));
                    });
                    Thread.Sleep(220);
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _isBusy = false;
                        _uninstallFinished = true;
                        _installingPanel.Visibility = Visibility.Collapsed;
                        _uninstallPanel.Visibility = Visibility.Visible;
                        _heroTitle.Text = "\u5DF2\u5B8C\u6210\u5378\u8F7D";
                        _heroSubtitle.Text = "\u611F\u8C22\u60A8\u7684\u4F7F\u7528\uFF0C\u671F\u5F85\u4E0B\u6B21\u518D\u89C1 ( \u309C- \u309C)\u3064\u30ED";
                        _txtUninstallPath.Text = "\u5DF2\u6E05\u7406\u7A0B\u5E8F\u6587\u4EF6\u3001\u5FEB\u6377\u65B9\u5F0F\u4E0E\u6CE8\u518C\u8868\u4FE1\u606F";
                        _cbCleanCache.Visibility = Visibility.Collapsed;
                        _btnConfirmUninstall.Content = "\u5B8C\u6210";
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _isBusy = false;
                        MessageBox.Show(
                            this,
                            "\u5378\u8F7D\u5931\u8D25\uFF1A\n" + ex.Message,
                            Program.AppDisplayName,
                            MessageBoxButton.OK,
                            MessageBoxImage.Error);
                        ShowUninstallStage();
                    }));
                }
            });
        }

        private void SpawnConfettiBurst()
        {
            _confettiCanvas.Children.Clear();
            var rnd = new Random();
            Color[] colors = new Color[]
            {
                BiliPink,
                BiliBlue,
                Color.FromRgb(0xFF, 0xB0, 0x27),
                Color.FromRgb(0xFF, 0x85, 0xAD),
                Color.FromRgb(0x52, 0xC4, 0x1A)
            };
            for (int i = 0; i < 24; i++)
            {
                var dot = new Border
                {
                    Width = rnd.Next(6, 11),
                    Height = rnd.Next(6, 11),
                    CornerRadius = new CornerRadius(rnd.Next(2, 6)),
                    Background = new SolidColorBrush(colors[i % colors.Length])
                };
                double startX = 40 + rnd.Next(0, 600);
                double startY = -10 - rnd.Next(0, 40);
                double endY = 120 + rnd.Next(0, 150);
                Canvas.SetLeft(dot, startX);
                Canvas.SetTop(dot, startY);
                _confettiCanvas.Children.Add(dot);

                var fall = new DoubleAnimation(startY, endY, TimeSpan.FromMilliseconds(950 + rnd.Next(0, 650)))
                {
                    EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
                };
                var fade = new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(1400))
                {
                    BeginTime = TimeSpan.FromMilliseconds(350)
                };
                dot.BeginAnimation(Canvas.TopProperty, fall);
                dot.BeginAnimation(OpacityProperty, fade);
            }
        }

        private static Canvas CreateVectorSmallTv(double size, Color color, bool sadFace)
        {
            var c = new Canvas { Width = size * 1.15, Height = size };
            double w = c.Width;
            double h = c.Height;
            var brush = new SolidColorBrush(color);
            double sw = Math.Max(1.6, h * 0.088);

            // Antennas
            c.Children.Add(new Line { X1 = w * 0.26, Y1 = h * 0.10, X2 = w * 0.41, Y2 = h * 0.27, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
            c.Children.Add(new Line { X1 = w * 0.74, Y1 = h * 0.10, X2 = w * 0.59, Y2 = h * 0.27, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });

            // Body
            var body = new Rectangle
            {
                Width = w * 0.84,
                Height = h * 0.62,
                RadiusX = h * 0.17,
                RadiusY = h * 0.17,
                Fill = Brushes.White,
                Stroke = brush,
                StrokeThickness = sw
            };
            Canvas.SetLeft(body, w * 0.08);
            Canvas.SetTop(body, h * 0.26);
            c.Children.Add(body);

            // Eyes
            if (sadFace)
            {
                c.Children.Add(new Line { X1 = w * 0.28, Y1 = h * 0.50, X2 = w * 0.40, Y2 = h * 0.50, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
                c.Children.Add(new Line { X1 = w * 0.60, Y1 = h * 0.50, X2 = w * 0.72, Y2 = h * 0.50, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
                c.Children.Add(new Line { X1 = w * 0.34, Y1 = h * 0.53, X2 = w * 0.34, Y2 = h * 0.66, Stroke = new SolidColorBrush(BiliBlue), StrokeThickness = sw * 0.85, StrokeEndLineCap = PenLineCap.Round });
                c.Children.Add(new Line { X1 = w * 0.66, Y1 = h * 0.53, X2 = w * 0.66, Y2 = h * 0.66, Stroke = new SolidColorBrush(BiliBlue), StrokeThickness = sw * 0.85, StrokeEndLineCap = PenLineCap.Round });
            }
            else
            {
                c.Children.Add(new Line { X1 = w * 0.34, Y1 = h * 0.47, X2 = w * 0.31, Y2 = h * 0.58, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
                c.Children.Add(new Line { X1 = w * 0.66, Y1 = h * 0.47, X2 = w * 0.69, Y2 = h * 0.58, Stroke = brush, StrokeThickness = sw, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
                var mouth = new System.Windows.Shapes.Path
                {
                    Stroke = brush,
                    StrokeThickness = sw * 0.75,
                    StrokeStartLineCap = PenLineCap.Round,
                    StrokeEndLineCap = PenLineCap.Round,
                    Data = Geometry.Parse(string.Format(
                        System.Globalization.CultureInfo.InvariantCulture,
                        "M {0},{1} Q {2},{3} {4},{1} Q {5},{3} {6},{1}",
                        w * 0.41, h * 0.69, w * 0.455, h * 0.76, w * 0.50, w * 0.545, w * 0.59))
                };
                c.Children.Add(mouth);
            }
            return c;
        }

        private static Button CreatePrimaryPillButton(string text, double width, double height, Color start, Color end)
        {
            var btn = new Button
            {
                Width = width,
                Height = height,
                Content = text,
                FontSize = 15,
                FontWeight = FontWeights.Bold,
                Foreground = Brushes.White,
                Cursor = Cursors.Hand,
                Background = new LinearGradientBrush(start, end, 0),
                BorderThickness = new Thickness(0)
            };

            var tpl = new ControlTemplate(typeof(Button));
            var rootGrid = new FrameworkElementFactory(typeof(Grid));
            rootGrid.Name = "root";

            var shadowBd = new FrameworkElementFactory(typeof(Border));
            shadowBd.SetValue(Border.CornerRadiusProperty, new CornerRadius(height / 2.0));
            shadowBd.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
            shadowBd.SetValue(Border.EffectProperty, new DropShadowEffect
            {
                BlurRadius = 14,
                ShadowDepth = 4,
                Opacity = 0.28,
                Color = start
            });
            rootGrid.AppendChild(shadowBd);

            var bd = new FrameworkElementFactory(typeof(Border));
            bd.Name = "bd";
            bd.SetValue(Border.CornerRadiusProperty, new CornerRadius(height / 2.0));
            bd.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
            var cp = new FrameworkElementFactory(typeof(ContentPresenter));
            cp.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
            cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            bd.AppendChild(cp);
            rootGrid.AppendChild(bd);

            tpl.VisualTree = rootGrid;

            var hoverTrigger = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hoverTrigger.Setters.Add(new Setter(Grid.OpacityProperty, 0.92, "root"));
            tpl.Triggers.Add(hoverTrigger);

            var disabledTrigger = new Trigger { Property = UIElement.IsEnabledProperty, Value = false };
            disabledTrigger.Setters.Add(new Setter(Grid.OpacityProperty, 0.42, "root"));
            tpl.Triggers.Add(disabledTrigger);

            btn.Template = tpl;
            return btn;
        }

        private static Button CreateOutlineButton(string text, double width, double height)
        {
            var btn = new Button
            {
                Width = width,
                Height = height,
                Content = text,
                FontSize = 13,
                FontWeight = FontWeights.Medium,
                Foreground = new SolidColorBrush(TextPrimary),
                Background = Brushes.White,
                BorderBrush = new SolidColorBrush(BorderLight),
                BorderThickness = new Thickness(1),
                Cursor = Cursors.Hand
            };

            var tpl = new ControlTemplate(typeof(Button));
            var bd = new FrameworkElementFactory(typeof(Border));
            bd.Name = "bd";
            bd.SetValue(Border.CornerRadiusProperty, new CornerRadius(height >= 40 ? height / 2.0 : 6));
            bd.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
            bd.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(Button.BorderBrushProperty));
            bd.SetValue(Border.BorderThicknessProperty, new TemplateBindingExtension(Button.BorderThicknessProperty));
            var cp = new FrameworkElementFactory(typeof(ContentPresenter));
            cp.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
            cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            bd.AppendChild(cp);
            tpl.VisualTree = bd;

            var hoverTrigger = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hoverTrigger.Setters.Add(new Setter(Border.BorderBrushProperty, new SolidColorBrush(BiliPink), "bd"));
            hoverTrigger.Setters.Add(new Setter(Button.ForegroundProperty, new SolidColorBrush(BiliPink)));
            tpl.Triggers.Add(hoverTrigger);

            btn.Template = tpl;
            return btn;
        }

        private static CheckBox CreateBiliCheckBox(string label, bool isChecked)
        {
            var cb = new CheckBox
            {
                Content = label,
                IsChecked = isChecked,
                FontSize = 12.5,
                Foreground = new SolidColorBrush(TextSecondary),
                VerticalAlignment = VerticalAlignment.Center,
                Cursor = Cursors.Hand
            };

            var tpl = new ControlTemplate(typeof(CheckBox));
            var sp = new FrameworkElementFactory(typeof(StackPanel));
            sp.SetValue(StackPanel.OrientationProperty, Orientation.Horizontal);

            var box = new FrameworkElementFactory(typeof(Border));
            box.Name = "box";
            box.SetValue(Border.WidthProperty, 16.0);
            box.SetValue(Border.HeightProperty, 16.0);
            box.SetValue(Border.CornerRadiusProperty, new CornerRadius(4));
            box.SetValue(Border.BackgroundProperty, Brushes.White);
            box.SetValue(Border.BorderBrushProperty, new SolidColorBrush(Color.FromRgb(0xC9, 0xCC, 0xD0)));
            box.SetValue(Border.BorderThicknessProperty, new Thickness(1.4));
            box.SetValue(Border.VerticalAlignmentProperty, VerticalAlignment.Center);

            var checkMark = new FrameworkElementFactory(typeof(System.Windows.Shapes.Path));
            checkMark.Name = "mark";
            checkMark.SetValue(System.Windows.Shapes.Path.DataProperty, Geometry.Parse("M 3,8 L 6.5,11.5 L 13,4.5"));
            checkMark.SetValue(System.Windows.Shapes.Path.StrokeProperty, Brushes.White);
            checkMark.SetValue(System.Windows.Shapes.Path.StrokeThicknessProperty, 2.0);
            checkMark.SetValue(System.Windows.Shapes.Path.StrokeStartLineCapProperty, PenLineCap.Round);
            checkMark.SetValue(System.Windows.Shapes.Path.StrokeEndLineCapProperty, PenLineCap.Round);
            checkMark.SetValue(UIElement.VisibilityProperty, Visibility.Collapsed);
            box.AppendChild(checkMark);
            sp.AppendChild(box);

            var cp = new FrameworkElementFactory(typeof(ContentPresenter));
            cp.SetValue(ContentPresenter.MarginProperty, new Thickness(6, 0, 0, 0));
            cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            sp.AppendChild(cp);

            tpl.VisualTree = sp;

            var checkedTrigger = new Trigger { Property = ToggleButton.IsCheckedProperty, Value = true };
            checkedTrigger.Setters.Add(new Setter(Border.BackgroundProperty, new SolidColorBrush(BiliPink), "box"));
            checkedTrigger.Setters.Add(new Setter(Border.BorderBrushProperty, new SolidColorBrush(BiliPink), "box"));
            checkedTrigger.Setters.Add(new Setter(UIElement.VisibilityProperty, Visibility.Visible, "mark"));
            tpl.Triggers.Add(checkedTrigger);

            cb.Template = tpl;
            return cb;
        }
    }
}
