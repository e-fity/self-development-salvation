#!/usr/bin/env python3
"""仓库门禁：静态检查 + 可选 Godot 冒烟。

用法：
    python tools/check.py            # 静态检查（不启动 Godot）
    python tools/check.py --godot    # 静态检查 + Godot 资源导入 + 冒烟测试和场景检查
    python tools/check.py --godot --godot-bin "D:\\Godot\\xxx_console.exe"

退出码：0 全过，1 检查失败，2 参数错误。规则来源见 docs/代码规约.md §10。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
DATA = GAME / "data"
# Godot 路径完全由 --godot-bin / GODOT_BIN / PATH 决定，不写死开发机路径

MAX_GD_LINE = 100
GODOT_TIMEOUT_SECONDS = 240
MAX_DIAG_LINES = 30
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
TEXT_SUFFIXES = {
    ".gd", ".tscn", ".tres", ".json", ".md", ".py", ".cfg", ".godot",
    ".ps1", ".yml", ".yaml", ".mjs",
}
SKIP_DIRS = {
    ".git", ".godot", "_backup", "__pycache__", "build", ".venv", "venv",
    "node_modules", ".data",
}


class Checker:
    def __init__(self) -> None:
        self.failures: list[str] = []
        self.warnings: list[str] = []
        self.passed = 0

    def ok(self, name: str) -> None:
        self.passed += 1
        print(f"  [ok]   {name}")

    def fail(self, name: str, detail: str) -> None:
        self.failures.append(f"{name}: {detail}")
        print(f"  [FAIL] {name}: {detail}")

    def warn(self, name: str, detail: str) -> None:
        self.warnings.append(f"{name}: {detail}")
        print(f"  [warn] {name}: {detail}")


def iter_files(root: Path, suffixes: set[str]):
    for directory, subdirs, files in os.walk(root):
        subdirs[:] = sorted(name for name in subdirs if name not in SKIP_DIRS)
        for name in sorted(files):
            path = Path(directory) / name
            if path.suffix.lower() in suffixes:
                yield path


def rel(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def check_python(c: Checker) -> None:
    print("Python 语法")
    files = list(iter_files(ROOT / "tools", {".py"}))
    bad = 0
    for path in files:
        try:
            compile(path.read_bytes(), rel(path), "exec")
            c.ok(rel(path))
        except SyntaxError as exc:
            bad += 1
            c.fail(rel(path), f"第 {exc.lineno} 行：{exc.msg}")
    if not files:
        c.warn("tools", "没有找到 .py 文件")
    print(f"  共 {len(files)} 个文件，失败 {bad} 个\n")


def check_json(c: Checker) -> None:
    print("数值 JSON（DATA-1/2/3/4 部分）")
    for path in sorted(DATA.glob("*.json")):
        try:
            text = path.read_text(encoding="utf-8")
            data = json.loads(text)
            if not isinstance(data, dict):
                c.fail(rel(path), "顶层必须是对象")
                continue
            canonical = json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False)
        except UnicodeDecodeError:
            c.fail(rel(path), "不是 UTF-8")
            continue
        except json.JSONDecodeError as exc:
            c.fail(rel(path), f"第 {exc.lineno} 行解析失败：{exc.msg}")
            continue
        except ValueError as exc:
            c.fail(rel(path), f"数值无法写成标准 JSON：{exc}")
            continue
        if "\t" in text:
            c.fail(rel(path), "包含 Tab，应为 2 空格")
        elif text != canonical + "\n":
            c.fail(rel(path), "不是规范化的 2 空格 JSON（用 json.dumps 重写）")
        else:
            c.ok(rel(path))


def check_text_hygiene(c: Checker) -> None:
    print("文本卫生（GEN-1）")
    bad = 0
    for path in iter_files(ROOT, TEXT_SUFFIXES):
        raw = path.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            bad += 1
            c.fail(rel(path), "含 UTF-8 BOM")
            continue
        if b"\r" in raw:
            bad += 1
            c.fail(rel(path), "含 CR 或 CRLF，应为 LF")
            continue
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            bad += 1
            c.fail(rel(path), "不是 UTF-8")
            continue
        if not text.endswith("\n"):
            bad += 1
            c.fail(rel(path), "文件末尾缺少换行")
            continue
        if text.endswith("\n\n"):
            bad += 1
            c.fail(rel(path), "文件末尾有多余空行")
            continue
        trailing = [
            i + 1 for i, line in enumerate(text.splitlines()) if line != line.rstrip()
        ]
        if trailing:
            bad += 1
            c.fail(rel(path), f"行尾空白：{trailing[:5]}")
    if bad == 0:
        c.ok("全部文本文件：UTF-8 / LF / 末尾单换行 / 无行尾空白")
    print()


def check_gdscript(c: Checker) -> None:
    print("GDScript 基础检查（GEN-2/3、GD-14 部分）")
    bad = 0
    scripts = list(iter_files(GAME, {".gd"}))
    for path in scripts:
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            bad += 1
            c.fail(rel(path), "不是 UTF-8")
            continue
        for lineno, line in enumerate(text.splitlines(), 1):
            if len(line) > MAX_GD_LINE:
                bad += 1
                c.fail(f"{rel(path)}:{lineno}", f"行长 {len(line)} > {MAX_GD_LINE}")
            if line.lstrip("\t").startswith(" "):
                bad += 1
                c.fail(f"{rel(path)}:{lineno}", "用空格缩进，应使用 Tab")
        if "&&" in text or "||" in text:
            bad += 1
            c.fail(rel(path), "使用 && 或 ||，应使用 and / or")
    if bad == 0:
        c.ok(f"{len(scripts)} 个脚本：Tab 缩进 / 行宽 <= {MAX_GD_LINE} / 无 && ||")
    print()


def run_godot(binary: Path, args: list[str], env: dict[str, str], timeout: int) -> tuple[int, str]:
    result = subprocess.run(
        [str(binary), *args],
        cwd=ROOT,
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    return result.returncode, (result.stdout or "") + (result.stderr or "")


def godot_errors(output: str) -> list[str]:
    return [
        line for line in output.splitlines()
        if line.lstrip().startswith(("ERROR:", "SCRIPT ERROR:"))
    ]


def godot_log_path() -> Path:
    """失败后仍能查看的日志：优先放仓库 _backup/，不可写时退回系统临时目录。"""
    preferred = ROOT / "_backup" / "check-godot.log"
    try:
        preferred.parent.mkdir(parents=True, exist_ok=True)
        return preferred
    except OSError:
        return Path(tempfile.gettempdir()) / "check-godot.log"


def read_log_tail(log_path: Path, limit: int = 8000) -> str:
    """读 Godot 日志末尾。进程被超时杀掉后，这是唯一还能拿到的现场。"""
    try:
        with log_path.open("rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - limit))
            return f.read().decode("utf-8", errors="replace")
    except OSError:
        return ""


def replay_command(binary: Path, args: list[str]) -> str:
    return " ".join(
        f'"{part}"' if " " in part else part for part in [str(binary), *args]
    )


def failure_detail(
    output: str,
    log_path: Path,
    replay: str,
    errors: list[str] | None = None,
) -> str:
    """把失败摘要、失败断言、引擎错误、复现命令和日志路径压成一段说明。"""
    lines = [ANSI_RE.sub("", line).rstrip() for line in output.splitlines()]
    fails = [line.strip() for line in lines if line.strip().startswith("[FAIL]")]
    if errors is None:
        errors = godot_errors(output)
    errors = [ANSI_RE.sub("", line).strip() for line in errors]
    summary = [line.strip() for line in lines if "结果：" in line]

    picked: list[str] = []
    for line in [*fails, *errors]:
        if line not in picked:
            picked.append(line)
    if not picked:
        picked = [line.strip() for line in lines if line.strip()][-MAX_DIAG_LINES:]
    truncated = len(picked) > MAX_DIAG_LINES
    picked = [line[:400] for line in picked[:MAX_DIAG_LINES]]

    head: list[str] = []
    if summary:
        head.append(summary[-1])
    if fails:
        head.append(f"失败断言 {len(fails)} 条")
    if errors:
        head.append(f"引擎错误 {len(errors)} 行")
    parts = [*head, "", *picked] if picked else head
    if truncated:
        parts.append(f"...（仅显示前 {MAX_DIAG_LINES} 行）")
    parts.append(f"复现：{replay}")
    try:
        shown = log_path.relative_to(ROOT).as_posix()
    except ValueError:
        shown = str(log_path)
    parts.append(f"完整日志：{shown}")
    return "\n".join(parts)


def readme_assertion_baseline() -> int | None:
    """README 的冒烟基线；缺失时返回 None，由调用方报失败。"""
    try:
        text = (ROOT / "README.md").read_text(encoding="utf-8")
    except OSError:
        return None
    match = re.search(r"当前基线为\s*\*\*(\d+)\s*项断言通过", text)
    return int(match.group(1)) if match else None


def check_godot(c: Checker, binary: Path) -> None:
    print(f"Godot 冒烟（{binary}）")
    env = os.environ.copy()
    log_path = godot_log_path()
    temp = tempfile.TemporaryDirectory(prefix="salvation-check-")
    try:
        env["SALVATION_SAVE_DIR"] = str(Path(temp.name) / "save")
        base = ["--headless", "--path", "game", "--log-file", str(log_path)]

        def run_step(label: str, step_args: list[str]) -> tuple[int, str] | None:
            try:
                return run_godot(binary, step_args, env, GODOT_TIMEOUT_SECONDS)
            except subprocess.TimeoutExpired:
                # 进程被超时杀掉时 stdout 往往还没刷出来；--log-file 是逐行写的，优先读它。
                detail = failure_detail(
                    read_log_tail(log_path),
                    log_path,
                    replay_command(binary, step_args),
                )
                c.fail(
                    label,
                    f"运行超过 {GODOT_TIMEOUT_SECONDS} 秒\n{detail}",
                )
                return None

        def fail_step(
            label: str,
            step_args: list[str],
            code: int,
            out: str,
            errors: list[str] | None = None,
        ) -> None:
            detail = failure_detail(
                out, log_path, replay_command(binary, step_args), errors,
            )
            c.fail(label, f"退出码 {code}\n{detail}")

        import_args = [*base, "--import"]
        result = run_step("Godot 资源导入", import_args)
        if result is None:
            return
        code, out = result
        import_errors = godot_errors(out)
        editor_settings = [
            line for line in import_errors
            if "/godot/editor_settings-" in line.lower().replace("\\", "/")
        ]
        errors = [line for line in import_errors if line not in editor_settings]
        if editor_settings:
            c.warn("Godot 编辑器设置", "个人编辑器设置读取失败")
        if code != 0 or errors:
            fail_step("Godot 资源导入", import_args, code, out, errors)
            return
        c.ok("Godot 资源导入")

        smoke_args = [*base, "res://tests/smoke_test.tscn"]
        result = run_step("冒烟测试", smoke_args)
        if result is None:
            return
        code, out = result
        summary = re.search(r"结果：(\d+) 通过 / 0 失败", out)
        errors = godot_errors(out)
        if code == 0 and summary and not errors:
            count = int(summary[1])
            baseline = readme_assertion_baseline()
            if baseline is None:
                c.fail(
                    "断言基线",
                    "README.md 缺少『当前基线为 **N 项断言通过』，"
                    "无法核对冒烟数字",
                )
            elif baseline != count:
                c.fail(
                    "断言基线",
                    f"README 写 {baseline} 条，冒烟实际 {count} 条；"
                    "改断言时请同步 README",
                )
            else:
                c.ok(f"冒烟测试通过（{count} 条断言，README 基线一致）")
        else:
            fail_step("冒烟测试", smoke_args, code, out, errors)

        for scene, frames in (
            ("res://scenes/levels/level.tscn", 300),
            ("res://scenes/ui/title.tscn", 120),
        ):
            scene_args = [*base, scene, "--quit-after", str(frames)]
            result = run_step(scene, scene_args)
            if result is None:
                return
            code, out = result
            errors = godot_errors(out)
            if code == 0 and not errors:
                c.ok(f"{scene} 跑 {frames} 帧无运行错误")
            else:
                fail_step(scene, scene_args, code, out, errors)
    finally:
        try:
            temp.cleanup()
        except OSError as exc:
            c.warn("临时存档目录清理", str(exc))
    print()


def resolve_godot(explicit: Path | None) -> Path | None:
    """显式路径优先。未指定路径时才查找 PATH。"""
    if explicit is not None:
        return explicit.resolve()
    env = os.environ.get("GODOT_BIN", "").strip()
    if env:
        return Path(env).resolve()
    for name in ("godot", "godot4", "godot.exe", "godot4.exe"):
        found = shutil.which(name)
        if found:
            return Path(found).resolve()
    return None


def main() -> int:
    if sys.platform == "win32":
        # 控制台默认 GBK，中文输出在 Windows Terminal / 管道里统一成 UTF-8
        for stream in (sys.stdout, sys.stderr):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except (AttributeError, OSError):
                pass

    parser = argparse.ArgumentParser(description="仓库门禁检查")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--godot", action="store_true", help="同时导入资源并运行 Godot 检查")
    mode.add_argument("--fast", action="store_true", help="只跑静态检查（默认模式）")
    parser.add_argument("--godot-bin", type=Path, help="Godot 可执行文件路径，与 --godot 同用")
    args = parser.parse_args()
    if args.godot_bin is not None and not args.godot:
        parser.error("--godot-bin 需与 --godot 一起使用")

    print(f"仓库：{ROOT}\n")
    c = Checker()
    check_python(c)
    check_json(c)
    check_text_hygiene(c)
    check_gdscript(c)

    if args.godot:
        binary = resolve_godot(args.godot_bin)
        if binary is None or not binary.is_file():
            c.fail("Godot", f"找不到可执行文件 {binary or 'Godot'}。请用 --godot-bin 或 GODOT_BIN 指定")
        else:
            try:
                check_godot(c, binary)
            except subprocess.TimeoutExpired as exc:
                c.fail("Godot", f"运行超时（{exc.timeout} 秒）")
            except OSError as exc:
                c.fail("Godot", f"无法运行检查：{exc}")

    print("=" * 60)
    print(f"通过 {c.passed} 项，失败 {len(c.failures)} 项，警告 {len(c.warnings)} 项")
    for item in c.failures:
        print(f"  FAIL  {item}")
    for item in c.warnings:
        print(f"  warn  {item}")
    return 0 if not c.failures else 1


if __name__ == "__main__":
    sys.exit(main())
