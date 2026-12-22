# 自主维克巴顿打包与校验 / Building and verifying a release

[文档目录 / Docs](../docs/README.md) · [打包脚本 / Builder](../tools/prepare_release.py) · [测试 / Tests](../playtest/README.md)

## 0.4.x 本地打包 / Local 0.4.x builds

[创意工坊原条目](https://steamcommunity.com/sharedfiles/filedetails/?id=3850506692)保留 0.3.28（`2cea625`）。用户明确恢复发布前，所有 0.4.x 版本只生成本地安装包和源码包。打包脚本不更新工坊目录或上传清单。

Keep the Workshop item on 0.3.28 until the user explicitly resumes releases. The 0.4.x builder writes only the install and source ZIPs and leaves Workshop staging untouched.

```sh
out="$HOME/Library/Application Support/WickerbottomRelease/local"
python3 tools/prepare_release.py --output-dir "$out"
python3 tools/prepare_release.py --output-dir "$out" --verify-only
```

## 0.3.28 原条目打包 / Workshop staging for 0.3.28

从 `2cea625` 的干净源码目录运行。先核对 [modinfo.lua](../autonomous_wickerbottom/modinfo.lua) 的版本和 [Steam 更新记录](https://steamcommunity.com/sharedfiles/filedetails/changelog/3850506692)。下面两条命令在本机生成并核对文件，上传另行执行。

Run from a clean copy of `2cea625`. Check the version in `modinfo.lua` against the Workshop change history first. The commands build and verify files locally. Uploading is a separate step.

```sh
out="$HOME/Library/Application Support/WickerbottomRelease"
python3 tools/prepare_release.py --published-file-id 3850506692 --output-dir "$out"
python3 tools/prepare_release.py --published-file-id 3850506692 --output-dir "$out" --verify-only
```

| 输出 / Output | 用途 / Use |
| --- | --- |
| `autonomous_wickerbottom-<version>.zip` | 手动安装包。解压后把模组文件夹放进 `mods/`。Manual install ZIP. Extract the mod folder into `mods/`. |
| `autonomous_wickerbottom-<version>-source.zip` · `github/` | 源码、测试、文档和工坊素材。Source, tests, docs and Workshop assets. |
| `workshop/` | 运行文件、许可证和素材说明。Runtime files, license and asset notices. |
| `workshop-item.vdf` | 核对 DST 应用 322330、工坊条目 3850506692、公开可见性 0 和内容路径。Check the app, item, public visibility and content folder. |

## 核对发布结果 / Verify the release

1. 推送后核对远端 `main` 与待发提交。Compare the pushed commit with `git ls-remote origin refs/heads/main`.
2. 更新[原条目](https://steamcommunity.com/sharedfiles/filedetails/?id=3850506692)后，核对公开版本、可见性和双语更新说明。Check the public version tag, visibility and bilingual change notes.
3. 对照 `workshop/` 和 Steam 下载目录，核对文件列表及每个文件的 SHA-256。Compare the downloaded file list and SHA-256 hashes with the staged content.

[工坊介绍 / Description](workshop-description.txt) · [封面 / Cover](workshop-preview.jpg) · [图库 / Gallery](gallery/) · [素材说明 / Credits](../ASSET-NOTICES.md)
