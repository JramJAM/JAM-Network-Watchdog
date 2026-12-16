using System;
using System.Drawing;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace WatchdogAppearance {
    public static class RecentEvents {
        public static string[] Read(string path) {
            var recent = new Queue<string>(250);
            foreach (string file in new [] { path + ".1", path }) {
                try {
                    using (var stream = File.Open(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                    using (var reader = new StreamReader(stream)) {
                        // Bound reads even if a previous version left an oversized log.
                        if (stream.Length > 2 * 1024 * 1024) {
                            stream.Seek(-2 * 1024 * 1024, SeekOrigin.End);
                            reader.ReadLine();
                        }
                        string line;
                        while ((line = reader.ReadLine()) != null) {
                            if (recent.Count == 250) recent.Dequeue();
                            recent.Enqueue(line);
                        }
                    }
                } catch (FileNotFoundException) { }
                  catch (DirectoryNotFoundException) { }
            }
            return recent.ToArray();
        }
    }

    // WinForms on .NET Framework has no application color-mode API.
    public static class NativeTheme {
        [DllImport("user32.dll")]
        public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32.dll")]
        public static extern uint GetDpiForWindow(IntPtr window);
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

        public static void Menus(bool highContrast, bool followWindows, bool dark) {
            // Optional UXTheme exports on 1903+. The setting is process-local.
            if (Environment.OSVersion.Version.Build < 18362) return;
            try {
                SetPreferredAppMode(highContrast ? 0 : (followWindows ? 1 : (dark ? 2 : 3)));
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

        private static double Linear(byte channel) {
            double value = channel / 255d;
            return value <= .04045 ? value / 12.92 : Math.Pow((value + .055) / 1.055, 2.4);
        }

        private static double Luminance(Color color) {
            return .2126 * Linear(color.R) + .7152 * Linear(color.G) + .0722 * Linear(color.B);
        }

        public static double Contrast(Color a, Color b) {
            double x = Luminance(a) + .05, y = Luminance(b) + .05;
            return Math.Max(x, y) / Math.Min(x, y);
        }

        public static Color Readable(Color surface, Color color, Color ink, double minimum) {
            for (int percent = 0; percent < 100; percent += 5) {
                Color candidate = Tint(color, ink, percent);
                if (Contrast(surface, candidate) >= minimum) return candidate;
            }
            return ink;
        }
    }

    // Preserve the original layout for each DPI/text-scale transition. Repeated
    // relative scaling rounds the same controls over and over and clips labels.
    public sealed class DialogLayout : IDisposable {
        private readonly Size size;
        private readonly Dictionary<Control, Rectangle> bounds = new Dictionary<Control, Rectangle>();
        private Font body, heading, symbol;
        private int lastDpi;
        private float lastScale;
        private Rectangle lastWork;

        public DialogLayout(Form form) {
            size = form.ClientSize;
            Capture(form);
        }

        private void Capture(Control parent) {
            foreach (Control child in parent.Controls) {
                if (!(child is TabPage)) bounds.Add(child, child.Bounds);
                if (child is TabControl || child is TabPage) Capture(child);
            }
        }

        public void Fit(Form form, string family, float textScale, Control title, Control modeButton) {
            int dpi = (int)NativeTheme.GetDpiForWindow(form.Handle);
            float scale = textScale * dpi / 96f;
            var work = Screen.FromControl(form).WorkingArea;
            bool rescale = body == null || lastDpi != dpi || lastScale != textScale || body.Name != family;
            if (!rescale && work == lastWork) return;
            lastWork = work;
            form.AutoScrollPosition = Point.Empty;
            form.AutoScrollMinSize = Size.Empty;
            form.AutoScroll = false;
            var desired = new Size((int)Math.Ceiling(size.Width * scale), (int)Math.Ceiling(size.Height * scale));
            int maxWidth = Math.Max(1, work.Width - form.Width + form.ClientSize.Width);
            int maxHeight = Math.Max(1, work.Height - form.Height + form.ClientSize.Height);
            int scrollWidth = desired.Height > maxHeight ? SystemInformation.VerticalScrollBarWidth : 0;
            int scrollHeight = desired.Width > maxWidth ? SystemInformation.HorizontalScrollBarHeight : 0;
            form.SuspendLayout();
            try {
                if (rescale) {
                    // Use physical pixels so the PowerShell host's startup DPI
                    // does not determine text size on a different display.
                    Font oldBody = body, oldHeading = heading, oldSymbol = symbol;
                    body = new Font(family, 10f * scale * 96 / 72, GraphicsUnit.Pixel);
                    form.Font = body;
                    if (title != null) {
                        heading = new Font(family, 18f * scale * 96 / 72, FontStyle.Bold, GraphicsUnit.Pixel);
                        title.Font = heading;
                        symbol = new Font("Segoe MDL2 Assets", 13f * scale * 96 / 72, GraphicsUnit.Pixel);
                        modeButton.Font = symbol;
                        form.Controls["ThemePickerButton"].Font = symbol;
                    }
                    if (oldBody != null) oldBody.Dispose();
                    if (oldHeading != null) oldHeading.Dispose();
                    if (oldSymbol != null) oldSymbol.Dispose();
                    foreach (var pair in bounds) {
                        var tab = pair.Key as TabControl;
                        if (tab != null) tab.Padding = new Point((int)(13 * scale), (int)(7 * scale));
                        Rectangle r = pair.Value;
                        pair.Key.Bounds = Rectangle.Round(new RectangleF(r.X * scale, r.Y * scale, r.Width * scale, r.Height * scale));
                    }
                    lastDpi = dpi;
                    lastScale = textScale;
                }
                form.ClientSize = new Size(Math.Min(desired.Width + scrollWidth, maxWidth),
                    Math.Min(desired.Height + scrollHeight, maxHeight));
                if (scrollHeight != 0 || scrollWidth != 0) {
                    form.AutoScroll = true;
                    form.AutoScrollMinSize = desired;
                }
                form.Left = Math.Max(work.Left, Math.Min(form.Left, work.Right - form.Width));
                form.Top = Math.Max(work.Top, Math.Min(form.Top, work.Bottom - form.Height));
            } finally { form.ResumeLayout(); }
            if (form.AutoScroll) form.AutoScrollPosition = Point.Empty;
        }

        public void Dispose() {
            if (body != null) body.Dispose();
            if (heading != null) heading.Dispose();
            if (symbol != null) symbol.Dispose();
        }
    }

    // A native list keeps arrow keys, type-ahead, scrolling and screen reader names.
    public sealed class ThemeList : ListBox {
        private readonly List<Color[]> colors = new List<Color[]>();
        private readonly List<string> kinds = new List<string>();
        public Color Selection { get; set; }
        public Color SelectionText { get; set; }
        public ThemeList() {
            IntegralHeight = false;
            DrawMode = DrawMode.OwnerDrawFixed;
            BorderStyle = BorderStyle.FixedSingle;
            ItemHeight = 42;
        }
        public void AddOption(string name, Color[] swatches, string kind) {
            colors.Add(swatches);
            kinds.Add(kind);
            Items.Add(name);
        }
        protected override void OnSizeChanged(EventArgs e) {
            base.OnSizeChanged(e);
            // The dialog scales with the message font. Fit ten complete rows.
            int height = Math.Min(255, Math.Max(1, ClientSize.Height / 10));
            if (DrawMode == DrawMode.OwnerDrawFixed && ItemHeight != height) ItemHeight = height;
        }
        protected override void OnDrawItem(DrawItemEventArgs e) {
            if (e.Index < 0 || e.Index >= Items.Count) return;
            bool selected = (e.State & DrawItemState.Selected) != 0;
            Color ink = selected ? SelectionText : ForeColor;
            Color fill = selected ? Selection : BackColor;
            Rectangle r = e.Bounds;
            using (var brush = new SolidBrush(fill)) e.Graphics.FillRectangle(brush, r);
            e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            int unit = Math.Max(10, Font.Height);
            var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix |
                        TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
            int start = r.Left + 2 * unit;
            int strip = r.Right - unit * 8;
            if (selected) {
                using (var pen = new Pen(ink, Math.Max(2f, unit / 8f))) {
                    int x = r.Left + unit / 2, y = r.Top + r.Height / 2;
                    e.Graphics.DrawLines(pen, new [] { new Point(x, y), new Point(x + unit / 4, y + unit / 4),
                        new Point(x + 3 * unit / 4, y - unit / 4) });
                }
            }
            TextRenderer.DrawText(e.Graphics, Items[e.Index].ToString(), Font,
                new Rectangle(start, r.Y, Math.Max(1, strip - start - 5 * unit), r.Height), ink, flags);
            TextRenderer.DrawText(e.Graphics, kinds[e.Index], Font,
                new Rectangle(strip - 5 * unit, r.Y, 5 * unit, r.Height), ink, flags);
            Color[] swatches = colors[e.Index];
            if (swatches != null && !SystemInformation.HighContrast) {
                int side = unit * 5 / 4;
                for (int i = 0; i < swatches.Length; i++) {
                    var box = new Rectangle(strip + i * (side + unit / 5), r.Top + (r.Height - side) / 2, side, side);
                    using (var brush = new SolidBrush(swatches[i])) e.Graphics.FillEllipse(brush, box);
                    using (var pen = new Pen(ink)) e.Graphics.DrawEllipse(pen, box);
                }
            }
            if ((e.State & DrawItemState.Focus) != 0 && ShowFocusCues)
                ControlPaint.DrawFocusRectangle(e.Graphics, Rectangle.Inflate(r, -2, -2), ink, fill);
        }
    }

    // The stock flat button paints disabled text black even on a dark surface.
    // Keep native keyboard, click and automation behavior, including contrast mode.
    public class Button : System.Windows.Forms.Button {
        public Color DisabledInk { get; set; }
        public Color FocusInk { get; set; }
        public Color HoverInk { get; set; }
        public Color PressedInk { get; set; }
        protected override void OnPaint(PaintEventArgs e) {
            if (FlatStyle == FlatStyle.System) { base.OnPaint(e); return; }
            var area = ClientRectangle;
            bool hot = Enabled && area.Contains(PointToClient(Cursor.Position));
            var surface = hot ? (Capture ? FlatAppearance.MouseDownBackColor : FlatAppearance.MouseOverBackColor) : BackColor;
            e.Graphics.Clear(surface);
            ControlPaint.DrawBorder(e.Graphics, area, FlatAppearance.BorderColor, ButtonBorderStyle.Solid);
            Color stateInk = Capture ? PressedInk : HoverInk;
            Color ink = !Enabled ? DisabledInk : hot && !stateInk.IsEmpty ? stateInk : ForeColor;
            TextRenderer.DrawText(e.Graphics, Text, Font, area, ink,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            if (Focused && ShowFocusCues)
                ControlPaint.DrawBorder(e.Graphics, Rectangle.Inflate(area, -3, -3), hot ? ink : FocusInk, ButtonBorderStyle.Solid);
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
                        ControlPaint.DrawBorder(e.Graphics, Rectangle.Inflate(r, -3, -3), Ink, ButtonBorderStyle.Dotted);
                }
            }
        }
        protected override void OnSelectedIndexChanged(EventArgs e) {
            base.OnSelectedIndexChanged(e);
            Invalidate();
        }
    }
}
