using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using PrismaGlass;

static class Gallery
{
    const int Width = 1320, Height = 444;

    static Bitmap Backdrop()
    {
        var scene = new Bitmap(Width, Height, PixelFormat.Format32bppRgb);
        using (var g = Graphics.FromImage(scene)) using (
            var sky = new LinearGradientBrush(new Rectangle(0, 0, Width, Height), Color.FromArgb(28, 31, 68),
                                              Color.FromArgb(8, 17, 38), 70f))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.FillRectangle(sky, 0, 0, Width, Height);
            for (int i = 0; i < 3; i++)
            {
                int x = i * 440;
                using (var sun = new LinearGradientBrush(
                           new Rectangle(x + 55, 20, 256, 256), Color.FromArgb(255, 219, 143),
                           Color.FromArgb(246, 63, 82), 65f)) g.FillEllipse(sun, x + 55, 20, 256, 256);
                for (int n = 0; n < 14; n++)
                    using (var arc = new Pen(Color.FromArgb(155, 149, 232, 255), 2))
                        g.DrawEllipse(arc, x + 108 + n * 10, 132 + n * 5, 376, 380);
            }
            using (var sea =
                       new LinearGradientBrush(new Point(0, 172), new Point(0, 444), Color.FromArgb(52, 211, 212),
                                               Color.FromArgb(32, 40, 127))) using (var wave = new GraphicsPath())
            {
                wave.StartFigure();
                for (int i = 0; i < 3; i++)
                {
                    int x = i * 440;
                    wave.AddBezier(x, 252, x + 120, 434, x + 320, 70, x + 440, 252);
                }
                wave.AddLine(Width, 252, Width, Height);
                wave.AddLine(Width, Height, 0, Height);
                wave.CloseFigure();
                g.FillPath(sea, wave);
            }
            for (int y = 352; y < Height; y += 12)
                using (var stripe = new Pen(Color.FromArgb(96, 168, 242, 255), 2))
                    g.DrawLine(stripe, 0, y, Width, y);
        }
        return scene;
    }

    static void Main()
    {
        using (var scene = Backdrop()) using (var renderer = new GlassRenderer(scene)) using (
            var pane = new Bitmap(
                370, 292,
                PixelFormat
                    .Format32bppPArgb)) using (var g =
                                                   Graphics.FromImage(
                                                       scene)) using (var title =
                                                                          new Font(
                                                                              "Segoe UI Semibold", 32,
                                                                              GraphicsUnit
                                                                                  .Pixel)) using (var label =
                                                                                                      new Font(
                                                                                                          "Sego" +
                                                                                                          "e UI",
                                                                                                          18,
                                                                                                          GraphicsUnit
                                                                                                              .Pixel))
        {
            var clear = GlassStyle.Default;
            clear.Tint = 0.05f;
            clear.HighlightCompression = 0.15f;
            clear.Blur = 2.5f;
            var frost = GlassStyle.Default;
            frost.Blur = 15;
            frost.Tint = 0.26f;
            frost.Dispersion = 0;
            var styles = new[] { clear, GlassStyle.Default, frost };
            var names = new[] { "Clear", "Prism", "Frost" };
            var captions = new[] { "Light tint", "Default material", "No dispersion" };
            for (int i = 0; i < styles.Length; ++i)
            {
                var point = new Point(35 + 440 * i, 76);
                renderer.Render(pane, point, styles[i]);
                g.DrawImageUnscaled(pane, point);
                g.DrawString(names[i], title, Brushes.White, point.X + 32, point.Y + 176);
                g.DrawString(captions[i], label, Brushes.White, point.X + 35, point.Y + 221);
            }
            scene.Save("../examples/gallery.png", ImageFormat.Png);
        }
    }
}
