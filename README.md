# Prisma Glass

Draw a rounded glass pane over a bitmap in C#. The Direct3D 11 renderer handles refraction, color separation, soft focus, reflections and antialiased corners. Your application supplies the background and draws its own content on top.

![Three panes over the same pattern, comparing light tint, default dispersion and frosted glass](examples/gallery.png)

[Download the x64 DLL](https://github.com/404diavol-dotcom/prisma-glass/releases/latest/download/PrismaGlass-x64.zip) · [Example source](examples/Gallery.cs) · [History](CHANGELOG.md) · [MIT license](LICENSE)

## Quick start

Build on 64-bit Windows with .NET Framework 4.5 or later and a GPU that supports Direct3D feature level 11_0. The build uses the Windows C# compiler and `d3dcompiler_47.dll`. No NuGet packages are required.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 -Test -Examples
```

Reference **`bin\PrismaGlass.dll`** from an x64 .NET Framework application. The DLL includes all three compiled shaders. Omit both switches to build just the library and its shader compiler. The example regenerates the image above.

```csharp
using System.Drawing;
using System.Drawing.Imaging;
using PrismaGlass;

// backdrop is an opaque bitmap of the area behind your window.
using (var glass = new GlassRenderer(backdrop))
using (var pane = new Bitmap(360, 240, PixelFormat.Format32bppPArgb))
{
    var style = GlassStyle.Default;
    style.Radius = 32;
    style.TiltX = 0.04f;
    glass.Render(pane, new Point(120, 80), style);
    pane.Save("pane.png", ImageFormat.Png);
}
```

In a window, keep the renderer and pane alive across paints. Render only when something changes. Draw the result with `e.Graphics.DrawImageUnscaled(pane, 0, 0)` in a WinForms paint handler, then draw controls and text. Dispose both objects when the window closes.

## Inputs

- **`new GlassRenderer(scene)`** uploads a top-down bitmap. Use opaque sRGB pixels, preferably `Format32bppRgb`. The renderer keeps a GPU copy. You can dispose the source after upload.
- **`UpdateScene(scene)`** replaces the pixels and invalidates the blur cache. The size must stay the same. Create a new renderer if the background changes size.
- **`Render(target, origin, style)`** fills a caller-owned `Format32bppPArgb` bitmap. Its dimensions specify the pane size. The origin is the upper-left corner in scene pixels. A negative coordinate is fine if the pane still intersects the scene. Samples beyond the edges repeat the nearest pixel.

For a cropped backdrop, subtract the capture rectangle's top-left corner from the window's screen position. Use physical pixels consistently on scaled displays. Leave about 104 pixels of background around the pane when possible.

## Material controls

Start from `GlassStyle.Default`. A zero-initialized struct has invalid thickness and blur. Out-of-range values and NaN throw `ArgumentOutOfRangeException`.

| Field | Default | Range | How to tune it |
| --- | ---: | --- | --- |
| `Radius` | 36 | 0–8192 px | Use 0 for square corners. The shader limits the radius to half the shorter side. |
| `Thickness` | 34 | 1–80 | Raise it to bend the background more. Try 14–24 for narrow pills. |
| `Blur` | 5.5 | 1–16 | Wide Gaussian sigma in pixels at thickness 52. Increasing thickness also increases the effective blur. |
| `Spread` | 0.24 | 0–0.44 | Widens the sampling cone near the bevel. Lower it for a tighter edge. |
| `Dispersion` | 2 | 0–2 | Separates colors at the edges. Zero selects a single refractive index and avoids the seven-band loop. |
| `Tint` | ≈0.494 | 0–1 | Darkens transmitted light. Start around 0.05 for clear glass, or 0.5 under white text. |
| `HighlightCompression` | ≈0.917 | 0–2 | Reduces brightness in the interior. Set to 0 for uncompressed highlights. |
| `Reflection` | 1 | 0–2 | Controls studio reflections and rim highlights. Lower it to reduce glare. |
| `Bounce` | 1 | 0–1 | Picks up nearby background colors in the rim. Zero skips ambient color sampling. |
| `TiltX` | 0 | −0.25–0.25 | Horizontal viewing offset. Map the pointer's left and right limits to −0.14 and +0.14. |
| `TiltY` | 0 | −0.25–0.25 | Vertical viewing offset. Use a negative value at the top and a positive one at the bottom. |
| `BlendCorners` | false | true / false | Keep premultiplied edge alpha for layered windows. Use true to preblend partially covered arc pixels against the scene for opaque hosts. Pixels outside the shape stay transparent. |

To reproduce the **clear** example, set `Tint = 0.05f`, `HighlightCompression = 0.15f` and `Blur = 2.5f`. For **frost**, set `Blur = 15`, `Tint = 0.26f` and `Dispersion = 0`. All other values come from the default style.

## Performance and limits

- The renderer never captures the desktop, creates a window, polls input or starts a timer. For live glass, supply fresh pixels without including the pane itself. Capturing your own output creates visual feedback.
- Motion reuses a padded blur region. Larger blur radii use a half-resolution pass. At low blur, thin high-contrast lines can show repeated colored edges. Increase blur or reduce dispersion and spread.
- The background stays on the GPU. Each render reads the pane back synchronously to the CPU. Large panes, frequent background uploads and high refresh rates can stall the UI. Reuse the destination and avoid drawing identical frames.
- Concurrent renderers share a device and serialize GPU work. Scratch textures can retain the largest recent allocation. Disposing a renderer trims unused driver cache (`IDXGIDevice3::Trim`), and disposing the last renderer releases the shared device completely. After a device failure, recreate the renderer.
- This is a screen-space approximation. It cannot recover hidden objects or true depth. The output is 8-bit SDR. There is no HDR pipeline or CPU fallback.

### Measured performance

Measured on `PrismaGlass.dll` 1.0.1 (AMD Ryzen 5 7500F, NVIDIA GeForce RTX 5060, Windows 11 x64). Frame times include GPU dispatch, synchronous readback and copying into the target `Bitmap`.

| Workload | Median | p95 | CPU time |
| --- | ---: | ---: | ---: |
| Cold start (`D3D11CreateDevice` + 544×368 upload + first frame) | 275.2 ms | — | — |
| Drag 544×368 over 1920×1080 (100 frames, `Default`) | 0.266 ms | 0.317 ms | 0.47 ms/frame |
| Live `UpdateScene` + `Render` 544×368 (100 frames, `Default`) | 0.414 ms | 0.620 ms | 0.47 ms/frame |
| Frost 544×368 over 1920×1080 (`Blur = 15`, `Dispersion = 0`) | 0.156 ms | 0.247 ms | — |
| Large pane 860×700 over 1920×1080 (`Default`) | 0.623 ms | 0.868 ms | — |

| Process state | Working Set | Private RAM | Local VRAM | Shared VRAM |
| --- | ---: | ---: | ---: | ---: |
| Before creating `GlassRenderer` | 17.4 MiB | 13.6 MiB | 0.00 MiB | 0.00 MiB |
| Active: 544×368 scene + 544×368 pane | 67.5 MiB | 84.0 MiB | 12.86 MiB | 2.51 MiB |
| Active: 1920×1080 scene + 544×368 drag | 79.4 MiB | 122.0 MiB | 38.18 MiB | 14.00 MiB |
| Active: 1920×1080 scene + 860×700 pane | 82.0 MiB | 159.6 MiB | 69.49 MiB | 16.44 MiB |
| After disposing 1080p renderer (544×368 still open, `Trim`) | 67.6 MiB | 84.1 MiB | 12.82 MiB | 1.64 MiB |
| After disposing the last renderer (device released) | 42.4 MiB | 49.2 MiB | 0.00 MiB | 0.00 MiB |

## Authors

[404diavol-dotcom](https://github.com/404diavol-dotcom) and ChatGPT (OpenAI).

[MIT](LICENSE). Commercial use, modification and resale are welcome. Keep the copyright and permission notice with copies or substantial portions of the software.
