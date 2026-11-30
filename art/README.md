# Pixel art resources

The first art pass uses the free **Meadowkeep Starter Pack [16x16]** by
`yetiancai`:

- source: <https://yetiancai.itch.io/meadowkeep-starter-pack-16x16>
- license: `art/vendor/meadowkeep/LICENSE.txt`
- used by the game: 16x16 grass kit, item/UI icons, and 16x16 warrior,
  skeleton and slime sprite sheets
- the pack allows personal and commercial games and interactive projects;
  credit is appreciated but not required

## 首次从源码运行

从上面的作者页面下载 `Meadowkeep-Starter-Pack-FREE-V1.1.zip`，将压缩包内容解压到
`art/vendor/meadowkeep/`。解压后应能找到 `art/vendor/meadowkeep/sprites/sheets/warrior_16.png`。
在仓库根目录使用装有 Pillow 的 Python 3 生成无武器玩家贴图，然后导入 Godot 项目。

```powershell
python -m pip install Pillow
python art/frontier/bake_equipment.py
godot --headless --import
```

`ArtLibrary.gd` is the single runtime lookup point. It uses nearest filtering
and can be disabled with the `art/use_external_assets` project setting. When
disabled, the existing procedural drawings remain available as a fallback.

The Meadowkeep free pack does not contain a boar, orc, dwarf, demon boss or
camp buildings. Those entities and most combat effects continue to use the
project's procedural pass. A second free pack, **Tiny Swords** by Pixel Frog,
supplies campfire frames, a watchtower and small rock decorations under
`vendor/tiny-swords/selected/`.
Its page license is recorded in `vendor/tiny-swords/LICENSE.txt`; the original
download archive is kept beside the selected files for provenance.
