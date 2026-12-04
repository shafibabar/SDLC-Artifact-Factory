"""Shared helpers for the SDLC memory engine.

Conventions ported from OpenViking (openviking/core/context.py, directories.py,
openviking_cli/utils/uri.py) but reimplemented locally with no dependency on
the OpenViking repo/service:

- Every retrievable unit is a "context" addressed by a URI: sdlc://<scope>/<path>
  scopes: product | research | skills
- level 0 = abstract (one-liner), level 1 = overview (short paragraph),
  level 2 = detail (full content).
- State lives under <repo_root>/.sdlc-memory/, created in whichever repo this
  plugin is enabled in -- never inside the plugin's own repo.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import sys
from pathlib import Path
from typing import Any, Optional

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from sdlc_project import MEMORY_DIRNAME, find_project_root, has_product, memory_allowed  # noqa: E402

DEFAULT_CONFIG: dict[str, Any] = {
    "half_life_days": 7.0,
    "score_propagation_alpha": 0.7,
    "hotness_alpha": 0.25,
    "max_parallel_child_searches": 4,
    "max_convergence_rounds": 3,
    "candidate_limit": 40,
    "result_limit": 10,
    "embedding_model": "BAAI/bge-small-en-v1.5",
    "rerank_model": "Xenova/ms-marco-MiniLM-L-6-v2",
    "embedding_dim": 384,
}


def find_repo_root(start: Optional[str] = None) -> Path:
    """The consuming project's root, never the plugin's own: the same rule every
    hook uses (scripts/sdlc_project.py).

    Hook processes are launched by Claude Code with cwd set to the PLUGIN's
    own directory, not the project being worked on (confirmed by live
    testing -- see scripts/post-artifact-created.sh's comment) -- so hook
    scripts pass the real project root explicitly, via SDLC_MEMORY_REPO_ROOT.
    """
    env_root = os.environ.get("SDLC_MEMORY_REPO_ROOT")
    if env_root:
        return Path(env_root).resolve()
    return find_project_root(start)


def memory_root(repo_root: Optional[Path] = None) -> Path:
    root = repo_root or find_repo_root()
    return root / MEMORY_DIRNAME


# Same marker and entries scripts/memory/bootstrap.sh writes, so whichever runs
# first adds them once. The durable memory (.sdlc-memory/tree/**) is meant to be
# committed; the venv and the derived index are not.
GITIGNORE_MARKER = "# sdlc-memory (added by SDLC-Artifact-Factory's memory engine)"
GITIGNORE_ENTRIES = (".sdlc-memory/.venv/", ".sdlc-memory/index.db")


def ensure_memory_dir(repo_root: Optional[Path] = None) -> Path:
    """Create .sdlc-memory/ and, in a project that holds a product, the
    .gitignore entries for its local-only files (#1258: the index used to appear
    before .gitignore did). Refuses to create anything in any other project
    (#1568): only a product, or a .sdlc-memory/ that already exists."""
    root = repo_root or find_repo_root()
    if not memory_allowed(root):
        raise RuntimeError(f"{root} holds no product and has no {MEMORY_DIRNAME}/")
    mem = root / MEMORY_DIRNAME
    if has_product(root):
        gitignore = root / ".gitignore"
        try:
            existing = gitignore.read_text() if gitignore.exists() else ""
            if GITIGNORE_MARKER not in existing:
                block = "\n".join((GITIGNORE_MARKER, *GITIGNORE_ENTRIES)) + "\n"
                sep = "" if not existing or existing.endswith("\n\n") else ("\n" if existing.endswith("\n") else "\n\n")
                gitignore.write_text(existing + sep + block)
        except OSError:
            pass  # read-only checkout: memory still works, the user just sees untracked files
    mem.mkdir(parents=True, exist_ok=True)
    return mem


def tree_root(repo_root: Optional[Path] = None) -> Path:
    return memory_root(repo_root) / "tree"


def db_path(repo_root: Optional[Path] = None) -> Path:
    return memory_root(repo_root) / "index.db"


def config_path(repo_root: Optional[Path] = None) -> Path:
    return memory_root(repo_root) / "config.json"


def load_config(repo_root: Optional[Path] = None) -> dict[str, Any]:
    cfg_path = config_path(repo_root)
    cfg = dict(DEFAULT_CONFIG)
    if cfg_path.exists():
        try:
            cfg.update(json.loads(cfg_path.read_text()))
        except Exception:
            pass
    return cfg


def ensure_config(repo_root: Optional[Path] = None) -> dict[str, Any]:
    cfg_path = config_path(repo_root)
    ensure_memory_dir(repo_root)
    if not cfg_path.exists():
        cfg_path.write_text(json.dumps(DEFAULT_CONFIG, indent=2) + "\n")
    return load_config(repo_root)


def context_id(uri: str, level: int) -> str:
    """Deterministic id, mirroring OpenViking's L0/L1/L2 id derivation
    (openviking/storage/vector_ids.py): the .abstract.md / .overview.md
    sidecar path is hashed for L0/L1, the raw uri for L2."""
    if level == 0:
        seed = f"{uri}/.abstract.md"
    elif level == 1:
        seed = f"{uri}/.overview.md"
    else:
        seed = uri
    return hashlib.md5(seed.encode("utf-8")).hexdigest()


_SAFE_SEGMENT = re.compile(r"[^A-Za-z0-9._-]+")


def sanitize_segment(segment: str) -> str:
    return _SAFE_SEGMENT.sub("-", segment).strip("-") or "item"


def uri_parent(uri: str) -> Optional[str]:
    scheme, _, rest = uri.partition("://")
    if "/" not in rest.rstrip("/"):
        return None
    parent_rest = rest.rstrip("/").rsplit("/", 1)[0]
    if not parent_rest:
        return None
    return f"{scheme}://{parent_rest}"


_BLOCK_SCALAR_RE = re.compile(r"^[>|][+-]?\d*$")


def parse_frontmatter(text: str) -> tuple[dict[str, Any], str]:
    """Minimal YAML-frontmatter parser (key: value pairs, plus YAML block
    scalars -- `>` folded and `|` literal -- since 186/187 of this plugin's
    real skills author `description: >` multi-line blocks; without this,
    every such field parses to the literal string ">" and retrieval quality
    collapses across virtually the whole skill corpus). Returns (fields, body)."""
    if not text.startswith("---"):
        return {}, text
    end = text.find("\n---", 3)
    if end == -1:
        return {}, text
    raw = text[3:end].strip("\n")
    body = text[end + 4 :].lstrip("\n")
    fields: dict[str, Any] = {}
    lines = raw.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i]
        i += 1
        if not line.strip() or line.strip().startswith("#") or ":" not in line:
            continue
        key_indent = len(line) - len(line.lstrip(" "))
        key, _, value = line.partition(":")
        key = key.strip()
        value = value.strip()

        if _BLOCK_SCALAR_RE.match(value):
            folded = value.startswith(">")
            block_lines: list[str] = []
            while i < len(lines):
                nxt = lines[i]
                if nxt.strip() == "":
                    i += 1
                    continue
                nxt_indent = len(nxt) - len(nxt.lstrip(" "))
                if nxt_indent <= key_indent:
                    break
                block_lines.append(nxt.strip())
                i += 1
            fields[key] = " ".join(block_lines) if folded else "\n".join(block_lines)
        elif value.startswith("[") and value.endswith("]"):
            items = [v.strip().strip("'\"") for v in value[1:-1].split(",") if v.strip()]
            fields[key] = items
        else:
            fields[key] = value.strip("'\"")
    return fields, body


def first_paragraph(body: str, max_chars: int = 500) -> str:
    for para in re.split(r"\n\s*\n", body.strip()):
        para = para.strip()
        if para and not para.startswith("#"):
            return para[:max_chars]
    stripped = body.strip()
    return stripped[:max_chars]
