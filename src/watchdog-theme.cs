using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Collections.Generic;
using System.IO;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace WatchdogAppearance {
    public static class WindowsSession {
        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool ExitWindowsEx(uint flags, uint reason);

        public static bool RequestSignOut() {
            // EWX_LOGOFF for the calling session only. Never force applications closed.
            return ExitWindowsEx(0, 0);
        }
    }

    public sealed class EventHistory {
        private readonly Queue<string> recent = new Queue<string>(250);
        public string[] Entries { get { return recent.ToArray(); } }
        public bool Pending { get; private set; }

        public EventHistory(string directory, DateTimeOffset now, int days, bool cleanup) {
            if (days < 1 || days > 9999) throw new ArgumentOutOfRangeException("days");
            if (!Directory.Exists(directory)) return;
            CheckPath(directory);
            string path = Path.Combine(directory, "watchdog-events.log");
            foreach (string file in new[] { path + ".1", path }) {
                try {
                    CheckPath(file);
                    Filter(file, now.AddDays(-days), now, cleanup);
                } catch (FileNotFoundException) { }
                  catch (IOException) { Pending = true; }
                  catch (UnauthorizedAccessException) { Pending = true; }
            }
        }

        private static void CheckPath(string path) {
            if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
                throw new IOException("Unexpected history link.");
        }

        private void Filter(string file, DateTimeOffset cutoff, DateTimeOffset now, bool cleanup) {
            byte[] data;
            using (var input = File.Open(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var reader = new BinaryReader(input)) {
                // Both normal files rotate at 1 MiB. Never rewrite an oversized partial read.
                const int limit = 2 * 1024 * 1024;
                if (input.Length > limit) {
                    input.Seek(-limit, SeekOrigin.End);
                    if (cleanup) Pending = true;
                    cleanup = false;
                }
                data = reader.ReadBytes((int)(input.Length - input.Position));
            }
            byte[] original = data;
            int start = data.Length >= 3 && data[0] == 239 && data[1] == 187 && data[2] == 191 ? 3 : 0;
            int kept = start;
            // Preserve the original bytes of unrecognized lines, including line endings.
            for (int pos = start; pos < data.Length;) {
                int lf = Array.IndexOf(data, (byte)10, pos);
                int next = lf < 0 ? data.Length : lf + 1;
                int length = next - pos;
                DateTimeOffset stamp;
                if (length >= 28 && data[pos + 26] == 32 && data[pos + 27] == 32 &&
                    DateTimeOffset.TryParseExact(Encoding.ASCII.GetString(data, pos, 26),
                        "yyyy-MM-dd HH:mm:ss zzz", CultureInfo.InvariantCulture, DateTimeStyles.None, out stamp)) {
                    if (stamp < cutoff) { pos = next; continue; }
                    if (stamp <= now) {
                        if (recent.Count == 250) recent.Dequeue();
                        recent.Enqueue(Encoding.UTF8.GetString(data, pos, length).TrimEnd('\r','\n'));
                    }
                }
                if (cleanup && kept != pos) {
                    if (data == original) data = (byte[])original.Clone();
                    Buffer.BlockCopy(original, pos, data, kept, length);
                }
                kept += length;
                pos = next;
            }
            if (!cleanup || kept == data.Length) return;

            // Cooperating writers use the mutex. Also reject any change or
            // an open writer from a legacy copy before committing the replacement.
            string temp = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try {
                if (kept > start) {
                    using (var output = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                        output.Write(data, 0, kept);
                        output.Flush(true);
                    }
                }
                using (var guard = File.Open(file, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
                using (var reader = new BinaryReader(guard)) {
                    if (guard.Length != original.Length || !original.SequenceEqual(reader.ReadBytes(original.Length))) { Pending = true; return; }
                    if (kept == start) File.Delete(file);
                    else File.Replace(temp, file, null);
                }
            } finally { if (File.Exists(temp)) File.Delete(temp); }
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
        private Font body, heading, section, emphasis, mono, hint;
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

        public void Fit(Form form, string family, float textScale, Control title) {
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
                    Font oldBody = body, oldHeading = heading, oldSection = section, oldEmphasis = emphasis, oldMono = mono, oldHint = hint;
                    body = new Font(family, (title == null ? 10f : 11f) * scale * 96 / 72, GraphicsUnit.Pixel);
                    form.Font = body;
                    if (form.Controls.ContainsKey("GalleryHeading")) {
                        heading = new Font(family, 23f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
                        form.Controls["GalleryHeading"].Font = heading;
                    }
                    if (title != null) {
                        heading = new Font(family, 19f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
                        section = new Font(family, 18f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
                        emphasis = new Font(body, FontStyle.Bold);
                        hint = new Font(family, 10f * scale * 96 / 72, GraphicsUnit.Pixel);
                        mono = new Font("Consolas", 15f * scale, GraphicsUnit.Pixel);
                        title.Font = heading;
                    }
                    if (oldBody != null) oldBody.Dispose();
                    if (oldHeading != null) oldHeading.Dispose();
                    foreach (var pair in bounds) {
                        switch (pair.Key.Name) {
                            case "Section": pair.Key.Font = section; break;
                            case "Emphasis": pair.Key.Font = emphasis; break;
                            case "Hint": pair.Key.Font = hint; break;
                            case "HostText": pair.Key.Font = mono; break;
                        }
                        var tabs = pair.Key as Tabs;
                        if (tabs != null) tabs.ItemSize = new Size((int)(166 * scale), (int)(36 * scale));
                        Rectangle r = pair.Value;
                        pair.Key.Bounds = Rectangle.Round(new RectangleF(r.X * scale, r.Y * scale, r.Width * scale, r.Height * scale));
                    }
                    if (oldSection != null) oldSection.Dispose();
                    if (oldEmphasis != null) oldEmphasis.Dispose();
                    if (oldHint != null) oldHint.Dispose();
                    if (oldMono != null) oldMono.Dispose();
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
            if (section != null) section.Dispose();
            if (emphasis != null) emphasis.Dispose();
            if (hint != null) hint.Dispose();
            if (mono != null) mono.Dispose();
        }
    }

    // A native list keeps arrow keys, type-ahead, scrolling and screen reader names.
    public sealed class ThemeList : ListBox {
        private readonly List<Color[]> colors = new List<Color[]>();
        private readonly List<string> kinds = new List<string>(), descriptions = new List<string>();
        public Color Accent { get; set; }
        public Color AccentText { get; set; }
        public Color Edge { get; set; }
        public Color Card { get; set; }
        public Color Muted { get; set; }
        private int hover = -1;

        public ThemeList() {
            IntegralHeight = false;
            DrawMode = DrawMode.OwnerDrawFixed;
            BorderStyle = BorderStyle.None;
            ItemHeight = 76;
        }

        public void AddOption(string name, Color[] swatches, string kind, string description) {
            colors.Add(swatches);
            kinds.Add(kind);
            descriptions.Add(description);
            Items.Add(name);
        }

        protected override void OnSizeChanged(EventArgs e) {
            base.OnSizeChanged(e);
            int height = Math.Min(255, Math.Max(1, ClientSize.Height / 6));
            if (DrawMode == DrawMode.OwnerDrawFixed && ItemHeight != height) ItemHeight = height;
        }

        protected override void OnMouseMove(MouseEventArgs e) {
            base.OnMouseMove(e);
            int row = IndexFromPoint(e.Location);
            if (hover != row) { hover = row; Invalidate(); }
        }

        protected override void OnMouseLeave(EventArgs e) {
            hover = -1;
            Invalidate();
            base.OnMouseLeave(e);
        }

        private static void Round(Graphics g, Rectangle rect, int radius, Color fill, Color edge, float width) {
            int d = radius * 2;
            using (var path = new System.Drawing.Drawing2D.GraphicsPath()) {
                path.AddArc(rect.Left, rect.Top, d, d, 180, 90);
                path.AddArc(rect.Right - d, rect.Top, d, d, 270, 90);
                path.AddArc(rect.Right - d, rect.Bottom - d, d, d, 0, 90);
                path.AddArc(rect.Left, rect.Bottom - d, d, d, 90, 90);
                path.CloseFigure();
                using (var brush = new SolidBrush(fill)) g.FillPath(brush, path);
                using (var pen = new Pen(edge, width)) g.DrawPath(pen, path);
            }
        }

        protected override void OnDrawItem(DrawItemEventArgs e) {
            if (e.Index < 0 || e.Index >= Items.Count) return;
            bool selected = (e.State & DrawItemState.Selected) != 0;
            Graphics g = e.Graphics;
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            Rectangle r = e.Bounds;
            using (var brush = new SolidBrush(BackColor)) g.FillRectangle(brush, r);
            float scale = r.Height / 76f;
            Func<int, int> px = v => (int)Math.Round(scale * v);
            var card = Rectangle.Inflate(r, -px(5), -px(4));
            Color edge = selected || hover == e.Index ? Edge : NativeTheme.Tint(Card, ForeColor, 20);
            Round(g, card, px(9), Card, edge, selected ? 2 * scale : scale);
            int x = card.Left + px(13), y = card.Top + px(9);
            int strip = card.Right - px(155);
            var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix |
                        TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
            using (var bold = new Font(Font.FontFamily, Font.Size * 1.1f, FontStyle.Bold, Font.Unit)) {
                string text = Items[e.Index].ToString();
                int width = Math.Min(strip - x - px(85), TextRenderer.MeasureText(g, text, bold).Width);
                TextRenderer.DrawText(g, text, bold, new Rectangle(x, y, width, px(22)), ForeColor, flags);
                TextRenderer.DrawText(g, kinds[e.Index], Font,
                    new Rectangle(x + width + px(7), y, px(78), px(22)), Muted, flags);
            }
            TextRenderer.DrawText(g, descriptions[e.Index], Font,
                new Rectangle(x, y + px(22), strip - x - px(5), px(30)), Muted,
                TextFormatFlags.NoPrefix | TextFormatFlags.WordBreak | TextFormatFlags.EndEllipsis);
            Color[] swatches = colors[e.Index];
            if (swatches != null && !SystemInformation.HighContrast) {
                for (int i = 0; i < swatches.Length; i++) {
                    var box = new Rectangle(strip + px(i * 22), r.Top + px(23), px(20), px(30));
                    Round(g, box, px(5), swatches[i], NativeTheme.Tint(Card, ForeColor, 40), scale * 0.6f);
                }
            }
            if (selected) {
                int left = card.Right - px(34), top = r.Top + px(26);
                using (var brush = new SolidBrush(Accent)) g.FillEllipse(brush, left, top, px(23), px(23));
                using (var pen = new Pen(AccentText, 2 * scale)) {
                    g.DrawLines(pen, new [] { new Point(left + px(5), top + px(12)),
                        new Point(left + px(10), top + px(16)), new Point(left + px(18), top + px(7)) });
                }
            }
            if ((e.State & DrawItemState.Focus) != 0 && ShowFocusCues)
                ControlPaint.DrawFocusRectangle(g, Rectangle.Inflate(card, -px(4), -px(4)), ForeColor, Card);
        }
    }

    // The stock flat button paints disabled text black even on a dark surface.
    // Keep native keyboard, click and automation behavior, including contrast mode.
    public class Button : System.Windows.Forms.Button {
        public Color DisabledInk { get; set; }
        public Color FocusInk { get; set; }
        public Color HoverInk { get; set; }
        public Color PressedInk { get; set; }
        public bool ShowSun { get; set; }

        private static void DrawMode(Graphics g, Rectangle area, Color ink, bool sun)
        {
            var state = g.Save();
            try
            {
                float size = Math.Min(area.Height, area.Width) * 0.56F;
                g.TranslateTransform((area.Width - size) / 2, (area.Height - size) / 2);
                g.ScaleTransform(size / 24, size / 24);
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using (var pen = new Pen(ink, 2) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                {
                    if (sun)
                    {
                        g.DrawEllipse(pen, 8, 8, 8, 8);
                        g.TranslateTransform(12, 12);
                        for (int i = 0; i < 4; i++)
                        {
                            g.DrawLine(pen, 0, -8, 0, -10);
                            g.DrawLine(pen, -6, -6, -7.07F, -7.07F);
                            g.RotateTransform(90);
                        }
                    }
                    else
                    {
                        // Two circular arcs join (21,12.8) and (11.2,3) in the 24-unit icon.
                        using (var crescent = new GraphicsPath())
                        {
                            crescent.AddArc(3.04F, 2.96F, 18, 18, 5.36F, 259.28F);
                            crescent.AddArc(9.8F, 0.2F, 14, 14, -143.13F, -163.74F);
                            crescent.CloseFigure();
                            g.DrawPath(pen, crescent);
                        }
                    }
                }
            }
            finally { g.Restore(state); }
        }

        private static void DrawPalette(Graphics g, Rectangle area, Color ink) {
            var state = g.Save();
            try {
                float size = Math.Min(area.Height, area.Width) * 0.56f;
                g.TranslateTransform((area.Width - size) / 2, (area.Height - size) / 2);
                g.ScaleTransform(size / 24, size / 24);
                g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                using (var path = new System.Drawing.Drawing2D.GraphicsPath())
                using (var pen = new Pen(ink, 1.8f))
                using (var brush = new SolidBrush(ink)) {
                    path.AddBezier(12, 2, 6, 2, 2, 6, 2, 12);
                    path.AddBezier(2, 12, 2, 18, 7, 22, 12, 22);
                    path.AddBezier(12, 22, 15, 22, 15, 20, 14, 18);
                    path.AddBezier(14, 18, 13, 16, 14, 15, 16, 15);
                    path.AddLine(16, 15, 18, 15);
                    path.AddBezier(18, 15, 21, 15, 22, 13, 22, 11);
                    path.AddBezier(22, 11, 22, 6, 17, 2, 12, 2);
                    path.CloseFigure();
                    g.DrawPath(pen, path);
                    foreach (var center in new[] { new PointF(6.5f, 12), new PointF(9, 7.5f),
                                                  new PointF(14, 6.8f), new PointF(18, 10) })
                        g.FillEllipse(brush, center.X - 1.6f, center.Y - 1.6f, 3.2f, 3.2f);
                }
            } finally { g.Restore(state); }
        }

        protected override void OnPaint(PaintEventArgs e) {
            if (FlatStyle == FlatStyle.System) { base.OnPaint(e); return; }
            var area = ClientRectangle;
            bool hot = Enabled && area.Contains(PointToClient(Cursor.Position));
            var surface = hot ? (Capture ? FlatAppearance.MouseDownBackColor : FlatAppearance.MouseOverBackColor) : BackColor;
            e.Graphics.Clear(surface);
            ControlPaint.DrawBorder(e.Graphics, area, FlatAppearance.BorderColor, ButtonBorderStyle.Solid);
            Color stateInk = Capture ? PressedInk : HoverInk;
            Color ink = !Enabled ? DisabledInk : hot && !stateInk.IsEmpty ? stateInk : ForeColor;
            if (Name == "ThemePickerButton") DrawPalette(e.Graphics, area, ink);
            else if (Name == "ModeButton") DrawMode(e.Graphics, area, ink, ShowSun);
            else TextRenderer.DrawText(e.Graphics, Text, Font, area, ink,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            if (Focused && ShowFocusCues)
                ControlPaint.DrawBorder(e.Graphics, Rectangle.Inflate(area, -3, -3), hot ? ink : FocusInk, ButtonBorderStyle.Solid);
        }
    }

    // The Framework disabled-label renderer embosses text against a light face.
    public class Label : System.Windows.Forms.Label {
        public Color DisabledInk { get; set; }
        public Color DetailInk { get; set; }

        private void DrawMark(Graphics g) {
            float size = Name == "Complete" ? Height * .7f : Math.Min(Height, Width);
            var state = g.Save();
            g.TranslateTransform(0, (Height - size) / 2);
            g.ScaleTransform(size / 24, size / 24);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (var pen = new Pen(DetailInk, 1.7f)) {
                if (Name == "NetworkMark") {
                    g.DrawRectangle(pen, 9, 2, 6, 5);
                    g.DrawLine(pen, 12, 7, 12, 12);
                    g.DrawLine(pen, 4, 12, 20, 12);
                    foreach (int x in new[] {4, 12, 20}) {
                        g.DrawLine(pen, x, 12, x, 17);
                        g.DrawRectangle(pen, x - 2.5f, 17, 5, 4);
                    }
                } else {
                    g.DrawEllipse(pen, 2, 2, 20, 20);
                    if (Name == "InfoMark") {
                        g.DrawLine(pen, 12, 7, 12, 9);
                        g.DrawLine(pen, 12, 11, 12, 17);
                    } else {
                        g.DrawLines(pen, new[] {new Point(6, 12), new Point(10, 16), new Point(18, 8)});
                    }
                }
            }
            g.Restore(state);
        }

        protected override void OnPaint(PaintEventArgs e) {
            if (Name == "Section") {
                var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine;
                TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, ForeColor, flags);
                int end = TextRenderer.MeasureText(e.Graphics, Text, Font, ClientSize, flags).Width;
                using (var pen = new Pen(ForeColor))
                    e.Graphics.DrawLine(pen, end + Height / 3, Height / 2, Width, Height / 2);
                return;
            }
            if (Name == "InfoMark" || Name == "NetworkMark" || Name == "Complete") {
                DrawMark(e.Graphics);
                if (Name == "Complete")
                    TextRenderer.DrawText(e.Graphics, Text, Font, new Rectangle(Height, 0, Width - Height, Height),
                        ForeColor, TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
                return;
            }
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
        public Color SelectedInk { get; set; }
        public Color Edge { get; set; }
        public Tabs() {
            SizeMode = TabSizeMode.Fixed;
            // The native strip is left-aligned. Let WinForms deliver unmodified
            // client points and select from the same bounds we paint.
            SetStyle(ControlStyles.UserMouse | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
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
        private int HeaderAt(Point point) {
            for (int i = 0; i < TabCount; i++)
                if (GetTabRect(i).Contains(point)) return i;
            return -1;
        }
        protected override void OnMouseDown(MouseEventArgs e) {
            if (e.Button == MouseButtons.Left) {
                int index = HeaderAt(e.Location);
                if (index >= 0 && Focus()) SelectedIndex = index;
            }
            base.OnMouseDown(e);
        }

        // Report the centered bounds and hit targets to accessibility clients.
        private int Offset {
            get { return Math.Max(0, (ClientSize.Width - ItemSize.Width * TabCount) / 2 - 2); }
        }
        protected override void WndProc(ref Message m) {
            const int WindowHitTest = 0x84, Client = 1, GetItemRect = 0x130A, HitTest = 0x130D;
            // The native strip treats the space beyond its left-aligned items as
            // transparent. Claim the painted headers before Windows routes input.
            if (m.Msg == WindowHitTest) {
                var screen = new Point(unchecked((int)m.LParam.ToInt64()));
                if (HeaderAt(PointToClient(screen)) >= 0) {
                    m.Result = new IntPtr(Client);
                    return;
                }
            }
            if (m.Msg == HitTest && m.LParam != IntPtr.Zero) {
                var point = new Point(Marshal.ReadInt32(m.LParam), Marshal.ReadInt32(m.LParam, 4));
                int index = HeaderAt(point);
                const int Nowhere = 1, OnItemLabel = 4;
                Marshal.WriteInt32(m.LParam, 8, index < 0 ? Nowhere : OnItemLabel);
                m.Result = new IntPtr(index);
                return;
            }
            base.WndProc(ref m);
            if (m.Msg == GetItemRect && m.Result != IntPtr.Zero && m.LParam != IntPtr.Zero) {
                Marshal.WriteInt32(m.LParam, Marshal.ReadInt32(m.LParam) + Offset);
                Marshal.WriteInt32(m.LParam, 8, Marshal.ReadInt32(m.LParam, 8) + Offset);
            }
        }
        protected override void OnPaint(PaintEventArgs e) {
            e.Graphics.Clear(Surface);
            using (var fill = new SolidBrush(Accent))
            using (var bold = new Font(Font, FontStyle.Bold))
            using (var edge = new Pen(Edge)) {
                for (int i = 0; i < TabCount; i++) {
                    Rectangle r = GetTabRect(i);
                    bool selected = i == SelectedIndex;
                    if (selected) e.Graphics.FillRectangle(fill, r);
                    e.Graphics.DrawRectangle(edge, r.Left, r.Top, r.Width - (i == TabCount - 1 ? 1 : 0), r.Height - 1);
                    TextRenderer.DrawText(e.Graphics, TabPages[i].Text, selected ? bold : Font, r, selected ? SelectedInk : Ink,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
                    if (selected && Focused && ShowFocusCues)
                        ControlPaint.DrawBorder(e.Graphics, Rectangle.Inflate(r, -3, -3), SelectedInk, ButtonBorderStyle.Dotted);
                }
            }
        }
        protected override void OnSelectedIndexChanged(EventArgs e) {
            base.OnSelectedIndexChanged(e);
            Invalidate();
        }
    }
}
