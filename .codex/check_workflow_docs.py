"""Check new workflow details, affected links and probe paths. Python 3.9+."""
import argparse
from collections import defaultdict
from datetime import date
import os
from pathlib import Path
import posixpath
import re
import subprocess
from urllib.parse import unquote

# Only exact, pre-existing files verified before adoption. No directory exclusions.
LEGACY_DETAILS = set()
DOCS = "docs/"
PROGRESS = "docs/progress.md"
DETAIL = re.compile(r"(\d{4}-\d{2}-\d{2})-(T-\d{3,})-.+\.md$")
FIELDS = "id task title type status created updated owner related".split()
PROBE = "docs/prototypes/"
RESERVED = {".agent-prototypes", "agent-prototypes", ".probe-workspace", ".prototype-code"}


# Match workflow placeholders while leaving unrelated template examples alone.
UNFILLED = re.compile(
    r"\{\{(?:record_number|task_number|title|created_date|updated_date|owner|"
    r"users_scenario_outcome_and_links|evidence_constraints_and_costs|"
    r"alternatives_and_reasons_for_rejection|observable_review_triggers|"
    r"[^{}\n]*[\u4e00-\u9fff][^{}\n]*)\}\}"
)


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args])


def names(root, *args):
    return {os.fsdecode(n) for n in git(root, *args).split(b"\0") if n}


def metadata(text):
    if not text.startswith("---\n"):
        return {}
    raw, sep, _ = text[4:].partition("\n---\n")
    if not sep:
        return {}
    return {k: v.strip().strip("'\"") for k, v in
            re.findall(r"^([a-z_]+):[ \t]*([^\n]*)$", raw, re.M)}


def missing_adr(text):
    sections = re.split(r"^##[ \t]+([^\n]+)\n", text, flags=re.M)
    filled = {title.strip().lower() for title, body in zip(sections[1::2], sections[2::2])
              if re.sub(r"<!--.*?-->", "", body, flags=re.S).strip()}
    return [s for s in ("Why", "Reject", "Revisit When") if s.lower() not in filled]


def check_docs(root, changed, added, staged=False):
    problems = []
    reserved = {name for name in changed if set(Path(name).parts) & RESERVED}
    tracked = names(root, "ls-files", "--cached", "-z") if reserved and staged else set()
    for name in reserved:
        if (name in tracked if staged else (root / name).exists()):
            problems.append(f"{name} 实验工作区不能进入仓库")
    # Any Markdown deletion can break a guide outside the documentation tree.
    if not any(n.startswith(DOCS) or n.endswith(".md") for n in changed):
        return problems
    paths = names(root, "ls-files", "-z", "--cached", *(["--others", "--exclude-standard"] if not staged else []))
    if not staged:
        paths = {n for n in paths if (root / n).exists() or (root / n).is_symlink()}
    symlinks = set()
    if staged:
        symlinks = {os.fsdecode(row.partition(b"\t")[2]) for row in
                    git(root, "ls-files", "-s", "-z", "--", DOCS, ":(glob)**/AGENTS.md").split(b"\0") if row.startswith(b"120000 ")}
    ids = defaultdict(list)
    docs = {}
    for name in sorted(paths):
        if not name.startswith(DOCS) and Path(name).name != "AGENTS.md":
            continue
        path = root / name
        if name in symlinks or (not staged and (path.is_symlink() or not path.resolve().is_relative_to(root))):
            if name in changed and name.startswith(PROBE):
                problems.append(f"{name} 探针结论不允许软链接")
            continue
        if not name.endswith(".md"):
            if name in changed and name.startswith(PROBE):
                problems.append(f"{name} 探针目录只允许 Markdown 结论")
            continue
        if not staged and not path.is_file():
            continue
        text = (git(root, "show", ":" + name) if staged else path.read_bytes()).decode("utf-8-sig", "replace").replace("\r\n", "\n")
        fields = {} if path.name == "AGENTS.md" else metadata(text)
        docs[name] = (text, fields)
        if fields.get("id"):
            ids[fields["id"]].append(name)
    for key, files in ids.items():
        if len(files) > 1 and (set(files) & changed):
            problems.append(f"重复文档 ID {key} " + ", ".join(files))
    tasks = re.findall(r"^##[ \t]+(T-\d{3,})(?=\s|$)", docs.get(PROGRESS, ("", {}))[0], re.M)
    if PROGRESS in changed and len(tasks) != len(set(tasks)):
        problems.append(f"{PROGRESS} 重复任务编号")
    for name, (text, fields) in docs.items():
        path = Path(name)
        new = name in added and name not in LEGACY_DETAILS and len(path.parts) >= 3 and path.name not in ("AGENTS.md", "README.md")
        if new:
            match = DETAIL.fullmatch(path.name)
            if not match:
                problems.append(f"{name} 请用 YYYY-MM-DD-T-编号-名称.md")
            missing = [k for k in FIELDS if not fields.get(k)]
            if missing:
                problems.append(f"{name} 缺少元数据 " + ", ".join(missing))
            if UNFILLED.search(text):
                problems.append(f"{name} 仍有未填模板变量")
            if match and (match[1] != fields.get("created") or match[2] != fields.get("task")):
                problems.append(f"{name} 文件名与 created 或 task 不一致")
            if fields.get("task") not in tasks:
                problems.append(f"{name} 请关联进度中的任务")
            try:
                if date.fromisoformat(fields.get("updated", "")) < date.fromisoformat(fields.get("created", "")):
                    raise ValueError
            except ValueError:
                problems.append(f"{name} 日期无效或顺序错误")
        if name in changed:
            if name.startswith(PROBE) and re.search(r"(?m)^\s*(?:```|~~~)", text):
                problems.append(f"{name} 探针报告只保存文字结论，移除代码块")
            if (new or (name not in LEGACY_DETAILS and DETAIL.fullmatch(path.name) and fields.get("created"))) and (
                    fields.get("type") == "architecture-decision" or fields.get("id", "").startswith("ADR-")):
                missing = missing_adr(text)
                if missing:
                    problems.append(f"{name} 缺少决策内容 " + ", ".join(missing))
        prose = re.sub(r"(?ms)^(```|~~~).*?^\1[^\n]*$", "", text)
        prose = re.sub(r"`[^`\n]*`", "", prose)
        for target in re.findall(r"\]\(([^)\n]+)\)", prose):
            dest = unquote(target.split("#")[0].strip("<>"))
            if not dest or dest.startswith("/") or re.match(r"^[a-z]+:", dest):
                continue
            ref = posixpath.normpath(posixpath.join(str(path.parent), dest))
            if ref.endswith(".md") and ref not in paths and (name in changed or ref in changed):
                problems.append(f"{name} 链接失效 {ref}")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staged", required=True, action="store_true")
    parser.parse_args()
    root = Path(os.fsdecode(git(".", "rev-parse", "--show-toplevel")).rstrip("\n")).resolve()
    diff = ("diff", "--cached", "--name-only", "--no-renames", "-z")
    changed = names(root, *diff)
    added = names(root, *diff, "--diff-filter=A")
    problems = check_docs(root, changed, added, staged=True)
    if problems:
        print("\n".join(problems))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
