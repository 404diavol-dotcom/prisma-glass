# Changelog

The first public library release starts at 1.0.0. Earlier names refer to local prototypes. The timeline runs from the first working sample to the reusable renderer.

## Prototype history

### Glass Samples
The first layered window used a CPU pixel map to displace background samples, separate color channels and mix in a reduced-resolution blur.

### Optic and Optic Fast
Moved optical shading to Direct3D 11 compute shaders. The faster variant separated rendering from the sample window and added a timing harness.

### Hybrid and Hybrid 3
Combined the original and experimental optical paths in a comparison window. Added adjustable thickness, tint and moving highlights. Hybrid 3 explored clear and matte finishes.

### Hybrid 3.1 and 4
Smoothed the transition at the bevel. Hybrid 4 replaced the textured matte finish with smooth Gaussian scattering.

### Hybrid 5, 5.1 and 5.2
Added a tilted rear surface and seven-band dispersion. The next two experiments explored roughness, grain scale and a satin finish. Parallel Text and Glyph samples explored legibility over complex scenes.

### Hybrid 6, 6.1 and 6.2
Refined transmitted light and the transition from a sharp edge to a soft interior. Reduced the default thickness from 52 to 34 in 6.2 and tested lighter tinting.

### Hybrid 6.3–6.6
Added colored reflections and experimented with fading interaction marks. The prototypes progressed from hover to click, then from an arrow-shaped mark to the active cursor silhouette.

### Hybrid 6.7 and 6.8
Limited updates for fading marks to changed regions. Moved text compositing to the GPU in the sample. Version 6.8 coalesced closely spaced lighting updates while preserving the final state.

### Optimized renderer
Specialized the prism shader for panes without active marks. Cached a padded blur region, paired Gaussian taps and used a half-resolution wide pass. Added subpixel integration along rounded highlights and separate corner handling for opaque and layered windows.

## 1.0.1 — 2026-12-29 (Hotfix)

- Call `IDXGIDevice3::Trim()` when disposing a `GlassRenderer` while another renderer still shares the Direct3D 11 device, immediately releasing freed texture memory back to the system.
- Added measured frame time, CPU, RAM and VRAM tables to `README.md`.
- Clarified the `.NET Framework 4.5+` build requirement in `README.md` and synchronized the release archive contents.

## 1.0.0 — 2026-12-29

- Extracted the window material into an x64 .NET Framework library with embedded Direct3D 11 shaders.
- Exposed material controls, scene replacement and caller-owned output buffers.
- Removed desktop capture, input handling, cursor marks, text compositing, application code and comparison modes.
- Preserved the final row and column of odd-sized scenes and released the shared device when the last renderer closes.
- Added a reproducible three-material gallery and rendering tests.
