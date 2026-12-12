# Repo setup — metro-clash

Private GitHub repo: **metro-clash** · Git LFS for assets.

## First time on a new machine
1. Install Git + Git LFS, then `git lfs install` (once per machine).
2. `git clone https://github.com/<owner>/metro-clash.git`
3. Copy `eos_config.cfg.example` to `eos_config.cfg` and fill the real EOS ids +
   client_secret (ask Islam privately — it is never committed).
4. Open the folder in Godot 4.7 and in GitHub Desktop (File → Add local repository).

## What lives where
- Committed: scripts, scenes, project.godot, shaders, docs, assets (`.glb`, textures,
  audio via LFS), Windows EOS/wry binaries.
- Ignored: `.godot/` (cache, rebuilt on open), `probe_out/`, `*.patch`, `*.zip`,
  `eos_config.cfg`, `tools/rigging/islam_static*`, non-Windows addon binaries.

## Rules
- Never commit `eos_config.cfg`.
- Big files (`.glb`, `.png`, `.wav`…) are LFS: replacing one stores a full new copy,
  and every teammate's download counts against the owner's monthly LFS bandwidth.
- If someone needs a macOS/Linux/Android/iOS export later, remove the matching
  `addons/*/bin/...` line from `.gitignore` first.
