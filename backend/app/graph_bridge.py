"""One JSON request per invocation. No network listener or API credentials."""
import json
import os
from pathlib import Path
import sqlite3
import sys
from modules.memory.editor import Editor


def textbook(path):
    from pypdf import PdfReader
    if path.suffix.lower() != ".pdf" or path.stat().st_size > 200_000_000:
        raise ValueError("请选择 200 MB 以内的 PDF")
    try:
        with path.open("rb") as fp:
            pdf = PdfReader(fp)
            if pdf.is_encrypted and not pdf.decrypt(""):
                raise ValueError()
            n = len(pdf.pages)
            # Front matter plus distributed samples for long textbooks.
            pages = list(range(min(n, 24)))
            if n > 24:
                pages.extend(sorted({24 + i * (n - 25) // 23 for i in range(24)}))
            parts = []
            for i in pages:
                text = (pdf.pages[i].extract_text() or "").strip()
                if text:
                    parts.append(f"[PDF页{i+1}]\n{text[:1200 if i < 24 else 450]}")
            if not parts:
                raise ValueError()
            return {"text": "\n".join(parts)}
    except Exception as exc:
        raise ValueError("无法提取可读文字，请检查加密或扫描件，并手动粘贴目录。") from exc


def main():
    folder = Path(os.environ["LOCALAPPDATA"]) / "MetaTutor" / "Memory"
    editor = None
    try:
        request = json.load(sys.stdin.buffer)
        if request.get("op") == "textbook":
            result = textbook(Path(request["path"]))
        else:
            editor = Editor(folder)
            result = editor.apply(request)
    except sqlite3.IntegrityError:
        result = {"error":"遇到重复的证据来源或笔记，请核对记录后再合并。"}
    except (ValueError, OSError, sqlite3.Error, KeyError, RecursionError) as error:
        result = {"error":str(error) or "图谱保存失败，请刷新后重试"}
    finally:
        if editor:
            editor.db.close()
    sys.stdout.buffer.write(json.dumps(result,ensure_ascii=False).encode("utf-8"))


if __name__ == "__main__":
    main()
