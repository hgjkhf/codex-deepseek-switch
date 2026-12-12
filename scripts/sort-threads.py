#!/usr/bin/env python3
"""按 provider 把 Codex 对话归入对应的侧边栏分区。

用法：
    sort-threads.py            # 预览，不写入
    sort-threads.py --apply    # 实际写入（需先退出 Codex App）

分区依据 state_5.sqlite 的 thread_sections 表，按名字模糊匹配：
    'gpt'      → model_provider = openai
    'deepseek' → model_provider = deepseek

只处理尚未分区的对话（thread_section_id IS NULL），
不会改动已手动归位或置顶的对话。

注意：App 运行时会缓存会话列表并回写数据库，写入前必须先 Cmd+Q 退出。
"""
import os
import re
import shutil
import sqlite3
import sys
import time
from datetime import datetime

DB = os.path.expanduser("~/.codex/state_5.sqlite")
APPLY = "--apply" in sys.argv

# 分区名关键词 → provider
RULES = {
    "deepseek": "deepseek",
    "gpt": "openai",
}


def find_section(sections, keyword):
    for sid, name in sections:
        if name and keyword in name.lower():
            return sid
    return None


if not os.path.exists(DB):
    print("找不到 state_5.sqlite")
    raise SystemExit(1)

con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True) if not APPLY else sqlite3.connect(DB)
cur = con.cursor()

cur.execute("SELECT id, name FROM thread_sections")
sections = cur.fetchall()

plan = []
for keyword, provider in RULES.items():
    sid = find_section(sections, keyword)
    if not sid:
        print(f"跳过：没找到名为「{keyword}」的分区")
        continue
    cur.execute(
        "SELECT id FROM threads WHERE thread_section_id IS NULL "
        "AND model_provider = ? ORDER BY updated_at_ms DESC",
        (provider,),
    )
    ids = [r[0] for r in cur.fetchall()]
    plan.append((keyword, sid, provider, ids))
    print(f"分区「{keyword}」({sid[:8]}) ← {len(ids)} 条 {provider} 对话")

total = sum(len(ids) for _, _, _, ids in plan)

if not APPLY:
    print(f"\n以上为预览，共 {total} 条待归位。加 --apply 才会写入。")
    con.close()
    raise SystemExit(0)

# 统计还需要打标的条数（分区和标题两件事，任一有活就动手）
cur.execute(
    "SELECT COUNT(*) FROM threads WHERE "
    "(model_provider = 'deepseek' AND title IS NOT NULL AND title NOT LIKE '[DS]%') OR "
    "(model_provider = 'openai'   AND title IS NOT NULL AND title NOT LIKE '[GPT]%')"
)
need_tag = cur.fetchone()[0]

cur.execute(
    "SELECT COUNT(*) FROM (SELECT 1 FROM threads "
    "WHERE thread_section_id IS NOT NULL "
    "GROUP BY thread_section_id, section_position HAVING COUNT(*) > 1)"
)
dup_pos = cur.fetchone()[0]

if not total and not need_tag and not dup_pos:
    con.close()
    print("无需修改")
    raise SystemExit(0)

ts = datetime.now().strftime("%Y%m%d-%H%M%S")
for suffix in ("", "-wal", "-shm"):
    src = DB + suffix
    if os.path.exists(src):
        shutil.copy2(src, f"{src}.bak-{ts}")
print(f"已备份 → {DB}.bak-{ts}")

# 只保留最近 5 份本脚本生成的备份，避免定时任务把磁盘塞满
import glob
auto_backups = sorted(
    p for p in glob.glob(DB + ".bak-*") if re.search(r"\.bak-\d{8}-\d{6}$", p)
)
for old in auto_backups[:-5]:
    try:
        os.remove(old)
    except OSError:
        pass

now_ms = int(time.time() * 1000)
written = 0
for _keyword, sid, _provider, ids in plan:
    for idx, tid in enumerate(ids, start=1):
        cur.execute(
            "UPDATE threads SET thread_section_id = ?, section_position = ?, "
            "section_entered_at_ms = ? WHERE id = ? AND thread_section_id IS NULL",
            (sid, idx * 1_000_000, now_ms, tid),
        )
        written += cur.rowcount

# 标题打标：App 重启会重写 global-state 里的分区配置，
# 但 threads.title 是持久数据，侧边栏一定会显示，所以这层标记更可靠。
tagged = 0
for provider, prefix in (("deepseek", "[DS] "), ("openai", "[GPT] ")):
    cur.execute(
        "UPDATE threads SET title = ? || title WHERE model_provider = ? "
        "AND title IS NOT NULL AND title NOT LIKE ?",
        (prefix, provider, prefix + "%"),
    )
    tagged += cur.rowcount

# 重排：section_position 必须在分区内唯一，否则 App 排序会乱。
# 每次整段重排（而不是只给新对话编号），才能避免多批序号相撞。
reordered = 0
cur.execute("SELECT id FROM thread_sections")
for (sid,) in cur.fetchall():
    cur.execute(
        "SELECT id FROM threads WHERE thread_section_id = ? "
        "ORDER BY updated_at_ms DESC, created_at_ms DESC",
        (sid,),
    )
    for idx, tid in enumerate([r[0] for r in cur.fetchall()], start=1):
        target = idx * 1_000_000
        cur.execute(
            "UPDATE threads SET section_position = ? "
            "WHERE id = ? AND COALESCE(section_position, -1) <> ?",
            (target, tid, target),
        )
        reordered += cur.rowcount

con.commit()
cur.execute("PRAGMA wal_checkpoint(TRUNCATE)")
con.close()
print(f"已归位 {written} 条，打标 {tagged} 条，重排 {reordered} 条")
