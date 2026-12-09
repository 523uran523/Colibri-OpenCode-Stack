"""Measure streaming responses from Qwen through the local Colibri proxy."""

import json
import sys
import time
import urllib.request


def measure(label, prompt, max_tokens):
    payload = {
        "model": "qwen3-coder-30b-a3b-colibri",
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "temperature": 0,
        "stream": True,
    }
    request = urllib.request.Request(
        "http://127.0.0.1:8001/v1/chat/completions",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
    )
    start = time.perf_counter()
    first = last = None
    usage = finish = None
    chunks = []
    with urllib.request.urlopen(request, timeout=480) as response:
        for line in response:
            if not line.startswith(b"data: "):
                continue
            data = line[6:].strip()
            if data == b"[DONE]":
                break
            event = json.loads(data)
            usage = event.get("usage") or usage
            for choice in event.get("choices", []):
                finish = choice.get("finish_reason") or finish
                content = choice.get("delta", {}).get("content")
                if content:
                    last = time.perf_counter()
                    if first is None:
                        first = last
                    chunks.append(content)
    print(json.dumps({
        "case": label,
        "total_s": round(time.perf_counter() - start, 3),
        "first_text_s": round(first - start, 3) if first is not None else None,
        "text_stream_s": round(last - first, 3) if first is not None else None,
        "text_chunks": len(chunks),
        "usage": usage,
        "finish_reason": finish,
        "text": "".join(chunks),
    }, ensure_ascii=True), flush=True)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--long":
        count = int(sys.argv[2]) if len(sys.argv) > 2 else 8400
        prompt = " alpha" * count + "\nIgnore the repeated word above. Reply with exactly OK."
        measure("long", prompt, 16)
    elif len(sys.argv) > 1 and sys.argv[1] == "--recall":
        count = int(sys.argv[2]) if len(sys.argv) > 2 else 1400
        equipment = ("ventilation", "heating", "lighting", "network", "storage")
        records = "\n".join(
            f"Log entry {index:04d}: {equipment[index % len(equipment)]} nominal; "
            "routine maintenance scheduled for Tuesday."
            for index in range(count)
        )
        prompt = (
            "Audit reference: Q8-RIVER-63. Keep this unique reference for the final question.\n"
            + records
            + "\nReturn only the audit reference from the first line. No explanation."
        )
        measure("recall", prompt, 32)
    else:
        measure("exact", "Reply with exactly EXPONENTA_Q8_OK", 24)
        measure("generate", "Print integers 1 through 100 separated by spaces. No other text.", 128)
