using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace WatchdogAppearance {
    // WinForms on .NET Framework has no application color-mode API.
    public static class NativeTheme {
        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
        private static extern int SetWindowTheme(IntPtr hwnd, string application, string classes);
        [DllImport("uxtheme.dll", EntryPoint = "#135")]
        private static extern int SetPreferredAppMode(int mode);
        [DllImport("uxtheme.dll", EntryPoint = "#136")]
        private static extern void FlushMenuThemes();

        [DllImport("uxtheme.dll", EntryPoint = "#96", CharSet = CharSet.Unicode)]
        private static extern int GetImmersiveColorTypeFromName(string name);
        [DllImport("uxtheme.dll", EntryPoint = "#98")]
        private static extern int GetImmersiveUserColorSetPreference(bool forceCheck, bool reserved);
        [DllImport("uxtheme.dll", EntryPoint = "#95")]
        private static extern uint GetImmersiveColorFromColorSetEx(int set, int type, bool ignoreHighContrast, int cacheMode);

        public static Color ReadDarkSurface(string name, Color fallback) {
            try {
                int type = GetImmersiveColorTypeFromName(name);
                if (type < 0) return fallback;
                int set = GetImmersiveUserColorSetPreference(false, false);
                uint abgr = GetImmersiveColorFromColorSetEx(set, type, true, 0);
                // Missing resources can return transparent or sentinel magenta.
                if ((abgr >> 24) != 255 || abgr == 0xffff00ff) return fallback;
                return Color.FromArgb((byte)abgr, (byte)(abgr >> 8), (byte)(abgr >> 16));
            } catch (EntryPointNotFoundException) { return fallback; }
        }

        public static void Menus(bool highContrast, bool dark) {
            // Optional UXTheme exports on 1903+. The setting is process-local.
            if (Environment.OSVersion.Version.Build < 18362) return;
            try {
                SetPreferredAppMode(highContrast ? 0 : (dark ? 2 : 3));
                FlushMenuThemes();
            } catch (EntryPointNotFoundException) { }
        }

        public static void Frame(Form form, bool dark, bool effects) {
            int mode = dark ? 1 : 0;
            DwmSetWindowAttribute(form.Handle, 20, ref mode, sizeof(int));
            // System backdrop on supported Windows 11 builds. DWM owns composition.
            int backdrop = effects ? 2 : 1;
            DwmSetWindowAttribute(form.Handle, 38, ref backdrop, sizeof(int));
        }

        public static void Child(Control control, bool dark) {
            string theme = dark ? (control is ComboBox ? "DarkMode_CFD" : "DarkMode_Explorer") : null;
            SetWindowTheme(control.Handle, theme, null);
        }

        public static Color Tint(Color surface, Color ink, int percent) {
            int rest = 100 - percent;
            return Color.FromArgb((surface.R * rest + ink.R * percent) / 100,
                (surface.G * rest + ink.G * percent) / 100,
                (surface.B * rest + ink.B * percent) / 100);
        }
    }

    // The Framework disabled-label renderer embosses text against a light face.
    public class Label : System.Windows.Forms.Label {
        public Color DisabledInk { get; set; }
        protected override void OnPaint(PaintEventArgs e) {
            if (Enabled || DisabledInk.IsEmpty) {
                base.OnPaint(e);
                return;
            }
            TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, DisabledInk,
                TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
        }
    }

    // Retain native tab navigation, hit testing and accessibility. The framework
    // otherwise paints the unused portion of the tab strip with a light brush.
    public class Tabs : TabControl {
        [DllImport("user32.dll")]
        private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);
        [DllImport("gdi32.dll")]
        private static extern bool DeleteObject(IntPtr obj);
        private IntPtr headerFont;
        public Color Surface { get; set; }
        public Color Ink { get; set; }
        public Color Accent { get; set; }
        public Tabs() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
        }
        // UserPaint suppresses the framework's normal WM_SETFONT path. The native
        // control still needs this font to size the tab hit targets and page area.
        private void SizeHeaders() {
            IntPtr next = Font.ToHfont();
            SendMessage(Handle, 0x0030, next, new IntPtr(1));
            if (headerFont != IntPtr.Zero) DeleteObject(headerFont);
            headerFont = next;
            if (SelectedTab != null) SelectedTab.Bounds = DisplayRectangle;
            Invalidate();
        }
        protected override void OnHandleCreated(EventArgs e) {
            base.OnHandleCreated(e);
            SizeHeaders();
        }
        protected override void OnFontChanged(EventArgs e) {
            base.OnFontChanged(e);
            if (IsHandleCreated) SizeHeaders();
        }
        protected override void Dispose(bool disposing) {
            base.Dispose(disposing);
            if (headerFont != IntPtr.Zero) {
                DeleteObject(headerFont);
                headerFont = IntPtr.Zero;
            }
        }
        protected override void OnPaint(PaintEventArgs e) {
            e.Graphics.Clear(Surface);
            for (int i = 0; i < TabCount; i++) {
                Rectangle r = GetTabRect(i);
                TextRenderer.DrawText(e.Graphics, TabPages[i].Text, Font, r, Ink,
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                if (i == SelectedIndex) {
                    using (Brush brush = new SolidBrush(Accent))
                        e.Graphics.FillRectangle(brush, r.Left + 4, r.Bottom - 3, r.Width - 8, 2);
                    if (Focused && ShowFocusCues)
                        ControlPaint.DrawFocusRectangle(e.Graphics, Rectangle.Inflate(r, -3, -3), Ink, Surface);
                }
            }
        }
        protected override void OnSelectedIndexChanged(EventArgs e) {
            base.OnSelectedIndexChanged(e);
            Invalidate();
        }
    }
}
