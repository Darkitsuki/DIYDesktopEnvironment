#!/usr/bin/env python3
"""Minimalist single-line Codex-style statusline for Antigravity CLI."""

import json
import os
import re
import subprocess
import sys
from typing import Any

RESET = "\033[0m"


def fg(r: int, g: int, b: int) -> str:
    """Return 24-bit ANSI foreground escape sequence."""
    return f"\033[38;2;{r};{g};{b}m"


# Catppuccin Mocha palette
YELLOW = fg(249, 226, 175)    # #f9e2af - Model & effort
OVERLAY0 = fg(108, 112, 134)  # #6c7086 - Separator
GREEN = fg(166, 227, 161)     # #a6e3a1 - Working directory & git branch
PINK = fg(245, 194, 231)      # #f5c2e7 - Quota / context remaining
RED = fg(243, 139, 168)       # #f38ba8 - Low quota / context (< 20% left)

SEP_PLAIN = " · "
SEP_COLOR = f"{OVERLAY0}{SEP_PLAIN}{RESET}"
EFFORT_SUFFIX_RE = re.compile(r"\s*\((low|medium|high|xhigh|max)\)\s*$", re.IGNORECASE)


def clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def format_pct(pct: float) -> str:
    """Format percentage concisely, keeping one decimal below 10%."""
    pct = clamp(pct, 0.0, 100.0)
    if 0.0 < pct < 10.0:
        return f"{pct:.1f}%"
    return f"{round(pct)}%"


def shorten_cwd(path: str, max_parts: int | None = None) -> str:
    """Replace $HOME with ~ and optionally compact deep paths."""
    if not path:
        return "~"
    home = os.path.expanduser("~")
    if path == home:
        short = "~"
    elif home and path.startswith(home + os.sep):
        short = "~" + path[len(home):]
    else:
        short = path

    if max_parts is not None:
        parts = [p for p in short.split("/") if p]
        if len(parts) > max_parts:
            tail = "/".join(parts[-max_parts:])
            return f"~/{tail}" if short.startswith("~/") and len(parts) <= max_parts + 1 else f"…/{tail}"
    return short


def has_git_ancestor(path: str) -> bool:
    """Check quickly in pure Python whether path sits inside a git repository."""
    cur = os.path.abspath(path)
    while True:
        if os.path.exists(os.path.join(cur, ".git")):
            return True
        parent = os.path.dirname(cur)
        if parent == cur:
            return False
        cur = parent


def detect_git_branch(payload: dict[str, Any], cwd: str) -> str:
    """Resolve current git branch from payload or fast git rev-parse (<=50ms)."""
    vcs = payload.get("vcs")
    if isinstance(vcs, dict):
        branch = str(vcs.get("branch") or "").strip()
        if branch:
            return branch

    if not cwd or not os.path.isdir(cwd):
        return ""
    if not (isinstance(vcs, dict) and vcs.get("type") == "git") and not has_git_ancestor(cwd):
        return ""

    try:
        res = subprocess.run(
            ["git", "-C", cwd, "rev-parse", "--abbrev-ref", "HEAD"],
            capture_output=True,
            text=True,
            timeout=0.05,
            check=False,
        )
        if res.returncode == 0:
            branch = res.stdout.strip()
            if branch and branch != "HEAD":
                return branch
    except Exception:
        pass
    return ""


def format_model(payload: dict[str, Any]) -> str:
    """Format '<Model Name> <effort>' without duplicating footer cycle_mode."""
    model = payload.get("model")
    if isinstance(model, dict):
        raw_name = str(model.get("display_name") or model.get("id") or "").strip()
        effort = str(model.get("effort") or "").strip().lower()
        if not raw_name:
            return ""
        if effort:
            clean_name = EFFORT_SUFFIX_RE.sub("", raw_name).strip()
            return f"{clean_name} {effort}"
        return raw_name
    if isinstance(model, str):
        return model.strip()
    return ""


def active_model_group(payload: dict[str, Any]) -> str:
    """Infer active quota group ('gemini' or '3p') from selected model."""
    model = payload.get("model")
    if isinstance(model, dict):
        text = f"{model.get('id') or ''} {model.get('display_name') or ''}".lower()
    elif isinstance(model, str):
        text = model.lower()
    else:
        text = ""
    if any(tok in text for tok in ("claude", "gpt", "3p")):
        return "3p"
    return "gemini"


def bucket_group_and_window(bucket_id: str) -> tuple[str, int, str]:
    """Map quota bucket ID to (group, window_order, display_label)."""
    low = bucket_id.lower()
    if low.startswith("gemini"):
        group, prefix = "gemini", "G"
    elif low.startswith("3p") or "claude" in low or "gpt" in low:
        group, prefix = "3p", "C"
    elif "credit" in low:
        group, prefix = "credits", ""
    else:
        group, prefix = "other", ""

    if "5h" in low:
        win_order, win_label = 0, "5h"
    elif "daily" in low or "24h" in low:
        win_order, win_label = 1, "24h"
    elif "weekly" in low or "7d" in low:
        win_order, win_label = 2, "7d"
    elif "credit" in low:
        win_order, win_label = 4, "credits"
    else:
        win_order, win_label = 3, low.removeprefix("gemini-").removeprefix("3p-")[:10]

    label = f"{prefix} {win_label}".strip()
    return group, win_order, label


def extract_usage_items(
    payload: dict[str, Any],
) -> tuple[tuple[str, str, float, bool] | None, list[tuple[str, str, float, bool]]]:
    """Extract context item and sorted quota items: (group, label, val, is_fraction)."""
    ctx_item: tuple[str, str, float, bool] | None = None
    ctx = payload.get("context_window")
    if isinstance(ctx, dict):
        rem = ctx.get("remaining_percentage")
        used = ctx.get("used_percentage")
        rem_pct: float | None = None
        if isinstance(rem, (int, float)):
            rem_pct = clamp(float(rem), 0.0, 100.0)
        elif isinstance(used, (int, float)):
            rem_pct = clamp(100.0 - float(used), 0.0, 100.0)
        if rem_pct is not None:
            ctx_item = ("ctx", "ctx", rem_pct, True)

    active_group = active_model_group(payload)
    quota_entries: list[tuple[int, int, str, str, str, float, bool]] = []
    quota = payload.get("quota")
    if isinstance(quota, dict):
        for bucket_id, info in quota.items():
            if not isinstance(info, dict) or info.get("disabled") is True:
                continue
            group, win_order, label = bucket_group_and_window(str(bucket_id))
            group_prio = 0 if group == active_group else (1 if group in ("gemini", "3p") else 2)
            if info.get("remaining_fraction") is not None:
                rem_pct = clamp(float(info["remaining_fraction"]) * 100.0, 0.0, 100.0)
                quota_entries.append((group_prio, win_order, str(bucket_id), group, label, rem_pct, True))
            elif info.get("remaining_amount") is not None:
                amount = float(info["remaining_amount"])
                if amount > 0:
                    quota_entries.append((group_prio, win_order, str(bucket_id), group, label, amount, False))

    quota_entries.sort(key=lambda item: (item[0], item[1], item[2]))
    quota_items = [(group, label, val, is_frac) for _, _, _, group, label, val, is_frac in quota_entries]
    return ctx_item, quota_items


def render_usage_segment(label: str, val: float, is_frac: bool, with_left: bool = True) -> tuple[str, str]:
    """Render a single usage segment returning (plain_text, colored_text)."""
    if is_frac:
        suffix = " left" if with_left else ""
        plain = f"{label} {format_pct(val)}{suffix}"
        color = RED if val < 20.0 else PINK
    else:
        amt = f"{int(val)}" if val.is_integer() else f"{val:.1f}"
        plain = f"{label} {amt}"
        color = PINK
    return plain, f"{color}{plain}{RESET}"


def assemble_line(segments: list[tuple[str, str]]) -> tuple[str, str]:
    """Join (plain, colored) segments with ' · '."""
    non_empty = [(p, c) for p, c in segments if p]
    if not non_empty:
        return "", ""
    plain = SEP_PLAIN.join(p for p, _ in non_empty)
    colored = SEP_COLOR.join(c for _, c in non_empty)
    return plain, colored


def build_statusline(payload: dict[str, Any]) -> str:
    """Build single-line Codex-style statusline fitted to terminal_width."""
    cols = int(payload.get("terminal_width") or 120)
    max_len = max(24, cols - 2)

    ws = payload.get("workspace")
    raw_cwd = str((ws.get("current_dir") if isinstance(ws, dict) else None) or payload.get("cwd") or "").strip()
    branch = detect_git_branch(payload, raw_cwd)

    model_text = format_model(payload)
    model_seg = (model_text, f"{YELLOW}{model_text}{RESET}") if model_text else ("", "")

    def make_cwd_seg(compact_path: bool = False) -> tuple[str, str]:
        path_str = shorten_cwd(raw_cwd, max_parts=1 if compact_path else None)
        text = f"{path_str} ({branch})" if branch else path_str
        return text, f"{GREEN}{text}{RESET}"

    ctx_item, quota_items = extract_usage_items(payload)
    active_group = active_model_group(payload)
    primary_items = [q for q in quota_items if q[0] == active_group] or quota_items

    def fmt_items(items: list[tuple[str, str, float, bool]], primary_left: bool, secondary_left: bool) -> list[tuple[str, str]]:
        return [
            render_usage_segment(label, val, is_frac, with_left=(primary_left if grp == active_group else secondary_left))
            for grp, label, val, is_frac in items
        ]

    candidates: list[list[tuple[str, str]]] = []
    ctx_seg = [render_usage_segment(ctx_item[1], ctx_item[2], ctx_item[3], with_left=True)] if ctx_item else []

    # 0. Full: Model · cwd (branch) · ctx % left · all quotas with 'left'
    candidates.append([model_seg, make_cwd_seg(False)] + ctx_seg + fmt_items(quota_items, True, True))

    # 1. Keep ctx + all quotas, drop 'left' on secondary group
    if quota_items:
        candidates.append([model_seg, make_cwd_seg(False)] + ctx_seg + fmt_items(quota_items, True, False))
        # 2. Drop ctx, keep all quotas (primary with 'left', secondary compact)
        candidates.append([model_seg, make_cwd_seg(False)] + fmt_items(quota_items, True, False))
        # 3. Active model group quotas only (+ 'left')
        candidates.append([model_seg, make_cwd_seg(False)] + fmt_items(primary_items, True, True))

    # 4. Lowest/most critical bucket only
    frac_quotas = [q for q in quota_items if q[3]]
    critical = min(frac_quotas, key=lambda q: q[2]) if frac_quotas else (quota_items[0] if quota_items else ctx_item)
    if critical:
        crit_seg_left = render_usage_segment(critical[1], critical[2], critical[3], with_left=True)
        crit_seg_short = render_usage_segment(critical[1], critical[2], critical[3], with_left=False)
        candidates.append([model_seg, make_cwd_seg(False), crit_seg_left])
        candidates.append([model_seg, make_cwd_seg(True), crit_seg_short])
        candidates.append([model_seg, crit_seg_short])

    for segs in candidates:
        plain, colored = assemble_line(segs)
        if plain and len(plain) <= max_len:
            return colored

    plain, colored = assemble_line(candidates[-1])
    if len(plain) <= max_len:
        return colored
    return plain[: max_len - 1] + "…"


def main() -> int:
    try:
        raw = sys.stdin.read()
        if not raw.strip():
            return 0
        payload = json.loads(raw)
        if not isinstance(payload, dict):
            return 0
        line = build_statusline(payload)
        if line:
            sys.stdout.write(line.replace("\n", " ") + "\n")
    except Exception:
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
