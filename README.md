# MixaBridge

Godot 4.4+ editor addon that automates Mixamo animation retargeting and library construction.

Importing Mixamo animations into Godot means opening Advanced Import Settings for every file, creating BoneMaps, assigning SkeletonProfileHumanoid, configuring retarget options, reimporting, then manually building AnimationLibraries. MixaBridge does all of that in three clicks.

## Why

If you've ever imported Mixamo animations into Godot, you know the pain. The manual workflow looks like this:

1. Open your model's Advanced Import Settings
2. Find the Skeleton3D, create a BoneMap, set the profile to SkeletonProfileHumanoid
3. Map the bones (or auto-map and hope it gets them right)
4. Save the BoneMap as a `.tres` file
5. For **every single animation file**: open its Advanced Import Settings, assign the same BoneMap, configure retarget settings, save
6. Wait for reimport
7. Open your model's AnimationPlayer, create a new AnimationLibrary
8. Manually add each extracted `.res` animation to the library

For a game with 5 animations, that's annoying. For a game with 50+, that's an entire afternoon wasted on clicking through import dialogs. And if you change your model or re-export from Mixamo, you get to do it all over again.

MixaBridge replaces steps 1 through 8 with: select model, link AnimationPlayer, add animation files, click Process.

## How it works

1. Loads your model's `.fbx`, finds the Skeleton3D, reads bone names
2. Matches each `mixamorig:`-prefixed bone to Godot's SkeletonProfileHumanoid using a static lookup table
3. Creates a BoneMap `.tres` resource and writes it, along with the retarget options, into the `.import` file's `_subresources/nodes` entry for the skeleton node (`PATH:<skeleton path>`)
4. Calls `EditorFileSystem.reimport_files()` to trigger Godot's import pipeline with retarget settings
5. After reimport, extracts Animation resources from each file and assembles them into an AnimationLibrary attached to your AnimationPlayer

Retargeting runs through Godot's existing import pipeline. The optional root bone is the one exception: it's an `EditorScenePostImport` script (`root_bone_import.gd`) that Godot runs during import. It inserts a `Root` bone at index 0 with an identity rest at the floor, parents the hips bone to it, and moves horizontal hip translation from `Hips` onto `Root` in every animation. That gives you a stable bone to drive root motion and IK from, similar to the Blender Mixamo-Root addon.

## Usage

1. Drag your Mixamo model `.fbx` into the scene, right-click, Make Local
2. Open the **MixaBridge** tab in the bottom panel
3. **Root bone (optional)** — check "Add root bone at floor (root motion)" to add a `Root` bone at floor level and move horizontal hip translation onto it. Toggling the box reimports the model and any queued animation files
4. **Select Rigged Model** — pick your `.fbx`, bones auto-map
5. **Link AnimationPlayer** — click the AnimationPlayer in the Scene dock, then click "Link Selected AnimationPlayer"
6. **Add Animation Files** — select your animation `.fbx` files (exported without skin from Mixamo)
7. **Configure Loops & In-Place** — check the boxes inline to instantly loop animations or strip translation from the root bone (in-place)
8. **Rename** — double-click any animation in the list to rename it before processing
9. **Remove** — select an animation and click "Remove Selected" to drop it from the queue
10. **Pick a library** — choose an existing AnimationLibrary on the player, or create a new one with a custom name
11. **Process All** — the library gets built and attached to your AnimationPlayer
12. **Edit Existing** — modifying checkboxes on existing animations instantly saves the `.tres` library, no re-processing needed

Full guide with screenshots: [mixabridge.uzair.ct.ws](https://mixabridge.uzair.ct.ws)

## Install

**From the Godot Asset Library (recommended):**
1. In the Godot editor, open **AssetLib** (top center)
2. Search for **MixaBridge**
3. Click Install

**Manual:**
Copy `addons/mixabridge/` into your project's `addons/` directory.

Then enable in **Project Settings > Plugins > MixaBridge**.

## Project structure

```
addons/mixabridge/
  plugin.cfg              config
  plugin.gd               entry point
  icon.svg                addon icon
  mixamo_bone_table.gd    Mixamo-to-Humanoid bone name map
  bone_mapper.gd          skeleton analysis + BoneMap creation
  import_configurator.gd  .import file manipulation + reimport
  root_bone_import.gd     post-import script: floor Root bone + root motion track
  animation_extractor.gd  animation extraction + library building
  mixabridge_panel.tscn   bottom panel UI layout
  mixabridge_panel.gd     panel controller + workflow orchestration
  generated/              auto-generated BoneMap .tres files
  docs/                   documentation + screenshots
```

## Limitations

- Mixamo rigs only — the bone name table is built for Mixamo's `mixamorig:` naming convention
- Godot 4.4+ — uses APIs that may not exist in earlier versions
- FBX/GLB/GLTF only — other 3D formats aren't tested
- `.import` file editing — writes to `.import` files directly, may break if Godot changes the format
- Root bone uses a custom import script — with the root bone option on, MixaBridge sets `import_script/path` to `root_bone_import.gd`. If a file already uses a different custom import script, MixaBridge leaves it alone and reports an error
- Root bone keeps vertical motion on `Hips` — only horizontal hip translation moves to `Root`; jumping and crouching still come from the hips bone
- Blocking reimport — `reimport_files()` freezes the editor momentarily for large batches

## License

MIT License. See [LICENSE](LICENSE).

## Disclaimer

MixaBridge is an independent, community-built tool. It is not affiliated with, endorsed by, or sponsored by Adobe Inc. or Mixamo. "Mixamo" is a trademark of Adobe Inc. This project interacts with files exported from Mixamo but has no connection to Adobe or its services.

## Author

Uzair Mughal
- [uzair.is-a.dev](https://uzair.is-a.dev)
- [contact@uzair.is-a.dev](mailto:contact@uzair.is-a.dev)
- [github.com/uzairdeveloper223](https://github.com/uzairdeveloper223)
