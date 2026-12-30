# Decal Painter

A Godot editor plugin to place and erase `Decal` nodes by clicking directly on your 3D level.

Version 1.1. Tested with Godot 4.8 stable.

## Installation

1. Copy the `decal_painter` folder into your project's `addons/` folder. You should get `res://addons/decal_painter/plugin.cfg`.
2. In Godot, open **Project > Project Settings > Plugins**.
3. Enable **Decal Painter**. A **Decals** dock appears on the right.

To update, disable the plugin, replace the folder, then enable it again.

## Quick start

1. Open a 3D scene.
2. In the **Decals** dock, click **Folder...** and choose your image folder. Subfolders are included.
3. Select an image. Ctrl+click selects several: one is picked at random for each decal.
4. Click **Paint**, then click on your level in the 3D view.

Supported formats: PNG, JPG, JPEG, WebP, SVG, TGA.

## Controls

| Action | Input |
|---|---|
| Place a decal | Left click |
| Paint a trail | Hold left click and drag (**Drag spacing** above 0) |
| Change size | Ctrl + mouse wheel (Paint mode) |
| Rotate by 15° | Shift + mouse wheel (Paint mode) |
| Erase a decal | **Eraser**, then click or drag |
| Undo / redo | Ctrl+Z / Ctrl+Shift+Z |
| Stop the current tool | Esc |

Hold the right mouse button to move the camera as usual.

## Settings

| Setting | Effect |
|---|---|
| Size (m) | Width of the decal. The height follows the image ratio. |
| Depth (m) | How far the decal projects. Increase it for uneven surfaces. |
| Random rotation (°) | Each decal is rotated by up to this angle, in either direction. |
| Random size (%) | Each decal is scaled up or down by up to this percentage. |
| Drag spacing (m) | Distance between decals when dragging. 0 disables dragging. |

**Refresh** reloads the image list after you add or remove files.

## How it works

- A preview follows the mouse and aligns with the surface. On walls the image stays upright; on floors and ceilings its top follows the camera direction.
- Decals are stored under a `Decals` node at the root of the scene, created when needed.
- The newest decal is drawn above the older ones.
- The eraser highlights its target in red. It only affects decals that are direct children of the `Decals` node, and removes the topmost one first.
- Surfaces are detected on visible `MeshInstance3D`, CSG and `GridMap` geometry. No collision shapes are required.

### Normal maps

Name the normal map after its image with the `_normal` suffix, in the same folder and with the same extension:

```
stain.png
stain_normal.png
```

It is assigned automatically and is not listed as a separate image.

## Limitations

- With the **Mobile** renderer, each mesh can display at most 8 decals. Split large floors and walls into several meshes.
- A decal also projects onto objects and characters inside its volume. To prevent this, set the decal's `cull_mask` and the objects' render layers.
- On very large levels the preview may become slow, because all visible meshes are tested.

## Troubleshooting

| Problem | What to check |
|---|---|
| No preview | **Paint** is on, an image is selected, and the mouse is over visible geometry. |
| Images are missing | Check the file format and click **Refresh**. |
| A decal is cut off or invisible on a bumpy surface | Increase **Depth**. |
| Nothing is placed and a warning appears | A node named `Decals` exists but is not a `Node3D`. Rename it. |
