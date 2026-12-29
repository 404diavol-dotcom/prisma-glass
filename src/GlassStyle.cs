using System;

namespace PrismaGlass
{
    public struct GlassStyle
    {
        public float Radius, Thickness, Blur;
        public float Spread, Dispersion, Tint;
        public float Reflection, Bounce, HighlightCompression;
        public float TiltX, TiltY;
        public bool BlendCorners;

        public static GlassStyle Default
        {
            get {
                return new GlassStyle {
                    Radius = 36,    Thickness = 34, Blur = 5.5f,
                    Spread = 0.24f, Dispersion = 2, Tint = 0.22f + 22f / 45f * 0.56f,
                    Reflection = 1, Bounce = 1,     HighlightCompression = 0.55f + 22f / 45f * 0.75f
                };
            }
        }

        internal void Validate()
        {
            Check("Radius", Radius, 0, 8192);
            Check("Thickness", Thickness, 1, 80);
            Check("Blur", Blur, 1, 16);
            Check("Spread", Spread, 0, 0.44f);
            Check("Dispersion", Dispersion, 0, 2);
            Check("Tint", Tint, 0, 1);
            Check("Reflection", Reflection, 0, 2);
            Check("Bounce", Bounce, 0, 1);
            Check("HighlightCompression", HighlightCompression, 0, 2);
            Check("TiltX", TiltX, -0.25f, 0.25f);
            Check("TiltY", TiltY, -0.25f, 0.25f);
        }

        static void Check(string name, float value, float min, float max)
        {
            if (!(value >= min && value <= max))
                throw new ArgumentOutOfRangeException(name, value, "Expected " + min + " to " + max + ".");
        }
    }
}
