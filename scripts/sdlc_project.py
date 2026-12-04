#!/usr/bin/env python3
"""sdlc_project.py — what every hook, the phase gate, product-state.py and the
memory engine share: where the project root is, whether it holds a product, how
a hook reads its event, and how the product registry is written (#1568).

A hook acts only in a project that holds a product:
<project root>/artifacts/<product>/_manifest.json (written by
`product-state.py init`, which /sdlc-start runs before any artifact exists).

The project root of a path is:
  1. SDLC_PRODUCT_ROOT, when set;
  2. else the nearest folder at or above it that holds .git;
  3. else (no git) the nearest folder at or above it that holds a product;
  4. else the path itself.

scripts/preflight-tools.sh repeats rules 2 and 3 in Bash, because it has to run
without python3: change both together.

Standard library only, Python 3.8 or newer. Run directly:
  sdlc_project.py root [path]    print the project root
  sdlc_project.py memory [path]  exit 0 when the memory engine may write there
"""
from __future__ import annotations

import contextlib
import json
import os
import sys
import tempfile
from pathlib import Path

MEMORY_DIRNAME = ".sdlc-memory"


def read_event() -> dict:
    """The hook event, from standard input. Never from a command-line argument:
    Linux caps one argument at 128 KB, and a hook that dies does not block.
    Returns {} for malformed input, so a hook fails open."""
    try:
        event = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
    except ValueError:
        return {}
    return event if isinstance(event, dict) else {}


def has_product(root: Path) -> bool:
    return any(Path(root).glob("artifacts/*/_manifest.json"))


def find_project_root(start=None) -> Path:
    env = os.environ.get("SDLC_PRODUCT_ROOT")
    if env:
        return Path(env).resolve()
    here = Path(os.path.abspath(str(start or os.getcwd())))
    chain = [here, *here.parents]
    for folder in chain:
        if (folder / ".git").exists():
            return folder
    for folder in chain:
        if has_product(folder):
            return folder
    return here


def locate(file_path: str, cwd: str = "."):
    """(project root of the file, the file's path below that root) — the second
    is None when the file is not below it. A relative file_path is taken from
    cwd. The root comes from the file's own location, not the session's."""
    path = (file_path or "").replace("\\", "/")
    if not os.path.isabs(path):
        path = os.path.join(cwd or ".", path)
    path = os.path.abspath(path)
    root = find_project_root(os.path.dirname(path))
    rel = os.path.relpath(path, str(root))
    if rel.startswith(".."):
        rel = os.path.relpath(os.path.realpath(path), os.path.realpath(str(root)))
    if rel == "." or rel == ".." or rel.startswith(".." + os.sep):
        return root, None
    return root, rel.replace(os.sep, "/")


def product_file(file_path: str, cwd: str = "."):
    """locate(), but None unless the file is inside a project holding a product."""
    if not file_path:
        return None
    root, rel = locate(file_path, cwd)
    if rel is None or not has_product(root):
        return None
    return root, rel


def memory_allowed(root: Path) -> bool:
    """The memory engine writes only where there is a product, or where its
    folder already exists. It never appears in any other project."""
    return (Path(root) / MEMORY_DIRNAME).is_dir() or has_product(root)


@contextlib.contextmanager
def registry_lock(product_dir: Path):
    """One writer of a product's _manifest.json at a time. The lock is on the
    product folder itself, so no lock file appears in the repository."""
    import fcntl  # macOS, Linux and WSL2 only

    fd = os.open(str(product_dir), os.O_RDONLY)
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
        except OSError as exc:  # a file system without locks: still record
            print(f"sdlc: could not lock {product_dir}: {exc}", file=sys.stderr)
        yield
    finally:
        os.close(fd)


def write_atomically(path: Path, text: str) -> None:
    """Replace a file in one step, so a killed hook never leaves half a registry."""
    path = Path(path)
    try:
        mode = path.stat().st_mode & 0o777
    except OSError:
        mask = os.umask(0)
        os.umask(mask)
        mode = 0o666 & ~mask
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".manifest-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, str(path))
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def main(argv: list) -> int:
    if not argv or argv[0] not in ("root", "memory"):
        print("usage: sdlc_project.py root|memory [path]", file=sys.stderr)
        return 2
    root = find_project_root(argv[1] if len(argv) > 1 else None)
    if argv[0] == "root":
        print(root)
        return 0
    return 0 if memory_allowed(root) else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
