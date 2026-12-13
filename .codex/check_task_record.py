"""Check project task records and remind Codex about unfinished work."""

from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
from check_workflow_docs import DOCS, check_docs


PROGRESS = "docs/progress.md"
TASK_DIRECTORY = "docs/tasks"
TASK_FILE = re.compile(r"(?:[0-9]{4}-[0-9]{2}-[0-9]{2}-)?(T-[0-9]{3,})-[^/]+\.md")
TASK_HEADING = re.compile(r"##\s+(T-[0-9]{3,})(?:\s|$)")
TASK_STATUS = re.compile(r"- (?:状态|Status)(?:[:：])? \*\*([^*]+)\*\*(.*)")
STATUS_NAMES = {
    "进行中": "进行中",
    "待收尾": "待收尾",
    "已完成": "已完成",
    "In progress": "进行中",
    "Pending closeout": "待收尾",
    "Completed": "已完成",
}
STATE_DIRECTORY = Path(".codex/task-record-state")
STATE_PREFIX = STATE_DIRECTORY.as_posix() + "/"


def git(directory, *arguments):
    return subprocess.check_output(["git", "-C", str(directory), *arguments])


def task_file_id(relative):
    directory, _, filename = relative.rpartition("/")
    match = TASK_FILE.fullmatch(filename) if directory == TASK_DIRECTORY else None
    return match.group(1) if match else None


def task_entry_hashes(relative, text, task):
    if task and text.startswith("---\n"):
        _, boundary, rest = text[4:].partition("\n---\n")
        if boundary:
            text = rest
    for raw_line in text.splitlines():
        line = " ".join(raw_line.split())
        if relative == PROGRESS and line.startswith("## "):
            heading = TASK_HEADING.match(line)
            task = heading.group(1) if heading else None
        elif task and line and not line.startswith(("#", "<!--")) and not TASK_STATUS.fullmatch(line):
            yield task, hashlib.sha256(f"{relative}\0{task}\0{line}".encode()).hexdigest()


def task_sections(text):
    tasks = {}
    for block in re.split(r"(?m)^##[ \t]+", text)[1:]:
        title, _, body = block.partition("\n")
        heading = TASK_HEADING.match("## " + title)
        if not heading:
            continue
        lines = [" ".join(line.split()) for line in body.splitlines() if line.strip()]
        statuses = [match for line in lines if (match := TASK_STATUS.fullmatch(line))]
        status, remaining = statuses[0].groups() if len(statuses) == 1 else ("", "")
        tasks[heading.group(1)] = {
            "status": STATUS_NAMES.get(status, ""),
            "remaining": remaining.strip(" .，。:：–—"),
            "fingerprint": hashlib.sha256("\n".join([title.strip(), *lines]).encode()).hexdigest(),
        }
    return tasks


def file_hash(path, mode):
    if stat.S_ISLNK(mode):
        return "link:" + hashlib.sha256(os.fsencode(os.readlink(path))).hexdigest()
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return f"{mode & stat.S_IXUSR}:{digest.hexdigest()}"


def snapshot(root):
    files = {}
    entries = Counter()
    entry_tasks = {}
    tasks = {}
    documents = {}
    candidates = git(root, "ls-files", "--cached", "--others", "--exclude-standard", "-z")
    for name in set(candidates.split(b"\0")) - {b""}:
        relative = os.fsdecode(name)
        if relative.startswith(STATE_PREFIX):
            continue
        path = root / relative
        try:
            mode = path.lstat().st_mode
            if not path.parent.resolve().is_relative_to(root):
                continue
            if relative.startswith(DOCS) and (stat.S_ISREG(mode) or stat.S_ISLNK(mode)):
                documents[relative] = file_hash(path, mode)
            task = task_file_id(relative)
            if relative == PROGRESS or task:
                if stat.S_ISREG(mode):
                    text = path.read_text(encoding="utf-8")
                    if relative == PROGRESS:
                        tasks = task_sections(text)
                    for task_id, entry in task_entry_hashes(relative, text, task):
                        entries[entry] += 1
                        entry_tasks[entry] = task_id
            elif stat.S_ISREG(mode) or stat.S_ISLNK(mode):
                files[relative] = documents.get(relative) or file_hash(path, mode)
        except FileNotFoundError:
            # Tracked files can be absent after deletion or a rename.
            continue
    return {"documents": documents, "files": files, "entries": dict(entries), "entry_tasks": entry_tasks, "tasks": tasks}


def uncommitted_paths(root):
    status = git(root, "--no-optional-locks", "status", "--porcelain=v1", "--untracked-files=all", "--no-renames", "-z")
    paths = {os.fsdecode(entry[3:]) for entry in status.split(b"\0") if entry}
    return {path for path in paths if not path.startswith(STATE_PREFIX)}


def uncommitted_records(root, tasks, dirty):
    completed = {task for task, details in tasks.items() if details["status"] == "已完成"}
    if not completed:
        return set()
    result = subprocess.run(
        ["git", "-C", str(root), "show", f"HEAD:{PROGRESS}"],
        capture_output=True, text=True, encoding="utf-8", check=False,
    )
    committed = task_sections(result.stdout) if result.returncode == 0 else {}
    dirty_details = {task for path in dirty if (task := task_file_id(path))}
    return completed & (dirty_details | {task for task in completed if committed.get(task) != tasks[task]})


def unfinished_tasks(tasks, uncommitted):
    return [
        task
        for task, details in sorted(tasks.items())
        if task in uncommitted or details["status"] in {"进行中", "待收尾"}
    ]


def save_snapshot(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as stream:
        temporary = Path(stream.name)
        json.dump(value, stream)
    try:
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def start_turn(event, root, state):
    if state.exists():
        return {}
    before = snapshot(root)
    dirty = uncommitted_paths(root)
    tasks = before["tasks"]
    unfinished = unfinished_tasks(tasks, uncommitted_records(root, tasks, dirty))
    before["unfinished"] = unfinished
    save_snapshot(state, before)

    session = hashlib.sha256(event["session_id"].encode()).hexdigest()
    reminder = root / STATE_DIRECTORY / f"reminder-{session}.json"
    if not unfinished and not dirty:
        reminder.unlink(missing_ok=True)
        return {}

    notice = f"任务收尾提醒（未完 {len(unfinished)} 项，未提交路径 {len(dirty)} 个）。详见 {PROGRESS}。"
    output = {"hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit",
        "additionalContext": notice + "\n如果本轮转入独立任务，开始前简短提醒用户，按项目指引分别记录和提交。",
    }}
    fingerprint = hashlib.sha256(notice.encode()).hexdigest()
    if not reminder.is_file() or reminder.read_text(encoding="utf-8") != json.dumps(fingerprint):
        save_snapshot(reminder, fingerprint)
        output["systemMessage"] = notice
    return output


def check(event, root):
    key = hashlib.sha256(f'{event["session_id"]}\0{event["turn_id"]}'.encode()).hexdigest()
    state = root / STATE_DIRECTORY / f"{key}.json"
    if event["hook_event_name"] == "UserPromptSubmit":
        return start_turn(event, root, state)

    if event["hook_event_name"] != "Stop" or not state.is_file():
        return {}

    before = json.loads(state.read_text(encoding="utf-8"))
    after = snapshot(root)
    new_entries = {
        after["entry_tasks"][entry]
        for entry, count in after["entries"].items()
        if count > before["entries"].get(entry, 0)
    }
    changed_files = {
        name for name in before["files"].keys() | after["files"].keys()
        if before["files"].get(name) != after["files"].get(name)
    }
    previous_tasks = before.get("tasks", {})
    tasks = after["tasks"]
    changed_status = {
        task for task, details in tasks.items()
        if (details["status"] or previous_tasks.get(task, {}).get("status"))
        and (details["status"], details["remaining"]) != (
            previous_tasks.get(task, {}).get("status"), previous_tasks.get(task, {}).get("remaining")
        )
    }
    touched = new_entries | changed_status
    previous_docs = before.get("documents", after["documents"])
    changed_docs = {name for name in set(previous_docs) | set(after["documents"])
                    if previous_docs.get(name) != after["documents"].get(name)}
    problems = check_docs(root, changed_docs | changed_files, set(after["documents"]) - set(previous_docs))
    if changed_files and not new_entries:
        problems.append(f"本轮有项目文件改动。请在 {PROGRESS} 或 {TASK_DIRECTORY}/ 补记实际改动和验证结果，同一任务沿用原编号。")
    missing_status = sorted(task for task in touched if not tasks.get(task, {}).get("status"))
    if missing_status:
        problems.append(f"{'、'.join(missing_status)} 需要在 {PROGRESS} 写明任务状态。")
    missing_remaining = sorted(
        task for task in touched & tasks.keys()
        if tasks[task]["status"] in {"进行中", "待收尾"} and not tasks[task]["remaining"]
    )
    if missing_remaining:
        problems.append(f"{'、'.join(missing_remaining)} 需要在状态行写明还差哪一步。")

    completed = {task for task in touched & tasks.keys() if tasks[task]["status"] == "已完成"}
    previously_unfinished = set(before.get("unfinished", []))
    awaiting_commit = {
        task for task in (previously_unfinished & tasks.keys()) - completed
        if tasks[task]["status"] == "已完成"
    }
    if completed or awaiting_commit:
        dirty = uncommitted_paths(root)
        records_pending = uncommitted_records(root, tasks, dirty)
        incomplete = completed & records_pending
        if completed == touched and changed_files & dirty:
            incomplete |= completed
        if incomplete:
            problems.append(
                f"{'、'.join(sorted(incomplete))} 仍有本轮改动或任务记录未提交。"
                "验收条件齐备时只提交本任务的改动和记录。还有剩余工作时保留待收尾状态。"
            )
        if not changed_files & dirty:
            completed |= awaiting_commit - records_pending

    if not problems:
        state.unlink(missing_ok=True)
        newly_closed = sorted(
            task for task in completed
            if previous_tasks.get(task, {}).get("status") != "已完成" or task in previously_unfinished
        )
        if newly_closed:
            return {"systemMessage": f"任务已收尾 {'、'.join(newly_closed)}。"}
        return {}

    message = "任务收尾检查。\n" + "\n".join(problems)
    if event.get("stop_hook_active"):
        state.unlink(missing_ok=True)
        return {"systemMessage": message}
    return {"decision": "block", "reason": message}


def main():
    try:
        event = json.load(sys.stdin)
        root = Path(os.fsdecode(git(event["cwd"], "rev-parse", "--show-toplevel")).rstrip("\n")).resolve()
        print(json.dumps(check(event, root), ensure_ascii=False))
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as error:
        print(json.dumps({"systemMessage": f"任务记录检查失败（{type(error).__name__}）。请在本轮核对任务记录。"}))


if __name__ == "__main__":
    main()
