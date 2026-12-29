using System;
using System.Drawing;
using System.Drawing.Imaging;
using PrismaGlass;

static class Tests
{
    static void Check(bool condition, string name)
    {
        if (!condition) throw new Exception(name);
    }

    static void Reject<T>(Action action)
        where T : Exception
    {
        try
        {
            action();
        }
        catch (T)
        {
            return;
        }
        throw new Exception("Expected " + typeof(T).Name);
    }

    static int Main()
    {
        try
        {
            Run();
            Console.WriteLine("Rendering tests passed.");
            return 0;
        }
        catch (Exception e)
        {
            Console.Error.WriteLine(e);
            return 1;
        }
    }

    static void Run()
    {
        using (var scene = new Bitmap(901, 511, PixelFormat.Format32bppRgb)) using (
            var target = new Bitmap(
                243, 135, PixelFormat.Format32bppPArgb)) using (var small =
                                                                    new Bitmap(77, 47,
                                                                               PixelFormat.Format32bppPArgb))
        {
            using (var g = Graphics.FromImage(scene)) g.Clear(Color.Red);
            var style = GlassStyle.Default;
            var edge = new Point(658, 376);
            using (var first = new GlassRenderer(scene)) using (var second = new GlassRenderer(scene))
            {
                first.Render(target, edge, style);
                Color center = target.GetPixel(121, 67);
                Check(center.A == 255 && center.R > center.B, "Opaque red center");
                Check(target.GetPixel(0, 0).A == 0, "Transparent corner");
                using (var g = Graphics.FromImage(scene)) g.Clear(Color.Blue);
                second.UpdateScene(scene);
                second.Render(target, Point.Empty, style);
                Check(target.GetPixel(121, 67).B > center.B, "New background");
                first.Render(target, edge, style);
                Check(target.GetPixel(121, 67) == center, "Independent cached scenes");
                style.Blur = 1;
                style.Dispersion = 0;
                style.BlendCorners = true;
                first.Render(small, new Point(-15, -8), style);
                Check(small.GetPixel(38, 23).A == 255, "Small pane");
                first.Render(target, edge, GlassStyle.Default);
                Check(target.GetPixel(121, 67) == center, "Blur path switch");
                Reject<ArgumentException>(() => first.UpdateScene(target));
                Reject<ArgumentException>(() => first.Render(scene, edge, style));
                style.Blur = float.NaN;
                Reject<ArgumentOutOfRangeException>(() => first.Render(target, edge, style));
                first.Dispose();
                Reject<ObjectDisposedException>(() => first.Render(target, edge, GlassStyle.Default));
                second.Render(target, edge, GlassStyle.Default);
            }
        }
    }
}
