#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11,<3.12"
# dependencies = ["numpy==2.4.6","meshoptimizer==0.2.30a0","embreex==4.4.0.post1"]
# ///
"""Rebuild the three native Godot scenes for one or more editable Blender drivers."""
from __future__ import annotations

import argparse
import hashlib
import importlib.metadata
import json
import os
from datetime import datetime
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
TITLE = "奶团飞车-车手与载具工坊.blend"
TYPES = ("Chassis", "Dash", "Salvage")
TILES = ("oak", "oak_n", "steel", "steel_n", "leather", "canvas", "mist", "dial", "pennant")


def driver_list(raw: str) -> list[int]:
    try:
        result = sorted(set(map(int, raw.split(","))))
    except ValueError:
        result = []
    if not result or min(result) < 0 or max(result) > 4:
        raise argparse.ArgumentTypeError("车手编号应为 0、1、2、3、4，多个编号以英文逗号分隔。")
    return result


def binary(name: str, override: str | None) -> str:
    if override:
        p = Path(override).expanduser()
        if p.suffix == ".app":
            p = p / "Contents" / "MacOS" / name
        options = [p, shutil.which(override)]
    else:
        options = [Path(f"/Applications/{name}.app/Contents/MacOS/{name}"), shutil.which(name.lower())]
    for file in options:
        if file and Path(file).is_file() and os.access(file, os.X_OK):
            return str(Path(file).resolve())
    raise RuntimeError(f"找不到 {name}。请使用 --{name.lower()} 指定应用或可执行文件。")


def source_path(explicit: Path | None) -> Path:
    paths = [explicit.expanduser()] if explicit else [HERE.parent / TITLE, HERE / TITLE, Path.cwd() / TITLE]
    for path in paths:
        if path.is_file():
            return path.resolve()
    raise RuntimeError(f"找不到 {TITLE}。请用 --blend 指明源文件。")


def digest(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def require_versions() -> None:
    for line in (HERE / "requirements.txt").read_text().splitlines():
        if not line:
            continue
        package, version = line.split("==")
        try:
            actual = importlib.metadata.version(package)
        except importlib.metadata.PackageNotFoundError:
            actual = "未安装"
        if actual != version:
            raise RuntimeError(f"需要 {package} {version}，当前为 {actual}。用 uv run --script export_models.py 自动准备隔离环境。")


def process(label: str, args: list[str | Path], env: dict[str, str], log: Path, timeout: int = 600) -> None:
    print(f"  {label}", flush=True)
    # Blender and Godot receive absolute, unquoted arguments. No shell or
    # executable data from the .blend is required for this process.
    run = subprocess.run(
        [str(a) for a in args],
        env=env,
        cwd=log.parent,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        errors="replace",
        timeout=timeout,
    )
    message = run.stdout
    with log.open("a", encoding="utf-8") as out:
        out.write(f"\n--- {label} ---\n{message}\n")
    invalid = run.returncode != 0 or any(k in message for k in ("SCRIPT ERROR:", "SHADER ERROR:", "\nERROR:", "Traceback (most recent call last):"))
    if invalid:
        print("\n".join(message.splitlines()[-20:]), file=sys.stderr)
        raise RuntimeError(f"{label} 没有通过。请查阅 {log}")


def replace_one(source: Path, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    handle, raw = tempfile.mkstemp(dir=dest.parent, prefix="."+dest.name+".")
    os.close(handle)
    temp = Path(raw)
    try:
        shutil.copy2(source, temp)
        if digest(temp) != digest(source):
            raise OSError(f"校验失败 {dest}")
        os.replace(temp, dest)
    finally:
        temp.unlink(missing_ok=True)


def install(output: Path, project: Path, targets: list[Path]) -> None:
    changed = []
    backup = output / "修改前"
    for name in targets:
        new_file = output / name
        current = project / name
        if current.is_symlink() or not current.resolve().is_relative_to(project):
            raise RuntimeError(f"目标路径在工程外部或为符号链接 {current}")
        if current.exists():
            if digest(current) == digest(new_file):
                continue
            old_file = backup / name
            old_file.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(current, old_file)
        changed.append(name)
    done = []
    try:
        for name in changed:
            replace_one(output / name, project / name)
            done.append(name)
    except BaseException:
        for name in reversed(done):
            if (backup / name).is_file():
                replace_one(backup / name, project / name)
            else:
                (project / name).unlink(missing_ok=True)
        raise
    print(f"已安装 {len(done)} 个变动文件。")
    if backup.exists():
        print("原文件备份位于", backup)


def build(opts: argparse.Namespace) -> None:
    require_versions()
    blend = source_path(opts.blend)
    blender = binary("Blender", opts.blender)
    godot = binary("Godot", opts.godot)
    project = opts.project.expanduser().resolve() if opts.project else None
    if project and not all((project / q).is_file() for q in ("project.godot", "vehicles/rig.gd", "vehicles/puppet.gd")):
        raise RuntimeError("--project 应指向升级后的 Godot 工程根目录。")
    if opts.install and not project:
        raise RuntimeError("安装需要 --project 指定目标工程。")
    if opts.textures and not opts.install:
        raise RuntimeError("--textures 与 --install 配套使用。独立输出始终含贴图。")
    output = opts.output.expanduser().resolve() if opts.output else blend.parent / datetime.now().strftime("工坊构建-%Y%m%d-%H%M%S")
    if project and output.is_relative_to(project):
        raise RuntimeError("请将构建结果保存到 Godot 工程目录以外，避免导入两份资源。")
    if output.exists() and (not output.is_dir() or any(output.iterdir())):
        raise RuntimeError("输出目录已有内容，请选择空目录。")
    output.mkdir(parents=True, exist_ok=True)
    log = output / "build.log"
    print("模型源文件", blend)
    print("构建目录", output)
    print("车手编号", opts.actors, "自遮蔽射线", opts.rays)
    scenes = [
        Path("vehicles") / ("salvage" if kind == "Salvage" else "") / f"{kind}{i}.scn"
        for i in opts.actors for kind in TYPES
    ]
    images = [Path("vehicles/surfaces") / f"{k}.png" for k in TILES]
    with tempfile.TemporaryDirectory(prefix="naiwa-workshop-") as scratch:
        stage = Path(scratch) / "stage"
        raw = Path(scratch) / "raw"
        raw.mkdir()
        shutil.copytree(HERE / "template", stage)
        if project:
            # Reuse the project's resource UIDs. The production editor never
            # opens the original project during the isolated import and bake.
            for file in sorted((stage / "vehicles").rglob("*")):
                rel = file.relative_to(stage)
                if file.is_file() and (project / rel).is_file():
                    shutil.copy2(project / rel, file)
        env = os.environ.copy()
        env.pop("PYTHONOPTIMIZE", None)
        env.pop("PYTHONPATH", None)
        env.update(
            CARS=",".join(map(str, opts.actors)),
            MODELS=",".join(TYPES),
            RAYS=str(opts.rays),
            WORKSHOP_OUT=str(raw),
            PYTHONUTF8="1",
        )
        script = HERE / "scripts"
        process("1 / 5   读取原位网格、骨架、表情和内嵌贴图", [
            blender, "--background", "--factory-startup", "--disable-autoexec", blend,
            "--python-exit-code", "1", "--python", script / "extract.py"
        ], env, log)
        for file in images:
            shutil.copy2(raw / "maps" / file.name, stage / file)
        process("2 / 5   烘焙自遮蔽与网格细节层级", [
            sys.executable, "-u", script / "pack.py"
        ], env, log, timeout=2400)
        base = [godot, "--headless", "--path", stage]
        process("3 / 5   在独立临时工程导入贴图", base + ["--import"], env, log)
        process("4 / 5   写入 Godot 原生场景", base + [
            "--quit-after", "8", "--script", script / "install.gd"
        ], env, log)
        process("5 / 5   重新加载并检查装配、绑定、转向和分离件", base + [
            "--quit-after", "8", "--script", script / "verify.gd"
        ], env, log)
        details = json.loads((raw / "verified.json").read_text())
        if set(details) != {file.stem for file in scenes}:
            raise RuntimeError("场景清单不完整。")
        for file in scenes + images:
            dest = output / file
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(stage / file, dest)
        if opts.keep_raw:
            shutil.copytree(raw, output / "中间数据")
    manifest = {
        "source": blend.name,
        "source_sha256": digest(blend),
        "rays": opts.rays,
        "models": details,
        "sha256": {str(f): digest(output / f) for f in scenes+images},
    }
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False)+"\n")
    print(f"已校验 {len(scenes)} 个场景与 {len(images)} 张贴图。")
    if opts.install:
        install(output, project, scenes + (images if opts.textures else []))
    else:
        print("构建完成，原工程保持不变。")


def main() -> None:
    parser = argparse.ArgumentParser(description="从《奶团飞车》Blender 工坊导出 Godot 车辆、座舱及分离件。")
    parser.add_argument("--blend", type=Path, help="工坊 .blend 路径")
    parser.add_argument("--actors", type=driver_list, default=[0,1,2,3,4], help="单一编号或英文逗号分隔的车手编号")
    parser.add_argument("--rays", type=int, default=64, help="每个顶点的自遮蔽采样数，0–512")
    parser.add_argument("--output", type=Path, help="独立的空输出目录")
    parser.add_argument("--project", type=Path, help="升级版 Godot 工程，读取其资源 UID 和着色器")
    parser.add_argument("--install", action="store_true", help="校验通过后备份并更新所选原生场景")
    parser.add_argument("--textures", action="store_true", help="安装时同时更新所有车手共享的九张贴图")
    parser.add_argument("--keep-raw", action="store_true", help="保留用于检查的中间文件")
    parser.add_argument("--godot", help="Godot.app 或编辑器可执行文件")
    parser.add_argument("--blender", help="Blender.app 或可执行文件")
    opts = parser.parse_args()
    if not 0 <= opts.rays <= 512:
        parser.error("--rays 应在 0–512 之间。")
    try:
        build(opts)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
        parser.exit(1, f"工坊导出失败。{exc}\n")


if __name__ == "__main__":
    main()
