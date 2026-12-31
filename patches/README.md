# 官方 0.05fix 增量补丁

基线为 Nerou2 的 0.05fix（1f81d4a26b6e65196abf64c75e2daedaaee57256）。请复制一份干净官方源码，把脚本换行转为 LF，切到副本根目录。两个补丁均以项目根目录为起点。

```powershell
git apply --check <补丁目录>/changed-official-29.patch <补丁目录>/new-files-3.patch
git apply <补丁目录>/changed-official-29.patch <补丁目录>/new-files-3.patch
```

也可在本仓库根目录执行 `python -X utf8 -B src/rebuild_patches.py`。脚本读取相邻的 `upstream_0.05fix_src`，在 `staging` 新建临时 Git 仓库生成补丁，再向另一份完整的官方 LF 副本应用两个补丁，逐字节对照 `new_mod`。结果、路径及 32 份脚本 SHA-256 写入 `out_accept/patches.log`。文件分组见 [0.05 移植记录](../docs/0.05_移植记录.md)。
