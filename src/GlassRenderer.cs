using System;
using System.Drawing;
using System.Drawing.Imaging;
using P = System.IntPtr;

namespace PrismaGlass
{
    public sealed partial class GlassRenderer : IDisposable
    {
        readonly GpuCore gpu;
        readonly int sceneW, sceneH;
        bool disposed;
        P source, sourceView;
        P scratch, scratchView, scratchOut;
        P shoulder, shoulderView, shoulderOut;
        P halfA, halfAView, halfAOut;
        P halfB, halfBView, halfBOut;
        P fullWide, fullWideView, fullWideOut;
        P output, outputView, readback;
        int blurAllocW, blurAllocH, scratchAllocW, scratchAllocH, outAllocW, outAllocH;
        Rectangle cachedRoi;
        float cachedSigma = -1;
        bool cachedHalfRes;

        public GlassRenderer(Bitmap scene)
        {
            if (scene == null) throw new ArgumentNullException("scene");
            sceneW = scene.Width;
            sceneH = scene.Height;
            lock (GpuCore.Sync)
            {
                gpu = GpuCore.Acquire();
                try
                {
                    source = gpu.Texture(sceneW, sceneH, GpuCore.ShaderInput, GpuCore.SrgbBgra8);
                    sourceView = gpu.ViewOf(source, false);
                    UpdateScene(scene);
                }
                catch
                {
                    Dispose();
                    throw;
                }
            }
        }

        public void UpdateScene(Bitmap scene)
        {
            if (scene == null) throw new ArgumentNullException("scene");
            if (scene.Width != sceneW || scene.Height != sceneH)
                throw new ArgumentException("Scene size changed. Create a new renderer.", "scene");

            lock (GpuCore.Sync)
            {
                CheckOpen();
                P none = P.Zero;
                gpu.SetTexturesFn(gpu.Ctx, 0, 1, ref none);
                var bounds = new Rectangle(0, 0, sceneW, sceneH);
                var data = scene.LockBits(bounds, ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb);
                try
                {
                    if (data.Stride < 0) throw new ArgumentException("Use a top-down scene.", "scene");
                    gpu.UploadFn(gpu.Ctx, source, 0, P.Zero, data.Scan0, data.Stride, 0);
                    cachedSigma = -1;
                }
                finally
                {
                    scene.UnlockBits(data);
                }
            }
        }

        // The caller owns the destination and can reuse it across frames.
        public void Render(Bitmap target, Point origin, GlassStyle style)
        {
            if (target == null) throw new ArgumentNullException("target");
            if (target.PixelFormat != PixelFormat.Format32bppPArgb)
                throw new ArgumentException("Expected a 32-bit premultiplied target.", "target");
            style.Validate();
            int w = target.Width, h = target.Height;
            if (origin.X <= -w || origin.Y <= -h || origin.X >= sceneW || origin.Y >= sceneH)
                throw new ArgumentOutOfRangeException("origin", "The pane must intersect the scene.");

            lock (GpuCore.Sync)
            {
                CheckOpen();
                try
                {
                    ReserveOutput(w, h);
                    float sigma = style.Blur * (21f + 0.42f * style.Thickness) / (21f + 0.42f * 52f);
                    EnsureBlur(sigma, origin.X, origin.Y, w, h);
                    Shade(w, h, origin, style);
                    ReadPixels(target, w, h);
                }
                catch
                {
                    Dispose();
                    throw;
                }
            }
        }

        unsafe void Shade(int w, int h, Point origin, GlassStyle style)
        {
            // Match the seven 16-byte registers in Prism.hlsl.
            float* p = stackalloc float[28];
            p[0] = w;
            p[1] = h;
            p[2] = (origin.X + w * 0.5f) / sceneW - 0.5f;
            p[3] = (origin.Y + h * 0.5f) / sceneH - 0.5f;
            p[4] = style.TiltX;
            p[5] = style.TiltY;
            p[6] = style.Spread;
            p[7] = style.Thickness;
            p[8] = origin.X;
            p[9] = origin.Y;
            p[10] = sceneW;
            p[11] = sceneH;
            p[12] = style.HighlightCompression;
            p[13] = style.Reflection;
            p[14] = style.Dispersion;
            p[15] = style.Tint;
            p[16] = style.Bounce;
            p[17] = style.Radius;
            ((int*)p)[18] = style.BlendCorners ? 1 : 0;
            p[19] = 0;
            p[20] = (float)sceneW / blurAllocW;
            p[21] = (float)sceneH / blurAllocH;
            p[22] = -(float)cachedRoi.X / blurAllocW;
            p[23] = -(float)cachedRoi.Y / blurAllocH;
            p[24] = 0.5f / blurAllocW;
            p[25] = 0.5f / blurAllocH;
            p[26] = (cachedRoi.Width - 0.5f) / blurAllocW;
            p[27] = (cachedRoi.Height - 0.5f) / blurAllocH;

            P constants = gpu.Constants;
            gpu.UploadFn(gpu.Ctx, constants, 0, P.Zero, (P)p, 0, 0);
            gpu.SetConstFn(gpu.Ctx, 0, 1, ref constants);
            gpu.SetTexturesFn(gpu.Ctx, 0, 1, ref sourceView);
            gpu.SetTargetFn(gpu.Ctx, 0, 1, ref outputView, P.Zero);
            gpu.BindFn(gpu.Ctx, gpu.PrismShader, P.Zero, 0);
            gpu.RunFn(gpu.Ctx, (w + 3) / 4, (h + 7) / 8, 1);
        }

        unsafe void ReadPixels(Bitmap target, int w, int h)
        {
            int* box = stackalloc int[6];
            box[0] = box[1] = box[2] = 0;
            box[3] = w;
            box[4] = h;
            box[5] = 1;
            gpu.CopyAreaFn(gpu.Ctx, readback, 0, 0, 0, 0, output, 0, (P)box);
            GpuCore.Mapped map;
            GpuCore.Check(gpu.MapFn(gpu.Ctx, readback, 0, 1, 0, out map));
            try
            {
                var bounds = new Rectangle(0, 0, w, h);
                var data = target.LockBits(bounds, ImageLockMode.WriteOnly, target.PixelFormat);
                try
                {
                    int bytes = w * 4;
                    if (data.Stride == bytes && map.pitch == bytes)
                        Buffer.MemoryCopy((void*)map.data, (void*)data.Scan0, (long)bytes * h, (long)bytes * h);
                    else
                        for (int y = 0; y < h; ++y)
                            Buffer.MemoryCopy((void*)(map.data + y * map.pitch),
                                              (void*)(data.Scan0 + y * data.Stride), bytes, bytes);
                }
                finally
                {
                    target.UnlockBits(data);
                }
            }
            finally
            {
                gpu.UnmapFn(gpu.Ctx, readback, 0);
            }
        }

        void CheckOpen()
        {
            if (disposed) throw new ObjectDisposedException("GlassRenderer");
        }

        public void Dispose()
        {
            lock (GpuCore.Sync)
            {
                if (disposed) return;
                disposed = true;
                P none = P.Zero;
                for (int slot = 0; slot < 3; slot++)
                    gpu.SetTexturesFn(gpu.Ctx, slot, 1, ref none);
                gpu.SetTargetFn(gpu.Ctx, 0, 1, ref none, P.Zero);
                FreeBlur();
                GpuCore.Free(ref sourceView);
                GpuCore.Free(ref source);
                GpuCore.Free(ref outputView);
                GpuCore.Free(ref output);
                GpuCore.Free(ref readback);
                GpuCore.Release();
            }
        }
    }
}
